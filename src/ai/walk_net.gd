extends RefCounted
## Lines people walk along.
##
## Real: pavements (NVDB), footways, cycleways, paths and crossings (dataset),
## small streets (dataset). GENERATED: the walking line beside roads that have
## no pavement (on the verge, 0.6 m outside the carriageway), and which small
## streets people use.

const JOIN_M := 5.0

var lines := []      # {pts: PackedVector2Array, cum: PackedFloat32Array, len, lift, kind, ends: [[...],[...]], branches: [], crossings: PackedFloat32Array}
var idle_spots := PackedVector2Array()  # bus shelter, bus stops, shop doors


func build(data, net) -> void:
	lines.clear()
	var b: Dictionary = data.bounds
	var box := Rect2(float(b["x0"]) + 4.0, float(b["z0"]) + 4.0, float(b["x1"]) - float(b["x0"]) - 8.0, float(b["z1"]) - float(b["z0"]) - 8.0)
	var cell := 24.0
	var ring_grid := {}  # cell -> [[rect, ring], ...]
	for bd in data.buildings:
		var ring := PackedVector2Array()
		var r := Rect2(Vector2(bd["footprint"][0][0], bd["footprint"][0][1]), Vector2.ZERO)
		for p in bd["footprint"]:
			ring.push_back(Vector2(p[0], p[1]))
			r = r.expand(Vector2(p[0], p[1]))
		r = r.grow(0.8)
		for gx in range(floori(r.position.x / cell), floori(r.end.x / cell) + 1):
			for gz in range(floori(r.position.y / cell), floori(r.end.y / cell) + 1):
				var key := Vector2i(gx, gz)
				if not ring_grid.has(key):
					ring_grid[key] = []
				ring_grid[key].push_back([r, ring])
	var raw := []  # [points, lift, kind]
	for s in data.nvdb.get("sidewalks", []):
		raw.push_back([_pts(s["points"]), 0.12, "pavement"])
	for r in data.roads:
		var cls: String = r["class"]
		if "bridge" in r["flags"]:
			continue
		if cls in ["footway", "cycleway", "path", "steps"]:
			raw.push_back([_pts(r["points"]), 0.07, "crossing" if "crossing" in r["flags"] else "path"])
		elif cls in ["residential", "unclassified"]:
			raw.push_back([_offset(_pts(r["points"]), float(r["assumed_width_m"]) * 0.5 + 0.6), 0.02, "verge"])
		elif cls == "service" and (r["flags"] as Array).is_empty():
			raw.push_back([_offset(_pts(r["points"]), 1.0), 0.07, "street"])
	for item in raw:
		# cut each line where it leaves the play area, enters water or a building
		var run := PackedVector2Array()
		var dense := _resample(item[0], 2.0)
		for p in dense:
			var ok: bool = box.has_point(p) and data.ground(p.x, p.y) > 0.5
			if ok:
				for rg in ring_grid.get(Vector2i(floori(p.x / cell), floori(p.y / cell)), []):
					if (rg[0] as Rect2).has_point(p) and (Geometry2D.is_point_in_polygon(p, rg[1]) or _near_ring(p, rg[1], 0.7)):
						ok = false
						break
			if ok:
				run.push_back(p)
			else:
				_add(run, item[1], item[2])
				run = PackedVector2Array()
		_add(run, item[1], item[2])
	_connect()
	_mark_crossings(net)
	idle_spots = PackedVector2Array()
	for s in data.nvdb.get("shelters", []):
		var c := Vector2.ZERO
		for p in s["points"]:
			c += Vector2(p[0], p[1])
		idle_spots.push_back(c / (s["points"] as Array).size())
	for p in data.json.get("bus_stops", []):
		idle_spots.push_back(Vector2(p[0], p[1]))
	for poi in data.pois:
		if poi.has("x") and poi.has("z"):
			idle_spots.push_back(Vector2(poi["x"], poi["z"]))


