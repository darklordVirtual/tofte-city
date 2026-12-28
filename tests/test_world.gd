extends RefCounted
## Checks on the built world: R-WORLD-01, R-WORLD-02, R-WORLD-05 (positions),
## road graph connectivity, R-QA-02.

const TofteData := preload("res://src/world/tofte_data.gd")
const WorldBuilder := preload("res://src/world/world_builder.gd")
const WorldStore := preload("res://src/world/world_store.gd")
static var _d: TofteData
static var _w: Dictionary


static func world() -> Dictionary:
	if _w.is_empty():
		_d = TofteData.new()
		_d.load_all()
		_w = WorldBuilder.new().build(_d)
	return _w


func test_r_world_01_footprints(c) -> void:
	var w := world()
	var info: Array = w["buildings"]["info"]
	c.eq(info.size(), 417, "buildings built")
	var verts: PackedVector3Array = w["buildings"]["collision"]
	# Index the wall vertices on a 1 m grid for the lookup.
	var grid := {}
	for v in verts:
		grid[Vector2i(floori(v.x), floori(v.z))] = true
	var worst := 0.0
	for bi in info.size():
		if info[bi]["canopy"]:
			continue  # roof on posts: no walls at the footprint (SDD Appendix A)
		for p in _d.buildings[bi]["footprint"]:
			var q := Vector2(p[0], p[1])
			var best := INF
			# exact vertex must exist in this building's ring
			for r in info[bi]["ring"]:
				best = minf(best, q.distance_to(r))
			worst = maxf(worst, best)
			c.ok(grid.has(Vector2i(floori(q.x), floori(q.y))), "%s vertex %s not in the wall mesh" % [info[bi]["id"], str(q)])
	c.ok(worst <= 0.5, "worst wall vertex error %.3f m" % worst)
	c.note("worst wall vertex error %.3f m" % worst)


func test_r_world_02_ridge(c) -> void:
	var w := world()
	var worst := 0.0
	var measured := 0
	var defaults := 0
	for bi in _d.buildings.size():
		var b: Dictionary = _d.buildings[bi]
		var i: Dictionary = w["buildings"]["info"][bi]
		if b["ridge_height_m"] == null:
			defaults += 1
			continue
		measured += 1
		var err := absf((i["top_y"] - i["ground_y"]) - float(b["ridge_height_m"]))
		worst = maxf(worst, err)
		c.ok(err <= 0.5, "%s ridge error %.2f m" % [b["id"], err])
	c.note("%d measured, worst error %.3f m; %d use a type default" % [measured, worst, defaults])


func test_r_world_05_road_centrelines(c) -> void:
	var w := world()
	var worst := 0.0
	for ri in _d.roads.size():
		var line: PackedVector2Array = w["roads"]["lines"][ri]["line"]
		for p in _d.roads[ri]["points"]:
			var q := Vector2(p[0], p[1])
			var best := INF
			for i in line.size() - 1:
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, line[i], line[i + 1])))
			worst = maxf(worst, best)
		# and the built line must not stray from the dataset polyline
		var pts: Array = _d.roads[ri]["points"]
		for q in line:
			var best := INF
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
			worst = maxf(worst, best)
	c.ok(worst <= 0.5, "worst centreline error %.3f m" % worst)
	c.note("worst centreline error %.3f m" % worst)


func test_road_graph_connectivity(c) -> void:
	# Every drivable edge reachable from the origin junction (SDD section 9).
	var g: Dictionary = world()["graph"]
	var nodes: PackedVector2Array = g["nodes"]
	var adj := {}
	var drivable := []
	for e in g["edges"]:
		if not e[4]:
			continue
		drivable.push_back(e)
		for pair in [[e[0], e[1]], [e[1], e[0]]]:
			if not adj.has(pair[0]):
				adj[pair[0]] = []
			adj[pair[0]].push_back(pair[1])
	var start := -1
	var best := INF
	for n in adj:
		if nodes[n].length() < best:
			best = nodes[n].length()
			start = n
	# The origin is defined as the junction to about a car length.
	c.ok(best < 6.0, "no drivable node at the origin junction (nearest %.1f m)" % best)
	var seen := _flood(adj, start)
	# The dataset is clipped at its edge. A group of roads that leaves the play
	# area can only be joined to the rest outside it, so that is accepted and
	# listed. Anything else unreachable is a failure.
	var bounds: Dictionary = _d.bounds
	var lost := {}
	var clipped := {}
	var done := {}
	for e in drivable:
		if seen.has(e[0]) or done.has(e[0]):
			continue
		var comp := _flood(adj, e[0])
		var leaves := false
		for n in comp:
			done[n] = true
			var p := nodes[n]
			if p.x < bounds["x0"] or p.x > bounds["x1"] or p.y < bounds["z0"] or p.y > bounds["z1"]:
				leaves = true
		for e2 in drivable:
			if comp.has(e2[0]):
				(clipped if leaves else lost)[_d.roads[e2[3]]["id"]] = true
	var lost_ids := lost.keys()
	lost_ids.sort()
	var clipped_ids := clipped.keys()
	clipped_ids.sort()
	c.ok(lost.is_empty(), "drivable roads inside the play area not reachable from the origin: " + ", ".join(lost_ids))
	if not clipped_ids.is_empty():
		c.note("%d drivable roads join the network outside the play area and are unreachable inside it: %s" % [clipped_ids.size(), ", ".join(clipped_ids)])


