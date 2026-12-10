extends SceneTree
## Autopilot that plays the whole 3-day prologue through the simulation with the same inputs a player has
## (move, look, interact, flare, heater, crouch, tuning) plus the panel actions the UI calls.
## It knows where things are, so it measures "can the loop be finished", not difficulty.
##   godot --headless --path . --script res://tests/bot.gd -- [seed] [guided|expert] [standard|short]
##   godot --headless --path . --script res://tests/bot.gd -- all

const R = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")
const Sim = preload("res://scripts/sim.gd")

const DT := 1.0 / 30.0

var world: World
var sim: Sim
var path := PackedVector2Array()
var path_goal := Vector2(INF, INF)
var path_age := 0.0
var stuck_t := 0.0
var last_pos := Vector2.ZERO
var hide_t := 0.0
var log_lines: Array = []
var max_strength := {}
var verbose := false
var goal_cache: Dictionary = {}
var goal_t := 0.0


func _initialize() -> void:
	world = World.new()
	var args := OS.get_cmdline_user_args()
	var runs: Array = []
	if args.size() > 0 and args[0] == "all":
		runs = [[101, "guided", "standard"], [202, "expert", "standard"], [303, "guided", "short"], [707, "guided", "short"], [808, "expert", "short"],
			[404, "expert", "short"], [505, "guided", "standard"], [606, "expert", "standard"]]
	else:
		var sd := int(args[0]) if args.size() > 0 else 101
		runs = [[sd, args[1] if args.size() > 1 else "guided", args[2] if args.size() > 2 else "standard"]]
		verbose = true
	var wins := 0
	for r in runs:
		var res := play(int(r[0]), String(r[1]), String(r[2]))
		print("RUN seed=%d %s/%s -> %s" % [r[0], r[1], r[2], res])
		if res.begins_with("WON"):
			wins += 1
	print("RESULT: %d/%d runs won" % [wins, runs.size()])
	quit(0 if wins == runs.size() else 1)


func note(t: String) -> void:
	if verbose:
		print("[d%d %s %5.1fs core %.1f bat %.0f] %s" % [sim.day, sim.phase_name(), sim.phase_time, sim.core, sim.battery, t])


func play(seed_value: int, mode: String, days: String) -> String:
	sim = Sim.new(world)
	sim.new_game(seed_value, mode, days)
	max_strength = {}
	var steps := 0
	var limit := int((3.0 * 460.0 + 60.0) / DT)
	var counts := {"lunge": 0, "breach": 0, "weaver_drain": 0, "mimic_trap": 0, "bearing": 0, "ward_repel": 0, "stalker_blind": 0}
	while sim.outcome == "" and steps < limit:
		var inp := decide()
		sim.step(DT, inp)
		for e in sim.pop_events():
			if counts.has(e.type):
				counts[e.type] += 1
			if e.type in ["lunge", "breach", "weaver_drain", "mimic_trap", "dawn", "phase", "decoded", "dish_repaired", "bridge", "tape", "win", "pod_open", "craft"]:
				note("EVENT " + str(e))
		steps += 1
	var summary := "day %d %s t=%.0fs core=%.1f tapes=%d decoded=%d dish=%s bridge=%s diesel=%.0f lunges=%d breaches=%d drains=%d repels=%d blinds=%d bearings=%d" % [
		sim.day, sim.phase_name(), sim.total_time, sim.core, sim.tapes.size(), sim.decoded.size(), sim.dish_repaired,
		world.bridge_placed, sim.diesel, counts.lunge, counts.breach, counts.weaver_drain, counts.ward_repel,
		counts.stalker_blind, counts.bearing]
	if sim.outcome == "win":
		return "WON " + summary
	return "LOST(%s) %s" % [sim.outcome, summary]


# ------------------------------------------------------------------ decision making

func dist_home() -> float:
	if sim.inside == "station":
		return 0.0
	return world.path_length(sim.pos, Vector2(0, 2.0))


