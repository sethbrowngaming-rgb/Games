extends RefCounted
## Tidebreak Courier simulation. Pure logic, stepped at 30 Hz with an input dictionary.
## Input keys: rudder (-1..1), boom_delta (-1..1), boom_set (deg, optional), ballast_delta,
## pump, patch, winch, flare (bool, edge handled here)

const Rules = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")

var seed_value: int = 1
var rng := RandomNumberGenerator.new()
var world: Dictionary = {}
var solids: Array = []
var mode: String = "port"          # port | voyage | result | failed
var port_id: String = "gulls_crest"
var origin_port: String = "gulls_crest"
var t: float = 0.0
var idle_t: float = 0.0
var events: Array = []
var last_result: Dictionary = {}
var fail_reason: String = ""
var assist: bool = true

# economy / progress
var brass: int = 60
var scrap: int = 0
var upgrades: Dictionary = {}
var voyages_done: int = 0
var beacons_lit: int = 0
var logbook: Dictionary = {"islands": {}, "best": {}, "deliveries": 0}
var offers: Array = []
var contracts: Array = []
var crates: Array = []
var next_id: int = 1
var demand: Dictionary = {}

# cargo balance
var cargo_mass: float = 0.0
var lat_bias: float = 0.0
var long_bias: float = 0.0
var cog_h: float = 0.0

# weather
var season_idx: int = 0
var wind_base_dir: float = 0.5
var wind_base_spd: float = 5.0
var wind_dir_now: float = 0.5
var wind_spd_now: float = 5.0
var wind_here: Vector2 = Vector2.ZERO
var squalls: Array = []
var fogs: Array = []
var logs: Array = []
var wave_s: float = 0.0
var pressure: float = 1013.0
var pressure_trend: float = 0.0
var squall_near: float = 9999.0
var squall_bearing: float = 0.0
var squall_k_here: float = 0.0
var in_fog: bool = false
var sheltered: bool = false

# boat
var pos: Vector2 = Vector2.ZERO
var hdg: float = 0.0
var speed: float = 0.0
var boom: float = 0.0
var rudder: float = 0.0
var heel: float = 0.0
var heel_v: float = 0.0
var ballast: float = 0.3
var water: float = 0.0
var hull: float = 100.0
var leaks: int = 0
var patch_kits: int = 3
var flares: int = 3
var leeches: int = 0
var off_bow: float = 90.0
var side: float = 1.0
var opt: float = 30.0
var eff: float = 0.0
var sail_state: String = "irons"
var assist_on: bool = false
var manual_t: float = 0.0
var momentum: float = 0.0

# timers and flags
var chain: int = 0
var max_chain: int = 0
var chain_t: float = 0.0
var chain_cd: float = 0.0
var drift_charge: float = 0.0
var drift_boost: float = 0.0
var drift_boost_t: float = 0.0
var capsize_t: float = 0.0
var shift_t: float = 0.0
var shift_cd: float = 0.0
var slam_timer: float = 3.0
var slam_flash: float = 0.0
var bump_cd: float = 0.0
var since_bump: float = 99.0
var sink_t: float = 0.0
var grounded: bool = false
var grounded_t: float = 0.0
var dock_t: float = 0.0
var dock_entry_speed: float = 99.0
var left_origin: bool = false
var patch_t: float = 0.0
var flare_t: float = 0.0
var flare_cd: float = 0.0
var flare_pressed: bool = false
var winching: bool = false
var winch_progress: float = 0.0
var winch_hint: String = ""
var dock_hint: String = ""
var leech_t: float = 0.0
var bound_cd: float = 0.0
var pumping: bool = false
var patching: bool = false
var drifting: bool = false
var voyage_t_total: float = 0.0
var stats: Dictionary = {"slams": 0, "bumps": 0, "shifts": 0, "logs": 0, "crab_bites": 0, "salvage": 0, "drifts": 0}

func _init(seed_in: int = 1) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	world = World.generate(seed_in)
	_build_solids()
	_refresh_demand()
	_enter_port("gulls_crest")

func _build_solids() -> void:
	solids = []
	for isl in world["islands"]:
		solids.append({"pos": isl["pos"], "r": float(isl["r"]), "kind": "island"})
	for st in world["stacks"]:
		solids.append({"pos": st["pos"], "r": float(st["r"]), "kind": "stack"})
	for id in world["ports"]:
		for p in world["ports"][id]["posts"]:
			if (p as Vector2).distance_to(world["ports"][id]["island"]) > float(world["ports"][id]["r"]) + 3.0:
				solids.append({"pos": p, "r": 1.4, "kind": "post"})

func push_event(kind: String, text: String) -> void:
	events.append({"kind": kind, "text": text, "t": t})

func take_events() -> Array:
	var e: Array = events
	events = []
	return e

# ------------------------------------------------------------------ port side

func port() -> Dictionary:
	return world["ports"][port_id]

func _enter_port(id: String) -> void:
	port_id = id
	var pt: Dictionary = world["ports"][id]
	pos = pt["berth"]
	hdg = float(pt["pier_dir"]) + 0.35
	speed = 0.0
	boom = 0.0
	rudder = 0.0
	heel = 0.0
	heel_v = 0.0
	water = 0.0
	leeches = 0
	grounded = false
	dock_t = 0.0
	winching = false
	capsize_t = 0.0
	logbook["islands"][id] = true
	_gen_offers()
	_recalc_cargo()

func _slots_unlocked() -> int:
	return 12 if has_up("big_bay") else 6

func has_up(id: String) -> bool:
	return bool(upgrades.get(id, false))

func flares_max() -> int:
	return Rules.FLARE_BASE + (2 if has_up("flare_rack") else 0)

func winch_r() -> float:
	return Rules.WINCH_R + (8.0 if has_up("long_winch") else 0.0)

func heel_mod() -> float:
	var m: float = 1.0
	if has_up("keel_weights"):
		m *= 0.75
	if has_up("storm_sail"):
		m *= 0.80
	return m

func speed_mod() -> float:
	return 1.06 if has_up("storm_sail") else 1.0

func _refresh_demand() -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed_value * 31 + voyages_done * 7 + 5
	demand = {}
	for id in Rules.port_ids():
		var d: Dictionary = {}
		for kind in ["medicine", "glass", "gears", "oil", "lenses"]:
			var roll: float = rr.randf()
			d[kind] = 2.0 if roll < 0.10 else (1.5 if roll < 0.30 else 1.0)
		demand[id] = d
	if voyages_done == 0:
		demand["kettle_cove"]["medicine"] = 1.5