func _flood(adj: Dictionary, start: int) -> Dictionary:
	var seen := {start: true}
	var queue := [start]
	while not queue.is_empty():
		var n: int = queue.pop_back()
		for m in adj[n]:
			if not seen.has(m):
				seen[m] = true
				queue.push_back(m)
	return seen


func test_r_qa_02_deterministic_build(c) -> void:
	var a := "user://world_a"
	var b := "user://world_b"
	WorldStore.build_to(a)
	WorldStore.build_to(b)
	var ha := WorldStore.hash_of(a)
	c.eq(ha, WorldStore.hash_of(b), "world hash differs between two builds")
	c.note("world sha256 " + ha)


func test_r_legal_01_manifest(c) -> void:
	# Every file under assets/ has a row in assets/MANIFEST.csv with an allowed licence.
	var rows := {}
	var lines := FileAccess.get_file_as_string("res://assets/MANIFEST.csv").split("\n", false)
	c.ok(lines.size() >= 1 and lines[0].begins_with("path,"), "manifest header missing")
	for i in range(1, lines.size()):
		var cols := lines[i].split(",")
		rows[cols[0]] = cols
		c.ok(cols.size() >= 6, "manifest row %d is incomplete" % i)
		if cols.size() >= 4:
			# NLOD (Norwegian Licence for Open Government Data) was approved by the owner, decision D-022.
			c.ok(cols[3].begins_with("CC0") or cols[3].begins_with("NLOD")
					or cols[3].begins_with("CC BY") and not cols[3].begins_with("CC BY-"),
					"licence not allowed: " + lines[i])
	var stack := ["res://assets"]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.push_back(dir + "/" + sub)
		for f in DirAccess.get_files_at(dir):
			var rel := (dir + "/" + f).trim_prefix("res://")
			if rel == "assets/MANIFEST.csv" or f.ends_with(".import"):
				continue
			c.ok(rows.has(rel), "no manifest row for " + rel)


## Roadside objects (R-WORLD-06 detail): everything NVDB lists inside the terrain
## is built, real street lights and signs stand beside a road and on the ground,
## and the invented street lights are counted apart from the real ones.
func test_street_objects_from_nvdb(c) -> void:
	var w := world()
	var st: Dictionary = w["street"]
	var nv: Dictionary = _d.nvdb
	c.ok(not nv.is_empty(), "data/nvdb.json is missing")
	if nv.is_empty():
		return
	var lights: Array = st["lights"]
	var real := lights.filter(func(l): return l[3])
	var made := lights.filter(func(l): return not l[3])
	c.ok(real.size() <= (nv["lights"] as Array).size() and real.size() >= (nv["lights"] as Array).size() - 6,
			"%d real street lights built of %d in NVDB" % [real.size(), (nv["lights"] as Array).size()])
	c.ok((st["signs"] as Array).size() >= (nv["signs"] as Array).size() - 6,
			"%d sign plates built of %d in NVDB" % [(st["signs"] as Array).size(), (nv["signs"] as Array).size()])
	var worst := 0.0
	var worst_y := 0.0
	for l in real + made + (st["signs"] as Array):
		var p := Vector2(l[0], l[2])
		var best := INF
		for r in w["roads"]["lines"]:
			var line: PackedVector2Array = r["line"]
			for i in line.size() - 1:
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
		worst = maxf(worst, best)
		worst_y = maxf(worst_y, absf(float(l[1]) - _d.ground(p.x, p.y)))
	c.ok(worst <= 30.0, "a street light or sign stands %.1f m from any road" % worst)
	c.ok(worst_y <= 0.01, "a street light or sign is %.2f m off the ground" % worst_y)
	for k in ["kerbs", "sidewalks", "walls", "fences", "guardrails", "dividers", "humps", "shelters"]:
		c.eq(int(st["counts"][k]), (nv[k] as Array).size(), "street layer count for " + k)
	c.note("street lights: %d real (NVDB), %d generated; sign plates: %d; farthest from a road %.1f m" % [
			real.size(), made.size(), (st["signs"] as Array).size(), worst])
	var cn: Dictionary = st["counts"]
	c.ok(int(cn["signs_official_face"]) + int(cn["signs_real_text"]) >= int(cn["signs"]) * 0.9,
			"fewer than 9 in 10 sign plates have an official face or their real text")
	c.note("sign faces: %d official drawing, %d real text from NVDB, %d drawn by the build" % [
			cn["signs_official_face"], cn["signs_real_text"], cn["signs_drawn"]])


