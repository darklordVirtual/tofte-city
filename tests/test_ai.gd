extends RefCounted
## Traffic and pedestrians, run as plain data without a scene (R-AI-01).

const TofteData := preload("res://src/world/tofte_data.gd")
const WorldStore := preload("res://src/world/world_store.gd")
const TrafficNet := preload("res://src/ai/traffic_net.gd")
const TrafficSim := preload("res://src/ai/traffic_sim.gd")
const WalkNet := preload("res://src/ai/walk_net.gd")
const PedSim := preload("res://src/ai/ped_sim.gd")
const UNREACHABLE := ["r008", "r027", "r028", "r030", "r031", "r129", "r130", "r133", "r134"]  # D-015

static var _d: TofteData
static var _net: TrafficNet
static var _walk: WalkNet


static func _setup() -> void:
	if _d != null:
		return
	_d = TofteData.new()
	_d.load_all()
	var w: Dictionary = WorldStore.load_from("res://world") if WorldStore.exists("res://world") else WorldStore.build_to("res://world")
	_d.heights = w["terrain"]["heights"]
	_net = TrafficNet.new()
	_net.build(_d, w["graph"])
	_walk = WalkNet.new()
	_walk.build(_d, _net)


func test_traffic_network(c) -> void:
	_setup()
	c.ok(_net.edges.size() > 40, "traffic network has only %d edges" % _net.edges.size())
	var real := 0
	for e in _net.edges:
		c.ok(not (_net.road_ids[e["road"]] in UNREACHABLE), "unreachable road %s is in the traffic network (D-015)" % _net.road_ids[e["road"]])
		for n in [e["a"], e["b"]]:
			c.ok(_d.inside_play(_net.nodes[n].x, _net.nodes[n].y), "traffic node outside the play area")
		real += 1 if e["limit_real"] else 0
		c.ok(float(e["kmh"]) >= 20.0 and float(e["kmh"]) <= 80.0, "odd speed limit %s" % str(e["kmh"]))
	var give := 0
	for e in _net.edges:
		give += int(e["give_way_at"][0]) + int(e["give_way_at"][1])
	c.note("%d edges on %d roads; speed limit from NVDB on %d edges, default on %d; %d give-way approaches" % [
			_net.edges.size(), _roads_used(), real, _net.edges.size() - real, give])


func _roads_used() -> int:
	var s := {}
	for e in _net.edges:
		s[e["road"]] = true
	return s.size()


## R-AI-01: 20 simulated minutes, no car permanently stuck; cars stay on the
## road, in the play area, out of the sea, and within the limit of their stretch.
func test_r_ai_01_traffic_soak(c) -> void:
	_setup()
	var sim := TrafficSim.new()
	sim.setup(_net, _d, 7)
	for i in 10:
		sim.spawn(Vector2.ZERO, 0.0, 100000.0)
	c.eq(sim.agents.size(), 10, "cars spawned")
	var worst_off := 0.0
	var worst_over := 0.0
	var moved := 0.0
	var dt := 0.1
	for stepi in 12000:
		sim.step(dt)
		for a in sim.agents:
			moved += float(a["speed"]) * dt
			var over: float = float(a["speed"]) - sim.limit_ms(a)
			worst_over = maxf(worst_over, over)
		if stepi % 40 == 0:
			for a in sim.agents:
				var p: Vector2 = a["pos"]
				c.ok(_d.inside_play(p.x, p.y), "car outside the play area at %s" % str(p))
				c.ok(_d.ground(p.x, p.y) > 0.2, "car in the sea at %s" % str(p))
				worst_off = maxf(worst_off, _net.distance_to_network(p))
	c.ok(worst_off < 4.5, "a car was %.1f m from any road centreline" % worst_off)
	c.ok(worst_over < 0.6, "a car was %.1f m/s over the limit of its stretch" % worst_over)
	c.ok(sim.worst_stuck_s < 60.0, "a car stood still for %.0f s" % sim.worst_stuck_s)
	c.ok(moved / 10.0 > 3000.0, "cars drove only %.0f m each in 20 minutes" % (moved / 10.0))
	c.note("20 min, 10 cars: %.1f km each on average, longest standstill %.0f s, %d respawned as stuck, furthest from a centreline %.1f m, most over the limit %.2f m/s" % [
			moved / 10000.0, sim.worst_stuck_s, sim.respawns, worst_off, worst_over])


