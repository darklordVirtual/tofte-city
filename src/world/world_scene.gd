extends Node3D
## Turns the built world (world/*.bin) into meshes and collision.
## If world/ is missing it is built first, so a fresh checkout runs.

const WorldStore := preload("res://src/world/world_store.gd")
const TofteData := preload("res://src/world/tofte_data.gd")
const WORLD_DIR := "res://world"

var data: TofteData
var world: Dictionary
var _mat: StandardMaterial3D


func _ready() -> void:
	data = TofteData.new()
	data.load_all()
	if WorldStore.exists(WORLD_DIR):
		world = WorldStore.load_from(WORLD_DIR)
	else:
		world = WorldStore.build_to(WORLD_DIR)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.9
	_add_terrain()
	_add_layer("Buildings", world["buildings"], true)
	_add_layer("Roads", world["roads"], false)
	_add_layer("Structures", world["structures"], true)
	_add_water()
	_add_poi_labels()


func ground(x: float, z: float) -> float:
	return data.ground(x, z)


func _mesh(layer: Dictionary) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = layer["vertices"]
	arr[Mesh.ARRAY_NORMAL] = layer["normals"]
	arr[Mesh.ARRAY_COLOR] = layer["colors"]
	if layer.has("indices"):
		arr[Mesh.ARRAY_INDEX] = layer["indices"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _mat)
	return m


func _add_terrain() -> void:
	var t: Dictionary = world["terrain"]
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = _mesh(t)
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


func _add_layer(layer_name: String, layer: Dictionary, collide: bool) -> void:
	if (layer["vertices"] as PackedVector3Array).is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = layer_name
	mi.mesh = _mesh(layer)
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.name = layer_name + "Body"
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(layer["vertices"])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)


func _add_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.10, 0.30, 0.38, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.2
	mi.material_override = m
	add_child(mi)


func _add_poi_labels() -> void:
	for p in data.pois:
		var l := Label3D.new()
		l.text = p["name"]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0011
		l.outline_size = 10
		l.modulate = Color(1, 0.93, 0.6)
		l.visibility_range_end = 260.0  # keep distant labels from piling up
		l.position = Vector3(p["x"], data.ground(p["x"], p["z"]) + 16.0, p["z"])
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