func test_described_walls_are_built(c) -> void:
	# Every wall described from a road photo (data/facade_elements.json) must be
	# built as a described wall, facing outwards, on a building that exists.
	# Guards against the fault where a sloping wall top silently skipped the
	# description and left a plain wall (see docs/facade-review.md).
	var w := world()
	var want := {}
	for key: String in _d.facade_elements:
		var id := key.get_slice("/", 0)
		want[id] = int(want.get(id, 0)) + 1
	var built := 0
	for rec in w["buildings"]["info"]:
		if want.has(rec["id"]):
			c.ok(int(rec.get("described", 0)) >= int(want[rec["id"]]),
					"%s: %d described walls built, %d in the data" % [rec["id"], int(rec.get("described", 0)), int(want[rec["id"]])])
			built += 1
	c.eq(built, want.size(), "buildings with described walls")
	for id: String in _d.facades:
		for ph in _d.facades[id]:
			var a := Vector2(ph["a"][0], ph["a"][1])
			var b := Vector2(ph["b"][0], ph["b"][1])
			c.ok(a.distance_to(b) > 1.0, "%s wall %d has no length" % [id, int(ph["edge"])])
	c.note("%d walls on %d buildings are built from their description" % [_d.facade_elements.size(), want.size()])


## Buildings as several volumes (tools/roof_parts.py): the volumes tile the
## footprint, and every volume's eave is below its top. R-WORLD-02 still holds:
## the highest volume stands at the measured ridge height.
func test_building_volumes(c) -> void:
	var w := world()
	var wb = WorldBuilder.new()
	wb.d = _d
	var multi := 0
	var volumes := 0
	var offered := 0
	for bi in _d.buildings.size():
		var b: Dictionary = _d.buildings[bi]
		var rec: Dictionary = w["buildings"]["info"][bi]
		if b.get("parts") != null:
			offered += 1
		if int(rec.get("parts", 1)) < 2:
			continue
		multi += 1
		var ring := WorldBuilder._poly(b["footprint"])
		if Geometry2D.is_polygon_clockwise(ring):
			ring.reverse()
		var parts: Array = wb._parts_of(b, ring, _d.overrides.get(b["id"]))
		c.eq(parts.size(), int(rec["parts"]), "%s volume count" % b["id"])
		volumes += parts.size()
		var total := 0.0
		for p in parts:
			total += absf(WorldBuilder._area(p["ring"]))
		var whole := absf(WorldBuilder._area(ring))
		c.ok(absf(total - whole) <= 0.02 * whole, "%s volumes cover %.1f of %.1f m2" % [b["id"], total, whole])
		for i in parts.size():
			for j in range(i + 1, parts.size()):
				var over := 0.0
				for o in Geometry2D.intersect_polygons(parts[i]["ring"], parts[j]["ring"]):
					over += absf(WorldBuilder._area(o))
				c.ok(over <= 0.5, "%s volumes %d and %d overlap %.2f m2" % [b["id"], i, j, over])
		var tops: Array = rec["part_tops"]
		var eaves: Array = rec["part_eaves"]
		var highest := -INF
		for i in tops.size():
			c.ok(float(eaves[i]) <= float(tops[i]) + 0.001, "%s volume %d eave %.2f over its top %.2f" % [b["id"], i, eaves[i], tops[i]])
			highest = maxf(highest, float(tops[i]))
		c.ok(absf(highest - float(rec["top_y"])) < 0.001, "%s highest volume %.2f, ridge %.2f" % [b["id"], highest, rec["top_y"]])
	c.ok(multi > 0, "no building has more than one volume")
	c.note("%d buildings built as %d volumes; %d more were offered parts but kept as one volume" % [multi, volumes, offered - multi])
