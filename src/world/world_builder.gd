extends RefCounted
## Deterministic world build from the dataset (SDD 6.3). Pure data in, plain
## arrays out. No scene nodes are created here, so it runs headless.
##
## Real: footprints, ridge heights, road centrelines, terrain, canopy points.
## GENERATED (SDD 4.2), marked below: roof shape, wall colour and material,
## windows and doors, road width and markings, tree species.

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
const CANOPY_BUILDING_AT := Vector2(6.5, -17.5)  # fuel station roof on posts (SDD App. A)
const PIER_WIDTH := 2.6
const PIER_Y := 1.2
const BREAKWATER_Y := 1.7
const WALL_UV := 0.75     # texture repeats per metre
const ROOF_UV := 0.45
const ROAD_UV := 0.22

var d  # TofteData
var _verge := PackedFloat32Array()  # 0..1 per height-grid vertex: how much a road shapes it
var _road_cache := []


func build(data) -> Dictionary:
	d = data
	_flatten_under_roads()
	var buildings := _buildings()
	return {
		"terrain": _terrain(),
		"buildings": buildings,
		"roads": _roads(),
		"structures": _structures(),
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
			var rock := smoothstep(0.86, 0.74, nrm.y)
			var sand := smoothstep(1.3, 0.5, h) * (1.0 - rock)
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
			"roof_red": Soup.new(), "roof_dark": Soup.new(), "roof_flat": Soup.new()}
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
			var white := Color(0.9, 0.9, 0.9)
			_box(surf["plain"], ring, top - 0.45, top, white, white.darkened(0.2))
			for p in ring:
				var q := p.lerp(cen, 0.12)
				var post := PackedVector2Array([q + Vector2(-0.2, -0.2), q + Vector2(0.2, -0.2),
						q + Vector2(0.2, 0.2), q + Vector2(-0.2, 0.2)])
				_box(surf["plain"], post, base, top - 0.45, white.darkened(0.35), white.darkened(0.35))
			info.push_back(rec)
			continue

		var obb := _obb(b, ring)
		var pitched: bool = type in PITCHED and float(obb["hw"]) > 1.2
		var wall_surf: Soup = surf["timber"]
		var wall_col: Color = colors[bi]
		if type == "school":
			wall_surf = surf["brick"]
			wall_col = Color(1, 1, 1)
		elif PLAIN_WALLS.has(type):
			wall_surf = surf["plain"]
			wall_col = PLAIN_WALLS[type]
		var roof_surf: Soup = surf["roof_flat"]
		var roof_col := Color(0.55, 0.55, 0.55)
		if pitched:
			var red := type == "school" or _rnd(bi, 23) < 0.6
			roof_surf = surf["roof_red"] if red else surf["roof_dark"]
			roof_col = Color(1, 1, 1).darkened(_rnd(bi, 29) * 0.18)
			rec["roof"] = "gable"

		# Foundation
		_box_walls(surf["plain"], ring, cen, base, floor_y, Color(0.45, 0.45, 0.44))

		var rise := 0.0
		if pitched:
			rise = minf(float(obb["hw"]) * 0.70, (top - floor_y) * 0.42)  # GENERATED pitch, at most 35 degrees
		var eave := top - rise
		var c: Vector2 = obb["c"]
		var u: Vector2 = obb["u"]
		var v: Vector2 = obb["v"]
		var hw: float = obb["hw"]
		var slope_len := sqrt(hw * hw + rise * rise) / maxf(hw, 0.01)
		var roof_y := func(p: Vector2) -> float:
			return top - rise * clampf(absf((p - c).dot(v)) / maxf(hw, 0.01), 0.0, 1.0)

		var pieces: Array = [ring]
		if pitched:
			pieces = []
			for side in [1.0, -1.0]:
				var big := PackedVector2Array([c - u * 500.0, c + u * 500.0,
						c + u * 500.0 + v * 500.0 * side, c - u * 500.0 + v * 500.0 * side])
				if Geometry2D.is_polygon_clockwise(big):
					big.reverse()
				for piece in Geometry2D.intersect_polygons(ring, big):
					if piece.size() >= 3:
						pieces.push_back(piece)

		var door_done := false
		var longest := 0.0
		for i in ring.size():
			longest = maxf(longest, ring[i].distance_to(ring[(i + 1) % ring.size()]))
		for piece: PackedVector2Array in pieces:
			# roof
			var idx := Geometry2D.triangulate_polygon(piece)
			for i in range(0, idx.size(), 3):
				var pa := piece[idx[i]]
				var pb := piece[idx[i + 1]]
				var pc := piece[idx[i + 2]]
				var uvs := []
				for p in [pa, pb, pc]:
					uvs.push_back(Vector2((p - c).dot(u), absf((p - c).dot(v)) * slope_len) * ROOF_UV)
				roof_surf.tri(Vector3(pa.x, roof_y.call(pa), pa.y), Vector3(pb.x, roof_y.call(pb), pb.y),
						Vector3(pc.x, roof_y.call(pc), pc.y), Vector3.UP, roof_col, uvs[0], uvs[1], uvs[2])
			# walls
			for i in piece.size():
				var a := piece[i]
				var bb := piece[(i + 1) % piece.size()]
				if pitched and absf((a - c).dot(v)) < 0.03 and absf((bb - c).dot(v)) < 0.03:
					continue  # the cut along the ridge is not a wall
				var e := bb - a
				var len := e.length()
				if len < 0.05:
					continue
				var nrm := Vector2(e.y, -e.x).normalized()
				if nrm.dot((a + bb) * 0.5 - cen) < 0.0 and Geometry2D.is_point_in_polygon((a + bb) * 0.5 + nrm * 0.1, ring):
					nrm = -nrm
				var ya: float = roof_y.call(a)
				var yb: float = roof_y.call(bb)
				var n3 := Vector3(nrm.x, 0, nrm.y)
				wall_surf.quad(Vector3(a.x, floor_y, a.y), Vector3(bb.x, floor_y, bb.y),
						Vector3(bb.x, yb, bb.y), Vector3(a.x, ya, a.y), n3, wall_col,
						Vector2(0, -floor_y) * WALL_UV, Vector2(len, -floor_y) * WALL_UV,
						Vector2(len, -yb) * WALL_UV, Vector2(0, -ya) * WALL_UV)
				# GENERATED openings
				var want_door := not door_done and len > longest * 0.45 and len > 2.2
				_openings(surf, a, bb, nrm, floor_y, ya, yb, type, bi * 31 + i, want_door, wall_col)
				if want_door:
					door_done = true
		rec["eave_y"] = eave
		info.push_back(rec)

	var out := {"surfaces": {}, "info": info}
	var collision := PackedVector3Array()
	for k in surf:
		out["surfaces"][k] = (surf[k] as Soup).out()
		if k != "glass":
			collision.append_array((surf[k] as Soup).v)
	out["collision"] = collision
	return out


