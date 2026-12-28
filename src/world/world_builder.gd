extends RefCounted
## Deterministic world build from the dataset (SDD 6.3). Pure data in, plain
## arrays out. No scene nodes are created here, so it runs headless.
##
## Real: footprints, ridge heights, road centrelines, terrain, canopy points.
## GENERATED (SDD 4.2), marked below: roof shape, wall colour and material,
## windows and doors, road width and markings, tree species.

const StreetBuilder := preload("res://src/world/street_builder.gd")
const DRIVABLE := ["primary", "unclassified", "residential", "service"]
const ROAD_PRIORITY := ["primary", "unclassified", "residential", "service", "cycleway", "footway", "path", "steps"]

## GENERATED: height for the buildings without a measured ridge.
const DEFAULT_HEIGHT := {
	"house": 6.5, "outbuilding": 3.2, "terrace": 6.5, "apartments": 10.0, "retail": 6.0,
	"industrial": 8.0, "civic": 7.0, "religious": 8.0, "school": 10.0, "office": 7.0,
}
## GENERATED: which building types get a pitched roof.
const PITCHED := ["house", "outbuilding", "terrace", "religious", "school", "civic"]
## GENERATED: wall colours with weights, after the reference description
## (mostly white painted timber, some ochre, red, grey).
const WALL_PALETTE := [
	[0.50, Color(0.93, 0.92, 0.88)], [0.13, Color(0.86, 0.84, 0.78)], [0.11, Color(0.84, 0.70, 0.40)],
	[0.10, Color(0.56, 0.20, 0.16)], [0.08, Color(0.62, 0.64, 0.64)], [0.05, Color(0.62, 0.70, 0.76)],
	[0.03, Color(0.30, 0.24, 0.20)],
]
const PLAIN_WALLS := {
	"retail": Color(0.80, 0.79, 0.76), "industrial": Color(0.62, 0.65, 0.68),
	"apartments": Color(0.84, 0.80, 0.72), "office": Color(0.76, 0.78, 0.80),
}
const ROAD_LIFT := {
	"primary": 0.10, "unclassified": 0.09, "residential": 0.08, "service": 0.07,
	"cycleway": 0.06, "footway": 0.055, "path": 0.05, "steps": 0.06,
}
const ROAD_SAMPLE_M := 2.0
const PYLON_AT := Vector2(10.0, -12.0)        # fuel station price pylon, from road photos
const PYLON_FACE := Vector2(-0.857, 0.515)    # its south-west face looks this way (along Fv281)
const CANOPY_BUILDING_AT := Vector2(6.5, -17.5)  # fuel station roof on posts (SDD App. A)
const PIER_WIDTH := 2.6
const PIER_Y := 1.2
const BREAKWATER_Y := 1.7
const WALL_UV := 0.75     # texture repeats per metre
const ROOF_UV := 0.45
const ROAD_UV := 0.22
const ROOF_T := 0.16      # GENERATED roof build-up above the wall plate
const TRIM := Color(0.95, 0.95, 0.93)
## Roofs corrected by hand from the road photos where the surface-model fit gives
## up: a mansard (steep lower slope with dormers, nearly flat top).
const MANSARD := ["b099"]
## Described buildings where the volumes cut from the footprint and the surface
## model looked worse than one volume next to the road photo (BY EYE, pair sheets):
## a false step in a flat roof (b097), a stray slab or gable in front (b234, b292),
## or a roof already set from the photo that the parts contradict.
const SINGLE_VOLUME := ["b097", "b192", "b234", "b238", "b240", "b292", "b319", "b379"]

var d  # TofteData
var _multi := false  # the building being built has several volumes
var _verge := PackedFloat32Array()  # 0..1 per height-grid vertex: how much a road shapes it
var _road_cache := []
var _style_frame := Color(0, 0, 0, 0)  # frame colour of the current building's described front; alpha 0 = none
var _props := []  # loose things in front of buildings: {type, pos, yaw, scale, color}


func build(data) -> Dictionary:
	d = data
	_flatten_under_roads()
	var buildings := _buildings()
	return {
		"terrain": _terrain(),
		"buildings": buildings,
		"roads": _roads(),
		"structures": _structures(),
		"gardens": _gardens(buildings["info"]),
		"street": StreetBuilder.new().build(d, _road_cache),
		"trees": _trees(buildings["info"]),
		"graph": _graph(),
	}


# ---------------------------------------------------------------- helpers

class Soup:
	## Non-indexed triangle list with normal, colour and UV per vertex.
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, cc: Vector3, want: Vector3, col: Color,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
		# Godot front faces wind clockwise: front normal is (c - a) x (b - a).
		var nn := (cc - a).cross(b - a)
		if nn.dot(want) < 0.0:
			var t := b
			b = cc
			cc = t
			var tu := ub
			ub = uc
			uc = tu
			nn = -nn
		nn = nn.normalized() if nn.length_squared() > 1e-12 else want
		v.push_back(a); v.push_back(b); v.push_back(cc)
		n.push_back(nn); n.push_back(nn); n.push_back(nn)
		c.push_back(col); c.push_back(col); c.push_back(col)
		uv.push_back(ua); uv.push_back(ub); uv.push_back(uc)

	func quad(a: Vector3, b: Vector3, cc: Vector3, e: Vector3, want: Vector3, col: Color,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ue := Vector2.ZERO) -> void:
		tri(a, b, cc, want, col, ua, ub, uc)
		tri(a, cc, e, want, col, ua, uc, ue)

	## A quad whose lower edge (a, b) and upper edge (cc, e) have different colours.
	## Used for walls: the colour's alpha carries the height up the wall for the
	## weathering in the building shader (0 at the foot, 0.5 at the top; 1 = no wall).
	func quad_v(a: Vector3, b: Vector3, cc: Vector3, e: Vector3, want: Vector3, lo: Color, hi: Color,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ue := Vector2.ZERO) -> void:
		for t in [[a, b, cc, lo, lo, hi, ua, ub, uc], [a, cc, e, lo, hi, hi, ua, uc, ue]]:
			var n0 := v.size()
			tri(t[0], t[1], t[2], want, t[3], t[6], t[7], t[8])
			var swapped: bool = v[n0 + 1] != t[1]
			c[n0 + 1] = t[5] if swapped else t[4]
			c[n0 + 2] = t[4] if swapped else t[5]

	func out() -> Dictionary:
		return {"vertices": v, "normals": n, "colors": c, "uvs": uv}


