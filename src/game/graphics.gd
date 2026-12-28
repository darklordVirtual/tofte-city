extends Node
## Sun, sky, atmosphere and post-processing, with a quality level (F3) and a
## time of day (F4). Both are saved in user://graphics.cfg.
##
## Quality: "medium" is tuned for the MacBook Air M1 (8 GB). "high" and
## "ultra" switch on what that machine cannot afford; "low" is for when even
## medium is too slow. Measured costs are in docs/decisions.md.
## Time of day: each has its own CC0 sky photograph (Poly Haven), and the sun
## is placed where the photograph's sun is. All GENERATED choices.

const SETTINGS := "user://graphics.cfg"
const QUALITY := ["low", "medium", "high", "ultra"]
const QUALITY_NO := ["lav", "middels", "høy", "ultra"]

## sky_az: where the sun is in the photograph as Godot shows it (clockwise
## from -Z), measured from its brightest pixel. az / el: where the sun is put
## in the world; the photograph is turned to match.
const TIMES := [
	{"name": "Ettermiddag", "hdr": "res://assets/sky/kloofendal_48d_partly_cloudy_puresky_2k.hdr",
		"sky_az": 214.2, "az": 225.0, "el": 47.9, "sun": 2.6, "sun_col": Color(1.0, 0.96, 0.90),
		"sky": 0.65, "ambient": 0.85, "ground": Color(0.25, 0.24, 0.17), "fog_col": Color(0.72, 0.79, 0.88),
		"fog": 0.00030, "scatter": 0.12, "exposure": 1.0, "blur": 1.2, "clouds": 0.30, "wet": 0.0,
		"warm": 0.035},
	{"name": "Gyllen time", "hdr": "res://assets/sky/kloppenheim_06_puresky_2k.hdr",
		"sky_az": 218.4, "az": 292.0, "el": 12.0, "sun": 3.2, "sun_col": Color(1.0, 0.66, 0.36),
		"sky": 0.95, "ambient": 0.9, "ground": Color(0.20, 0.14, 0.09), "fog_col": Color(0.86, 0.70, 0.56),
		"fog": 0.00028, "scatter": 0.30, "exposure": 1.0, "blur": 1.6, "clouds": 0.12, "wet": 0.0,
		"warm": 0.07},
	{"name": "Overskyet", "hdr": "res://assets/sky/kloofendal_overcast_puresky_2k.hdr",
		"sky_az": 209.6, "az": 225.0, "el": 35.0, "sun": 0.30, "sun_col": Color(1.0, 0.98, 0.96),
		"sky": 1.15, "ambient": 1.0, "ground": Color(0.12, 0.12, 0.10), "fog_col": Color(0.74, 0.76, 0.79),
		"fog": 0.00050, "scatter": 0.0, "exposure": 1.0, "blur": 4.0, "clouds": 0.0, "wet": 0.75,
		"warm": 0.0},
]

var quality := 1
var time := 0
var sun: DirectionalLight3D
var env: Environment
var sun_dir := Vector3.UP
var _sky_mat: ShaderMaterial
var _post: ShaderMaterial
var _note: Label
var _note_until := 0.0
var _probes: Array = []


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		quality = clampi(int(cfg.get_value("graphics", "quality", 1)), 0, QUALITY.size() - 1)
		time = clampi(int(cfg.get_value("graphics", "time", 0)), 0, TIMES.size() - 1)
	for a in OS.get_cmdline_user_args():  # for tests and captures: --quality=high --time=1
		if (a as String).begins_with("--quality="):
			quality = maxi(QUALITY.find((a as String).get_slice("=", 1)), 0)
		elif (a as String).begins_with("--time="):
			time = clampi(int((a as String).get_slice("=", 1)), 0, TIMES.size() - 1)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	env = Environment.new()
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://src/shaders/sky_photo.gdshader")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX keeps bright roofs and white walls from clipping and desaturates
	# highlights the way a camera does. No saturation boost.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.15
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.8
	env.sdfgi_energy = 0.8
	env.volumetric_fog_density = 0.003
	env.volumetric_fog_length = 200.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_add_post()
	_add_note()
	apply_time()
	apply_quality()


## Full-screen pass: cloud shadows and vignette (post_light.gdshader).
func _add_post() -> void:
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.006
	n.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.noise = n
	_post = ShaderMaterial.new()
	_post.shader = load("res://src/shaders/post_light.gdshader")
	_post.set_shader_parameter("noise_tex", nt)
	_post.render_priority = -100
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var mi := MeshInstance3D.new()
	mi.name = "PostLight"
	mi.mesh = quad
	mi.material_override = _post
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(mi)


