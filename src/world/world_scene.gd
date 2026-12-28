extends Node3D
## Turns the built world (world/*.bin) into meshes, materials and collision.
## If world/ is missing it is built first, so a fresh checkout runs.

const WorldStore := preload("res://src/world/world_store.gd")
const TofteData := preload("res://src/world/tofte_data.gd")
const TreeMesh := preload("res://src/world/tree_mesh.gd")
const TreeNear := preload("res://src/world/tree_near.gd")
const Grass := preload("res://src/world/grass.gd")
const WORLD_DIR := "res://world"
const TEX := "res://assets/textures/%s/%s.jpg"
## Scanned trees (Poly Haven, CC0) and their share per dataset tree class.
## GENERATED species mix. The scans are Poly Haven's pine and fir (mature
## trees) and two broadleaf trees that are not Nordic species (D-020).
const TREE_SPECIES := {
	"broadleaf": [["tree_small_02", 0.55], ["island_tree_02", 0.45]],
	"pine": [["pine_tree_01", 0.7], ["fir_tree_01", 0.3]],
	"shrub": [["bush_01", 1.0]],
}
## Bushes are widened to at least this, so points 1.5 m apart close up into a hedge.
const SHRUB_MIN_WIDTH := 2.1
## GENERATED colour push per kind: the scans are not Nordic species and the
## bush scan is grey-green; these move them towards Norwegian summer green.
const KIND_TINT := {
	"broadleaf": Color(0.92, 1.08, 0.80), "pine": Color(0.95, 1.10, 0.90), "shrub": Color(0.80, 1.20, 0.62),
}
const TREE_CELL := 120.0

var data: TofteData
var world: Dictionary
var _tex_cache := {}
var _road_mat: ShaderMaterial