func _gen_offers() -> void:
	offers = []
	var rr := RandomNumberGenerator.new()
	rr.seed = seed_value * 977 + voyages_done * 31 + (port_id.hash() % 1000)
	if port_id == "gulls_crest" and voyages_done == 0 and int(logbook["deliveries"]) == 0:
		offers.append(_make_contract("medicine", 1, "gulls_crest", "kettle_cove", false))
		offers.append(_make_contract("gears", 1, "gulls_crest", "kettle_cove", false))
		offers.append(_make_contract("oil", 2, "gulls_crest", "highspire", false))
		return
	if beacons_lit == 0 and voyages_done >= 1 and port_id != "highspire":
		offers.append(_make_contract("lenses", 2, port_id, "highspire", true))
	var dests: Array = []
	for p in Rules.port_ids():
		if p != port_id:
			dests.append(p)
	var kinds: Array = ["medicine", "glass", "gears", "oil"]
	var tries: int = 0
	while offers.size() < 3 and tries < 12:
		tries += 1
		var dest: String = dests[rr.randi() % dests.size()]
		var kind: String = kinds[rr.randi() % kinds.size()]
		var dup: bool = false
		for o in offers:
			if o["kind"] == kind and o["to"] == dest:
				dup = true
		if not dup:
			offers.append(_make_contract(kind, rr.randi_range(1, 2), port_id, dest, false))

func _make_contract(kind: String, count: int, from_id: String, to_id: String, main: bool) -> Dictionary:
	var a: Vector2 = world["ports"][from_id]["berth"]
	var b: Vector2 = world["ports"][to_id]["berth"]
	var dist: float = a.distance_to(b)
	var info: Dictionary = Rules.CARGO[kind]
	var mult: float = float(demand.get(to_id, {}).get(kind, 1.0))
	var base: float = dist * 0.13 * float(info["pay"]) * pow(float(count), 0.85)
	if main:
		base *= 1.6
	var c: Dictionary = {
		"id": next_id, "kind": kind, "count": count, "from": from_id, "to": to_id, "dist": dist,
		"window": dist / 4.0 + 62.0 + 8.0 * count, "pay": int(round(base * mult)), "mult": mult, "main": main,
		"t_left": 0.0, "accepted": false,
	}
	next_id += 1
	return c

func contract_by_id(id: int) -> Dictionary:
	for c in contracts:
		if int(c["id"]) == id:
			return c
	return {}

func accept_offer(i: int) -> bool:
	if mode != "port" or i < 0 or i >= offers.size():
		return false
	if contracts.size() >= 3:
		return false
	var c: Dictionary = offers[i]
	if crates.size() + int(c["count"]) > _slots_unlocked():
		return false
	offers.remove_at(i)
	c["accepted"] = true
	c["t_left"] = float(c["window"])
	contracts.append(c)
	var info: Dictionary = Rules.CARGO[c["kind"]]
	for k in range(int(c["count"])):
		crates.append({"kind": c["kind"], "contract": int(c["id"]), "mass": float(info["mass"]), "frag": float(info["frag"]), "integ": 100.0, "slot": -1, "value": 0})
	auto_stow()
	return true

func drop_contract(id: int) -> bool:
	if mode != "port":
		return false
	for i in range(contracts.size()):
		if int(contracts[i]["id"]) == id:
			var c: Dictionary = contracts[i]
			contracts.remove_at(i)
			var keep: Array = []
			for cr in crates:
				if int(cr["contract"]) != id:
					keep.append(cr)
			crates = keep
			c["accepted"] = false
			offers.append(c)
			_recalc_cargo()
			return true
	return false

func slot_owner(slot: int) -> int:
	for i in range(crates.size()):
		if int(crates[i]["slot"]) == slot:
			return i
	return -1

func slot_allowed(slot: int) -> bool:
	if slot < 0 or slot >= _slots_unlocked():
		return false
	if slot >= 6 and slot_owner(slot - 6) < 0:
		return false
	return true

func auto_stow() -> void:
	for cr in crates:
		cr["slot"] = -1
	var order: Array = []
	for i in range(crates.size()):
		order.append(i)
	order.sort_custom(func(a, b): return float(crates[a]["mass"]) > float(crates[b]["mass"]))
	for ci in order:
		for s in Rules.STOW_ORDER:
			if slot_owner(int(s)) < 0 and slot_allowed(int(s)):
				crates[ci]["slot"] = int(s)
				break
	_recalc_cargo()

func move_crate(ci: int, slot: int) -> bool:
	if ci < 0 or ci >= crates.size():
		return false
	var cur: int = int(crates[ci]["slot"])
	if slot == cur:
		return true
	if slot >= 0:
		if slot_owner(slot) >= 0 or not slot_allowed(slot):
			return false
	if cur >= 0 and cur < 6 and slot_owner(cur + 6) >= 0 and (slot < 0 or slot != cur + 6):
		return false
	crates[ci]["slot"] = slot
	_recalc_cargo()
	return true

func _recalc_cargo() -> void:
	var m: float = 0.0
	var lat: float = 0.0
	var lon: float = 0.0
	var hh: float = 0.0
	for cr in crates:
		var s: int = int(cr["slot"])
		if s < 0:
			continue
		var sl: Dictionary = Rules.SLOTS[s]
		var mass: float = float(cr["mass"])
		m += mass
		lat += mass * float(sl["lat"]) * 2.0
		lon += mass * float(sl["long"])
		hh += mass * float(sl["lvl"])
	cargo_mass = m
	var norm: float = m + 60.0
	lat_bias = lat / norm
	long_bias = lon / norm
	cog_h = hh / norm * 1.7

func set_ballast(v: float) -> void:
	ballast = clampf(v, 0.0, 1.0)

func can_afford(id: String) -> bool:
	var u: Dictionary = Rules.UPGRADES[id]
	return brass >= int(u["brass"]) and scrap >= int(u["scrap"]) and not has_up(id)

func buy_upgrade(id: String) -> bool:
	if mode != "port" or not Rules.UPGRADES.has(id) or not can_afford(id):
		return false
	var u: Dictionary = Rules.UPGRADES[id]
	brass -= int(u["brass"])
	scrap -= int(u["scrap"])
	upgrades[id] = true
	if id == "flare_rack":
		flares = flares_max()
	push_event("upgrade", "%s bolted on." % u["name"])
	return true

