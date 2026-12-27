extends RefCounted
## Roadside objects for the world build, from data/nvdb.json (NVDB, Statens
## vegvesen, NLOD; fetched by tools/fetch_nvdb.py).
##
## Real: where each street light, sign, kerb, pavement, wall, fence, guard
## rail, traffic divider, speed hump, crossing and bus shelter is, the sign's
## number (so its shape and colours), kerb material, wall and fence heights,
## pavement widths.
## GENERATED (SDD 4.2), marked below: pole heights and shapes, lamp arms, the
## drawing on each sign face, wall and kerb thickness, shelter shape, and the
## street lights along streets where NVDB has none.

const KERB_H := 0.22          # GENERATED: 12 cm above the road surface, which lies 10 cm over the terrain
const KERB_W := 0.15
const PAVEMENT_LIFT := 0.22
const OFF_ROAD_M := 5.0       # GENERATED sideways distance for objects known only by road side
const FILL_SPACING_M := 35.0  # GENERATED spacing of the invented street lights
const FILL_CLEAR_M := 30.0

const STEEL := Color(0.55, 0.57, 0.58)
const GALV := Color(0.66, 0.68, 0.69)
const RED := Color(0.78, 0.08, 0.10)
const BLUE := Color(0.05, 0.25, 0.62)
const YELLOW := Color(0.96, 0.78, 0.10)
const WHITE := Color(0.95, 0.95, 0.94)
const BLACK := Color(0.06, 0.06, 0.06)

var d  # TofteData
var _roads := []  # resampled centrelines from the world builder
var _s := {}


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
	for k in ["metal", "sign", "stone", "paving", "glass", "mesh", "marking"]:
		_s[k] = Soup.new()
	var nv: Dictionary = d.nvdb
	var lights := _lights(nv.get("lights", []))
	var signs := _signs(nv.get("signs", []))
	var solid_before := (_s["metal"] as Soup).v.size()
	for r in nv.get("sidewalks", []):
		_pavement(r)
	for r in nv.get("kerbs", []):
		var granite: bool = r["material"] == "Granitt"
		_strip(_s["stone"], _line(r, 2.0), KERB_W, -0.25, KERB_H,
				Color(0.60, 0.60, 0.59) if granite else Color(0.74, 0.74, 0.72))
	for r in nv.get("dividers", []):
		var w: float = r["width"] if r["width"] != null else 0.6
		_strip(_s["stone"], _line(r, 2.0), w, -0.25, KERB_H + 0.02, Color(0.72, 0.72, 0.70))
	for r in nv.get("walls", []):
		var h: float = r["height"] if r["height"] != null else 1.0
		var stone: bool = (r["type"] as String).begins_with("Naturstein")
		_strip(_s["stone"], _line(r, 2.0), 0.40, -0.4, h, Color(0.52, 0.50, 0.48) if stone else Color(0.74, 0.74, 0.72))
	for r in nv.get("fences", []):
		_fence(r)
	for r in nv.get("guardrails", []):
		_guardrail(r)
	for r in nv.get("shelters", []):
		_shelter(r)
	for r in nv.get("humps", []):
		_hump(r)
	var extra_crossings := 0
	for r in nv.get("crossings", []):
		if _crossing(r):
			extra_crossings += 1

	var collision := PackedVector3Array()
	collision.append_array((_s["metal"] as Soup).v)
	collision.append_array((_s["stone"] as Soup).v)
	var surfaces := {}
	for k in _s:
		surfaces[k] = (_s[k] as Soup).out()
	return {"surfaces": surfaces, "collision": collision, "lights": lights, "signs": signs,
			"counts": {
				"lights_real": lights.filter(func(l): return l[3]).size(),
				"lights_generated": lights.filter(func(l): return not l[3]).size(),
				"signs": signs.size(), "kerbs": (nv.get("kerbs", []) as Array).size(),
				"sidewalks": (nv.get("sidewalks", []) as Array).size(),
				"walls": (nv.get("walls", []) as Array).size(), "fences": (nv.get("fences", []) as Array).size(),
				"guardrails": (nv.get("guardrails", []) as Array).size(),
				"dividers": (nv.get("dividers", []) as Array).size(),
				"humps": (nv.get("humps", []) as Array).size(),
				"shelters": (nv.get("shelters", []) as Array).size(),
				"crossings_added": extra_crossings, "metal_vertices_before_lines": solid_before,
			}}


