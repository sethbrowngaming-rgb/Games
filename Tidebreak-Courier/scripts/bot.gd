extends RefCounted
## Autopilot captain. Used by the test suite and by the film director to sail the real sim.
## It trims the sail, steers around rocks, tacks against headwinds and slows for the pier.

const Rules = preload("res://scripts/rules.gd")

var phase: int = 0
var last_dest: String = ""
var last_sign: float = 0.0
var last_switch: float = -99.0
var steer_h: float = 0.0
var tick: int = 0
var salvage: bool = false
var heel_limit: float = 27.0
var force_dest: String = ""
var cruise_ease: float = 0.0      # extra deg of ease for a calmer ride in film shots
var dock_speed_ease: float = 1.0

func dest_for(sim) -> String:
	if force_dest != "":
		return force_dest
	var best: String = ""
	var bd: float = 1e9
	for c in sim.contracts:
		var d: float = sim.pos.distance_to(sim.world["ports"][c["to"]]["berth"])
		if d < bd:
			bd = d
			best = String(c["to"])
	if best == "":
		for p in Rules.port_ids():
			if p != sim.port_id:
				best = p
	return best

func think(sim) -> Dictionary:
	var inp: Dictionary = {"rudder": 0.0, "boom_delta": 0.0}
	if sim.mode != "voyage":
		return inp
	var dest: String = dest_for(sim)
	if dest != last_dest:
		last_dest = dest
		phase = 0
	var port: Dictionary = sim.world["ports"][dest]
	var berth: Vector2 = port["berth"]
	var approach: Vector2 = port["approach"]
	if phase == 0 and sim.pos.distance_to(approach) < 30.0:
		phase = 1
	if phase == 0 and sim.pos.distance_to(berth) < 70.0:
		phase = 1
	var wp: Vector2 = approach if phase == 0 else berth
	var d_berth: float = sim.pos.distance_to(berth)

	tick += 1
	if tick % 3 == 1:
		steer_h = _pick_heading(sim, wp)
	var e: float = angle_difference(sim.hdg, steer_h)
	inp["rudder"] = clampf(e * 2.2, -1.0, 1.0)

	# sail: sweet spot, eased when heeled hard, luffed when the pier is close
	var target_mag: float = sim.opt + cruise_ease
	var hl: float = absf(sim.heel)
	if hl > heel_limit:
		target_mag += (hl - heel_limit) * 1.3
	if hl > 45.0:
		target_mag += 25.0
	if phase == 1:
		var v_des: float = clampf((d_berth - 8.0) * 0.12 * dock_speed_ease + 0.9, 0.9, 5.5)
		if sim.speed > v_des:
			var fr: float = clampf((sim.speed - v_des) / 1.5, 0.0, 1.0)
			target_mag = lerpf(target_mag, Rules.MAX_BOOM, fr)
	target_mag = clampf(target_mag, 6.0, Rules.MAX_BOOM)
	var side: float = sim.side
	if sim.off_bow < Rules.NO_GO + 4.0:
		side = sign(sim.boom) if absf(sim.boom) > 1.0 else sim.side
	var want_boom: float = side * target_mag
	var rate: float = Rules.BOOM_RATE * Rules.STEP
	inp["boom_delta"] = clampf((want_boom - sim.boom) / rate, -1.0, 1.0)

	# bilge, patch kit and flare
	if sim.water > 6.0:
		inp["pump"] = true
	if sim.leaks > 0 and sim.patch_kits > 0 and (sim.speed < 3.5 or sim.water > 25.0):
		inp["patch"] = true
	if sim.in_fog and d_berth < 90.0 and sim.flares > 0 and sim.flare_t <= 0.0:
		inp["flare"] = true
	if sim.grounded:
		inp["winch"] = true
	if salvage:
		for w in sim.world["wrecks"]:
			if not w["looted"] and sim.pos.distance_to(w["pos"]) < sim.winch_r():
				inp["winch"] = true
	return inp

func _pick_heading(sim, wp: Vector2) -> float:
	var want: float = (wp - sim.pos).angle()
	var wind_dir: float = sim.wind_here.angle() if sim.wind_here.length() > 0.1 else sim.wind_dir_now
	var near: Array = []
	for s in sim.solids:
		var d: float = sim.pos.distance_to(s["pos"]) - float(s["r"])
		if d < 85.0:
			near.append(s)
	var shallows: Array = []
	for sc in sim.shallow_circles():
		if sim.pos.distance_to(sc["pos"]) < float(sc["r"]) + 85.0:
			if sc["port"] != "" and sim.pos.distance_to(sim.world["ports"][sc["port"]]["berth"]) < 60.0:
				continue
			shallows.append(sc)
	var hazards: Array = []
	for wp2 in sim.world["whirlpools"]:
		if sim.pos.distance_to(wp2["pos"]) < 110.0:
			hazards.append({"pos": wp2["pos"], "r": float(wp2["r"]) * 1.9})
	for lg in sim.logs:
		if sim.pos.distance_to(lg["pos"]) < 70.0:
			hazards.append({"pos": lg["pos"], "r": 7.0})
	var best_h: float = want
	var best_c: float = 1e9
	var offsets: Array = [0.0, 0.1, -0.1, 0.22, -0.22, 0.36, -0.36, 0.52, -0.52, 0.72, -0.72, 0.95, -0.95, 1.25, -1.25, 1.6, -1.6]
	for dh in offsets:
		var h: float = want + float(dh)
		var cost: float = absf(float(dh)) * 1.0
		var fwd: Vector2 = Vector2.from_angle(h)
		for i in range(1, 8):
			var p: Vector2 = sim.pos + fwd * (float(i) * 8.5)
			var w_i: float = 1.0 - float(i) / 9.0
			for s in near:
				var margin: float = 3.2 if s["kind"] == "post" else 9.0
				if p.distance_to(s["pos"]) < float(s["r"]) + margin:
					cost += 9.0 * w_i
			for sc in shallows:
				if p.distance_to(sc["pos"]) < float(sc["r"]) + 2.0:
					cost += 3.5 * w_i
			for hz in hazards:
				if p.distance_to(hz["pos"]) < float(hz["r"]) + 3.0:
					cost += 7.0 * w_i
		var ob: float = 180.0 - rad_to_deg(absf(angle_difference(h, wind_dir)))
		if ob < Rules.NO_GO + 7.0:
			cost += 14.0
		else:
			cost += (1.0 - Rules.polar(ob)) * 1.4
		var sgn: float = signf(float(dh))
		if sgn != 0.0 and last_sign != 0.0 and sgn != last_sign and sim.t - last_switch < 16.0:
			cost += 1.6
		if cost < best_c:
			best_c = cost
			best_h = h
	var chosen: float = signf(angle_difference(want, best_h))
	if chosen != 0.0 and chosen != last_sign:
		last_sign = chosen
		last_switch = sim.t
	return best_h