func _box_walls(s: Soup, ring: PackedVector2Array, cen: Vector2, y0: float, y1: float, col: Color) -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if nrm.dot((a + b) * 0.5 - cen) < 0.0:
			nrm = -nrm
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
				Vector3(nrm.x, 0, nrm.y), col)


## GENERATED windows, doors and garage doors. Positions are invented.
func _openings(surf: Dictionary, a: Vector2, b: Vector2, nrm: Vector2, floor_y: float, ya: float, yb: float,
		type: String, seed_: int, door: bool, wall_col: Color) -> void:
	var len := a.distance_to(b)
	var along := (b - a) / len
	var plain: Soup = surf["plain"]
	var glass: Soup = surf["glass"]
	var trim := Color(0.95, 0.95, 0.93) if wall_col.get_luminance() < 0.75 else Color(0.80, 0.80, 0.78)
	var rect := func(s: Soup, centre: float, y0: float, y1: float, w: float, off: float, col: Color) -> void:
		var p0 := a + along * (centre - w * 0.5) + nrm * off
		var p1 := a + along * (centre + w * 0.5) + nrm * off
		s.quad(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y),
				Vector3(nrm.x, 0, nrm.y), col)
	if type == "outbuilding":
		if door and len > 3.2 and minf(ya, yb) - floor_y > 2.3:
			rect.call(plain, len * 0.5, floor_y, floor_y + 2.05, minf(2.5, len - 0.8), 0.03, wall_col.darkened(0.35))
		return
	var big := PLAIN_WALLS.has(type) or type == "school"
	var win_w := 2.0 if big else 1.05
	var win_h := 1.5 if big else 1.25
	var pitch := 3.4 if big else 2.7
	var sill := 0.9
	var storey := 3.2 if big else 2.7
	var n := int((len - 0.9) / pitch)
	if n < 1:
		return
	var margin := (len - (n - 1) * pitch) * 0.5
	var door_slot := int(_rnd(seed_, 5) * n) if door else -1
	for k in n:
		var centre := margin + k * pitch
		var roof_here := lerpf(ya, yb, centre / len)
		var s := 0
		while true:
			var y0 := floor_y + sill + s * storey
			var y1 := y0 + win_h
			if y1 + 0.35 > roof_here:
				break
			if s == 0 and k == door_slot:
				var dc := Color(0.25, 0.30, 0.36) if _rnd(seed_, 7) < 0.5 else Color(0.42, 0.16, 0.12)
				rect.call(plain, centre, floor_y, floor_y + 2.15, 1.16, 0.025, trim)
				rect.call(plain, centre, floor_y, floor_y + 2.08, 1.0, 0.05, dc)
			else:
				rect.call(plain, centre, y0 - 0.08, y1 + 0.08, win_w + 0.16, 0.025, trim)
				rect.call(glass, centre, y0, y1, win_w, 0.05, Color(1, 1, 1))
				# mullion
				rect.call(plain, centre, y0, y1, 0.05, 0.06, trim)
			s += 1
			if s > 5:
				break