func repair_cost() -> int:
	return int(ceil((100.0 - hull) * Rules.SHELL_PER_REPAIR)) + leaks * 8

func repair_hull() -> bool:
	var c: int = repair_cost()
	if mode != "port" or c <= 0 or brass < c:
		return false
	brass -= c
	hull = 100.0
	leaks = 0
	push_event("repair", "Hull patched and caulked for %d brass." % c)
	return true

func buy_supplies() -> bool:
	if mode != "port" or brass < 20 or (patch_kits >= 5 and flares >= flares_max()):
		return false
	brass -= 20
	patch_kits = 5
	flares = flares_max()
	return true

func depart() -> bool:
	if mode != "port":
		return false
	for cr in crates:
		if int(cr["slot"]) < 0:
			auto_stow()
			break
	season_idx = int(Rules.SEASON_ORDER[voyages_done % Rules.SEASON_ORDER.size()])
	origin_port = port_id
	_start_voyage()
	return true

func continue_from_result() -> void:
	if mode == "result":
		mode = "port"
		_gen_offers()

# ------------------------------------------------------------------ voyage setup

func _destinations() -> Array:
	var d: Array = []
	for c in contracts:
		if not d.has(c["to"]):
			d.append(c["to"])
	if d.is_empty():
		for p in Rules.port_ids():
			if p != port_id:
				d.append(p)
	return d

func _start_voyage() -> void:
	mode = "voyage"
	t = 0.0
	var S: Dictionary = Rules.SEASONS[season_idx]
	wind_base_dir = float(S["dir"]) + rng.randf_range(-0.10, 0.10)
	wind_base_spd = float(S["spd"]) + rng.randf_range(-0.5, 0.5)
	wind_dir_now = wind_base_dir
	wind_spd_now = wind_base_spd
	var pt: Dictionary = world["ports"][port_id]
	pos = pt["berth"]
	hdg = float(pt["pier_dir"]) + 0.35
	speed = 0.0
	boom = 0.0
	rudder = 0.0
	heel = 0.0
	heel_v = 0.0
	chain = 0
	max_chain = 0
	chain_t = 0.0
	capsize_t = 0.0
	sink_t = 0.0
	dock_t = 0.0
	flare_t = 0.0
	winch_progress = 0.0
	grounded = false
	since_bump = 99.0
	dock_entry_speed = 99.0
	left_origin = false
	stats = {"slams": 0, "bumps": 0, "shifts": 0, "logs": 0, "crab_bites": 0, "salvage": 0, "drifts": 0}
	var dests: Array = _destinations()
	var target: Vector2 = world["ports"][dests[0]]["berth"]
	var dv: Vector2 = (target - pos).normalized()
	var pv: Vector2 = Vector2(-dv.y, dv.x)
	squalls = []
	for i in range(int(S["squalls"])):
		var f: float = rng.randf_range(0.30, 0.75)
		var lateral: float = rng.randf_range(80.0, 170.0) * (1.0 if i % 2 == 0 else -1.0)
		squalls.append({
			"pos": pos.lerp(target, f) + pv * lateral, "vel": Vector2.from_angle(wind_dir_now) * 1.0,
			"r": float(S["sq_r"]) * rng.randf_range(0.85, 1.15), "str": float(S["sq_str"]) * rng.randf_range(0.9, 1.1),
			"phase": rng.randf_range(0.0, TAU),
		})
	fogs = []
	for i in range(int(S["fogs"])):
		fogs.append({"pos": target.lerp(pos, rng.randf_range(0.04, 0.22)) + pv * rng.randf_range(-70.0, 70.0), "r": rng.randf_range(52.0, 78.0), "vel": Vector2.from_angle(wind_dir_now) * 0.5})
	logs = []
	for i in range(int(S["logs"])):
		logs.append(_new_log(pos, target, dv, pv, rng.randf_range(0.18, 0.92), rng.randf_range(-34.0, 34.0)))
	# wrecks and floats respawn each voyage
	for w in world["wrecks"]:
		w["looted"] = false
		w["progress"] = 0.0
	for fl in world["floats"]:
		fl["taken"] = false
		fl["progress"] = 0.0
	_recalc_cargo()
	push_event("season", "%s. %s" % [S["name"], "Fair wind to the pier." if season_idx == 0 else "Watch the barometer."])

func _new_log(a: Vector2, b: Vector2, dv: Vector2, pv: Vector2, f: float, off: float) -> Dictionary:
	return {"pos": a.lerp(b, f) + pv * off, "vel": Vector2.from_angle(rng.randf_range(0.0, TAU)) * 0.25, "len": rng.randf_range(5.0, 8.5), "ang": rng.randf_range(0.0, TAU)}

# ------------------------------------------------------------------ weather queries

func gust_at(p: Vector2, tt: float) -> float:
	var d: Vector2 = Vector2.from_angle(wind_dir_now)
	var along: float = p.dot(d)
	var across: float = p.dot(Vector2(-d.y, d.x))
	var g1: float = sin(along * 0.011 - tt * wind_spd_now * 0.045 + 1.3) * sin(across * 0.017 + tt * 0.05)
	var g2: float = sin(along * 0.023 - tt * wind_spd_now * 0.06)
	var amp: float = float(Rules.SEASONS[season_idx]["gust"])
	return clampf(0.55 * g1 + 0.25 * g2, -0.6, 0.9) * amp

func wind_at(p: Vector2, shelter: float = 1.0) -> Vector2:
	var spd: float = wind_spd_now * (1.0 + gust_at(p, t))
	var w: Vector2 = Vector2.from_angle(wind_dir_now) * spd
	for s in squalls:
		var d: float = p.distance_to(s["pos"])
		if d < float(s["r"]):
			var k: float = (1.0 - smoothstep(float(s["r"]) * 0.5, float(s["r"]), d)) * float(s["str"]) * shelter
			var ang: float = (p - (s["pos"] as Vector2)).angle()
			var rev: Vector2 = Vector2.from_angle(wind_dir_now + PI * 0.8 + 0.6 * sin(ang * 2.0 + float(s["phase"]))) * spd * 1.35
			w = w.lerp(rev, clampf(k, 0.0, 1.0))
	return w

func squall_k(p: Vector2, shelter: float = 1.0) -> float:
	var best: float = 0.0
	for s in squalls:
		var d: float = p.distance_to(s["pos"])
		if d < float(s["r"]):
			best = maxf(best, (1.0 - smoothstep(float(s["r"]) * 0.5, float(s["r"]), d)) * float(s["str"]) * shelter)
	return best

