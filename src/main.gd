extends Node3D
## Stage 1 blockout game: the world from the dataset, a player on foot,
## cars to drive and a fly camera. Placeholder shapes, not final assets.

const WorldScene := preload("res://src/world/world_scene.gd")
const Player := preload("res://src/characters/player.gd")
const Car := preload("res://src/vehicles/car.gd")
const Hud := preload("res://src/ui/hud.gd")
const OrbitCamera := preload("res://src/game/orbit_camera.gd")
const FlyCamera := preload("res://src/game/fly_camera.gd")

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
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# Afternoon sun in the south-west. The elevation is that of the sun in
	# the sky photograph, which is turned so its sun sits at SUN_AZIMUTH.
	var az := deg_to_rad(SUN_AZIMUTH_DEG)
	var el := deg_to_rad(SKY_SUN_ELEVATION_DEG)
	sun_dir = Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	sun.basis = Basis.looking_at(-sun_dir)
	# Sun and sky in a plausible ratio for a clear afternoon: the sun gives
	# roughly five times the light of the sky, so shade is blue and readable,
	# not black. The sun is slightly warm; the sky photograph supplies the blue.
	sun.light_energy = 2.6
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_angular_distance = 0.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 170.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	add_child(sun)
	var env := Environment.new()
	var sky := Sky.new()
	if ResourceLoader.exists(SKY_HDR):
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load(SKY_HDR)
		pm.energy_multiplier = 0.65
		sky.sky_material = pm
		env.sky_rotation = Vector3(0.0, deg_to_rad(SKY_SUN_AZIMUTH_DEG - SUN_AZIMUTH_DEG), 0.0)
	else:
		var sm := ProceduralSkyMaterial.new()
		sm.sun_angle_max = 2.0
		sm.sky_top_color = Color(0.20, 0.40, 0.72)
		sm.sky_horizon_color = Color(0.66, 0.76, 0.86)
		sm.ground_horizon_color = Color(0.66, 0.76, 0.86)
		sm.ground_bottom_color = Color(0.25, 0.32, 0.36)
		sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# AgX keeps bright roofs and white walls from clipping and desaturates
	# highlights the way a camera does. No saturation boost.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ambient_light_energy = 0.85
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.glow_enabled = true        # measured at 0.4 ms or less; lets the sun on white walls and water bloom a little
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true         # aerial perspective, in the colour of the sky photograph's horizon
	env.fog_light_color = Color(0.72, 0.79, 0.88)
	env.fog_sun_scatter = 0.12
	env.fog_density = 0.00030
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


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