static func _rnd(i: int, salt: int) -> float:
	var h := (i * 374761393 + salt * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


static func _poly(points: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in points:
		p.push_back(Vector2(q[0], q[1]))
	return p


static func _resample(points: Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			out.push_back(a.lerp(b, float(k) / n))
	var last: Array = points[points.size() - 1]
	out.push_back(Vector2(last[0], last[1]))
	return out


func _box(s: Soup, ring: PackedVector2Array, y0: float, y1: float, col: Color, top_col: Color) -> void:
	var cen := Vector2.ZERO
	for p in ring:
		cen += p
	cen /= ring.size()
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if nrm.dot((a + b) * 0.5 - cen) < 0.0:
			nrm = -nrm
		var l := e.length() * WALL_UV
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
				Vector3(nrm.x, 0, nrm.y), col,
				Vector2(0, -y0 * WALL_UV), Vector2(l, -y0 * WALL_UV), Vector2(l, -y1 * WALL_UV), Vector2(0, -y1 * WALL_UV))
	var idx := Geometry2D.triangulate_polygon(ring)
	for i in range(0, idx.size(), 3):
		var a := ring[idx[i]]
		var b := ring[idx[i + 1]]
		var cc := ring[idx[i + 2]]
		s.tri(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(cc.x, y1, cc.y), Vector3.UP, top_col,
				a * ROAD_UV, b * ROAD_UV, cc * ROAD_UV)


# ---------------------------------------------------------------- terrain under roads

## Port of the prototype's idea: the terrain is levelled across each road and
## blended back into the natural ground beside it, so roads lie in the terrain.
func _flatten_under_roads() -> void:
	var cols: int = d.h_cols
	var rows: int = d.h_rows
	var s: float = d.h_step
	var orig: PackedFloat32Array = d.heights
	var target := PackedFloat32Array()
	target.resize(orig.size())
	_verge = PackedFloat32Array()
	_verge.resize(orig.size())
	_road_cache = []
	_road_cache.resize(d.roads.size())
	var order := range(d.roads.size())
	order.sort_custom(func(a, b):
		var pa := ROAD_PRIORITY.find(d.roads[a]["class"])
		var pb := ROAD_PRIORITY.find(d.roads[b]["class"])
		return pa < pb if pa != pb else a < b)
	for ri in order:
		var r: Dictionary = d.roads[ri]
		var line := _resample(r["points"], ROAD_SAMPLE_M)
		var hs := PackedFloat32Array()
		for p in line:
			hs.push_back(d.ground(p.x, p.y))
		for _pass in 3:  # smooth the profile along the road
			var sm := hs.duplicate()
			for i in range(1, hs.size() - 1):
				sm[i] = (hs[maxi(i - 2, 0)] + hs[i - 1] + hs[i] + hs[i + 1] + hs[mini(i + 2, hs.size() - 1)]) / 5.0
			hs = sm
		_road_cache[ri] = line
		if "bridge" in r["flags"]:
			continue
		var hw: float = float(r["assumed_width_m"]) * 0.5
		var inner := hw + 0.8
		var outer := hw + (4.5 if r["class"] in DRIVABLE else 2.2)
		for i in line.size():
			var p := line[i]
			var c0 := maxi(0, floori((p.x - outer - d.h_x0) / s))
			var c1 := mini(cols - 1, ceili((p.x + outer - d.h_x0) / s))
			var r0 := maxi(0, floori((p.y - outer - d.h_z0) / s))
			var r1 := mini(rows - 1, ceili((p.y + outer - d.h_z0) / s))
			for rr in range(r0, r1 + 1):
				for cc in range(c0, c1 + 1):
					var dd := p.distance_to(Vector2(d.h_x0 + cc * s, d.h_z0 + rr * s))
					if dd >= outer:
						continue
					var w := 1.0 - smoothstep(inner, outer, dd)
					var idx := rr * cols + cc
					if w > _verge[idx] + 0.001:
						_verge[idx] = w
						target[idx] = hs[i]
	var out := orig.duplicate()
	for i in orig.size():
		if _verge[i] > 0.0 and orig[i] > -0.2:
			out[i] = lerpf(orig[i], maxf(target[i], 0.25), _verge[i])
	d.heights = out


# ---------------------------------------------------------------- terrain

func _terrain() -> Dictionary:
	var cols: int = d.h_cols
	var rows: int = d.h_rows
	var s: float = d.h_step
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var weights := PackedColorArray()
	var beaches := []
	var bare_rock := []
	for ar in d.areas:
		if ar["kind"] in ["beach", "bare_rock"]:
			var poly := _poly(ar["points"])
			var box := Rect2(poly[0], Vector2.ZERO)
			for q in poly:
				box = box.expand(q)
			(beaches if ar["kind"] == "beach" else bare_rock).push_back([box.grow(1.0), poly])
	verts.resize(cols * rows)
	norms.resize(cols * rows)
	weights.resize(cols * rows)
	for r in rows:
		for c in cols:
			var i := r * cols + c
			var h: float = d.heights[i]
			var x: float = d.h_x0 + c * s
			var z: float = d.h_z0 + r * s
			verts[i] = Vector3(x, h, z)
			var hl: float = d.heights[i - 1] if c > 0 else h
			var hr: float = d.heights[i + 1] if c < cols - 1 else h
			var hu: float = d.heights[i - cols] if r > 0 else h
			var hd: float = d.heights[i + cols] if r < rows - 1 else h
			var nrm := Vector3(hl - hr, 2.0 * s, hu - hd).normalized()
			norms[i] = nrm
			# GENERATED ground material weights: r rock, g sand, b forest floor, a road verge.
			# Sand only on the mapped beaches and the seabed; the rest of the
			# shore is bare rock (svaberg), as is anything steep.
			var rock := smoothstep(0.86, 0.74, nrm.y)
			var sand := smoothstep(0.2, -0.4, h)
			if h < 2.6:
				var p2 := Vector2(x, z)
				var on_beach := false
				for bp in beaches:
					if (bp[0] as Rect2).has_point(p2) and Geometry2D.is_point_in_polygon(p2, bp[1]):
						on_beach = true
						break
				if on_beach:
					sand = maxf(sand, smoothstep(2.4, 1.2, h))
				elif h > -0.6:
					rock = maxf(rock, smoothstep(2.4, 1.3, h) * smoothstep(-0.6, 0.0, h))
			for bp in bare_rock:
				if (bp[0] as Rect2).has_point(Vector2(x, z)) and Geometry2D.is_point_in_polygon(Vector2(x, z), bp[1]):
					rock = 1.0
			sand *= 1.0 - rock
			var forest := 0.0
			if d.landcover(x, z) == "S":
				forest = 1.0
			weights[i] = Color(rock, sand, forest * (1.0 - rock), _verge[i] if not _verge.is_empty() else 0.0)
	var idx := PackedInt32Array()
	idx.resize((cols - 1) * (rows - 1) * 6)
	var k := 0
	for r in rows - 1:
		for c in cols - 1:
			var i := r * cols + c
			idx[k] = i; idx[k + 1] = i + 1; idx[k + 2] = i + cols
			idx[k + 3] = i + 1; idx[k + 4] = i + cols + 1; idx[k + 5] = i + cols
			k += 6
	return {"vertices": verts, "normals": norms, "colors": weights, "indices": idx,
			"cols": cols, "rows": rows, "x0": d.h_x0, "z0": d.h_z0, "step": s, "heights": d.heights}


# ---------------------------------------------------------------- buildings

## Oriented bounding box: from the dataset's rect if present, else the
## smallest box over the footprint's edge directions (prototype's roof fitting).
func _obb(b: Dictionary, ring: PackedVector2Array) -> Dictionary:
	var best := {}
	var best_area := INF
	var dirs: Array[Vector2] = []
	if b.has("rect"):
		dirs.push_back(Vector2(b["rect"]["axis_x"], b["rect"]["axis_z"]))
	else:
		for i in ring.size():
			var e := ring[(i + 1) % ring.size()] - ring[i]
			if e.length() > 0.5:
				dirs.push_back(e.normalized())
	for u in dirs:
		var v := Vector2(-u.y, u.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in ring:
			var q := Vector2(p.dot(u), p.dot(v))
			lo = lo.min(q)
			hi = hi.max(q)
		var size := hi - lo
		if size.x * size.y < best_area:
			best_area = size.x * size.y
			var mid := (lo + hi) * 0.5
			var c := u * mid.x + v * mid.y
			if size.x >= size.y:
				best = {"c": c, "u": u, "v": v, "hl": size.x * 0.5, "hw": size.y * 0.5}
			else:
				best = {"c": c, "u": v, "v": -u, "hl": size.y * 0.5, "hw": size.x * 0.5}
	return best


func _wall_color(index: int) -> Color:
	var x := _rnd(index, 11)
	for e in WALL_PALETTE:
		x -= float(e[0])
		if x <= 0.0:
			return e[1]
	return WALL_PALETTE[0][1]


func _buildings() -> Dictionary:
	var surf := {"timber": Soup.new(), "brick": Soup.new(), "plain": Soup.new(), "glass": Soup.new(),
			"roof_red": Soup.new(), "roof_dark": Soup.new(), "roof_flat": Soup.new(),
			"roof_grey": Soup.new(), "roof_brown": Soup.new(), "glass_blue": Soup.new(),
			"plaster": Soup.new(), "steel": Soup.new(), "concrete": Soup.new(), "asphalt": Soup.new(),
			"trim": Soup.new(), "prop_blocks": Soup.new(), "sign": Soup.new(),
			"timber_v": Soup.new(), "panel": Soup.new(), "glass_clear": Soup.new()}
	_props = []
	var info := []
	# GENERATED colours. Outbuildings take the colour of the nearest house
	# (the prototype's garage rule).
	var colors := []
	var house_pts := []
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		var cen := Vector2.ZERO
		for p in b["footprint"]:
			cen += Vector2(p[0], p[1])
		cen /= (b["footprint"] as Array).size()
		var ov = d.overrides.get(b["id"])
		var style := _facade_style(b["id"])
		if not style.is_empty():  # the other walls take the colour of the described front
			colors.push_back(style["color"])
		elif ov != null and ov.has("wall_rgb"):  # real colour, read from a road photo
			colors.push_back(Color(ov["wall_rgb"][0], ov["wall_rgb"][1], ov["wall_rgb"][2]))
		else:
			colors.push_back(_wall_color(bi))
		if b["type"] in ["house", "terrace"]:
			house_pts.push_back([cen, bi])
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		if b["type"] != "outbuilding":
			continue
		var cen := Vector2.ZERO
		for p in b["footprint"]:
			cen += Vector2(p[0], p[1])
		cen /= (b["footprint"] as Array).size()
		var best := 30.0
		for hp in house_pts:
			var dd: float = (hp[0] as Vector2).distance_to(cen)
			if dd < best:
				best = dd
				colors[bi] = colors[hp[1]]

	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		var ring := _poly(b["footprint"])
		if Geometry2D.is_polygon_clockwise(ring):
			ring.reverse()
		var cen := Vector2.ZERO
		var lo := INF
		var hi := -INF
		for p in ring:
			cen += p
			var g: float = d.ground(p.x, p.y)
			lo = minf(lo, g)
			hi = maxf(hi, g)
		cen /= ring.size()
		var ground_c: float = d.ground(cen.x, cen.y)
		var measured: bool = b["ridge_height_m"] != null
		var height: float = b["ridge_height_m"] if measured else DEFAULT_HEIGHT[b["type"]]
		var top := ground_c + height
		var base := minf(lo, ground_c) - 0.6
		var floor_y := minf(maxf(hi, ground_c) + 0.25, top - 2.0)
		var type: String = b["type"]
		var is_canopy := cen.distance_to(CANOPY_BUILDING_AT) < 8.0
		var rec := {"id": b["id"], "ring": ring, "base_y": base, "top_y": top, "ground_y": ground_c,
				"height": height, "measured": measured, "canopy": is_canopy, "type": type, "roof": "flat"}
		if is_canopy:
			rec["signs"] = _fuel_station(surf, ring, _obb(b, ring), base, top)
			info.push_back(rec)
			continue

		var bov = d.overrides.get(b["id"])
		# Volumes with their own roofs (tools/roof_parts.py). One entry means the
		# building is a single volume and is built exactly as before.
		var plist: Array = _parts_of(b, ring, bov)
		var multi := plist.size() > 1
		_multi = multi
		rec["parts"] = maxi(1, plist.size())
		var plan := []  # per part: ring, box, roof shape, top, rise
		var eave_m: float = height * 0.62
		if b.get("eave_height_m") != null:
			eave_m = clampf(float(b["eave_height_m"]), height * 0.45, height * 0.88)
		var mansard: bool = b["id"] in MANSARD
		for pk in (plist.size() if multi else 1):
			var pring: PackedVector2Array = plist[pk]["ring"] if multi else ring
			var top_p := top
			if multi:
				top_p = minf(top, maxf(top + float(plist[pk]["rel"]), floor_y + 1.6))
			var obb := _obb({} if multi else b, pring)
			var c: Vector2 = obb["c"]
			var u: Vector2 = obb["u"]
			var v: Vector2 = obb["v"]
			var hl: float = obb["hl"]
			var hw: float = obb["hw"]
			# Roof shape: measured from the surface model where the fit was good
			# (tools/roof_fit.py), else GENERATED: a gable along the long side.
			var shape := "flat"
			var fitted = plist[pk]["roof"] if multi else b.get("roof")
			if bov != null and bov.has("roof") and (not multi or pk == 0):
				fitted = bov["roof"]  # a clear road photo overrides the surface-model fit (the main volume)
				if multi and fitted.has("ridge_along"):
					var bo := _obb(b, ring)  # the override speaks of the whole building's long and short side
					var rd: Vector2 = bo["u"] if fitted["ridge_along"] == "long" else bo["v"]
					fitted = (fitted as Dictionary).duplicate()
					fitted["ridge_dir"] = [rd.x, rd.y]
			if fitted != null:
				shape = fitted["shape"]
				if shape in ["gable", "hip"] and fitted.has("ridge_dir"):
					u = Vector2(fitted["ridge_dir"][0], fitted["ridge_dir"][1]).normalized()
					v = Vector2(-u.y, u.x)
					var lo2 := Vector2(INF, INF)
					var hi2 := Vector2(-INF, -INF)
					for p in pring:
						var q := Vector2(p.dot(u), p.dot(v))
						lo2 = lo2.min(q)
						hi2 = hi2.max(q)
					c = u * ((lo2.x + hi2.x) * 0.5) + v * ((lo2.y + hi2.y) * 0.5)
					hl = (hi2.x - lo2.x) * 0.5
					hw = (hi2.y - lo2.y) * 0.5
				elif shape == "gable" and fitted["ridge_along"] == "short":
					var t := u
					u = v
					v = -t
					var th := hl
					hl = hw
					hw = th
				elif shape == "shed":
					v = Vector2(fitted["down_dir"][0], fitted["down_dir"][1])
					u = Vector2(-v.y, v.x)
					hw = 0.0
					hl = 0.0
					for p in pring:
						hw = maxf(hw, absf((p - c).dot(v)))
						hl = maxf(hl, absf((p - c).dot(u)))
			elif d.facades.has(b["id"]) and hw > 1.2 and not multi:
				# Photographed walls but no trustworthy roof fit (mansards, dormers, wings):
				# a hipped roof keeps a level eave on every side, so no gable or
				# bargeboard cuts across the photo. GENERATED.
				shape = "hip"
			elif type in PITCHED and hw > 1.2:
				shape = "gable"
			if hw < 0.8:
				shape = "flat"
			if mansard:
				shape = "flat"  # the walls end level at the eave; the roof is built by _mansard_roof
			var rise := 0.0
			if shape != "flat" and fitted != null:
				rise = tan(deg_to_rad(float(fitted["pitch_deg"]))) * hw * (2.0 if shape == "shed" else 1.0)
				rise = minf(rise, (top_p - floor_y) * 0.6)
			elif shape == "hip" and d.facades.has(b["id"]):
				rise = clampf(height - eave_m, 0.5, hw * 1.4)  # eave at the measured height
			elif shape != "flat":
				rise = minf(hw * 0.70, (top_p - floor_y) * 0.42)  # GENERATED pitch, at most 35 degrees
			plan.push_back({"ring": pring, "c": c, "u": u, "v": v, "hl": hl, "hw": hw, "shape": shape,
					"top": top_p, "rise": rise, "fitted": fitted})
		rec["roof"] = plan[0]["shape"]
		rec["roof_measured"] = plan[0]["fitted"] != null
		rec["part_tops"] = []
		rec["part_eaves"] = []

		# Foundation
		# (not under a photographed wall: the photo reaches the ground and its
		# openings are set back behind the wall plane)
		var fphotos: Array = d.facades.get(b["id"], [])
		for i in ring.size():
			# under a photo the foundation is kept for collision only, at the exact footprint
			var fs: Soup = surf["concrete"] if _photo_for(fphotos, ring[i], ring[(i + 1) % ring.size()]) == null \
					else surf["prop_blocks"]
			_box_walls(fs, PackedVector2Array([ring[i], ring[(i + 1) % ring.size()]]),
					cen, base, floor_y, Color(0.78, 0.78, 0.76))
		var door_done := false
		var photos: Array = d.facades.get(b["id"], [])
		var longest := 0.0
		for i in ring.size():
			longest = maxf(longest, ring[i].distance_to(ring[(i + 1) % ring.size()]))

		for pk in plan.size():
			var P: Dictionary = plan[pk]
			var pring: PackedVector2Array = P["ring"]
			var c: Vector2 = P["c"]
			var u: Vector2 = P["u"]
			var v: Vector2 = P["v"]
			var hl: float = P["hl"]
			var hw: float = P["hw"]
			var shape: String = P["shape"]
			var top_p: float = P["top"]
			var rise: float = P["rise"]
			var fitted = P["fitted"]
			var pitched := shape != "flat"
			var wall_surf: Soup = surf["timber"]
			var wall_col: Color = colors[bi]
			if type == "school":
				wall_surf = surf["brick"]
				wall_col = Color(1, 1, 1)
			elif PLAIN_WALLS.has(type):
				wall_surf = surf["steel"] if type == "industrial" else surf["plaster"]
				wall_col = colors[bi] if d.overrides.has(b["id"]) or d.facades.has(b["id"]) else PLAIN_WALLS[type]
			# the generated walls of a building with a described front use that front's material and colour
			var bstyle := _facade_style(b["id"])
			_style_frame = Color(0, 0, 0, 0)
			for fk: String in d.facade_elements:
				if fk.begins_with(String(b["id"]) + "/") and d.facade_elements[fk].has("frame"):
					var fr: Array = d.facade_elements[fk]["frame"]
					_style_frame = Color(fr[0], fr[1], fr[2], 1.0)
			if not bstyle.is_empty():
				wall_surf = surf[_class_surface(bstyle["class"])]
				wall_col = bstyle["color"]
			var roof_surf: Soup = surf["roof_flat"]
			var roof_col := Color(0.55, 0.55, 0.55)
			if pitched or (multi and plan[0]["shape"] != "flat"):  # a low flat wing takes the main roof's covering
				var red := type == "school" or _rnd(bi, 23) < 0.6
				if bov != null and bov.has("roof_cover"):
					red = bov["roof_cover"] == "red_tile"  # as seen in the road photos
				roof_surf = surf["roof_red"] if red else surf["roof_dark"]
				if bov != null and bov.get("roof_cover", "") in ["grey", "brown"]:
					roof_surf = surf["roof_" + String(bov["roof_cover"])]  # grey sheets or slate, brown tiles (BY EYE)
				roof_col = Color(1, 1, 1).darkened(_rnd(bi, 29) * 0.18)
			var run := hw * (2.0 if shape == "shed" else 1.0)
			var slope_len := sqrt(run * run + rise * rise) / maxf(run, 0.01)
			# Top of the roof covering. The ridge is at the measured height; the
			# walls stop ROOF_T below the covering.
			var roof_y := func(p: Vector2) -> float:
				return _roof_at(P, p)
			var wall_drop := ROOF_T if pitched else 0.0
			var eave := top
			for p in pring:
				eave = minf(eave, roof_y.call(p))
			eave -= wall_drop
			var parapet: bool = not pitched and not mansard and type != "outbuilding" and top_p - ground_c > 3.5
			var roof_flat_y := top_p - (0.35 if parapet else 0.0)
			var flat_wall_top := top_p
			if mansard:
				flat_wall_top = ground_c + eave_m
				roof_flat_y = flat_wall_top
				eave = flat_wall_top
				_mansard_roof(surf, ring, flat_wall_top, top, surf["roof_dark"], bi)

			var pieces: Array = [[pring, false]]
			var roof_pieces: Array = []
			var roof_ring := pring
			var roof_polys: Array = [pring]
			var roof_over := 0.0
			if pitched:
				# GENERATED overhang at eaves and gables.
				var over := 0.30 if type == "outbuilding" else 0.50
				roof_over = over
				var best_area := 0.0
				for g: PackedVector2Array in Geometry2D.offset_polygon(pring, over, Geometry2D.JOIN_MITER):
					var ar := absf(_area(g))
					if ar > best_area:
						best_area = ar
						roof_ring = g
				pieces = _roof_regions(pring, c, u, v, hl, hw, shape)
				# a roof does not reach in over another volume of the same building
				roof_polys = [roof_ring]
				for ok in plan.size():
					if ok == pk:
						continue
					var kept := []
					for rp: PackedVector2Array in roof_polys:
						for cp2: PackedVector2Array in Geometry2D.clip_polygons(rp, plan[ok]["ring"]):
							if not Geometry2D.is_polygon_clockwise(cp2) and absf(_area(cp2)) > 0.05:
								kept.push_back(cp2)
					roof_polys = kept
				for rp: PackedVector2Array in roof_polys:
					roof_pieces.append_array(_roof_regions(rp, c, u, v, hl, hw, shape))

			# roof covering, soffit and fascia boards
			for region in roof_pieces:
				var piece: PackedVector2Array = region[0]
				var is_end: bool = region[1]
				var idx := Geometry2D.triangulate_polygon(piece)
				for i in range(0, idx.size(), 3):
					var pa := piece[idx[i]]
					var pb := piece[idx[i + 1]]
					var pc := piece[idx[i + 2]]
					var uvs := []
					for p in [pa, pb, pc]:
						if is_end:
							uvs.push_back(Vector2((p - c).dot(v), absf((p - c).dot(u)) * slope_len) * ROOF_UV)
						elif shape == "shed":
							uvs.push_back(Vector2((p - c).dot(u), (p - c).dot(v) * slope_len) * ROOF_UV)
						else:
							uvs.push_back(Vector2((p - c).dot(u), absf((p - c).dot(v)) * slope_len) * ROOF_UV)
					var ya0: float = roof_y.call(pa)
					var yb0: float = roof_y.call(pb)
					var yc0: float = roof_y.call(pc)
					roof_surf.tri(Vector3(pa.x, ya0, pa.y), Vector3(pb.x, yb0, pb.y), Vector3(pc.x, yc0, pc.y),
							Vector3.UP, roof_col, uvs[0], uvs[1], uvs[2])
					surf["plain"].tri(Vector3(pa.x, ya0 - ROOF_T, pa.y), Vector3(pb.x, yb0 - ROOF_T, pb.y),
							Vector3(pc.x, yc0 - ROOF_T, pc.y), Vector3.DOWN, TRIM.darkened(0.12))
				for i in piece.size():
					var a := piece[i]
					var bb := piece[(i + 1) % piece.size()]
					var on_edge := false
					for rp: PackedVector2Array in roof_polys:
						if _on_ring((a + bb) * 0.5, rp):
							on_edge = true
					if not on_edge:
						continue  # a cut along a ridge or hip, not an edge of the roof
					if multi and _other_roof_at(plan, pk, (a + bb) * 0.5) >= roof_y.call((a + bb) * 0.5) - 0.05:
						continue  # the roof runs into a higher volume here: no fascia
					var e := bb - a
					if e.length() < 0.05:
						continue
					var nrm := Vector2(e.y, -e.x).normalized()
					if _in_any((a + bb) * 0.5 + nrm * 0.05, roof_polys):
						nrm = -nrm
					var ya: float = roof_y.call(a)
					var yb: float = roof_y.call(bb)
					surf["plain"].quad(Vector3(a.x, ya - ROOF_T - 0.05, a.y), Vector3(bb.x, yb - ROOF_T - 0.05, bb.y),
							Vector3(bb.x, yb + 0.02, bb.y), Vector3(a.x, ya + 0.02, a.y), Vector3(nrm.x, 0, nrm.y), TRIM)
					# GENERATED gutter along a level eave, and a downpipe at its end
					if absf(ya - yb) < 0.04 and e.length() > 2.0 and type != "outbuilding":
						var gcol := Color(0.92, 0.92, 0.90) if _rnd(bi, 71) < 0.5 else Color(0.20, 0.21, 0.22)
						var ed := e.normalized()
						_box(surf["trim"], PackedVector2Array([a + nrm * 0.01, bb + nrm * 0.01, bb + nrm * 0.12, a + nrm * 0.12]),
								ya - ROOF_T - 0.04, ya - ROOF_T + 0.07, gcol, gcol.darkened(0.6))
						var dp := a + ed * 0.45 - nrm * (roof_over - 0.06)
						var dg: float = d.ground(dp.x, dp.y)
						if ya - dg > 1.5:
							_box(surf["trim"], PackedVector2Array([dp - ed * 0.04, dp + ed * 0.04, dp + ed * 0.04 + nrm * 0.08,
									dp - ed * 0.04 + nrm * 0.08]), dg + 0.15, ya - ROOF_T - 0.04, gcol, gcol)
			if not pitched and not mansard:
				var idx := Geometry2D.triangulate_polygon(pring)
				for i in range(0, idx.size(), 3):
					var pa := pring[idx[i]]
					var pb := pring[idx[i + 1]]
					var pc := pring[idx[i + 2]]
					roof_surf.tri(Vector3(pa.x, roof_flat_y, pa.y), Vector3(pb.x, roof_flat_y, pb.y),
							Vector3(pc.x, roof_flat_y, pc.y), Vector3.UP, roof_col, pa * ROOF_UV, pb * ROOF_UV, pc * ROOF_UV)

			for region in pieces:
				var piece: PackedVector2Array = region[0]
				for i in piece.size():
					var a := piece[i]
					var bb := piece[(i + 1) % piece.size()]
					if pitched and not _on_ring((a + bb) * 0.5, pring):
						continue  # a cut along a ridge or hip is not a wall
					if multi and not _on_ring((a + bb) * 0.5, ring):
						# The edge between two volumes: where this one stands higher than the
						# other's roof, its wall shows above that roof.
						var e2 := bb - a
						if e2.length() < 0.05:
							continue
						var n2 := Vector2(e2.y, -e2.x).normalized()
						if Geometry2D.is_point_in_polygon((a + bb) * 0.5 + n2 * 0.1, pring):
							n2 = -n2
						var ta: float = (roof_y.call(a) - ROOF_T) if pitched else top_p
						var tb: float = (roof_y.call(bb) - ROOF_T) if pitched else top_p
						var la := _other_roof_at(plan, pk, a + n2 * 0.1 + e2.normalized() * 0.05) - ROOF_T - 0.05
						var lb := _other_roof_at(plan, pk, bb + n2 * 0.1 - e2.normalized() * 0.05) - ROOF_T - 0.05
						la = maxf(minf(la, ta), floor_y)
						lb = maxf(minf(lb, tb), floor_y)
						if ta > la + 0.05 or tb > lb + 0.05:
							var sc := Color(wall_col.r, wall_col.g, wall_col.b, 0.5)
							wall_surf.quad_v(Vector3(a.x, la, a.y), Vector3(bb.x, lb, bb.y), Vector3(bb.x, tb, bb.y),
									Vector3(a.x, ta, a.y), Vector3(n2.x, 0, n2.y), sc, sc,
									Vector2(0, -la) * WALL_UV, Vector2(e2.length(), -lb) * WALL_UV,
									Vector2(e2.length(), -tb) * WALL_UV, Vector2(0, -ta) * WALL_UV)
						continue
					var e := bb - a
					var len := e.length()
					if len < 0.05:
						continue
					var nrm := Vector2(e.y, -e.x).normalized()
					if Geometry2D.is_point_in_polygon((a + bb) * 0.5 + nrm * 0.1, ring):
						nrm = -nrm
					var ya: float = roof_y.call(a) - wall_drop if pitched else flat_wall_top
					var yb: float = roof_y.call(bb) - wall_drop if pitched else flat_wall_top
					var n3 := Vector3(nrm.x, 0, nrm.y)
					var col_lo := Color(wall_col.r, wall_col.g, wall_col.b, 0.0)
					var col_hi := Color(wall_col.r, wall_col.g, wall_col.b, 0.5)
					# A wall photographed from the road (Vegbilder, NLOD) carries its real
					# windows, doors and signs; nothing is generated on it.
					var photo = _photo_for(photos, a, bb)
					if photo != null:
						var key := "photo_%d" % int(photo["atlas"])
						if not surf.has(key):
							surf[key] = Soup.new()
						var pa := Vector2(photo["a"][0], photo["a"][1])
						var pb := Vector2(photo["b"][0], photo["b"][1])
						var py0: float = ground_c + float(photo["y0"])
						var py1: float = ground_c + float(photo["y1"])
						var rc: Array = photo["rect"]
						var puv := func(p: Vector2, y: float) -> Vector2:
							var s := clampf((p - pa).dot(pb - pa) / (pb - pa).length_squared(), 0.0, 1.0)
							var t := clampf((py1 - y) / (py1 - py0), 0.0, 1.0)
							return Vector2(float(rc[0]) + s * float(rc[2]), float(rc[1]) + t * float(rc[3]))
						# The photo reaches down to the ground, in front of the generated foundation.
						var a2 := a + nrm * 0.03
						var b2 := bb + nrm * 0.03
						var low := minf(d.ground(a.x, a.y), d.ground(bb.x, bb.y)) - 0.15
						# On a gable the photo stops at the eave: above it the photographed
						# bargeboards would not follow the built roof line. That part is cladding.
						var pya := minf(ya, eave) if shape == "gable" else ya
						var pyb := minf(yb, eave) if shape == "gable" else yb
						var annotated = d.facade_elements.get("%s/%d" % [b["id"], int(photo["edge"])])
						# The photo itself is kept only as a reference layer (hidden; F6 shows it).
						var rkey := "ref_%d" % int(photo["atlas"])
						if not surf.has(rkey):
							surf[rkey] = Soup.new()
						var a3 := a + nrm * 0.20
						var b3 := bb + nrm * 0.20
						(surf[rkey] as Soup).quad(Vector3(a3.x, low, a3.y), Vector3(b3.x, low, b3.y),
								Vector3(b3.x, pyb, b3.y), Vector3(a3.x, pya, a3.y), n3, Color(1, 1, 1),
								puv.call(a, low), puv.call(bb, low), puv.call(bb, pyb), puv.call(a, pya))
						if annotated != null and annotated.has("zones"):
							# the described part is level-topped; a sloping remainder (gable, mono-pitch)
							# is cladding in the same colour, and carries the openings that lie in it
							var flat_top := minf(pya, pyb)
							_photo_wall(surf, surf[key], a, bb, low, flat_top, nrm, photo, annotated, ground_c, bi,
									ya, yb, roof_surf, roof_col, top_p, rec)
							if pya > flat_top + 0.02 or pyb > flat_top + 0.02:
								wall_surf.quad_v(Vector3(a.x, flat_top, a.y), Vector3(bb.x, flat_top, bb.y),
										Vector3(bb.x, pyb, bb.y), Vector3(a.x, pya, a.y), n3, col_hi, col_hi,
										Vector2(0, -flat_top) * WALL_UV, Vector2(len, -flat_top) * WALL_UV,
										Vector2(len, -pyb) * WALL_UV, Vector2(0, -pya) * WALL_UV)
							rec["described"] = int(rec.get("described", 0)) + 1
						else:
							# not described (or a sloping top): plain wall in the building's material
							wall_surf.quad_v(Vector3(a.x, low, a.y), Vector3(bb.x, low, bb.y),
									Vector3(bb.x, pyb, bb.y), Vector3(a.x, pya, a.y), n3, col_lo, col_hi,
									Vector2(0, -low) * WALL_UV, Vector2(len, -low) * WALL_UV,
									Vector2(len, -pyb) * WALL_UV, Vector2(0, -pya) * WALL_UV)
						if ya > pya + 0.02 or yb > pyb + 0.02:
							wall_surf.quad_v(Vector3(a.x, pya, a.y), Vector3(bb.x, pyb, bb.y),
									Vector3(bb.x, yb, bb.y), Vector3(a.x, ya, a.y), n3, col_hi, col_hi,
									Vector2(0, -pya) * WALL_UV, Vector2(len, -pyb) * WALL_UV,
									Vector2(len, -yb) * WALL_UV, Vector2(0, -ya) * WALL_UV)
						door_done = true
					else:
						wall_surf.quad_v(Vector3(a.x, floor_y, a.y), Vector3(bb.x, floor_y, bb.y),
								Vector3(bb.x, yb, bb.y), Vector3(a.x, ya, a.y), n3, col_lo, col_hi,
								Vector2(0, -floor_y) * WALL_UV, Vector2(len, -floor_y) * WALL_UV,
								Vector2(len, -yb) * WALL_UV, Vector2(0, -ya) * WALL_UV)
						# GENERATED vents in a foundation that stands clear of the ground
						var mid := (a + bb) * 0.5
						if floor_y - d.ground(mid.x, mid.y) > 0.45 and len > 3.0 and _on_ring(mid, ring):
							for t in [0.25, 0.75]:
								var vp: Vector2 = a.lerp(bb, t) + nrm * 0.012
								var ve: Vector2 = e.normalized() * 0.16
								surf["trim"].quad(Vector3(vp.x - ve.x, floor_y - 0.30, vp.y - ve.y), Vector3(vp.x + ve.x, floor_y - 0.30, vp.y + ve.y),
										Vector3(vp.x + ve.x, floor_y - 0.14, vp.y + ve.y), Vector3(vp.x - ve.x, floor_y - 0.14, vp.y - ve.y),
										n3, Color(0.10, 0.10, 0.10))
					if parapet:
						# GENERATED parapet: inner face and metal capping
						var ia := a - nrm * 0.25
						var ib := bb - nrm * 0.25
						surf["plain"].quad(Vector3(a.x, top, a.y), Vector3(bb.x, top, bb.y), Vector3(ib.x, top, ib.y),
								Vector3(ia.x, top, ia.y), Vector3.UP, Color(0.42, 0.43, 0.45))
						surf["plain"].quad(Vector3(ia.x, roof_flat_y, ia.y), Vector3(ib.x, roof_flat_y, ib.y),
								Vector3(ib.x, top, ib.y), Vector3(ia.x, top, ia.y), -n3, wall_col.darkened(0.25))
					if photo != null:
						continue
					# GENERATED openings
					var want_door := not door_done and len > longest * 0.45 and len > 2.2
					_openings(surf, a, bb, nrm, floor_y, minf(ya, yb) if pitched else roof_flat_y, type, bi * 31 + i,
							want_door, wall_col, eave if pitched else roof_flat_y, bi)
					if want_door:
						door_done = true

			# GENERATED corner boards on timber houses
			if wall_surf == surf["timber"] and photos.is_empty():
				for i in pring.size():
					var p := pring[i]
					if multi and not _on_ring(p, ring):
						continue
					var d1 := (p - pring[(i - 1 + pring.size()) % pring.size()]).normalized()
					var d2 := (pring[(i + 1) % pring.size()] - p).normalized()
					if absf(d1.cross(d2)) < 0.5:
						continue
					var post := PackedVector2Array([p + (-d1 - d2) * 0.07, p + (d1 - d2) * 0.07,
							p + (d1 + d2) * 0.07, p + (-d1 + d2) * 0.07])
					_box_walls(surf["plain"], post, p, floor_y, roof_y.call(p) - wall_drop, TRIM)

			# GENERATED chimney
			if shape in ["gable", "hip"] and type in ["house", "terrace"] and hl > 3.5 and pk == 0:
				var cp := c + u * ((_rnd(bi, 41) - 0.5) * hl * 0.8) + v * (hw * 0.18)
				if Geometry2D.is_point_in_polygon(cp, pring):
					var ch := PackedVector2Array([cp - u * 0.32 - v * 0.26, cp + u * 0.32 - v * 0.26,
							cp + u * 0.32 + v * 0.26, cp - u * 0.32 + v * 0.26])
					_box(surf["brick"], ch, roof_y.call(cp) - 0.5, top_p + 0.55, Color(0.66, 0.62, 0.60), Color(0.15, 0.15, 0.15))
					var cap := PackedVector2Array([cp - u * 0.39 - v * 0.33, cp + u * 0.39 - v * 0.33,
							cp + u * 0.39 + v * 0.33, cp - u * 0.39 + v * 0.33])
					_box(surf["trim"], cap, top_p + 0.55, top_p + 0.62, Color(0.30, 0.30, 0.31), Color(0.22, 0.22, 0.23))
					var fl := PackedVector2Array([cp - u * 0.37 - v * 0.31, cp + u * 0.37 - v * 0.31,
							cp + u * 0.37 + v * 0.31, cp - u * 0.37 + v * 0.31])
					_box(surf["trim"], fl, roof_y.call(cp) - 0.05, roof_y.call(cp) + 0.16, Color(0.25, 0.26, 0.28), Color(0.25, 0.26, 0.28))
			# GENERATED ridge capping on simple rectangular gable and hip roofs
			if shape in ["gable", "hip"] and pring.size() == 4:
				var rl := hl + roof_over if shape == "gable" else maxf(hl - hw, 0.0)
				if rl > 0.3:
					var rc2 := roof_col.darkened(0.25) * (Color(0.72, 0.36, 0.26) if roof_surf == surf["roof_red"] else Color(0.20, 0.20, 0.22))
					_box(surf["trim"], PackedVector2Array([c - u * rl - v * 0.13, c + u * rl - v * 0.13, c + u * rl + v * 0.13,
							c - u * rl + v * 0.13]), top_p - 0.04, top_p + 0.06, rc2, rc2)
			(rec["part_tops"] as Array).push_back(top_p)
			(rec["part_eaves"] as Array).push_back(eave)
			if pk == 0:
				rec["eave_y"] = eave
		info.push_back(rec)

	var out := {"surfaces": {}, "info": info}
	var collision := PackedVector3Array()
	for k in surf:
		out["surfaces"][k] = (surf[k] as Soup).out()
		if k == "prop_blocks":
			collision.append_array((surf[k] as Soup).v)  # collision only: one box per loose object
			out["surfaces"].erase(k)
			continue
		if k != "glass" and k != "glass_blue" and k != "asphalt" and k != "sign" and k != "trim" and k != "glass_clear" and not (k as String).begins_with("ref_"):
			collision.append_array((surf[k] as Soup).v)
	out["collision"] = collision
	out["props"] = _props
	return out


## Roof height of one volume at a point (top of the covering).
static func _roof_at(P: Dictionary, p: Vector2) -> float:
	var c: Vector2 = P["c"]
	var du := (p - c).dot(P["u"])
	var dv := (p - c).dot(P["v"])
	var hw: float = maxf(P["hw"], 0.01)
	var top: float = P["top"]
	var rise: float = P["rise"]
	match P["shape"]:
		"hip":
			return top - rise * maxf(absf(dv), absf(du) - (float(P["hl"]) - hw)) / hw
		"shed":
			return top - rise * (dv + hw) / (2.0 * hw)
		"gable":
			return top - rise * absf(dv) / hw
	return top


## Roof height of whichever other volume of the building stands at p, or -INF.
static func _other_roof_at(plan: Array, me: int, p: Vector2) -> float:
	for k in plan.size():
		if k != me and Geometry2D.is_point_in_polygon(p, plan[k]["ring"]):
			return _roof_at(plan[k], p)
	return -INF


static func _in_any(p: Vector2, polys: Array) -> bool:
	for q: PackedVector2Array in polys:
		if Geometry2D.is_point_in_polygon(p, q):
			return true
	return false


## The volumes of a building as [{ring, rel, roof}], largest first; empty for a
## single volume. From data/tofte.json "parts" (tools/roof_parts.py). A building
## keeps one volume if it has a mansard, a flat roof seen in a road photo, or if
## the parts do not tile the footprint.
func _parts_of(b: Dictionary, ring: PackedVector2Array, bov) -> Array:
	var src = b.get("parts")
	if src == null or (src as Array).size() < 2 or b["id"] in MANSARD or b["id"] in SINGLE_VOLUME:
		return []
	if bov != null and bov.has("roof") and bov["roof"]["shape"] == "flat":
		return []
	var out := []
	var total := 0.0
	for part in src:
		var poly := PackedVector2Array()
		for r in part["rects"]:
			var rect := _poly(r)
			if Geometry2D.is_polygon_clockwise(rect):
				rect.reverse()
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(ring, rect):
				if Geometry2D.is_polygon_clockwise(piece) or absf(_area(piece)) < 0.2:
					continue
				if poly.is_empty():
					poly = piece
				else:
					var merged := Geometry2D.merge_polygons(poly, piece)
					var outer := 0
					for m: PackedVector2Array in merged:
						if not Geometry2D.is_polygon_clockwise(m):
							outer += 1
					if outer == 1:
						for m: PackedVector2Array in merged:
							if not Geometry2D.is_polygon_clockwise(m):
								poly = m
					elif absf(_area(piece)) > absf(_area(poly)):
						poly = piece
		if poly.size() < 3 or absf(_area(poly)) < 4.0:
			continue  # nothing of the footprint here worth a volume of its own
		total += absf(_area(poly))
		out.push_back({"ring": poly, "rel": float(part["rel_top_m"]), "roof": part["roof"]})
	if out.size() < 2 or absf(total - absf(_area(ring))) > 0.02 * absf(_area(ring)):
		return []
	for i in out.size():
		for j in range(i + 1, out.size()):
			for ov: PackedVector2Array in Geometry2D.intersect_polygons(out[i]["ring"], out[j]["ring"]):
				if absf(_area(ov)) > 0.5:
					return []
	return out


## The fuel station canopy (SDD Appendix A), shaped after the owner's reference
## photo: a flat grey roof slab with a yellow band on round steel columns, pump
## islands, an asphalt forecourt and a price pylon by the road. The footprint and
## roof height are real. GENERATED: column and pump positions, the pylon's
## position, all sizes. No brand name or logo is reproduced.
func _fuel_station(surf: Dictionary, ring: PackedVector2Array, obb: Dictionary, base: float, top: float) -> Array:
	var signs := []
	var plain: Soup = surf["plain"]
	var c: Vector2 = obb["c"]
	var u: Vector2 = obb["u"]
	var v: Vector2 = obb["v"]
	var hl: float = obb["hl"]
	var hw: float = obb["hw"]
	var yellow := Color(0.93, 0.68, 0.08)
	var steel := Color(0.50, 0.53, 0.56)
	var under := top - 0.95
	var ground_c: float = d.ground(c.x, c.y)
	# roof slab: grey edge, white underside, yellow band standing proud of the edge
	_box(plain, ring, under, top, Color(0.66, 0.68, 0.70), Color(0.45, 0.46, 0.47))
	var idx := Geometry2D.triangulate_polygon(ring)
	for i in range(0, idx.size(), 3):
		plain.tri(Vector3(ring[idx[i]].x, under, ring[idx[i]].y), Vector3(ring[idx[i + 1]].x, under, ring[idx[i + 1]].y),
				Vector3(ring[idx[i + 2]].x, under, ring[idx[i + 2]].y), Vector3.DOWN, Color(0.90, 0.90, 0.88))
	for g: PackedVector2Array in Geometry2D.offset_polygon(ring, 0.14, Geometry2D.JOIN_ROUND):
		_box(plain, g, top - 0.78, top - 0.20, yellow, yellow.darkened(0.15))
	for g: PackedVector2Array in Geometry2D.offset_polygon(ring, 0.16, Geometry2D.JOIN_ROUND):
		_box(plain, g, top - 0.52, top - 0.46, Color(0.86, 0.24, 0.08), Color(0.86, 0.24, 0.08))
	# lit sign box in the middle of each long side, with the logo from the road photo
	for sv in [1.0, -1.0]:
		var sc0: Vector2 = c + v * ((hw + 0.14) * sv)
		var nb: Vector2 = v * sv
		_box(plain, PackedVector2Array([sc0 - u * 0.85, sc0 + u * 0.85, sc0 + u * 0.85 + nb * 0.14, sc0 - u * 0.85 + nb * 0.14]),
				top - 0.97, top - 0.03, yellow.lightened(0.15), yellow)
		_photo_sign(surf["sign"], sc0 + nb * 0.145, nb, top - 0.5, 1.62, 0.88, Rect2(0.02, 0.07, 0.45, 0.24))
	# forecourt
	var asphalt: Soup = surf["asphalt"]
	var reach := 9.0
	var n_u := ceili((hl + reach) / 2.0)
	var n_v := ceili((hw + reach) / 2.0)
	for iu in range(-n_u, n_u):
		for iv in range(-n_v, n_v):
			var q := []
			for o in [Vector2(iu, iv), Vector2(iu + 1, iv), Vector2(iu + 1, iv + 1), Vector2(iu, iv + 1)]:
				var p: Vector2 = c + u * o.x * 2.0 + v * o.y * 2.0
				q.push_back(Vector3(p.x, d.ground(p.x, p.y) + 0.06, p.y))
			asphalt.quad(q[0], q[1], q[2], q[3], Vector3.UP, Color(0.92, 0.92, 0.92),
					Vector2(q[0].x, q[0].z) * ROAD_UV, Vector2(q[1].x, q[1].z) * ROAD_UV,
					Vector2(q[2].x, q[2].z) * ROAD_UV, Vector2(q[3].x, q[3].z) * ROAD_UV)
	# columns with a pump island at each
	for t in [-0.5, 0.5]:
		var p: Vector2 = c + u * (hl * t)
		var g: float = d.ground(p.x, p.y)
		_box(plain, _ngon(p, 0.17, 10), base, under, steel, steel)
		var isl := PackedVector2Array([p - u * 0.65 - v * 2.4, p + u * 0.65 - v * 2.4, p + u * 0.65 + v * 2.4, p - u * 0.65 + v * 2.4])
		_box(surf["concrete"], isl, base, g + 0.18, Color(0.85, 0.85, 0.83), Color(0.85, 0.85, 0.83))
		for sv in [-1.25, 1.25]:
			var pc: Vector2 = p + v * sv
			var pump := PackedVector2Array([pc - u * 0.30 - v * 0.45, pc + u * 0.30 - v * 0.45, pc + u * 0.30 + v * 0.45, pc - u * 0.30 + v * 0.45])
			_box(plain, pump, g + 0.18, g + 2.05, yellow, yellow.darkened(0.2))
			for su in [-1.0, 1.0]:  # dark display panel on both faces
				var f: Vector2 = pc + u * (0.31 * su)
				plain.quad(Vector3(f.x - v.x * 0.32, g + 1.15, f.y - v.y * 0.32), Vector3(f.x + v.x * 0.32, g + 1.15, f.y + v.y * 0.32),
						Vector3(f.x + v.x * 0.32, g + 1.80, f.y + v.y * 0.32), Vector3(f.x - v.x * 0.32, g + 1.80, f.y - v.y * 0.32),
						Vector3(u.x * su, 0, u.y * su), Color(0.10, 0.11, 0.12))
	# ceiling lights
	for t in [-0.55, 0.0, 0.55]:
		for sv in [-0.5, 0.5]:
			var p: Vector2 = c + u * (hl * t) + v * (hw * sv)
			var lamp := PackedVector2Array([p - u * 0.25 - v * 0.25, p + u * 0.25 - v * 0.25, p + u * 0.25 + v * 0.25, p - u * 0.25 + v * 0.25])
			_box(plain, lamp, under - 0.06, under, Color(1.0, 0.98, 0.90), Color(1, 1, 1))
	# price pylon. Position and facing are real: triangulated from two road photos
	# (Vegbilder FV00281 m07230 and m07260), good to a metre or two. Both faces
	# carry the photographed south-west face (logo and prices as on 31 July 2024).
	var pp := PYLON_AT
	var face_n := PYLON_FACE
	var side := Vector2(face_n.y, -face_n.x)  # the cabinet hangs on this side of the pole
	var pg: float = d.ground(pp.x, pp.y)
	_box(plain, _ngon(pp, 0.27, 12), pg - 0.5, pg + 8.9, yellow, yellow)
	var sc := pp + side * 1.25
	var cab := PackedVector2Array([sc - side * 1.0 - face_n * 0.20, sc + side * 1.0 - face_n * 0.20,
			sc + side * 1.0 + face_n * 0.20, sc - side * 1.0 + face_n * 0.20])
	_box(plain, cab, pg + 5.2, pg + 9.1, yellow, yellow.darkened(0.15))
	for face in [1.0, -1.0]:
		_photo_sign(surf["sign"], sc + face_n * (0.205 * face), face_n * face, pg + 7.15, 1.98, 3.86, Rect2(0.0, 0.0, 0.5, 1.0))
	return signs


## A flat sign face textured with part of assets/signs/fuel_pylon.png.
func _photo_sign(sg: Soup, at: Vector2, n: Vector2, y: float, w: float, h: float, uv: Rect2) -> void:
	var right := Vector2(n.y, -n.x)  # to the viewer's right when facing the sign
	var a := at - right * (w * 0.5)
	var b := at + right * (w * 0.5)
	sg.quad(Vector3(a.x, y - h * 0.5, a.y), Vector3(b.x, y - h * 0.5, b.y), Vector3(b.x, y + h * 0.5, b.y),
			Vector3(a.x, y + h * 0.5, a.y), Vector3(n.x, 0, n.y), Color(1, 1, 1),
			Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y),
			Vector2(uv.end.x, uv.position.y), Vector2(uv.position.x, uv.position.y))


static func _ngon(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.push_back(c + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return out


func _box_walls(s: Soup, ring: PackedVector2Array, cen: Vector2, y0: float, y1: float, col: Color) -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if nrm.dot((a + b) * 0.5 - cen) < 0.0:
			nrm = -nrm
		var l := e.length() * WALL_UV
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
				Vector3(nrm.x, 0, nrm.y), col,
				Vector2(0, -y0 * WALL_UV), Vector2(l, -y0 * WALL_UV), Vector2(l, -y1 * WALL_UV), Vector2(0, -y1 * WALL_UV))


## The photographed wall, if any, that the wall piece a-b is part of.
static func _photo_for(photos: Array, a: Vector2, b: Vector2):
	for ph in photos:
		var pa := Vector2(ph["a"][0], ph["a"][1])
		var pb := Vector2(ph["b"][0], ph["b"][1])
		if Geometry2D.get_closest_point_to_segment(a, pa, pb).distance_to(a) < 0.05 \
				and Geometry2D.get_closest_point_to_segment(b, pa, pb).distance_to(b) < 0.05:
			return ph
	return null


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s * 0.5


## The parts of a roof outline under each roof plane, as [polygon, is_end]:
## two halves for a gable, two sides and two hipped ends for a hip, the whole
## outline for a mono-pitch roof.
static func _roof_regions(ring: PackedVector2Array, c: Vector2, u: Vector2, v: Vector2, hl: float, hw: float,
		shape: String) -> Array:
	if shape == "shed":
		return [[ring, false]]
	var big := 500.0
	var r := maxf(hl - hw, 0.0)
	var wedges := []  # in (du, dv)
	if shape == "hip":
		wedges = [
			[[Vector2(-r, 0), Vector2(r, 0), Vector2(r + big, big), Vector2(-r - big, big)], false],
			[[Vector2(-r, 0), Vector2(r, 0), Vector2(r + big, -big), Vector2(-r - big, -big)], false],
			[[Vector2(r, 0), Vector2(r + big, -big), Vector2(r + big, big)], true],
			[[Vector2(-r, 0), Vector2(-r - big, big), Vector2(-r - big, -big)], true],
		]
	else:
		wedges = [
			[[Vector2(-big, 0), Vector2(big, 0), Vector2(big, big), Vector2(-big, big)], false],
			[[Vector2(-big, 0), Vector2(big, 0), Vector2(big, -big), Vector2(-big, -big)], false],
		]
	var out := []
	for w in wedges:
		var poly := PackedVector2Array()
		for q: Vector2 in w[0]:
			poly.push_back(c + u * q.x + v * q.y)
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		for piece in Geometry2D.intersect_polygons(ring, poly):
			if piece.size() >= 3:
				out.push_back([piece, w[1]])
	return out


## True if the point lies on the outline of the ring.
static func _on_ring(p: Vector2, ring: PackedVector2Array) -> bool:
	for i in ring.size():
		if Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_to(p) < 0.02:
			return true
	return false


## The surface that carries a facade material class.
static func _class_surface(cls: String) -> String:
	return {"timber": "timber", "timber_v": "timber_v", "render": "plaster", "brick": "brick",
			"concrete": "concrete", "steel": "steel", "panel": "panel"}.get(cls, "plaster")


## Material class and colour of a building's described front (its largest zone), or {}.
func _facade_style(id: String) -> Dictionary:
	var best := {}
	var best_h := 0.0
	for key: String in d.facade_elements:
		if not key.begins_with(id + "/"):
			continue
		for z in d.facade_elements[key].get("zones", []):
			var h: float = float(z["y1"]) - float(z["y0"])
			if h > best_h:
				best_h = h
				best = {"class": z["class"], "color": Color(z["albedo"][0], z["albedo"][1], z["albedo"][2])}
	return best


## A wall described from its road photo (data/facade_elements.json, docs/facade-review.md)
## and built WITHOUT the photo: bands of cladding, render, brick or panels in the
## colour estimated from the photo; windows and doors as assemblies (reveal, frame,
## glazing bars, pane with the window shader, casing and sill; door leaf with
## panels or glass) at the read positions; canopies, awnings, balconies, steps and
## railings as geometry; loose things as props. Only signs and murals keep an
## image: a sign is an image. GENERATED: every depth, and pane layouts marked so.
func _photo_wall(surf: Dictionary, ph: Soup, a: Vector2, bb: Vector2, low: float, top_y: float, nrm: Vector2,
		photo: Dictionary, wall: Dictionary, ground_c: float, bi: int,
		ya_true: float, yb_true: float, roof: Soup, roof_col: Color, ridge_y: float, rec: Dictionary) -> void:
	var elements: Array = wall["elements"]
	var zones: Array = wall["zones"]
	var trim_col := Color(wall["trim"][0], wall["trim"][1], wall["trim"][2])
	var pa := Vector2(photo["a"][0], photo["a"][1])
	var pb := Vector2(photo["b"][0], photo["b"][1])
	var wall_len := pa.distance_to(pb)
	var dir := (pb - pa) / wall_len
	var base: float = ground_c + float(photo["y0"])
	var wall_h: float = float(photo["y1"]) - float(photo["y0"])
	var rc: Array = photo["rect"]
	var n3 := Vector3(nrm.x, 0, nrm.y)
	var pt := func(x: float, y: float, out: float) -> Vector3:
		var q := pa + dir * x + nrm * out
		return Vector3(q.x, base + y, q.y)
	var uv := func(x: float, y: float) -> Vector2:
		return Vector2(float(rc[0]) + clampf(x / wall_len, 0.0, 1.0) * float(rc[2]),
				float(rc[1]) + clampf((wall_h - y) / wall_h, 0.0, 1.0) * float(rc[3]))
	var xa := minf((a - pa).dot(dir), (bb - pa).dot(dir))
	var xb := maxf((a - pa).dot(dir), (bb - pa).dot(dir))
	var y_lo := low - base
	var y_hi := top_y - base
	var xs := [xa, xb]
	var ys := [y_lo, y_hi]
	for z in zones:
		if float(z["y0"]) > y_lo + 0.05 and float(z["y0"]) < y_hi - 0.05:
			ys.push_back(float(z["y0"]))
	var zone_at := func(y: float) -> Dictionary:
		for z in zones:
			if y >= float(z["y0"]) and y < float(z["y1"]):
				return z
		return zones[zones.size() - 1] if y >= float(zones[zones.size() - 1]["y0"]) else zones[0]
	# Above the level top the wall may go on as a gable end (the sloping remainder
	# built by the caller) or as a front gable (element kind "gable"). Openings up
	# there are set on the surface instead of cut into it.
	var xa_a := (a - pa).dot(dir)
	var xb_b := (bb - pa).dot(dir)
	var gables := []
	for e in elements:
		if e["kind"] == "gable":
			if _multi and e.get("to_ridge", false):
				continue  # a cross wing drawn as a gable: the building now has real volumes
			var gm: float = (float(e["x0"]) + float(e["x1"])) * 0.5
			if gm >= xa and gm < xb:
				var half: float = (float(e["x1"]) - float(e["x0"])) * 0.5
				var rise: float = float(e.get("rise", half * 0.84))
				if e.get("to_ridge", false):  # a cross wing: its ridge is about as high as the main one
					rise = clampf((ridge_y - base - y_hi) * 0.94, half * 0.7, half * 1.8)
				gables.push_back({"x0": float(e["x0"]), "x1": float(e["x1"]), "mid": gm, "half": half,
						"rise": rise, "arch": bool(e.get("arch", false)), "box": bool(e.get("box", false)), "e": e})
	var top_at := func(x: float) -> float:
		var t := clampf((x - xa_a) / (xb_b - xa_a), 0.0, 1.0) if absf(xb_b - xa_a) > 0.01 else 0.0
		var y := lerpf(ya_true, yb_true, t) - base
		for g in gables:
			if x > g["x0"] and x < g["x1"]:
				var q: float = absf(x - g["mid"]) / g["half"]
				y = maxf(y, y_hi + g["rise"] * (1.0 if g["box"] else (sqrt(maxf(0.0, 1.0 - q * q)) if g["arch"] else 1.0 - q)))
		return y
	var holes := []
	var dropped := 0
	for e in elements:
		if not (e["kind"] in ["window", "door"]):
			continue
		var cx: float = (float(e["x0"]) + float(e["x1"])) * 0.5
		if cx < xa or cx >= xb:
			continue
		var h := {"x0": clampf(float(e["x0"]), xa, xb), "x1": clampf(float(e["x1"]), xa, xb),
				"y0": clampf(float(e["y0"]), y_lo, y_hi), "y1": clampf(float(e["y1"]), y_lo, y_hi), "e": e, "proud": false}
		if float(e["y1"]) > y_hi + 0.3:
			if float(e["y1"]) > maxf(top_at.call(float(e["x0"]) + 0.1), top_at.call(float(e["x1"]) - 0.1)) + 0.25:
				dropped += 1  # no wall there under the roof as built
				continue
			h["y0"] = float(e["y0"])
			h["y1"] = float(e["y1"])
			h["proud"] = true
		if h["x1"] - h["x0"] < 0.15 or h["y1"] - h["y0"] < 0.15:
			continue
		holes.push_back(h)
		if h["proud"]:
			continue
		for k in ["x0", "x1"]:
			xs.push_back(h[k])
		for k in ["y0", "y1"]:
			ys.push_back(h[k])
	if OS.has_environment("TOFTE_DEBUG_WALLS"):
		var want := 0
		for e in elements:
			if e["kind"] in ["window", "door"] and (float(e["x0"]) + float(e["x1"])) * 0.5 >= xa and (float(e["x0"]) + float(e["x1"])) * 0.5 < xb:
				want += 1
		print("WALL %s/%d x %.1f..%.1f y %.1f..%.1f openings %d of %d, dropped %d, gables %d" % [d.buildings[bi]["id"], int(photo["edge"]), xa, xb, y_lo, y_hi, holes.size(), want, dropped, gables.size()])
	for g in gables:
		if g["e"].get("window", false):  # a window seen in the gable, set in its middle (GENERATED size)
			var gw: float = minf(g["half"] * 0.42, 0.9)
			holes.push_back({"x0": g["mid"] - gw, "x1": g["mid"] + gw, "y0": y_hi + g["rise"] * 0.22, "y1": y_hi + g["rise"] * 0.58,
					"e": {"kind": "window", "layout": {"cols": 2, "rows": 1, "t_post": true}}, "proud": true})
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var y0: float = ys[j]
			var y1: float = ys[j + 1]
			if x1 - x0 < 0.005 or y1 - y0 < 0.005:
				continue
			var mx := (x0 + x1) * 0.5
			var my := (y0 + y1) * 0.5
			var open := false
			for h in holes:
				if not h["proud"] and mx > h["x0"] and mx < h["x1"] and my > h["y0"] and my < h["y1"]:
					open = true
			if open:
				continue
			var z: Dictionary = zone_at.call(my)
			var cls: String = z["class"]
			var zc := Color(z["albedo"][0], z["albedo"][1], z["albedo"][2])
			var f0 := clampf((y0 - y_lo) / maxf(y_hi - y_lo, 0.1), 0.0, 1.0) * 0.5
			var f1 := clampf((y1 - y_lo) / maxf(y_hi - y_lo, 0.1), 0.0, 1.0) * 0.5
			var wy0 := base + y0
			var wy1 := base + y1
			var u0 := Vector2(x0, -wy0) * WALL_UV
			var u1 := Vector2(x1, -wy0) * WALL_UV
			var u2 := Vector2(x1, -wy1) * WALL_UV
			var u3 := Vector2(x0, -wy1) * WALL_UV
			if cls == "timber_v":  # the boards stand upright: the board texture turned a quarter
				u0 = Vector2(u0.y, u0.x)
				u1 = Vector2(u1.y, u1.x)
				u2 = Vector2(u2.y, u2.x)
				u3 = Vector2(u3.y, u3.x)
			(surf[_class_surface(cls)] as Soup).quad_v(pt.call(x0, y0, 0.0), pt.call(x1, y0, 0.0), pt.call(x1, y1, 0.0),
					pt.call(x0, y1, 0.0), n3, Color(zc.r, zc.g, zc.b, f0), Color(zc.r, zc.g, zc.b, f1), u0, u1, u2, u3)
	var tr: Soup = surf["trim"]
	# joints of panel cladding and battens of upright boards, as thin raised strips
	for z in zones:
		var zy0 := maxf(float(z["y0"]), y_lo)
		var zy1 := minf(float(z["y1"]), y_hi)
		if zy1 - zy0 < 0.3 or not (z["class"] in ["panel", "timber_v"]):
			continue
		var zc := Color(z["albedo"][0], z["albedo"][1], z["albedo"][2])
		var step := 1.2 if z["class"] == "panel" else 0.6
		var wdt := 0.012 if z["class"] == "panel" else 0.04
		var lc := zc.darkened(0.45) if z["class"] == "panel" else zc.lightened(0.06)
		var x := ceilf(xa / step) * step
		while x < xb:
			var clear := true
			for h in holes:
				if not h["proud"] and x > h["x0"] - 0.05 and x < h["x1"] + 0.05 and zy1 > h["y0"] and zy0 < h["y1"]:
					clear = false
			if clear:
				tr.quad(pt.call(x - wdt * 0.5, zy0, 0.012), pt.call(x + wdt * 0.5, zy0, 0.012), pt.call(x + wdt * 0.5, zy1, 0.012),
						pt.call(x - wdt * 0.5, zy1, 0.012), n3, lc)
			x += step
	for h in holes:
		var e: Dictionary = h["e"]
		var x0: float = h["x0"]
		var x1: float = h["x1"]
		var y0: float = h["y0"]
		var y1: float = h["y1"]
		var is_door: bool = e["kind"] == "door"
		var shop: bool = e.get("style", "") == "shop"
		var z: Dictionary = zone_at.call((y0 + y1) * 0.5)
		var zc := Color(z["albedo"][0], z["albedo"][1], z["albedo"][2])
		var boards: bool = z["class"] in ["timber", "timber_v"]
		var r: float = float(e.get("recess", 0.14 if is_door else (0.06 if shop else 0.09)))
		if h["proud"]:
			r = -0.03  # on the surface of the gable, not cut into it
		# frame colour: as seen in the photo where it was read (BY EYE), else the trim colour
		var fc := trim_col if boards else (Color(0.16, 0.17, 0.19) if shop or z["class"] == "panel" else trim_col)
		if e.has("frame"):
			fc = Color(e["frame"][0], e["frame"][1], e["frame"][2])
		elif wall.has("frame"):
			fc = Color(wall["frame"][0], wall["frame"][1], wall["frame"][2])
		var d3 := Vector3(dir.x, 0, dir.y)
		# reveals
		var rv := fc.darkened(0.12) if boards else zc.darkened(0.15)
		if not h["proud"]:
			tr.quad(pt.call(x0, y0, 0.0), pt.call(x0, y0, -r), pt.call(x0, y1, -r), pt.call(x0, y1, 0.0), d3, rv)
			tr.quad(pt.call(x1, y0, 0.0), pt.call(x1, y0, -r), pt.call(x1, y1, -r), pt.call(x1, y1, 0.0), -d3, rv)
			tr.quad(pt.call(x0, y1, 0.0), pt.call(x1, y1, 0.0), pt.call(x1, y1, -r), pt.call(x0, y1, -r), Vector3.DOWN, rv.darkened(0.2))
			tr.quad(pt.call(x0, y0, 0.0), pt.call(x1, y0, 0.0), pt.call(x1, y0, -r), pt.call(x0, y0, -r), Vector3.UP, rv)
		# casing boards on clad walls; a sill under windows
		if boards:
			var cw := 0.10
			for q in [[x0 - cw, x0, y0, y1 + cw], [x1, x1 + cw, y0, y1 + cw], [x0, x1, y1, y1 + cw]]:
				_box(tr, PackedVector2Array([pa + dir * q[0], pa + dir * q[1], pa + dir * q[1] + nrm * 0.035, pa + dir * q[0] + nrm * 0.035]),
						base + q[2], base + q[3], fc, fc)
		if not is_door:
			_box(tr, PackedVector2Array([pa + dir * (x0 - 0.08), pa + dir * (x1 + 0.08), pa + dir * (x1 + 0.08) + nrm * 0.07,
					pa + dir * (x0 - 0.08) + nrm * 0.07]), base + y0 - 0.05, base + y0, fc, fc)
		var back := -r + 0.012
		var bar := func(bx0: float, bx1: float, by0: float, by1: float, col: Color) -> void:
			tr.quad(pt.call(bx0, by0, back), pt.call(bx1, by0, back), pt.call(bx1, by1, back), pt.call(bx0, by1, back), n3, col)
		var glazed: bool = not is_door or bool(e.get("glazed", false))
		if glazed:
			var ws := bi * 131 + int(x0 * 17.0) + int(y0 * 5.0)
			(surf["glass_blue" if wall.get("glass", "") == "blue" else "glass"] as Soup).quad(pt.call(x0, y0, -r), pt.call(x1, y0, -r), pt.call(x1, y1, -r), pt.call(x0, y1, -r), n3,
					Color(0.5, 0.5, 1.0) if shop or is_door else Color(_rnd(ws, 61), _rnd(ws, 67), 0.0),
					Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
			var fw := 0.07 if shop or is_door else 0.055
			bar.call(x0, x0 + fw, y0, y1, fc)
			bar.call(x1 - fw, x1, y0, y1, fc)
			bar.call(x0, x1, y0, y0 + fw, fc)
			bar.call(x0, x1, y1 - fw, y1, fc)
			var cols: int = int(e.get("layout", {}).get("cols", 2 if is_door and x1 - x0 > 1.4 else 1))
			for k in range(1, cols):
				var mx := lerpf(x0, x1, float(k) / cols)
				bar.call(mx - fw * 0.5, mx + fw * 0.5, y0, y1, fc)
			var rows: int = int(e.get("layout", {}).get("rows", 1))
			for k in range(1, rows):
				var my2 := lerpf(y0, y1, float(k) / rows)
				bar.call(x0, x1, my2 - fw * 0.5, my2 + fw * 0.5, fc)
			if bool(e.get("layout", {}).get("t_post", false)):
				bar.call(x0, x1, y0 + (y1 - y0) * 0.68, y0 + (y1 - y0) * 0.68 + fw, fc)
			if is_door:
				bar.call(x0, x1, y0, y0 + 0.22, fc)  # kick rail
		else:
			var dc := Color(e["color"][0], e["color"][1], e["color"][2]) if e.has("color") else Color(0.3, 0.3, 0.32)
			tr.quad(pt.call(x0, y0, -r), pt.call(x1, y0, -r), pt.call(x1, y1, -r), pt.call(x0, y1, -r), n3, dc)
			var dw := x1 - x0
			var dh := y1 - y0
			for pnl in [[0.12, 0.10, 0.45], [0.12, 0.52, 0.90]]:  # two raised panels per leaf (GENERATED)
				bar.call(x0 + dw * pnl[0], x1 - dw * pnl[0], y0 + dh * pnl[1], y0 + dh * pnl[2], dc.lightened(0.08))
		if is_door:
			bar.call(x1 - 0.16, x1 - 0.10, y0 + 0.95, y0 + 1.10, Color(0.75, 0.75, 0.73))  # handle
	var trim_s: Soup = surf["trim"]
	# Front gables (a cross gable or an arched gable standing on this wall): the
	# gable wall in the wall's top material, a small roof running back into the
	# main roof, and bargeboards. Presence and place are from the photo; the rise
	# and how far back the roof runs are GENERATED.
	for g in gables:
		var tz: Dictionary = zone_at.call(y_hi - 0.05)
		var tcol := Color(tz["albedo"][0], tz["albedo"][1], tz["albedo"][2])
		var gs: Soup = surf[_class_surface(tz["class"])]
		var prof := []
		if g["arch"]:
			for k in 13:
				var ang := PI * float(k) / 12.0
				prof.push_back(Vector2(g["mid"] - cos(ang) * g["half"], y_hi + sin(ang) * g["rise"]))
		elif g["box"]:  # a flat-roofed box dormer
			prof = [Vector2(g["x0"], y_hi), Vector2(g["x0"], y_hi + g["rise"]), Vector2(g["x1"], y_hi + g["rise"]), Vector2(g["x1"], y_hi)]
		else:
			prof = [Vector2(g["x0"], y_hi), Vector2(g["mid"], y_hi + g["rise"]), Vector2(g["x1"], y_hi)]
		var depth: float = float(g["e"].get("depth", 4.0))
		var over := 0.28
		for k in prof.size() - 1:
			var p0: Vector2 = prof[k]
			var p1: Vector2 = prof[k + 1]
			gs.tri(pt.call(g["mid"], y_hi, 0.0), pt.call(p0.x, p0.y, 0.0), pt.call(p1.x, p1.y, 0.0), n3,
					Color(tcol.r, tcol.g, tcol.b, 0.5), Vector2(g["mid"], -y_hi) * WALL_UV, Vector2(p0.x, -p0.y) * WALL_UV, Vector2(p1.x, -p1.y) * WALL_UV)
			var sn := Vector2(-(p1.y - p0.y), p1.x - p0.x).normalized()
			var want := Vector3(dir.x * sn.x, sn.y, dir.y * sn.x)
			var sl := p0.distance_to(p1)
			if absf(p1.x - p0.x) < 0.01:  # the cheek of a box dormer: wall, not roof
				gs.quad(pt.call(p0.x, p0.y, 0.0), pt.call(p1.x, p1.y, 0.0), pt.call(p1.x, p1.y, -depth), pt.call(p0.x, p0.y, -depth),
						want, Color(tcol.r, tcol.g, tcol.b, 1.0))
				continue
			roof.quad(pt.call(p0.x, p0.y + 0.10, over), pt.call(p1.x, p1.y + 0.10, over), pt.call(p1.x, p1.y + 0.10, -depth),
					pt.call(p0.x, p0.y + 0.10, -depth), want, roof_col,
					Vector2(0, 0), Vector2(0, sl) * ROOF_UV, Vector2(depth + over, sl) * ROOF_UV, Vector2(depth + over, 0) * ROOF_UV)
			var bc := Color(wall["barge"][0], wall["barge"][1], wall["barge"][2]) if wall.has("barge") else trim_col
			trim_s.quad(pt.call(p0.x, p0.y - 0.12, over), pt.call(p1.x, p1.y - 0.12, over), pt.call(p1.x, p1.y + 0.10, over),
					pt.call(p0.x, p0.y + 0.10, over), n3, bc)
			trim_s.quad(pt.call(p0.x, p0.y - 0.12, over), pt.call(p1.x, p1.y - 0.12, over), pt.call(p1.x, p1.y - 0.12, 0.0),
					pt.call(p0.x, p0.y - 0.12, 0.0), -want, bc.darkened(0.15))
	for e in elements:
		var kind: String = e["kind"]
		if kind in ["window", "door", "erase", "gable"]:
			continue
		if kind == "patch":  # a field of another material on the wall (brick pier, panel field), 2 cm proud
			if float(e["x0"]) >= xa and float(e["x0"]) < xb:
				var pc := Color(e["color"][0], e["color"][1], e["color"][2], 1.0)
				var py0: float = maxf(float(e["y0"]), y_lo)
				var py1: float = minf(float(e["y1"]), y_hi)
				(surf[_class_surface(String(e["class"]))] as Soup).quad(pt.call(e["x0"], py0, 0.02), pt.call(e["x1"], py0, 0.02),
						pt.call(e["x1"], py1, 0.02), pt.call(e["x0"], py1, 0.02), n3, pc,
						Vector2(float(e["x0"]), -py0) * WALL_UV, Vector2(float(e["x1"]), -py0) * WALL_UV,
						Vector2(float(e["x1"]), -py1) * WALL_UV, Vector2(float(e["x0"]), -py1) * WALL_UV)
			continue
		if kind == "lettering":  # letters fixed to the wall or the glass; the scene writes them
			if float(e["x0"]) >= xa and float(e["x0"]) < xb:
				if not rec.has("letterings"):
					rec["letterings"] = []
				rec["letterings"].append({"p": pt.call((float(e["x0"]) + float(e["x1"])) * 0.5, (float(e["y0"]) + float(e["y1"])) * 0.5, 0.03),
						"n": n3, "w": float(e["x1"]) - float(e["x0"]), "h": float(e["y1"]) - float(e["y0"]),
						"text": String(e["text"]), "color": e["color"]})
			continue
		var ex: float = float(e.get("x0", e.get("x", 0.0)))
		if ex < xa or ex >= xb:
			continue  # belongs to another piece of this wall
		var col := Color(e["color"][0], e["color"][1], e["color"][2]) if e.has("color") else Color(0.5, 0.5, 0.5)
		if kind == "sign" or kind == "relief":
			var so: float = float(e.get("stand_off", 0.10))
			var x0: float = e["x0"]
			var x1: float = e["x1"]
			var y0: float = e["y0"]
			var y1: float = e["y1"]
			ph.quad(pt.call(x0, y0, so), pt.call(x1, y0, so), pt.call(x1, y1, so), pt.call(x0, y1, so), n3, Color(1, 1, 1),
					uv.call(x0, y0), uv.call(x1, y0), uv.call(x1, y1), uv.call(x0, y1))
			var q0 := pa + dir * x0
			var q1 := pa + dir * x1
			_box_walls(trim_s, PackedVector2Array([q0, q1, q1 + nrm * (so - 0.005), q0 + nrm * (so - 0.005)]),
					(q0 + q1) * 0.5 + nrm * so * 0.5, base + y0, base + y1, Color(0.15, 0.15, 0.16))
		elif kind == "steps":
			var q0 := pa + dir * float(e["x0"])
			var q1 := pa + dir * float(e["x1"])
			var dp: float = float(e.get("depth", 1.0))
			var n_steps := maxi(1, int(round(float(e["top"]) / 0.17)))
			for k in n_steps:
				var reach := dp * float(n_steps - k) / float(n_steps) if n_steps > 1 else dp
				if e.get("landing", false) and k == n_steps - 1:
					reach = dp * 0.6
				_box(surf["concrete"], PackedVector2Array([q0, q1, q1 + nrm * reach, q0 + nrm * reach]),
						base - 1.0, base + float(e.get("y0", 0.0)) + (float(e["top"]) - float(e.get("y0", 0.0))) * float(k + 1) / float(n_steps),
						Color(0.72, 0.72, 0.70), Color(0.72, 0.72, 0.70))
			if e.get("rail", false):
				for q: Vector2 in [q0, q1]:
					_rail(trim_s, q + nrm * 0.05, q + nrm * dp, base + float(e["top"]), base + float(e.get("y0", 0.0)) + 0.1, 0.9,
							Color(0.15, 0.15, 0.16))
		elif kind == "canopy":
			var q0 := pa + dir * float(e["x0"])
			var q1 := pa + dir * float(e["x1"])
			var dp: float = float(e.get("depth", 1.2))
			_box(trim_s, PackedVector2Array([q0, q1, q1 + nrm * dp, q0 + nrm * dp]), base + float(e["y"]),
					base + float(e["y"]) + float(e.get("thick", 0.15)), col, col.darkened(0.2))
			var under := pa + dir * float(e["x0"])
			trim_s.quad(pt.call(e["x0"], e["y"], 0.0), pt.call(e["x1"], e["y"], 0.0), pt.call(e["x1"], e["y"], dp),
					pt.call(e["x0"], e["y"], dp), Vector3.DOWN, col.darkened(0.35))
			for px in e.get("posts", []):
				var pp: Vector2 = pa + dir * float(px) + nrm * (dp - 0.1)
				_box(trim_s, _ngon(pp, 0.06, 6), base - 0.5, base + float(e["y"]), col, col)
		elif kind == "awning":
			var dp: float = float(e.get("depth", 1.0))
			for want in [Vector3(nrm.x, 1.5, nrm.y), Vector3(-nrm.x, -1.5, -nrm.y)]:
				trim_s.quad(pt.call(e["x0"], e["y0"], dp), pt.call(e["x1"], e["y0"], dp), pt.call(e["x1"], e["y1"], 0.04),
						pt.call(e["x0"], e["y1"], 0.04), want, col if want.y > 0 else col.darkened(0.4))
			trim_s.quad(pt.call(e["x0"], float(e["y0"]) - 0.18, dp), pt.call(e["x1"], float(e["y0"]) - 0.18, dp),
					pt.call(e["x1"], e["y0"], dp), pt.call(e["x0"], e["y0"], dp), n3, col.darkened(0.1))
		elif kind == "prop":
			var g := pa + dir * float(e["x"]) + nrm * float(e["out"])
			_prop(surf["prop_blocks"], String(e["type"]), g, d.ground(g.x, g.y) + float(e.get("up", 0.0)), dir, nrm, e, col)
		elif kind == "rail":
			_rail(trim_s, pa + dir * float(e["x0"]) + nrm * float(e.get("out", 1.0)),
					pa + dir * float(e["x1"]) + nrm * float(e.get("out1", e.get("out", 1.0))),
					base + float(e.get("y", 0.0)), base + float(e.get("y1", e.get("y", 0.0))), float(e.get("h", 0.95)), col)
		elif kind == "balcony":
			var q0 := pa + dir * float(e["x0"])
			var q1 := pa + dir * float(e["x1"])
			var dp: float = float(e.get("depth", 1.3))
			var by: float = base + float(e["y"])
			var bh: float = float(e.get("h", 1.0))
			_box(trim_s, PackedVector2Array([q0, q1, q1 + nrm * dp, q0 + nrm * dp]), by - 0.16, by, Color(0.7, 0.7, 0.68), Color(0.6, 0.6, 0.58))
			trim_s.quad(pt.call(e["x0"], float(e["y"]) - 0.16, 0.0), pt.call(e["x1"], float(e["y"]) - 0.16, 0.0),
					pt.call(e["x1"], float(e["y"]) - 0.16, dp), pt.call(e["x0"], float(e["y"]) - 0.16, dp), Vector3.DOWN, Color(0.55, 0.55, 0.53))
			for seg in [[q0 + nrm * dp, q1 + nrm * dp], [q0, q0 + nrm * dp], [q1, q1 + nrm * dp]]:
				var s0: Vector2 = seg[0]
				var s1: Vector2 = seg[1]
				var sn := (s1 - s0).normalized()
				var so := Vector2(-sn.y, sn.x) * 0.025
				_box(trim_s, PackedVector2Array([s0 - so, s1 - so, s1 + so, s0 + so]), by + 0.08, by + bh, col, col.darkened(0.1))
			for px in e.get("posts", []):
				var pp: Vector2 = pa + dir * float(px) + nrm * (dp - 0.06)
				_box(trim_s, _ngon(pp, 0.05, 6), base - 0.5, by - 0.16, col, col)
		elif kind == "porch_glass":
			# a glazed gable roof standing out from the wall, on a steel frame
			var xm: float = (float(e["x0"]) + float(e["x1"])) * 0.5
			var dp: float = float(e.get("depth", 2.0))
			var y0: float = e["y"]
			var y1: float = y0 + float(e.get("rise", 1.5))
			for sx in [float(e["x0"]), float(e["x1"])]:
				for want in [Vector3(signf(sx - xm) * dir.x, 1.0, signf(sx - xm) * dir.y), Vector3(-signf(sx - xm) * dir.x, -1.0, -signf(sx - xm) * dir.y)]:
					(surf["glass_clear"] as Soup).quad(pt.call(sx, y0, 0.05), pt.call(sx, y0, dp), pt.call(xm, y1, dp), pt.call(xm, y1, 0.05),
							want, Color(0.75, 0.88, 0.90))
				for gk in range(1, 4):  # glazing bars up the slope
					var go := 0.05 + (dp - 0.05) * float(gk) / 4.0
					var g0: Vector3 = pt.call(sx, y0, go)
					var g1: Vector3 = pt.call(xm, y1, go)
					var gw := Vector3(nrm.x, 0, nrm.y) * 0.015
					trim_s.quad(g0 - gw, g0 + gw, g1 + gw, g1 - gw, Vector3.UP, col)
				for o in [0.05, dp]:
					var r0: Vector3 = pt.call(sx, y0, o)
					var r1: Vector3 = pt.call(xm, y1, o)
					var w3 := Vector3(nrm.x, 0, nrm.y) * 0.03
					for want in [Vector3.UP, Vector3.DOWN]:
						trim_s.quad(r0 - w3, r0 + w3, r1 + w3, r1 - w3, want, col)
				var pp: Vector2 = pa + dir * sx + nrm * (dp - 0.05)
				_box(trim_s, _ngon(pp, 0.05, 6), base - 0.5, base + y0, col, col)
			var e0: Vector3 = pt.call(xm, y1, 0.05)
			var e1: Vector3 = pt.call(xm, y1, dp)
			var up3 := Vector3(dir.x, 0, dir.y) * 0.03
			trim_s.quad(e0 - up3, e0 + up3, e1 + up3, e1 - up3, Vector3.UP, col)
			trim_s.quad(pt.call(e["x0"], y0, dp), pt.call(e["x1"], y0, dp), pt.call(e["x1"], y0 + 0.06, dp), pt.call(e["x0"], y0 + 0.06, dp), n3, col)
		elif kind == "extension":
			# a part of the building standing out from the wall: its front carries the photo
			var q0 := pa + dir * float(e["x0"])
			var q1 := pa + dir * float(e["x1"])
			var dp: float = float(e.get("depth", 1.5))
			var y0: float = float(e.get("y0", y_lo))
			var y1: float = e["y1"]
			trim_s.quad(pt.call(e["x0"], y0, dp), pt.call(e["x1"], y0, dp), pt.call(e["x1"], y1, dp), pt.call(e["x0"], y1, dp), n3, col)
			_box_walls(trim_s, PackedVector2Array([q0 + nrm * (dp - 0.005), q0]), (q0 + q1) * 0.5, base + y0, base + y1, col)
			_box_walls(trim_s, PackedVector2Array([q1, q1 + nrm * (dp - 0.005)]), (q0 + q1) * 0.5, base + y0, base + y1, col)
			trim_s.quad(pt.call(e["x0"], y1, 0.0), pt.call(e["x1"], y1, 0.0), pt.call(e["x1"], y1, dp + 0.1), pt.call(e["x0"], y1, dp + 0.1),
					Vector3.UP, Color(0.22, 0.22, 0.24))
			_box(surf["prop_blocks"], PackedVector2Array([q0, q1, q1 + nrm * dp, q0 + nrm * dp]), base + y0, base + y1, col, col)
		elif kind == "top":
			pass  # the wall top from the photo: kept in the data, the wall is built to the roof


## A railing from p0 (foot height y0) to p1 (foot height y1): posts, top and mid rail.
func _rail(s: Soup, p0: Vector2, p1: Vector2, y0: float, y1: float, h: float, col: Color) -> void:
	var len := p0.distance_to(p1)
	if len < 0.1:
		return
	var dr := (p1 - p0) / len
	var sd := Vector2(-dr.y, dr.x) * 0.02
	var n := maxi(1, int(ceil(len / 1.3)))
	for i in n + 1:
		var q := p0.lerp(p1, float(i) / n)
		var yq := lerpf(y0, y1, float(i) / n)
		_box(s, _ngon(q, 0.022, 5), yq - 0.1, yq + h, col, col)
	for rh in [h, h * 0.5]:
		for want in [Vector3(sd.x, 0, sd.y).normalized(), Vector3(-sd.x, 0, -sd.y).normalized()]:
			s.quad(Vector3(p0.x, y0 + rh - 0.03, p0.y), Vector3(p1.x, y1 + rh - 0.03, p1.y), Vector3(p1.x, y1 + rh + 0.02, p1.y),
					Vector3(p0.x, y0 + rh + 0.02, p0.y), want, col)


## A loose thing in front of a building, seen in the road photo: recorded as an
## instance of a generic model (src/world/prop_meshes.gd), with a box for collision.
## Type, place and colour are read from the photo; the shape is GENERATED.
func _prop(blocks: Soup, type: String, g: Vector2, y: float, dir: Vector2, nrm: Vector2, e: Dictionary, col: Color) -> void:
	var scale := Vector3.ONE
	var half := Vector2(0.3, 0.3)
	var bh := 0.9
	match type:
		"parasol":
			scale = Vector3(float(e.get("r", 1.4)) / 1.4, float(e.get("h", 2.5)) / 2.5, float(e.get("r", 1.4)) / 1.4)
			half = Vector2(0.28, 0.28)
		"table":
			scale = Vector3(float(e.get("r", 0.4)) / 0.4, 1.0, float(e.get("r", 0.4)) / 0.4)
			half = Vector2(0.35, 0.35)
			bh = 0.74
		"chair":
			half = Vector2(0.2, 0.2)
			bh = 0.5
		"bench":
			scale = Vector3(float(e.get("w", 1.6)) / 1.6, 1.0, 1.0)
			half = Vector2(float(e.get("w", 1.6)) * 0.5, 0.22)
			bh = 0.5
		"urn":
			var k: float = float(e.get("h", 0.55)) / 0.55
			scale = Vector3(k, k, k)
		"crate":
			scale = Vector3(float(e.get("w", 1.0)), float(e.get("h", 0.6)), float(e.get("d", 0.6)))
			half = Vector2(scale.x * 0.5, scale.z * 0.5)
			bh = scale.y
		"post", "flagpole":
			scale = Vector3(1.0, float(e.get("h", 7.0 if type == "flagpole" else 1.0)) / (7.0 if type == "flagpole" else 1.0), 1.0)
			half = Vector2(0.08, 0.08)
			bh = 2.0
		"bikerack":
			half = Vector2(1.0, 0.35)
	var face: float = float(e.get("face", 1.0))  # -1 turns the thing to look at the wall
	_props.push_back({"type": type, "pos": Vector3(g.x, y, g.y), "yaw": atan2(nrm.x * face, nrm.y * face) + deg_to_rad(float(e.get("turn", 0.0))),
			"scale": scale, "color": col})
	_box(blocks, PackedVector2Array([g - dir * half.x - nrm * half.y, g + dir * half.x - nrm * half.y,
			g + dir * half.x + nrm * half.y, g - dir * half.x + nrm * half.y]), y, y + bh, col, col)


## A mansard roof on a footprint: a steep lower slope from the eave on every side
## up to a nearly flat top, with a cornice at the eave and dormers on the long
## sides. The eave and top heights are measured; slope angle, dormer size and
## spacing are GENERATED after the road photos.
func _mansard_roof(surf: Dictionary, ring: PackedVector2Array, eave_y: float, top: float, roof: Soup, seed_: int) -> void:
	var trim_s: Soup = surf["trim"]
	var rise := top - 0.15 - eave_y
	var inset := rise / tan(deg_to_rad(66.0))
	var inner := PackedVector2Array()
	var best := 0.0
	for g: PackedVector2Array in Geometry2D.offset_polygon(ring, -inset, Geometry2D.JOIN_MITER):
		if absf(_area(g)) > best:
			best = absf(_area(g))
			inner = g
	var col := Color(0.62, 0.62, 0.64)
	if inner.size() != ring.size():
		inner = ring  # the footprint is too narrow for the slope: a flat lid
	else:
		# pair each outline corner with the nearest corner of the top outline
		var start := 0
		for j in inner.size():
			if inner[j].distance_to(ring[0]) < inner[start].distance_to(ring[0]):
				start = j
		var dirn := 1 if inner[(start + 1) % inner.size()].distance_to(ring[1]) \
				< inner[(start - 1 + inner.size()) % inner.size()].distance_to(ring[1]) else -1
		var n := ring.size()
		for i in n:
			var a := ring[i]
			var bb := ring[(i + 1) % n]
			var ia := inner[((start + dirn * i) % n + n) % n]
			var ib := inner[((start + dirn * (i + 1)) % n + n) % n]
			var e := bb - a
			var len := e.length()
			var nrm := Vector2(e.y, -e.x).normalized()
			if Geometry2D.is_point_in_polygon((a + bb) * 0.5 + nrm * 0.1, ring):
				nrm = -nrm
			var sl := sqrt(rise * rise + inset * inset)
			roof.quad(Vector3(a.x, eave_y, a.y), Vector3(bb.x, eave_y, bb.y), Vector3(ib.x, top - 0.15, ib.y),
					Vector3(ia.x, top - 0.15, ia.y), Vector3(nrm.x, 0.4, nrm.y), col,
					Vector2(0, sl) * ROOF_UV, Vector2(len, sl) * ROOF_UV, Vector2(len, 0) * ROOF_UV, Vector2(0, 0))
			# cornice
			_box(trim_s, PackedVector2Array([a - e.normalized() * 0.18, bb + e.normalized() * 0.18,
					bb + e.normalized() * 0.18 + nrm * 0.22, a - e.normalized() * 0.18 + nrm * 0.22]),
					eave_y - 0.22, eave_y + 0.04, TRIM, TRIM)
			# dormers
			var nd := int(len / 4.2)
			for k in nd:
				var m := a + e * ((k + 0.5) / nd)
				var ed := e.normalized()
				var w := 0.75
				var f0 := m - nrm * 0.30
				var back := minf(inset * 0.95, 2.0)
				var dy0 := eave_y + 0.25
				var dy1 := minf(dy0 + 1.75, top - 0.35)
				var box := PackedVector2Array([f0 - ed * w, f0 + ed * w, f0 + ed * w - nrm * back, f0 - ed * w - nrm * back])
				_box(trim_s, box, dy0 - 0.2, dy1, TRIM, Color(0.20, 0.20, 0.22))
				var roofbox := PackedVector2Array([f0 - ed * (w + 0.12) + nrm * 0.12, f0 + ed * (w + 0.12) + nrm * 0.12,
						f0 + ed * (w + 0.12) - nrm * back, f0 - ed * (w + 0.12) - nrm * back])
				_box(trim_s, roofbox, dy1, dy1 + 0.10, Color(0.20, 0.20, 0.22), Color(0.20, 0.20, 0.22))
				var g0 := f0 + nrm * 0.012
				var ws := seed_ * 19 + i * 7 + k
				surf["glass"].quad(Vector3(g0.x - ed.x * 0.5, dy0 + 0.25, g0.y - ed.y * 0.5), Vector3(g0.x + ed.x * 0.5, dy0 + 0.25, g0.y + ed.y * 0.5),
						Vector3(g0.x + ed.x * 0.5, dy1 - 0.2, g0.y + ed.y * 0.5), Vector3(g0.x - ed.x * 0.5, dy1 - 0.2, g0.y - ed.y * 0.5),
						Vector3(nrm.x, 0, nrm.y), Color(_rnd(ws, 61), _rnd(ws, 67), 0.0),
						Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	var idx := Geometry2D.triangulate_polygon(inner)
	var ty := top - 0.15 if inner != ring else eave_y
	for i in range(0, idx.size(), 3):
		roof.tri(Vector3(inner[idx[i]].x, ty, inner[idx[i]].y), Vector3(inner[idx[i + 1]].x, ty, inner[idx[i + 1]].y),
				Vector3(inner[idx[i + 2]].x, ty, inner[idx[i + 2]].y), Vector3.UP, col.darkened(0.2),
				inner[idx[i]] * ROOF_UV, inner[idx[i + 1]] * ROOF_UV, inner[idx[i + 2]] * ROOF_UV)


## GENERATED windows, doors, shop fronts, garage doors, porches, balconies and
## small fittings. Positions are invented. `wall_top` is the lowest point of the
## wall's top edge, `eave_y` the eave height. Small parts go to the "trim"
## surface, which is drawn but is not part of the collision mesh.
func _openings(surf: Dictionary, a: Vector2, b: Vector2, nrm: Vector2, floor_y: float, wall_top: float,
		type: String, seed_: int, door: bool, wall_col: Color, eave_y: float, bi: int) -> void:
	var len := a.distance_to(b)
	var along := (b - a) / len
	var plain: Soup = surf["trim"]
	var glass: Soup = surf["glass"]
	var trim := TRIM if wall_col.get_luminance() < 0.8 else Color(0.87, 0.87, 0.85)
	if _style_frame.a > 0.5:
		trim = Color(_style_frame.r, _style_frame.g, _style_frame.b)  # as on the building's described front
	var dark := Color(0.22, 0.23, 0.25)
	var n3 := Vector3(nrm.x, 0, nrm.y)
	var rect := func(s: Soup, centre: float, y0: float, y1: float, w: float, off: float, col: Color) -> void:
		var p0 := a + along * (centre - w * 0.5) + nrm * off
		var p1 := a + along * (centre + w * 0.5) + nrm * off
		s.quad(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y), n3, col,
				Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	var block := func(s: Soup, centre: float, y0: float, y1: float, w: float, depth: float, col: Color) -> void:
		var p0 := a + along * (centre - w * 0.5)
		var p1 := a + along * (centre + w * 0.5)
		_box(s, PackedVector2Array([p0, p1, p1 + nrm * depth, p0 + nrm * depth]), y0, y1, col, col)
	## An opening with real depth: the casing boards stand 7 cm proud of the wall
	## and the pane sits back between them; the sill is deeper and sloped off.
	var casing := func(centre: float, y0: float, w: float, h: float, col: Color, sill: bool) -> void:
		var cw := 0.11
		block.call(plain, centre, y0 + h, y0 + h + cw, w + 2.0 * cw, 0.07, col)
		block.call(plain, centre - (w + cw) * 0.5, y0, y0 + h, cw, 0.07, col)
		block.call(plain, centre + (w + cw) * 0.5, y0, y0 + h, cw, 0.07, col)
		if sill:
			block.call(plain, centre, y0 - 0.06, y0, w + 2.0 * cw + 0.06, 0.12, col)
			rect.call(plain, centre, y0 - 0.16, y0 - 0.06, w + 2.0 * cw, 0.02, col)
	var window := func(centre: float, y0: float, w: float, h: float, bars: int, transom: bool) -> void:
		# the pane's colour carries two random numbers for the window shader
		var ws := seed_ * 7 + int(centre * 13.0) + int(y0 * 5.0)
		rect.call(glass, centre, y0, y0 + h, w, 0.012, Color(_rnd(ws, 61), _rnd(ws, 67), 0.0))
		casing.call(centre, y0, w, h, trim, true)
		# sash: a thin frame inside the casing, glazing bars
		rect.call(plain, centre, y0, y0 + 0.045, w, 0.03, trim)
		rect.call(plain, centre, y0 + h - 0.045, y0 + h, w, 0.03, trim)
		for k in bars + 2:
			var bw := 0.045 if k == 0 or k == bars + 1 else 0.055
			var bx := centre - w * 0.5 + w * float(k) / float(bars + 1)
			bx = clampf(bx, centre - w * 0.5 + bw * 0.5, centre + w * 0.5 - bw * 0.5)
			rect.call(plain, bx, y0, y0 + h, bw, 0.03, trim)
		if transom:
			rect.call(plain, centre, y0 + h * 0.66, y0 + h * 0.66 + 0.05, w, 0.03, trim)
	var steps := func(centre: float, w: float) -> void:
		block.call(surf["concrete"], centre, floor_y - 1.4, floor_y - 0.02, w, 0.95, Color(0.8, 0.8, 0.78))
		block.call(surf["concrete"], centre, floor_y - 1.4, floor_y - 0.20, w + 0.3, 1.30, Color(0.8, 0.8, 0.78))

	if type == "outbuilding":
		if door and len > 3.2 and wall_top - floor_y > 2.3:
			var gw := minf(2.5, len - 0.8)
			var gc := wall_col.lightened(0.25) if wall_col.get_luminance() < 0.5 else wall_col.darkened(0.30)
			casing.call(len * 0.5, floor_y, gw, 2.08, trim, false)
			rect.call(plain, len * 0.5, floor_y, floor_y + 2.08, gw, 0.015, gc)
			for k in 4:  # panels: a raised field between grooves
				rect.call(plain, len * 0.5, floor_y + 0.06 + 0.5 * k, floor_y + 0.48 + 0.5 * k, gw - 0.12, 0.03, gc.lightened(0.06))
			rect.call(plain, len * 0.5, floor_y + 0.95, floor_y + 1.0, 0.22, 0.045, dark)
		elif len > 2.5 and wall_top - floor_y > 2.1 and _rnd(seed_, 3) < 0.35:
			window.call(len * 0.5, floor_y + 1.1, 0.8, 0.8, 1, false)
		return

	if type == "retail":
		if not door or len < 6.0 or wall_top - floor_y < 3.3:
			# side and back walls: a row of high windows per storey
			var nw := int((len - 2.0) / 4.5)
			for k in nw:
				var s := 0
				while floor_y + 1.9 + s * 3.4 + 1.3 < wall_top and s < 4:
					window.call((len - (nw - 1) * 4.5) * 0.5 + k * 4.5, floor_y + 1.9 + s * 3.4, 1.8, 0.9, 2, false)
					s += 1
			return
		# shop front: plinth, glazing band in dark frames, entrance, awning, plain sign board (no brand)
		var w := len - 2.0
		block.call(surf["concrete"], len * 0.5, floor_y - 0.3, floor_y + 0.25, w + 0.3, 0.06, Color(0.55, 0.55, 0.56))
		rect.call(glass, len * 0.5, floor_y + 0.25, floor_y + 2.65, w, 0.012, Color(0.5, 0.5, 1.0))
		casing.call(len * 0.5, floor_y + 0.25, w, 2.4, dark, false)
		var nb := maxi(1, int(w / 2.4))
		for k in range(1, nb):
			block.call(plain, len * 0.5 - w * 0.5 + w * float(k) / float(nb), floor_y + 0.25, floor_y + 2.65, 0.07, 0.05, dark)
		var dx := len * 0.5 - w * 0.5 + w * (float(nb / 2) + 0.5) / float(nb)
		rect.call(plain, dx, floor_y + 0.25, floor_y + 2.3, 0.05, 0.03, dark)          # double door meeting stile
		block.call(plain, dx - 0.12, floor_y + 1.0, floor_y + 1.4, 0.03, 0.06, Color(0.75, 0.76, 0.78))  # handles
		block.call(plain, dx + 0.12, floor_y + 1.0, floor_y + 1.4, 0.03, 0.06, Color(0.75, 0.76, 0.78))
		rect.call(plain, len * 0.5, floor_y + 2.95, floor_y + 3.75, w + 0.2, 0.05, Color(0.30, 0.31, 0.33))
		var aw := Color(0.46, 0.14, 0.12) if _rnd(bi, 83) < 0.5 else Color(0.16, 0.30, 0.22)
		var p0 := a + along * (len * 0.5 - w * 0.5)
		var p1 := a + along * (len * 0.5 + w * 0.5)
		var q0 := p0 + nrm * 1.2
		var q1 := p1 + nrm * 1.2
		plain.quad(Vector3(q0.x, floor_y + 2.45, q0.y), Vector3(q1.x, floor_y + 2.45, q1.y), Vector3(p1.x, floor_y + 2.9, p1.y),
				Vector3(p0.x, floor_y + 2.9, p0.y), Vector3(nrm.x, 1.5, nrm.y), aw)
		plain.quad(Vector3(q0.x, floor_y + 2.45, q0.y), Vector3(q1.x, floor_y + 2.45, q1.y), Vector3(p1.x, floor_y + 2.9, p1.y),
				Vector3(p0.x, floor_y + 2.9, p0.y), Vector3(-nrm.x, -1.5, -nrm.y), aw.darkened(0.4))
		plain.quad(Vector3(q0.x, floor_y + 2.25, q0.y), Vector3(q1.x, floor_y + 2.25, q1.y), Vector3(q1.x, floor_y + 2.45, q1.y),
				Vector3(q0.x, floor_y + 2.45, q0.y), n3, aw.darkened(0.1))
		return

	var big := PLAIN_WALLS.has(type) or type == "school"
	var win_h := 1.45 if big else 1.25
	var pitch := 3.2 if big else 2.6
	if type == "industrial":
		pitch = 6.0
	var storey := 3.1 if big else 2.7
	var n := int((len - 0.9) / pitch)
	if n < 1:
		return
	var margin := (len - (n - 1) * pitch) * 0.5
	var door_slot := int(_rnd(seed_, 5) * n) if door else -1
	# GENERATED balcony on the upper storey of some two-storey houses, on a wall without the door
	var balcony_slot := -1
	if not big and not door and n >= 2 and wall_top - floor_y > 5.0 and _rnd(bi, 91) < 0.30 and _rnd(seed_, 93) < 0.5:
		balcony_slot = int(_rnd(seed_, 95) * (n - 1))
		var bc := margin + (balcony_slot + 0.5) * pitch
		var by := floor_y + storey - 0.1
		block.call(plain, bc, by - 0.16, by, pitch + 1.4, 1.35, Color(0.78, 0.78, 0.76))
		for sx in [-1.0, 1.0]:
			var px: float = bc + float(sx) * (pitch + 1.3) * 0.5
			var pp: Vector2 = a + along * px + nrm * 1.30
			_box(plain, PackedVector2Array([pp - along * 0.05 - nrm * 0.05, pp + along * 0.05 - nrm * 0.05,
					pp + along * 0.05 + nrm * 0.05, pp - along * 0.05 + nrm * 0.05]), floor_y - 1.4, by + 1.0, trim, trim)
			var s0: Vector2 = a + along * px
			_box(plain, PackedVector2Array([s0 - along * 0.02, s0 + along * 0.02, s0 + along * 0.02 + nrm * 1.3,
					s0 - along * 0.02 + nrm * 1.3]), by + 0.12, by + 0.95, trim, trim)
		var f0 := a + along * (bc - (pitch + 1.3) * 0.5) + nrm * 1.30
		var f1 := a + along * (bc + (pitch + 1.3) * 0.5) + nrm * 1.30
		_box(plain, PackedVector2Array([f0 - nrm * 0.02, f1 - nrm * 0.02, f1 + nrm * 0.02, f0 + nrm * 0.02]),
				by + 0.12, by + 0.95, trim, trim)
		_box(plain, PackedVector2Array([f0 - nrm * 0.04, f1 - nrm * 0.04, f1 + nrm * 0.04, f0 + nrm * 0.04]),
				by + 0.95, by + 1.0, trim, trim)
	for k in n:
		var centre := margin + k * pitch
		var s := 0
		while true:
			var y0 := floor_y + 0.9 + s * storey
			if y0 + win_h + 0.30 > wall_top or (type == "industrial" and s > 0):
				break
			if s == 0 and k == door_slot:
				var dc := Color(0.25, 0.30, 0.36) if _rnd(seed_, 7) < 0.5 else Color(0.42, 0.16, 0.12)
				if _rnd(seed_, 9) < 0.25:
					dc = Color(0.90, 0.90, 0.88)
				casing.call(centre, floor_y, 0.98, 2.08, trim, false)
				rect.call(plain, centre, floor_y, floor_y + 2.08, 0.98, 0.015, dc)
				rect.call(plain, centre, floor_y + 0.25, floor_y + 1.05, 0.62, 0.028, dc.lightened(0.07))   # lower panel
				rect.call(glass, centre, floor_y + 1.30, floor_y + 1.85, 0.42, 0.03, Color(0.0, 0.3, 0.0))
				block.call(plain, centre + 0.38, floor_y + 0.98, floor_y + 1.04, 0.12, 0.06, Color(0.72, 0.72, 0.70))  # handle
				rect.call(plain, centre + 0.80, floor_y + 1.55, floor_y + 1.75, 0.24, 0.02, Color(0.12, 0.14, 0.30))  # number plate (blank)
				block.call(plain, centre - 0.82, floor_y + 1.85, floor_y + 2.05, 0.12, 0.14, Color(0.12, 0.12, 0.12))  # outdoor lamp
				rect.call(plain, centre - 0.82, floor_y + 1.80, floor_y + 1.85, 0.10, 0.10, Color(1.0, 0.95, 0.75))
				steps.call(centre, 1.7)
				if not big and _rnd(bi, 97) < 0.45:
					# porch: a roof on two posts over the steps
					block.call(plain, centre, floor_y + 2.30, floor_y + 2.42, 2.3, 1.45, Color(0.30, 0.30, 0.31))
					for sx in [-1.0, 1.0]:
						var pp: Vector2 = a + along * (centre + float(sx) * 1.05) + nrm * 1.32
						_box(plain, PackedVector2Array([pp - along * 0.05 - nrm * 0.05, pp + along * 0.05 - nrm * 0.05,
								pp + along * 0.05 + nrm * 0.05, pp - along * 0.05 + nrm * 0.05]), floor_y - 1.4, floor_y + 2.30, trim, trim)
				elif not big:
					block.call(plain, centre, floor_y + 2.28, floor_y + 2.36, 1.8, 0.85, Color(0.30, 0.30, 0.31))
			elif big:
				window.call(centre, y0, 1.7, win_h, 2, false)
			elif s == 1 and (k == balcony_slot or k == balcony_slot + 1) and balcony_slot >= 0:
				# balcony door and window, full height
				window.call(centre, y0 - 0.75, 0.9, win_h + 0.75, 0, false)
			else:
				var wide := _rnd(seed_ + k * 7 + s * 13, 3) < 0.30
				window.call(centre, y0, 1.55 if wide else 1.0, win_h, 2 if wide else 1, true)
			s += 1
			if s > 5:
				break
	# GENERATED heat pump unit on some houses, on a wall without the door
	if not big and not door and len > 4.0 and _rnd(bi, 101) < 0.35 and _rnd(seed_, 103) < 0.34:
		var hx := margin + pitch * 0.5 if n >= 2 else len - 0.8
		block.call(plain, hx, floor_y + 0.15, floor_y + 0.75, 0.85, 0.32, Color(0.86, 0.86, 0.84))
		rect.call(plain, hx - 0.12, floor_y + 0.22, floor_y + 0.68, 0.46, 0.325, Color(0.25, 0.26, 0.27))


# ---------------------------------------------------------------- gardens

## GENERATED hedges and board fences along the road in front of houses. The
## dataset has no property boundaries: which plots have one, and of what
## kind, is invented (one choice per house).
func _gardens(info: Array) -> Dictionary:
	var hedge := Soup.new()
	var fence := Soup.new()
	var houses := []  # [centre, index, ring]
	for bi in info.size():
		if info[bi]["type"] in ["house", "terrace"]:
			var cen := Vector2.ZERO
			for p in info[bi]["ring"]:
				cen += p
			houses.push_back([cen / (info[bi]["ring"] as PackedVector2Array).size(), bi])
	# road samples on an 8 m grid, to leave gaps at junctions and driveways
	var cell := 8.0
	var grid := {}
	for ri in d.roads.size():
		var hw: float = float(d.roads[ri]["assumed_width_m"]) * 0.5
		for p: Vector2 in _road_cache[ri]:
			var key := Vector2i(floori(p.x / cell), floori(p.y / cell))
			if not grid.has(key):
				grid[key] = []
			grid[key].push_back([p, ri, hw])
	for ri in d.roads.size():
		var r: Dictionary = d.roads[ri]
		if not (r["class"] in ["residential", "unclassified", "primary"]) or "bridge" in r["flags"]:
			continue
		var line: PackedVector2Array = _road_cache[ri]
		var hw: float = float(r["assumed_width_m"]) * 0.5
		for side in [1.0, -1.0]:
			for i in line.size() - 1:
				var dir := (line[i + 1] - line[i]).normalized()
				var out: Vector2 = Vector2(-dir.y, dir.x) * float(side)
				var a: Vector2 = line[i] + out * (hw + 1.4)
				var b: Vector2 = line[i + 1] + out * (hw + 1.4)
				var mid: Vector2 = (a + b) * 0.5
				var best := 24.0
				var hi := -1
				for h in houses:
					var dd: float = (h[0] as Vector2).distance_to(mid)
					if dd < best and ((h[0] as Vector2) - mid).dot(out) > 2.0:
						best = dd
						hi = h[1]
				if hi < 0:
					continue
				var hc := Vector2.ZERO
				for h in houses:
					if h[1] == hi:
						hc = h[0]
				if absf((mid - hc).dot(dir)) < 2.2:
					continue  # the way in to the house
				var style := _rnd(hi, 51)
				if style > 0.72:
					continue
				var blocked := false
				var key := Vector2i(floori(mid.x / cell), floori(mid.y / cell))
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						for e in grid.get(key + Vector2i(dx, dy), []):
							if e[1] != ri and (e[0] as Vector2).distance_to(mid) < float(e[2]) + 1.6:
								blocked = true
				if blocked or Geometry2D.is_point_in_polygon(mid, info[hi]["ring"]):
					continue
				var near_wall := false
				for q: Vector2 in info[hi]["ring"]:
					if q.distance_to(mid) < 1.8:
						near_wall = true
				var ga: float = d.ground(a.x, a.y)
				var gb: float = d.ground(b.x, b.y)
				if near_wall or minf(ga, gb) < 1.2 or absf(ga - gb) > 1.2:
					continue
				if style < 0.45:
					pass  # was a generated hedge; bushes now come from measured low vegetation (_trees)
				else:
					var col := TRIM if _rnd(hi, 59) < 0.7 else Color(0.45, 0.30, 0.20)
					_strip_box(fence, a, b, out * 0.025, ga, gb, 0.85, col, true)
					_strip_box(fence, a - dir * 0.05, a + dir * 0.05, out * 0.05, ga, ga, 0.95, col, true)
	var collision := PackedVector3Array()
	collision.append_array(hedge.v)
	collision.append_array(fence.v)
	return {"surfaces": {"hedge": hedge.out(), "fence": fence.out()}, "collision": collision}


## A box along a to b that follows the ground at both ends.
func _strip_box(s: Soup, a: Vector2, b: Vector2, half: Vector2, ga: float, gb: float, h: float, col: Color,
		upright_uv: bool) -> void:
	var len := a.distance_to(b)
	var k := WALL_UV
	for sgn in [1.0, -1.0]:
		var o: Vector2 = half * sgn
		var p0 := a + o
		var p1 := b + o
		var u0 := Vector2(0, -(ga - 0.3)) * k
		var u1 := Vector2(len, -(gb - 0.3)) * k
		var u2 := Vector2(len, -(gb + h)) * k
		var u3 := Vector2(0, -(ga + h)) * k
		if upright_uv:
			u0 = Vector2(u0.y, u0.x); u1 = Vector2(u1.y, u1.x); u2 = Vector2(u2.y, u2.x); u3 = Vector2(u3.y, u3.x)
		s.quad(Vector3(p0.x, ga - 0.3, p0.y), Vector3(p1.x, gb - 0.3, p1.y), Vector3(p1.x, gb + h, p1.y),
				Vector3(p0.x, ga + h, p0.y), Vector3(o.x, 0, o.y).normalized(), col, u0, u1, u2, u3)
	var w := half.length() * 2.0
	s.quad(Vector3(a.x + half.x, ga + h, a.y + half.y), Vector3(b.x + half.x, gb + h, b.y + half.y),
			Vector3(b.x - half.x, gb + h, b.y - half.y), Vector3(a.x - half.x, ga + h, a.y - half.y), Vector3.UP, col,
			Vector2(0, 0), Vector2(len, 0) * k, Vector2(len, w) * k, Vector2(0, w) * k)
	var dir := (b - a).normalized()
	for e in [[a, -dir, ga], [b, dir, gb]]:
		var p: Vector2 = e[0]
		var g: float = e[2]
		s.quad(Vector3(p.x + half.x, g - 0.3, p.y + half.y), Vector3(p.x - half.x, g - 0.3, p.y - half.y),
				Vector3(p.x - half.x, g + h, p.y - half.y), Vector3(p.x + half.x, g + h, p.y + half.y),
				Vector3(e[1].x, 0, e[1].y), col, Vector2(0, 0), Vector2(w, 0) * k, Vector2(w, h) * k, Vector2(0, h) * k)


# ---------------------------------------------------------------- roads

func _roads() -> Dictionary:
	var surf := {"asphalt": Soup.new(), "gravel": Soup.new(), "marking": Soup.new()}
	var lines := []
	var white := Color(0.92, 0.92, 0.90)
	var yellow := Color(0.93, 0.74, 0.16)
	# surveyed kerb lines from NVDB, as points every metre on a 4 m grid
	var kerb_grid := {}
	for k in d.nvdb.get("kerbs", []):
		if not k.get("exact", false):
			continue
		for q: Vector2 in _resample(k["points"], 1.0):
			var key := Vector2i(floori(q.x / 4.0), floori(q.y / 4.0))
			if not kerb_grid.has(key):
				kerb_grid[key] = PackedVector2Array()
			kerb_grid[key].push_back(q)
	for ri in d.roads.size():
		var r: Dictionary = d.roads[ri]
		var line: PackedVector2Array = _road_cache[ri]
		var hw: float = float(r["assumed_width_m"]) * 0.5
		var cls: String = r["class"]
		var flags: Array = r["flags"]
		var gravel: bool = "gravel" in flags or "driveway" in flags or cls in ["path", "steps"]
		var s: Soup = surf["gravel"] if gravel else surf["asphalt"]
		var tint := Color(1, 1, 1)
		if cls in ["footway", "cycleway"]:
			tint = Color(1.12, 1.1, 1.08)
		var lift: float = ROAD_LIFT[cls]
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		var mid := PackedVector3Array()
		var sides := PackedVector2Array()
		var dist := PackedFloat32Array()
		var wl := PackedFloat32Array()  # half width to the left (+side) and right at each sample
		var wr := PackedFloat32Array()
		var run := 0.0
		for i in line.size():
			var a := line[maxi(i - 1, 0)]
			var b := line[mini(i + 1, line.size() - 1)]
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			sides.push_back(side)
			# A surveyed kerb (NVDB) inside the assumed carriageway is the real
			# edge: the carriageway stops there on that side.
			var lim := Vector2(hw, hw)
			if not gravel and cls in ["primary", "unclassified", "residential"]:
				lim = _kerb_limits(kerb_grid, line[i], dir, side, hw)
			wl.push_back(lim.x)
			wr.push_back(lim.y)
		for _pass in 2:  # no sudden steps in width
			var sl := wl.duplicate()
			var sr := wr.duplicate()
			for i in line.size():
				for k in [-2, -1, 1, 2]:
					var j := clampi(i + k, 0, line.size() - 1)
					sl[i] = minf(sl[i], wl[j] + 0.15 * absi(k))
					sr[i] = minf(sr[i], wr[j] + 0.15 * absi(k))
			wl = sl
			wr = sr
		for i in line.size():
			var side := sides[i]
			var p := line[i]
			var l := p + side * wl[i]
			var rr := p - side * wr[i]
			var y: float = maxf(d.ground(p.x, p.y), maxf(d.ground(l.x, l.y), d.ground(rr.x, rr.y))) + lift
			if i > 0:
				run += line[i].distance_to(line[i - 1])
			left.push_back(Vector3(l.x, y, l.y))
			right.push_back(Vector3(rr.x, y, rr.y))
			mid.push_back(Vector3(p.x, y, p.y))
			dist.push_back(run)
		for i in line.size() - 1:
			if gravel:
				s.quad(left[i], right[i], right[i + 1], left[i + 1], Vector3.UP, tint,
						Vector2(0, dist[i]) * ROAD_UV, Vector2(hw * 2.0, dist[i]) * ROAD_UV,
						Vector2(hw * 2.0, dist[i + 1]) * ROAD_UV, Vector2(0, dist[i + 1]) * ROAD_UV)
			else:
				# For the road shader the vertex colour is data, not a colour:
				# r tint / 2, g signed distance from the centreline (0.5 + m / 16),
				# b this side's half width / 8.
				var cl0 := Color(tint.r * 0.5, 0.5 + wl[i] / 16.0, wl[i] / 8.0)
				var cl1 := Color(tint.r * 0.5, 0.5 + wl[i + 1] / 16.0, wl[i + 1] / 8.0)
				var cr0 := Color(tint.r * 0.5, 0.5 - wr[i] / 16.0, wr[i] / 8.0)
				var cr1 := Color(tint.r * 0.5, 0.5 - wr[i + 1] / 16.0, wr[i + 1] / 8.0)
				var q := [[left[i], cl0, Vector2(0, dist[i])], [left[i + 1], cl1, Vector2(0, dist[i + 1])],
						[right[i + 1], cr1, Vector2(hw * 2.0, dist[i + 1])], [right[i], cr0, Vector2(hw * 2.0, dist[i])]]
				# Godot front faces wind clockwise: front normal is (c - a) x (b - a).
				if ((q[2][0] as Vector3) - (q[0][0] as Vector3)).cross((q[1][0] as Vector3) - (q[0][0] as Vector3)).y < 0.0:
					q.reverse()
				for k in [0, 1, 2, 0, 2, 3]:
					s.v.push_back(q[k][0])
					s.n.push_back(Vector3.UP)
					s.c.push_back(q[k][1])
					s.uv.push_back((q[k][2] as Vector2) * ROAD_UV)
		# GENERATED markings, Norwegian convention on Fv281: yellow dashed
		# centre line, white edge lines. Zebra stripes on mapped crossings.
		var m: Soup = surf["marking"]
		var up := Vector3(0, 0.012, 0)
		if cls == "primary":
			for i in line.size() - 1:
				for sgn in [1.0, -1.0]:
					var o0: float = ((wl[i] if sgn > 0.0 else wr[i]) - 0.25) * sgn
					var o1: float = ((wl[i + 1] if sgn > 0.0 else wr[i + 1]) - 0.25) * sgn
					var s0 := Vector3(sides[i].x, 0, sides[i].y)
					var s1 := Vector3(sides[i + 1].x, 0, sides[i + 1].y)
					m.quad(mid[i] + up + s0 * (o0 - 0.05), mid[i] + up + s0 * (o0 + 0.05),
							mid[i + 1] + up + s1 * (o1 + 0.05), mid[i + 1] + up + s1 * (o1 - 0.05), Vector3.UP, white)
				if fmod(dist[i], 12.0) < 3.0:  # 3 m line, 9 m gap
					_stripe(m, mid[i] + up, mid[i + 1] + up, sides[i], sides[i + 1], 0.0, 0.10, yellow)
		if "crossing" in flags:
			for i in line.size() - 1:
				var seg := mid[i + 1] - mid[i]
				var n := maxi(int(seg.length()), 1)  # one 0.5 m bar per metre
				for k in n:
					var t0 := float(k) / n
					var t1 := minf(t0 + 0.5 / n, 1.0)
					_stripe(m, mid[i].lerp(mid[i + 1], t0) + up, mid[i].lerp(mid[i + 1], t1) + up,
							sides[i], sides[i], 0.0, hw * 2.0 + 1.0, white)
		lines.push_back({"id": r["id"], "class": cls, "name": r["name"], "line": line, "width": hw * 2.0})
	var out := {"surfaces": {}, "lines": lines}
	for k in surf:
		out["surfaces"][k] = (surf[k] as Soup).out()
	return out


## Half widths (left, right) of a carriageway at p, cut back to a surveyed
## kerb that lies inside the assumed width.
static func _kerb_limits(grid: Dictionary, p: Vector2, dir: Vector2, side: Vector2, hw: float) -> Vector2:
	var lim := Vector2(hw, hw)
	if grid.is_empty():
		return lim
	var key := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			for q: Vector2 in grid.get(key + Vector2i(dx, dy), PackedVector2Array()):
				var rel := q - p
				if absf(rel.dot(dir)) > 1.2:
					continue
				var lat := rel.dot(side)
				if absf(lat) < 1.6 or absf(lat) > hw + 0.2:
					continue
				if lat > 0.0:
					lim.x = minf(lim.x, lat - 0.03)
				else:
					lim.y = minf(lim.y, -lat - 0.03)
	return lim


func _stripe(m: Soup, a: Vector3, b: Vector3, sa: Vector2, sb: Vector2, off: float, width: float, col: Color) -> void:
	var a0 := a + Vector3(sa.x, 0, sa.y) * (off - width * 0.5)
	var a1 := a + Vector3(sa.x, 0, sa.y) * (off + width * 0.5)
	var b0 := b + Vector3(sb.x, 0, sb.y) * (off - width * 0.5)
	var b1 := b + Vector3(sb.x, 0, sb.y) * (off + width * 0.5)
	m.quad(a0, a1, b1, b0, Vector3.UP, col)


# ---------------------------------------------------------------- piers, breakwater

func _structures() -> Dictionary:
	var wood_s := Soup.new()
	var rock_s := Soup.new()
	var wood := Color(0.62, 0.52, 0.40)
	var rock := Color(0.9, 0.9, 0.9)
	for a in d.areas:
		if a["kind"] == "pier" and not a["closed"]:
			var line := _resample(a["points"], 4.0)
			for i in line.size() - 1:
				var dir := (line[i + 1] - line[i]).normalized()
				var side := Vector2(-dir.y, dir.x) * PIER_WIDTH * 0.5
				var ring := PackedVector2Array([line[i] + side, line[i + 1] + side, line[i + 1] - side, line[i] - side])
				_box(wood_s, ring, PIER_Y - 0.3, PIER_Y, wood.darkened(0.3), wood)
				for sd in [1.0, -1.0]:  # piles
					var q: Vector2 = line[i] + side * 0.8 * float(sd)
					var post := PackedVector2Array([q + Vector2(-0.12, -0.12), q + Vector2(0.12, -0.12),
							q + Vector2(0.12, 0.12), q + Vector2(-0.12, 0.12)])
					_box(wood_s, post, -4.0, PIER_Y - 0.3, wood.darkened(0.5), wood.darkened(0.5))
		elif a["kind"] == "breakwater" and a["closed"]:
			_box(rock_s, _poly(a["points"]), -4.0, BREAKWATER_Y, rock, rock)
	var collision := PackedVector3Array()
	collision.append_array(wood_s.v)
	collision.append_array(rock_s.v)
	return {"surfaces": {"wood": wood_s.out(), "rock": rock_s.out()}, "collision": collision}


# ---------------------------------------------------------------- trees

## Trees at the measured canopy points. Position and height are measured;
## the species is GENERATED: pine in forest cells, broadleaf elsewhere.
## Stored as [x, y, z, height, yaw, tint] per tree.
func _trees(info: Array) -> Dictionary:
	var broad := PackedFloat32Array()
	var pine := PackedFloat32Array()
	var cols: int = d.h_cols
	var boxes := []
	for i in info:
		var ring: PackedVector2Array = i["ring"]
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in ring:
			lo = lo.min(p)
			hi = hi.max(p)
		boxes.push_back([lo - Vector2(1, 1), hi + Vector2(1, 1), ring])
	var pts: Array = d.json["canopy_points"]["points"]
	for ti in pts.size():
		var t: Dictionary = pts[ti]
		var x: float = t["x"]
		var z: float = t["z"]
		var c := clampi(roundi((x - d.h_x0) / d.h_step), 0, cols - 1)
		var r := clampi(roundi((z - d.h_z0) / d.h_step), 0, d.h_rows - 1)
		if _verge[r * cols + c] > 0.35:
			continue  # on or right beside a road: a crown overhanging it, not a trunk
		var y: float = d.ground(x, z)
		if y < 0.4:
			continue
		var p := Vector2(x, z)
		var blocked := false
		for b in boxes:
			if p.x > b[0].x and p.x < b[1].x and p.y > b[0].y and p.y < b[1].y:
				blocked = true
				break
		if blocked:
			continue
		var h := clampf(float(t["height_m_approx"]), 4.0, 24.0)
		var rec := [x, y - 0.15, z, h, _rnd(ti, 3) * TAU, _rnd(ti, 5)]
		var forest: bool = d.landcover(x, z) == "S"
		if (forest and _rnd(ti, 7) < 0.75) or (not forest and _rnd(ti, 7) < 0.12):
			pine.append_array(PackedFloat32Array(rec))
		else:
			broad.append_array(PackedFloat32Array(rec))
	# Bushes and hedges: real positions and heights from the surface model
	# (tools/low_vegetation.py). That they are bushes is an assumption: the
	# data cannot tell a hedge from a parked car or a shed.
	var shrub := PackedFloat32Array()
	for si in d.low_vegetation.size():
		var q: Array = d.low_vegetation[si]
		var sx: float = q[0]
		var sz: float = q[1]
		var c := clampi(roundi((sx - d.h_x0) / d.h_step), 0, cols - 1)
		var r := clampi(roundi((sz - d.h_z0) / d.h_step), 0, d.h_rows - 1)
		if _verge[r * cols + c] > 0.6:
			continue
		var sy: float = d.ground(sx, sz)
		if sy < 0.6:
			continue
		shrub.append_array(PackedFloat32Array([sx, sy - 0.08, sz, float(q[2]) + 0.2, _rnd(si, 13) * TAU, _rnd(si, 17)]))
	return {"broadleaf": broad, "pine": pine, "shrub": shrub}


# ---------------------------------------------------------------- road graph

## Junctions are vertices shared between polylines (identical coordinates).
func _graph() -> Dictionary:
	var ids := {}
	var nodes := PackedVector2Array()
	var edges := []  # [a, b, length, road index, drivable]
	for ri in d.roads.size():
		var r: Dictionary = d.roads[ri]
		var drivable: bool = r["class"] in DRIVABLE
		var prev := -1
		for p in r["points"]:
			var key := Vector2i(roundi(float(p[0]) * 100.0), roundi(float(p[1]) * 100.0))
			if not ids.has(key):
				ids[key] = nodes.size()
				nodes.push_back(Vector2(p[0], p[1]))
			var cur: int = ids[key]
			if prev >= 0 and prev != cur:
				edges.push_back([prev, cur, nodes[prev].distance_to(nodes[cur]), ri, drivable])
			prev = cur
	return {"nodes": nodes, "edges": edges}
