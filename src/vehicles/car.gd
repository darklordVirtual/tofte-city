extends VehicleBody3D
## Drivable car on VehicleBody3D ray-cast wheels, with the drivetrain in
## script (torque curve, automatic gearbox, brake bias, handbrake), because
## VehicleBody3D itself has no gears (docs/engine.md).
## Blockout body: boxes, not a car model. The model faces local +Z.

const GEARS := [3.5, 2.05, 1.38, 1.0, 0.80]
const REVERSE := 3.3
const FINAL := 3.9
const WHEEL_R := 0.32
const IDLE_RPM := 900.0
const MAX_RPM := 6400.0
const PEAK_TORQUE := 250.0  # Nm
const BRAKE_FORCE := 38.0
const BRAKE_BIAS_FRONT := 0.62
const MAX_STEER := 0.60

var body_color := Color(0.7, 0.1, 0.1)
var controlled := false
var sunk := false
## Set to Vector3(throttle, steer, handbrake) to drive from code (AI, tests).
var external_input: Variant = null
var gear := 1  # -1 reverse, 1..5
var rpm := IDLE_RPM
var _front: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []


func _ready() -> void:
	mass = 1350.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25, 0.1)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.75, 0.75, 4.3)
	cs.shape = box
	cs.position = Vector3(0, 0.25, 0)
	add_child(cs)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.5
	paint.roughness = 0.3
	paint.clearcoat_enabled = true
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.10, 0.12)
	glass.roughness = 0.1
	_box(Vector3(1.75, 0.62, 4.3), Vector3(0, 0.22, 0), paint)
	_box(Vector3(1.55, 0.55, 2.3), Vector3(0, 0.78, -0.35), glass)
	_box(Vector3(1.50, 0.06, 2.1), Vector3(0, 1.07, -0.35), paint)
	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color(0.06, 0.06, 0.06)
	tyre.roughness = 0.9
	for spec in [[0.80, 1.35, true], [-0.80, 1.35, true], [0.80, -1.30, false], [-0.80, -1.30, false]]:
		var w := VehicleWheel3D.new()
		w.position = Vector3(spec[0], 0.05, spec[1])
		w.wheel_radius = WHEEL_R
		w.wheel_rest_length = 0.20
		w.suspension_travel = 0.22
		w.suspension_stiffness = 42.0
		w.suspension_max_force = 9000.0
		w.damping_compression = 2.6
		w.damping_relaxation = 3.4
		w.wheel_friction_slip = 2.6 if spec[2] else 2.4
		w.wheel_roll_influence = 0.25
		w.use_as_steering = spec[2]
		w.use_as_traction = spec[2]  # front-wheel drive
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = WHEEL_R
		cyl.bottom_radius = WHEEL_R
		cyl.height = 0.22
		mi.mesh = cyl
		mi.rotation.z = PI * 0.5
		mi.material_override = tyre
		w.add_child(mi)
		add_child(w)
		(_front if spec[2] else _rear).push_back(w)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


func forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)


static func torque_at(r: float) -> float:
	# Flat-topped petrol engine curve, peak around 3500 rpm.
	var x := clampf(r / MAX_RPM, 0.0, 1.0)
	return PEAK_TORQUE * clampf(0.55 + 1.9 * x - 2.0 * x * x, 0.0, 1.0)


func reset_to(pos: Vector3) -> void:
	sunk = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = Transform3D(Basis(Vector3.UP, rotation.y), pos)


func _physics_process(_dt: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	var hand := false
	if controlled and not sunk:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): throttle += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): throttle -= 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): steer += 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): steer -= 1.0
		hand = Input.is_physical_key_pressed(KEY_SPACE)
	if external_input != null and not sunk:
		throttle = external_input.x
		steer = external_input.y
		hand = external_input.z > 0.5
	drive(throttle, steer, hand)
	if not sunk and global_position.y < -1.2:
		sunk = true  # in the fjord: the car is lost (R-GAME-03)
		linear_damp = 3.0
		angular_damp = 3.0


## throttle -1..1 (negative brakes, then reverses), steer -1..1 (positive is left).
func drive(throttle: float, steer: float, handbrake: bool) -> void:
	var v := forward_speed()
	var speed := absf(v)
	# Gear selection
	if throttle < -0.1 and v < 0.8:
		gear = -1
	elif throttle > 0.1 and gear == -1 and v > -0.8:
		gear = 1
	var ratio: float = (REVERSE if gear == -1 else GEARS[gear - 1]) * FINAL
	rpm = clampf(speed / WHEEL_R * ratio * 60.0 / TAU, IDLE_RPM, MAX_RPM)
	if gear > 0:
		if rpm > 5600.0 and gear < GEARS.size():
			gear += 1
		elif rpm < 2000.0 and gear > 1:
			gear -= 1
	var force := 0.0
	var brake_f := 0.0
	if gear == -1:
		if throttle < 0.0:
			force = throttle * torque_at(rpm) * ratio / WHEEL_R
		elif throttle > 0.0:
			brake_f = BRAKE_FORCE
	else:
		if throttle > 0.0 and rpm < MAX_RPM - 50.0:
			force = throttle * torque_at(rpm) * ratio / WHEEL_R
		elif throttle < 0.0:
			brake_f = BRAKE_FORCE * -throttle
	if not controlled and external_input == null:
		brake_f = maxf(brake_f, 6.0)  # parked
	var steer_limit := MAX_STEER / (1.0 + speed * 0.09)  # less lock at speed
	for w in _front:
		w.engine_force = force / _front.size()
		w.brake = brake_f * BRAKE_BIAS_FRONT
		w.steering = move_toward(w.steering, steer * steer_limit, 0.05)
	for w in _rear:
		w.brake = (60.0 if handbrake else brake_f * (1.0 - BRAKE_BIAS_FRONT))
		w.wheel_friction_slip = 1.1 if handbrake else 2.4
