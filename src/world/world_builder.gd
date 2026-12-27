extends RefCounted
## Deterministic world build from the dataset (SDD 6.3). Pure data in, plain
## arrays out. No scene nodes are created here, so it runs headless.
##
## Stage 1 is a blockout: prisms at real positions and measured heights,
## road strips, the terrain from the 2 m height grid. Everything the dataset
## does not know (SDD 4.2) is GENERATED and marked so below.

const DRIVABLE := ["primary", "unclassified", "residential", "service"]

## GENERATED: height used for the buildings without a measured ridge (SDD 4.2).
const DEFAULT_HEIGHT := {
	"house": 6.5, "outbuilding": 3.2, "terrace": 6.5, "apartments": 10.0, "retail": 6.0,
	"industrial": 8.0, "civic": 7.0, "religious": 8.0, "school": 10.0, "office": 7.0,
}
## GENERATED: blockout colours per building type. Not real wall colours.
const TYPE_COLOR := {
	"house": Color(0.80, 0.80, 0.78), "outbuilding": Color(0.62, 0.62, 0.60),
	"terrace": Color(0.76, 0.76, 0.72), "apartments": Color(0.72, 0.72, 0.74),
	"retail": Color(0.66, 0.70, 0.76), "industrial": Color(0.58, 0.60, 0.64),
	"civic": Color(0.74, 0.72, 0.66), "religious": Color(0.84, 0.82, 0.76),
	"school": Color(0.70, 0.46, 0.38), "office": Color(0.68, 0.70, 0.72),
}
const ROAD_COLOR := {
	"primary": Color(0.20, 0.20, 0.22), "unclassified": Color(0.24, 0.24, 0.26),
	"residential": Color(0.27, 0.27, 0.29), "service": Color(0.33, 0.33, 0.34),
	"footway": Color(0.55, 0.52, 0.48), "cycleway": Color(0.42, 0.36, 0.34),
	"path": Color(0.50, 0.43, 0.33), "steps": Color(0.60, 0.60, 0.60),
}
const ROAD_LIFT := {
	"primary": 0.16, "unclassified": 0.15, "residential": 0.14, "service": 0.12,
	"footway": 0.10, "cycleway": 0.11, "path": 0.08, "steps": 0.10,
}
const GRAVEL := Color(0.52, 0.48, 0.42)
const ROAD_SAMPLE_M := 3.0
const CANOPY_BUILDING_AT := Vector2(6.5, -17.5)  # fuel station roof on posts (SDD App. A)
const PIER_WIDTH := 2.6
const PIER_Y := 1.2
const BREAKWATER_Y := 1.7

var d  # TofteData


func build(data) -> Dictionary:
	d = data
	return {
		"terrain": _terrain(),
		"buildings": _buildings(),
		"roads": _roads(),
		"structures": _structures(),
		"graph": _graph(),
	}


# ---------------------------------------------------------------- helpers

class Soup:
	## Non-indexed triangle list with per-vertex normal and colour.
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	func tri(a: Vector3, b: Vector3, cc: Vector3, want: Vector3, col: Color) -> void:
		# Godot front faces wind clockwise: front normal is (c - a) x (b - a).
		var nn := (cc - a).cross(b - a)
		if nn.dot(want) < 0.0:
			var t := b
			b = cc
			cc = t
			nn = -nn
		nn = nn.normalized() if nn.length_squared() > 1e-12 else want
		v.push_back(a); v.push_back(b); v.push_back(cc)
		n.push_back(nn); n.push_back(nn); n.push_back(nn)
		c.push_back(col); c.push_back(col); c.push_back(col)

	func quad(a: Vector3, b: Vector3, cc: Vector3, e: Vector3, want: Vector3, col: Color) -> void:
		tri(a, b, cc, want, col)
		tri(a, cc, e, want, col)

	func out() -> Dictionary:
		return {"vertices": v, "normals": n, "colors": c}


