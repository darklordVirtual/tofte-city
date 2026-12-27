extends SceneTree
## Test runner. Finds tests/test_*.gd, runs every method named test_*.
## A test reports failures through the checker it is given.
## Usage: godot --headless --path . -s tests/run_tests.gd

class Checker:
	var failures: Array[String] = []
	var notes: Array[String] = []

	func ok(cond: bool, msg: String) -> void:
		if not cond:
			failures.push_back(msg)

	func eq(a, b, msg: String) -> void:
		if a != b:
			failures.push_back("%s: got %s, expected %s" % [msg, str(a), str(b)])

	func note(msg: String) -> void:
		notes.push_back(msg)


func _initialize() -> void:
	var failed := 0
	var total := 0
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		var inst = load("res://tests/" + f).new()
		for m in inst.get_method_list():
			var mname: String = m["name"]
			if not mname.begins_with("test_"):
				continue
			var c := Checker.new()
			inst.call(mname, c)
			total += 1
			print("%s %s %s" % ["ok   " if c.failures.is_empty() else "FAIL ", f.get_basename(), mname])
			for n in c.notes:
				print("       note: " + n)
			for msg in c.failures.slice(0, 8):
				print("       " + msg)
			if c.failures.size() > 8:
				print("       ... and %d more" % (c.failures.size() - 8))
			if not c.failures.is_empty():
				failed += 1
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)
