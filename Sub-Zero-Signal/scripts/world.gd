extends RefCounted
## Static layout of the Kestrel Station sector: terrain, buildings, crevasse, rocks and the nav grid.
## Coordinates are metres on the ground plane: Vector2(x, z), north is -z. Layout is fixed (seeded);
## signal frequencies, pod drops and the cipher are randomised per run by the simulation instead.

const R = preload("res://scripts/rules.gd")

const CREVASSE_HALF := 3.0
const BRIDGE_RADIUS := 4.0
const WALL_T := 0.3
const NAV_CELL := 1.0
const NAV_INFLATE := 0.35
const CREVASSE_POINTS := [Vector2(-232, -58), Vector2(-160, -48), Vector2(-100, -62), Vector2(-40, -46),
	Vector2(20, -55), Vector2(80, -50), Vector2(130, -62), Vector2(180, -52), Vector2(232, -60)]

var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var walls: Array = []          # Array[Rect2] (x, z)
var buildings: Dictionary = {} # id -> {center, size, door, door_w, name, rect, inner}
var obstacles: Array = []      # {pos: Vector2, r: float, kind: String}
var crevasse := PackedVector2Array()
var natural_bridge := Vector2.ZERO
var shortcut_bridge := Vector2.ZERO
var bridge_placed := false
var flats: Array = []          # {c: Vector2, r: float, h: float}
var pod_spots_south: Array = []
var pod_spots_north: Array = []
var mimic_spots: Array = []
var windows: Array = []        # station windows {id, pos (wall), inside (Vector2), outside (Vector2)}
var nav := AStarGrid2D.new()


func _init() -> void:
	noise.seed = 1984
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.009
	noise.fractal_octaves = 3
	detail.seed = 731
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail.frequency = 0.06
	for p in CREVASSE_POINTS:
		crevasse.append(p)
	natural_bridge = Vector2(150.0, crevasse_z(150.0))
	shortcut_bridge = Vector2(-40.0, crevasse_z(-40.0))
	_add_building("station", "Kestrel Station", Vector2(0, 0), Vector2(16, 10), "s", 2.6)
	_add_building("depot", "Fuel Depot", Vector2(-38, 22), Vector2(7, 5), "e", 2.4)
	_add_building("workshop", "Workshop Hut", Vector2(34, 26), Vector2(7, 5), "w", 2.4)
	_add_building("iceshed", "Ice Core Shed", Vector2(72, -118), Vector2(8, 6), "s", 2.4)
	_add_building("masthut", "Mast 9 Hut", Vector2(124, 58), Vector2(5, 4), "w", 2.4)
	obstacles.append({"pos": Vector2(130, 52), "r": 1.1, "kind": "mast"})
	obstacles.append({"pos": Vector2(112, 68), "r": 2.4, "kind": "snowcat"})
	obstacles.append({"pos": Vector2(-132, -104), "r": 2.6, "kind": "dish"})
	flats.append({"c": Vector2(130, 52), "r": 8.0, "h": _raw_height(130, 52)})
	flats.append({"c": Vector2(112, 68), "r": 6.0, "h": _raw_height(112, 68)})
	flats.append({"c": Vector2(-130, -102), "r": 9.0, "h": _raw_height(-130, -102)})
	windows = [
		{"id": "W", "pos": Vector2(-8.0, 1.0), "inside": Vector2(-7.0, 1.0), "outside": Vector2(-9.6, 1.0)},
		{"id": "N", "pos": Vector2(-3.5, -5.0), "inside": Vector2(-3.5, -4.0), "outside": Vector2(-3.5, -6.6)},
		{"id": "E", "pos": Vector2(8.0, 0.5), "inside": Vector2(7.0, 0.5), "outside": Vector2(9.6, 0.5)},
	]
	_scatter_rocks()
	_pick_pod_spots()
	_build_nav()


# ---------------------------------------------------------------- layout helpers

