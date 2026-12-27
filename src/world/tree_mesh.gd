extends RefCounted
## Tree impostors: three upright cards and one flat card per tree, textured
## with views baked from scanned Poly Haven trees (tools/bake_tree_impostors.py).
## The mesh is 1 unit tall and is scaled per instance to the measured canopy
## height. Which species stands where is GENERATED; the dataset only knows
## position, height and conifer/broadleaf.

const DIR := "res://assets/trees/"
const SHADER := preload("res://src/shaders/tree_impostor.gdshader")
## Height of the flat card as a fraction of tree height.
const TOP_CARD_AT := {"fir_sapling_medium": 0.38, "pine_sapling_small": 0.55}


static func info(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + id + "/impostor.json"))


static func material(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", load(DIR + id + "/albedo.png"))
	m.set_shader_parameter("normal_tex", load(DIR + id + "/normal.png"))
	return m


static func _card(st: SurfaceTool, o: Vector3, right: Vector3, up: Vector3, uv: Array, top: float) -> void:
	var n := right.cross(up).normalized()
	var p := [o - right * 0.5, o + right * 0.5, o + right * 0.5 + up, o - right * 0.5 + up]
	var t := [Vector2(uv[0], uv[3]), Vector2(uv[2], uv[3]), Vector2(uv[2], uv[1]), Vector2(uv[0], uv[1])]
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_tangent(Plane(right.normalized(), 1.0))
		st.set_uv(t[k])
		st.set_uv2(Vector2(top, 0.0))
		st.add_vertex(p[k])


static func impostor(id: String) -> ArrayMesh:
	var d := info(id)
	var h: float = d["height_m"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Dictionary in d["sides"]:
		var a := deg_to_rad(float(s["azimuth_deg"]))
		# The bake camera stood at azimuth a looking at the trunk; x is its right.
		var right := Vector3(cos(a), 0.0, -sin(a)) * (float(s["width_m"]) / h)
		_card(st, Vector3.ZERO, right, Vector3.UP * (float(s["height_m"]) / h), s["uv"], 0.0)
	var size: float = float(d["top"]["size_m"]) / h
	var y: float = TOP_CARD_AT.get(id, 0.62)
	_card(st, Vector3(0.0, y, size * 0.5), Vector3.RIGHT * size, Vector3.FORWARD * size, d["top"]["uv"], 1.0)
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3(-size * 0.5, 0.0, -size * 0.5), Vector3(size, 1.05, size))
	mesh.surface_set_material(0, material(id))
	return mesh
