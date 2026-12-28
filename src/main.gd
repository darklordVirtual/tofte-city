extends Node3D
## Stage 1 blockout game: the world from the dataset, a player on foot,
## cars to drive and a fly camera. Placeholder shapes, not final assets.

const WorldScene := preload("res://src/world/world_scene.gd")
const Player := preload("res://src/characters/player.gd")
const Car := preload("res://src/vehicles/car.gd")
const Hud := preload("res://src/ui/hud.gd")
const OrbitCamera := preload("res://src/game/orbit_camera.gd")
const FlyCamera := preload("res://src/game/fly_camera.gd")
const Life := preload("res://src/ai/life.gd")
const Graphics := preload("res://src/game/graphics.gd")

## GENERATED: where the blockout cars stand (x, z). Each is snapped to the
## nearest drivable road and turned along it.
const CAR_SPOTS := [
	[-30.0, 14.0, Color(0.72, 0.10, 0.10)],
	[270.0, -150.0, Color(0.15, 0.30, 0.62)],
	[-140.0, -40.0, Color(0.85, 0.85, 0.82)],
	[-250.0, 150.0, Color(0.16, 0.36, 0.22)],
	[100.0, -20.0, Color(0.12, 0.12, 0.13)],
]

## CC0 sky photograph (Poly Haven). The sun in it is at this azimuth
## (clockwise from -Z, as Godot shows the panorama) and elevation; measured
## from the brightest pixel and checked by looking for it in the rendered sky.
const SKY_HDR := "res://assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr"
const SKY_SUN_AZIMUTH_DEG := 214.2
const SKY_SUN_ELEVATION_DEG := 47.9
const SUN_AZIMUTH_DEG := 225.0  # GENERATED time of day: clockwise from north

var sun_dir := Vector3.UP
var gfx: Node
var world: Node3D
var player: CharacterBody3D
var cars: Array = []
var cam: Node3D
var fly: Camera3D
var hud: CanvasLayer
var driving: VehicleBody3D = null
var flying := false
var _road_dir := Vector2(0, 1)


func _ready() -> void:
	_add_sky()
	world = WorldScene.new()
	world.name = "World"
	add_child(world)
	# Reflection probes where there is most glass and traffic (GENERATED spots).
	for spot in [Vector2(4.0, -6.0), Vector2(120.0, -60.0), Vector2(215.0, -115.0)]:
		gfx.add_probe(Vector3(spot.x, world.ground(spot.x, spot.y) + 7.0, spot.y), Vector3(110.0, 34.0, 110.0))
	gfx.apply_time()     # again, now that the world exists (wet roads, grass density)
	gfx.apply_quality()

	for s in CAR_SPOTS:
		var p := _nearest_road_point(Vector2(s[0], s[1]))
		var car := Car.new()
		car.body_color = s[2]
		car.position = Vector3(p.x, world.ground(p.x, p.y) + 1.0, p.y)
		car.rotation.y = atan2(_road_dir.x, _road_dir.y)  # the car's front is local +Z
		add_child(car)
		cars.push_back(car)

	player = Player.new()
	player.world = world
	player.position = Vector3(2.0, world.ground(2.0, 12.0) + 1.2, 12.0)
	add_child(player)

	cam = OrbitCamera.new()
	add_child(cam)
	cam.target = player
	player.cam = cam

	fly = FlyCamera.new()
	add_child(fly)

	hud = Hud.new()
	add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# traffic, parked cars, pedestrians, gulls (src/ai/)
	var life := Life.new()
	add_child(life)
	life.setup(self)


func _nearest_road_point(p: Vector2) -> Vector2:
	var best := INF
	var out := p
	for r in world.world["roads"]["lines"]:
		if not (r["class"] in ["primary", "residential", "unclassified", "service"]):
			continue
		var line: PackedVector2Array = r["line"]
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			if p.distance_to(q) < best:
				best = p.distance_to(q)
				out = q
				_road_dir = (line[i + 1] - line[i]).normalized()
	return out


func _add_sky() -> void:
	# Sun, sky, fog, post-processing, quality level (F3) and time of day (F4)
	# live in src/game/graphics.gd.
	gfx = Graphics.new()
	gfx.name = "Graphics"
	add_child(gfx)
	sun_dir = gfx.sun_dir


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_F:
				_toggle_car()
			KEY_TAB:
				_toggle_fly()
			KEY_R:
				_reset()
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_car() -> void:
	if flying:
		return
	if driving:
		var out: Vector3 = driving.global_position + driving.global_transform.basis.x * 2.2
		out.y = maxf(world.ground(out.x, out.z), 0.0) + 1.2
		driving.controlled = false
		driving = null
		player.global_position = out
		player.set_active(true)
		cam.target = player
		return
	var best: VehicleBody3D = null
	var bd := 5.0
	for c in cars:
		var dd: float = c.global_position.distance_to(player.global_position)
		if dd < bd and not c.sunk:
			bd = dd
			best = c
	if best:
		driving = best
		driving.controlled = true
		player.set_active(false)
		cam.target = driving


func _toggle_fly() -> void:
	flying = not flying
	if flying:
		fly.global_transform = cam.camera.global_transform
		fly.make_current()
	else:
		cam.camera.make_current()
	fly.active = flying
	player.frozen = flying
	if driving:
		driving.controlled = not flying


func _reset() -> void:
	if driving:
		var p := _nearest_road_point(Vector2(driving.global_position.x, driving.global_position.z))
		driving.reset_to(Vector3(p.x, world.ground(p.x, p.y) + 1.0, p.y))


## The play area's edge (SDD 4.1): the player and the car being driven are held inside it.
func _hold_inside_play_area(body: Node3D) -> void:
	var p := body.global_position
	if world.data.inside_play(p.x, p.z):
		return
	var b: Dictionary = world.data.bounds
	p.x = clampf(p.x, float(b["x0"]), float(b["x1"]))
	p.z = clampf(p.z, float(b["z0"]), float(b["z1"]))
	body.global_position = p
	if body is RigidBody3D:
		(body as RigidBody3D).linear_velocity *= 0.2


func _process(_dt: float) -> void:
	_hold_inside_play_area(driving if driving else player)
	if driving and driving.sunk:
		_toggle_car()  # R-GAME-03: the car is lost, the player swims out
	var subject: Node3D = fly if flying else (driving if driving else player)
	var pos := subject.global_position
	var speed := 0.0
	if driving:
		speed = driving.linear_velocity.length() * 3.6
	var near_car := false
	if not driving and not flying:
		for c in cars:
			if c.global_position.distance_to(player.global_position) < 5.0 and not c.sunk:
				near_car = true
	hud.update_hud(world.street_at(pos.x, pos.z), speed, driving != null, flying, near_car, pos)
