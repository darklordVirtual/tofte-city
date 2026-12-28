extends Node3D
## Third-person orbit camera with collision (SpringArm3D).

var target: Node3D
var camera: Camera3D
var yaw := 0.0
var pitch := -0.28
var _arm: SpringArm3D


func _ready() -> void:
	top_level = true
	_arm = SpringArm3D.new()
	_arm.spring_length = 6.5
	_arm.margin = 0.3
	_arm.collision_mask = 1
	var sh := SphereShape3D.new()
	sh.radius = 0.25
	_arm.shape = sh
	add_child(_arm)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.2
	camera.far = 9000.0
	_arm.add_child(camera)
	camera.make_current()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.0028
		pitch = clampf(pitch - e.relative.y * 0.0028, -1.2, 0.5)


func _process(dt: float) -> void:
	if target == null:
		return
	if target is VehicleBody3D:
		_arm.spring_length = lerpf(_arm.spring_length, 8.5, dt * 3.0)
		_arm.add_excluded_object(target.get_rid())
		# Ease the camera in behind the car while it moves.
		var v: Vector3 = target.linear_velocity
		if Vector2(v.x, v.z).length() > 3.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			var want := atan2(-v.x, -v.z)
			yaw = lerp_angle(yaw, want, dt * 1.6)
	else:
		_arm.spring_length = lerpf(_arm.spring_length, 6.5, dt * 3.0)
	# Follow with a short lag, so steps, kerbs and suspension do not shake the view.
	var want_pos := target.global_position + Vector3(0, 1.5, 0)
	if global_position.distance_to(want_pos) > 8.0:
		global_position = want_pos
	else:
		global_position = global_position.lerp(want_pos, 1.0 - exp(-dt * 16.0))
	rotation = Vector3(pitch, yaw, 0)