func _shelter(p: Vector2) -> float:
	sheltered = false
	if squalls.is_empty():
		return 1.0
	var nearest: Dictionary = squalls[0]
	var nd: float = 1e9
	for s in squalls:
		var d: float = p.distance_to(s["pos"])
		if d < nd:
			nd = d
			nearest = s
	var toward: Vector2 = ((nearest["pos"] as Vector2) - p).normalized()
	for st in world["stacks"]:
		var sv: Vector2 = (st["pos"] as Vector2) - p
		var sd: float = sv.length()
		if sd < 36.0 and sd > float(st["r"]) and sv.normalized().dot(toward) > 0.82:
			sheltered = true
			return 0.3
	return 1.0

func current_at(p: Vector2) -> Vector2:
	return World.current_at(world, p)

# ------------------------------------------------------------------ main step

func step(inp: Dictionary) -> void:
	if mode != "voyage":
		idle_t += Rules.STEP
		return
	var dt: float = Rules.STEP
	t += dt
	voyage_t_total += dt
	slam_flash = maxf(0.0, slam_flash - dt * 2.0)
	bump_cd = maxf(0.0, bump_cd - dt)
	since_bump += dt
	shift_cd = maxf(0.0, shift_cd - dt)
	flare_cd = maxf(0.0, flare_cd - dt)
	flare_t = maxf(0.0, flare_t - dt)
	bound_cd = maxf(0.0, bound_cd - dt)
	_update_world(dt)
	for c in contracts:
		c["t_left"] = float(c["t_left"]) - dt

	var sh: float = _shelter(pos)
	var w: Vector2 = wind_at(pos, sh)
	wind_here = w
	var wspd: float = w.length()
	var wdir: float = w.angle()
	squall_k_here = squall_k(pos, sh)
	wave_s = clampf((wspd - 4.0) / 9.0 + 0.9 * squall_k_here, 0.0, 1.4)

	# ---- inputs
	var manual: bool = false
	if inp.has("boom_set"):
		boom = clampf(float(inp["boom_set"]), -Rules.MAX_BOOM, Rules.MAX_BOOM)
		manual = true
	var bd: float = float(inp.get("boom_delta", 0.0))
	if absf(bd) > 0.01:
		boom = clampf(boom + bd * Rules.BOOM_RATE * dt, -Rules.MAX_BOOM, Rules.MAX_BOOM)
		manual = true
	manual_t = 0.6 if manual else maxf(0.0, manual_t - dt)
	var bl: float = float(inp.get("ballast_delta", 0.0))
	if absf(bl) > 0.01:
		ballast = clampf(ballast + bl * 0.25 * dt, 0.0, 1.0)
	var rudder_in: float = clampf(float(inp.get("rudder", 0.0)), -1.0, 1.0)
	rudder += clampf(rudder_in - rudder, -Rules.RUDDER_RATE * dt, Rules.RUDDER_RATE * dt)

	# ---- sail geometry
	var rel_to: float = angle_difference(hdg, wdir)
	off_bow = 180.0 - rad_to_deg(absf(rel_to))
	side = 1.0 if sin(rel_to) >= 0.0 else -1.0
	opt = Rules.opt_boom(off_bow)
	assist_on = assist and manual_t <= 0.0
	if assist_on:
		boom = move_toward(boom, side * opt, Rules.BOOM_RATE * 0.55 * dt)
	var bsign: float = boom * side
	eff = 0.0
	sail_state = "drawing"
	if off_bow < Rules.NO_GO:
		sail_state = "irons"
	elif bsign < 2.0:
		sail_state = "backwinded"
	else:
		var diff: float = bsign - opt
		var width: float = 26.0 if diff > 0.0 else 22.0
		eff = clampf(1.0 - (diff / width) * (diff / width), 0.0, 1.0)
		if assist_on:
			eff = minf(eff, 0.93)
		if diff > 12.0:
			sail_state = "luffing"
		elif diff < -10.0:
			sail_state = "overtrimmed"

	# ---- gust chain
	chain_cd = maxf(0.0, chain_cd - dt)
	if chain_t > 0.0:
		chain_t -= dt
		if chain_t <= 0.0:
			chain = 0
	if wspd > wind_spd_now * 1.14 and eff > 0.8 and chain_cd <= 0.0 and squall_k_here < 0.3:
		chain = mini(chain + 1, 5)
		max_chain = maxi(max_chain, chain)
		chain_cd = 4.0
		chain_t = 11.0
		push_event("chain", "Gust boost x%d" % chain)

	# ---- speed
	var mass_total: float = 55.0 + cargo_mass + ballast * 28.0 + water * 0.6 + leeches * 3.0 + (10.0 if has_up("keel_weights") else 0.0)
	var drag: float = 1.0 + 0.035 * leeches + (0.0 if water < 40.0 else 0.4 * (water - 40.0) / 60.0)
	var pol: float = Rules.polar(off_bow)
	var tgt: float = wspd * Rules.SPEED_K * pol * eff * (1.0 + 0.03 * chain) * speed_mod() / drag * (1.0 - 0.10 * ballast)
	if sail_state == "backwinded":
		tgt = -0.5
	if absf(heel) > 30.0:
		tgt *= maxf(0.5, 1.0 - 0.012 * (absf(heel) - 30.0))
	if drift_boost_t > 0.0:
		drift_boost_t -= dt
		tgt += drift_boost
	var in_shallow: bool = _in_shallow()
	if in_shallow and not grounded:
		tgt *= 0.45
	var tau: float = (1.2 + mass_total / 70.0) if tgt > speed else 1.6
	speed += (tgt - speed) * (1.0 - exp(-dt / tau))

	# ---- heel
	var g: float = clampf(sin(deg_to_rad(off_bow)), 0.35, 1.0)
	var ot: float = 1.0 + 0.7 * clampf((opt - bsign) / 25.0, 0.0, 1.0) if sail_state != "irons" else 0.2
	var force: float = wspd * wspd * (0.30 + 0.70 * eff)
	if sail_state == "irons":
		force *= 0.2
	var stab: float = (1.0 - 0.40 * ballast) * heel_mod()
	var cogf: float = 1.0 + 0.9 * cog_h
	var heel_tgt: float = side * Rules.HEEL_K * force * g * ot * stab * cogf + lat_bias * 14.0
	heel_tgt += sin(t * 1.7) * (1.2 + 5.0 * wave_s) + sin(t * 2.9 + 1.0) * 2.0 * wave_s
	var acc: float = 16.0 * (heel_tgt - heel) - 5.2 * heel_v
	heel_v += acc * dt
	heel += heel_v * dt
	if absf(heel) > Rules.HEEL_CAPSIZE:
		capsize_t += dt
		if capsize_t > Rules.CAPSIZE_TIME:
			_fail("capsized")
			return
	else:
		capsize_t = maxf(0.0, capsize_t - dt * 0.7)

	# ---- turning
	var auth: float = 0.30 + clampf(speed / 5.0, 0.0, 1.0) * 0.7
	auth *= 1.0 - 0.30 * maxf(0.0, long_bias)
	auth *= 1.0 - 0.012 * maxf(0.0, absf(heel) - 25.0)
	drifting = absf(rudder) > 0.6 and absf(heel) > 18.0 and absf(heel) < 40.0 and speed > 3.2
	var turn: float = rudder * Rules.TURN_MAX * auth * (1.25 if drifting else 1.0)
	hdg = wrapf(hdg + deg_to_rad(turn) * dt, -PI, PI)
	if drifting:
		drift_charge += dt
		speed *= 0.998
	elif absf(rudder) < 0.3:
		if drift_charge >= 0.9:
			drift_boost = minf(2.2, drift_charge * 1.1)
			drift_boost_t = 3.0
			stats["drifts"] = int(stats["drifts"]) + 1
			push_event("drift", "Heel-drift boost!")
		drift_charge = 0.0

	# ---- movement
	var f: Vector2 = Vector2.from_angle(hdg)
	var rightv: Vector2 = Vector2(-f.y, f.x)
	var vel: Vector2 = f * speed + current_at(pos)
	vel += rightv * side * minf(1.2, 0.010 * force * g)
	vel += _whirlpool_pull(dt)
	pos += vel * dt
	_collide(dt)
	_grounding(dt, bool(inp.get("winch", false)))

	# ---- hazards, equipment, cargo
	_hazards(dt, inp)
	_equipment(dt, inp)
	_cargo_state(dt)
	_check_dock(dt)

	momentum = clampf(speed / 7.5, 0.0, 1.0)
	if hull <= 0.0:
		_fail("wrecked")
	elif sink_t > 4.0:
		_fail("sunk")

