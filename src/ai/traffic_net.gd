extends RefCounted
## The part of the road graph traffic may use, with a speed limit per edge.
##
## Real: road centrelines and classes (dataset), speed limits and give-way
## signs (NVDB). GENERATED: which roads carry traffic (two-lane roads only:
## primary, unclassified, residential), the lane offset, default limits where
## NVDB has none.

const TRAFFIC_CLASSES := ["primary", "unclassified", "residential"]
const DEFAULT_KMH := {"primary": 50.0, "unclassified": 40.0, "residential": 30.0}
const EDGE_MARGIN_M := 6.0     # keep this far inside the play area
const LIMIT_SNAP_M := 14.0

var nodes := PackedVector2Array()
var edges := []        # {a, b, len, road, cls, width, kmh, limit_real, give_way_at: [bool, bool]}
var out_edges := {}    # node -> [[edge index, direction(+1 a->b, -1 b->a)], ...]
var road_ids := []     # dataset id per road index
var excluded_roads := {}  # road index -> reason


func build(data, graph: Dictionary) -> void:
	nodes = graph["nodes"]
	road_ids.clear()
	for r in data.roads:
		road_ids.push_back(r["id"])
	var b: Dictionary = data.bounds
	var lo := Vector2(float(b["x0"]) + EDGE_MARGIN_M, float(b["z0"]) + EDGE_MARGIN_M)
	var hi := Vector2(float(b["x1"]) - EDGE_MARGIN_M, float(b["z1"]) - EDGE_MARGIN_M)
	var cand := []
	for e in graph["edges"]:
		var ri: int = e[3]
		var r: Dictionary = data.roads[ri]
		if not (r["class"] in TRAFFIC_CLASSES) or "bridge" in r["flags"]:
			continue
		var pa: Vector2 = nodes[e[0]]
		var pb: Vector2 = nodes[e[1]]
		if pa.x < lo.x or pa.y < lo.y or pa.x > hi.x or pa.y > hi.y or pb.x < lo.x or pb.y < lo.y or pb.x > hi.x or pb.y > hi.y:
			continue
		if float(e[2]) < 0.05:
			continue
		cand.push_back({"a": int(e[0]), "b": int(e[1]), "len": float(e[2]), "road": ri, "cls": r["class"],
				"width": float(r["assumed_width_m"]), "kmh": float(DEFAULT_KMH[r["class"]]), "limit_real": false,
				"give_way_at": [false, false]})
	# keep the connected part that contains the node nearest the origin (D-015:
	# roads that join the network only outside the dataset are not driven)
	var adj := {}
	for i in cand.size():
		for n in [cand[i]["a"], cand[i]["b"]]:
			if not adj.has(n):
				adj[n] = []
			adj[n].push_back(i)
	var start := -1
	var best := INF
	for n in adj:
		var dd: float = nodes[n].length()
		if dd < best:
			best = dd
			start = n
	var seen_n := {}
	var seen_e := {}
	var stack := [start] if start >= 0 else []
	while not stack.is_empty():
		var n: int = stack.pop_back()
		if seen_n.has(n):
			continue
		seen_n[n] = true
		for ei in adj[n]:
			seen_e[ei] = true
			for m in [cand[ei]["a"], cand[ei]["b"]]:
				if not seen_n.has(m):
					stack.push_back(m)
	edges.clear()
	out_edges.clear()
	var used_roads := {}
	for i in cand.size():
		if not seen_e.has(i):
			excluded_roads[cand[i]["road"]] = "not connected inside the play area"
			continue
		var idx := edges.size()
		edges.push_back(cand[i])
		used_roads[cand[i]["road"]] = true
		for pair in [[cand[i]["a"], 1], [cand[i]["b"], -1]]:
			if not out_edges.has(pair[0]):
				out_edges[pair[0]] = []
			out_edges[pair[0]].push_back([idx, pair[1]])
	for ri in used_roads:
		excluded_roads.erase(ri)
	_apply_nvdb(data.nvdb)


func _apply_nvdb(nvdb: Dictionary) -> void:
	# speed limits: the nearest NVDB stretch point to each edge's midpoint
	var cell := 16.0
	var grid := {}
	for s in nvdb.get("speed_limits", []):
		for p in s["points"]:
			var key := Vector2i(floori(float(p[0]) / cell), floori(float(p[1]) / cell))
			if not grid.has(key):
				grid[key] = []
			grid[key].push_back([Vector2(p[0], p[1]), float(s["kmh"])])
	for e in edges:
		var mid: Vector2 = (nodes[e["a"]] + nodes[e["b"]]) * 0.5
		var key := Vector2i(floori(mid.x / cell), floori(mid.y / cell))
		var best := LIMIT_SNAP_M
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for q in grid.get(key + Vector2i(dx, dy), []):
					var dd: float = (q[0] as Vector2).distance_to(mid)
					if dd < best:
						best = dd
						e["kmh"] = q[1]
						e["limit_real"] = true
	# give-way signs (202): the approach whose end node is nearest the sign yields
	for s in nvdb.get("signs", []):
		if String(s.get("no", "")) != "202":
			continue
		var at := Vector2(s["road"][0], s["road"][1]) if s.has("road") else Vector2(s["x"], s["z"])
		var best := 18.0
		var hit := -1
		var end := 0
		for i in edges.size():
			var e: Dictionary = edges[i]
			var q := Geometry2D.get_closest_point_to_segment(at, nodes[e["a"]], nodes[e["b"]])
			var dd := q.distance_to(at)
			if dd < best:
				best = dd
				hit = i
				end = 0 if at.distance_to(nodes[e["a"]]) < at.distance_to(nodes[e["b"]]) else 1
		if hit >= 0:
			var node: int = edges[hit]["a"] if end == 0 else edges[hit]["b"]
			if (out_edges[node] as Array).size() >= 3:
				edges[hit]["give_way_at"][end] = true


func degree(node: int) -> int:
	return (out_edges.get(node, []) as Array).size()


## Start node, end node and unit direction of travel along an edge.
func ends(ei: int, dir: int) -> Array:
	var e: Dictionary = edges[ei]
	var a: Vector2 = nodes[e["a"] if dir > 0 else e["b"]]
	var b: Vector2 = nodes[e["b"] if dir > 0 else e["a"]]
	return [a, b, (b - a) / maxf(e["len"], 0.001)]


func lane_offset(ei: int) -> float:
	return clampf(float(edges[ei]["width"]) * 0.25, 1.1, 1.75)


## Point in the right-hand lane, s metres from the start of the edge in travel direction.
func lane_point(ei: int, dir: int, s: float) -> Vector2:
	var en := ends(ei, dir)
	var d: Vector2 = en[2]
	return (en[0] as Vector2) + d * s + Vector2(-d.y, d.x) * lane_offset(ei)


func end_node(ei: int, dir: int) -> int:
	return edges[ei]["b"] if dir > 0 else edges[ei]["a"]


## Distance from a point to the nearest traffic edge centreline.
func distance_to_network(p: Vector2) -> float:
	var best := INF
	for e in edges:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, nodes[e["a"]], nodes[e["b"]]).distance_to(p))
	return best
