extends SceneTree
## Headless smoke test of the running game: the player stands on the terrain
## and a car driven with full throttle moves forward and stays upright.
## Usage: godot --headless --path . -s tests/smoke_run.gd

var _frame := 0
var _main: Node
var _car: VehicleBody3D
var _start: Vector3
var _fwd: Vector3
var _fail := 0


func _initialize() -> void:
	_main = load("res://src/main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, msg: String) -> void:
	print(("ok    " if ok else "FAIL  ") + msg)
	if not ok:
		_fail += 1


func _physics_process(_dt: float) -> bool:
	_frame += 1
	if _frame == 120:
		var p: Vector3 = _main.player.global_position
		var g: float = _main.world.ground(p.x, p.z)
		_check(absf(p.y - 0.9 - g) < 0.25, "player stands on terrain (feet %.2f, ground %.2f)" % [p.y - 0.9, g])
		_car = _main.cars[0]
		var cg: float = _main.world.ground(_car.global_position.x, _car.global_position.z)
		_check(absf(_car.global_position.y - cg) < 0.9, "car rests on terrain (y %.2f, ground %.2f)" % [_car.global_position.y, cg])
		_start = _car.global_position
		_fwd = _car.global_transform.basis.z
		_car.external_input = Vector3(1.0, 0.0, 0.0)
	if _frame == 360:
		var moved := (_car.global_position - _start).dot(_fwd)
		_check(moved > 15.0, "car drove forward %.1f m in 4 s, %.0f km/h, gear %d" % [moved, _car.linear_velocity.length() * 3.6, _car.gear])
		_check(_car.global_transform.basis.y.y > 0.7, "car is upright")
		print("SMOKE %s" % ("PASSED" if _fail == 0 else "FAILED"))
		quit(_fail)
		return true
	return false