func _update_world(dt: float) -> void:
	wind_dir_now = wind_base_dir + 0.22 * sin(t * 0.021 + 1.0) + 0.10 * sin(t * 0.057)
	wind_spd_now = wind_base_spd * (1.0 + 0.10 * sin(t * 0.063 + 0.4))
	var S: Dictionary = Rules.SEASONS[season_idx]
	var wv: Vector2 = Vector2.from_angle(wind_dir_now)
	squall_near = 9999.0
	var prox: float = 0.0
	for s in squalls:
		var to_boat: Vector2 = pos - (s["pos"] as Vector2)
		var d: float = to_boat.length()
		var want: Vector2 = wv * float(S["sq_spd"]) * 0.8
		if d < 340.0 and d > 1.0:
			want += to_boat / d * float(S["sq_spd"]) * 0.45
		s["vel"] = (s["vel"] as Vector2).lerp(want, 0.02)
		s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * dt
		var p: Vector2 = s["pos"]
		if p.x > Rules.HALF.x + 120.0:
			p.x = -Rules.HALF.x - 100.0
		elif p.x < -Rules.HALF.x - 120.0:
			p.x = Rules.HALF.x + 100.0
		if p.y > Rules.HALF.y + 120.0:
			p.y = -Rules.HALF.y - 100.0
		elif p.y < -Rules.HALF.y - 120.0:
			p.y = Rules.HALF.y + 100.0
		s["pos"] = p
		var edge: float = d - float(s["r"])
		if edge < squall_near:
			squall_near = edge
			squall_bearing = angle_difference(hdg, (-to_boat).angle())
		prox = maxf(prox, float(s["str"]) * (1.0 - clampf(edge / (float(s["r"]) * 2.6), 0.0, 1.0)))
	var new_p: float = 1013.0 - 38.0 * prox
	pressure_trend = lerpf(pressure_trend, (new_p - pressure) / dt, 0.05)
	pressure = new_p
	for fg in fogs:
		fg["pos"] = (fg["pos"] as Vector2) + (fg["vel"] as Vector2) * dt
	in_fog = false
	for fg in fogs:
		if pos.distance_to(fg["pos"]) < float(fg["r"]):
			in_fog = true
	for lg in logs:
		lg["pos"] = (lg["pos"] as Vector2) + ((lg["vel"] as Vector2) + wv * 0.12 + current_at(lg["pos"]) * 0.8) * dt
		lg["ang"] = float(lg["ang"]) + dt * 0.05

func _in_shallow() -> bool:
	for isl in world["islands"]:
		var d: float = pos.distance_to(isl["pos"])
		if d < float(isl["shallow_r"]) + 1.0:
			if isl["kind"] == "port" and pos.distance_to(world["ports"][isl["port"]]["berth"]) < 42.0:
				continue
			return true
	for w in world["wrecks"]:
		if pos.distance_to(w["pos"]) < float(w["reef_r"]) * 0.7:
			return true
	return false

func _whirlpool_pull(dt: float) -> Vector2:
	var pull: Vector2 = Vector2.ZERO
	for wp in world["whirlpools"]:
		var d: float = pos.distance_to(wp["pos"])
		var reach: float = float(wp["r"]) * 2.4
		if d < reach and d > 0.1:
			var k: float = pow(1.0 - d / reach, 1.4)
			var inward: Vector2 = ((wp["pos"] as Vector2) - pos) / d
			var tangent: Vector2 = Vector2(-inward.y, inward.x)
			pull += inward * 3.6 * k + tangent * 2.6 * k
			hdg = wrapf(hdg + 0.35 * k * dt, -PI, PI)
			if d < float(wp["r"]) * 0.35:
				hull -= 4.0 * dt
				if rng.randf() < 0.01:
					_add_leak("whirlpool")
	return pull

