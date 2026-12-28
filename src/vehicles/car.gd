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
const MODEL_DIRS := ["res://assets_private/vehicles/", "res://assets/vehicles/"]
static var _spawned := 0

var body_color := Color(0.7, 0.1, 0.1)
var controlled := false
var sunk := false
## Set to Vector3(throttle, steer, handbrake) to drive from code (AI, tests).
var external_input: Variant = null
var gear := 1  # -1 reverse, 1..5
var rpm := IDLE_RPM
## Name of the car model (see available_models). Empty: the next one in turn.
var model := ""
var wheel_radius_m := WHEEL_R
var _front: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []


func _ready() -> void:
	mass = 1350.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25, 0.1)
	if model.is_empty():
		var names := available_models()
		if not names.is_empty():
			model = names[_spawned % names.size()]
		_spawned += 1
	var spec := _load_model(model)
	var r := WHEEL_R
	var wheel_at := {"fl": Vector3(0.80, 0, 1.35), "fr": Vector3(-0.80, 0, 1.35),
			"rl": Vector3(0.80, 0, -1.30), "rr": Vector3(-0.80, 0, -1.30)}
	var size := Vector3(1.75, 1.45, 4.3)
	if not spec.is_empty():
		var info: Dictionary = spec["info"]
		r = float(info["radius"])
		size = Vector3(info["size"][0], info["size"][1], info["size"][2])
		for k in wheel_at:
			wheel_at[k] = Vector3(info["wheels"][k][0], 0, info["wheels"][k][2])
		mass = 1100.0 + 95.0 * size.x * size.y * size.z / 3.0   # GENERATED: heavier when bigger
	wheel_radius_m = r
	# The body origin rests about (r + 0.095) m over the road (measured with the
	# suspension below), so the model's ground plane goes that far under it.
	var floor_y := -(r + 0.095)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var body_h := maxf(size.y * 0.62, 0.6)
	box.size = Vector3(minf(size.x, 2.0) * 0.94, body_h, size.z * 0.97)
	cs.shape = box
	cs.position = Vector3(0, floor_y + 0.24 + body_h * 0.5, (wheel_at["fl"].z + wheel_at["rl"].z) * 0.5)
	add_child(cs)

	var wheel_meshes := {}
	if spec.is_empty():
		_build_blockout_body()
	else:
		var root: Node3D = (spec["scene"] as PackedScene).instantiate()
		root.position.y = floor_y
		add_child(root)
		_apply_materials(root)
		for k in wheel_at:
			var wn := root.find_child("wheel_" + k, true, false)
			if wn:
				wheel_meshes[k] = wn

	for k in ["fl", "fr", "rl", "rr"]:
		var front: bool = k.begins_with("f")
		var w := VehicleWheel3D.new()
		w.position = Vector3(wheel_at[k].x, 0.05, wheel_at[k].z)
		w.wheel_radius = r
		w.wheel_rest_length = 0.20
		w.suspension_travel = 0.22
		w.suspension_stiffness = 42.0
		w.suspension_max_force = 9000.0 * mass / 1350.0
		w.damping_compression = 2.6
		w.damping_relaxation = 3.4
		w.wheel_friction_slip = 2.6 if front else 2.4
		w.wheel_roll_influence = 0.25
		w.use_as_steering = front
		w.use_as_traction = front  # front-wheel drive
		add_child(w)
		if wheel_meshes.has(k):
			var wn: Node3D = wheel_meshes[k]
			# keep the wheel's own orientation relative to the car, centred on the wheel node
			var rel: Transform3D = global_transform.affine_inverse() * wn.global_transform
			wn.get_parent().remove_child(wn)
			w.add_child(wn)
			wn.transform = Transform3D(rel.basis, Vector3.ZERO)
		else:
			_build_blockout_wheel(w, r)
		(_front if front else _rear).push_back(w)


## Car models: `<name>.glb` with a `body` mesh and `wheel_fl|fr|rl|rr` nodes whose
## origins are the wheel centres, front toward +Z, ground at y = 0, plus
## `<name>.json` (wheels, radius, size). Models in assets_private/vehicles/ (not
## in git, the owner's own downloads) replace the ones in assets/vehicles/.
static func available_models() -> Array:
	for dir in MODEL_DIRS:
		var names := []
		var d := DirAccess.open(dir)
		if d == null:
			continue
		var files := Array(d.get_files())
		files.sort()
		for f in files:
			if (f as String).ends_with(".json") and ResourceLoader.exists(dir + (f as String).get_basename() + ".glb"):
				names.push_back((f as String).get_basename())
		if not names.is_empty():
			return names
	return []


static func _load_model(name_: String) -> Dictionary:
	if name_.is_empty():
		return {}
	for dir in MODEL_DIRS:
		var glb: String = dir + name_ + ".glb"
		var text := FileAccess.get_file_as_string(dir + name_ + ".json")
		if ResourceLoader.exists(glb) and not text.is_empty():
			var scene = load(glb)
			var info = JSON.parse_string(text)
			if scene is PackedScene and info is Dictionary:
				return {"scene": scene, "info": info}
	return {}