func time_left() -> float:
	if sim.phase == R.PHASE_NIGHT:
		return 0.0
	var t := sim.time_to_phase_end()
	if sim.phase == R.PHASE_CALM:
		t += float(sim.phase_len[1])
	return t


func goals() -> Array:
	var supplies: Array = []
	var objectives: Array = []
	var loot_by_id := {}
	for l in sim.loot:
		loot_by_id[l.id] = l
	for id in ["st_locker", "ws_crate1", "ws_crate2", "ws_shelf", "dp_drum1", "dp_drum2", "dp_crate"]:
		if not loot_by_id[id].searched:
			supplies.append({"kind": "use", "id": "loot:" + id, "pos": loot_by_id[id].pos, "sig": ""})
	if not sim.hatch_opened:
		objectives.append({"kind": "use", "id": "hatch", "pos": Sim.HATCH_POS, "sig": "mast"})
	for p in sim.pods:
		if not p.opened and not world.north_of_crevasse(p.pos):
			supplies.append({"kind": "use", "id": "pod:" + String(p.id), "pos": p.pos, "sig": p.id})
	if sim.bridge_kits > 0 and not world.bridge_placed:
		objectives.append({"kind": "use", "id": "bridge", "pos": world.shortcut_bridge + Vector2(0, 5.0), "sig": ""})
	if world.bridge_placed or sim.day >= 2:
		if not sim.fuse_installed and sim.fuses > 0:
			objectives.append({"kind": "use", "id": "breaker", "pos": Sim.BREAKER_POS, "sig": "iceshed"})
		if not loot_by_id["is_crate"].searched:
			objectives.append({"kind": "use", "id": "loot:is_crate", "pos": loot_by_id["is_crate"].pos, "sig": "iceshed"})
		for p in sim.pods:
			if not p.opened and world.north_of_crevasse(p.pos):
				objectives.append({"kind": "use", "id": "pod:" + String(p.id), "pos": p.pos, "sig": p.id})
		if not sim.dish_searched:
			objectives.append({"kind": "use", "id": "dish_box", "pos": Sim.DISH_BOX_POS, "sig": "relay"})
		elif not sim.dish_repaired and int(sim.inv.coil) >= 2 and int(sim.inv.tube) >= 1:
			objectives.append({"kind": "use", "id": "dish_repair", "pos": Sim.DISH_BOX_POS, "sig": "relay"})
	if sim.day == 1:
		return supplies + objectives
	return objectives + supplies


func pick_goal() -> Dictionary:
	if sim.phase == R.PHASE_NIGHT or sim.transmitting:
		return {}
	goal_t -= DT
	if goal_t > 0.0:
		for g in goals():
			if g.id == goal_cache.get("id", ""):
				return g
	goal_t = 1.0
	goal_cache = _pick_goal()
	return goal_cache


var plen_cache := {}


func plen(a: Vector2, b: Vector2) -> float:
	var key := "%d,%d>%d,%d,%s" % [int(a.x / 6.0), int(a.y / 6.0), int(b.x), int(b.y), world.bridge_placed]
	if not plen_cache.has(key):
		plen_cache[key] = world.path_length(a, b)
	return plen_cache[key]


func _pick_goal() -> Dictionary:
	for g in goals():
		var there := plen(sim.pos, g.pos)
		var back := plen(g.pos, Vector2(0, 2.0))
		var need := (there + back) / R.WALK + 25.0
		if need < time_left() and (sim.core > 33.5 or there < 30.0):
			return g
	return {}


