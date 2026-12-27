extends RefCounted
## Writes and reads the built world in world/ (SDD 6.3). One file per layer,
## Godot's binary variant encoding. Same inputs give byte-identical files.

const TofteData := preload("res://src/world/tofte_data.gd")
const WorldBuilder := preload("res://src/world/world_builder.gd")
const LAYERS := ["terrain", "buildings", "roads", "structures", "gardens", "street", "trees", "graph"]


static func build_to(dir: String) -> Dictionary:
	var data := TofteData.new()
	if not data.load_all():
		return {}
	var world: Dictionary = WorldBuilder.new().build(data)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for layer in LAYERS:
		var f := FileAccess.open("%s/%s.bin" % [dir, layer], FileAccess.WRITE)
		f.store_buffer(var_to_bytes(world[layer]))
		f.close()
	return world


static func exists(dir: String) -> bool:
	for layer in LAYERS:
		if not FileAccess.file_exists("%s/%s.bin" % [dir, layer]):
			return false
	return true


static func load_from(dir: String) -> Dictionary:
	var world := {}
	for layer in LAYERS:
		world[layer] = bytes_to_var(FileAccess.get_file_as_bytes("%s/%s.bin" % [dir, layer]))
	return world


## SHA-256 over the layer files in a fixed order (R-QA-02).
static func hash_of(dir: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for layer in LAYERS:
		ctx.update(layer.to_utf8_buffer())
		ctx.update(FileAccess.get_file_as_bytes("%s/%s.bin" % [dir, layer]))
	return ctx.finish().hex_encode()
