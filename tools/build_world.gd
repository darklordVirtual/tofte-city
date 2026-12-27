extends SceneTree
## Offline world build (SDD 6.3).
## Usage: godot --headless --path . -s tools/build_world.gd [-- out_dir]

const WorldStore := preload("res://src/world/world_store.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "res://world"
	var t0 := Time.get_ticks_msec()
	var world := WorldStore.build_to(dir)
	if world.is_empty():
		quit(1)
		return
	print("built %s in %d ms, sha256 %s" % [dir, Time.get_ticks_msec() - t0, WorldStore.hash_of(dir)])
	quit(0)
