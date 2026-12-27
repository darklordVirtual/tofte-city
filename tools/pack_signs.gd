extends SceneTree
## Packs the sign faces in data/cache/signs/ into assets/signs/atlas.png and
## writes assets/signs/atlas.json (see tools/fetch_signs.py).

const CELL := 256
const COLS := 8


func _initialize() -> void:
	var cache := ProjectSettings.globalize_path("res://data/cache/signs")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(cache + "/index.json"))
	var names := index.keys()
	names.sort()
	var rows := ceili(float(names.size()) / COLS)
	var atlas := Image.create(COLS * CELL, rows * CELL, false, Image.FORMAT_RGBA8)
	var out := {}
	for i in names.size():
		var im := Image.load_from_file("%s/%s.png" % [cache, names[i]])
		im.convert(Image.FORMAT_RGBA8)
		var w := im.get_width()
		var h := im.get_height()
		var k := minf(float(CELL - 4) / w, float(CELL - 4) / h)
		var nw := maxi(1, roundi(w * k))
		var nh := maxi(1, roundi(h * k))
		im.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
		var ox := (i % COLS) * CELL + (CELL - nw) / 2
		var oy := (i / COLS) * CELL + (CELL - nh) / 2
		atlas.blit_rect(im, Rect2i(0, 0, nw, nh), Vector2i(ox, oy))
		out[names[i]] = {
			"uv": [float(ox) / atlas.get_width(), float(oy) / atlas.get_height(),
					float(nw) / atlas.get_width(), float(nh) / atlas.get_height()],
			"aspect": snappedf(float(h) / w, 0.0001),
			"source": index[names[i]]["source"], "licence": index[names[i]]["licence"],
		}
	atlas.save_png("res://assets/signs/atlas.png")
	var f := FileAccess.open("res://assets/signs/atlas.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " ", true) + "\n")
	f.close()
	quit()
