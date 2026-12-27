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
	var building_mats := {
		"timber": _pbr("Planks010", true, Color(1.45, 1.45, 1.42)), "brick": _pbr("Bricks020", true), "plain": _flat(0.85),
		"glass": window, "roof_red": _pbr("RoofingTiles012A", true), "roof_dark": _pbr("RoofingTiles013A", true),
		"roof_flat": _pbr("Gravel022", true, Color(0.55, 0.55, 0.56)),
		"plaster": _pbr("Plaster001", true), "steel": _pbr("CorrugatedSteel005", true),
		"concrete": _pbr("Concrete034", true), "asphalt": _pbr("Asphalt026B", true, Color(1.75, 1.75, 1.78)),
		"sign": _sign_material(),
	}
	for k in b:
		if (k as String).begins_with("photo_"):
			building_mats[k] = _photo_mat("res://assets/facades/atlas_%s" % (k as String).trim_prefix("photo_"))
	_add_surfaces("Buildings", b, building_mats)
	_add_collision("BuildingsBody", world["buildings"]["collision"])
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
	_add_surfaces("Roads", world["roads"]["surfaces"], {
		"asphalt": road,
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
	_add_surfaces("Street", st["surfaces"], {
		"metal": metal, "matte": _flat(0.85), "sign": _flat(0.45), "signface": face, "kerb": kerb,
		"concrete": _pbr("Concrete034", true), "rockwall": _pbr("Rock030", true),
		"paving": _pbr("Asphalt031", true), "fill": _pbr("Grass004", true, Color(0.62, 0.66, 0.46)),
		"glass": pane, "mesh": mesh, "marking": marking, "lens": lens, "iron": iron,
		"hump": _pbr("Asphalt026B", true, Color(1.25, 1.25, 1.27)),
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
	var macro := _noise(0.012, false, 7)
	sm.set_shader_parameter("macro", macro)
	_add_grass(t, macro)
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


## 3D grass near the camera, where the ground is lawn or meadow (GENERATED).
func _add_grass(t: Dictionary, macro: Texture2D) -> void:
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
	var grass := Grass.new()
	grass.name = "Grass"
	grass.setup(t, Image.create_from_data(cols, rows, false, Image.FORMAT_L8, bytes), _tex("Grass004", "Color"), macro)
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


## The fuel station sign, cut from a Statens vegvesen road photo (NLOD).
func _sign_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var path := "res://assets/signs/fuel_pylon.png"
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	m.roughness = 0.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m
