extends SceneTree
## Golden screenshots (R-REND-05). Needs a real window, not --headless.
## Usage: godot --path . -s tests/capture_poses.gd -- out_dir

var _main: Node
var _cam: Camera3D
var _poses: Array
var _i := -1
var _wait := 0
var _out := "res://tests/out"
var _settle := 30


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/poses.json"))
	_poses = doc["poses"]
	root.size = Vector2i(doc["capture"]["width"], doc["capture"]["height"])
	_main = load("res://src/main.tscn").instantiate()
	root.add_child(_main)
	_cam = Camera3D.new()
	_cam.near = 0.2
	_cam.far = 4000.0
	root.add_child(_cam)


func _process(_dt: float) -> bool:
	if _i == -1:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_main.hud.visible = false
		_next()
		return false
	_wait += 1
	if _wait < _settle:
		return false
	var p: Dictionary = _poses[_i]
	var img := root.get_texture().get_image()
	img.save_png("%s/pose_%02d_%s.png" % [_out, p["id"], p["name"]])
	if _i == _poses.size() - 1:
		quit(0)
		return true
	_next()
	return false


func _next() -> void:
	_i += 1
	_wait = 0
	var p: Dictionary = _poses[_i]
	var y: float = p["y"] if p.has("y") else _main.world.ground(p["x"], p["z"]) + float(p["y_above_ground"])
	_cam.global_position = Vector3(p["x"], y, p["z"])
	_cam.rotation = Vector3(deg_to_rad(p["pitch_deg"]), -deg_to_rad(p["yaw_deg"]), 0)
	_cam.fov = p.get("fov_deg", 60.0)
	_cam.make_current()