static func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.push_back(Vector2(p[0], p[1]))
	return out


static func _offset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var t := (b - a).normalized()
		out.push_back(pts[i] + Vector2(-t.y, t.x) * d)
	return out


static func _resample(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var n := maxi(1, ceili(pts[i].distance_to(pts[i + 1]) / step))
		for k in n:
			out.push_back(pts[i].lerp(pts[i + 1], float(k) / n))
	if pts.size() > 0:
		out.push_back(pts[pts.size() - 1])
	return out


static func _near_ring(p: Vector2, ring: PackedVector2Array, d: float) -> bool:
	for i in ring.size():
		if Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_to(p) < d:
			return true
	return false


func _add(pts: PackedVector2Array, lift: float, kind: String) -> void:
	if pts.size() < 2:
		return
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.push_back(cum[i - 1] + pts[i - 1].distance_to(pts[i]))
	if cum[cum.size() - 1] < 6.0:
		return
	var box := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		box = box.expand(q)
	lines.push_back({"pts": pts, "cum": cum, "len": cum[cum.size() - 1], "lift": lift, "kind": kind, "box": box.grow(JOIN_M + 1.0),
			"ends": [[], []], "branches": [], "crossings": PackedFloat32Array()})


## Where a line's end lies near another line, people can change over.
func _connect() -> void:
	for i in lines.size():
		var li: Dictionary = lines[i]
		for e in 2:
			var p: Vector2 = li["pts"][0 if e == 0 else (li["pts"] as PackedVector2Array).size() - 1]
			for j in lines.size():
				if j == i or not (lines[j]["box"] as Rect2).has_point(p):
					continue
				var at := nearest_on(j, p)
				if at[1] <= JOIN_M:
					li["ends"][e].push_back([j, at[0]])
					lines[j]["branches"].push_back([at[0], i, 0.0 if e == 0 else li["len"]])


func _mark_crossings(net) -> void:
	for li in lines:
		var pts: PackedVector2Array = li["pts"]
		var out := PackedFloat32Array()
		var near := []
		for e in net.edges:
			if (li["box"] as Rect2).has_point(net.nodes[e["a"]]) or (li["box"] as Rect2).has_point(net.nodes[e["b"]]) \
					or (li["box"] as Rect2).intersects(Rect2(net.nodes[e["a"]], Vector2.ZERO).expand(net.nodes[e["b"]])):
				near.push_back(e)
		for i in pts.size() - 1:
			for e in near:
				var hit = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], net.nodes[e["a"]], net.nodes[e["b"]])
				if hit != null:
					out.push_back(li["cum"][i] + pts[i].distance_to(hit))
		li["crossings"] = out


## [distance along line j of the point nearest p, how far away it is]
func nearest_on(j: int, p: Vector2) -> Array:
	var pts: PackedVector2Array = lines[j]["pts"]
	var best := INF
	var at := 0.0
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		var dd := q.distance_to(p)
		if dd < best:
			best = dd
			at = float(lines[j]["cum"][i]) + pts[i].distance_to(q)
	return [at, best]


## Point and unit direction (toward growing distance) at distance d along a line.
func point_at(j: int, d: float) -> Array:
	var li: Dictionary = lines[j]
	var cum: PackedFloat32Array = li["cum"]
	var pts: PackedVector2Array = li["pts"]
	d = clampf(d, 0.0, li["len"])
	var i := clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	var seg := maxf(cum[i + 1] - cum[i], 0.001)
	return [pts[i].lerp(pts[i + 1], (d - cum[i]) / seg), (pts[i + 1] - pts[i]) / seg]


func distance_to_lines(p: Vector2) -> float:
	var best := INF
	for j in lines.size():
		if (lines[j]["box"] as Rect2).grow(best if best < 1e6 else 0.0).has_point(p) or best > 1e6:
			best = minf(best, nearest_on(j, p)[1])
	return best
