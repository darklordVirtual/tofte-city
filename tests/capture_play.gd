extends SceneTree
## Screenshot of the player and a car as seen in play. Needs a window.
## Usage: godot --path . -s tests/capture_play.gd -- out_dir

var _main: Node
var _n := 0
var _out := "res://tests/out"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.size = Vector2i(1440, 900)
	_main = load("res://src/main.tscn").instantiate()
	root.add_child(_main)


func _process(_dt: float) -> bool:
	_n += 1
	if _n == 5:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var car: Node3D = _main.cars[0]
		_main.player.global_position = car.global_position + car.global_transform.basis.x * 2.6 + Vector3(0, 0.6, 0)
		_main.cam.yaw = car.rotation.y + 2.3
		_main.cam.pitch = -0.22
	if _n == 90:
		root.get_texture().get_image().save_png(_out + "/play_car_and_player.png")
		quit(0)
		return true
	return false
