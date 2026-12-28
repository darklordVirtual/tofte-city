extends Node3D
## A walking person: the same MakeHuman figure and animation library as the
## player (src/characters/player.gd), without a physics body. The ai moves it.
## GENERATED variety: clothes and hair are tinted per person and the height
## varies a little; it is one body and one face.

const CHARACTER := "res://assets/characters/adult_m01.glb"
const ANIMS := "res://assets/characters/anim_ual_standard.glb"
const SOLE_Y := 0.07   # the shoes' soles sit 7 cm under the rig's feet
const WALK_CLIP_SPEED := 1.5
const CLOTHES := [Color(1, 1, 1), Color(0.74, 0.80, 0.92), Color(0.92, 0.86, 0.76), Color(0.70, 0.73, 0.70),
		Color(0.84, 0.90, 0.84), Color(0.60, 0.62, 0.68)]
const HAIR := [Color(1, 1, 1), Color(1.6, 1.3, 0.8), Color(0.45, 0.4, 0.4), Color(1.7, 1.7, 1.7), Color(1.2, 0.8, 0.5)]

static var _lib: AnimationLibrary
static var _mats := {}

var _ap: AnimationPlayer
var _clip := ""
var _fig: Node3D


func setup(look: int) -> void:
	if not (ResourceLoader.exists(CHARACTER) and ResourceLoader.exists(ANIMS)):
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.25
		cm.height = 1.75
		mi.mesh = cm
		mi.position.y = 0.875
		add_child(mi)
		return
	_fig = (load(CHARACTER) as PackedScene).instantiate()
	_fig.position.y = SOLE_Y
	var k := 0.94 + float(look % 11) * 0.01
	_fig.scale = Vector3(k, k, k)
	add_child(_fig)
	_dress(look)
	if _lib == null:
		var src: Node = (load(ANIMS) as PackedScene).instantiate()
		var src_player: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		_lib = src_player.get_animation_library("").duplicate(true)
		src.free()
		for n in ["Idle", "Walk"]:
			if _lib.has_animation(n):
				_lib.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_ap = AnimationPlayer.new()
	_fig.add_child(_ap)
	_ap.root_node = _ap.get_path_to(_fig)
	_ap.add_animation_library("", _lib)
	show_motion(0.0)
	_ap.seek(float(look % 97) / 97.0, true)  # not everyone in step


func _dress(look: int) -> void:
	var cloth: Color = CLOTHES[look % CLOTHES.size()]
	var hair: Color = HAIR[(look / 7) % HAIR.size()]
	for mi: MeshInstance3D in _fig.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).to_lower()
		mi.visibility_range_end = 140.0
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if base == null:
				continue
			var tint := Color(1, 1, 1)
			if "casualsuit" in n:
				tint = cloth
			elif "short02" in n:
				tint = hair
			var key := "%s|%d|%s" % [n, s, tint.to_html()]
			if not _mats.has(key):
				var m := base.duplicate() as BaseMaterial3D
				if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.35
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.metallic = 0.0
				m.roughness = 0.55 if n == "human" else 0.85
				m.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g, m.albedo_color.b * tint.b, m.albedo_color.a)
				_mats[key] = m
			mi.set_surface_override_material(s, _mats[key])


## Walk or stand, with the stride matched to the ground speed (R-CHAR-01).
func show_motion(speed: float) -> void:
	if _ap == null:
		return
	var clip := "Walk" if speed > 0.25 else "Idle"
	if clip != _clip and _lib.has_animation(clip):
		_clip = clip
		_ap.play(clip, 0.3)
	_ap.speed_scale = clampf(speed / WALK_CLIP_SPEED, 0.5, 1.5) if clip == "Walk" else 1.0


func set_shown(on: bool) -> void:
	if visible == on:
		return
	visible = on
	if _ap:
		_ap.active = on