func _add_building(id: String, bname: String, c: Vector2, size: Vector2, door: String, door_w: float) -> void:
	var rect := Rect2(c - size * 0.5, size)
	var inner := rect.grow(-WALL_T)
	buildings[id] = {"center": c, "size": size, "door": door, "door_w": door_w, "name": bname, "rect": rect, "inner": inner}
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var t := WALL_T * 0.5
	# north (-z), south (+z), west (-x), east (+x)
	for side in ["n", "s", "w", "e"]:
		var horizontal: bool = side == "n" or side == "s"
		var a: Vector2
		var b: Vector2
		match side:
			"n": a = Vector2(c.x - hx, c.y - hz); b = Vector2(c.x + hx, c.y - hz)
			"s": a = Vector2(c.x - hx, c.y + hz); b = Vector2(c.x + hx, c.y + hz)
			"w": a = Vector2(c.x - hx, c.y - hz); b = Vector2(c.x - hx, c.y + hz)
			_: a = Vector2(c.x + hx, c.y - hz); b = Vector2(c.x + hx, c.y + hz)
		var segs: Array = []
		if side == door:
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			segs.append([a, mid - dir * door_w * 0.5])
			segs.append([mid + dir * door_w * 0.5, b])
		else:
			segs.append([a, b])
		for s in segs:
			var p0: Vector2 = s[0]
			var p1: Vector2 = s[1]
			var r: Rect2
			if horizontal:
				r = Rect2(Vector2(minf(p0.x, p1.x) - t, p0.y - t), Vector2(absf(p1.x - p0.x) + 2 * t, 2 * t))
			else:
				r = Rect2(Vector2(p0.x - t, minf(p0.y, p1.y) - t), Vector2(2 * t, absf(p1.y - p0.y) + 2 * t))
			walls.append(r)
	flats.append({"c": c, "r": size.length() * 0.5 + 4.0, "h": _raw_height(c.x, c.y)})


func door_outside(id: String, dist: float = 2.5) -> Vector2:
	var b: Dictionary = buildings[id]
	var c: Vector2 = b.center
	var size: Vector2 = b.size
	match String(b.door):
		"n": return c + Vector2(0, -size.y * 0.5 - dist)
		"s": return c + Vector2(0, size.y * 0.5 + dist)
		"w": return c + Vector2(-size.x * 0.5 - dist, 0)
		_: return c + Vector2(size.x * 0.5 + dist, 0)


func door_inside(id: String) -> Vector2:
	return door_outside(id, -1.6)


func _scatter_rocks() -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = 77
	var tries := 0
	while obstacles.size() < 95 and tries < 3000:
		tries += 1
		var p := Vector2(rr.randf_range(-205, 205), rr.randf_range(-205, 205))
		if p.length() < 34.0:
			continue
		if dist_to_crevasse(p) < 8.0:
			continue
		var ok := true
		for id in buildings:
			var b: Dictionary = buildings[id]
			if p.distance_to(b.center) < b.size.length() * 0.5 + 10.0:
				ok = false
				break
		if ok:
			for o in obstacles:
				if p.distance_to(o.pos) < float(o.r) + 9.0:
					ok = false
					break
		if not ok:
			continue
		var r := rr.randf_range(0.8, 2.3)
		obstacles.append({"pos": p, "r": r, "kind": "rock"})


func _clear_spot(p: Vector2, clearance: float) -> bool:
	if absf(p.x) > R.MAP_HALF - 15.0 or absf(p.y) > R.MAP_HALF - 15.0:
		return false
	for o in obstacles:
		if p.distance_to(o.pos) < float(o.r) + clearance:
			return false
	for id in buildings:
		var b: Dictionary = buildings[id]
		if p.distance_to(b.center) < b.size.length() * 0.5 + clearance + 6.0:
			return false
	return true


func _pick_pod_spots() -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = 4242
	var tries := 0
	while (pod_spots_south.size() < 14 or pod_spots_north.size() < 10 or mimic_spots.size() < 6) and tries < 6000:
		tries += 1
		var p := Vector2(rr.randf_range(-200, 200), rr.randf_range(-200, 200))
		if not _clear_spot(p, 4.0):
			continue
		var dc := dist_to_crevasse(p)
		var north := p.y < crevasse_z(p.x)
		var d0 := p.length()
		if not north and dc > 14.0 and d0 > 60.0 and d0 < 165.0 and pod_spots_south.size() < 14:
			if _far_from(p, pod_spots_south, 30.0):
				pod_spots_south.append(p)
		elif north and dc > 14.0 and d0 > 80.0 and d0 < 190.0 and pod_spots_north.size() < 10:
			if _far_from(p, pod_spots_north, 30.0):
				pod_spots_north.append(p)
		elif not north and dc > 7.0 and dc < 18.0 and d0 > 80.0 and mimic_spots.size() < 6:
			if _far_from(p, mimic_spots, 40.0):
				mimic_spots.append(p)


