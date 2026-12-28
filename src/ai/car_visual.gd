extends RefCounted
## A car model as scenery (traffic, parked cars): no physics body of its own.
## Uses the same models and paint as the drivable car (src/vehicles/car.gd).

const Car := preload("res://src/vehicles/car.gd")

## GENERATED colours, roughly what stands in a Norwegian car park: mostly
## white, grey, black and silver, a few blue and red.
const COLOURS := [
	Color(0.86, 0.86, 0.84), Color(0.86, 0.86, 0.84), Color(0.10, 0.10, 0.11), Color(0.10, 0.10, 0.11),
	Color(0.42, 0.44, 0.46), Color(0.42, 0.44, 0.46), Color(0.62, 0.64, 0.66), Color(0.20, 0.22, 0.25),
	Color(0.12, 0.20, 0.38), Color(0.50, 0.08, 0.08), Color(0.30, 0.36, 0.42), Color(0.55, 0.50, 0.42),
]

static var _paints := {}
static var _shared := {}


## Everyday models; the sports car only if nothing else exists.
static func everyday_models() -> Array:
	var all: Array = Car.available_models()
	var out := all.filter(func(n): return n != "concept")
	return out if not out.is_empty() else all


static func colour_for(seed_: int) -> Color:
	return COLOURS[absi(seed_) % COLOURS.size()]


static func _mat(key: String, make: Callable) -> StandardMaterial3D:
	if not _shared.has(key):
		_shared[key] = make.call()
	return _shared[key]


## Returns {root, wheels: {fl, fr, rl, rr}, radius, size, rear_lamps: [MeshInstance3D, surface]}.
static func build(model: String, colour: Color, see_to_m: float) -> Dictionary:
	var spec: Dictionary = Car._load_model(model)
	var out := {"root": Node3D.new(), "wheels": {}, "radius": 0.32, "size": Vector3(1.8, 1.45, 4.4), "wheel_basis": {}}
	if spec.is_empty():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.75, 1.2, 4.3)
		mi.mesh = bm
		mi.position.y = 0.8
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		mi.material_override = m
		(out["root"] as Node3D).add_child(mi)
		return out
	var info: Dictionary = spec["info"]
	out["radius"] = float(info["radius"])
	out["size"] = Vector3(info["size"][0], info["size"][1], info["size"][2])
	var scene: Node3D = (spec["scene"] as PackedScene).instantiate()
	(out["root"] as Node3D).add_child(scene)
	var ckey := colour.to_html()
	var paint := _mat("paint" + ckey, func():
		var p := StandardMaterial3D.new()
		p.albedo_color = colour
		p.metallic = 0.55
		p.roughness = 0.28
		p.clearcoat_enabled = true
		p.clearcoat = 1.0
		p.clearcoat_roughness = 0.08
		return p)
	var second := _mat("second", func():
		var p := StandardMaterial3D.new()
		p.albedo_color = Color(0.06, 0.06, 0.065)
		p.metallic = 0.4
		p.roughness = 0.35
		return p)
	var glass := _mat("glass", func():
		var p := StandardMaterial3D.new()
		p.albedo_color = Color(0.03, 0.04, 0.05)
		p.metallic = 0.9
		p.roughness = 0.05
		return p)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = see_to_m
		mi.visibility_range_end_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			var n := m.resource_name if m else ""
			if n == "paint" or n.begins_with("Paint 1"):
				mi.set_surface_override_material(i, paint)
			elif n.begins_with("Paint 2"):
				mi.set_surface_override_material(i, second)
			elif n == "glass" or n == "Glass":
				mi.set_surface_override_material(i, glass)
			elif n == "lamp_rear" or n == "Brakelight":
				out["rear_lamps"] = [mi, i, m]
	for k in ["fl", "fr", "rl", "rr"]:
		var wn := scene.find_child("wheel_" + k, true, false) as Node3D
		if wn:
			out["wheels"][k] = wn
			out["wheel_basis"][k] = wn.transform.basis
	return out


## A static or moving box the player and the player's car collide with.
static func collider(size: Vector3, moving: bool) -> PhysicsBody3D:
	var body: PhysicsBody3D = AnimatableBody3D.new() if moving else StaticBody3D.new()
	if moving:
		(body as AnimatableBody3D).sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(minf(size.x, 2.0) * 0.94, size.y * 0.8, size.z * 0.97)
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	return body
