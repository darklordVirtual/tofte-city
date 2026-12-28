extends MultiMeshInstance3D
## Seagulls circling over the shore. Entirely GENERATED: a few flat birds on
## circles, wings flapped in the vertex shader. One draw call.

const SHADER := """
shader_type spatial;
render_mode cull_disabled, unshaded;
void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.283;
	float flap = sin(TIME * (5.0 + INSTANCE_CUSTOM.y * 2.0) + phase) * 0.5 + 0.15;
	VERTEX.y += abs(VERTEX.x) * flap;
}
void fragment() {
	float tip = smoothstep(0.45, 0.62, abs(UV.x - 0.5) * 2.0 * 0.62);
	ALBEDO = mix(vec3(0.93, 0.93, 0.92), vec3(0.25, 0.26, 0.28), tip) * (0.75 + 0.25 * UV.y);
}
"""

var _birds := []  # {c: Vector3, r, w, a}
var _t := 0.0


func setup(data, count: int, seed_: int) -> void:
	if count <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	# shore points: where the ground is near sea level, on a coarse grid inside the play area
	var shore := []
	var b: Dictionary = data.bounds
	var x := float(b["x0"]) + 20.0
	while x < float(b["x1"]):
		var z := float(b["z0"]) + 20.0
		while z < float(b["z1"]):
			var g: float = data.ground(x, z)
			if g > -0.6 and g < 0.8:
				shore.push_back(Vector2(x, z))
			z += 40.0
		x += 40.0
	if shore.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# wingspan 1.3 m: body and two swept wings, flat
	var pts := [Vector3(-0.65, 0, 0.10), Vector3(-0.30, 0, -0.10), Vector3(0, 0, -0.22), Vector3(0.30, 0, -0.10),
			Vector3(0.65, 0, 0.10), Vector3(0.28, 0, 0.06), Vector3(0, 0, 0.22), Vector3(-0.28, 0, 0.06)]
	for tri in [[0, 1, 7], [1, 2, 7], [2, 6, 7], [2, 5, 6], [2, 3, 5], [3, 4, 5]]:
		for i in tri:
			st.set_uv(Vector2(pts[i].x / 1.3 + 0.5, pts[i].z / 0.44 + 0.5))
			st.add_vertex(pts[i])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = count
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in count:
		var s: Vector2 = shore[rng.randi_range(0, shore.size() - 1)]
		_birds.push_back({"c": Vector3(s.x + rng.randf_range(-30, 30), rng.randf_range(14.0, 38.0), s.y + rng.randf_range(-30, 30)),
				"r": rng.randf_range(14.0, 42.0), "w": rng.randf_range(0.18, 0.34) * (1.0 if rng.randf() < 0.5 else -1.0),
				"a": rng.randf() * TAU})
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
	multimesh = mm
	custom_aabb = AABB(Vector3(-1000, 0, -1000), Vector3(2000, 80, 2000))
	_process(0.0)


func _process(dt: float) -> void:
	if multimesh == null:
		return
	_t += dt
	for i in _birds.size():
		var bd: Dictionary = _birds[i]
		var ang: float = float(bd["a"]) + _t * float(bd["w"])
		var c: Vector3 = bd["c"]
		var r: float = bd["r"]
		var pos := c + Vector3(cos(ang) * r, sin(_t * 0.2 + i) * 2.0, sin(ang) * r)
		var fwd := Vector3(-sin(ang), 0, cos(ang)) * signf(bd["w"])
		var basis := Basis.looking_at(-fwd, Vector3.UP).rotated(fwd, -0.35 * signf(bd["w"]))  # banked into the turn
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
