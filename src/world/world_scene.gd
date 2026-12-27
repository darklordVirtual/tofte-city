extends Node3D
## Turns the built world (world/*.bin) into meshes, materials and collision.
## If world/ is missing it is built first, so a fresh checkout runs.

const WorldStore := preload("res://src/world/world_store.gd")
const TofteData := preload("res://src/world/tofte_data.gd")
const TreeMesh := preload("res://src/world/tree_mesh.gd")
const WORLD_DIR := "res://world"
const TEX := "res://assets/textures/%s/%s.jpg"
## Scanned trees (Poly Haven, CC0) and their share per dataset tree class.
const TREE_SPECIES := {
	"broadleaf": [["tree_small_02", 0.55], ["island_tree_02", 0.45]],
	"pine": [["pine_sapling_small", 0.7], ["fir_sapling_medium", 0.3]],
}
const TREE_CELL := 120.0

var data: TofteData
var world: Dictionary
var _tex_cache := {}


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
	_add_surfaces("Buildings", b, {
		"timber": _pbr("Planks010", true, Color(1.45, 1.45, 1.42)), "brick": _pbr("Bricks020", true), "plain": _flat(0.85),
		"glass": glass, "roof_red": _pbr("RoofingTiles012A", true), "roof_dark": _pbr("RoofingTiles013A", true),
		"roof_flat": _pbr("Gravel022", true, Color(0.55, 0.55, 0.56)),
		"plaster": _pbr("Plaster001", true), "steel": _pbr("CorrugatedSteel005", true),
		"concrete": _pbr("Concrete034", true), "asphalt": _pbr("Asphalt026B", true, Color(0.80, 0.80, 0.82)),
	})
	_add_collision("BuildingsBody", world["buildings"]["collision"])
	var marking := _flat(0.6)
	_add_surfaces("Roads", world["roads"]["surfaces"], {
		"asphalt": _pbr("Asphalt026B", true, Color(0.80, 0.80, 0.82)),
		"gravel": _pbr("Gravel022", true, Color(0.95, 0.90, 0.82)), "marking": marking,
	})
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


## Roadside objects from NVDB (street_builder.gd).
func _add_street(glass: Material, marking: Material) -> void:
	if not world.has("street"):
		return
	var metal := _flat(0.45)
	metal.metallic = 0.35
	var mesh := _flat(0.6)
	mesh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.albedo_color = Color(1, 1, 1, 0.35)
	_add_surfaces("Street", world["street"]["surfaces"], {
		"metal": metal, "sign": _flat(0.55), "stone": _pbr("Concrete034", true),
		"paving": _pbr("Asphalt026B", true, Color(0.95, 0.95, 0.96)), "glass": glass, "mesh": mesh, "marking": marking,
	})
	_add_collision("StreetBody", world["street"]["collision"])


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
		if k == "marking":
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
	sm.set_shader_parameter("macro", _noise(0.012, false, 7))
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


func _add_trees() -> void:
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)
	for kind in ["broadleaf", "pine"]:
		var recs: PackedFloat32Array = world["trees"][kind]
		var species: Array = TREE_SPECIES[kind]
		var meshes := []
		var fit := []  # a very wide scan is scaled down so its crown stays plausible
		for sp in species:
			meshes.push_back(TreeMesh.impostor(sp[0]))
			var inf := TreeMesh.info(sp[0])
			fit.push_back(minf(1.0, 1.25 * float(inf["height_m"]) / float(inf["width_m"])))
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
			mm.mesh = meshes[key.z]
			mm.instance_count = list.size()
			for k in list.size():
				var o: int = list[k] * 6
				var h := recs[o + 3] * float(fit[key.z])
				var width := h * (0.9 + 0.25 * recs[o + 5])
				var basis := Basis(Vector3.UP, recs[o + 4]).scaled(Vector3(width, h, width))
				mm.set_instance_transform(k, Transform3D(basis, Vector3(recs[o], recs[o + 1], recs[o + 2]) - origin))
				var tint := 0.88 + 0.24 * recs[o + 5]
				mm.set_instance_color(k, Color(tint, tint * (0.97 + 0.06 * recs[o + 5]), tint * 0.94))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = origin
			root.add_child(mmi)


func _add_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(8000, 8000)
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
