extends RefCounted
## A simple autopilot. It follows the canyon centre-line to the nearest needed
## item, hovers, uses the claw, then rises. Used by the headless tests, and by the
## film director for the "bot flies the bell" shots.

const R = preload("res://scripts/rules.gd")


static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)


static func pick_target(sim) -> int:
	var need := {}
	for s in sim.targets_status():
		if int(s["have"]) < int(s["need"]):
			need[s["type"]] = true
	var best := -1
	var bd := 1e9
	for i in range(sim.items.size()):
		var it: Dictionary = sim.items[i]
		if it["taken"] or it["falling"]:
			continue
		if not need.has(it["type"]):
			continue
		var d: float = (it["pos"] as Vector3).distance_to(sim.pos)
		if d < bd:
			bd = d
			best = i
	return best


## mem: persistent dictionary owned by the caller.
static func think(sim, mem: Dictionary) -> Dictionary:
	var out := {"thrust": 0.0, "turn": 0.0, "ballast": 0.0, "aim_yaw": 0.0, "aim_pitch": 0.0, "actions": []}
	var w = sim.world
	var done: bool = sim.targets_done()
	var idx := -1
	if not done:
		idx = pick_target(sim)
	var goal := Vector3.ZERO
	var y_goal := -6.0
	var hover := false
	var item_pos := Vector3.ZERO
	if idx >= 0:
		item_pos = sim.items[idx]["pos"]
		var cx: float = w.center_x(item_pos.z)
		var toward := Vector3(cx - item_pos.x, 0.0, 0.0)
		if toward.length() < 0.5:
			toward = Vector3(1, 0, 0)
		goal = item_pos + toward.normalized() * 4.8
		y_goal = item_pos.y + 0.6
		var dz: float = absf(sim.pos.z - goal.z)
		if dz > 28.0 or absf(sim.pos.x - w.center_x(sim.pos.z)) > 26.0 and dz > 28.0:
			var zn: float = sim.pos.z + signf(goal.z - sim.pos.z) * 24.0
			goal = Vector3(w.center_x(zn), 0.0, zn)
			y_goal = w.floor_at(goal.x, goal.z) + 9.0
		else:
			hover = Vector2(sim.pos.x - goal.x, sim.pos.z - goal.z).length() < 3.2
	elif done:
		# climb out along the canyon
		var zc: float = maxf(0.0, sim.pos.z - 24.0)
		goal = Vector3(w.center_x(zc), 0.0, zc)
		y_goal = 5.0
		if sim.pos.z < 30.0:
			goal = sim.pos
			hover = true
	else:
		goal = sim.pos
		hover = true
	# heading
	var to := Vector3(goal.x - sim.pos.x, 0.0, goal.z - sim.pos.z)
	var want := atan2(to.x, to.z)
	if to.length() < 0.5:
		want = sim.heading
	# pillar avoidance
	var fwd: Vector3 = sim.forward()
	for p in w.pillars:
		var v := Vector3(float(p["x"]) - sim.pos.x, 0.0, float(p["z"]) - sim.pos.z)
		var along := v.dot(fwd)
		if along > 0.0 and along < 22.0 and sim.pos.y > float(p["base"]) - 3.0 and sim.pos.y < float(p["top"]) + 3.0:
			var lat := v.x * fwd.z - v.z * fwd.x
			if absf(lat) < float(p["r"]) + 6.5:
				want += (-1.0 if lat > 0.0 else 1.0) * 0.9
				break
	var err := wrap_angle(want - sim.heading)
	out["turn"] = clampf(err * 2.4, -1.0, 1.0)
	var dist_h := to.length()
	var thr := 1.0 if absf(err) < 0.45 else 0.0
	if hover or dist_h < 6.0:
		thr = clampf(dist_h * 0.12, 0.0, 0.5) if absf(err) < 0.6 else 0.0
	if sim.claw["active"]:
		thr = 0.0
		out["turn"] = 0.0
	if mem.get("stealth", false):
		thr = minf(thr, 0.45)
		if not mem.get("stealth_set", false):
			mem["stealth_set"] = true
			out["actions"].append("b1")
			out["actions"].append("b2")
	out["thrust"] = thr
	# depth control via ballast
	var ahead: Vector3 = sim.pos + fwd * 16.0
	var fl: float = w.floor_at(ahead.x, ahead.z)
	var yg := y_goal
	if idx >= 0 and not hover:
		yg = maxf(y_goal, fl + 6.0)
	var fl_here: float = w.floor_at(sim.pos.x, sim.pos.z)
	yg = maxf(yg, fl_here + 4.5) if not (idx >= 0 and hover) else yg
	yg = minf(yg, -4.0) if not done else yg
	var vy_des := clampf((yg - sim.pos.y) * 0.35, -2.2, 2.2)
	var cw: float = sim.cargo_weight()
	var nleaks: float = float(sim.leaks.size())
	var b_eq: float = 0.5 + cw * R.CARGO_ACC / (2.0 * R.BALLAST_ACC) + nleaks * 0.08 / (2.0 * R.BALLAST_ACC)
	var vy_now: float = sim.vel.y
	var b_t: float = clampf(b_eq + (vy_des - vy_now) * 0.22, 0.0, 1.0)
	if done:
		b_t = 1.0
	out["ballast"] = clampf((b_t - sim.ballast) * 8.0, -1.0, 1.0)
	# aim at the item and use the claw
	if idx >= 0:
		var iv: Vector3 = item_pos - sim.pos
		var bearing := atan2(iv.x, iv.z)
		out["aim_yaw"] = clampf(wrap_angle(bearing - sim.heading), -R.AIM_YAW_MAX, R.AIM_YAW_MAX)
		out["aim_pitch"] = clampf(atan2(iv.y, Vector2(iv.x, iv.z).length()), -R.AIM_PITCH_MAX, R.AIM_PITCH_MAX)
		if iv.length() < 6.3 and not sim.claw["active"] and sim.cargo.size() < R.MAX_CARGO and mem.get("claw_cd", 0.0) <= 0.0:
			out["actions"].append("claw")
			mem["claw_cd"] = 1.0
	mem["claw_cd"] = maxf(0.0, float(mem.get("claw_cd", 0.0)) - 1.0 / 60.0)
	# keep the sonar off the critical path; narrow ping now and then
	return out