static func _poly(points: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in points:
		p.push_back(Vector2(q[0], q[1]))
	return p


func _prism(s: Soup, ring: PackedVector2Array, y0: float, y1: float, col: Color, roof_col: Color) -> void:
	var cen := Vector2.ZERO
	for p in ring:
		cen += p
	cen /= ring.size()
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if nrm.dot((a + b) * 0.5 - cen) < 0.0:
			nrm = -nrm
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
				Vector3(nrm.x, 0, nrm.y), col)
	var idx := Geometry2D.triangulate_polygon(ring)
	for i in range(0, idx.size(), 3):
		var a := ring[idx[i]]
		var b := ring[idx[i + 1]]
		var cc := ring[idx[i + 2]]
		s.tri(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(cc.x, y1, cc.y), Vector3.UP, roof_col)


static func _resample(points: Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			out.push_back(a.lerp(b, float(k) / n))
	var last: Array = points[points.size() - 1]
	out.push_back(Vector2(last[0], last[1]))
	return out


# ---------------------------------------------------------------- terrain

func _terrain() -> Dictionary:
	var cols: int = d.h_cols
	var rows: int = d.h_rows
	var s: float = d.h_step
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols_arr := PackedColorArray()
	verts.resize(cols * rows)
	norms.resize(cols * rows)
	cols_arr.resize(cols * rows)
	for r in rows:
		for c in cols:
			var i := r * cols + c
			var h: float = d.heights[i]
			var x: float = d.h_x0 + c * s
			var z: float = d.h_z0 + r * s
			verts[i] = Vector3(x, h, z)
			var hl: float = d.heights[i - 1] if c > 0 else h
			var hr: float = d.heights[i + 1] if c < cols - 1 else h
			var hu: float = d.heights[i - cols] if r > 0 else h
			var hd: float = d.heights[i + cols] if r < rows - 1 else h
			var nrm := Vector3(hl - hr, 2.0 * s, hu - hd).normalized()
			norms[i] = nrm
			cols_arr[i] = _ground_color(x, z, h, nrm.y)
	var idx := PackedInt32Array()
	idx.resize((cols - 1) * (rows - 1) * 6)
	var k := 0
	for r in rows - 1:
		for c in cols - 1:
			var i := r * cols + c
			idx[k] = i; idx[k + 1] = i + 1; idx[k + 2] = i + cols
			idx[k + 3] = i + 1; idx[k + 4] = i + cols + 1; idx[k + 5] = i + cols
			k += 6
	return {"vertices": verts, "normals": norms, "colors": cols_arr, "indices": idx,
			"cols": cols, "rows": rows, "x0": d.h_x0, "z0": d.h_z0, "step": s, "heights": d.heights}


## GENERATED: blockout ground colour from land cover, height and slope.
func _ground_color(x: float, z: float, h: float, ny: float) -> Color:
	if h < 0.0:
		return Color(0.62, 0.58, 0.46).lerp(Color(0.20, 0.26, 0.24), clampf(-h / 3.0, 0.0, 1.0))
	if ny < 0.80:
		return Color(0.50, 0.49, 0.47)  # steep: rock
	if h < 0.9:
		return Color(0.74, 0.68, 0.52)  # shore
	match d.landcover(x, z):
		"S": return Color(0.20, 0.33, 0.17)
		"I": return Color(0.48, 0.47, 0.45)
		"T": return Color(0.36, 0.48, 0.26)
	return Color(0.40, 0.52, 0.28)


# ---------------------------------------------------------------- buildings

func _buildings() -> Dictionary:
	var s := Soup.new()
	var info := []
	for b in d.buildings:
		var ring := _poly(b["footprint"])
		var cen := Vector2.ZERO
		var lo := INF
		for p in ring:
			cen += p
			lo = minf(lo, d.ground(p.x, p.y))
		cen /= ring.size()
		var ground_c: float = d.ground(cen.x, cen.y)
		var measured: bool = b["ridge_height_m"] != null
		var height: float = b["ridge_height_m"] if measured else DEFAULT_HEIGHT[b["type"]]
		var top := ground_c + height
		var base := minf(lo, ground_c) - 0.5
		var col: Color = TYPE_COLOR[b["type"]]
		var is_canopy := cen.distance_to(CANOPY_BUILDING_AT) < 8.0
		if is_canopy:
			_prism(s, ring, top - 0.5, top, col, col.darkened(0.25))
			for p in ring:
				var q := p.lerp(cen, 0.12)
				var post := PackedVector2Array([q + Vector2(-0.2, -0.2), q + Vector2(0.2, -0.2),
						q + Vector2(0.2, 0.2), q + Vector2(-0.2, 0.2)])
				_prism(s, post, base, top - 0.5, col.darkened(0.3), col.darkened(0.3))
		else:
			_prism(s, ring, base, top, col, col.darkened(0.25))
		info.push_back({"id": b["id"], "ring": ring, "base_y": base, "top_y": top, "ground_y": ground_c,
				"height": height, "measured": measured, "canopy": is_canopy, "type": b["type"]})
	var out := s.out()
	out["info"] = info
	return out


# ---------------------------------------------------------------- roads

func _roads() -> Dictionary:
	var s := Soup.new()
	var lines := []
	for r in d.roads:
		var line := _resample(r["points"], ROAD_SAMPLE_M)
		var hw: float = float(r["assumed_width_m"]) * 0.5
		var cls: String = r["class"]
		var flags: Array = r["flags"]
		var col: Color = GRAVEL if ("gravel" in flags or "driveway" in flags) else ROAD_COLOR[cls]
		var lift: float = ROAD_LIFT[cls]
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		for i in line.size():
			var a := line[maxi(i - 1, 0)]
			var b := line[mini(i + 1, line.size() - 1)]
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x) * hw
			var p := line[i]
			var l := p + side
			var rr := p - side
			# One height across the strip, the highest ground under it, so the
			# terrain does not poke through on cross slopes.
			var y: float = maxf(d.ground(p.x, p.y), maxf(d.ground(l.x, l.y), d.ground(rr.x, rr.y))) + lift
			left.push_back(Vector3(l.x, y, l.y))
			right.push_back(Vector3(rr.x, y, rr.y))
		for i in line.size() - 1:
			s.quad(left[i], right[i], right[i + 1], left[i + 1], Vector3.UP, col)
		lines.push_back({"id": r["id"], "class": cls, "name": r["name"], "line": line, "width": hw * 2.0})
	var out := s.out()
	out["lines"] = lines
	return out


