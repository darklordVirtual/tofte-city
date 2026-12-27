extends Node3D
## Real meshes for the few trees nearest the camera.
##
## Every tree is a baked impostor card (tree_mesh.gd). For the nearest ones
## the impostor is switched off (a flag in its MultiMesh custom data) and a
## simplified mesh of the same scan (assets/trees/<id>/near.glb, written by
## tools/export_near_trees.py) is put in its place, so trees have real depth
## at walking distance without paying for it across the whole map.

const RANGE_IN := 24.0
const RANGE_OUT := 28.0
const MAX_PER_SPECIES := 7
const CELL := 16.0
const PERIOD := 0.2

var _species := {}
var _wait := 0.0


## True if the species has a near mesh.
func add_species(id: String, height_m: float) -> bool:
	var path := "res://assets/trees/%s/near.glb" % id
	if not ResourceLoader.exists(path):
		return false
	var scene: PackedScene = load(path)
	var probe := scene.instantiate()
	_prepare(probe)
	probe.free()
	_species[id] = {"scene": scene, "unit": 1.0 / height_m, "trees": [], "grid": {}, "pool": [], "active": {}}
	return true


func add_tree(id: String, xf: Transform3D, mm: MultiMesh, index: int) -> void:
	var s: Dictionary = _species[id]
	var k := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
	if not s["grid"].has(k):
		s["grid"][k] = []
	s["grid"][k].push_back((s["trees"] as Array).size())
	s["trees"].push_back([xf.scaled_local(Vector3.ONE * float(s["unit"])), mm, index])


## Foliage is cut out by the texture's alpha, seen from both sides, and lets
## light through. The materials are shared by every copy of the mesh.
func _prepare(n: Node) -> void:
	if n is MeshInstance3D:
		var mesh: Mesh = n.mesh
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or _is_foliage(m.resource_name):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.35
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.backlight_enabled = true
				m.backlight = Color(0.50, 0.60, 0.22)
				m.roughness = 0.85
				m.albedo_color = Color(2.1, 2.25, 1.7)   # the scans' needles are dark; match the impostor
			else:
				m.albedo_color = Color(1.5, 1.42, 1.35)  # bark
	for c in n.get_children():
		_prepare(c)


static func _is_foliage(name: String) -> bool:
	for w in ["twig", "leaf", "leaves", "needle"]:
		if w in name.to_lower():
			return true
	return false


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = PERIOD
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var ck := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	var reach := ceili(RANGE_OUT / CELL)
	for id in _species:
		var s: Dictionary = _species[id]
		var trees: Array = s["trees"]
		var active: Dictionary = s["active"]
		var near := []
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				for ti: int in s["grid"].get(ck + Vector2i(dx, dz), []):
					var d: float = (trees[ti][0] as Transform3D).origin.distance_to(at)
					if d < RANGE_IN or (d < RANGE_OUT and active.has(ti)):
						near.push_back([d, ti])
		near.sort()
		var want := {}
		for e in near.slice(0, MAX_PER_SPECIES):
			want[e[1]] = true
		for ti: int in active.keys():
			if not want.has(ti):
				var node: Node3D = active[ti]
				node.visible = false
				s["pool"].push_back(node)
				active.erase(ti)
				(trees[ti][1] as MultiMesh).set_instance_custom_data(trees[ti][2], Color(0, 0, 0, 0))
		for ti: int in want:
			if active.has(ti):
				continue
			var node: Node3D
			if (s["pool"] as Array).is_empty():
				node = (s["scene"] as PackedScene).instantiate()
				add_child(node)
			else:
				node = s["pool"].pop_back()
			node.global_transform = trees[ti][0]
			node.visible = true
			active[ti] = node
			(trees[ti][1] as MultiMesh).set_instance_custom_data(trees[ti][2], Color(1, 0, 0, 0))