func _collide(dt: float) -> void:
	var f: Vector2 = Vector2.from_angle(hdg)
	for s in solids:
		var c: Vector2 = s["pos"]
		var minr: float = float(s["r"]) + Rules.BOAT_R
		var d: float = pos.distance_to(c)
		if d < minr:
			var n: Vector2 = (pos - c) / maxf(d, 0.001)
			pos = c + n * minr
			var imp: float = maxf(0.0, -(f * speed).dot(n))
			if imp > 0.5 and bump_cd <= 0.0:
				_bump(imp, String(s["kind"]))
			speed *= 0.4 if imp > 1.2 else 0.85
	var lim: Vector2 = Rules.HALF - Vector2(14.0, 14.0)
	if absf(pos.x) > lim.x or absf(pos.y) > lim.y:
		pos.x = clampf(pos.x, -lim.x, lim.x)
		pos.y = clampf(pos.y, -lim.y, lim.y)
		speed *= 0.7
		if bound_cd <= 0.0:
			bound_cd = 10.0
			push_event("bound", "Heavy fog ahead. The skiff cannot cross the Deepwater Trench yet.")

func _bump(imp: float, kind: String) -> void:
	bump_cd = 0.7
	since_bump = 0.0
	stats["bumps"] = int(stats["bumps"]) + 1
	var plates: float = 0.6 if has_up("hull_plates") else 1.0
	var over: float = maxf(0.0, imp - 0.8)
	hull -= minf(25.0, over * over * 2.2) * plates
	if imp > 1.0:
		_damage_cargo(imp * 4.5)
	if imp > 3.2 and rng.randf() < 0.55 * plates:
		_add_leak("bump")
	if imp > 1.4:
		push_event("bump", "Hard bump on the %s." % ("pier" if kind == "post" else "rocks"))
	elif kind == "post":
		push_event("rub", "Fenders squeak. Gentle contact.")

func _grounding(dt: float, winch_held: bool) -> void:
	if grounded:
		grounded_t += dt
		var away: Vector2 = Vector2.ZERO
		var best: float = 1e9
		for isl in world["islands"]:
			var d: float = pos.distance_to(isl["pos"])
			if d < best:
				best = d
				away = (pos - (isl["pos"] as Vector2)).normalized()
		var push: float = 3.0 if winch_held else (1.3 if grounded_t > 5.0 else 0.0)
		pos += away * push * dt
		speed = 0.0
		if not _in_shallow():
			grounded = false
			push_event("free", "Skiff is afloat again.")
	elif speed > 1.8 and _in_shallow():
		grounded = true
		grounded_t = 0.0
		hull -= 3.0
		speed = 0.0
		push_event("aground", "Aground on a sandbar! Hold G to winch off.")

# ------------------------------------------------------------------ hazards

func _add_leak(why: String) -> void:
	leaks += 1
	push_event("leak", "Hull breach (%s)! Patch it with X or pump with P." % why)

func _damage_cargo(amount: float) -> void:
	for cr in crates:
		cr["integ"] = maxf(0.0, float(cr["integ"]) - amount * float(cr["frag"]))

func _hazards(dt: float, inp: Dictionary) -> void:
	var S: Dictionary = Rules.SEASONS[season_idx]
	var f: Vector2 = Vector2.from_angle(hdg)
	var plates: float = 0.4 if has_up("hull_plates") else 1.0
	# ghost-logs
	for i in range(logs.size() - 1, -1, -1):
		var lg: Dictionary = logs[i]
		var d: float = pos.distance_to(lg["pos"])
		if d < Rules.BOAT_R + float(lg["len"]) * 0.32:
			var rel: float = absf(speed) + 0.4
			if rel > 1.6:
				hull -= (5.0 + rel * 1.4) * (0.55 if has_up("hull_plates") else 1.0)
				_damage_cargo(rel * 2.0)
				if rng.randf() < 0.75 * plates:
					_add_leak("ghost-log")
				stats["logs"] = int(stats["logs"]) + 1
				push_event("log", "A ghost-log punches the hull!")
				speed *= 0.5
				logs.remove_at(i)
			else:
				lg["pos"] = (lg["pos"] as Vector2) + (pos - (lg["pos"] as Vector2)).normalized() * -0.4
	# barnacle leeches in deep water
	if _in_deep() and speed > 0.5:
		leech_t += dt
		if leech_t > 16.0 and leeches < 6:
			leech_t = 0.0
			leeches += 1
			push_event("leech", "Barnacle leech latched on (%d). Hard wave slam or a dock scrapes them off." % leeches)
	# wave slams
	slam_timer -= dt
	if slam_timer <= 0.0 and speed > 3.5:
		slam_timer = clampf(5.2 - 3.6 * wave_s, 1.6, 6.0) * rng.randf_range(0.8, 1.25)
		if wave_s > 0.45:
			var strength: float = wave_s * (speed / 7.0) * float(S["slam"])
			_damage_cargo(1.0 + 7.0 * strength)
			water = minf(100.0, water + 1.2 * strength)
			slam_flash = 1.0
			speed *= 0.94
			stats["slams"] = int(stats["slams"]) + 1
			if strength > 0.5:
				push_event("slam", "Hard wave slam!")
			if leeches > 0 and strength > 0.35 and rng.randf() < 0.5:
				leeches -= 1
				push_event("leech", "A slam knocked a leech loose.")
	# crabs
	for w in world["wrecks"]:
		if w["looted"]:
			continue
		for cb in w["crabs"]:
			var home: Vector2 = cb["home"]
			var dist_boat: float = pos.distance_to(home)
			var want: Vector2 = home
			if dist_boat < 40.0 and flare_t <= 0.0:
				want = (w["pos"] as Vector2) + ((pos - (w["pos"] as Vector2)).normalized()) * 10.0
			cb["pos"] = (cb["pos"] as Vector2).lerp(want, 0.06)
			var cd: float = pos.distance_to(cb["pos"])
			if cd < Rules.CRAB_R and flare_t <= 0.0:
				cb["timer"] = float(cb["timer"]) + dt
				cb["tele"] = float(cb["timer"]) > 1.0
				if float(cb["timer"]) > 1.8:
					cb["timer"] = -2.5
					cb["tele"] = false
					hull -= 6.0 * (0.6 if has_up("hull_plates") else 1.0)
					stats["crab_bites"] = int(stats["crab_bites"]) + 1
					if rng.randf() < 0.5 * plates:
						_add_leak("tide-jaw")
					_damage_cargo(3.0)
					push_event("crab", "Tide-Jaw snaps at the hull!")
			else:
				cb["timer"] = minf(0.0, float(cb["timer"]) + dt) if float(cb["timer"]) < 0.0 else 0.0
				cb["tele"] = false

func _in_deep() -> bool:
	for isl in world["islands"]:
		if pos.distance_to(isl["pos"]) < 150.0:
			return false
	for id in world["ports"]:
		if pos.distance_to(world["ports"][id]["berth"]) < 190.0:
			return false
	return true

# ------------------------------------------------------------------ equipment