# ---------------------------------------------------------------- helpers

func _inside(p: Vector2) -> bool:
	return p.x > d.h_x0 + 2.0 and p.y > d.h_z0 + 2.0 and p.x < d.h_x0 + (d.h_cols - 2) * d.h_step \
			and p.y < d.h_z0 + (d.h_rows - 2) * d.h_step


func _g(p: Vector2) -> float:
	return d.ground(p.x, p.y)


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
			elif cur.size() > 1:
				runs.push_back(cur)
				cur = PackedVector2Array()
			else:
				cur = PackedVector2Array()
	if cur.size() > 1:
		runs.push_back(cur)
	return runs


## A wall-like strip along each run: `w` wide, from `y0` to `y1` relative to the ground.
func _strip(s: Soup, runs: Array, w: float, y0: float, y1: float, col: Color) -> void:
	for run: PackedVector2Array in runs:
		var dist := 0.0
		for i in run.size() - 1:
			var a := run[i]
			var b := run[i + 1]
			var len := a.distance_to(b)
			if len < 0.01:
				continue
			var dir := (b - a) / len
			var side := Vector2(-dir.y, dir.x) * w * 0.5
			var ga := _g(a)
			var gb := _g(b)
			for sg in [1.0, -1.0]:
				var o: Vector2 = side * float(sg)
				s.quad(_v3(a + o, ga + y0), _v3(b + o, gb + y0), _v3(b + o, gb + y1), _v3(a + o, ga + y1),
						Vector3(o.x, 0, o.y), col, Vector2(dist, -y0), Vector2(dist + len, -y0),
						Vector2(dist + len, -y1), Vector2(dist, -y1))
			s.quad(_v3(a + side, ga + y1), _v3(b + side, gb + y1), _v3(b - side, gb + y1), _v3(a - side, ga + y1),
					Vector3.UP, col, Vector2(dist, 0), Vector2(dist + len, 0), Vector2(dist + len, w), Vector2(dist, w))
			if i == 0:
				s.quad(_v3(a + side, ga + y0), _v3(a - side, ga + y0), _v3(a - side, ga + y1), _v3(a + side, ga + y1),
						Vector3(-dir.x, 0, -dir.y), col)
			if i == run.size() - 2:
				s.quad(_v3(b + side, gb + y0), _v3(b - side, gb + y0), _v3(b - side, gb + y1), _v3(b + side, gb + y1),
						Vector3(dir.x, 0, dir.y), col)
			dist += len


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Upright prism with `n` sides.
func _pole(s: Soup, p: Vector2, r: float, y0: float, y1: float, col: Color, n := 6) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var pa := p + Vector2(cos(a0), sin(a0)) * r
		var pb := p + Vector2(cos(a1), sin(a1)) * r
		var nm := Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5))
		s.quad(_v3(pa, y0), _v3(pb, y0), _v3(pb, y1), _v3(pa, y1), Vector3(nm.x, 0, nm.y), col)


## Box between two points in space with a square section.
func _beam(s: Soup, a: Vector3, b: Vector3, half: float, col: Color) -> void:
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var sx := dir.cross(up).normalized() * half
	var sy := sx.cross(dir).normalized() * half
	for o in [[sx, sy], [sy, -sx], [-sx, -sy], [-sy, sx]]:
		var n: Vector3 = o[0]
		var t: Vector3 = o[1]
		s.quad(a + n + t, b + n + t, b + n - t, a + n - t, n, col)
	s.quad(a + sx + sy, a + sx - sy, a - sx - sy, a - sx + sy, -dir, col)
	s.quad(b + sx + sy, b + sx - sy, b - sx - sy, b - sx + sy, dir, col)


