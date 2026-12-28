extends RefCounted
## GENERATED models of the loose things that stand in front of buildings in the
## road photos: parasol, cafe table, chair, bench, urn with plant, A-board, bin,
## crate, bike rack, flagpole, post. Generic shapes made here in code (no asset
## files). Each mesh has two surfaces: 0 is white and takes the colour read from
## the photo, 1 has fixed colours (steel, stone, soil, leaves).
## Origin on the ground; +Z points away from the wall, X runs along it.

const STEEL := Color(0.30, 0.31, 0.33)
const DARK := Color(0.13, 0.13, 0.14)
const STONE := Color(0.60, 0.59, 0.56)
const LEAF := Color(0.16, 0.30, 0.10)


class Build:
	var st: Array = [SurfaceTool.new(), SurfaceTool.new()]

	func _init() -> void:
		for s in st:
			s.begin(Mesh.PRIMITIVE_TRIANGLES)

	## A flat polygon facing away from `inside`.
	func face(si: int, pts: Array, inside: Vector3, col: Color) -> void:
		var n: Vector3 = (pts[2] - pts[0]).cross(pts[1] - pts[0])
		var mid := Vector3.ZERO
		for p in pts:
			mid += p
		mid /= pts.size()
		var flip := n.dot(mid - inside) < 0.0
		n = (-n if flip else n).normalized()
		for i in range(1, pts.size() - 1):
			var tri := [pts[0], pts[i + 1], pts[i]] if flip else [pts[0], pts[i], pts[i + 1]]
			for p in tri:
				st[si].set_normal(n)
				st[si].set_color(col)
				st[si].add_vertex(p)

	func box(si: int, c: Vector3, size: Vector3, col: Color, yaw := 0.0) -> void:
		var h := size * 0.5
		var b := Basis(Vector3.UP, yaw)
		var p := []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					p.push_back(c + b * Vector3(h.x * sx, h.y * sy, h.z * sz))
		for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
			face(si, [p[f[0]], p[f[1]], p[f[2]], p[f[3]]], c, col)

	## A round part between two heights; r1 is the radius at the top.
	func cyl(si: int, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color, caps := true) -> void:
		var mid := base + Vector3(0, h * 0.5, 0)
		var lo := []
		var hi := []
		for i in seg:
			var a := TAU * i / seg
			lo.push_back(base + Vector3(cos(a) * r0, 0, sin(a) * r0))
			hi.push_back(base + Vector3(cos(a) * r1, h, sin(a) * r1))
		for i in seg:
			var j := (i + 1) % seg
			face(si, [lo[i], lo[j], hi[j], hi[i]], mid, col)
		if caps:
			face(si, hi, mid, col)
			face(si, lo, mid, col)

	func mesh() -> ArrayMesh:
		var m := ArrayMesh.new()
		for s in st:
			s.commit(m)
		return m