func _add_note() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_note = Label.new()
	_note.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_note.position = Vector2(-420, 16)
	_note.size = Vector2(400, 30)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note.add_theme_font_size_override("font_size", 18)
	_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_note.add_theme_constant_override("outline_size", 5)
	_note.visible = false
	layer.add_child(_note)


func _process(_dt: float) -> void:
	if _note.visible and Time.get_ticks_msec() / 1000.0 > _note_until:
		_note.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F3:
			quality = (quality + 1) % QUALITY.size()
			apply_quality()
			_say("Grafikk: %s" % QUALITY_NO[quality])
			_save()
		elif e.physical_keycode == KEY_F4:
			time = (time + 1) % TIMES.size()
			apply_time()
			_say("Lys: %s" % TIMES[time]["name"])
			_save()


func _say(text: String) -> void:
	_note.text = text
	_note.visible = true
	_note_until = Time.get_ticks_msec() / 1000.0 + 3.0


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "time", time)
	cfg.save(SETTINGS)


func apply_time() -> void:
	var t: Dictionary = TIMES[time]
	var az := deg_to_rad(float(t["az"]))
	var el := deg_to_rad(float(t["el"]))
	sun_dir = Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	sun.basis = Basis.looking_at(-sun_dir)
	sun.light_energy = t["sun"]
	sun.light_color = t["sun_col"]
	sun.shadow_blur = t["blur"]
	if ResourceLoader.exists(t["hdr"]):
		_sky_mat.set_shader_parameter("panorama", load(t["hdr"]))
	_sky_mat.set_shader_parameter("energy", float(t["sky"]))
	_sky_mat.set_shader_parameter("ground", t["ground"])
	env.sky_rotation = Vector3(0.0, deg_to_rad(float(t["sky_az"]) - float(t["az"])), 0.0)
	env.ambient_light_energy = t["ambient"]
	env.tonemap_exposure = t["exposure"]
	env.fog_light_color = t["fog_col"]
	env.fog_density = t["fog"]
	env.fog_sun_scatter = t["scatter"]
	env.volumetric_fog_albedo = t["fog_col"]
	# Film-like grade: shadows a little cool, highlights a little warm.
	var w: float = t["warm"]
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.0, 0.0))
	g.set_color(1, Color(1.0, 1.0 - w * 0.3, 1.0 - w))
	g.add_point(0.22, Color(0.22 - w * 0.25, 0.22, 0.22 + w * 0.35))
	g.add_point(0.72, Color(0.72 + w * 0.2, 0.72, 0.72 - w * 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	env.adjustment_color_correction = gt
	_post.set_shader_parameter("cloud_strength", float(t["clouds"]))
	get_tree().call_group("weather", "set_wetness", float(t["wet"]))
	for p: ReflectionProbe in _probes:  # the light changed: capture again
		p.update_mode = ReflectionProbe.UPDATE_ALWAYS
		p.set_deferred("update_mode", ReflectionProbe.UPDATE_ONCE)


func apply_quality() -> void:
	var q: String = QUALITY[quality]
	var vp := get_viewport()
	var rank := quality
	# resolution and anti-aliasing
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.75 if q == "low" else 1.0
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if q == "ultra" else Viewport.SCREEN_SPACE_AA_FXAA
	vp.use_taa = q == "ultra"
	vp.msaa_3d = Viewport.MSAA_2X if q == "high" else (Viewport.MSAA_4X if q == "ultra" else Viewport.MSAA_DISABLED)
	# shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == "low" \
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [90.0, 170.0, 260.0, 400.0][rank]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096, 8192][rank], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			[RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][rank])
	# screen-space and volumetric effects
	env.ssao_enabled = rank >= 1
	env.glow_enabled = rank >= 1
	env.ssil_enabled = rank >= 2
	env.ssr_enabled = rank >= 2
	env.volumetric_fog_enabled = rank >= 2
	env.sdfgi_enabled = rank >= 3
	RenderingServer.environment_set_ssao_quality(
			RenderingServer.ENV_SSAO_QUALITY_VERY_LOW if rank <= 1 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
			rank <= 1, 0.5, 2, 50, 300)
	_post.set_shader_parameter("vignette", 0.0 if q == "low" else 0.22)
	for p: ReflectionProbe in _probes:
		p.visible = rank >= 1
	get_tree().call_group("grass", "set_level", rank)


## Reflection probes at busy spots, so glass, car paint and wet asphalt
## reflect the buildings around them and not only the sky. Captured once.
func add_probe(at: Vector3, size: Vector3) -> void:
	var p := ReflectionProbe.new()
	p.position = at
	p.size = size
	p.box_projection = true
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	p.enable_shadows = true
	p.max_distance = 250.0
	p.blend_distance = 8.0
	p.visible = quality >= 1
	add_child(p)
	_probes.push_back(p)