func _nearest_road(p: Vector2, classes: Array) -> Dictionary:
	var best := INF
	var out := {}
	for ri in _roads.size():
		if not (d.roads[ri]["class"] in classes):
			continue
		var line: PackedVector2Array = _roads[ri]
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			var dd := p.distance_to(q)
			if dd < best:
				best = dd
				out = {"point": q, "dir": (line[i + 1] - line[i]).normalized(), "dist": dd, "index": ri,
						"width": float(d.roads[ri]["assumed_width_m"])}
	return out


# ---------------------------------------------------------------- street lights

func _lights(recs: Array) -> Array:
	var metal: Soup = _s["metal"]
	var out := []  # [x, y, z, real]
	var real_pts := PackedVector2Array()
	for r in recs:
		var p := _place(r)
		if not _inside(p) or _g(p) < 0.3:
			continue
		var toward := Vector2.ZERO
		if r.has("road"):
			toward = Vector2(r["road"][0], r["road"][1]) - p
		if toward.length() < 0.5:
			var nr := _nearest_road(p, ["primary", "unclassified", "residential", "service"])
			toward = (nr["point"] - p) if not nr.is_empty() else Vector2(1, 0)
		# GENERATED: 9 m masts with a long arm on the county road, 6 m on municipal streets.
		var tall: bool = r.get("owner", "") == "Fylkeskommune"
		_light(metal, p, toward.normalized(), 9.0 if tall else 6.0, 1.6 if tall else 0.7)
		out.push_back([p.x, _g(p), p.y, true])
		real_pts.push_back(p)
	# GENERATED street lights where NVDB has none: one side of the street, evenly spaced.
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
				_light(metal, p, -Vector2(-dir.y, dir.x), 6.0, 0.7)
				out.push_back([p.x, _g(p), p.y, false])
	return out


func _light(s: Soup, p: Vector2, toward: Vector2, height: float, arm: float) -> void:
	var g := _g(p)
	_pole(s, p, 0.085, g - 0.3, g + height, GALV)
	var top := Vector3(p.x, g + height, p.y)
	var end := top + Vector3(toward.x, 0.12, toward.y) * arm
	_beam(s, top - Vector3(0, 0.05, 0), end, 0.035, GALV)
	var side := Vector3(-toward.y, 0, toward.x) * 0.13
	var t3 := Vector3(toward.x, 0, toward.y)
	var a := end - t3 * 0.10
	var b := end + t3 * 0.55
	# lamp head: grey housing with a pale lens underneath
	s.quad(a + side + Vector3(0, 0.07, 0), b + side + Vector3(0, 0.07, 0), b - side + Vector3(0, 0.07, 0),
			a - side + Vector3(0, 0.07, 0), Vector3.UP, STEEL)
	s.quad(a + side - Vector3(0, 0.04, 0), b + side - Vector3(0, 0.04, 0), b - side - Vector3(0, 0.04, 0),
			a - side - Vector3(0, 0.04, 0), Vector3.DOWN, Color(1.0, 0.97, 0.86))
	for o in [side, -side]:
		s.quad(a + o - Vector3(0, 0.04, 0), b + o - Vector3(0, 0.04, 0), b + o + Vector3(0, 0.07, 0),
				a + o + Vector3(0, 0.07, 0), o, STEEL)
	s.quad(b + side - Vector3(0, 0.04, 0), b - side - Vector3(0, 0.04, 0), b - side + Vector3(0, 0.07, 0),
			b + side + Vector3(0, 0.07, 0), t3, STEEL)


# ---------------------------------------------------------------- signs

func _signs(recs: Array) -> Array:
	var metal: Soup = _s["metal"]
	var out := []  # [x, y, z, number]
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
		var y := g + 2.9  # GENERATED: top plate centred 2.9 m up, the others hung below it
		_pole(metal, p, 0.03, g - 0.2, y + 0.35, GALV, 5)
		for r: Dictionary in group:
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
			var h := 0.0
			for nm: Vector2 in normals:
				h = _plate(Vector3(p.x, y, p.y) + Vector3(nm.x, 0, nm.y) * 0.045, nm, r["no"], normals.size() == 1)
			y -= h + 0.06
			out.push_back([p.x, g, p.y, r["no"]])
	return out