func _ready() -> void:
	data = TofteData.new()
	data.load_all()
	if WorldStore.exists(WORLD_DIR):
		world = WorldStore.load_from(WORLD_DIR)
	else:
		world = WorldStore.build_to(WORLD_DIR)
	data.heights = world["terrain"]["heights"]  # the build levels the ground under roads
	_add_terrain()
	var b: Dictionary = world["buildings"]["surfaces"]
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.21, 0.26)
	glass.roughness = 0.05
	glass.metallic = 0.35
	glass.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	var window := ShaderMaterial.new()  # generated house windows: fake interior behind the pane
	window.shader = load("res://src/shaders/window.gdshader")
	var clear_glass := StandardMaterial3D.new()  # glazed porch roofs: you see through them
	clear_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_glass.albedo_color = Color(0.75, 0.88, 0.90, 0.28)
	clear_glass.roughness = 0.05
	clear_glass.metallic = 0.2
	clear_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blue_glass := StandardMaterial3D.new()  # tinted curtain-wall glazing (b196, by eye)
	blue_glass.albedo_color = Color(0.10, 0.30, 0.48)
	blue_glass.roughness = 0.08
	blue_glass.metallic = 0.55
	blue_glass.emission_enabled = true
	blue_glass.emission = Color(0.10, 0.28, 0.45)
	blue_glass.emission_energy_multiplier = 0.35
	var building_mats := {
		"timber": _building_mat("Planks010", Color(1.45, 1.45, 1.42), 0.15, false, 1.3),
		"brick": _building_mat("Bricks020", Color(1, 1, 1), 0.0, false, 1.2), "plain": _flat(0.85), "trim": _flat(0.6),
		"timber_v": _building_mat("Planks010", Color(1.45, 1.45, 1.42), 0.0, false, 1.3),
		"panel": _building_mat("Plaster001", Color(1.05, 1.05, 1.05), 0.0, false, 0.3), "glass_clear": clear_glass,
		"glass_blue": blue_glass, "glass": window, "roof_red": _building_mat("RoofingTiles012A", Color(1, 1, 1), 0.0, true, 1.8),
		"roof_dark": _building_mat("RoofingTiles013A", Color(1, 1, 1), 0.0, true, 1.8),
		"roof_grey": _building_mat("RoofingTiles013A", Color(2.6, 2.6, 2.7), 0.0, true, 1.2),
		"roof_brown": _building_mat("RoofingTiles012A", Color(0.30, 0.21, 0.18), 0.0, true, 1.8),
		"roof_flat": _pbr("Gravel022", true, Color(0.55, 0.55, 0.56)),
		"plaster": _building_mat("Plaster001", Color(1, 1, 1), 0.0, false, 1.0),
		"steel": _building_mat("CorrugatedSteel005", Color(1, 1, 1), 0.0, false, 1.2),
		"concrete": _pbr("Concrete034", true), "asphalt": _pbr("Asphalt026B", true, Color(1.75, 1.75, 1.78)),
		"sign": _sign_material(),
	}
	for k in b:
		if (k as String).begins_with("photo_"):  # sign faces and murals: images of images
			building_mats[k] = _photo_mat("res://assets/facades/atlas_%s" % (k as String).trim_prefix("photo_"))
		if (k as String).begins_with("ref_"):    # the road photos as a hidden reference layer (F6)
			building_mats[k] = _photo_mat("res://assets/facades/atlas_%s" % (k as String).trim_prefix("ref_"))
	_add_surfaces("Buildings", b, building_mats)
	_add_collision("BuildingsBody", world["buildings"]["collision"])
	_add_props(world["buildings"].get("props", []))
	for n in get_node("Buildings").get_children():
		if String(n.name).begins_with("ref_"):
			n.visible = false
	var wear_noise := _noise(0.02, false, 31)
	var marking := ShaderMaterial.new()
	marking.shader = load("res://src/shaders/marking.gdshader")
	marking.set_shader_parameter("noise_tex", wear_noise)
	var road := ShaderMaterial.new()
	road.shader = load("res://src/shaders/road.gdshader")
	road.set_shader_parameter("albedo_tex", _tex("Asphalt026B", "Color"))
	road.set_shader_parameter("normal_tex", _tex("Asphalt026B", "NormalGL"))
	road.set_shader_parameter("rough_tex", _tex("Asphalt026B", "Roughness"))
	road.set_shader_parameter("noise_tex", wear_noise)
	_road_mat = road
	add_to_group("weather")
	_add_surfaces("Roads", world["roads"]["surfaces"], {
		"asphalt": road,
		"gravel": _pbr("Gravel022", true, Color(0.95, 0.90, 0.82)), "marking": marking,
	})
	# Roads are drawn 5 to 10 cm above the terrain. They collide as drawn, so
	# feet and wheels stand on the surface that is seen.
	var road_faces := PackedVector3Array()
	road_faces.append_array(world["roads"]["surfaces"]["asphalt"]["vertices"])
	road_faces.append_array(world["roads"]["surfaces"]["gravel"]["vertices"])
	if b.has("asphalt"):
		road_faces.append_array(b["asphalt"]["vertices"])
	_add_collision("RoadsBody", road_faces)
	_add_surfaces("Structures", world["structures"]["surfaces"], {
		"wood": _pbr("Planks010", true, Color(0.75, 0.62, 0.48)), "rock": _pbr("Rock020", true),
	})
	_add_collision("StructuresBody", world["structures"]["collision"])
	_add_surfaces("Gardens", world["gardens"]["surfaces"], {
		"hedge": _pbr("Moss002", true, Color(0.80, 1.00, 0.62)), "fence": _pbr("Planks010", true, Color(1.4, 1.4, 1.38)),
	})
	_add_collision("GardensBody", world["gardens"]["collision"])
	_add_street(glass, marking)
	_add_trees()
	_add_water()
	_add_poi_labels()
	_add_letterings()


