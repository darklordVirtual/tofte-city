extends MultiMeshInstance3D
## 3D grass around the camera (see grass.gdshader). GENERATED.
## One MultiMesh of blade clumps in a square patch; the shader moves it with
## the camera, so there is no per-frame work here.

const PATCH := 34.0
const CLUMPS := 30000
const BLADES := 4


static func _rnd(i: int, salt: int) -> float:
	var h := (i * 374761393 + salt * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## One clump: a few tapering blades leaning outwards, 14 cm tall before the
## shader scales them.
static func _clump() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for b in BLADES:
		var ang := TAU * (float(b) + _rnd(b, 3)) / BLADES
		var out := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-out.z, 0, out.x) * 0.019
		var root := out * (0.015 + 0.03 * _rnd(b, 5))
		var mid := root + out * 0.025 + Vector3(0, 0.08, 0)
		var tip := root + out * (0.05 + 0.04 * _rnd(b, 7)) + Vector3(0, 0.14, 0)
		for p in [root - side, root + side, mid + side * 0.7, root - side, mid + side * 0.7, mid - side * 0.7,
				mid - side * 0.7, mid + side * 0.7, tip]:
			v.push_back(p)
			n.push_back(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## `terrain` is the world's terrain layer; `mask` has one pixel per height-grid
## vertex: red where grass may grow, green where it is mown lawn.
func setup(terrain: Dictionary, mask: Texture2D, grass_tex: Texture2D, macro: Texture2D) -> void:
	var cols: int = terrain["cols"]
	var rows: int = terrain["rows"]
	var himg := Image.create_from_data(cols, rows, false, Image.FORMAT_RF,
			(terrain["heights"] as PackedFloat32Array).to_byte_array())
	var sm := ShaderMaterial.new()
	sm.shader = load("res://src/shaders/grass.gdshader")
	sm.set_shader_parameter("height_tex", ImageTexture.create_from_image(himg))
	sm.set_shader_parameter("mask_tex", mask)
	sm.set_shader_parameter("grass_a", grass_tex)
	sm.set_shader_parameter("macro", macro)
	sm.set_shader_parameter("origin", Vector2(terrain["x0"], terrain["z0"]))
	sm.set_shader_parameter("grid", Vector2(cols, rows))
	sm.set_shader_parameter("cell", float(terrain["step"]))
	sm.set_shader_parameter("patch_size", PATCH)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _clump()
	multimesh = mm
	material_override = sm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_to_group("grass")
	set_level(1)
	custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))  # the shader moves it; never cull


## Density by quality level (graphics.gd): none, the M1 Air default, and two
## larger, denser patches for stronger machines.
func set_level(rank: int) -> void:
	var count: int = [0, CLUMPS, 70000, 140000][clampi(rank, 0, 3)]
	var patch: float = [PATCH, PATCH, 46.0, 60.0][clampi(rank, 0, 3)]
	visible = count > 0
	if count == 0 or multimesh.instance_count == count:
		return
	multimesh.instance_count = count
	for i in count:
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rnd(i, 1) * TAU),
				Vector3(_rnd(i, 2) * patch, 0, _rnd(i, 4) * patch)))
	(material_override as ShaderMaterial).set_shader_parameter("patch_size", patch)