func test_traffic_is_deterministic(c) -> void:
	_setup()
	var out := []
	for run in 2:
		var sim := TrafficSim.new()
		sim.setup(_net, _d, 42)
		for i in 6:
			sim.spawn(Vector2.ZERO, 0.0, 100000.0)
		for stepi in 900:
			sim.step(0.1)
		var sig := []
		for a in sim.agents:
			sig.push_back(a["pos"])
		out.push_back(sig)
	c.eq(out[0], out[1], "same seed, different traffic")


func test_traffic_stops_for_a_person(c) -> void:
	_setup()
	var sim := TrafficSim.new()
	sim.setup(_net, _d, 3)
	# where the car will be in a few seconds: a dry run with the same seed tells
	sim.spawn(Vector2.ZERO, 0.0, 100000.0)
	for i in 90:
		sim.step(0.1)
	var person: Vector2 = sim.agents[0]["pos"]
	sim.setup(_net, _d, 3)
	sim.spawn(Vector2.ZERO, 0.0, 100000.0)
	var a: Dictionary = sim.agents[0]
	for i in 40:
		sim.step(0.1)
	c.ok(float(a["speed"]) > 3.0, "car did not get going (%.1f m/s)" % float(a["speed"]))
	c.ok((a["pos"] as Vector2).distance_to(person) > 12.0, "the person is too close to start with")
	var closest := INF
	for i in 120:
		sim.step(0.1, [person])
		closest = minf(closest, (a["pos"] as Vector2).distance_to(person))
	c.ok(float(a["speed"]) < 0.1, "car still moving at %.1f m/s with a person in front" % float(a["speed"]))
	c.ok(closest > 3.0, "car centre came within %.1f m of the person (the car is 4.6 m long)" % closest)
	c.note("stopped with its centre %.1f m from the person" % closest)
	for i in 60:
		sim.step(0.1)
	c.ok(float(a["speed"]) > 2.0, "car did not drive on after the person left")


## R-AI-01: no pedestrian inside a building; they keep to the walking lines.
func test_r_ai_01_pedestrians(c) -> void:
	_setup()
	c.ok(_walk.lines.size() > 30, "only %d walking lines" % _walk.lines.size())
	var sim := PedSim.new()
	sim.setup(_walk, 11)
	for i in 14:
		sim.spawn(Vector2.ZERO, 0.0, 100000.0)
	c.eq(sim.agents.size(), 14, "pedestrians spawned")
	var rings := []
	for b in _d.buildings:
		var ring := PackedVector2Array()
		for p in b["footprint"]:
			ring.push_back(Vector2(p[0], p[1]))
		rings.push_back(ring)
	var worst := 0.0
	var walked := 0.0
	var inside := 0
	for stepi in 6000:
		sim.step(0.1)
		for a in sim.agents:
			walked += float(a["speed"]) * 0.1
		if stepi % 25 == 0:
			for a in sim.agents:
				var p: Vector2 = a["pos"]
				c.ok(_d.inside_play(p.x, p.y), "pedestrian outside the play area")
				worst = maxf(worst, _walk.distance_to_lines(p))
				for ring in rings:
					if Geometry2D.is_point_in_polygon(p, ring):
						inside += 1
	c.eq(inside, 0, "pedestrian positions inside a building")
	# changing from one line to another crosses the gap between them (at most 5 m)
	c.ok(worst < 3.5, "a pedestrian was %.1f m from any walking line" % worst)
	c.ok(walked / 14.0 > 250.0, "pedestrians walked only %.0f m each in 10 minutes" % (walked / 14.0))
	var kinds := {}
	var total := 0.0
	for li in _walk.lines:
		kinds[li["kind"]] = float(kinds.get(li["kind"], 0.0)) + float(li["len"])
		total += float(li["len"])
	c.note("10 min, 14 people: %.0f m each on average, furthest from a line %.2f m; walking lines %.1f km %s" % [
			walked / 14.0, worst, total / 1000.0, str(kinds)])
