extends RefCounted
## Trees as impostors baked from scanned Poly Haven trees
## (tools/bake_tree_impostors.py): one card per tree, turned towards the viewer
## by the shader, showing the baked view nearest to the viewing direction.
## The mesh is 1 unit tall and is scaled per instance to the measured canopy
## height. Which species stands where is GENERATED; the dataset only knows
## position, height and conifer/broadleaf.

const DIR := "res://assets/trees/"
const SHADER := preload("res://src/shaders/tree_impostor.gdshader")


static func info(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + id + "/impostor.json"))


## True if the species has been baked in the current atlas format.
static func ready(id: String) -> bool:
	var path := DIR + id + "/impostor.json"
	return FileAccess.file_exists(path) and info(id).has("frames")


static func material(id: String) -> ShaderMaterial:
	var d := info(id)
	var h: float = d["height_m"]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", load(DIR + id + "/albedo.png"))
	m.set_shader_parameter("normal_tex", load(DIR + id + "/normal.png"))
	m.set_shader_parameter("frames", float(d["frames"]))
	m.set_shader_parameter("frame_size", Vector2(float(d["frame_w_m"]) / h, float(d["frame_h_m"]) / h))
	m.set_shader_parameter("centre", Vector3(float(d["centre_x_m"]), float(d["centre_y_m"]), float(d["centre_z_m"])) / h)
	m.set_shader_parameter("crown_radius", 0.5 * float(d["width_m"]) / h)
	return m


## A unit quad; the shader places and turns it.
static func impostor(id: String) -> ArrayMesh:
	var d := info(id)
	var h: float = d["height_m"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := [Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)]
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_normal(Vector3.BACK)
		st.add_vertex(p[k])
	var mesh := st.commit()
	var r: float = maxf(float(d["frame_w_m"]), float(d["frame_h_m"])) / h
	mesh.custom_aabb = AABB(Vector3(-r, -0.2, -r), Vector3(2.0 * r, 1.4 + r * 0.5, 2.0 * r))
	mesh.surface_set_material(0, material(id))
	return mesh