## Roadside objects from NVDB (street_builder.gd).
func _add_street(glass: Material, marking: Material) -> void:
	if not world.has("street"):
		return
	var st: Dictionary = world["street"]
	var metal := _flat(0.42)
	metal.metallic = 0.55
	var face := ShaderMaterial.new()
	face.shader = load("res://src/shaders/sign.gdshader")
	var atlas_path := "res://assets/signs/atlas.png"
	if ResourceLoader.exists(atlas_path):
		face.set_shader_parameter("atlas", load(atlas_path))
	elif FileAccess.file_exists(atlas_path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(atlas_path))
		img.generate_mipmaps()
		face.set_shader_parameter("atlas", ImageTexture.create_from_image(img))
	var mesh := ShaderMaterial.new()
	mesh.shader = load("res://src/shaders/fence.gdshader")
	mesh.set_shader_parameter("albedo_tex", _tex("Fence003", "Color"))
	mesh.set_shader_parameter("opacity_tex", _tex("Fence003", "Opacity"))
	mesh.set_shader_parameter("normal_tex", _tex("Fence003", "NormalGL"))
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.95, 0.93, 0.86)
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.93, 0.78)
	lens.emission_energy_multiplier = 0.6  # daylight: the lens only looks pale; raise at night
	var iron := _flat(0.6)
	iron.metallic = 0.4
	var pane := StandardMaterial3D.new()  # shelter glass: see-through, unlike the window glass
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.albedo_color = Color(0.75, 0.85, 0.88, 0.22)
	pane.roughness = 0.05
	pane.metallic = 0.2
	var kerb := _pbr("Granite005A", true)
	kerb.roughness = 0.85  # the scan is polished stone; kerbs are rough-hewn
	kerb.roughness_texture = null
	var cover_sh := ShaderMaterial.new()
	cover_sh.shader = load("res://src/shaders/decal_cutout.gdshader")
	cover_sh.set_shader_parameter("albedo_tex", _tex("ManholeCover009", "Color"))
	cover_sh.set_shader_parameter("opacity_tex", _tex("ManholeCover009", "Opacity"))
	cover_sh.set_shader_parameter("normal_tex", _tex("ManholeCover009", "NormalGL"))
	cover_sh.set_shader_parameter("rough_tex", _tex("ManholeCover009", "Roughness"))
	_add_surfaces("Street", st["surfaces"], {
		"metal": metal, "matte": _flat(0.85), "sign": _flat(0.45), "signface": face, "kerb": kerb,
		"concrete": _pbr("Concrete034", true), "rockwall": _pbr("Rock030", true),
		"paving": _pbr("Asphalt031", true), "fill": _pbr("Grass004", true, Color(0.62, 0.66, 0.46)),
		"glass": pane, "mesh": mesh, "marking": marking, "lens": lens, "iron": iron,
		"hump": _pbr("Asphalt026B", true, Color(1.25, 1.25, 1.27)), "manhole": cover_sh,
	})
	_add_collision("StreetBody", st["collision"])
	# The words on street-name, direction and sub-signs: NVDB's real text.
	# GENERATED: the typeface (the engine's default, not Trafikkalfabetet).
	var labels := Node3D.new()
	labels.name = "SignText"
	add_child(labels)
	for l in st.get("labels", []):
		var lab := Label3D.new()
		lab.text = l[2]
		lab.font_size = 96
		lab.pixel_size = float(l[3]) / 70.0
		lab.modulate = l[4]
		lab.outline_size = 0
		lab.shaded = true
		lab.double_sided = false
		lab.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lab.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		# shrink to the plate's width; only long sub-sign texts wrap
		var font := ThemeDB.fallback_font
		var text_w := font.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lab.font_size).x * lab.pixel_size
		if (lab.text as String).length() > 18:
			lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lab.width = float(l[5]) / lab.pixel_size
			lab.line_spacing = -8.0
		elif text_w > float(l[5]):
			lab.pixel_size *= float(l[5]) / text_w
		lab.position = l[0]
		var nm: Vector3 = l[1]
		lab.rotation.y = atan2(nm.x, nm.z)
		lab.visibility_range_end = 60.0
		labels.add_child(lab)


## How wet the roads are, 0 to 1 (graphics.gd sets it with the time of day).
func set_wetness(w: float) -> void:
	if _road_mat:
		_road_mat.set_shader_parameter("wetness", w)


## F6 lays the road photos over the walls that were built from them, for comparison.
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		for n in get_node("Buildings").get_children():
			if String(n.name).begins_with("ref_"):
				n.visible = not n.visible


