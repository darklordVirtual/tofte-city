extends Node3D
## People on the pavements and paths around the player: shows the agents of
## ped_sim.gd and keeps their number up in a ring around the focus.

const PedSim := preload("res://src/ai/ped_sim.gd")
const Pedestrian := preload("res://src/characters/pedestrian.gd")
const SPAWN_MIN_M := 35.0
const SPAWN_MAX_M := 120.0
const DESPAWN_M := 160.0
const ANIMATE_TO_M := 80.0

var sim := PedSim.new()
var data
var target_count := 8
var focus := Vector2.ZERO
var cars: Array = []
var player_at = null
var _views := {}
var _tick := 0.0
var _first_fill := true


func setup(walk, data_, seed_: int) -> void:
	data = data_
	sim.setup(walk, seed_)


func positions() -> Array:
	var out := []
	for a in sim.agents:
		out.push_back(a["pos"])
	return out


func _physics_process(dt: float) -> void:
	if sim.walk == null or sim.walk.lines.is_empty():
		return
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.7
		_manage()
	sim.step(dt, cars, player_at)
	var cam := get_viewport().get_camera_3d()
	for a in sim.agents:
		if not _views.has(a["id"]):
			var p := Pedestrian.new()
			p.name = "Pedestrian%d" % a["id"]
			add_child(p)
			p.setup(int(a["look"]))
			_views[a["id"]] = p
		var node: Pedestrian = _views[a["id"]]
		var pos: Vector2 = a["pos"]
		var h: Vector2 = a["heading"]
		node.position = Vector3(pos.x, data.ground(pos.x, pos.y) + float(a["lift"]), pos.y)
		node.rotation.y = atan2(h.x, h.y)
		node.set_shown(cam == null or node.position.distance_to(cam.global_position) < ANIMATE_TO_M * 1.7)
		node.show_motion(float(a["speed"]))


func _manage() -> void:
	for a in sim.agents.duplicate():
		if (a["pos"] as Vector2).distance_to(focus) > DESPAWN_M:
			sim.agents.erase(a)
			if _views.has(a["id"]):
				(_views[a["id"]] as Node3D).queue_free()
				_views.erase(a["id"])
	var cam := get_viewport().get_camera_3d()
	var tries := 3
	while sim.agents.size() < target_count and tries > 0:
		tries -= 1
		var before := sim.agents.size()
		if not sim.spawn(focus, 12.0 if _first_fill else SPAWN_MIN_M, SPAWN_MAX_M):
			continue
		var a: Dictionary = sim.agents[before]
		var p3 := Vector3(a["pos"].x, data.ground(a["pos"].x, a["pos"].y) + 1.0, a["pos"].y)
		if not _first_fill and cam != null and cam.is_position_in_frustum(p3) and p3.distance_to(cam.global_position) < 90.0:
			sim.agents.erase(a)  # would pop up in view
	if sim.agents.size() >= target_count:
		_first_fill = false