func station_chores() -> Dictionary:
	# returns an input dict while doing station work, or {} when free to leave
	if sim.recipe_state("fuse") == "ok" and not sim.fuse_installed:
		sim.craft("fuse")
	if sim.recipe_state("bridge") == "ok" and sim.fuse_installed or (sim.recipe_state("bridge") == "ok" and int(sim.inv.wire) >= 5):
		sim.craft("bridge")
	var reserve_coil := 0 if sim.dish_repaired else 2
	var reserve_tube := 0 if sim.dish_repaired else 1
	if not sim.fuse_installed and sim.fuses == 0:
		reserve_coil += 1
	for up in ["parka", "windows", "tripflares", "generator", "filter"]:
		if sim.recipe_state(up) == "ok":
			var cost: Dictionary = R.RECIPES[up].cost
			if int(sim.inv.coil) - int(cost.get("coil", 0)) >= reserve_coil and int(sim.inv.tube) - int(cost.get("tube", 0)) >= reserve_tube:
				if up != "windows" or world.bridge_placed or sim.bridge_kits > 0:
					sim.craft(up)
	for i in sim.window_state.size():
		if sim.window_state[i].breached and int(sim.inv.wire) >= 1:
			return go_use("window:%d" % i, world.windows[i].inside)
	var undecoded := false
	for t in sim.tapes:
		if not sim.decoded.has(t):
			undecoded = true
	if sim.decode_slot < 0 and undecoded:
		var inp := go_to(Sim.STATION_SPOTS.console, 1.2)
		if inp.is_empty():
			sim.console_decode()
		return inp if not inp.is_empty() else {"move": Vector2.ZERO}
	if sim.transmit_block_reason() == "" and sim.outcome == "":
		var inp2 := go_to(Sim.STATION_SPOTS.console, 1.2)
		if inp2.is_empty():
			sim.set_gen_mode(2)
			sim.set_split(0.3)
			sim.start_transmit()
			note("TRANSMIT")
			return {"move": Vector2.ZERO}
		return inp2
	return {}


func decide() -> Dictionary:
	path_age += DT
	# power management
	if sim.phase == R.PHASE_NIGHT or sim.transmitting:
		if not sim.transmitting:
			sim.set_gen_mode(2 if sim.diesel > 6.0 else 1)
			sim.set_split(0.5)
	else:
		sim.set_gen_mode(1)
		sim.set_split(1.0)
	var threat := nearest_threat()
	if not threat.is_empty() and sim.inside != "station":
		return evade(threat)
	if sim.crouch:
		return {"crouch_toggle": true}
	hide_t = 0.0
	# warmth
	var inp := {}
	if sim.inside == "station":
		if sim.heater_on:
			inp["heater_toggle"] = true
		if sim.core < 35.8 and not sim.transmitting and sim.phase != R.PHASE_NIGHT:
			var chores := station_chores()
			if not chores.is_empty():
				return chores
			return merge(inp, {"move": Vector2.ZERO, "interact": false})
		var chores2 := station_chores()
		if not chores2.is_empty():
			return merge(inp, chores2)
		if sim.phase == R.PHASE_NIGHT or sim.transmitting:
			if sim.phase == R.PHASE_NIGHT and not sim.sleeping and sim.decode_slot < 0:
				return merge(inp, go_use("bunk", Sim.STATION_SPOTS.bunk))
			return merge(inp, {"move": Vector2.ZERO})
	else:
		var want_heat := sim.core < 34.8 or (sim.phase == R.PHASE_NIGHT and sim.core < 36.5)
		if want_heat != sim.heater_on and (sim.kerosene > 0.05 or sim.heater_on):
			inp["heater_toggle"] = true
		if sim.battery < 25.0 and sim.phase == R.PHASE_CALM and not sim.heater_on:
			pass
	var g := pick_goal()
	if g.is_empty():
		tune(sim.freq, "home")
		return merge(inp, go_to(Vector2(0, -1.0), 1.0, true))
	if String(g.sig) != "":
		tune(sim.freq, String(g.sig))
	return merge(inp, go_use(String(g.id), g.pos))


func merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	out.merge(b, true)
	return out


func tune(_f: float, id: String) -> void:
	for s in sim.signals:
		if s.id == id and s.active:
			if absf(sim.freq - float(s.freq)) > 0.004:
				var d := clampf(float(s.freq) - sim.freq, -R.TUNE_KEY_RATE * DT, R.TUNE_KEY_RATE * DT)
				sim.freq += d
			if sim.radio.get("id", "") == id:
				max_strength[id] = maxf(float(max_strength.get(id, 0.0)), float(sim.radio.strength))
			return