func _equipment(dt: float, inp: Dictionary) -> void:
	# bilge
	pumping = bool(inp.get("pump", false))
	var drain: float = 0.0
	if has_up("electric_pump") and water > 3.0:
		drain += Rules.PUMP_ELEC
	elif pumping:
		drain += Rules.PUMP_HAND
	var inflow: float = float(leaks) * Rules.LEAK_RATE * (1.0 + 0.08 * absf(speed))
	water = clampf(water + (inflow - drain) * dt, 0.0, 100.0)
	if water >= 98.0:
		sink_t += dt
	else:
		sink_t = maxf(0.0, sink_t - dt)
	# patch kit
	patching = bool(inp.get("patch", false)) and leaks > 0 and patch_kits > 0
	if patching:
		patch_t += dt * (1.0 if speed < 3.0 else 0.5)
		if patch_t >= Rules.PATCH_TIME:
			patch_t = 0.0
			leaks -= 1
			patch_kits -= 1
			push_event("patch", "Leak sealed with pitch.")
	else:
		patch_t = maxf(0.0, patch_t - dt)
	# flare gun (edge triggered)
	var fp: bool = bool(inp.get("flare", false))
	if fp and not flare_pressed and flares > 0 and flare_cd <= 0.0:
		flares -= 1
		flare_t = Rules.FLARE_TIME
		flare_cd = 2.0
		push_event("flare", "Flare away! Fog parts and the pier beacon lights.")
	flare_pressed = fp
	# winch
	_winch(dt, bool(inp.get("winch", false)))

func _winch(dt: float, want: bool) -> void:
	winching = false
	winch_hint = ""
	var wr: float = winch_r()
	var best_kind: String = ""
	var best_i: int = -1
	var best_d: float = 1e9
	for i in range(world["wrecks"].size()):
		var w: Dictionary = world["wrecks"][i]
		if w["looted"]:
			continue
		var d: float = pos.distance_to(w["pos"])
		if d < wr + 14.0 and d < best_d:
			best_d = d
			best_i = i
			best_kind = "wreck"
	for i in range(world["floats"].size()):
		var fl: Dictionary = world["floats"][i]
		if fl["taken"]:
			continue
		var d2: float = pos.distance_to(fl["pos"])
		if d2 < wr + 14.0 and d2 < best_d:
			best_d = d2
			best_i = i
			best_kind = "float"
	if best_i < 0 or grounded:
		return
	if best_d > wr:
		winch_hint = "Wreck in sight: close to within %d m." % int(wr)
		return
	winch_hint = "Hold G to winch (%d m)" % int(best_d)
	if want and absf(speed) < 2.2:
		winching = true
		speed = move_toward(speed, 0.0, 3.0 * dt)
		var secs: float = Rules.WINCH_TIME * (0.55 if best_kind == "float" else 1.0)
		winch_progress += dt / secs
		if winch_progress >= 1.0:
			winch_progress = 0.0
			if best_kind == "wreck":
				var w2: Dictionary = world["wrecks"][best_i]
				w2["looted"] = true
				_add_scrap(int(w2["scrap"]))
				push_event("salvage", "Wreck winched aboard: %d Salvage Scrap." % int(w2["scrap"]))
			else:
				var f2: Dictionary = world["floats"][best_i]
				f2["taken"] = true
				_add_scrap(1)
				push_event("salvage", "Floating crate hauled in: 1 Salvage Scrap.")
			stats["salvage"] = int(stats["salvage"]) + 1
	else:
		winch_progress = maxf(0.0, winch_progress - dt * 0.15)

func _add_scrap(value: int) -> void:
	var info: Dictionary = Rules.CARGO["scrap"]
	var placed: bool = false
	if crates.size() < _slots_unlocked():
		var cr: Dictionary = {"kind": "scrap", "contract": -1, "mass": float(info["mass"]) * (0.5 + 0.25 * value), "frag": 0.0, "integ": 100.0, "slot": -1, "value": value}
		crates.append(cr)
		for s in Rules.STOW_ORDER:
			if slot_owner(int(s)) < 0 and slot_allowed(int(s)):
				cr["slot"] = int(s)
				placed = true
				break
		if not placed:
			crates.erase(cr)
	if not placed:
		scrap += value
	_recalc_cargo()

# ------------------------------------------------------------------ cargo state

func _cargo_state(dt: float) -> void:
	if water > 35.0:
		_damage_cargo(0.25 * (water - 35.0) / 65.0 * dt * 4.0)
	for c in contracts:
		if float(c["t_left"]) < 0.0:
			for cr in crates:
				if int(cr["contract"]) == int(c["id"]) and bool(Rules.CARGO[cr["kind"]]["perish"]):
					cr["integ"] = maxf(0.0, float(cr["integ"]) - 0.6 * dt)
	if absf(heel) > Rules.HEEL_SHIFT:
		shift_t += dt
	else:
		shift_t = maxf(0.0, shift_t - dt * 0.5)
	if shift_t > 0.8 and shift_cd <= 0.0 and not crates.is_empty():
		shift_cd = 4.0
		shift_t = 0.0
		_shift_cargo(1.0 if heel > 0.0 else -1.0)

func _shift_cargo(lee: float) -> void:
	stats["shifts"] = int(stats["shifts"]) + 1
	var moved: bool = false
	for ci in range(crates.size()):
		var s: int = int(crates[ci]["slot"])
		if s < 0 or s >= 6:
			continue
		var sl: Dictionary = Rules.SLOTS[s]
		if signf(float(sl["lat"])) == lee:
			continue
		var ns: int = s + (1 if sl["lat"] < 0.0 else -1)
		if slot_owner(ns) < 0 and slot_owner(s + 6) < 0:
			crates[ci]["slot"] = ns
			moved = true
			break
	_damage_cargo(5.0)
	_recalc_cargo()
	push_event("shift", "Cargo shifted%s!" % (" to leeward" if moved else ""))

# ------------------------------------------------------------------ docking / payouts

