extends Camera3D
## Free fly camera for inspecting the world (SDD Stage 1). Tab toggles it.

var active := false
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	far = 12000.0
	fov = 65.0


func _unhandled_input(e: InputEvent) -> void:
	if active and e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= e.relative.x * 0.0028
		_pitch = clampf(_pitch - e.relative.y * 0.0028, -1.5, 1.5)
		rotation = Vector3(_pitch, _yaw, 0)


func make_current_from() -> void:
	_yaw = rotation.y
	_pitch = rotation.x


func _process(dt: float) -> void:
	if not active:
		_yaw = rotation.y
		_pitch = rotation.x
		return
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir -= basis.z
	if Input.is_physical_key_pressed(KEY_S): dir += basis.z
	if Input.is_physical_key_pressed(KEY_A): dir -= basis.x
	if Input.is_physical_key_pressed(KEY_D): dir += basis.x
	if Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE): dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q): dir -= Vector3.UP
	var speed := 120.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 30.0
	if dir != Vector3.ZERO:
		global_position += dir.normalized() * speed * dt