# ---------------------------------------------------------------- piers, breakwater

func _structures() -> Dictionary:
	var s := Soup.new()
	var wood := Color(0.45, 0.36, 0.26)
	var rock := Color(0.46, 0.45, 0.43)
	for a in d.areas:
		if a["kind"] == "pier" and not a["closed"]:
			var line := _resample(a["points"], 4.0)
			for i in line.size() - 1:
				var dir := (line[i + 1] - line[i]).normalized()
				var side := Vector2(-dir.y, dir.x) * PIER_WIDTH * 0.5
				var ring := PackedVector2Array([line[i] + side, line[i + 1] + side, line[i + 1] - side, line[i] - side])
				_prism(s, ring, PIER_Y - 0.35, PIER_Y, wood.darkened(0.2), wood)
		elif a["kind"] == "breakwater" and a["closed"]:
			_prism(s, _poly(a["points"]), -4.0, BREAKWATER_Y, rock, rock.lightened(0.05))
	return s.out()


# ---------------------------------------------------------------- road graph

## Junctions are vertices shared between polylines (identical coordinates).
func _graph() -> Dictionary:
	var ids := {}
	var nodes := PackedVector2Array()
	var edges := []  # [a, b, length, road index, drivable]
	for ri in d.roads.size():
		var r: Dictionary = d.roads[ri]
		var drivable: bool = r["class"] in DRIVABLE
		var prev := -1
		for p in r["points"]:
			var key := Vector2i(roundi(float(p[0]) * 100.0), roundi(float(p[1]) * 100.0))
			if not ids.has(key):
				ids[key] = nodes.size()
				nodes.push_back(Vector2(p[0], p[1]))
			var cur: int = ids[key]
			if prev >= 0 and prev != cur:
				edges.push_back([prev, cur, nodes[prev].distance_to(nodes[cur]), ri, drivable])
			prev = cur
	return {"nodes": nodes, "edges": edges}
