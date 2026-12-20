extends RefCounted
## Procedural archipelago for Sector 1: Gull's Crest Lagoon. Same seed, same sea.

const Rules = preload("res://scripts/rules.gd")

static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var l2: float = ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var u: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * u)

static func generate(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var ports: Dictionary = {}
	var islands: Array = []
	var stacks: Array = []
	for id in Rules.port_ids():
		var p: Dictionary = Rules.PORTS[id]
		var c: Vector2 = p["island"]
		var r: float = p["r"]
		var pd: float = p["pier_dir"]
		var dir: Vector2 = Vector2.from_angle(pd)
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var shallow_r: float = r + 12.0
		var tip: Vector2 = c + dir * (shallow_r + 22.0)
		var posts: Array = []
		var d: float = r + 1.0
		while d <= shallow_r + 22.0:
			posts.append(c + dir * d)
			d += 6.5
		ports[id] = {
			"id": id, "name": p["name"], "island": c, "r": r, "pier_dir": pd, "dir": dir, "perp": perp,
			"tip": tip, "berth": tip + perp * 6.5 + dir * 1.5, "approach": tip + dir * 42.0 + perp * 14.0,
			"posts": posts, "shallow_r": shallow_r,
		}
		islands.append({"pos": c, "r": r, "shallow_r": shallow_r, "kind": "port", "port": id, "seed": rng.randi()})

	var ids: Array = Rules.port_ids()
	var routes: Array = []
	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			routes.append({"a": ports[ids[i]]["berth"], "b": ports[ids[j]]["berth"], "from": ids[i], "to": ids[j]})

	# satellite rocks around each port, kept out of the pier's approach cone
	for id in ids:
		var pd2: float = ports[id]["pier_dir"]
		var c2: Vector2 = ports[id]["island"]
		for k in range(14):
			if _count_near(islands, c2, 150.0) >= 5:
				break
			var ang: float = rng.randf_range(-PI, PI)
			if absf(angle_difference(pd2, ang)) < 1.0:
				continue
			var dist: float = rng.randf_range(78.0, 135.0)
			var rr: float = rng.randf_range(11.0, 20.0)
			var pos: Vector2 = c2 + Vector2.from_angle(ang) * dist
			if _free(islands, stacks, pos, rr + 14.0, ports, routes, 40.0):
				islands.append({"pos": pos, "r": rr, "shallow_r": rr * 1.15 + 7.0, "kind": "rock", "port": "", "seed": rng.randi()})

	# scattered islands
	for k in range(60):
		if islands.size() >= 17:
			break
		var rr2: float = rng.randf_range(12.0, 28.0)
		var pos2: Vector2 = Vector2(rng.randf_range(-Rules.HALF.x + 70.0, Rules.HALF.x - 70.0), rng.randf_range(-Rules.HALF.y + 70.0, Rules.HALF.y - 70.0))
		if _free(islands, stacks, pos2, rr2 + 18.0, ports, routes, rr2 + 60.0):
			islands.append({"pos": pos2, "r": rr2, "shallow_r": rr2 * 1.15 + 7.0, "kind": "rock", "port": "", "seed": rng.randi()})

	# slalom stacks near each route, offset so a straight line threads past them
	for rt in routes:
		var a: Vector2 = rt["a"]
		var b: Vector2 = rt["b"]
		var dirv: Vector2 = (b - a).normalized()
		var pv: Vector2 = Vector2(-dirv.y, dirv.x)
		for f in [0.30, 0.62]:
			var side: float = 1.0 if rng.randf() < 0.5 else -1.0
			var off: float = rng.randf_range(28.0, 46.0)
			var pos3: Vector2 = a.lerp(b, f) + pv * side * off
			var rr3: float = rng.randf_range(4.0, 6.5)
			if _free(islands, stacks, pos3, rr3 + 10.0, ports, [], 0.0):
				stacks.append({"pos": pos3, "r": rr3, "h": rng.randf_range(14.0, 26.0), "seed": rng.randi()})
	for k in range(40):
		if stacks.size() >= 16:
			break
		var rr4: float = rng.randf_range(3.5, 7.0)
		var pos4: Vector2 = Vector2(rng.randf_range(-Rules.HALF.x + 40.0, Rules.HALF.x - 40.0), rng.randf_range(-Rules.HALF.y + 40.0, Rules.HALF.y - 40.0))
		if _free(islands, stacks, pos4, rr4 + 22.0, ports, routes, rr4 + 44.0):
			stacks.append({"pos": pos4, "r": rr4, "h": rng.randf_range(12.0, 24.0), "seed": rng.randi()})

	# wrecks (each ringed by a shallow reef and guarded by crabs)
	var wrecks: Array = []
	var wr_specs: Array = [[0, 0.5, 105.0], [2, 0.5, -115.0], [1, 0.45, 120.0]]
	for spec in wr_specs:
		var rt2: Dictionary = routes[int(spec[0])]
		var a2: Vector2 = rt2["a"]
		var b2: Vector2 = rt2["b"]
		var dv: Vector2 = (b2 - a2).normalized()
		var pv2: Vector2 = Vector2(-dv.y, dv.x)
		var wp: Vector2 = a2.lerp(b2, float(spec[1])) + pv2 * float(spec[2])
		var tries: int = 0
		while not _free(islands, stacks, wp, 38.0, ports, [], 0.0) and tries < 20:
			wp += pv2 * 14.0
			tries += 1
		var crabs: Array = []
		for k in range(2):
			var ca: float = rng.randf_range(0.0, TAU)
			crabs.append({"home": wp + Vector2.from_angle(ca) * 5.0, "pos": wp + Vector2.from_angle(ca) * 5.0, "timer": 0.0, "tele": false})
		wrecks.append({"pos": wp, "reef_r": 26.0, "scrap": rng.randi_range(2, 4), "looted": false, "progress": 0.0, "crabs": crabs, "seed": rng.randi()})

	# whirlpools sit just off the straight lines
	var whirls: Array = []
	var wh_specs: Array = [[0, 0.46, -78.0, 17.0], [2, 0.55, 88.0, 20.0]]
	for spec2 in wh_specs:
		var rt3: Dictionary = routes[int(spec2[0])]
		var a3: Vector2 = rt3["a"]
		var b3: Vector2 = rt3["b"]
		var dv3: Vector2 = (b3 - a3).normalized()
		var pv3: Vector2 = Vector2(-dv3.y, dv3.x)
		whirls.append({"pos": a3.lerp(b3, float(spec2[1])) + pv3 * float(spec2[2]), "r": float(spec2[3])})

	var currents: Array = []
	var r0: Dictionary = routes[0]
	var r2: Dictionary = routes[2]
	var r1: Dictionary = routes[1]
	currents.append(_lane(r2["a"], r2["b"], 30.0, 46.0, 1.8))
	currents.append(_lane(r0["a"], r0["b"], -34.0, 44.0, 1.2))
	currents.append(_lane(r1["a"], r1["b"], 120.0, 52.0, -1.6))

	var floats: Array = []
	for k in range(30):
		if floats.size() >= 5:
			break
		var fp: Vector2 = Vector2(rng.randf_range(-Rules.HALF.x + 60.0, Rules.HALF.x - 60.0), rng.randf_range(-Rules.HALF.y + 60.0, Rules.HALF.y - 60.0))
		if _free(islands, stacks, fp, 30.0, ports, [], 0.0):
			floats.append({"pos": fp, "taken": false, "progress": 0.0})

	return {"seed": seed_value, "ports": ports, "islands": islands, "stacks": stacks, "wrecks": wrecks,
		"whirlpools": whirls, "currents": currents, "floats": floats, "routes": routes}

static func _lane(a: Vector2, b: Vector2, offset: float, width: float, vel: float) -> Dictionary:
	var dv: Vector2 = (b - a).normalized()
	var pv: Vector2 = Vector2(-dv.y, dv.x)
	return {"a": a + pv * offset, "b": b + pv * offset, "width": width, "vel": dv * vel}

static func _count_near(islands: Array, c: Vector2, rad: float) -> int:
	var n: int = 0
	for isl in islands:
		if c.distance_to(isl["pos"]) < rad:
			n += 1
	return n

static func _free(islands: Array, stacks: Array, pos: Vector2, rad: float, ports: Dictionary, routes: Array, route_clear: float) -> bool:
	if absf(pos.x) > Rules.HALF.x - 25.0 or absf(pos.y) > Rules.HALF.y - 25.0:
		return false
	for isl in islands:
		if pos.distance_to(isl["pos"]) < float(isl["r"]) + rad + 6.0:
			return false
	for st in stacks:
		if pos.distance_to(st["pos"]) < float(st["r"]) + rad:
			return false
	for id in ports:
		var pt: Dictionary = ports[id]
		if pos.distance_to(pt["approach"]) < 70.0 + rad * 0.5:
			return false
		if pos.distance_to(pt["berth"]) < 60.0 + rad * 0.5:
			return false
	for rt in routes:
		if seg_dist(pos, rt["a"], rt["b"]) < route_clear:
			return false
	return true

static func current_at(world: Dictionary, p: Vector2) -> Vector2:
	var v: Vector2 = Vector2.ZERO
	for ln in world["currents"]:
		var dd: float = seg_dist(p, ln["a"], ln["b"])
		var half: float = float(ln["width"]) * 0.5
		if dd < half:
			var k: float = 1.0 - smoothstep(half * 0.45, half, dd)
			v += (ln["vel"] as Vector2) * k
	return v
