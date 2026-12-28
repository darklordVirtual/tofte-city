extends RefCounted
## Roadside objects for the world build, from data/nvdb.json (NVDB, Statens
## vegvesen, NLOD; fetched by tools/fetch_nvdb.py).
##
## Real (NVDB): where each street light, sign, kerb, lowered kerb, pavement,
## wall, fence, guard rail, traffic divider, speed hump, crossing, manhole,
## litter bin, timetable board and bus shelter is; each sign's number, size
## class, text and which way it faces; mast type (wood or steel), visible mast
## length and whether it has an arm; kerb material; wall and fence type and
## height; pavement width; manhole cover type.
## Real (Wikimedia Commons, after Statens vegvesen's standard): the sign faces.
## GENERATED (SDD 4.2), marked below: every cross-section and thickness, sign
## plate sizes per size class, mounting heights, mast diameters, luminaire
## shape, shelter details, how far a kerb is lowered, the earth behind walls
## where the 2 m terrain has no step, and street lights where NVDB has none.

const ROAD_TOP := 0.10        # the carriageway lies about this far over the terrain (world_builder ROAD_LIFT)
const KERB_REVEAL := 0.12     # GENERATED: standard granite kerb reveal
const KERB_LOW := 0.02        # GENERATED: reveal at a lowered kerb
const KERB_W := 0.15
const OFF_ROAD_M := 5.0       # GENERATED sideways distance for objects known only by road side
const FILL_SPACING_M := 35.0  # GENERATED spacing of the invented street lights
const FILL_CLEAR_M := 30.0
const SIGN_CLEAR_M := 2.0     # GENERATED: lower edge of the lowest plate (standard in built-up areas)
const ATLAS_PATH := "res://assets/signs/atlas.json"

const GALV := Color(0.62, 0.64, 0.65)
const STEEL := Color(0.42, 0.44, 0.46)
const WOOD := Color(0.36, 0.27, 0.19)
const YELLOW := Color(0.98, 0.76, 0.05)
const WHITE := Color(0.95, 0.95, 0.94)
const BLACK := Color(0.05, 0.05, 0.05)
const SURFACES := ["metal", "matte", "sign", "signface", "kerb", "concrete", "rockwall", "paving", "fill",
		"glass", "mesh", "marking", "lens", "iron", "hump", "manhole"]
const SOLID := ["metal", "matte", "kerb", "concrete", "rockwall", "paving", "hump"]  # walked and driven on: pavements, humps

var d  # TofteData
var _roads := []      # resampled centrelines from the world builder
var _s := {}
var _grid := {}       # road samples on a 12 m grid: [point, dir, half width, class]
var _low := []        # [centre, radius] where kerbs are lowered
var _atlas := {}
var _labels := []     # text on signs: [pos, normal, text, letter height, colour, max width]


class Soup:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, cc: Vector3, want: Vector3, col: Color,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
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


func build(data, road_cache: Array) -> Dictionary:
	d = data
	_roads = road_cache
	for k in SURFACES:
		_s[k] = Soup.new()
	var nv: Dictionary = d.nvdb
	var atlas_text := FileAccess.get_file_as_string(ATLAS_PATH)
	if not atlas_text.is_empty():
		_atlas = JSON.parse_string(atlas_text)
	_index_roads()
	for r in nv.get("crossings", []):
		if r["exact"] and (r["points"] as Array).size() >= 4:
			var c := Vector2.ZERO
			for q in (r["points"] as Array).slice(0, 4):
				c += Vector2(q[0], q[1]) * 0.25
			_low.push_back([c, 3.2])
	for node in d.json.get("pedestrian_crossing_nodes", []):
		_low.push_back([Vector2(node[0], node[1]), 3.2])
	for r in nv.get("lowered_kerbs", []):
		var half: float = (float(r["length"]) if r.get("length") != null else 5.0) * 0.5
		_low.push_back([Vector2(r["x"], r["z"]), half + 0.5])

	var lights := _lights(nv.get("lights", []))
	var signs := _signs(nv.get("signs", []))
	for r in nv.get("sidewalks", []):
		_pavement(r)
	for r in nv.get("kerbs", []):
		_kerb(r)
	for r in nv.get("dividers", []):
		_divider(r)
	for r in nv.get("walls", []):
		_wall(r)
	for r in nv.get("fences", []):
		_fence(r)
	for r in nv.get("guardrails", []):
		_guardrail(r)
	for r in nv.get("shelters", []):
		_shelter(r)
	for r in nv.get("humps", []):
		_hump(r)
	for r in nv.get("manholes", []):
		_manhole(r)
	for r in nv.get("bins", []):
		_bin(r)
	for r in nv.get("timetables", []):
		_timetable(r)
	for r in nv.get("tactile", []):
		_tactile(r)
	var extra_crossings := 0
	for r in nv.get("crossings", []):
		if _crossing(r):
			extra_crossings += 1

	var collision := PackedVector3Array()
	for k in SOLID:
		collision.append_array((_s[k] as Soup).v)
	var surfaces := {}
	for k in _s:
		surfaces[k] = (_s[k] as Soup).out()
	var faces := signs.filter(func(s): return s[4] == "official").size()
	var texts := signs.filter(func(s): return s[4] == "text").size()
	var counts := {
		"lights_real": lights.filter(func(l): return l[3]).size(),
		"lights_generated": lights.filter(func(l): return not l[3]).size(),
		"signs": signs.size(), "signs_official_face": faces, "signs_real_text": texts,
		"signs_drawn": signs.size() - faces - texts, "crossings_added": extra_crossings,
	}
	for k in ["kerbs", "sidewalks", "walls", "fences", "guardrails", "dividers", "humps", "shelters",
			"manholes", "lowered_kerbs", "bins", "timetables", "tactile"]:
		counts[k] = (nv.get(k, []) as Array).size()
	return {"surfaces": surfaces, "collision": collision, "lights": lights, "signs": signs,
			"labels": _labels, "counts": counts}


# ---------------------------------------------------------------- helpers

func _inside(p: Vector2) -> bool:
	return p.x > d.h_x0 + 2.0 and p.y > d.h_z0 + 2.0 and p.x < d.h_x0 + (d.h_cols - 2) * d.h_step \
			and p.y < d.h_z0 + (d.h_rows - 2) * d.h_step


