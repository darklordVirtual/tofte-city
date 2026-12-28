extends RefCounted
## Traffic as plain data: cars follow the right-hand lane of the traffic
## network with a look-ahead point, keep the speed limit, slow for bends,
## follow the car in front, give way, and stop for people and the player.
## No scene nodes, so it runs headless and is deterministic for a seed.
## All behaviour here is GENERATED; the roads, limits and signs are real.

const ACCEL := 1.7
const BRAKE := 3.2
const HARD_BRAKE := 7.5
const CAR_LEN := 4.6
const TURN_RATE := 1.9          # rad/s
const LOCK_REACH_M := 13.0
const LOCK_TIMEOUT_S := 7.0
const STUCK_CREEP_S := 12.0     # after this long at rest, creep past other cars
const STUCK_RESPAWN_S := 45.0

var net
var data
var rng := RandomNumberGenerator.new()
var agents := []            # dictionaries, see _new_agent
var node_lock := {}         # node -> agent id
var worst_stuck_s := 0.0    # longest time any car stood still without a person or the player in front
var respawns := 0
var _next_id := 0


func setup(net_, data_, seed_: int) -> void:
	net = net_
	data = data_
	rng.seed = seed_
	agents.clear()
	node_lock.clear()
	_next_id = 0


func _new_agent(ei: int, dir: int, s: float) -> Dictionary:
	var p: Vector2 = net.lane_point(ei, dir, s)
	var d: Vector2 = net.ends(ei, dir)[2]
	_next_id += 1
	return {"id": _next_id, "edge": ei, "dir": dir, "s": s, "pos": p, "heading": d, "speed": 0.0,
			"next": _pick_next(ei, dir), "lock": -1, "lock_wait": 0.0, "still": 0.0, "blocked_by_person": false,
			"model": rng.randi(), "braking": false, "steer": 0.0}


func _pick_next(ei: int, dir: int) -> Array:
	var node: int = net.end_node(ei, dir)
	var opts := []
	for o in net.out_edges[node]:
		if o[0] != ei:
			opts.push_back(o)
	if opts.is_empty():
		return [ei, -dir]  # dead end: turn round
	# prefer going roughly straight on, sometimes turn
	var d: Vector2 = net.ends(ei, dir)[2]
	var weights := []
	var total := 0.0
	for o in opts:
		var w: float = 0.35 + maxf(0.0, d.dot(net.ends(o[0], o[1])[2])) * 1.5
		weights.push_back(w)
		total += w
	var x := rng.randf() * total
	for i in opts.size():
		x -= weights[i]
		if x <= 0.0:
			return opts[i]
	return opts[opts.size() - 1]


## Put a car on a random edge at least `min_d` and at most `max_d` from `focus`,
## clear of other cars. Returns false if no place was found.
func spawn(focus: Vector2, min_d: float, max_d: float, avoid: Array = []) -> bool:
	for _try in 24:
		var ei := rng.randi_range(0, net.edges.size() - 1)
		var dir := 1 if rng.randf() < 0.5 else -1
		var s := rng.randf() * float(net.edges[ei]["len"])
		var p: Vector2 = net.lane_point(ei, dir, s)
		var dd := p.distance_to(focus)
		if dd < min_d or dd > max_d:
			continue
		var ok := true
		for a in agents:
			if (a["pos"] as Vector2).distance_to(p) < 14.0:
				ok = false
		for q in avoid:
			if (q as Vector2).distance_to(p) < 20.0:
				ok = false
		if ok:
			var ag := _new_agent(ei, dir, s)
			ag["speed"] = float(net.edges[ei]["kmh"]) / 3.6 * 0.6
			agents.push_back(ag)
			return true
	return false


func limit_ms(a: Dictionary) -> float:
	return float(net.edges[a["edge"]]["kmh"]) / 3.6


## One step. `people` are positions of the player and pedestrians (cars stop for
## them), `others` are [position, radius] of other things in the way (the player's car).
func step(dt: float, people: Array = [], others: Array = []) -> void:
	for a in agents.duplicate():
		_step_agent(a, dt, people, others)