func ground(x: float, z: float) -> float:
	return data.ground(x, z)


# ---------------------------------------------------------------- materials

## Imported texture if the project has been imported, else read from the file.
func _tex(id: String, map: String) -> Texture2D:
	var path := TEX % [id, map]
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img:
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t


func _pbr(id: String, vertex_tint: bool, tint := Color(1, 1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(id, "Color")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(id, "NormalGL")
	m.roughness_texture = _tex(id, "Roughness")
	var ao := _tex(id, "AmbientOcclusion")
	if ao:
		m.ao_enabled = true
		m.ao_texture = ao
	m.vertex_color_use_as_albedo = vertex_tint
	m.vertex_color_is_srgb = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Loose things in front of buildings (parasols, tables, bins ...): one node each,
## sharing a mesh per type, hidden beyond PROP_RANGE_M.
const PROP_RANGE_M := 110.0

func _add_props(list: Array) -> void:
	if list.is_empty():
		return
	var PropMeshes := load("res://src/world/prop_meshes.gd")
	var root := Node3D.new()
	root.name = "Props"
	add_child(root)
	var meshes := {}
	var tints := {}
	var fixed := _flat(0.6)
	for p in list:
		var type: String = p["type"]
		if not meshes.has(type):
			meshes[type] = PropMeshes.make(type)
		if meshes[type] == null:
			continue
		var col: Color = p["color"]
		var key := col.to_html(false)
		if not tints.has(key):
			var m := _flat(0.7)
			m.albedo_color = col
			tints[key] = m
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[type]
		mi.set_surface_override_material(0, tints[key])
		if (meshes[type] as ArrayMesh).get_surface_count() > 1:
			mi.set_surface_override_material(1, fixed)
		mi.position = p["pos"]
		mi.rotation.y = p["yaw"]
		mi.scale = p["scale"]
		mi.visibility_range_end = PROP_RANGE_M
		mi.visibility_range_end_margin = 10.0
		root.add_child(mi)


## A scanned material with generated weathering (src/shaders/building.gdshader).
func _building_mat(id: String, tint: Color, board_m: float, roof: bool, normal_strength: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/building.gdshader")
	m.set_shader_parameter("albedo_tex", _tex(id, "Color"))
	m.set_shader_parameter("normal_tex", _tex(id, "NormalGL"))
	m.set_shader_parameter("rough_tex", _tex(id, "Roughness"))
	var ao := _tex(id, "AmbientOcclusion")
	if ao:
		m.set_shader_parameter("ao_tex", ao)
	# The paint colour comes from the vertex colour; the scan only adds its grain. So
	# the scan is divided by its own mean colour: a wall described as white is white.
	var mean := Vector3.ONE
	var ctex := _tex(id, "Color")
	if ctex != null and ctex.get_image() != null:
		var img := ctex.get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var acc := Vector3.ZERO
		for y in 8:
			for x in 8:
				var c := img.get_pixel(x, y).srgb_to_linear()
				acc += Vector3(c.r, c.g, c.b)
		mean = acc / 64.0
	var lum := maxf(0.05, 0.3 * mean.x + 0.6 * mean.y + 0.1 * mean.z)
	if not roof:  # roofs keep the scan's own colour (red or dark tiles)
		tint = Color(1.0 / lum, 1.0 / lum, 1.0 / lum)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("board_m", board_m)
	m.set_shader_parameter("is_roof", 1.0 if roof else 0.0)
	m.set_shader_parameter("normal_strength", normal_strength)
	return m


## Wall photographs (Statens vegvesen Vegbilder, NLOD) with a mask that cuts
## away the sky around the building. `path` is the atlas without extension.
func _photo_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/facade.gdshader")
	var names := {"albedo_tex": path + ".jpg", "mask_tex": path + "_mask.png"}
	for key in names:
		var file: String = names[key]
		var t: Texture2D = null
		if ResourceLoader.exists(file):
			t = load(file)
		elif FileAccess.file_exists(file):
			var img := Image.load_from_file(ProjectSettings.globalize_path(file))
			if img:
				img.generate_mipmaps()
				t = ImageTexture.create_from_image(img)
		m.set_shader_parameter(key, t)
	return m


func _flat(roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	return m


func _noise(freq: float, normal: bool, seed_ := 1) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = 6.0
	t.noise = n
	return t


# ---------------------------------------------------------------- geometry

func _mesh(layer: Dictionary, mat: Material, tangents: bool) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = layer["vertices"]
	arr[Mesh.ARRAY_NORMAL] = layer["normals"]
	arr[Mesh.ARRAY_COLOR] = layer["colors"]
	if layer.has("uvs"):
		arr[Mesh.ARRAY_TEX_UV] = layer["uvs"]
	if layer.has("indices"):
		arr[Mesh.ARRAY_INDEX] = layer["indices"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if tangents and layer.has("uvs"):
		var st := SurfaceTool.new()
		st.create_from(m, 0)
		st.generate_tangents()
		m = st.commit()
	m.surface_set_material(0, mat)
	return m


func _add_surfaces(group: String, surfaces: Dictionary, mats: Dictionary) -> void:
	var root := Node3D.new()
	root.name = group
	add_child(root)
	for k in surfaces:
		var layer: Dictionary = surfaces[k]
		if (layer["vertices"] as PackedVector3Array).is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = k
		mi.mesh = _mesh(layer, mats[k], mats[k] is StandardMaterial3D and (mats[k] as StandardMaterial3D).normal_enabled)
		if k in ["marking", "asphalt", "gravel", "paving", "hump", "iron", "manhole"]:
			# lying on the ground: a shadow from them would only darken the terrain under their edges
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


func _add_collision(node_name: String, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = node_name
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _add_terrain() -> void:
	var t: Dictionary = world["terrain"]
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/shaders/terrain.gdshader")
	for pair in [["grass", "Grass004"], ["rock", "Rock020"], ["sand", "Ground055S"], ["forest", "Ground024"]]:
		sm.set_shader_parameter(pair[0] + "_a", _tex(pair[1], "Color"))
		sm.set_shader_parameter(pair[0] + "_n", _tex(pair[1], "NormalGL"))
	sm.set_shader_parameter("gravel_a", _tex("Gravel022", "Color"))
	var macro := _noise(0.012, false, 7)
	sm.set_shader_parameter("macro", macro)
	_add_grass(t, macro, sm)
	_add_far_terrain(t)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = _mesh(t, sm, false)
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var shape := HeightMapShape3D.new()
	shape.map_width = t["cols"]
	shape.map_depth = t["rows"]
	shape.map_data = t["heights"]
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var s: float = t["step"]
	# HeightMapShape3D has 1 unit cells centred on its origin.
	body.position = Vector3(t["x0"] + (t["cols"] - 1) * s * 0.5, 0.0, t["z0"] + (t["rows"] - 1) * s * 0.5)
	body.scale = Vector3(s, 1.0, s)
	body.add_child(cs)
	add_child(body)


## The land beyond the detailed area (data/far_height_40m.bin, Kartverket DTM
## at 40 m, tools/fetch_far_terrain.py), so the world does not end in a square
## edge. Drawn only; nothing out there has collision.
func _add_far_terrain(t: Dictionary) -> void:
	var f := FileAccess.open("res://data/far_height_40m.bin", FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "TFAR":
		return
	var cols := f.get_32()
	var rows := f.get_32()
	var x0 := f.get_float()
	var z0 := f.get_float()
	var step := f.get_float()
	var h := f.get_buffer(cols * rows * 4).to_float32_array()
	# the detailed terrain's rectangle; far cells wholly inside it are left out
	var near := Rect2(t["x0"], t["z0"], (t["cols"] - 1) * t["step"], (t["rows"] - 1) * t["step"])
	var inner := near.grow(-step)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var hy := func(c: int, r: int) -> float:
		var p := Vector2(x0 + c * step, z0 + r * step)
		var y := h[clampi(r, 0, rows - 1) * cols + clampi(c, 0, cols - 1)]
		if y < 0.6:
			y = -5.0  # the terrain model is 0 over the sea: keep it well under the water plane
		return y - 12.0 if near.grow(-2.0).has_point(p) else y  # dips under the detailed terrain
	for r in rows - 1:
		for c in cols - 1:
			var a := Vector2(x0 + c * step, z0 + r * step)
			if inner.has_point(a) and inner.has_point(a + Vector2(step, step)):
				continue
			var ys := [hy.call(c, r), hy.call(c + 1, r), hy.call(c + 1, r + 1), hy.call(c, r + 1)]
			if maxf(maxf(ys[0], ys[1]), maxf(ys[2], ys[3])) < -1.0:
				continue  # open sea
			var p := [Vector3(a.x, ys[0], a.y), Vector3(a.x + step, ys[1], a.y), Vector3(a.x + step, ys[2], a.y + step),
					Vector3(a.x, ys[3], a.y + step)]
			for k in [0, 1, 3, 1, 2, 3]:
				verts.push_back(p[k])
				var cc: int = c + (1 if k in [1, 2] else 0)
				var rr: int = r + (1 if k in [2, 3] else 0)
				norms.push_back(Vector3(hy.call(cc - 1, rr) - hy.call(cc + 1, rr), 2.0 * step,
						hy.call(cc, rr - 1) - hy.call(cc, rr + 1)).normalized())
	# a skirt under the edge of the detailed terrain closes the seam between the two
	var nc: int = t["cols"]
	var nr: int = t["rows"]
	var th: PackedFloat32Array = t["heights"]
	var s: float = t["step"]
	var edge := []
	for c in nc:
		edge.push_back(Vector2i(c, 0))
	for r in nr:
		edge.push_back(Vector2i(nc - 1, r))
	for c in range(nc - 1, -1, -1):
		edge.push_back(Vector2i(c, nr - 1))
	for r in range(nr - 1, -1, -1):
		edge.push_back(Vector2i(0, r))
	var mid := near.get_center()
	for i in edge.size() - 1:
		var q := []
		for e: Vector2i in [edge[i], edge[i + 1]]:
			q.push_back(Vector3(t["x0"] + e.x * s, th[e.y * nc + e.x], t["z0"] + e.y * s))
		if maxf(q[0].y, q[1].y) < -0.5:
			continue
		var out := Vector3(q[0].x - mid.x, 0, q[0].z - mid.y).normalized()
		var lo0: Vector3 = q[0] + out * 30.0 - Vector3(0, 14.0, 0)
		var lo1: Vector3 = q[1] + out * 30.0 - Vector3(0, 14.0, 0)
		var nn := (Vector3.UP + out * 0.4).normalized()
		for v in [q[0], q[1], lo1, q[0], lo1, lo0, q[0], lo1, q[1], q[0], lo0, lo1]:  # both windings
			verts.push_back(v)
			norms.push_back(nn)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/shaders/far_terrain.gdshader")
	sm.set_shader_parameter("forest_a", _tex("Ground024", "Color"))
	sm.set_shader_parameter("rock_a", _tex("Rock020", "Color"))
	sm.set_shader_parameter("macro", _noise(0.012, false, 7))
	var mi := MeshInstance3D.new()
	mi.name = "FarTerrain"
	mi.mesh = mesh
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 3D grass near the camera, where the ground is lawn or meadow (GENERATED).
func _add_grass(t: Dictionary, macro: Texture2D, terrain_mat: ShaderMaterial) -> void:
	var cols: int = t["cols"]
	var rows: int = t["rows"]
	var w: PackedColorArray = t["colors"]  # r rock, g sand, b forest floor, a road verge
	var h: PackedFloat32Array = t["heights"]
	var bytes := PackedByteArray()
	bytes.resize(cols * rows)
	for i in cols * rows:
		var c := w[i]
		var ok := 1.0 - maxf(maxf(c.r * 2.0, c.g * 2.0), maxf(c.b * 1.5, smoothstep(0.30, 0.62, c.a)))
		if h[i] < 0.5:
			ok = 0.0
		bytes[i] = int(clampf(ok, 0.0, 1.0) * 255.0)
	# the fuel station forecourt is asphalt laid on the terrain
	for rec in world["buildings"]["info"]:
		if rec["canopy"]:
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for p: Vector2 in rec["ring"]:
				lo = lo.min(p)
				hi = hi.max(p)
			var s: float = t["step"]
			for r in range(maxi(0, floori((lo.y - 12.0 - t["z0"]) / s)), mini(rows, ceili((hi.y + 12.0 - t["z0"]) / s) + 1)):
				for cc in range(maxi(0, floori((lo.x - 12.0 - t["x0"]) / s)), mini(cols, ceili((hi.x + 12.0 - t["x0"]) / s) + 1)):
					bytes[r * cols + cc] = 0
	# Second channel: mown lawn (within about 20 m of a dwelling) or meadow.
	# GENERATED: the dataset has no gardens.
	var lawn := PackedByteArray()
	lawn.resize(cols * rows)
	var gs: float = t["step"]
	for rec in world["buildings"]["info"]:
		if not (rec["type"] in ["house", "terrace", "apartments", "school", "civic"]):
			continue
		var cen := Vector2.ZERO
		for p: Vector2 in rec["ring"]:
			cen += p
		cen /= (rec["ring"] as PackedVector2Array).size()
		var rad := 22.0
		for r in range(maxi(0, floori((cen.y - rad - t["z0"]) / gs)), mini(rows, ceili((cen.y + rad - t["z0"]) / gs) + 1)):
			for cc in range(maxi(0, floori((cen.x - rad - t["x0"]) / gs)), mini(cols, ceili((cen.x + rad - t["x0"]) / gs) + 1)):
				var dd := cen.distance_to(Vector2(t["x0"] + cc * gs, t["z0"] + r * gs))
				var v := int(255.0 * (1.0 - smoothstep(rad * 0.65, rad, dd)))
				if v > lawn[r * cols + cc]:
					lawn[r * cols + cc] = v
	var rg := PackedByteArray()
	rg.resize(cols * rows * 2)
	for i in cols * rows:
		rg[i * 2] = bytes[i]
		rg[i * 2 + 1] = lawn[i]
	var mask_tex := ImageTexture.create_from_image(Image.create_from_data(cols, rows, false, Image.FORMAT_RG8, rg))
	terrain_mat.set_shader_parameter("mask_tex", mask_tex)
	var grass := Grass.new()
	grass.name = "Grass"
	grass.setup(t, mask_tex, _tex("Grass004", "Color"), macro)
	add_child(grass)


func _add_trees() -> void:
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)
	var near := TreeNear.new()
	near.name = "NearTrees"
	root.add_child(near)
	# TOFTE_VEG_OFF=shrub,pine,... leaves kinds out, to measure what they cost.
	var off := OS.get_environment("TOFTE_VEG_OFF").split(",")
	for kind in ["broadleaf", "pine", "shrub"]:
		if not world["trees"].has(kind) or kind in off:
			continue
		var recs: PackedFloat32Array = world["trees"][kind]
		var species: Array = (TREE_SPECIES[kind] as Array).filter(func(sp): return TreeMesh.ready(sp[0]))
		if species.is_empty():
			continue  # not baked: run tools/bake_tree_impostors.py
		var meshes := []
		var min_scale := []
		var fit := []  # a very wide scan is scaled down so its crown stays plausible
		var has_near := []
		for sp in species:
			meshes.push_back(TreeMesh.impostor(sp[0]))
			var inf := TreeMesh.info(sp[0])
			fit.push_back(minf(1.0, 1.25 * float(inf["height_m"]) / float(inf["width_m"])))
			has_near.push_back(near.add_species(sp[0], float(inf["height_m"])))
			min_scale.push_back(SHRUB_MIN_WIDTH * float(inf["height_m"]) / float(inf["width_m"]) if kind == "shrub" else 0.0)
		# One MultiMesh per 120 m cell and variant: a MultiMesh is culled as a
		# whole, so cells let the engine skip what is off screen or far away.
		var cells := {}
		for i in recs.size() / 6:
			# GENERATED species choice, stable per tree.
			var pick := fposmod(recs[i * 6 + 5] * 7.31 + recs[i * 6 + 4], 1.0)
			var sp_i := 0
			while sp_i < species.size() - 1 and pick > float(species[sp_i][1]):
				pick -= float(species[sp_i][1])
				sp_i += 1
			var key := Vector3i(floori(recs[i * 6] / TREE_CELL), floori(recs[i * 6 + 2] / TREE_CELL), sp_i)
			if not cells.has(key):
				cells[key] = []
			cells[key].push_back(i)
		for key: Vector3i in cells:
			var list: Array = cells[key]
			var origin := Vector3((key.x + 0.5) * TREE_CELL, 0.0, (key.y + 0.5) * TREE_CELL)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = meshes[key.z]
			mm.instance_count = list.size()
			for k in list.size():
				var o: int = list[k] * 6
				var h := recs[o + 3] * float(fit[key.z])
				var width := maxf(h * (0.9 + 0.25 * recs[o + 5]), float(min_scale[key.z]))
				var basis := Basis(Vector3.UP, recs[o + 4]).scaled(Vector3(width, h, width))
				var at := Vector3(recs[o], recs[o + 1], recs[o + 2])
				mm.set_instance_transform(k, Transform3D(basis, at - origin))
				# GENERATED variation in hue and brightness from tree to tree
				var v := recs[o + 5]
				var tint := 0.86 + 0.26 * v
				var hue: Color = KIND_TINT[kind]
				mm.set_instance_color(k, Color(hue.r * tint * (0.94 + 0.12 * fposmod(v * 3.7, 1.0)), hue.g * tint,
						hue.b * tint * (0.88 + 0.10 * fposmod(v * 5.3, 1.0))))
				mm.set_instance_custom_data(k, Color(0, 0, 0, 0))
				if has_near[key.z]:
					near.add_tree(species[key.z][0], Transform3D(basis, at), mm, k)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = origin
			root.add_child(mmi)


func _add_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(30000, 30000)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/shaders/water.gdshader")
	sm.set_shader_parameter("wave_a", _noise(0.02, true, 11))
	sm.set_shader_parameter("wave_b", _noise(0.035, true, 23))
	sm.set_shader_parameter("foam_noise", _noise(0.03, false, 5))
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_poi_labels() -> void:
	for p in data.pois:
		var l := Label3D.new()
		l.text = p["name"]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0009
		l.outline_size = 10
		l.modulate = Color(1, 0.95, 0.75)
		l.visibility_range_end = 220.0  # keep distant labels from piling up
		l.position = Vector3(p["x"], data.ground(p["x"], p["z"]) + 14.0, p["z"])
		add_child(l)


## Name of the nearest named street within max_dist metres, or "".
func street_at(x: float, z: float, max_dist := 14.0) -> String:
	var best := max_dist
	var name_ := ""
	var p := Vector2(x, z)
	for r in world["roads"]["lines"]:
		if r["name"] == null:
			continue
		var line: PackedVector2Array = r["line"]
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			var dd := p.distance_to(q)
			if dd < best:
				best = dd
				name_ = r["name"]
	return name_


## The fuel station sign, cut from a Statens vegvesen road photo (NLOD).
func _sign_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var path := "res://assets/signs/fuel_pylon.png"
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	m.roughness = 0.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Letters fixed to a facade (for example on glazing), as the road photo shows them.
## Position and size are from the photo; the typeface is the engine's default.
func _add_letterings() -> void:
	for rec in world["buildings"]["info"]:
		for lt in rec.get("letterings", []):
			var n: Vector3 = lt["n"]
			var right := Vector3(n.z, 0, -n.x)
			var l := Label3D.new()
			l.text = lt["text"]
			l.modulate = Color(lt["color"][0], lt["color"][1], lt["color"][2])
			l.outline_size = 10
			l.outline_modulate = l.modulate
			l.font_size = 128
			l.pixel_size = float(lt["h"]) / 128.0
			l.shaded = false
			l.double_sided = false
			l.position = (lt["p"] as Vector3) + n * 0.02
			l.basis = Basis(right, Vector3.UP, n)
			add_child(l)
