extends RefCounted
## Dataset invariants from SDD 4.1.

const TofteData := preload("res://src/world/tofte_data.gd")
static var _d: TofteData


static func data() -> TofteData:
	if _d == null:
		_d = TofteData.new()
		_d.load_all()
	return _d


func _count(arr: Array, key: String) -> Dictionary:
	var out := {}
	for e in arr:
		out[e[key]] = out.get(e[key], 0) + 1
	return out


func test_building_counts(c) -> void:
	var d := data()
	c.eq(d.buildings.size(), 417, "buildings")
	var want := {"house": 185, "outbuilding": 189, "terrace": 14, "retail": 10, "civic": 5,
			"religious": 4, "industrial": 3, "apartments": 3, "school": 3, "office": 1}
	var got := _count(d.buildings, "type")
	for k in want:
		c.eq(got.get(k, 0), want[k], "buildings of type " + k)
	var rects := 0
	for b in d.buildings:
		if b.has("rect"):
			rects += 1
	c.eq(rects, 173, "rectangular footprints")


func test_measured_ridge_count(c) -> void:
	# SDD 4.1 says 379 of 417. The rebuilt dataset measures again from DOM1 minus
	# DTM1 and gets a different number; the difference is reported, not hidden
	# (docs/decisions.md D-011).
	var n := 0
	for b in data().buildings:
		if b["ridge_height_m"] != null:
			n += 1
			c.ok(float(b["ridge_height_m"]) >= 2.2, "%s ridge below 2.2 m" % b["id"])
	c.ok(n >= 370, "at least 370 measured ridge heights, got %d" % n)
	c.note("measured ridge heights: %d of 417 (SDD 4.1 says 379)" % n)


func test_road_counts(c) -> void:
	var d := data()
	c.eq(d.roads.size(), 199, "roads")
	var want := {"primary": 3, "residential": 15, "unclassified": 2, "service": 116, "footway": 35,
			"cycleway": 10, "path": 17, "steps": 1}
	var got := _count(d.roads, "class")
	for k in want:
		c.eq(got.get(k, 0), want[k], "roads of class " + k)
	var total := 0.0
	for r in d.roads:
		var pts: Array = r["points"]
		for i in pts.size() - 1:
			total += Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i + 1][0], pts[i + 1][1]))
	c.ok(absf(total / 1000.0 - 13.2) < 0.1, "road length %.2f km, expected 13.2" % (total / 1000.0))


func test_other_counts(c) -> void:
	var j := data().json
	c.eq((j["street_names"] as Array).size(), 14, "street names")
	c.eq((j["coastline"]["chains"] as Array).size(), 6, "coastline chains")
	c.eq((j["areas"] as Array).size(), 21, "areas")
	c.eq((j["bus_stops"] as Array).size(), 8, "bus stops")
	c.eq((j["pedestrian_crossing_nodes"] as Array).size(), 6, "crossing nodes")
	c.eq((j["pois"] as Array).size(), 12, "POIs")
	c.note("canopy points: %d (SDD 4.1 says 1048, see D-011)" % (j["canopy_points"]["points"] as Array).size())


func test_terrain_grid(c) -> void:
	var t: Dictionary = data().json["terrain"]
	c.eq(int(t["cols"]), 46, "terrain cols")
	c.eq(int(t["rows"]), 38, "terrain rows")
	var lo := INF
	var hi := -INF
	var cells := 0
	for row in t["heights_m"]:
		for h in row:
			lo = minf(lo, h)
			hi = maxf(hi, h)
	for row in t["landcover"]:
		cells += (row as String).length()
	c.eq(lo, -6.0, "terrain minimum")
	c.eq(hi, 132.75, "terrain maximum")
	c.eq(cells, 1748, "land cover cells")


func test_play_bounds(c) -> void:
	var b: Dictionary = data().bounds
	c.eq(int(b["x1"]) - int(b["x0"]), 852, "play area width")
	c.eq(int(b["z1"]) - int(b["z0"]), 692, "play area depth")


func test_height_grid_matches_origin(c) -> void:
	# Kartverket's point API gave 9.76 m at the origin junction (D-005).
	c.ok(absf(data().ground(0.0, 0.0) - 9.76) < 0.3, "origin height %.2f" % data().ground(0.0, 0.0))