## One sign face. The number decides shape and colours (Statens vegvesen's
## sign numbering). GENERATED: sizes and the simplified drawing. Returns the
## plate's height.
func _plate(c: Vector3, nm: Vector2, no: String, back: bool) -> float:
	var s: Soup = _s["sign"]
	var n3 := Vector3(nm.x, 0, nm.y)
	var right := Vector3(-nm.y, 0, nm.x)  # to the viewer's right when facing the plate
	right = -right
	var series := no.left(1)
	var base := no.split(".")[0]
	var layers := []  # [points 2D, colour]
	var h := 0.6
	if base == "202":
		layers = [[_ngon(3, 0.52, -PI / 2.0), RED], [_ngon(3, 0.33, -PI / 2.0), WHITE]]
		h = 0.80
	elif base == "204":
		layers = [[_ngon(8, 0.40, PI / 8.0), RED]]
		h = 0.80
	elif base == "206":
		layers = [[_ngon(4, 0.42, 0.0), WHITE], [_ngon(4, 0.36, 0.0), YELLOW]]
		h = 0.84
	elif series == "1":
		layers = [[_ngon(3, 0.52, PI / 2.0), RED], [_ngon(3, 0.33, PI / 2.0), WHITE]]
		if base == "109":  # speed hump: a black bump
			layers.push_back([PackedVector2Array([Vector2(-0.17, -0.14), Vector2(0.17, -0.14), Vector2(0.07, -0.04), Vector2(-0.07, -0.04)]), BLACK])
		elif base == "142":  # children: two black figures, much simplified
			layers.push_back([_rect(-0.07, -0.12, 0.05, 0.20), BLACK])
			layers.push_back([_rect(0.05, -0.12, 0.04, 0.15), BLACK])
		h = 0.80
	elif base in ["370", "372"]:
		layers = [[_ngon(20, 0.32, 0.0), RED], [_ngon(20, 0.25, 0.0), BLUE], [_bar(0.31, 0.035, -PI / 4.0), RED]]
		if base == "370":
			layers.push_back([_bar(0.31, 0.035, PI / 4.0), RED])
		h = 0.64
	elif base in ["366", "368", "376", "378"]:
		# zone signs: a white panel with the round sign on it
		layers = [[_rect(0.0, 0.0, 0.30, 0.42), BLACK], [_rect(0.0, 0.0, 0.285, 0.405), WHITE]]
		var grey := base in ["368", "378"]
		layers.push_back([_ngon(20, 0.23, 0.0, Vector2(0, 0.14)), Color(0.45, 0.45, 0.45) if grey else RED])
		layers.push_back([_ngon(20, 0.18, 0.0, Vector2(0, 0.14)), BLUE if base in ["376", "378"] else WHITE])
		if base in ["376", "378"]:
			layers.push_back([_bar(0.22, 0.03, -PI / 4.0, Vector2(0, 0.14)), Color(0.45, 0.45, 0.45) if grey else RED])
		h = 0.84
	elif series == "3":
		layers = [[_ngon(20, 0.32, 0.0), RED], [_ngon(20, 0.25, 0.0), WHITE]]
		if base == "362":
			for l in _digits(no.get_slice(".", 1), 0.20):
				layers.push_back([l, BLACK])
		elif base == "306":  # no lorries: a black box
			layers.push_back([_rect(0.0, 0.0, 0.14, 0.07), BLACK])
		h = 0.64
	elif series == "4":
		layers = [[_ngon(20, 0.32, 0.0), BLUE]]
		h = 0.64
	elif series == "5" or series == "6":
		layers = [[_rect(0.0, 0.0, 0.30, 0.30), BLUE]]
		if base == "516":  # pedestrian crossing: white triangle with a figure
			layers.push_back([_ngon(3, 0.27, PI / 2.0, Vector2(0, -0.04)), WHITE])
			layers.push_back([_rect(0.0, -0.06, 0.03, 0.09), BLACK])
		elif base == "552":
			for l in _glyph("P", Vector2.ZERO, 0.30):
				layers.push_back([l, WHITE])
		else:  # bus stop and service signs: white field with a dark symbol
			layers.push_back([_rect(0.0, 0.0, 0.21, 0.21), WHITE])
			layers.push_back([_rect(0.0, 0.0, 0.14, 0.08), BLACK])
		h = 0.60
	elif base == "713":  # direction sign on a county road: yellow with a black edge
		var pt := 0.62 if no.ends_with("H") else -0.62
		layers = [[PackedVector2Array([Vector2(-pt, 0.15), Vector2(pt * 0.72, 0.15), Vector2(pt, 0.0), Vector2(pt * 0.72, -0.15), Vector2(-pt, -0.15)]), BLACK],
				[PackedVector2Array([Vector2(-pt * 0.96, 0.125), Vector2(pt * 0.70, 0.125), Vector2(pt * 0.94, 0.0), Vector2(pt * 0.70, -0.125), Vector2(-pt * 0.96, -0.125)]), YELLOW],
				[_rect(-pt * 0.2, 0.0, 0.30, 0.03), BLACK]]
		h = 0.30
	elif base == "723":  # road number
		layers = [[_rect(0.0, 0.0, 0.22, 0.12), BLACK], [_rect(0.0, 0.0, 0.205, 0.105), WHITE]]
		for l in _digits("281", 0.13):
			layers.push_back([l, BLACK])
		h = 0.24
	elif base == "727":
		layers = [[_rect(0.0, 0.0, 0.55, 0.16), BLACK], [_rect(0.0, 0.0, 0.535, 0.145), YELLOW], [_rect(0.0, 0.0, 0.36, 0.03), BLACK]]
		h = 0.32
	elif base == "729":  # street name: the text is not in NVDB, so a bar stands for it
		layers = [[_rect(0.0, 0.0, 0.45, 0.10), BLACK], [_rect(0.0, 0.0, 0.44, 0.09), WHITE], [_rect(0.0, 0.0, 0.30, 0.02), BLACK]]
		h = 0.20
	elif base == "810":
		layers = [[_rect(0.0, 0.0, 0.25, 0.25), BLACK], [_rect(0.0, 0.0, 0.235, 0.235), WHITE], [_rect(0.0, 0.0, 0.14, 0.03), BLACK]]
		h = 0.50
	else:  # sub-signs (8xx) and anything else: white plate, black edge, a bar for the text
		layers = [[_rect(0.0, 0.0, 0.26, 0.13), BLACK], [_rect(0.0, 0.0, 0.25, 0.12), WHITE], [_rect(0.0, 0.0, 0.16, 0.02), BLACK]]
		h = 0.26
	var lift := 0.0
	for l in layers:
		_face(s, c + n3 * lift, right, n3, l[0], l[1])
		lift += 0.004
	if back:
		_face(_s["metal"], c - n3 * 0.004, right, -n3, layers[0][0], GALV)
	return h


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


