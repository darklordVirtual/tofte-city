extends Node3D
## Moving traffic around the player: shows the cars of traffic_sim.gd and keeps
## their number up in a ring around the focus, out of the camera's view.

const TrafficSim := preload("res://src/ai/traffic_sim.gd")
const CarVisual := preload("res://src/ai/car_visual.gd")
const ROAD_LIFT_M := 0.10       # the road surface lies this far over the terrain
const SPAWN_MIN_M := 85.0
const SPAWN_MAX_M := 240.0
const DESPAWN_M := 290.0

var sim := TrafficSim.new()
var data
var target_count := 8
var focus := Vector2.ZERO
var people: Array = []          # positions cars stop for, set by life.gd each tick
var others: Array = []          # [position, radius] of other obstacles
var _views := {}                # agent id -> {node, wheels..., spin}
var _tick := 0.0
var _models: Array = []
var _first_fill := true


func setup(net, data_, seed_: int) -> void:
	data = data_
	sim.setup(net, data_, seed_)
	_models = CarVisual.everyday_models()


func _physics_process(dt: float) -> void:
	if sim.net == null or sim.net.edges.is_empty():
		return
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_manage()
	sim.step(dt, people, others)
	for a in sim.agents:
		if not _views.has(a["id"]):
			_views[a["id"]] = _make_view(a)
		_place(_views[a["id"]], a, dt)
	if _views.size() > sim.agents.size():
		var alive := {}
		for a in sim.agents:
			alive[a["id"]] = true
		for id in _views.keys():
			if not alive.has(id):
				(_views[id]["node"] as Node3D).queue_free()
				_views.erase(id)


func _manage() -> void:
	for a in sim.agents.duplicate():
		if (a["pos"] as Vector2).distance_to(focus) > DESPAWN_M:
			sim.remove(a)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var tries := 3
	while sim.agents.size() < target_count and tries > 0:
		tries -= 1
		var before := sim.agents.size()
		if not sim.spawn(focus, 30.0 if _first_fill else SPAWN_MIN_M, SPAWN_MAX_M, [focus]):
			continue
		var a: Dictionary = sim.agents[before]
		var p3 := Vector3(a["pos"].x, data.ground(a["pos"].x, a["pos"].y) + 1.0, a["pos"].y)
		if not _first_fill and cam != null and cam.is_position_in_frustum(p3) and p3.distance_to(cam.global_position) < 200.0:
			sim.remove(a)  # would pop up in view
	if sim.agents.size() >= target_count:
		_first_fill = false


func _make_view(a: Dictionary) -> Dictionary:
	var model: String = _models[int(a["model"]) % _models.size()] if not _models.is_empty() else ""
	var v: Dictionary = CarVisual.build(model, CarVisual.colour_for(int(a["model"]) / 7), 260.0)
	var node: Node3D = v["root"]
	node.name = "TrafficCar%d" % a["id"]
	node.add_child(CarVisual.collider(v["size"], true))
	add_child(node)
	v["node"] = node
	v["spin"] = 0.0
	v["steer"] = 0.0
	v["lamp_on"] = false
	if v.has("rear_lamps"):
		var base: StandardMaterial3D = (v["rear_lamps"][2] as StandardMaterial3D)
		var on := base.duplicate() as StandardMaterial3D
		on.emission_enabled = true
		on.emission = Color(1.0, 0.08, 0.05)
		on.emission_energy_multiplier = 3.0
		v["lamp_mat"] = on
	return v


func _place(v: Dictionary, a: Dictionary, dt: float) -> void:
	var node: Node3D = v["node"]
	var p: Vector2 = a["pos"]
	var h: Vector2 = a["heading"]
	var half: float = (v["size"] as Vector3).z * 0.3
	var yf: float = data.ground(p.x + h.x * half, p.y + h.y * half)
	var yb: float = data.ground(p.x - h.x * half, p.y - h.y * half)
	var basis := Basis(Vector3.UP, atan2(h.x, h.y))
	basis = basis * Basis(Vector3.RIGHT, -atan2(yf - yb, half * 2.0))
	node.transform = Transform3D(basis, Vector3(p.x, (yf + yb) * 0.5 + ROAD_LIFT_M, p.y))
	v["spin"] = fmod(float(v["spin"]) + float(a["speed"]) * dt / float(v["radius"]), TAU)
	v["steer"] = lerpf(v["steer"], float(a["steer"]), minf(1.0, 6.0 * dt))
	for k in v["wheels"]:
		var b: Basis = v["wheel_basis"][k]
		if (k as String).begins_with("f"):
			b = Basis(Vector3.UP, -float(v["steer"])) * b
		(v["wheels"][k] as Node3D).transform.basis = b * Basis(Vector3.RIGHT, float(v["spin"]))
	if v.has("lamp_mat") and bool(a["braking"]) != bool(v["lamp_on"]):
		v["lamp_on"] = a["braking"]
		(v["rear_lamps"][0] as MeshInstance3D).set_surface_override_material(v["rear_lamps"][1],
				v["lamp_mat"] if a["braking"] else null)