func nearest_threat() -> Dictionary:
	var best: Dictionary = {}
	var bd := 24.0
	for s in sim.stalkers:
		if float(s.respawn) > 0.0 or float(s.blind) > 0.0:
			continue
		if not (s.state in ["track", "reveal"]):
			continue
		var d := (s.pos as Vector2).distance_to(sim.pos)
		if d < bd:
			bd = d
			best = s
	return best


func evade(s: Dictionary) -> Dictionary:
	var sp: Vector2 = s.pos
	var d := sp.distance_to(sim.pos)
	var inp := {}
	var in_flight := false
	for f in sim.flare_list:
		if not f.burning:
			in_flight = true
	if sim.flares > 0 and d < 17.0 and d > 4.0 and sim.flare_cooldown <= 0.0 and not in_flight:
		sim.yaw = Sim.bearing_to(sim.pos, sp)
		sim.pitch = -0.12
		note("flare at wraith %.0f m" % d)
		return {"fire_flare": true}
	if s.state == "reveal" or sim.flares == 0 and d < 6.0:
		# run: sprint away
		var away := (sim.pos - sp).normalized()
		return steer(sim.pos + away * 10.0, true)
	# hide: heater off, crouch, freeze
	if sim.heater_on:
		inp["heater_toggle"] = true
	if not sim.crouch:
		inp["crouch_toggle"] = true
	hide_t += DT
	if hide_t > 14.0:
		hide_t = 0.0
		return steer(sim.pos + (sim.pos - sp).normalized() * 10.0, true)
	inp["move"] = Vector2.ZERO
	return inp


func go_use(id: String, p: Vector2) -> Dictionary:
	var inp := go_to(p, 1.4)
	if not inp.is_empty():
		return inp
	sim.yaw = Sim.bearing_to(sim.pos, p)
	sim.pitch = 0.0
	if sim.target.get("id", "") == id:
		return {"interact": true, "interact_pressed": true, "move": Vector2.ZERO}
	# not targeted yet: shuffle closer
	return {"move": Vector2(0, 0.4), "interact": false}


func go_to(p: Vector2, tol: float, home_run: bool = false) -> Dictionary:
	if sim.pos.distance_to(p) <= tol:
		return {}
	if p.distance_to(path_goal) > 0.5 or path_age > 4.0 or path.size() == 0:
		path = world.find_path(sim.pos, p)
		path_goal = p
		path_age = 0.0
	while path.size() > 1 and sim.pos.distance_to(path[0]) < 1.1:
		path.remove_at(0)
	var wp: Vector2 = path[0] if path.size() > 0 else p
	if path.size() <= 1:
		wp = p
	if sim.pos.distance_to(last_pos) < 0.02:
		stuck_t += DT
	else:
		stuck_t = 0.0
	last_pos = sim.pos
	if stuck_t > 2.0:
		stuck_t = 0.0
		path = PackedVector2Array()
		return {"move": Vector2(1, 0.3), "look": Vector2.ZERO}
	var far := sim.pos.distance_to(p) > 25.0 and sim.core > 34.0
	return steer(wp, far and (home_run or sim.stamina > 40.0))


func steer(wp: Vector2, sprint: bool) -> Dictionary:
	var want := Sim.bearing_to(sim.pos, wp)
	var look_yaw := want
	if sim.weaver.active:
		var dw := angle_difference(want, float(sim.weaver.angle))
		if absf(dw) < 0.6:
			look_yaw = want - signf(dw if dw != 0.0 else 1.0) * 1.1
	sim.yaw = look_yaw
	sim.pitch = 0.0
	var dir := (wp - sim.pos).normalized()
	var fwd := sim.facing()
	var right := Vector2(cos(sim.yaw), -sin(sim.yaw))
	return {"move": Vector2(dir.dot(right), dir.dot(fwd)), "sprint": sprint}