func _far_from(p: Vector2, arr: Array, d: float) -> bool:
	for q in arr:
		if p.distance_to(q) < d:
			return false
	return true


# ---------------------------------------------------------------- terrain

func _raw_height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 5.0 + detail.get_noise_2d(x, z) * 0.9
	h += clampf(-z - 70.0, 0.0, 120.0) * 0.05
	var d := Vector2(x + 132.0, z + 104.0).length()
	h += 5.0 * exp(-d * d / (2.0 * 30.0 * 30.0))
	return h


## Walkable surface height (crevasse ignored: the player can never stand inside it).
func height(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	var p := Vector2(x, z)
	for f in flats:
		var dist := p.distance_to(f.c)
		var r: float = f.r
		if dist < r + 8.0:
			var w := 1.0 - smoothstep(r, r + 8.0, dist)
			h = lerpf(h, float(f.h), w)
	return h


## Rendered ground height: walkable surface minus the crevasse gash.
func ground_height(x: float, z: float) -> float:
	var h := height(x, z)
	var p := Vector2(x, z)
	var dc := dist_to_crevasse(p)
	if dc < CREVASSE_HALF + 1.5:
		var depth := 9.0 * (1.0 - smoothstep(CREVASSE_HALF - 1.2, CREVASSE_HALF + 1.0, dc))
		depth *= smoothstep(BRIDGE_RADIUS - 1.0, BRIDGE_RADIUS + 1.5, p.distance_to(natural_bridge))
		h -= depth
	return h


func crevasse_z(x: float) -> float:
	for i in range(crevasse.size() - 1):
		var a := crevasse[i]
		var b := crevasse[i + 1]
		if x >= a.x and x <= b.x:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
	return crevasse[crevasse.size() - 1].y


func dist_to_crevasse(p: Vector2) -> float:
	var best := INF
	for i in range(crevasse.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, crevasse[i], crevasse[i + 1])
		best = minf(best, p.distance_to(q))
	return best


func on_bridge(p: Vector2) -> bool:
	if p.distance_to(natural_bridge) < BRIDGE_RADIUS:
		return true
	return bridge_placed and p.distance_to(shortcut_bridge) < BRIDGE_RADIUS


func in_crevasse(p: Vector2, margin: float = 0.3) -> bool:
	return dist_to_crevasse(p) < CREVASSE_HALF + margin and not on_bridge(p)


func north_of_crevasse(p: Vector2) -> bool:
	return p.y < crevasse_z(p.x)


# ---------------------------------------------------------------- collision & queries

func building_at(p: Vector2) -> String:
	for id in buildings:
		var inner: Rect2 = buildings[id].inner
		if inner.has_point(p):
			return id
	return ""


func move(p: Vector2, d: Vector2, radius: float) -> Vector2:
	var np := p + d
	if in_crevasse(np):
		var nx := p + Vector2(d.x, 0)
		var nz := p + Vector2(0, d.y)
		if not in_crevasse(nx):
			np = nx
		elif not in_crevasse(nz):
			np = nz
		else:
			np = p
	np = push_out(np, radius)
	np.x = clampf(np.x, -R.MAP_HALF + 4.0, R.MAP_HALF - 4.0)
	np.y = clampf(np.y, -R.MAP_HALF + 4.0, R.MAP_HALF - 4.0)
	return np


func push_out(p: Vector2, radius: float) -> Vector2:
	var q := p
	for _iter in 2:
		for w in walls:
			var g: Rect2 = (w as Rect2).grow(radius)
			if g.has_point(q):
				var dl := q.x - g.position.x
				var dr := g.end.x - q.x
				var du := q.y - g.position.y
				var dd := g.end.y - q.y
				var m := minf(minf(dl, dr), minf(du, dd))
				if m == dl: q.x = g.position.x - 0.001
				elif m == dr: q.x = g.end.x + 0.001
				elif m == du: q.y = g.position.y - 0.001
				else: q.y = g.end.y + 0.001
		for o in obstacles:
			var op: Vector2 = o.pos
			var rr: float = float(o.r) + radius
			var dv := q - op
			var dl2 := dv.length()
			if dl2 < rr:
				if dl2 < 0.0001:
					dv = Vector2(1, 0)
					dl2 = 1.0
				q = op + dv / dl2 * (rr + 0.001)
	return q


func segment_blocked(a: Vector2, b: Vector2) -> bool:
	var len := a.distance_to(b)
	var steps := int(ceil(len / 0.5))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / float(steps))
		for w in walls:
			if (w as Rect2).has_point(p):
				return true
	return false