## Seven-segment shapes for digits and the letter P, `h` tall.
static func _glyph(ch: String, at: Vector2, h: float) -> Array:
	const SEG := {"0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg", "5": "acdfg", "6": "acdefg",
			"7": "abc", "8": "abcdefg", "9": "abcdfg", "P": "abefg"}
	var w := h * 0.5
	var t := h * 0.14
	var out := []
	for sgm in SEG.get(ch, ""):
		match sgm:
			"a": out.push_back(_rect(at.x, at.y + h * 0.5 - t * 0.5, w * 0.5, t * 0.5))
			"g": out.push_back(_rect(at.x, at.y, w * 0.5, t * 0.5))
			"d": out.push_back(_rect(at.x, at.y - h * 0.5 + t * 0.5, w * 0.5, t * 0.5))
			"b": out.push_back(_rect(at.x + w * 0.5 - t * 0.5, at.y + h * 0.25, t * 0.5, h * 0.25))
			"c": out.push_back(_rect(at.x + w * 0.5 - t * 0.5, at.y - h * 0.25, t * 0.5, h * 0.25))
			"f": out.push_back(_rect(at.x - w * 0.5 + t * 0.5, at.y + h * 0.25, t * 0.5, h * 0.25))
			"e": out.push_back(_rect(at.x - w * 0.5 + t * 0.5, at.y - h * 0.25, t * 0.5, h * 0.25))
	return out


