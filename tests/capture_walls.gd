extends SceneTree
## Photo against game, wall by wall (docs/facade-review.md).
## For every wall in data/facades.json: an orthographic view square on the wall,
## framed exactly as the rectified road photo (wall start to end, photo base to
## photo top, plus MARGIN_TOP so the roof shows), next to that photo. The near
## plane sits NEAR_M in front of the wall, so trees and other houses do not hide it.
## Usage: tools/one_godot.sh --path . -s tests/capture_walls.gd -- [out dir] [only=b099,b196]
## Writes pairs_NN.png (3 rows x 2 pairs: photo | game) and prints which wall is where.

const MARGIN_TOP := 3.0
const MARGIN_SIDE := 1.0
const NEAR_M := 4.0
var CELL := Vector2i(480, 300)
var per := 6
var f6 := false

func _initialize() -> void:
	var out := "res://tests/out/walls"
	var only := []
	for a in OS.get_cmdline_user_args():
		if a == "f6":  # with the reference photos laid over the walls, as the F6 key does
			f6 = true
		elif a == "big":  # one pair per sheet, for reading details
			CELL = Vector2i(960, 600)
			per = 1
		elif a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(","))
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var m = load("res://src/main.tscn").instantiate()
	root.add_child(m)
	for i in 40:
		await process_frame
	if f6:
		var ev := InputEventKey.new()
		ev.keycode = KEY_F6
		ev.pressed = true
		Input.parse_input_event(ev)
		await process_frame
	var data = m.world.data
	var facades: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/facades.json"))["buildings"]
	var atlases := {}
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 200.0
	cam.current = true
	var hud = m.get("hud")
	if hud:
		hud.visible = false
	var cells := []
	var names := []
	var ids := facades.keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = {}
		for bb in data.buildings:
			if bb["id"] == id:
				b = bb
		var cen := Vector2.ZERO
		for p in b["footprint"]:
			cen += Vector2(p[0], p[1])
		cen /= (b["footprint"] as Array).size()
		var ground_c: float = data.ground(cen.x, cen.y)
		for ph in facades[id]:
			if not only.is_empty() and not (id in only) and not (("%s/%d" % [id, int(ph["edge"])]) in only):
				continue
			var pa := Vector2(ph["a"][0], ph["a"][1])
			var pb := Vector2(ph["b"][0], ph["b"][1])
			var dir := (pb - pa).normalized()
			var nrm := Vector2(dir.y, -dir.x)
			if nrm.dot((pa + pb) * 0.5 - cen) < 0.0:
				nrm = -nrm
			var y0: float = ground_c + float(ph["y0"])
			var y1: float = ground_c + float(ph["y1"])
			var w_m := pa.distance_to(pb) + 2.0 * MARGIN_SIDE
			var h_m := (y1 - y0) + MARGIN_TOP
			var mid := (pa + pb) * 0.5 + nrm * NEAR_M
			cam.position = Vector3(mid.x, (y0 + y1 + MARGIN_TOP) * 0.5, mid.y)
			cam.look_at(cam.position - Vector3(nrm.x, 0, nrm.y))
			var vp := root.get_viewport().get_visible_rect().size
			if w_m / h_m > vp.x / vp.y:
				cam.keep_aspect = Camera3D.KEEP_WIDTH
				cam.size = w_m
			else:
				cam.keep_aspect = Camera3D.KEEP_HEIGHT
				cam.size = h_m
			for i in 6:
				await process_frame
			var im := root.get_viewport().get_texture().get_image()
			var ppm := float(im.get_width()) / w_m if cam.keep_aspect == Camera3D.KEEP_WIDTH else float(im.get_height()) / h_m
			var rw := int(w_m * ppm)
			var rh := int(h_m * ppm)
			var game := im.get_region(Rect2i((im.get_width() - rw) / 2, (im.get_height() - rh) / 2, rw, rh))
			# the photo, from the atlas; mirrored if the wall runs right to left seen from outside
			var ak := int(ph["atlas"])
			if not atlases.has(ak):
				atlases[ak] = Image.load_from_file(ProjectSettings.globalize_path("res://assets/facades/atlas_%d.jpg" % ak))
			var at: Image = atlases[ak]
			var rc: Array = ph["rect"]
			var photo := at.get_region(Rect2i(int(float(rc[0]) * at.get_width()), int(float(rc[1]) * at.get_height()),
					maxi(2, int(float(rc[2]) * at.get_width())), maxi(2, int(float(rc[3]) * at.get_height()))))
			var right := Vector2(-nrm.y, nrm.x)  # camera right, looking along -nrm
			var cr := cam.global_transform.basis.x
			if dir.dot(Vector2(cr.x, cr.z)) < 0.0:
				photo.flip_x()
			# pad the photo with the same margins so the two line up
			var full := Image.create(rw, rh, false, Image.FORMAT_RGB8)
			full.fill(Color(0.25, 0.25, 0.25))
			photo.convert(Image.FORMAT_RGB8)
			photo.resize(int((w_m - 2.0 * MARGIN_SIDE) * ppm), int((y1 - y0) * ppm))
			full.blit_rect(photo, Rect2i(Vector2i.ZERO, photo.get_size()), Vector2i(int(MARGIN_SIDE * ppm), int(MARGIN_TOP * ppm)))
			game.convert(Image.FORMAT_RGB8)
			cells.push_back([full, game])
			names.push_back("%s/%d" % [id, int(ph["edge"])])
	for s in range(0, cells.size(), per):
		var sheet := Image.create(CELL.x * (4 if per > 1 else 2), CELL.y * (3 if per > 1 else 1), false, Image.FORMAT_RGB8)
		sheet.fill(Color(0.08, 0.08, 0.08))
		var line := []
		for k in range(s, mini(s + per, cells.size())):
			var r := (k - s) / 2
			var c := (k - s) % 2
			for j in 2:
				var im2: Image = cells[k][j]
				var sc := minf(float(CELL.x - 6) / im2.get_width(), float(CELL.y - 6) / im2.get_height())
				im2.resize(maxi(2, int(im2.get_width() * sc)), maxi(2, int(im2.get_height() * sc)), Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(im2, Rect2i(Vector2i.ZERO, im2.get_size()), Vector2i((c * 2 + j) * CELL.x + 3, r * CELL.y + 3))
			line.push_back(names[k])
		var fname := "pairs_%02d" % (s / per) if per > 1 else "big_" + String(names[s]).replace("/", "_")
		sheet.save_png(ProjectSettings.globalize_path("%s/%s.png" % [out, fname]))
		print("pairs_%02d: %s" % [s / per, " | ".join(line)])
	quit()