## Paint takes the car's colour; glass and the second paint are replaced so
## they look the same from every source. Other materials stay as imported.
func _apply_materials(root: Node) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.55
	paint.roughness = 0.28
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.08
	var second := StandardMaterial3D.new()
	second.albedo_color = Color(0.06, 0.06, 0.065)
	second.metallic = 0.4
	second.roughness = 0.35
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.03, 0.04, 0.05)
	glass.metallic = 0.9
	glass.roughness = 0.05
	var see_through := StandardMaterial3D.new()
	see_through.albedo_color = Color(0.10, 0.13, 0.15, 0.45)
	see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	see_through.metallic = 0.6
	see_through.roughness = 0.04
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			var n := m.resource_name if m else ""
			if n == "paint" or n.begins_with("Paint 1"):
				(mi as MeshInstance3D).set_surface_override_material(i, paint)
			elif n.begins_with("Paint 2"):
				(mi as MeshInstance3D).set_surface_override_material(i, second)
			elif n == "glass":
				(mi as MeshInstance3D).set_surface_override_material(i, glass)
			elif n == "Glass":   # a model with an interior behind the glass
				(mi as MeshInstance3D).set_surface_override_material(i, see_through)


## Fallback when no car model has been imported: the old extruded profile.
func _build_blockout_body() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.5
	paint.roughness = 0.3
	paint.clearcoat_enabled = true
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.10, 0.12)
	glass.roughness = 0.1
	glass.metallic = 0.8
	# GENERATED generic estate car: side profiles (z forward, y up) extruded
	# across the width. Not modelled on any real make.
	var lower := PackedVector2Array([Vector2(2.14, -0.08), Vector2(2.20, 0.18), Vector2(2.12, 0.40),
			Vector2(1.15, 0.52), Vector2(-2.05, 0.54), Vector2(-2.18, 0.38), Vector2(-2.16, -0.08)])
	var cabin := PackedVector2Array([Vector2(1.15, 0.52), Vector2(0.45, 1.02), Vector2(-1.70, 1.04),
			Vector2(-2.05, 0.54)])
	add_child(_extrude(lower, 0.88, paint, paint))
	add_child(_extrude(cabin, 0.80, glass, paint))
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	dark.roughness = 0.6
	_box(Vector3(1.70, 0.16, 0.10), Vector3(0, 0.02, 2.17), dark)   # bumpers
	_box(Vector3(1.70, 0.16, 0.10), Vector3(0, 0.02, -2.16), dark)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1, 1, 0.92)
	lamp.emission_enabled = true
	lamp.emission = Color(1, 0.97, 0.85)
	lamp.emission_energy_multiplier = 1.5
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.6, 0.02, 0.02)
	tail.emission_enabled = true
	tail.emission = Color(0.8, 0.05, 0.05)
	for sx in [-0.62, 0.62]:
		_box(Vector3(0.34, 0.12, 0.05), Vector3(sx, 0.30, 2.15), lamp)
		_box(Vector3(0.26, 0.16, 0.05), Vector3(sx, 0.36, -2.17), tail)


func _build_blockout_wheel(w: VehicleWheel3D, r: float) -> void:
	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color(0.06, 0.06, 0.06)
	tyre.roughness = 0.9
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = 0.22
	mi.mesh = cyl
	mi.rotation.z = PI * 0.5
	mi.material_override = tyre
	w.add_child(mi)


## Prism from a side profile, mirrored across the car's width.
func _extrude(profile: PackedVector2Array, half_w: float, side_mat: Material, top_mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for part in 2:  # 0: the two flat sides, 1: the skin between them
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if part == 0:
			var idx := Geometry2D.triangulate_polygon(profile)
			for sx in [-1.0, 1.0]:
				for i in range(0, idx.size(), 3):
					var t := [profile[idx[i]], profile[idx[i + 1]], profile[idx[i + 2]]]
					if (sx > 0.0) == Geometry2D.is_polygon_clockwise(PackedVector2Array(t)):
						t.reverse()
					for q in t:
						st.set_normal(Vector3(sx, 0, 0))
						st.add_vertex(Vector3(sx * half_w, q.y, q.x))
		else:
			var cen := Vector2.ZERO
			for q in profile:
				cen += q / profile.size()
			for i in profile.size():
				var a := profile[i]
				var b := profile[(i + 1) % profile.size()]
				var e := b - a
				var n2 := Vector2(e.y, -e.x).normalized()
				if n2.dot((a + b) * 0.5 - cen) < 0.0:
					n2 = -n2
				var n3 := Vector3(0, n2.y, n2.x)
				var p := [Vector3(-half_w, a.y, a.x), Vector3(half_w, a.y, a.x),
						Vector3(half_w, b.y, b.x), Vector3(-half_w, b.y, b.x)]
				var order := [0, 1, 2, 0, 2, 3]
				if (p[2] - p[0]).cross(p[1] - p[0]).dot(n3) < 0.0:
					order = [0, 2, 1, 0, 3, 2]
				for k in order:
					st.set_normal(n3)
					st.add_vertex(p[k])
		st.commit(mesh)
		mesh.surface_set_material(part, side_mat if part == 0 else top_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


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


## R-GAME-03: a car this deep is lost. Strictly below, so a car at exactly SINK_Y is not.
const SINK_Y := -1.2


static func is_sunk_at(y: float) -> bool:
	return y < SINK_Y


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
	if not sunk and is_sunk_at(global_position.y):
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
	rpm = clampf(speed / wheel_radius_m * ratio * 60.0 / TAU, IDLE_RPM, MAX_RPM)
	if gear > 0:
		if rpm > 5600.0 and gear < GEARS.size():
			gear += 1
		elif rpm < 2000.0 and gear > 1:
			gear -= 1
	var force := 0.0
	var brake_f := 0.0
	if gear == -1:
		if throttle < 0.0:
			force = throttle * torque_at(rpm) * ratio / wheel_radius_m
		elif throttle > 0.0:
			brake_f = BRAKE_FORCE
	else:
		if throttle > 0.0 and rpm < MAX_RPM - 50.0:
			force = throttle * torque_at(rpm) * ratio / wheel_radius_m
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