func _check_dock(dt: float) -> void:
	dock_hint = ""
	var near_id: String = ""
	var nd: float = 1e9
	for id in world["ports"]:
		var d: float = pos.distance_to(world["ports"][id]["berth"])
		if d < nd:
			nd = d
			near_id = id
	if not left_origin and pos.distance_to(world["ports"][origin_port]["berth"]) > 45.0:
		left_origin = true
	if near_id == origin_port and not left_origin:
		dock_t = 0.0
		return
	if nd < 40.0:
		dock_hint = "%s: %dm to the berth. Slow below %.1f m/s." % [world["ports"][near_id]["name"], int(nd), Rules.DOCK_SPEED]
	if nd < 14.0 and dock_entry_speed > 90.0:
		dock_entry_speed = absf(speed)
	if nd > 24.0:
		dock_entry_speed = 99.0
	if nd < Rules.DOCK_R and absf(speed) < Rules.DOCK_SPEED and not grounded:
		dock_t += dt
		if dock_t >= Rules.DOCK_TIME:
			_dock(near_id)
	else:
		dock_t = maxf(0.0, dock_t - dt * 2.0)

func _dock(pid: String) -> void:
	var items: Array = []
	var total: int = 0
	var smooth: bool = since_bump > 15.0 and dock_entry_speed < 3.4
	var beacon_lit: bool = false
	var scrap_gain: int = 0
	var remaining: Array = []
	for c in contracts:
		if c["to"] != pid:
			remaining.append(c)
			continue
		var integ_sum: float = 0.0
		var n: int = 0
		var destroyed: bool = false
		for cr in crates:
			if int(cr["contract"]) == int(c["id"]):
				integ_sum += float(cr["integ"])
				n += 1
				if float(cr["integ"]) <= 0.0:
					destroyed = true
		var cond: float = (integ_sum / maxf(1.0, float(n))) / 100.0
		var window: float = float(c["window"])
		var left: float = float(c["t_left"])
		var used: float = window - left
		var tscore: float = clampf((1.0 - used / window) / 0.5, 0.0, 1.0)
		var score: float = 0.45 * cond + 0.40 * tscore + 0.15 * clampf(float(max_chain) / 3.0, 0.0, 1.0)
		var rank: String = Rules.rank_for(score)
		var cond_factor: float = 0.25 + 0.75 * cond
		var time_factor: float = 1.0 + 0.3 * tscore if left >= 0.0 else maxf(0.5, 1.0 + left / 120.0 * 0.5)
		var rank_bonus: float = 1.15 if rank == "S" else (1.05 if rank == "A" else 1.0)
		var pay: int = 0
		if not destroyed:
			pay = int(round(float(c["pay"]) * cond_factor * time_factor * rank_bonus * (1.10 if smooth else 1.0)))
		items.append({"contract": c, "kind": c["kind"], "count": c["count"], "pay": pay, "cond": cond, "used": used, "window": window, "rank": "-" if destroyed else rank, "destroyed": destroyed, "main": bool(c["main"])})
		total += pay
		if not destroyed:
			logbook["deliveries"] = int(logbook["deliveries"]) + 1
			var key: String = "%s>%s" % [c["from"], c["to"]]
			if not logbook["best"].has(key) or used < float(logbook["best"][key]):
				logbook["best"][key] = used
			if bool(c["main"]):
				beacons_lit = maxi(beacons_lit, 1)
				beacon_lit = true
	var keep: Array = []
	for cr in crates:
		var delivered: bool = false
		for it in items:
			if int(cr["contract"]) == int(it["contract"]["id"]):
				delivered = true
		if int(cr["contract"]) == -1:
			scrap_gain += int(cr["value"])
			delivered = true
		if not delivered:
			keep.append(cr)
	crates = keep
	contracts = remaining
	brass += total
	scrap += scrap_gain
	var scraped: int = leeches
	leeches = 0
	if contracts.is_empty() and not items.is_empty():
		voyages_done += 1
		_refresh_demand()
	_enter_port(pid)
	mode = "port"
	if not items.is_empty() or scrap_gain > 0:
		last_result = {"port": pid, "items": items, "total": total, "smooth": smooth, "beacon": beacon_lit, "scrap": scrap_gain, "chain": max_chain, "leeches": scraped, "fresh": true}
		mode = "result"
	push_event("dock", "Moored at %s." % world["ports"][pid]["name"])

func _fail(reason: String) -> void:
	mode = "failed"
	fail_reason = reason
	push_event("fail", "Skiff %s." % reason)

func recover_from_failure() -> void:
	var cost: int = mini(brass, 40)
	brass -= cost
	contracts = []
	crates = []
	hull = 60.0
	water = 0.0
	leaks = 0
	chain = 0
	var back: String = origin_port
	_enter_port(back)
	mode = "port"
	push_event("tug", "A salvage tug hauled you home (-%d brass)." % cost)

# ------------------------------------------------------------------ helpers for bot, HUD, film

func nearest_solid_dist(p: Vector2) -> float:
	var best: float = 1e9
	for s in solids:
		best = minf(best, p.distance_to(s["pos"]) - float(s["r"]))
	return best

func shallow_circles() -> Array:
	var out: Array = []
	for isl in world["islands"]:
		out.append({"pos": isl["pos"], "r": float(isl["shallow_r"]), "port": isl["port"]})
	return out

func cargo_integrity(contract_id: int) -> float:
	var s: float = 0.0
	var n: int = 0
	for cr in crates:
		if int(cr["contract"]) == contract_id:
			s += float(cr["integ"])
			n += 1
	return s / maxf(1.0, float(n))

func dbg_place(p: Vector2, h: float, spd: float = 0.0) -> void:
	pos = p
	hdg = h
	speed = spd

func dbg_squall(p: Vector2, r: float, strength: float) -> void:
	squalls.append({"pos": p, "vel": Vector2.ZERO, "r": r, "str": strength, "phase": 0.0})

func dbg_log(p: Vector2) -> void:
	logs.append({"pos": p, "vel": Vector2.ZERO, "len": 7.0, "ang": 0.6})

func to_save() -> Dictionary:
	return {"brass": brass, "scrap": scrap, "upgrades": upgrades, "voyages_done": voyages_done, "beacons_lit": beacons_lit, "logbook": logbook, "assist": assist, "seed": seed_value, "patch_kits": patch_kits, "flares": flares}

func from_save(d: Dictionary) -> void:
	brass = int(d.get("brass", brass))
	scrap = int(d.get("scrap", scrap))
	upgrades = d.get("upgrades", {})
	voyages_done = int(d.get("voyages_done", 0))
	beacons_lit = int(d.get("beacons_lit", 0))
	logbook = d.get("logbook", logbook)
	if not logbook.has("deliveries"):
		logbook["deliveries"] = 0
	assist = bool(d.get("assist", true))
	patch_kits = int(d.get("patch_kits", 3))
	flares = int(d.get("flares", 3))
	_refresh_demand()
	_enter_port("gulls_crest")
