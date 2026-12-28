extends RefCounted
## Loader for data/tofte.json and the 2 m height grid (SDD Appendix A).
## Coordinates: x east, z south, y up, metres. North is -Z.

const DATA_PATH := "res://data/tofte.json"
const HEIGHT_PATH := "res://data/height_2m.bin"
const NVDB_PATH := "res://data/nvdb.json"  # roadside objects, tools/fetch_nvdb.py

var json: Dictionary
var buildings: Array
var roads: Array
var areas: Array
var pois: Array
var bounds: Dictionary
var overrides := {}  # per-building corrections, data/overrides.json (tools/facade_colours.py)
var facade_elements := {}  # "building id/edge" -> annotated wall, data/facade_elements.json
var facades := {}  # building id -> photographed walls, data/facades.json (tools/bake_facades.py)
var low_vegetation: Array = []  # bushes and hedges [x, z, height], tools/low_vegetation.py
var nvdb := {}  # empty if data/nvdb.json is missing: the world then has no roadside objects

var h_cols := 0
var h_rows := 0
var h_x0 := 0.0
var h_z0 := 0.0
var h_step := 2.0
var heights := PackedFloat32Array()


func load_all() -> bool:
	var text := FileAccess.get_file_as_string(DATA_PATH)
	if text.is_empty():
		push_error("Missing %s. Run tools/rebuild_dataset.py." % DATA_PATH)
		return false
	json = JSON.parse_string(text)
	buildings = json["buildings"]
	roads = json["roads"]
	areas = json["areas"]
	pois = json["pois"]
	bounds = json["meta"]["play_bounds"]
	var ov_text := FileAccess.get_file_as_string("res://data/overrides.json")
	if not ov_text.is_empty():
		overrides = JSON.parse_string(ov_text)["buildings"]
	var fe_text := FileAccess.get_file_as_string("res://data/facade_elements.json")
	if not fe_text.is_empty():
		facade_elements = JSON.parse_string(fe_text)["walls"]
	var fa_text := FileAccess.get_file_as_string("res://data/facades.json")
	if not fa_text.is_empty():
		facades = JSON.parse_string(fa_text)["buildings"]
	var lv_text := FileAccess.get_file_as_string("res://data/low_vegetation.json")
	if not lv_text.is_empty():
		low_vegetation = JSON.parse_string(lv_text)["points"]
	var nv_text := FileAccess.get_file_as_string(NVDB_PATH)
	if not nv_text.is_empty():
		nvdb = JSON.parse_string(nv_text)
	var f := FileAccess.open(HEIGHT_PATH, FileAccess.READ)
	if f == null:
		push_error("Missing %s" % HEIGHT_PATH)
		return false
	if f.get_buffer(4).get_string_from_ascii() != "TH2M":
		push_error("Bad height grid header")
		return false
	h_cols = f.get_32()
	h_rows = f.get_32()
	h_x0 = f.get_float()
	h_z0 = f.get_float()
	h_step = f.get_float()
	heights = f.get_buffer(h_cols * h_rows * 4).to_float32_array()
	return heights.size() == h_cols * h_rows


## Terrain height at (x, z). Interpolates inside the same two triangles per cell
## that the terrain mesh uses, so objects placed with it sit on the visible surface.
func ground(x: float, z: float) -> float:
	var fx := clampf((x - h_x0) / h_step, 0.0, h_cols - 1.001)
	var fz := clampf((z - h_z0) / h_step, 0.0, h_rows - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * h_cols + ix
	var h00 := heights[i]
	var h10 := heights[i + 1]
	var h01 := heights[i + h_cols]
	var h11 := heights[i + h_cols + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


## Limits checked case by case in tests/test_bounds.gd (data/bounds_families.json).
func inside_play(x: float, z: float) -> bool:
	return x >= float(bounds["x0"]) and x <= float(bounds["x1"]) and z >= float(bounds["z0"]) and z <= float(bounds["z1"])


func has_sample(col: int, row: int) -> bool:
	return col >= 0 and col <= h_cols - 1 and row >= 0 and row <= h_rows - 1


func landcover(x: float, z: float) -> String:
	var t: Dictionary = json["terrain"]
	var c := clampi(roundi((x - float(t["x0"])) / float(t["step_m"])), 0, int(t["cols"]) - 1)
	var r := clampi(roundi((z - float(t["z0"])) / float(t["step_m"])), 0, int(t["rows"]) - 1)
	return (t["landcover"][r] as String)[c]
