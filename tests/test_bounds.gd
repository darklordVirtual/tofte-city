extends RefCounted
## Numeric limits, case by case. The families in data/bounds_families.json were
## validated with the owner's MGAV server; here the game's own functions are run
## on every case of each family and compared with the family's rule.

const TofteData := preload("res://src/world/tofte_data.gd")
const Car := preload("res://src/vehicles/car.gd")


static func _rule(pred: Array, row: Dictionary) -> bool:
	for p in pred:
		var a: int = row[p[0]]
		var k: int = p[2]
		var ok := false
		match p[1]:
			"lt": ok = a < k
			"le": ok = a <= k
			"eq": ok = a == k
			"ne": ok = a != k
			"ge": ok = a >= k
			"gt": ok = a > k
		if not ok:
			return false
	return true


static func _cases(domains: Dictionary) -> Array:
	var rows := [{}]
	for name in domains:
		var next := []
		for r in rows:
			for v in domains[name]:
				var n: Dictionary = (r as Dictionary).duplicate()
				n[name] = int(v)
				next.push_back(n)
		rows = next
	return rows


func _family(name: String) -> Dictionary:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bounds_families.json"))
	for f in doc["families"]:
		if f["family"] == name:
			return f
	return {}


func _run(c, name: String, fn: Callable) -> void:
	var f := _family(name)
	c.ok(not f.is_empty(), "family %s missing" % name)
	if f.is_empty():
		return
	var rows := _cases(f["domains"])
	c.eq(rows.size(), int(f["mgav"]["case_count"]), "%s case count" % name)
	var seen := {true: 0, false: 0}
	for r in rows:
		var want := _rule(f["predicates"], r)
		seen[want] += 1
		c.eq(fn.call(r), want, "%s %s" % [name, str(r)])
	c.ok(seen[true] > 0 and seen[false] > 0, "%s has cases on both sides" % name)
	c.note("%s: %d cases (%d inside, %d outside)" % [name, rows.size(), seen[true], seen[false]])


func test_play_bounds(c) -> void:
	var d := TofteData.new()
	d.load_all()
	_run(c, "tofte_play_bounds", func(r): return d.inside_play(float(r["x"]), float(r["z"])))


func test_height_grid_index(c) -> void:
	var d := TofteData.new()
	d.load_all()
	_run(c, "tofte_height_grid_index", func(r): return d.has_sample(r["col"], r["row"]))
	# outside the grid the ground lookup clamps and returns a finite height
	for p in [Vector2(-1e6, -1e6), Vector2(1e6, 1e6), Vector2(d.h_x0 - 0.01, d.h_z0), Vector2(d.h_x0 + (d.h_cols - 1) * d.h_step, d.h_z0 + (d.h_rows - 1) * d.h_step)]:
		var h: float = d.ground(p.x, p.y)
		c.ok(is_finite(h) and h > -50.0 and h < 400.0, "ground at %s is %s" % [str(p), str(h)])


func test_car_sunk_limit(c) -> void:
	_run(c, "tofte_car_sunk", func(r): return Car.is_sunk_at(float(r["y"]) / 100.0))
