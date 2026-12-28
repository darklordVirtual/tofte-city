extends CanvasLayer
## Minimal Norwegian HUD for the blockout: street name, speed, help.

var _street: Label
var _speed: Label
var _hint: Label
var _help: Label
var _last_street := ""


func _ready() -> void:
	_street = _label(Vector2(24, -70), 30, Control.PRESET_BOTTOM_LEFT)
	_speed = _label(Vector2(-220, -70), 30, Control.PRESET_BOTTOM_RIGHT)
	_hint = _label(Vector2(-140, -140), 22, Control.PRESET_CENTER_BOTTOM)
	_help = _label(Vector2(24, 20), 16, Control.PRESET_TOP_LEFT)
	_help.text = "WASD: gå / kjør   Mus: se   Shift: løp   Mellomrom: hopp / håndbrekk\nF: inn / ut av bil   R: sett bilen på veien   Tab: flykamera   Esc: slipp musen"


func _label(offset: Vector2, size: int, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.position = offset
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


func update_hud(street: String, kmh: float, driving: bool, flying: bool, near_car: bool, pos: Vector3) -> void:
	if street != "":
		_last_street = street
	_street.text = _last_street
	_speed.text = ("%d km/t" % roundi(kmh)) if driving else ""
	if flying:
		_hint.text = "Flykamera  x %d  z %d  y %d" % [roundi(pos.x), roundi(pos.z), roundi(pos.y)]
	elif near_car:
		_hint.text = "Trykk F for å sette deg inn"
	else:
		_hint.text = ""
