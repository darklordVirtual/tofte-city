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
var _mesh: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _phase := 0.0


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	add_child(cs)
	# GENERATED stand-in figure. Replaced by a rigged, animated character in Stage 5.
	_mesh = Node3D.new()
	add_child(_mesh)
	var jacket := _mat(Color(0.16, 0.28, 0.45))
	var trousers := _mat(Color(0.14, 0.14, 0.17))
	var skin := _mat(Color(0.80, 0.62, 0.50))
	_part(_mesh, Vector3(0.42, 0.58, 0.24), Vector3(0, 0.34, 0), jacket)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.115
	sph.height = 0.25
	head.mesh = sph
	head.position = Vector3(0, 0.77, 0)
	head.material_override = skin
	_mesh.add_child(head)
	for sx in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.11 * sx, 0.05, 0)
		_mesh.add_child(leg)
		_part(leg, Vector3(0.16, 0.92, 0.18), Vector3(0, -0.46, 0), trousers)
		_legs.push_back(leg)
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * sx, 0.60, 0)
		_mesh.add_child(arm)
		_part(arm, Vector3(0.11, 0.66, 0.12), Vector3(0, -0.33, 0), jacket)
		_arms.push_back(arm)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4


func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	return m


func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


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
		_mesh.rotation.y = lerp_angle(_mesh.rotation.y, atan2(dir.x, dir.z), 12.0 * dt)
	# stride: about 0.75 m per step, so the swing follows the ground speed
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	_phase += ground_speed / 0.75 * PI * dt
	var swing := sin(_phase) * clampf(ground_speed / 2.2, 0.0, 1.0) * 0.6
	for i in 2:
		var sgn := 1.0 if i == 0 else -1.0
		_legs[i].rotation.x = swing * sgn
		_arms[i].rotation.x = -swing * sgn * 0.8