static func _digits(text: String, h: float) -> Array:
	var out := []
	var step := h * 0.68
	var x := -step * (text.length() - 1) * 0.5
	for ch in text:
		out.append_array(_glyph(ch, Vector2(x, 0), h))
		x += step
	return out


# ---------------------------------------------------------------- lines and areas

func _pavement(r: Dictionary) -> void:
	var s: Soup = _s["paving"]
	var w: float = r["width"] if r["width"] != null else 2.5
	var col := Color(0.66, 0.66, 0.66)
	for run: PackedVector2Array in _line(r, 2.0):
		var dist := 0.0
		for i in run.size() - 1:
			var a := run[i]
			var b := run[i + 1]
			var len := a.distance_to(b)
			if len < 0.01:
				continue
			var da := (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
			var db := (run[mini(i + 2, run.size() - 1)] - run[i]).normalized()
			var sa := Vector2(-da.y, da.x) * w * 0.5
			var sb := Vector2(-db.y, db.x) * w * 0.5
			var ya := _g(a) + PAVEMENT_LIFT
			var yb := _g(b) + PAVEMENT_LIFT
			s.quad(_v3(a + sa, ya), _v3(b + sb, yb), _v3(b - sb, yb), _v3(a - sa, ya), Vector3.UP, col,
					Vector2(dist, 0) * 0.25, Vector2(dist + len, 0) * 0.25, Vector2(dist + len, w) * 0.25, Vector2(dist, w) * 0.25)
			for sg in [1.0, -1.0]:
				var oa: Vector2 = sa * float(sg)
				var ob: Vector2 = sb * float(sg)
				s.quad(_v3(a + oa, ya - 0.4), _v3(b + ob, yb - 0.4), _v3(b + ob, yb), _v3(a + oa, ya),
						Vector3(oa.x, 0, oa.y), col.darkened(0.2))
			dist += len


func _fence(r: Dictionary) -> void:
	var metal: Soup = _s["metal"]
	var mesh: Soup = _s["mesh"]
	var h: float = r["height"] if r["height"] != null else 1.1
	var green: bool = (r["type"] as String).contains("plastbelagt")
	var col := Color(0.16, 0.30, 0.20) if green else GALV
	for run: PackedVector2Array in _line(r, 2.5):
		for i in run.size():
			_pole(metal, run[i], 0.025, _g(run[i]) - 0.2, _g(run[i]) + h, col, 4)
			if i == run.size() - 1:
				break
			var a := run[i]
			var b := run[i + 1]
			var ga := _g(a)
			var gb := _g(b)
			_beam(metal, _v3(a, ga + h - 0.03), _v3(b, gb + h - 0.03), 0.015, col)
			var e := (b - a).normalized()
			var nm := Vector3(-e.y, 0, e.x)
			# the wire mesh itself: a see-through panel, both faces
			mesh.quad(_v3(a, ga + 0.05), _v3(b, gb + 0.05), _v3(b, gb + h - 0.03), _v3(a, ga + h - 0.03), nm, col)
			mesh.quad(_v3(a, ga + 0.05), _v3(b, gb + 0.05), _v3(b, gb + h - 0.03), _v3(a, ga + h - 0.03), -nm, col)


func _guardrail(r: Dictionary) -> void:
	var metal: Soup = _s["metal"]
	var concrete: bool = (r["type"] as String).begins_with("Betong")
	if concrete:
		var h: float = r["height"] if r["height"] != null else 0.7
		_strip(_s["stone"], _line(r, 2.0), 0.25, -0.3, h, Color(0.74, 0.74, 0.72))
		return
	var wood := Color(0.42, 0.33, 0.24)
	for run: PackedVector2Array in _line(r, 2.0):
		for i in run.size():
			var p := run[i]
			if i % 2 == 0:  # posts 4 m apart
				_pole(metal, p, 0.07, _g(p) - 0.3, _g(p) + 0.72, wood, 4)
			if i < run.size() - 1:
				var q := run[i + 1]
				for y in [0.50, 0.66]:
					_beam(metal, _v3(p, _g(p) + y), _v3(q, _g(q) + y), 0.05, GALV)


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
	var g := _g(cen)
	var nr := _nearest_road(cen, ["primary", "unclassified", "residential"])
	var road_p: Vector2 = nr.get("point", cen + Vector2(1, 0))
	# GENERATED: 2.4 m high, glass on the back and both ends, open towards the road
	var open_edge := -1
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
	for i in 4:
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		_pole(metal, a, 0.04, g - 0.1, g + 2.4, STEEL, 4)
		if i == open_edge:
			continue
		var e := (b - a).normalized()
		var nm := Vector3(-e.y, 0, e.x)
		for sg in [1.0, -1.0]:
			glass.quad(_v3(a, g + 0.15), _v3(b, g + 0.15), _v3(b, g + 2.25), _v3(a, g + 2.25), nm * float(sg), Color(1, 1, 1))
		_beam(metal, _v3(a, g + 0.15), _v3(b, g + 0.15), 0.025, STEEL)
	var roof := PackedVector2Array()
	for p in pts:
		roof.push_back(cen + (p - cen) * 1.12)
	metal.quad(_v3(roof[0], g + 2.48), _v3(roof[1], g + 2.48), _v3(roof[2], g + 2.48), _v3(roof[3], g + 2.48), Vector3.UP, STEEL)
	metal.quad(_v3(roof[0], g + 2.40), _v3(roof[1], g + 2.40), _v3(roof[2], g + 2.40), _v3(roof[3], g + 2.40), Vector3.DOWN, STEEL.lightened(0.2))
	for i in 4:
		var a := roof[i]
		var b := roof[(i + 1) % 4]
		var e := (b - a).normalized()
		var on := Vector2(e.y, -e.x)
		if on.dot((a + b) * 0.5 - cen) < 0.0:
			on = -on
		metal.quad(_v3(a, g + 2.40), _v3(b, g + 2.40), _v3(b, g + 2.48), _v3(a, g + 2.48), Vector3(on.x, 0, on.y), STEEL)
	# bench along the back
	var back := (open_edge + 2) % 4
	var ba := pts[back].lerp(cen, 0.25)
	var bb := pts[(back + 1) % 4].lerp(cen, 0.25)
	_beam(metal, _v3(ba, g + 0.45), _v3(bb, g + 0.45), 0.05, Color(0.42, 0.33, 0.24))


## Speed hump: 4 m long across the full road, 10 cm high. Drawn only, not in
## the collision shape (the vehicle model has not been tuned for it yet).
func _hump(r: Dictionary) -> void:
	var p := Vector2(r["x"], r["z"])
	var nr := _nearest_road(p, ["primary", "unclassified", "residential", "service"])
	if nr.is_empty() or float(nr["dist"]) > 8.0 or not _inside(p):
		return
	var s: Soup = _s["paving"]
	var c: Vector2 = nr["point"]
	var dir: Vector2 = nr["dir"]
	var side := Vector2(-dir.y, dir.x) * (float(nr["width"]) * 0.5)
	var prof := [[-2.0, 0.0], [-1.0, 0.10], [1.0, 0.10], [2.0, 0.0]]
	var lift := 0.13  # above the road surface, which is itself lifted off the terrain
	for i in 3:
		var a: Vector2 = c + dir * float(prof[i][0])
		var b: Vector2 = c + dir * float(prof[i + 1][0])
		s.quad(_v3(a + side, _g(a) + lift + float(prof[i][1])), _v3(b + side, _g(b) + lift + float(prof[i + 1][1])),
				_v3(b - side, _g(b) + lift + float(prof[i + 1][1])), _v3(a - side, _g(a) + lift + float(prof[i][1])),
				Vector3.UP, Color(0.62, 0.62, 0.63), Vector2(prof[i][0], 0) * 0.25, Vector2(prof[i + 1][0], 0) * 0.25,
				Vector2(prof[i + 1][0], 6) * 0.25, Vector2(prof[i][0], 6) * 0.25)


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
