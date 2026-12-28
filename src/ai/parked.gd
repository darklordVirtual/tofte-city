extends Node3D
## Parked cars. Real: the parking aisles and driveways they stand along
## (dataset). GENERATED: which bays are taken, by which car, in which colour.

const CarVisual := preload("res://src/ai/car_visual.gd")
const BAY_W := 2.6
const SEE_TO_M := 170.0

var spots := []  # {pos: Vector2, heading: Vector2, model, colour} for tests and the capture script


static func _rnd(i: int, salt: int) -> float:
	var h := (i * 374761393 + salt * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## Works out where cars stand. `share` scales how many bays are taken.
func plan(data, share: float) -> void:
	spots.clear()
	var rings := []
	for bd in data.buildings:
		var ring := PackedVector2Array()
		for p in bd["footprint"]:
			ring.push_back(Vector2(p[0], p[1]))
		rings.push_back(ring)
	var models: Array = CarVisual.everyday_models()
	var n := 0
	for ri in data.roads.size():
		var r: Dictionary = data.roads[ri]
		var pts: Array = r["points"]
		if r["class"] != "service":
			continue
		if "parking_aisle" in r["flags"]:
			# bays at right angles on both sides of the aisle
			var hw: float = float(r["assumed_width_m"]) * 0.5
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				var dir := (b - a).normalized()
				var side := Vector2(-dir.y, dir.x)
				var count := int(a.distance_to(b) / BAY_W)
				for k in count:
					for sgn in [1.0, -1.0]:
						n += 1
						if _rnd(n, 3) > 0.55 * share:
							continue
						var p: Vector2 = a + dir * (BAY_W * (k + 0.5)) + side * (hw + 2.5) * sgn
						_try_add(data, rings, p, side * sgn * (1.0 if _rnd(n, 5) < 0.7 else -1.0), n, models)
		elif "driveway" in r["flags"] and pts.size() >= 2:
			# one car near the house end of a share of driveways
			n += 1
			if _rnd(ri, 7) > 0.6 * share:
				continue
			var a := Vector2(pts[pts.size() - 2][0], pts[pts.size() - 2][1])
			var b := Vector2(pts[pts.size() - 1][0], pts[pts.size() - 1][1])
			var a0 := Vector2(pts[0][0], pts[0][1])
			var b0 := Vector2(pts[1][0], pts[1][1])
			# the house end is the one farther from any wider road: take the end with a building nearer
			var end_d := _nearest_ring(rings, b)
			var start_d := _nearest_ring(rings, a0)
			if start_d < end_d:
				_try_add(data, rings, a0.lerp(b0, minf(1.0, 3.0 / maxf(a0.distance_to(b0), 0.1))), (a0 - b0).normalized(), n, models)
			else:
				_try_add(data, rings, b.lerp(a, minf(1.0, 3.0 / maxf(a.distance_to(b), 0.1))), (b - a).normalized(), n, models)


static func _nearest_ring(rings: Array, p: Vector2) -> float:
	var best := INF
	for ring: PackedVector2Array in rings:
		for q in ring:
			best = minf(best, q.distance_to(p))
	return best


func _try_add(data, rings: Array, p: Vector2, heading: Vector2, n: int, models: Array) -> void:
	if not data.inside_play(p.x, p.y) or data.ground(p.x, p.y) < 0.6:
		return
	# not through a wall, and not on a slope a car would not be parked on
	for ring: PackedVector2Array in rings:
		for k in [-2.2, 0.0, 2.2]:
			if Geometry2D.is_point_in_polygon(p + heading * k, ring):
				return
	if absf(data.ground(p.x + heading.x * 2.0, p.y + heading.y * 2.0) - data.ground(p.x - heading.x * 2.0, p.y - heading.y * 2.0)) > 0.9:
		return
	for s in spots:
		if (s["pos"] as Vector2).distance_to(p) < 2.4:
			return
	spots.push_back({"pos": p, "heading": heading, "model": models[int(_rnd(n, 11) * models.size())] if not models.is_empty() else "",
			"colour": CarVisual.colour_for(int(_rnd(n, 13) * 1000.0))})


func build(data) -> void:
	for s in spots:
		var v: Dictionary = CarVisual.build(s["model"], s["colour"], SEE_TO_M)
		var node: Node3D = v["root"]
		var p: Vector2 = s["pos"]
		var h: Vector2 = s["heading"]
		var yf: float = data.ground(p.x + h.x * 1.4, p.y + h.y * 1.4)
		var yb: float = data.ground(p.x - h.x * 1.4, p.y - h.y * 1.4)
		var basis := Basis(Vector3.UP, atan2(h.x, h.y)) * Basis(Vector3.RIGHT, -atan2(yf - yb, 2.8))
		node.transform = Transform3D(basis, Vector3(p.x, (yf + yb) * 0.5 + 0.07, p.y))
		node.add_child(CarVisual.collider(v["size"], false))
		add_child(node)