# ---------------------------------------------------------------- roads

func _roads() -> Dictionary:
	var surf := {"asphalt": Soup.new(), "gravel": Soup.new(), "marking": Soup.new()}
	var lines := []
	var white := Color(0.92, 0.92, 0.90)
	var yellow := Color(0.93, 0.74, 0.16)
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
		var run := 0.0
		for i in line.size():
			var a := line[maxi(i - 1, 0)]
			var b := line[mini(i + 1, line.size() - 1)]
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			var p := line[i]
			var l := p + side * hw
			var rr := p - side * hw
			var y: float = maxf(d.ground(p.x, p.y), maxf(d.ground(l.x, l.y), d.ground(rr.x, rr.y))) + lift
			if i > 0:
				run += line[i].distance_to(line[i - 1])
			left.push_back(Vector3(l.x, y, l.y))
			right.push_back(Vector3(rr.x, y, rr.y))
			mid.push_back(Vector3(p.x, y, p.y))
			sides.push_back(side)
			dist.push_back(run)
		for i in line.size() - 1:
			s.quad(left[i], right[i], right[i + 1], left[i + 1], Vector3.UP, tint,
					Vector2(0, dist[i]) * ROAD_UV, Vector2(hw * 2.0, dist[i]) * ROAD_UV,
					Vector2(hw * 2.0, dist[i + 1]) * ROAD_UV, Vector2(0, dist[i + 1]) * ROAD_UV)
		# GENERATED markings, Norwegian convention on Fv281: yellow dashed
		# centre line, white edge lines. Zebra stripes on mapped crossings.
		var m: Soup = surf["marking"]
		var up := Vector3(0, 0.012, 0)
		if cls == "primary":
			for i in line.size() - 1:
				for off in [hw - 0.25, -(hw - 0.25)]:
					_stripe(m, mid[i] + up, mid[i + 1] + up, sides[i], sides[i + 1], off, 0.10, white)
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
	return {"broadleaf": broad, "pine": pine}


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
