extends CharacterBody3D
## Player on foot.
##
## Figure: a generic adult generated with MPFB / MakeHuman (CC0), see
## tools/make_character.py. Animation: Quaternius' Universal Animation Library
## (CC0), retargeted onto the figure by Godot's humanoid profile
## (tools/make_bone_maps.gd and the two .import files). If the project has not
## been imported yet, a plain capsule stands in so headless runs still work.

const CHARACTER := "res://assets/characters/adult_m01.glb"
const ANIMS := "res://assets/characters/anim_ual_standard.glb"
const WALK := 2.2
const RUN := 6.0
const SWIM := 1.6
const JUMP := 5.0
const GRAVITY := 18.0
const SWIM_Y := -1.0  # body centre while swimming
const FEET_Y := -0.83  # capsule bottom is at -0.9; the shoes' soles sit 7 cm under the rig's feet

## GENERATED: ground speed (m/s) each clip is taken to show. Not measured from
## the clips; chosen so the feet roughly keep up with the ground.
const CLIP_SPEED := {"Idle": 0.0, "Walk": 1.5, "Jog_Fwd": 3.4, "Sprint": 6.2}
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Jump", "Swim_Fwd", "Swim_Idle", "Sitting_Idle", "Driving"]

var world: Node3D
var cam: Node3D
var frozen := false
var swimming := false
var _mesh: Node3D
var _tree: AnimationTree
var _air_time := 0.0
var _state := "ground"


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	add_child(cs)
	_mesh = Node3D.new()
	add_child(_mesh)
	if ResourceLoader.exists(CHARACTER) and ResourceLoader.exists(ANIMS):
		_build_figure()
	else:
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.25
		cm.height = 1.8
		mi.mesh = cm
		_mesh.add_child(mi)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4


func _build_figure() -> void:
	var fig: Node3D = (load(CHARACTER) as PackedScene).instantiate()
	fig.position.y = FEET_Y
	_mesh.add_child(fig)
	_tune_materials(fig)

	var src: Node = (load(ANIMS) as PackedScene).instantiate()
	var src_player: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	var lib: AnimationLibrary = src_player.get_animation_library("").duplicate(true)
	src.free()
	for n in LOOPS:
		if lib.has_animation(n):
			lib.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	fig.add_child(ap)
	ap.root_node = ap.get_path_to(fig)
	ap.add_animation_library("", lib)

	# Blend tree: locomotion by ground speed, swimming by speed, one clip in the air.
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 6.2
	loco.sync = true
	for n in CLIP_SPEED:
		if lib.has_animation(n):
			var a := AnimationNodeAnimation.new()
			a.animation = n
			loco.add_blend_point(a, CLIP_SPEED[n], -1, n)
	var swim := AnimationNodeBlendSpace1D.new()
	swim.min_space = 0.0
	swim.max_space = 1.6
	swim.sync = true
	for pair in [["Swim_Idle", 0.0], ["Swim_Fwd", 1.6]]:
		var a := AnimationNodeAnimation.new()
		a.animation = pair[0]
		swim.add_blend_point(a, pair[1], -1, pair[0])
	var air := AnimationNodeAnimation.new()
	air.animation = "Jump"
	var state := AnimationNodeTransition.new()
	state.xfade_time = 0.22
	state.input_count = 3
	state.set_input_name(0, "ground")
	state.set_input_name(1, "air")
	state.set_input_name(2, "swim")
	var ts := AnimationNodeTimeScale.new()
	bt.add_node("loco", loco)
	bt.add_node("pace", ts)
	bt.add_node("swim", swim)
	bt.add_node("air", air)
	bt.add_node("state", state)
	bt.connect_node("pace", 0, "loco")
	bt.connect_node("state", 0, "pace")
	bt.connect_node("state", 1, "air")
	bt.connect_node("state", 2, "swim")
	bt.connect_node("output", 0, "state")
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	fig.add_child(_tree)
	_tree.tree_root = bt
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.active = true


## The exporter marks hair, brows and lashes as blended, which sorts badly;
## cut them out instead. Skin and cloth get plausible roughness.
func _tune_materials(fig: Node) -> void:
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).to_lower()
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m == null:
				continue
			if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				if "brow" in n or "lash" in n:
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
				else:
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.35
					m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.metallic = 0.0
			if n == "human":
				m.roughness = 0.55
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_strength = 0.25
				m.subsurf_scatter_skin_mode = true
			elif "low-poly" in n:
				m.roughness = 0.15
			else:
				m.roughness = 0.85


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
	var accel := 6.0 if swimming else 14.0  # a person does not reach full speed in one step
	velocity.x = move_toward(velocity.x, dir.x * speed, accel * dt)
	velocity.z = move_toward(velocity.z, dir.z * speed, accel * dt)
	if swimming:
		velocity.y = (SWIM_Y - global_position.y) * 4.0
	elif is_on_floor():
		velocity.y = JUMP if Input.is_physical_key_pressed(KEY_SPACE) else -1.0
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()
	if dir.length() > 0.1:
		_mesh.rotation.y = lerp_angle(_mesh.rotation.y, atan2(dir.x, dir.z), 9.0 * dt)
	_animate(dt)


func _animate(dt: float) -> void:
	if _tree == null:
		return
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	_air_time = 0.0 if (is_on_floor() or swimming) else _air_time + dt
	var want := "swim" if swimming else ("air" if _air_time > 0.12 else "ground")
	if want != _state:
		_state = want
		_tree.set("parameters/state/transition_request", want)
	_tree.set("parameters/loco/blend_position", ground_speed)
	_tree.set("parameters/swim/blend_position", ground_speed)
	# Between two clips the blend already paces the stride; past the fastest clip, speed it up.
	_tree.set("parameters/pace/scale", clampf(ground_speed / 6.2, 1.0, 1.3))
	# Swimming: lie in the water instead of standing in it.
	var lift := 0.15 if swimming else 0.0
	_mesh.position.y = lerpf(_mesh.position.y, lift, 6.0 * dt)
