extends RefCounted
## GENERATED tree meshes, 1 unit tall, scaled per instance to the measured
## canopy height. Stand-ins until scanned trees are chosen (asset survey).

static func _rnd(i: int, salt: int) -> float:
	var h := (i * 374761393 + salt * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


static func _trunk(st: SurfaceTool, r0: float, r1: float, y1: float, col: Color, sides := 7) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p := [Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a1) * r0, 0, sin(a1) * r0),
				Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
		var n0 := Vector3(cos(a0), 0.1, sin(a0)).normalized()
		var n1 := Vector3(cos(a1), 0.1, sin(a1)).normalized()
		for k in [[0, 3, 2, n0, n0, n1], [0, 2, 1, n0, n1, n1]]:
			for j in 3:
				st.set_color(col)
				st.set_normal(k[3 + j])
				st.add_vertex(p[k[j]])


## A lumpy ellipsoid. Normals point away from the crown centre so the whole
## crown shades as one soft volume, darker underneath and inside.
static func _blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, seed_: int, crown_c: Vector3) -> void:
	var seg := 8
	var rings := 5
	var pts := []
	for j in rings + 1:
		var row := []
		var v := PI * j / rings
		for i in seg:
			var u := TAU * i / seg
			var dir := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			var k := 0.90 + 0.20 * _rnd(seed_ * 131 + j * 17 + i, 3)
			if j == 0 or j == rings:
				k = 0.9
			row.push_back(c + dir * r * k)
		pts.push_back(row)
	for j in rings:
		for i in seg:
			var i1 := (i + 1) % seg
			var q := [pts[j][i], pts[j][i1], pts[j + 1][i1], pts[j + 1][i]]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				for k in tri:
					var p: Vector3 = q[k]
					var shade := clampf(0.50 + 0.55 * ((p.y - (c.y - r.y)) / (2.0 * r.y)), 0.35, 1.05)
					shade *= 0.90 + 0.20 * _rnd(int(p.x * 977.0) + int(p.y * 613.0) * 31 + int(p.z * 389.0) * 17 + seed_, 9)
					st.set_color(Color(col.r * shade, col.g * shade, col.b * shade))
					st.set_normal((p - crown_c).normalized())
					st.add_vertex(p)


static func broadleaf(variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.035, 0.018, 0.50, Color(0.36, 0.31, 0.26))
	var green := Color(0.22, 0.38, 0.13).lerp(Color(0.30, 0.44, 0.14), _rnd(variant, 1))
	var cc := Vector3(0, 0.66, 0)
	_blob(st, Vector3(0, 0.70, 0), Vector3(0.27, 0.30, 0.27), green, variant * 10 + 1, cc)
	for i in 5:
		var a := TAU * i / 5.0 + _rnd(variant, i + 20) * 1.2
		var rad := 0.16 + 0.07 * _rnd(variant, i + 30)
		var y := 0.52 + 0.22 * _rnd(variant, i + 40)
		var sz := 0.15 + 0.07 * _rnd(variant, i + 50)
		_blob(st, Vector3(cos(a) * rad, y, sin(a) * rad), Vector3(sz, sz * 0.9, sz), green.darkened(0.06 * i), variant * 10 + 2 + i, cc)
	return st.commit()


## Scots pine: tall bare reddish trunk, flat irregular crown high up.
static func pine(variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, 0.028, 0.014, 0.82, Color(0.42, 0.26, 0.17))
	var green := Color(0.13, 0.25, 0.14).lerp(Color(0.17, 0.29, 0.15), _rnd(variant, 1))
	var cc := Vector3(0, 0.74, 0)
	_blob(st, Vector3(0, 0.86, 0), Vector3(0.17, 0.13, 0.17), green, variant * 10 + 1, cc)
	for i in 4:
		var a := TAU * i / 4.0 + _rnd(variant, i + 20) * 1.5
		var rad := 0.11 + 0.07 * _rnd(variant, i + 30)
		var y := 0.62 + 0.20 * _rnd(variant, i + 40)
		var sz := 0.10 + 0.05 * _rnd(variant, i + 50)
		_blob(st, Vector3(cos(a) * rad, y, sin(a) * rad), Vector3(sz * 1.3, sz * 0.7, sz * 1.3), green.darkened(0.05 * i), variant * 10 + 2 + i, cc)
	return st.commit()