func _g(p: Vector2) -> float:
	return d.ground(p.x, p.y)


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


func _index_roads() -> void:
	for ri in _roads.size():
		var cls: String = d.roads[ri]["class"]
		var hw: float = float(d.roads[ri]["assumed_width_m"]) * 0.5
		var line: PackedVector2Array = _roads[ri]
		for i in line.size():
			var dir := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var key := Vector2i(floori(line[i].x / 12.0), floori(line[i].y / 12.0))
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].push_back([line[i], dir, hw, cls])


## Nearest road sample within about 12 m, or {}.
func _near_road(p: Vector2, drivable_only := true) -> Dictionary:
	var best := INF
	var out := {}
	var key := Vector2i(floori(p.x / 12.0), floori(p.y / 12.0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for e in _grid.get(key + Vector2i(dx, dy), []):
				if drivable_only and not (e[3] in ["primary", "unclassified", "residential", "service"]):
					continue
				var dd: float = (e[0] as Vector2).distance_to(p)
				if dd < best:
					best = dd
					out = {"point": e[0], "dir": e[1], "half": e[2], "dist": dd, "class": e[3]}
	return out


## How far the kerb stands above the carriageway at p: lower at crossings and
## at NVDB's lowered kerbs, with a 1.2 m ramp.
func _reveal(p: Vector2) -> float:
	var f := 1.0
	for e in _low:
		var dd: float = (e[0] as Vector2).distance_to(p)
		f = minf(f, smoothstep(float(e[1]), float(e[1]) + 1.2, dd))
	return lerpf(KERB_LOW, KERB_REVEAL, f)


## Where a point object stands. Objects without their own geometry are moved
## off the centreline to their side of the road.
func _place(r: Dictionary) -> Vector2:
	var p := Vector2(r["x"], r["z"])
	if not r["exact"] and r.has("left") and r.get("side", "") in ["V", "H"]:
		var left := Vector2(r["left"][0], r["left"][1])
		p += left * (OFF_ROAD_M if r["side"] == "V" else -OFF_ROAD_M)
	return p


## Polyline of a record, cut to the terrain and resampled so it follows the ground.
func _line(r: Dictionary, step: float) -> Array:
	var runs := []
	var cur := PackedVector2Array()
	var pts: Array = r["points"]
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n + (1 if i == pts.size() - 2 else 0):
			var p := a.lerp(b, float(k) / n)
			if _inside(p) and _g(p) > 0.3:
				cur.push_back(p)
			else:
				if cur.size() > 1:
					runs.push_back(cur)
				cur = PackedVector2Array()
	if cur.size() > 1:
		runs.push_back(cur)
	return runs


static func _dir_at(run: PackedVector2Array, i: int) -> Vector2:
	return (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()


## Unit vector across the run, pointing to the side the nearest road is on
## (the same side for the whole run), or away from it.
func _road_side(run: PackedVector2Array) -> float:
	var vote := 0.0
	for i in run.size():
		var nr := _near_road(run[i])
		if nr.is_empty():
			continue
		var dir := _dir_at(run, i)
		var left := Vector2(dir.y, -dir.x)
		vote += signf(left.dot((nr["point"] as Vector2) - run[i]))
	return 1.0 if vote >= 0.0 else -1.0


## Extrudes a cross-section along a run. `profile(i)` gives the section at
## sample i as [[across, y], ...] with across measured from the run towards
## `side`, y absolute. Faces are lit from outside the closed section.
func _extrude(s: Soup, run: PackedVector2Array, side: float, profile: Callable, col: Color, uv_scale: float,
		caps := true) -> void:
	var prev := []
	var dist := 0.0
	for i in run.size():
		var dir := _dir_at(run, i)
		var across := Vector2(dir.y, -dir.x) * side
		var sec := []
		for q in profile.call(i):
			sec.push_back(_v3(run[i] + across * float(q[0]), float(q[1])))
		if i > 0:
			var len := run[i - 1].distance_to(run[i])
			var centre: Vector3 = (prev[0] + prev[prev.size() - 1] + sec[0] + sec[sec.size() - 1]) * 0.25
			var v := 0.0
			for k in sec.size() - 1:
				var a: Vector3 = prev[k]
				var b: Vector3 = sec[k]
				var c: Vector3 = sec[k + 1]
				var e: Vector3 = prev[k + 1]
				var want := ((a + b + c + e) * 0.25 - centre)
				var w := a.distance_to(e)
				s.quad(a, b, c, e, want, col, Vector2(dist, v) * uv_scale, Vector2(dist + len, v) * uv_scale,
						Vector2(dist + len, v + w) * uv_scale, Vector2(dist, v + w) * uv_scale)
				v += w
			dist += len
		if caps and (i == 0 or i == run.size() - 1) and sec.size() >= 3:
			var want := Vector3(-dir.x, 0, -dir.y) if i == 0 else Vector3(dir.x, 0, dir.y)
			for k in range(1, sec.size() - 1):
				s.tri(sec[0], sec[k], sec[k + 1], want, col)
		prev = sec


## Upright tapering prism with `n` sides.
func _cone(s: Soup, p: Vector2, r0: float, r1: float, y0: float, y1: float, col: Color, n := 8) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var nm := Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5))
		s.quad(_v3(p + d0 * r0, y0), _v3(p + d1 * r0, y0), _v3(p + d1 * r1, y1), _v3(p + d0 * r1, y1),
				Vector3(nm.x, 0, nm.y), col)
		s.tri(_v3(p, y1), _v3(p + d0 * r1, y1), _v3(p + d1 * r1, y1), Vector3.UP, col)


## Box between two points in space with a rectangular section.
func _beam(s: Soup, a: Vector3, b: Vector3, half_w: float, col: Color, half_h := -1.0) -> void:
	if half_h < 0.0:
		half_h = half_w
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var sx := dir.cross(up).normalized() * half_w
	var sy := sx.cross(dir).normalized() * half_h
	for o in [[sx, sy], [sy, -sx], [-sx, -sy], [-sy, sx]]:
		var n: Vector3 = o[0]
		var t: Vector3 = o[1]
		s.quad(a + n + t, b + n + t, b + n - t, a + n - t, n, col)
	s.quad(a + sx + sy, a + sx - sy, a - sx - sy, a - sx + sy, -dir, col)
	s.quad(b + sx + sy, b + sx - sy, b - sx - sy, b - sx + sy, dir, col)


# ---------------------------------------------------------------- street lights

func _lights(recs: Array) -> Array:
	var out := []  # [x, y, z, real, lamp height]
	var real_pts := PackedVector2Array()
	for r in recs:
		var p := _place(r)
		if not _inside(p) or _g(p) < 0.3:
			continue
		var toward := Vector2.ZERO
		if r.has("road"):
			toward = Vector2(r["road"][0], r["road"][1]) - p
		if toward.length() < 0.5:
			var nr := _near_road(p)
			toward = ((nr["point"] as Vector2) - p) if not nr.is_empty() else Vector2(1, 0)
		# Real: mast type, visible length and whether there is an arm, where NVDB has them.
		# GENERATED otherwise: 8 m on the county road, 7 m wooden poles elsewhere.
		var kind: String = r.get("mast", "") if r.get("mast") != null else ""
		var county: bool = r.get("owner", "") == "Fylkeskommune"
		if kind == "":
			kind = "Stålmast, konisk" if county else "Tremast"
		var h: float = float(r["height"]) if r.get("height") != null else (8.0 if county else 7.0)
		var wood := kind == "Tremast"
		var arm: bool = r["arm"] if r.get("arm") != null else wood
		var lamp_h := _light(p, toward.normalized(), h, wood, arm)
		out.push_back([p.x, _g(p), p.y, true, lamp_h])
		real_pts.push_back(p)
	# GENERATED street lights where NVDB has none: wooden poles on one side, evenly spaced.
	for ri in _roads.size():
		var road: Dictionary = d.roads[ri]
		if not (road["class"] in ["residential", "unclassified"]) or "bridge" in road["flags"]:
			continue
		var line: PackedVector2Array = _roads[ri]
		var run := FILL_SPACING_M * 0.5
		for i in line.size() - 1:
			run += line[i].distance_to(line[i + 1])
			if run < FILL_SPACING_M:
				continue
			run = 0.0
			var dir := (line[i + 1] - line[i]).normalized()
			var p := line[i] + Vector2(-dir.y, dir.x) * (float(road["assumed_width_m"]) * 0.5 + 1.2)
			if not _inside(p) or _g(p) < 0.5:
				continue
			var clear := true
			for q in real_pts:
				if q.distance_to(p) < FILL_CLEAR_M:
					clear = false
					break
			if not clear:
				continue
			for l in out:
				if not l[3] and Vector2(l[0], l[2]).distance_to(p) < FILL_SPACING_M * 0.6:
					clear = false
					break
			if clear:
				var lamp_h := _light(p, -Vector2(-dir.y, dir.x), 7.0, true, true)
				out.push_back([p.x, _g(p), p.y, false, lamp_h])
	return out


## One street light. GENERATED shapes: a tapering round steel mast on a base
## flange, or a wooden pole with a steel bracket; a flat LED luminaire (NVDB
## names LED road luminaires on Fv281). Returns the lamp's height over the ground.
func _light(p: Vector2, toward: Vector2, height: float, wood: bool, arm: bool) -> float:
	var metal: Soup = _s["metal"]
	var g := _g(p)
	var top := Vector3(p.x, g + height, p.y)
	var t3 := Vector3(toward.x, 0, toward.y)
	var head_at := top
	if wood:
		_cone(_s["matte"], p, 0.12, 0.085, g - 0.3, g + height + 0.25, WOOD)
		head_at = top + t3 * 0.9 + Vector3(0, 0.25, 0)
		_beam(metal, top + t3 * 0.08, head_at, 0.022, GALV)
		_beam(metal, top + t3 * 0.08 - Vector3(0, 0.55, 0), top + t3 * 0.55 + Vector3(0, 0.12, 0), 0.015, GALV)
	else:
		_cone(metal, p, 0.14, 0.14, g - 0.05, g + 0.03, GALV, 10)          # base flange
		_cone(metal, p, 0.085, 0.038, g + 0.03, g + height, GALV, 10)
		if arm:
			head_at = top + t3 * 1.5 + Vector3(0, 0.25, 0)
			_beam(metal, top - Vector3(0, 0.05, 0), head_at, 0.028, GALV)
		else:
			head_at = top + t3 * 0.12 + Vector3(0, 0.04, 0)
	# luminaire: 0.62 x 0.30 x 0.08 m, tilted 5 degrees up, lens underneath
	var side := Vector3(-toward.y, 0, toward.x) * 0.15
	var tilt := (t3 + Vector3(0, 0.087, 0)).normalized()
	var a := head_at - tilt * 0.05
	var b := head_at + tilt * 0.62
	var up := Vector3(0, 0.045, 0)
	metal.quad(a + side + up, b + side + up * 0.6, b - side + up * 0.6, a - side + up, Vector3.UP, STEEL)
	for o in [side, -side]:
		metal.quad(a + o - up, b + o - up, b + o + up * 0.6, a + o + up, o, STEEL)
	metal.quad(b + side - up, b - side - up, b - side + up * 0.6, b + side + up * 0.6, t3, STEEL)
	metal.quad(a + side - up, a - side - up, a - side + up, a + side + up, -t3, STEEL)
	metal.quad(a + side - up, b + side - up, b - side - up, a - side - up, Vector3.DOWN, STEEL)
	var l0 := a + tilt * 0.14 - up * 1.05
	var l1 := b - tilt * 0.06 - up * 1.05
	(_s["lens"] as Soup).quad(l0 + side * 0.8, l1 + side * 0.8, l1 - side * 0.8, l0 - side * 0.8, Vector3.DOWN,
			Color(1.0, 0.95, 0.82))
	return head_at.y - g


# ---------------------------------------------------------------- signs

static func _clean_text(t: String) -> String:
	# NVDB writes symbols on a sign as @code@: 552 and 767 are the parking symbol.
	var out := ""
	var parts := t.split("@")
	for i in parts.size():
		if i % 2 == 0:
			out += parts[i]
		elif parts[i] in ["552", "767"]:
			out += "P "
	return out.strip_edges().replace("  ", " ")


func _signs(recs: Array) -> Array:
	var metal: Soup = _s["metal"]
	var out := []  # [x, y, z, number, how the face was made: official | text | drawn]
	var posts := {}
	var order := []
	for r in recs:
		var key = r["post"] if r.get("post") != null else r["id"]
		if not posts.has(key):
			posts[key] = []
			order.push_back(key)
		posts[key].push_back(r)
	for key in order:
		var group: Array = posts[key]
		var p := _place(group[0])
		if not _inside(p) or _g(p) < 0.3:
			continue
		var g := _g(p)
		var sizes := []
		var total := 0.0
		for r: Dictionary in group:
			var sz := _plate_size(r)
			sizes.push_back(sz)
			total += sz.y + 0.04
		# GENERATED mounting height; the plates of one post are stacked in NVDB's order.
		var y := g + SIGN_CLEAR_M + total
		_cone(metal, p, 0.030, 0.030, g - 0.2, y + 0.05, GALV, 8)  # 60 mm post (NVDB: "Stolpe 60,3 mm")
		for gi in group.size():
			var r: Dictionary = group[gi]
			var sz: Vector2 = sizes[gi]
			var dir := Vector2(0, 1)
			if r.has("left"):
				dir = Vector2(-float(r["left"][1]), float(r["left"][0]))
			var away := Vector2.ZERO
			if r.has("road"):
				away = (p - Vector2(r["road"][0], r["road"][1]))
			away = away.normalized() if away.length() > 0.3 else Vector2(-dir.y, dir.x)
			var normals := []
			match r.get("facing", ""):
				"Trafikk i metreringsretning": normals = [-dir]
				"Trafikk mot metreringsretning": normals = [dir]
				"Parallelt fra veg": normals = [away]
				"Parallelt mot veg": normals = [-away]
				_: normals = [-dir, dir]
			var how := "drawn"
			var cy := y - sz.y * 0.5
			for ni in normals.size():
				var nm: Vector2 = normals[ni]
				how = _plate(Vector3(p.x, cy, p.y) + Vector3(nm.x, 0, nm.y) * 0.04, nm, r, sz, ni == 1)
			# clamp bands round the post
			_cone(metal, p, 0.036, 0.036, cy - 0.04, cy + 0.04, GALV, 8)
			y -= sz.y + 0.04
			out.push_back([p.x, g, p.y, r["no"], how])
	return out


## Plate width and height in metres. Real: the shape (from the sign number and
## the official drawing's proportions) and NVDB's size class where it has one.
## GENERATED: the dimensions per class, after the usual small and medium sizes.
func _plate_size(r: Dictionary) -> Vector2:
	var no: String = r["no"]
	var base := no.split(".")[0]
	var k := 1.3 if r.get("storrelse", "") == "Middels størrelse" else 1.0
	var text := _clean_text(r.get("tekst", "") if r.get("tekst") != null else "")
	match base:
		"729", "727":
			return Vector2(maxf(0.7, text.length() * 0.085 + 0.22), 0.20)
		"713":
			return Vector2(maxf(0.9, text.length() * 0.085 + 0.45), 0.25)
		"723":
			return Vector2(0.36, 0.22)
		"804", "808":
			var lines := maxi(1, ceili(text.length() / 16.0))
			return Vector2(0.60, 0.16 + 0.09 * (lines - 1) if text != "" else 0.20)
	var w := 0.6 * k
	if base.left(1) == "1" or base == "202":
		w = 0.7 * k
	elif base == "206":
		w = 0.71 * k
	elif base in ["828"]:
		w = 0.25 * k
	elif base == "376":
		return Vector2(0.6 * k, 0.8 * k)
	var aspect := 1.0
	if _atlas.has(no):
		aspect = float(_atlas[no]["aspect"])
	elif _atlas.has(base):
		aspect = float(_atlas[base]["aspect"])
	return Vector2(w, w * aspect)


## One sign face, `size` metres, centred at c and facing nm.
func _plate(c: Vector3, nm: Vector2, r: Dictionary, size: Vector2, is_back_face: bool) -> String:
	var no: String = r["no"]
	var base := no.split(".")[0]
	var n3 := Vector3(nm.x, 0, nm.y)
	var right := Vector3(nm.y, 0, -nm.x)  # to the viewer's right when facing the plate
	var key := no if _atlas.has(no) else (base if _atlas.has(base) else "")
	if key != "":
		# Real face: the official drawing, from the atlas.
		var uv: Array = _atlas[key]["uv"]
		var hx := right * size.x * 0.5
		var hy := Vector3.UP * size.y * 0.5
		(_s["signface"] as Soup).quad(c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy, n3, Color(1, 1, 1),
				Vector2(uv[0], uv[1] + uv[3]), Vector2(uv[0] + uv[2], uv[1] + uv[3]),
				Vector2(uv[0] + uv[2], uv[1]), Vector2(uv[0], uv[1]))
		return "official"
	var s: Soup = _s["sign"]
	var text := _clean_text(r.get("tekst", "") if r.get("tekst") != null else "")
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var layers := []
	var how := "text" if text != "" else "drawn"
	var ink := BLACK
	var label_w := size.x - 0.08
	var label_off := 0.0
	if base == "713":
		# direction sign: yellow, black edge, pointed towards its target. The
		# point is real (V or H in the sign number); on the back face it mirrors.
		var pt := hw if no.ends_with("H") else -hw
		if is_back_face:
			pt = -pt
		layers = [[PackedVector2Array([Vector2(-pt, hh), Vector2(pt * 0.72, hh), Vector2(pt, 0.0), Vector2(pt * 0.72, -hh), Vector2(-pt, -hh)]), BLACK],
				[PackedVector2Array([Vector2(-pt * 0.97, hh - 0.015), Vector2(pt * 0.71, hh - 0.015), Vector2(pt * 0.95, 0.0), Vector2(pt * 0.71, -hh + 0.015), Vector2(-pt * 0.97, -hh + 0.015)]), YELLOW]]
		label_w = size.x * 0.66
		label_off = -signf(pt) * size.x * 0.10
	elif base == "727":
		layers = [[_rect(0.0, 0.0, hw, hh), BLACK], [_rect(0.0, 0.0, hw - 0.012, hh - 0.012), YELLOW]]
	elif base == "376":
		# parking zone: no official file was found. White panel, blue disc with
		# red ring and bar, and NVDB's real text under it.
		layers = [[_rect(0.0, 0.0, hw, hh), BLACK], [_rect(0.0, 0.0, hw - 0.012, hh - 0.012), WHITE],
				[_ngon(24, hw * 0.62, 0.0, Vector2(0, hh * 0.28)), Color(0.78, 0.08, 0.10)],
				[_ngon(24, hw * 0.48, 0.0, Vector2(0, hh * 0.28)), Color(0.05, 0.25, 0.62)],
				[_bar(hw * 0.60, 0.028, -PI / 4.0, Vector2(0, hh * 0.28)), Color(0.78, 0.08, 0.10)]]
		how = "drawn"
		if text != "":
			_labels.push_back([c + n3 * 0.02 - Vector3.UP * hh * 0.66, n3, text, 0.055, ink, size.x - 0.08])
		text = ""
	else:
		# street name, road number, sub-signs: white plate with a black edge
		layers = [[_rect(0.0, 0.0, hw, hh), BLACK], [_rect(0.0, 0.0, hw - 0.010, hh - 0.010), WHITE]]
	var lift := 0.0
	for l in layers:
		_face(s, c + n3 * lift, right, n3, l[0], l[1])
		lift += 0.004
	_face(_s["metal"], c - n3 * 0.006, right, -n3, layers[0][0], GALV)  # galvanised back
	if text != "":
		var letter := 0.105 if base in ["729", "727", "713"] else (0.12 if base == "723" else 0.07)
		_labels.push_back([c + n3 * (lift + 0.004) + right * label_off, n3, text, letter, ink, label_w])
	return how


func _face(s: Soup, c: Vector3, right: Vector3, n3: Vector3, pts: PackedVector2Array, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	for i in range(0, idx.size(), 3):
		s.tri(c + right * pts[idx[i]].x + Vector3.UP * pts[idx[i]].y,
				c + right * pts[idx[i + 1]].x + Vector3.UP * pts[idx[i + 1]].y,
				c + right * pts[idx[i + 2]].x + Vector3.UP * pts[idx[i + 2]].y, n3, col)


static func _ngon(n: int, r: float, rot: float, off := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.push_back(off + Vector2(cos(rot + TAU * i / n), sin(rot + TAU * i / n)) * r)
	return out


static func _rect(cx: float, cy: float, hw: float, hh: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(cx - hw, cy - hh), Vector2(cx + hw, cy - hh), Vector2(cx + hw, cy + hh), Vector2(cx - hw, cy + hh)])


static func _bar(half_len: float, half_w: float, rot: float, off := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in [Vector2(-half_len, -half_w), Vector2(half_len, -half_w), Vector2(half_len, half_w), Vector2(-half_len, half_w)]:
		out.push_back(off + p.rotated(rot))
	return out


# ---------------------------------------------------------------- kerbs and pavements

## Granite or concrete kerb stone: upright face to the road with a 2 cm bevel,
## 15 cm wide on top. The line and the material are real; the section is
## GENERATED. The top drops to 2 cm at crossings and lowered kerbs.
func _kerb(r: Dictionary) -> void:
	var granite: bool = r["material"] == "Granitt"
	var col := Color(0.86, 0.86, 0.85) if granite else Color(0.80, 0.80, 0.78)
	var s: Soup = _s["kerb"] if granite else _s["concrete"]
	for run: PackedVector2Array in _line(r, 1.0):
		var side := -_road_side(run)  # the section is measured away from the road
		var prof := func(i: int) -> Array:
			var g := _g(run[i])
			# the first and last stone of a run slope down into the surface (GENERATED)
			var end := 0.0 if (i == 0 or i == run.size() - 1) else 1.0
			var top := g + ROAD_TOP + maxf(_reveal(run[i]) * end, 0.025)
			return [[0.0, g - 0.30], [0.0, top - 0.02], [0.02, top], [KERB_W, top], [KERB_W, g - 0.30]]
		_extrude(s, run, side, prof, col, 1.1)


## Pavement: worn asphalt, level with the top of the kerb, edges carried down
## into the ground so there is no gap on a slope. Line and width are real.
func _pavement(r: Dictionary) -> void:
	var s: Soup = _s["paving"]
	var w: float = r["width"] if r["width"] != null else 2.5
	var col := Color(0.80, 0.80, 0.80)
	for run: PackedVector2Array in _line(r, 2.0):
		for i in run.size() - 1:
			var a := run[i]
			var b := run[i + 1]
			if a.distance_to(b) < 0.01:
				continue
			var da := _dir_at(run, i)
			var db := _dir_at(run, i + 1)
			var sa := Vector2(-da.y, da.x) * w * 0.5
			var sb := Vector2(-db.y, db.x) * w * 0.5
			# The two ends ramp down to the level of the carriageway over one
			# sample (GENERATED), so a pavement does not end in a step.
			var ea := 0.0 if (i == 0 or i == run.size() - 1) else 1.0
			var eb := 0.0 if (i + 1 == run.size() - 1) else 1.0
			var ya := _g(a) + ROAD_TOP + _reveal(a) * ea + 0.004
			var yb := _g(b) + ROAD_TOP + _reveal(b) * eb + 0.004
			var q := [a + sa, b + sb, b - sb, a - sa]
			s.quad(_v3(q[0], ya), _v3(q[1], yb), _v3(q[2], yb), _v3(q[3], ya), Vector3.UP, col,
					q[0] * 0.35, q[1] * 0.35, q[2] * 0.35, q[3] * 0.35)
			for sg in [1.0, -1.0]:
				var oa: Vector2 = sa * float(sg)
				var ob: Vector2 = sb * float(sg)
				s.quad(_v3(a + oa, ya - 0.5), _v3(b + ob, yb - 0.5), _v3(b + ob, yb), _v3(a + oa, ya),
						Vector3(oa.x, 0, oa.y), col.darkened(0.25), (a + oa) * 0.35, (b + ob) * 0.35,
						(b + ob) * 0.35 + Vector2(0, 0.17), (a + oa) * 0.35 + Vector2(0, 0.17))


## Raised concrete divider between the road and a foot and cycle path.
func _divider(r: Dictionary) -> void:
	var w: float = r["width"] if r["width"] != null else 0.6
	for run: PackedVector2Array in _line(r, 2.0):
		var prof := func(i: int) -> Array:
			var g := _g(run[i])
			var top := g + ROAD_TOP + _reveal(run[i])
			return [[-w * 0.5, g - 0.3], [-w * 0.5, top - 0.02], [-w * 0.5 + 0.02, top], [w * 0.5 - 0.02, top],
					[w * 0.5, top - 0.02], [w * 0.5, g - 0.3]]
		_extrude(_s["concrete"], run, 1.0, prof, Color(0.82, 0.82, 0.80), 0.6)


# ---------------------------------------------------------------- walls, fences, rails

## Retaining wall: stands on the lower ground and reaches the higher ground
## behind it, with a capping stone. Line, type and visible height are real.
## Where the 2 m terrain has no step at the wall, the wall takes NVDB's visible
## height and GENERATED earth is banked up behind it.
func _wall(r: Dictionary) -> void:
	var h: float = r["height"] if r["height"] != null else 1.0
	var stone: bool = (r["type"] as String).begins_with("Naturstein")
	var s: Soup = _s["rockwall"] if stone else _s["concrete"]
	var col := Color(1.25, 1.22, 1.18) if stone else Color(0.84, 0.84, 0.82)
	var cap_col := Color(0.78, 0.78, 0.77)
	for run: PackedVector2Array in _line(r, 1.5):
		var road := _road_side(run)
		var lows := PackedFloat32Array()
		var tops := PackedFloat32Array()
		var fill := []
		for i in run.size():
			var dir := _dir_at(run, i)
			var across := Vector2(dir.y, -dir.x)
			var g0 := _g(run[i] + across * 0.9)
			var g1 := _g(run[i] - across * 0.9)
			var low := minf(g0, g1)
			var high := maxf(g0, g1)
			lows.push_back(low)
			if high - low >= 0.35:
				tops.push_back(high + 0.10)
				fill.push_back(false)
			else:
				tops.push_back(low + h)
				fill.push_back(true)
		for _pass in 2:
			var sm := tops.duplicate()
			for i in range(1, tops.size() - 1):
				sm[i] = (tops[i - 1] + tops[i] + tops[i + 1]) / 3.0
			tops = sm
		var prof := func(i: int) -> Array:
			return [[-0.20, lows[i] - 0.5], [-0.17, tops[i]], [0.17, tops[i]], [0.20, lows[i] - 0.5]]
		_extrude(s, run, 1.0, prof, col, 1.1 if stone else 0.5)
		var cap := func(i: int) -> Array:
			return [[-0.23, tops[i]], [-0.23, tops[i] + 0.07], [0.23, tops[i] + 0.07], [0.23, tops[i]]]
		_extrude(_s["kerb"], run, 1.0, cap, cap_col, 1.1)
		# earth behind the wall, on the side away from the road
		for i in run.size() - 1:
			if not (fill[i] and fill[i + 1]):
				continue
			var da := _dir_at(run, i)
			var db := _dir_at(run, i + 1)
			var oa := Vector2(da.y, -da.x) * -road
			var ob := Vector2(db.y, -db.x) * -road
			var a0 := run[i] + oa * 0.17
			var b0 := run[i + 1] + ob * 0.17
			var a1 := run[i] + oa * 3.2
			var b1 := run[i + 1] + ob * 3.2
			(_s["fill"] as Soup).quad(_v3(a0, tops[i] - 0.04), _v3(b0, tops[i + 1] - 0.04), _v3(b1, _g(b1) - 0.02),
					_v3(a1, _g(a1) - 0.02), Vector3.UP, Color(1, 1, 1), a0 * 0.28, b0 * 0.28, b1 * 0.28, a1 * 0.28)


## Chain-link or aluminium fence: round posts, a top rail and wire mesh with a
## scanned texture. Line, type and height are real; post spacing is GENERATED.
func _fence(r: Dictionary) -> void:
	var metal: Soup = _s["metal"]
	var mesh: Soup = _s["mesh"]
	var h: float = r["height"] if r["height"] != null else 1.1
	var green: bool = (r["type"] as String).contains("plastbelagt")
	var col := Color(0.14, 0.30, 0.20) if green else GALV
	var wire := Color(0.45, 0.80, 0.55) if green else Color(1, 1, 1)
	for run: PackedVector2Array in _line(r, 2.5):
		var dist := 0.0
		for i in run.size():
			var g := _g(run[i])
			_cone(metal, run[i], 0.024, 0.024, g - 0.2, g + h + 0.03, col, 6)
			if i == run.size() - 1:
				break
			var a := run[i]
			var b := run[i + 1]
			var ga := _g(a)
			var gb := _g(b)
			var len := a.distance_to(b)
			_beam(metal, _v3(a, ga + h), _v3(b, gb + h), 0.017, col)
			var e := (b - a).normalized()
			mesh.quad(_v3(a, ga + 0.04), _v3(b, gb + 0.04), _v3(b, gb + h), _v3(a, ga + h), Vector3(-e.y, 0, e.x), wire,
					Vector2(dist, h) * 1.6, Vector2(dist + len, h) * 1.6, Vector2(dist + len, 0) * 1.6, Vector2(dist, 0) * 1.6)
			dist += len


## Guard rail: W-profile steel beam on posts, or a concrete barrier. Line,
## type and post spacing are real; the profile is GENERATED after the standard.
func _guardrail(r: Dictionary) -> void:
	if (r["type"] as String).begins_with("Betong"):
		var h: float = r["height"] if r["height"] != null else 0.7
		for run: PackedVector2Array in _line(r, 2.0):
			var prof := func(i: int) -> Array:
				var g := _g(run[i])
				return [[-0.22, g - 0.3], [-0.20, g + 0.15], [-0.09, g + h], [0.09, g + h], [0.20, g + 0.15], [0.22, g - 0.3]]
			_extrude(_s["concrete"], run, 1.0, prof, Color(0.84, 0.84, 0.82), 0.5)
		return
	for run: PackedVector2Array in _line(r, 2.0):
		var side := _road_side(run)
		for i in range(0, run.size(), 2):  # posts 4 m apart
			var p := run[i] - Vector2(_dir_at(run, i).y, -_dir_at(run, i).x) * side * 0.10
			var g := _g(p)
			_beam(_s["matte"], _v3(p, g - 0.4), _v3(p, g + 0.72), 0.07, WOOD)
		var prof := func(i: int) -> Array:
			var g := _g(run[i])
			return [[0.0, g + 0.44], [0.045, g + 0.49], [0.045, g + 0.53], [0.012, g + 0.59], [0.045, g + 0.65],
					[0.045, g + 0.69], [0.0, g + 0.74], [-0.006, g + 0.74], [-0.006, g + 0.44]]
		_extrude(_s["metal"], run, side, prof, GALV, 1.0)


## Bus shelter on its real footprint. GENERATED: 2.3 m high, steel frame, glass
## back and ends, a roof that reaches out over the front, a bench.
func _shelter(r: Dictionary) -> void:
	if not r["exact"] or (r["points"] as Array).size() < 4:
		return
	var metal: Soup = _s["metal"]
	var glass: Soup = _s["glass"]
	var pts := PackedVector2Array()
	for q in (r["points"] as Array).slice(0, 4):
		pts.push_back(Vector2(q[0], q[1]))
	var cen := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	if not _inside(cen):
		return
	var g := _g(cen) + ROAD_TOP
	var nr := _near_road(cen)
	var road_p: Vector2 = nr.get("point", cen + Vector2(1, 0))
	var open_edge := 0
	var best := INF
	for i in 4:
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		if a.distance_to(b) < 2.0:
			continue
		var dd := ((a + b) * 0.5).distance_to(road_p)
		if dd < best:
			best = dd
			open_edge = i
	var front := ((pts[open_edge] + pts[(open_edge + 1) % 4]) * 0.5 - cen).normalized()
	var frame := Color(0.20, 0.22, 0.24)
	for i in 4:
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		_beam(metal, _v3(a, g - 0.1), _v3(a, g + 2.3), 0.035, frame)
		_beam(metal, _v3(a, g + 2.26), _v3(b, g + 2.26), 0.03, frame, 0.04)
		if i == open_edge:
			continue
		_beam(metal, _v3(a, g + 0.14), _v3(b, g + 0.14), 0.025, frame)
		var e := (b - a).normalized()
		var nm := Vector3(-e.y, 0, e.x)
		var ia := a + e * 0.05
		var ib := b - e * 0.05
		for sg in [1.0, -1.0]:
			glass.quad(_v3(ia, g + 0.17), _v3(ib, g + 0.17), _v3(ib, g + 2.22), _v3(ia, g + 2.22), nm * float(sg), Color(1, 1, 1))
	var roof := PackedVector2Array()
	for p in pts:
		roof.push_back(cen + (p - cen) * 1.06 + front * (0.35 if (p - cen).dot(front) > 0.0 else 0.0))
	metal.quad(_v3(roof[0], g + 2.38), _v3(roof[1], g + 2.38), _v3(roof[2], g + 2.38), _v3(roof[3], g + 2.38), Vector3.UP, frame)
	metal.quad(_v3(roof[0], g + 2.30), _v3(roof[1], g + 2.30), _v3(roof[2], g + 2.30), _v3(roof[3], g + 2.30), Vector3.DOWN, Color(0.8, 0.8, 0.8))
	var rc := (roof[0] + roof[1] + roof[2] + roof[3]) * 0.25
	for i in 4:
		var a := roof[i]
		var b := roof[(i + 1) % 4]
		var e := (b - a).normalized()
		var on := Vector2(e.y, -e.x)
		if on.dot((a + b) * 0.5 - rc) < 0.0:
			on = -on
		metal.quad(_v3(a, g + 2.30), _v3(b, g + 2.30), _v3(b, g + 2.38), _v3(a, g + 2.38), Vector3(on.x, 0, on.y), frame)
	# bench along the back wall: two slats on steel legs
	var back := (open_edge + 2) % 4
	var ba := pts[back].lerp(pts[(back + 1) % 4], 0.12) + front * 0.30
	var bb := pts[back].lerp(pts[(back + 1) % 4], 0.88) + front * 0.30
	for o in [0.0, 0.16]:
		_beam(_s["matte"], _v3(ba + front * o, g + 0.46), _v3(bb + front * o, g + 0.46), 0.07, Color(0.50, 0.38, 0.26), 0.02)
	for t in [0.1, 0.9]:
		var lp := ba.lerp(bb, t) + front * 0.08
		_beam(metal, _v3(lp, g), _v3(lp, g + 0.44), 0.02, frame)


# ---------------------------------------------------------------- on the ground

## Speed hump: 4 m long across the full road, 10 cm high, also in the
## collision shape (ramps of 1 in 10, gentle for the vehicle model).
func _hump(r: Dictionary) -> void:
	var p := Vector2(r["x"], r["z"])
	var nr := _near_road(p)
	if nr.is_empty() or float(nr["dist"]) > 8.0 or not _inside(p):
		return
	var s: Soup = _s["hump"]
	var c: Vector2 = nr["point"]
	var dir: Vector2 = nr["dir"]
	var side := Vector2(-dir.y, dir.x) * float(nr["half"])
	var prof := [[-2.0, 0.0], [-1.2, 0.08], [-0.6, 0.10], [0.6, 0.10], [1.2, 0.08], [2.0, 0.0]]
	var lift := ROAD_TOP + 0.02
	for i in prof.size() - 1:
		var a: Vector2 = c + dir * float(prof[i][0])
		var b: Vector2 = c + dir * float(prof[i + 1][0])
		s.quad(_v3(a + side, _g(a) + lift + float(prof[i][1])), _v3(b + side, _g(b) + lift + float(prof[i + 1][1])),
				_v3(b - side, _g(b) + lift + float(prof[i + 1][1])), _v3(a - side, _g(a) + lift + float(prof[i][1])),
				Vector3.UP, Color(1, 1, 1), (a + side) * 0.22, (b + side) * 0.22, (b - side) * 0.22, (a - side) * 0.22)


## Manhole cover or gully grate, flush with what it sits in. Place and cover
## type are real; the 65 cm size is GENERATED.
func _manhole(r: Dictionary) -> void:
	var p := Vector2(r["x"], r["z"])
	if not _inside(p) or _g(p) < 0.3:
		return
	var place: String = r.get("place", "")
	var nr := _near_road(p)
	var y := _g(p) + 0.03
	if place in ["I fortau", "I g/s-veg"]:
		y = _g(p) + ROAD_TOP + _reveal(p) + 0.006
	elif place == "I vegbane" or (not nr.is_empty() and float(nr["dist"]) < float(nr["half"]) - 0.3):
		y = _g(p) + ROAD_TOP + 0.006
	var cover: String = r.get("cover", "")
	var s: Soup = _s["iron"]
	var concrete := cover.contains("betong")
	var col := Color(0.55, 0.55, 0.53) if concrete else Color(0.13, 0.12, 0.12)
	if cover.contains("rist") or cover.contains("Slukrist"):
		var q := _rect(p.x, p.y, 0.22, 0.22)
		s.quad(_v3(q[0], y), _v3(q[1], y), _v3(q[2], y), _v3(q[3], y), Vector3.UP, col)
		for k in 5:  # the slots
			var x := p.x - 0.16 + k * 0.08
			s.quad(Vector3(x - 0.015, y + 0.002, p.y - 0.18), Vector3(x + 0.015, y + 0.002, p.y - 0.18),
					Vector3(x + 0.015, y + 0.002, p.y + 0.18), Vector3(x - 0.015, y + 0.002, p.y + 0.18), Vector3.UP, Color(0.02, 0.02, 0.02))
		return
	# Round cover: a scanned cast-iron cover as a decal, flush with the surface.
	var m: Soup = _s["manhole"]
	var q := _rect(p.x, p.y, 0.40, 0.40)
	var tint := Color(1, 1, 1) if not concrete else Color(1.5, 1.5, 1.45)
	m.quad(_v3(q[0], y), _v3(q[1], y), _v3(q[2], y), _v3(q[3], y), Vector3.UP, tint,
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


## Litter bin on a post. The place is real; the shape is GENERATED.
func _bin(r: Dictionary) -> void:
	var p := _place(r)
	if not _inside(p) or _g(p) < 0.3:
		return
	var g := _g(p)
	_cone(_s["metal"], p, 0.03, 0.03, g - 0.1, g + 1.15, GALV, 6)
	_cone(_s["matte"], p + Vector2(0.20, 0.0), 0.15, 0.17, g + 0.55, g + 1.05, Color(0.12, 0.28, 0.16), 10)


## Timetable board at a bus stop. The place is real; the shape is GENERATED.
func _timetable(r: Dictionary) -> void:
	var p := _place(r)
	if not _inside(p) or _g(p) < 0.3:
		return
	var g := _g(p)
	var nr := _near_road(p)
	var dir: Vector2 = nr.get("dir", Vector2(1, 0))
	_cone(_s["metal"], p, 0.03, 0.03, g - 0.1, g + 2.0, GALV, 6)
	var a := _v3(p - dir * 0.21, g + 1.55)
	var b := _v3(p + dir * 0.21, g + 1.55)
	_beam(_s["metal"], a, b, 0.02, STEEL, 0.30)
	var nm := Vector3(-dir.y, 0, dir.x)
	for sg in [1.0, -1.0]:
		var o: Vector3 = nm * (0.022 * float(sg))
		(_s["sign"] as Soup).quad(a + o - Vector3(0, 0.26, 0) + Vector3(dir.x, 0, dir.y) * 0.03,
				b + o - Vector3(0, 0.26, 0) - Vector3(dir.x, 0, dir.y) * 0.03,
				b + o + Vector3(0, 0.26, 0) - Vector3(dir.x, 0, dir.y) * 0.03,
				a + o + Vector3(0, 0.26, 0) + Vector3(dir.x, 0, dir.y) * 0.03, nm * float(sg), WHITE)


## Tactile paving strip (ribbed slabs for the visually impaired), 0.6 m wide.
func _tactile(r: Dictionary) -> void:
	for run: PackedVector2Array in _line(r, 1.0):
		for i in run.size() - 1:
			var a := run[i]
			var b := run[i + 1]
			var e := (b - a).normalized()
			var side := Vector2(-e.y, e.x) * 0.3
			var ya := _g(a) + ROAD_TOP + _reveal(a) + 0.008
			var yb := _g(b) + ROAD_TOP + _reveal(b) + 0.008
			(_s["concrete"] as Soup).quad(_v3(a + side, ya), _v3(b + side, yb), _v3(b - side, yb), _v3(a - side, ya),
					Vector3.UP, Color(0.95, 0.95, 0.92), (a + side) * 2.0, (b + side) * 2.0, (b - side) * 2.0, (a - side) * 2.0)


## Crossings NVDB has and the dataset does not: white stripes over the polygon.
func _crossing(r: Dictionary) -> bool:
	if not r["exact"] or (r["points"] as Array).size() < 4:
		return false
	var pts := PackedVector2Array()
	for q in (r["points"] as Array).slice(0, 4):
		pts.push_back(Vector2(q[0], q[1]))
	var cen := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	if not _inside(cen):
		return false
	for node in d.json.get("pedestrian_crossing_nodes", []):
		if Vector2(node[0], node[1]).distance_to(cen) < 6.0:
			return false
	# stripes run along the short side (the driving direction), repeated along the long side
	var a := pts[0]
	var along := pts[1] - pts[0]
	var across := pts[3] - pts[0]
	if along.length() < across.length():
		var t := along
		along = across
		across = t
	var n := maxi(2, int(along.length() / 1.0))
	var s: Soup = _s["marking"]
	for k in n:
		var t0 := (float(k) + 0.25) / n
		var t1 := (float(k) + 0.75) / n
		var q := [a + along * t0, a + along * t1, a + along * t1 + across, a + along * t0 + across]
		s.quad(_v3(q[0], _g(q[0]) + 0.14), _v3(q[1], _g(q[1]) + 0.14), _v3(q[2], _g(q[2]) + 0.14),
				_v3(q[3], _g(q[3]) + 0.14), Vector3.UP, WHITE)
	return true
