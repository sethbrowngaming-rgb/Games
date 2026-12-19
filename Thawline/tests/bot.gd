extends RefCounted
## A simple autopilot. Used by the tests (balance check) and by the film director for footage.
## think(sim, mem) -> the same input dict the player produces.

const R = preload("res://scripts/rules.gd")


static func _dxz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _toward(from: Vector3, to: Vector3) -> Vector3:
	var v := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if v.length() < 0.01:
		return Vector3.ZERO
	return v.normalized()


## Bend a heading around crevasses.
static func _steer(s, p: Vector3, dir: Vector3) -> Vector3:
	var out := dir
	for c in s.world.crevasses:
		var cp: Vector3 = c["pos"]
		var r: float = c["r"]
		var v := Vector3(cp.x - p.x, 0.0, cp.z - p.z)
		var d := v.length()
		if d < r + 7.0 and d > 0.1 and out.dot(v / d) > 0.2:
			var tang := Vector3(-v.z, 0.0, v.x) / d
			if tang.dot(out) < 0.0:
				tang = -tang
			out = (out + tang * 2.2).normalized()
	return out


static func think(s, m: Dictionary) -> Dictionary:
	var inp := {"move": Vector3.ZERO, "run": false, "drill": false, "actions": []}
	var acts: Array = inp["actions"]
	var p: Vector3 = s.pos
	var rig: Vector3 = s.world.rig_pos
	var hatch: Vector3 = s.world.hatch_pos()
	var dt := 1.0 / 60.0
	m["t"] = float(m.get("t", 0.0)) + dt
	m["thump_t"] = float(m.get("thump_t", 0.0)) - dt
	m["flare_t"] = float(m.get("flare_t", 0.0)) - dt
	m["use_t"] = float(m.get("use_t", 0.0)) - dt

	# the relay terminal
	if s.relay_open:
		if s.data >= R.DATA_NEEDED:
			acts.append("buy_power")
		else:
			acts.append("close")
		return inp

	# the nearest awake Echo
	var threat = null
	var td := 99.0
	for e in s.echoes:
		if e.state == "stunned" or e.state == "fade":
			continue
		var d := _dxz(e.pos, p)
		if d < td:
			td = d
			threat = e
	if threat != null and td < 9.5 and s.flares > 0 and m["flare_t"] <= 0.0:
		s.facing = atan2(threat.pos.x - p.x, threat.pos.z - p.z)
		acts.append("flare")
		m["flare_t"] = 3.0

	# the shroud, when we are home
	if s.near_rig():
		if s.res > 62.0 and not s.shroud:
			acts.append("shroud")
		elif s.shroud and (s.res < 22.0 or s.body < 50.0):
			acts.append("shroud")

	# where to go
	var goal := rig
	var mode := "idle"
	var want_storm_wait: bool = (s.storm > 0.2 or s.storm_next_in() < 10.0) and s.carry < 0 and s.fuel > 8.0
	if s.body < 36.0 and s.fuel > 6.0:
		m["warm"] = true
	if m.get("warm", false) and (s.body >= 80.0 or s.fuel <= 1.0):
		m["warm"] = false
	if m.get("warm", false) or want_storm_wait:
		goal = rig + _toward(rig, p) * 3.6
		mode = "wait"
	elif s.carry >= 0:
		goal = hatch
		mode = "feed"
	elif s.data >= R.DATA_NEEDED:
		goal = s.world.relay_pos
		mode = "relay"
	else:
		var tgt = null
		var best := 99999.0
		for c in s.cores:
			if c.state != "buried":
				continue
			var d2 := _dxz(c.pos, p)
			var score: float = d2 + (28.0 if c.kind == "volatile" else 0.0) + (0.0 if c.box else 12.0)
			if score < best:
				best = score
				tgt = c
		if tgt != null:
			goal = tgt.pos
			mode = "drill"
			if m["thump_t"] <= 0.0 and s.thump_cd <= 0.0 and _dxz(p, goal) > 14.0:
				acts.append("thump")
				m["thump_t"] = 11.0

	var gd := _dxz(p, goal)
	match mode:
		"feed":
			if gd < 1.9:
				if m["use_t"] <= 0.0:
					acts.append("use")
					m["use_t"] = 0.5
				return inp
		"relay":
			if gd < 2.6:
				if m["use_t"] <= 0.0:
					acts.append("use")
					m["use_t"] = 0.6
				return inp
		"drill":
			if gd < 1.8:
				inp["drill"] = true
				return inp
		"wait", "idle":
			if gd < 1.2:
				return inp
	var dir := _steer(s, p, _toward(p, goal))
	# walk around an Echo that is in the way; run from a Frost-Walker
	if threat != null and td < 8.0:
		var away := _toward(threat.pos, p)
		var w := 2.6 if threat.kind == "walker" else 1.3
		if dir.dot(_toward(p, threat.pos)) > -0.2:
			dir = (dir + away * w).normalized()
	inp["move"] = dir
	inp["run"] = s.stamina > 30.0 and s.body > 28.0
	return inp