func _step_agent(a: Dictionary, dt: float, people: Array, others: Array) -> void:
	var e: Dictionary = net.edges[a["edge"]]
	var elen: float = e["len"]
	var v: float = a["speed"]
	var want: float = limit_ms(a)
	var hard := false
	var by_person := false
	var pos: Vector2 = a["pos"]
	var fwd: Vector2 = a["heading"]
	var right := Vector2(-fwd.y, fwd.x)
	var to_node := elen - float(a["s"])
	var node: int = net.end_node(a["edge"], a["dir"])

	# bend or junction ahead
	var nd: Vector2 = net.ends(a["next"][0], a["next"][1])[2]
	var cur_d: Vector2 = net.ends(a["edge"], a["dir"])[2]
	var ang := absf(cur_d.angle_to(nd))
	var v_corner := clampf(13.0 - rad_to_deg(ang) * 0.115, 2.6, 30.0)
	if a["next"][0] == a["edge"]:
		v_corner = 1.2  # turning round at a dead end
	var brake_d := maxf(0.0, (v * v - v_corner * v_corner) / (2.0 * 2.2)) + 3.0
	if to_node < brake_d:
		want = minf(want, v_corner)
	# a lower limit on the next stretch: be down to it when it starts
	var next_limit: float = float(net.edges[a["next"][0]]["kmh"]) / 3.6
	if next_limit < want and to_node < (v * v - next_limit * next_limit) / (2.0 * 2.2) + 4.0:
		want = next_limit

	# junction: one car at a time, give-way approaches wait for the others
	if net.degree(node) >= 3 and to_node < LOCK_REACH_M:
		var holder: int = node_lock.get(node, -1)
		var gives_way: bool = e["give_way_at"][1 if a["dir"] > 0 else 0]
		var must_wait: bool = holder != -1 and holder != a["id"]
		if not must_wait and gives_way and a["lock"] != node:
			for o in agents:
				if o["id"] != a["id"] and (o["pos"] as Vector2).distance_to(net.nodes[node]) < 24.0 \
						and float(o["speed"]) > 1.0 and net.end_node(o["edge"], o["dir"]) == node:
					must_wait = true
		if must_wait and float(a["lock_wait"]) < LOCK_TIMEOUT_S:
			a["lock_wait"] = float(a["lock_wait"]) + dt
			if to_node < 7.0:
				want = 0.0
			else:
				want = minf(want, 3.0)
		else:
			node_lock[node] = a["id"]
			a["lock"] = node

	# cars ahead
	var creeping := float(a["still"]) > STUCK_CREEP_S
	for o in agents:
		if o["id"] == a["id"]:
			continue
		var rel: Vector2 = (o["pos"] as Vector2) - pos
		var f := rel.dot(fwd)
		if f <= 0.5 or f > 34.0:
			continue
		var l := absf(rel.dot(right))
		var same := fwd.dot(o["heading"]) > 0.35
		if same and l < 1.5:
			var gap := f - CAR_LEN - 1.6
			var v_follow := maxf(0.0, float(o["speed"]) + (gap - 1.0) * 0.55)
			want = minf(want, v_follow)
			if gap < 0.6:
				hard = true
		elif not same and l < 1.7 and f < 9.0 and not creeping:
			# crossing or turning car in my path: the one holding the junction goes, else the lower id
			var i_go: bool = a["lock"] != -1 and o["lock"] != a["lock"]
			if not i_go and (o["lock"] != -1 or int(o["id"]) < int(a["id"])):
				want = 0.0
	# people and the player's car
	var reach := 5.0 + v * 1.3
	for p in people:
		var rel: Vector2 = (p as Vector2) - pos
		var f := rel.dot(fwd)
		if f > 0.0 and f < reach and absf(rel.dot(right)) < 1.7:
			want = 0.0
			by_person = true
			if f < 4.0 + v * 0.6:
				hard = true
	for q in others:
		var rel: Vector2 = (q[0] as Vector2) - pos
		var f := rel.dot(fwd)
		if f > 0.0 and f < reach + float(q[1]) and absf(rel.dot(right)) < 1.2 + float(q[1]):
			want = 0.0
			by_person = true
			hard = true

	# speed
	if v < want:
		v = minf(want, v + ACCEL * dt)
	else:
		v = maxf(want, v - (HARD_BRAKE if hard else BRAKE) * dt)
	a["braking"] = v > want + 0.05 or (want == 0.0 and v < 0.3)
	a["blocked_by_person"] = by_person

	# steer toward a point ahead in the lane
	var look := 3.0 + v * 0.45
	var target: Vector2
	if float(a["s"]) + look <= elen:
		target = net.lane_point(a["edge"], a["dir"], float(a["s"]) + look)
	else:
		target = net.lane_point(a["next"][0], a["next"][1], minf(float(a["s"]) + look - elen, float(net.edges[a["next"][0]]["len"])))
	var to_t := target - pos
	if to_t.length() > 0.05:
		var err := fwd.angle_to(to_t.normalized())
		var turn := clampf(err, -TURN_RATE * dt, TURN_RATE * dt)
		a["steer"] = clampf(err, -0.6, 0.6)
		fwd = fwd.rotated(turn)
		if absf(err) > 1.0:
			v = minf(v, 1.8)
	a["heading"] = fwd
	a["speed"] = v
	pos += fwd * v * dt
	a["pos"] = pos
	a["s"] = float(a["s"]) + v * dt * maxf(0.2, fwd.dot(cur_d))

	# on to the next edge
	if float(a["s"]) >= elen:
		var over := float(a["s"]) - elen
		a["edge"] = a["next"][0]
		a["dir"] = a["next"][1]
		a["s"] = minf(over, float(net.edges[a["edge"]]["len"]) * 0.5)
		a["next"] = _pick_next(a["edge"], a["dir"])
		a["lock_wait"] = 0.0
	if a["lock"] != -1 and pos.distance_to(net.nodes[a["lock"]]) > 9.0 and net.end_node(a["edge"], a["dir"]) != a["lock"]:
		if node_lock.get(a["lock"], -1) == a["id"]:
			node_lock.erase(a["lock"])
		a["lock"] = -1

	# stuck bookkeeping (R-AI-01)
	if v < 0.15 and not by_person:
		a["still"] = float(a["still"]) + dt
		worst_stuck_s = maxf(worst_stuck_s, a["still"])
		if float(a["still"]) > STUCK_RESPAWN_S:
			_respawn(a)
	elif v >= 0.15:
		a["still"] = 0.0


func _respawn(a: Dictionary) -> void:
	respawns += 1
	if a["lock"] != -1 and node_lock.get(a["lock"], -1) == a["id"]:
		node_lock.erase(a["lock"])
	var keep_id: int = a["id"]
	var keep_model: int = a["model"]
	agents.erase(a)
	if spawn(a["pos"], 60.0, 100000.0):
		agents[agents.size() - 1]["id"] = keep_id
		agents[agents.size() - 1]["model"] = keep_model


func remove(a: Dictionary) -> void:
	if a["lock"] != -1 and node_lock.get(a["lock"], -1) == a["id"]:
		node_lock.erase(a["lock"])
	agents.erase(a)