static func make(type: String) -> ArrayMesh:
	var b := Build.new()
	var white := Color(1, 1, 1)
	match type:
		"parasol":  # 2.5 m high, canopy radius 1.4 m
			b.cyl(1, Vector3.ZERO, 0.30, 0.28, 0.06, 12, DARK)
			b.cyl(1, Vector3(0, 0.06, 0), 0.06, 0.05, 0.25, 8, DARK)
			b.cyl(1, Vector3.ZERO, 0.022, 0.022, 2.55, 6, STEEL)
			var apex := Vector3(0, 2.5, 0)
			for i in 8:
				var a0 := TAU * i / 8.0
				var a1 := TAU * (i + 1) / 8.0
				var p0 := Vector3(cos(a0) * 1.4, 2.08, sin(a0) * 1.4)
				var p1 := Vector3(cos(a1) * 1.4, 2.08, sin(a1) * 1.4)
				var shade := white.darkened(0.08 * float(i % 2))
				b.face(0, [apex, p0, p1], Vector3(0, 1.5, 0), shade)
				b.face(0, [apex, p0, p1], Vector3(0, 4.0, 0), shade.darkened(0.25))
				var d0 := p0 - Vector3(0, 0.13, 0)
				var d1 := p1 - Vector3(0, 0.13, 0)
				b.face(0, [p0, p1, d1, d0], Vector3(0, 2.0, 0), shade.darkened(0.05))
				b.face(0, [p0, p1, d1, d0], (p0 + p1) * 0.75, shade.darkened(0.3))
				# rib
				var hub := Vector3(0, 1.95, 0)
				var side := Vector3(-sin(a0), 0, cos(a0)) * 0.012
				b.face(1, [hub + side, hub - side, p0 - side, p0 + side], Vector3(0, 3.0, 0), STEEL)
			b.cyl(1, Vector3(0, 2.5, 0), 0.03, 0.01, 0.10, 6, STEEL)
		"table":  # round, 0.8 m across
			b.cyl(0, Vector3(0, 0.71, 0), 0.40, 0.40, 0.03, 16, white)
			b.cyl(1, Vector3(0, 0.03, 0), 0.03, 0.03, 0.68, 8, STEEL)
			b.cyl(1, Vector3.ZERO, 0.24, 0.22, 0.03, 12, STEEL)
		"chair":  # faces +Z
			b.box(0, Vector3(0, 0.45, 0), Vector3(0.42, 0.035, 0.42), white)
			for sx in [-0.19, 0.19]:
				b.box(1, Vector3(sx, 0.22, 0.19), Vector3(0.028, 0.44, 0.028), STEEL)
				b.box(1, Vector3(sx, 0.44, -0.19), Vector3(0.028, 0.88, 0.028), STEEL)
			for y in [0.60, 0.72, 0.84]:
				b.box(0, Vector3(0, y, -0.19), Vector3(0.36, 0.07, 0.02), white)
		"bench":  # 1.6 m long, faces +Z
			for z in [-0.12, 0.0, 0.12]:
				b.box(0, Vector3(0, 0.44, z), Vector3(1.6, 0.03, 0.10), white)
			for y in [0.60, 0.76]:
				b.box(0, Vector3(0, y, -0.21), Vector3(1.6, 0.11, 0.03), white)
			for sx in [-0.65, 0.65]:
				b.box(1, Vector3(sx, 0.21, 0.0), Vector3(0.05, 0.42, 0.40), DARK)
				b.box(1, Vector3(sx, 0.62, -0.22), Vector3(0.05, 0.46, 0.04), DARK)
		"urn":  # stone pot 0.55 m high with a plant
			var prof := [[0.0, 0.20], [0.06, 0.24], [0.12, 0.16], [0.34, 0.33], [0.50, 0.36], [0.55, 0.33]]
			for i in prof.size() - 1:
				b.cyl(1, Vector3(0, prof[i][0], 0), prof[i][1], prof[i + 1][1], prof[i + 1][0] - prof[i][0], 12, STONE, false)
			b.cyl(1, Vector3(0, 0.50, 0), 0.31, 0.31, 0.01, 12, Color(0.18, 0.13, 0.09))
			b.cyl(1, Vector3(0, 0.50, 0), 0.30, 0.38, 0.16, 9, LEAF, false)
			b.cyl(1, Vector3(0, 0.66, 0), 0.38, 0.22, 0.16, 9, LEAF.lightened(0.12))
			for i in 9:
				var a := TAU * i / 9.0 + 0.3
				var r := 0.20 + 0.12 * float(i % 3) / 2.0
				b.cyl(0, Vector3(cos(a) * r, 0.80 + 0.02 * float(i % 2), sin(a) * r), 0.05, 0.03, 0.03, 6, white)
		"aboard":  # 1.0 m high, the faces look along Z
			for sz in [-1.0, 1.0]:
				var foot := Vector3(0, 0, 0.26 * sz)
				var top := Vector3(0, 1.0, 0.02 * sz)
				var p := [foot + Vector3(-0.3, 0, 0), foot + Vector3(0.3, 0, 0), top + Vector3(0.3, 0, 0), top + Vector3(-0.3, 0, 0)]
				b.face(1, p, Vector3(0, 0.5, 0), DARK)
				var inset := []
				for q: Vector3 in p:
					inset.push_back(q.lerp((p[0] + p[2]) * 0.5, 0.12) + Vector3(0, 0, 0.012 * sz))
				b.face(0, inset, Vector3(0, 0.5, 0), white)
				b.face(1, p, Vector3(0, 0.5, 2.0 * sz), DARK)
		"bin":  # round litter bin, 0.9 m
			b.cyl(0, Vector3(0, 0.04, 0), 0.24, 0.26, 0.72, 12, white)
			b.cyl(1, Vector3(0, 0.76, 0), 0.27, 0.27, 0.04, 12, DARK)
			b.cyl(1, Vector3(0, 0.80, 0), 0.26, 0.18, 0.10, 12, DARK)
			b.cyl(1, Vector3.ZERO, 0.05, 0.05, 0.04, 8, STEEL)
		"crate":  # 1 x 1 x 1 m box of boards; scaled to size
			for i in 5:
				b.box(0, Vector3(0, 0.1 + 0.2 * i, 0), Vector3(1.0, 0.18, 1.0), white.darkened(0.06 * float(i % 2)))
			b.box(1, Vector3(0, 0.5, 0), Vector3(0.96, 0.98, 0.96), DARK)
		"wheelie":  # household waste bin on wheels, 1.05 m
			b.box(0, Vector3(0, 0.52, 0), Vector3(0.5, 0.90, 0.58), white)
			b.box(0, Vector3(0, 1.0, 0.02), Vector3(0.54, 0.06, 0.64), white.darkened(0.15))
			for sx in [-0.22, 0.22]:
				b.cyl(1, Vector3(sx, 0.0, -0.26), 0.09, 0.09, 0.04, 8, DARK)
		"bikerack":  # four hoops along X
			for i in 4:
				var x := -0.9 + 0.6 * i
				b.box(1, Vector3(x, 0.40, -0.3), Vector3(0.04, 0.80, 0.04), STEEL)
				b.box(1, Vector3(x, 0.40, 0.3), Vector3(0.04, 0.80, 0.04), STEEL)
				b.box(1, Vector3(x, 0.80, 0.0), Vector3(0.04, 0.04, 0.64), STEEL)
		"flagpole":  # 7 m
			b.cyl(1, Vector3.ZERO, 0.055, 0.035, 7.0, 8, Color(0.93, 0.93, 0.91))
			b.cyl(1, Vector3(0, 7.0, 0), 0.05, 0.02, 0.08, 6, Color(0.8, 0.7, 0.3))
		"post":  # 1 m; scaled
			b.cyl(0, Vector3.ZERO, 0.05, 0.05, 1.0, 8, white)
		_:
			return null
	return b.mesh()
