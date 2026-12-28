extends RefCounted
## Pedestrians as plain data: each walks along a line of the walk network,
## changes line where lines meet, waits for cars before stepping into a road,
## and now and then stands for a while at a bus stop or shop. GENERATED
## behaviour on real lines. Deterministic for a seed.

var walk
var rng := RandomNumberGenerator.new()
var agents := []   # {id, line, d, dir, pace, speed, pos, heading, lift, pause, wait, look, side}
var _next_id := 0


func setup(walk_, seed_: int) -> void:
	walk = walk_
	rng.seed = seed_
	agents.clear()
	_next_id = 0


func spawn(focus: Vector2, min_d: float, max_d: float) -> bool:
	if walk.lines.is_empty():
		return false
	for _try in 30:
		var j := rng.randi_range(0, walk.lines.size() - 1)
		var d := rng.randf() * float(walk.lines[j]["len"])
		var at: Array = walk.point_at(j, d)
		var dd := (at[0] as Vector2).distance_to(focus)
		if dd < min_d or dd > max_d:
			continue
		var ok := true
		for a in agents:
			if (a["pos"] as Vector2).distance_to(at[0]) < 6.0:
				ok = false
		if not ok:
			continue
		_next_id += 1
		var dir := 1 if rng.randf() < 0.5 else -1
		agents.push_back({"id": _next_id, "line": j, "d": d, "dir": dir, "pace": rng.randf_range(1.15, 1.65),
				"speed": 0.0, "pos": at[0], "heading": (at[1] as Vector2) * dir, "lift": walk.lines[j]["lift"],
				"pause": 0.0, "wait": 0.0, "look": rng.randi(), "side": 0.0, "idle_cool": rng.randf_range(0.0, 30.0)})
		return true
	return false


## `cars` are [position, heading, speed] of moving vehicles; `player` is a position or null.
func step(dt: float, cars: Array = [], player = null) -> void:
	for a in agents:
		_step_agent(a, dt, cars, player)


func _step_agent(a: Dictionary, dt: float, cars: Array, player) -> void:
	var li: Dictionary = walk.lines[a["line"]]
	a["idle_cool"] = maxf(0.0, float(a["idle_cool"]) - dt)
	var want: float = a["pace"]
	if float(a["pause"]) > 0.0:
		a["pause"] = float(a["pause"]) - dt
		want = 0.0
	else:
		# stand a while at a stop or a shop
		if float(a["idle_cool"]) <= 0.0:
			for sp in walk.idle_spots:
				if sp.distance_to(a["pos"]) < 7.0 and rng.randf() < 0.5:
					a["pause"] = rng.randf_range(8.0, 24.0)
					break
			a["idle_cool"] = rng.randf_range(25.0, 60.0)
		# a road ahead: let cars pass first
		for cd in li["crossings"]:
			var ahead := (float(cd) - float(a["d"])) * float(a["dir"])
			if ahead > 2.6 and ahead < 4.4 and float(a["wait"]) < 6.0:
				var cross_at: Vector2 = walk.point_at(a["line"], cd)[0]
				for c in cars:
					var rel: Vector2 = cross_at - (c[0] as Vector2)
					if float(c[2]) > 2.0 and rel.length() < 16.0 and rel.normalized().dot(c[1]) > 0.5:
						want = 0.0
						a["wait"] = float(a["wait"]) + dt
						break
		# someone standing or walking just ahead: step aside rather than through
		var side := 0.0
		for o in agents:
			if o["id"] == a["id"]:
				continue
			var rel: Vector2 = (o["pos"] as Vector2) - (a["pos"] as Vector2)
			if rel.length() < 1.6 and rel.dot(a["heading"]) > 0.0:
				side = 0.55
		if player != null:
			var relp: Vector2 = (player as Vector2) - (a["pos"] as Vector2)
			if relp.length() < 1.3 and relp.dot(a["heading"]) > 0.0:
				want = 0.0
		a["side"] = lerpf(a["side"], side, 3.0 * dt)
	a["speed"] = move_toward(a["speed"], want, 2.5 * dt)
	var d: float = float(a["d"]) + float(a["speed"]) * dt * float(a["dir"])
	# change line where another one starts or ends beside this one
	for br in li["branches"]:
		var passed: bool = (float(br[0]) - float(a["d"])) * (float(br[0]) - d) <= 0.0 and d != float(a["d"])
		if passed and rng.randf() < 0.28:
			_switch(a, br[1], br[2])
			return
	if d <= 0.0 or d >= float(li["len"]):
		var opts: Array = li["ends"][0 if d <= 0.0 else 1]
		if not opts.is_empty() and rng.randf() < 0.8:
			var o: Array = opts[rng.randi_range(0, opts.size() - 1)]
			_switch(a, o[0], o[1])
			return
		a["dir"] = -int(a["dir"])
		d = clampf(d, 0.0, li["len"])
	a["d"] = d
	var at: Array = walk.point_at(a["line"], d)
	var dirv: Vector2 = (at[1] as Vector2) * float(a["dir"])
	a["heading"] = (a["heading"] as Vector2).slerp(dirv, minf(1.0, 5.0 * dt)).normalized() if (a["heading"] as Vector2).dot(dirv) > -0.98 else dirv
	var target: Vector2 = (at[0] as Vector2) + Vector2(-dirv.y, dirv.x) * float(a["side"])
	a["pos"] = (a["pos"] as Vector2).move_toward(target, maxf(float(a["speed"]), 0.6) * dt * 1.5)
	if float(a["speed"]) > 0.3:
		a["wait"] = maxf(0.0, float(a["wait"]) - dt * 0.2)


func _switch(a: Dictionary, line: int, d: float) -> void:
	var nl: Dictionary = walk.lines[line]
	a["line"] = line
	a["d"] = clampf(d, 0.0, nl["len"])
	a["lift"] = nl["lift"]
	if a["d"] <= 0.01:
		a["dir"] = 1
	elif a["d"] >= float(nl["len"]) - 0.01:
		a["dir"] = -1
	else:
		a["dir"] = 1 if rng.randf() < 0.5 else -1
	a["wait"] = 0.0
