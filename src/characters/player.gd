extends CharacterBody3D
## Player on foot. Blockout capsule, no animation yet (Stage 5 replaces it).

const WALK := 2.2
const RUN := 6.0
const SWIM := 1.6
const JUMP := 5.0
const GRAVITY := 18.0
const SWIM_Y := -1.0  # body centre while swimming, head above the surface

var world: Node3D
var cam: Node3D
var frozen := false
var swimming := false
var _mesh: MeshInstance3D


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	add_child(cs)
	_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.32
	cm.height = 1.8
	_mesh.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.45, 0.15)
	_mesh.material_override = m
	add_child(_mesh)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4


func set_active(on: bool) -> void:
	visible = on
	frozen = not on
	set_collision_layer_value(1, on)
	set_collision_mask_value(1, on)
	velocity = Vector3.ZERO


func _physics_process(dt: float) -> void:
	if frozen:
		return
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): input.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): input.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): input.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): input.x += 1
	var yaw: float = cam.yaw if cam else 0.0
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var g: float = world.ground(global_position.x, global_position.z) if world else 0.0
	swimming = g < SWIM_Y - 0.9 and global_position.y < SWIM_Y + 0.5
	var speed := SWIM if swimming else (RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK)
	velocity.x = move_toward(velocity.x, dir.x * speed, 30.0 * dt)
	velocity.z = move_toward(velocity.z, dir.z * speed, 30.0 * dt)
	if swimming:
		velocity.y = (SWIM_Y - global_position.y) * 4.0
	elif is_on_floor():
		velocity.y = JUMP if Input.is_physical_key_pressed(KEY_SPACE) else -1.0
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()
	if dir.length() > 0.1:
		_mesh.rotation.y = atan2(dir.x, dir.z)