# ---------------------------------------------------------------- navigation (used by the bot and tests)

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x + R.MAP_HALF)), int(floor(p.y + R.MAP_HALF)))


func _cell_pos(c: Vector2i) -> Vector2:
	return Vector2(c.x - R.MAP_HALF + 0.5, c.y - R.MAP_HALF + 0.5)


func _build_nav() -> void:
	var n := int(R.MAP_HALF * 2.0 / NAV_CELL)
	nav.region = Rect2i(0, 0, n, n)
	nav.cell_size = Vector2(NAV_CELL, NAV_CELL)
	nav.offset = Vector2(-R.MAP_HALF + 0.5, -R.MAP_HALF + 0.5)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	# map border
	nav.fill_solid_region(Rect2i(0, 0, n, 5))
	nav.fill_solid_region(Rect2i(0, n - 5, n, 5))
	nav.fill_solid_region(Rect2i(0, 0, 5, n))
	nav.fill_solid_region(Rect2i(n - 5, 0, 5, n))
	for w in walls:
		var g: Rect2 = (w as Rect2).grow(NAV_INFLATE)
		for i in range(int(floor(g.position.x + R.MAP_HALF)), int(ceil(g.end.x + R.MAP_HALF))):
			for j in range(int(floor(g.position.y + R.MAP_HALF)), int(ceil(g.end.y + R.MAP_HALF))):
				var c := Vector2i(i, j)
				if nav.is_in_boundsv(c) and g.has_point(_cell_pos(c)):
					nav.set_point_solid(c, true)
	for o in obstacles:
		var op: Vector2 = o.pos
		var rr: float = float(o.r) + 0.6
		for i in range(int(floor(op.x - rr + R.MAP_HALF)), int(ceil(op.x + rr + R.MAP_HALF)) + 1):
			for j in range(int(floor(op.y - rr + R.MAP_HALF)), int(ceil(op.y + rr + R.MAP_HALF)) + 1):
				var c := Vector2i(i, j)
				if nav.is_in_boundsv(c) and _cell_pos(c).distance_to(op) < rr:
					nav.set_point_solid(c, true)
	_mark_crevasse(Rect2(-R.MAP_HALF, -R.MAP_HALF, R.MAP_HALF * 2.0, R.MAP_HALF * 2.0))


func _mark_crevasse(area: Rect2) -> void:
	for k in range(crevasse.size() - 1):
		var a := crevasse[k]
		var b := crevasse[k + 1]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(CREVASSE_HALF + 2.0).intersection(area)
		for i in range(int(floor(box.position.x + R.MAP_HALF)), int(ceil(box.end.x + R.MAP_HALF))):
			for j in range(int(floor(box.position.y + R.MAP_HALF)), int(ceil(box.end.y + R.MAP_HALF))):
				var c := Vector2i(i, j)
				if not nav.is_in_boundsv(c):
					continue
				var p := _cell_pos(c)
				if dist_to_crevasse(p) < CREVASSE_HALF + 0.8:
					nav.set_point_solid(c, not on_bridge(p))


func set_bridge(placed: bool) -> void:
	bridge_placed = placed
	_mark_crevasse(Rect2(shortcut_bridge - Vector2(8, 8), Vector2(16, 16)))


func _nearest_open(c: Vector2i) -> Vector2i:
	if nav.is_in_boundsv(c) and not nav.is_point_solid(c):
		return c
	for r in range(1, 8):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if absi(dx) != r and absi(dz) != r:
					continue
				var q := c + Vector2i(dx, dz)
				if nav.is_in_boundsv(q) and not nav.is_point_solid(q):
					return q
	return c


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _nearest_open(_cell(from))
	var b := _nearest_open(_cell(to))
	return nav.get_point_path(a, b)


func path_length(from: Vector2, to: Vector2) -> float:
	var pts := find_path(from, to)
	if pts.size() == 0:
		return INF
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	return total
