extends Node3D
## Traffic, parked cars, pedestrians and gulls: everything that moves in the
## town apart from the player. Added once by src/main.gd.

const TrafficNet := preload("res://src/ai/traffic_net.gd")
const WalkNet := preload("res://src/ai/walk_net.gd")
const Traffic := preload("res://src/ai/traffic.gd")
const Pedestrians := preload("res://src/ai/pedestrians.gd")
const Parked := preload("res://src/ai/parked.gd")
const Gulls := preload("res://src/ai/gulls.gd")

## GENERATED density per quality level: moving cars, pedestrians, share of
## parking bays taken, gulls. The level is read from user://graphics.cfg
## ([graphics] quality) if the game has written one, else "medium".
const DENSITY := {
	"low": [4, 4, 0.6, 6], "medium": [8, 8, 1.0, 12], "high": [12, 12, 1.0, 16], "ultra": [16, 16, 1.0, 20],
}
const SEED := 20261228

var main: Node
var net := TrafficNet.new()
var walk := WalkNet.new()
var traffic: Traffic
var peds: Pedestrians
var parked: Parked


static func quality() -> String:
	var cf := ConfigFile.new()
	if cf.load("user://graphics.cfg") == OK:  # written by src/game/graphics.gd: 0 low .. 3 ultra
		return ["low", "medium", "high", "ultra"][clampi(int(cf.get_value("graphics", "quality", 1)), 0, 3)]
	return "medium"


func setup(main_: Node) -> void:
	main = main_
	name = "Life"
	var data = main.world.data
	var dens: Array = DENSITY[quality()]
	# for measuring: TOFTE_LIFE=off runs the game without any of this, TOFTE_LIFE=<level> forces a density
	var forced := OS.get_environment("TOFTE_LIFE").to_lower()
	if forced == "off":
		return
	if DENSITY.has(forced):
		dens = DENSITY[forced]
	net.build(data, main.world.world["graph"])
	walk.build(data, net)
	parked = Parked.new()
	parked.name = "Parked"
	parked.plan(data, float(dens[2]))
	add_child(parked)
	parked.build(data)
	traffic = Traffic.new()
	traffic.name = "Traffic"
	traffic.target_count = int(dens[0])
	traffic.setup(net, data, SEED)
	add_child(traffic)
	peds = Pedestrians.new()
	peds.name = "Pedestrians"
	peds.target_count = int(dens[1])
	peds.setup(walk, data, SEED + 1)
	add_child(peds)
	var gulls := Gulls.new()
	gulls.name = "Gulls"
	add_child(gulls)
	gulls.setup(data, int(dens[3]), SEED + 2)
	_clear_lanes()


## The cars the player can take are put down on the road; move those that
## stand in a traffic lane to the verge beside it.
func _clear_lanes() -> void:
	for car in main.cars:
		var p := Vector2(car.global_position.x, car.global_position.z)
		for e in net.edges:
			var a: Vector2 = net.nodes[e["a"]]
			var b: Vector2 = net.nodes[e["b"]]
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if q.distance_to(p) < 3.0:
				var d := (b - a).normalized()
				var to := q + Vector2(-d.y, d.x) * (float(e["width"]) * 0.5 + 1.0)
				car.reset_to(Vector3(to.x, main.world.ground(to.x, to.y) + 0.9, to.y))
				car.rotation.y = atan2(d.x, d.y)
				break


func _physics_process(_dt: float) -> void:
	if main == null or traffic == null:
		return
	var driving = main.driving
	var subject: Node3D = driving if driving else main.player
	var at := Vector2(subject.global_position.x, subject.global_position.z)
	traffic.focus = at
	peds.focus = at
	var people: Array = peds.positions()
	var others := []
	if driving:
		others.push_back([at, 1.1])
	else:
		people.push_back(at)
	traffic.people = people
	traffic.others = others
	var cars := []
	for a in traffic.sim.agents:
		cars.push_back([a["pos"], a["heading"], a["speed"]])
	if driving:
		var v: Vector3 = driving.linear_velocity
		cars.push_back([at, Vector2(v.x, v.z).normalized(), Vector2(v.x, v.z).length()])
	peds.cars = cars
	peds.player_at = null if driving else at
