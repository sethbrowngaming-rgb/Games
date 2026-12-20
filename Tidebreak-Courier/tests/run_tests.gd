extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd

const Rules = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const World = preload("res://scripts/world.gd")
const Bot = preload("res://scripts/bot.gd")

var passed: int = 0
var failed: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label)

func find_open(sim) -> Vector2:
	var best: Vector2 = Vector2.ZERO
	var bd: float = -1.0
	for x in range(-500, 501, 50):
		for y in range(-380, 381, 50):
			var p: Vector2 = Vector2(float(x), float(y))
			var d: float = sim.nearest_solid_dist(p)
			for sc in sim.shallow_circles():
				d = minf(d, p.distance_to(sc["pos"]) - float(sc["r"]))
			if d > bd:
				bd = d
				best = p
	return best

func calm_voyage(seed_in: int) -> Object:
	var sim = Sim.new(seed_in)
	sim.accept_offer(0)
	sim.depart()
	sim.squalls = []
	sim.logs = []
	sim.fogs = []
	sim.assist = false
	sim.wind_base_dir = 0.0
	sim.wind_base_spd = 6.0
	return sim

func run_steps(sim, n: int, inp: Dictionary) -> void:
	for i in range(n):
		sim.step(inp)

func _init() -> void:
	test_rules()
	test_world()
	test_port()
	test_sailing()
	test_heel()
	test_docking_and_pay()
	test_collision()
	test_save()
	test_determinism()
	test_bot()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func test_rules() -> void:
	check(Rules.polar(20.0) == 0.0, "no-go zone gives no drive")
	check(Rules.polar(110.0) > Rules.polar(50.0), "reach faster than close-hauled")
	check(Rules.polar(180.0) < Rules.polar(120.0), "running is slower than a broad reach")
	check(Rules.opt_boom(180.0) > Rules.opt_boom(90.0), "boom eases out as wind comes aft")
	check(Rules.opt_boom(45.0) < 15.0, "close-hauled boom is tight")
	check(Rules.rank_for(0.95) == "S" and Rules.rank_for(0.5) == "C", "rank thresholds")

func test_world() -> void:
	for sd in [1, 2, 3, 4, 5, 6, 7, 8]:
		var sim = Sim.new(sd)
		for id in Rules.port_ids():
			var b: Vector2 = sim.world["ports"][id]["berth"]
			var free: bool = true
			for s in sim.solids:
				if b.distance_to(s["pos"]) < float(s["r"]) + Rules.BOAT_R + 1.0:
					free = false
			check(free, "berth %s clear on seed %d" % [id, sd])
			var ap: Vector2 = sim.world["ports"][id]["approach"]
			check(sim.nearest_solid_dist(ap) > 8.0, "approach %s clear on seed %d" % [id, sd])
		check(sim.world["wrecks"].size() == 3, "three wrecks")
		check(sim.world["islands"].size() >= 8, "enough islands on seed %d" % sd)
		check(sim.world["stacks"].size() >= 4, "enough stacks on seed %d" % sd)
	var a = World.generate(3)
	var b2 = World.generate(3)
	var c = World.generate(4)
	check(a["stacks"].size() == b2["stacks"].size() and a["stacks"][0]["pos"] == b2["stacks"][0]["pos"], "same seed same sea")
	check(a["stacks"][0]["pos"] != c["stacks"][0]["pos"], "different seed different sea")

func test_port() -> void:
	var sim = Sim.new(1)
	check(sim.mode == "port" and sim.offers.size() == 3, "starts in port with three offers")
	check(sim.offers[0]["kind"] == "medicine", "first offer is the fresh medicine run")
	check(sim.accept_offer(0), "accept medicine")
	check(sim.accept_offer(0), "accept gears")
	check(sim.crates.size() == 2 and sim.contracts.size() == 2, "two crates stowed")
	check(int(sim.crates[0]["slot"]) >= 0 and int(sim.crates[1]["slot"]) >= 0, "crates have slots")
	check(absf(sim.lat_bias) < 0.35, "auto-stow keeps the boat reasonably balanced")
	check(sim.cargo_mass > 40.0, "cargo mass counted")
	check(not sim.move_crate(0, 8), "cannot stack on an empty slot")
	check(not sim.slot_allowed(8), "upper slots need Larger Cargo Bay")
	sim.brass = 500
	sim.scrap = 20
	check(sim.buy_upgrade("big_bay"), "buy Larger Cargo Bay")
	check(sim.slot_allowed(6) == (sim.slot_owner(0) >= 0), "upper slot allowed only on top of a crate")
	var before: float = sim.cog_h
	check(sim.buy_upgrade("keel_weights") and sim.heel_mod() < 0.8, "keel weights reduce heel")
	check(not sim.buy_upgrade("keel_weights"), "cannot buy twice")
	check(sim.depart() and sim.mode == "voyage", "depart")
	check(sim.season_idx == 0, "first voyage is Calm Trades")
	check(before >= 0.0, "cog never negative")

func test_sailing() -> void:
	var sim = calm_voyage(2)
	var spot: Vector2 = find_open(sim)
	# beam reach, wind blowing toward +x, heading +y so the leeward side is negative
	sim.dbg_place(spot, PI * 0.5, 0.0)
	run_steps(sim, 2, {})
	check(sim.off_bow > 70.0 and sim.off_bow < 115.0, "beam reach off_bow ~90, got %.1f" % sim.off_bow)
	check(sim.side < 0.0, "leeward side is port when wind blows to starboard-front")
	sim.boom = -sim.opt
	run_steps(sim, 240, {"boom_set": -sim.opt})
	var good: float = sim.speed
	check(good > 3.0, "trimmed sail drives the skiff, got %.2f" % good)
	check(sim.sail_state == "drawing", "state drawing, got %s" % sim.sail_state)
	var sim2 = calm_voyage(2)
	sim2.dbg_place(find_open(sim2), PI * 0.5, 0.0)
	run_steps(sim2, 240, {"boom_set": sim2.opt})
	check(sim2.speed < 0.5, "sail on the wrong side drives nothing, got %.2f" % sim2.speed)
	check(sim2.sail_state == "backwinded", "backwinded, got %s" % sim2.sail_state)
	var sim3 = calm_voyage(2)
	sim3.dbg_place(find_open(sim3), PI, 0.0)  # heading -x, straight into the wind
	run_steps(sim3, 240, {"boom_set": 10.0})
	check(sim3.speed < 0.6, "no drive in irons, got %.2f" % sim3.speed)
	check(sim3.sail_state == "irons", "irons, got %s" % sim3.sail_state)
	# rudder turns the boat to starboard (positive heading)
	var sim4 = calm_voyage(2)
	sim4.dbg_place(find_open(sim4), 0.0, 3.0)
	var h0: float = sim4.hdg
	run_steps(sim4, 60, {"rudder": 1.0, "boom_set": 40.0})
	check(angle_difference(h0, sim4.hdg) > 0.3, "right rudder swings heading positive")
	# assist finds the sweet spot on its own
	var sim5 = calm_voyage(2)
	sim5.assist = true
	sim5.dbg_place(find_open(sim5), PI * 0.5, 0.0)
	run_steps(sim5, 300, {})
	check(sim5.speed > 2.5, "auto-trim assist sails the boat, got %.2f" % sim5.speed)
	check(sim5.eff <= 0.93 + 0.001, "assist caps efficiency below manual mastery")

func test_heel() -> void:
	var calm = calm_voyage(3)
	calm.dbg_place(find_open(calm), PI * 0.5, 0.0)
	run_steps(calm, 200, {"boom_set": -calm.opt})
	var calm_heel: float = absf(calm.heel)
	var gale = calm_voyage(3)
	gale.wind_base_spd = 12.0
	gale.dbg_place(find_open(gale), PI * 0.5, 0.0)
	run_steps(gale, 90, {"boom_set": -26.0})
	var tight: float = absf(gale.heel)
	var eased = calm_voyage(3)
	eased.wind_base_spd = 12.0
	eased.dbg_place(find_open(eased), PI * 0.5, 0.0)
	run_steps(eased, 90, {"boom_set": -70.0})
	var loose: float = absf(eased.heel)
	check(tight > calm_heel + 10.0, "gale heels far more than calm (%.1f vs %.1f)" % [tight, calm_heel])
	check(tight > loose + 10.0, "over-trimmed heels more than eased (%.1f vs %.1f)" % [tight, loose])
	# a gale with the sheet in tight must eventually put the skiff over
	var sim = calm_voyage(3)
	sim.wind_base_spd = 15.0
	sim.dbg_place(find_open(sim), PI * 0.5, 0.0)
	run_steps(sim, 240, {"boom_set": -26.0})
	check(sim.mode == "failed" and sim.fail_reason == "capsized", "capsize in a gale with the sheet in tight, mode=%s heel=%.1f" % [sim.mode, sim.heel])
	# keel + storm sail help
	var a = calm_voyage(3)
	a.wind_base_spd = 10.0
	a.dbg_place(find_open(a), PI * 0.5, 0.0)
	run_steps(a, 90, {"boom_set": -20.0})
	var b = calm_voyage(3)
	b.wind_base_spd = 10.0
	b.upgrades["keel_weights"] = true
	b.upgrades["storm_sail"] = true
	b.dbg_place(find_open(b), PI * 0.5, 0.0)
	run_steps(b, 90, {"boom_set": -20.0})
	check(absf(b.heel) < absf(a.heel) - 3.0, "upgrades reduce heel (%.1f vs %.1f)" % [absf(b.heel), absf(a.heel)])
	# stacked, heavy cargo raises the center of gravity
	var s1 = Sim.new(3)
	s1.upgrades["big_bay"] = true
	s1.accept_offer(1)
	s1.accept_offer(0)
	var low_cog: float = s1.cog_h
	s1.auto_stow()
	var gi: int = 0 if s1.crates[0]["kind"] == "gears" else 1
	s1.crates[gi]["slot"] = 6 if int(s1.crates[1 - gi]["slot"]) != 0 else 6
	s1.crates[1 - gi]["slot"] = 0
	s1.crates[gi]["slot"] = 6
	s1._recalc_cargo()
	check(s1.cog_h > low_cog, "stacking the heavy crate high raises the center of gravity")

func test_docking_and_pay() -> void:
	var sim = Sim.new(4)
	sim.accept_offer(0)
	sim.accept_offer(0)
	sim.depart()
	sim.squalls = []
	sim.logs = []
	var dest: Dictionary = sim.world["ports"]["kettle_cove"]
	sim.dbg_place(dest["berth"], 0.0, 0.0)
	var start_brass: int = sim.brass
	run_steps(sim, 90, {})
	check(sim.mode == "result", "docking inside the berth completes the delivery, mode=%s" % sim.mode)
	check(sim.brass > start_brass, "payout credited")
	check(sim.last_result["items"].size() == 2, "both contracts delivered")
	check(sim.voyages_done == 1, "voyage counted")
	check(sim.contracts.is_empty() and sim.crates.is_empty(), "hold emptied")
	check(sim.logbook["best"].size() >= 1, "logbook records a best time")
	sim.continue_from_result()
	check(sim.mode == "port" and sim.port_id == "kettle_cove", "back in port at Kettle Cove")
	check(sim.offers.size() >= 1, "new offers at Kettle Cove")
	var has_main: bool = false
	for o in sim.offers:
		if bool(o["main"]):
			has_main = true
	check(has_main, "beacon lens run is offered after the first delivery")
	# late delivery pays less
	var s2 = Sim.new(4)
	s2.accept_offer(0)
	s2.depart()
	s2.squalls = []
	s2.logs = []
	s2.contracts[0]["t_left"] = -100.0
	s2.dbg_place(s2.world["ports"]["kettle_cove"]["berth"], 0.0, 0.0)
	var s2b: int = s2.brass
	run_steps(s2, 90, {})
	var late_pay: int = s2.brass - s2b
	var s3 = Sim.new(4)
	s3.accept_offer(0)
	s3.depart()
	s3.squalls = []
	s3.logs = []
	s3.contracts[0]["t_left"] = float(s3.contracts[0]["window"]) * 0.6
	s3.dbg_place(s3.world["ports"]["kettle_cove"]["berth"], 0.0, 0.0)
	var s3b: int = s3.brass
	run_steps(s3, 90, {})
	var fast_pay: int = s3.brass - s3b
	check(fast_pay > late_pay, "fast delivery pays more than late (%d vs %d)" % [fast_pay, late_pay])
	# a smashed crate pays nothing
	var s4 = Sim.new(4)
	s4.accept_offer(0)
	s4.depart()
	s4.squalls = []
	s4.logs = []
	s4.crates[0]["integ"] = 0.0
	s4.dbg_place(s4.world["ports"]["kettle_cove"]["berth"], 0.0, 0.0)
	var s4b: int = s4.brass
	run_steps(s4, 90, {})
	check(s4.brass == s4b, "destroyed cargo pays nothing")
	# beacon lights on the lens run
	var s5 = Sim.new(4)
	s5.voyages_done = 1
	s5.beacons_lit = 0
	s5._gen_offers()
	var mi: int = -1
	for i in range(s5.offers.size()):
		if bool(s5.offers[i]["main"]):
			mi = i
	check(mi >= 0, "main run offered")
	if mi >= 0:
		s5.accept_offer(mi)
		s5.depart()
		s5.squalls = []
		s5.logs = []
		s5.dbg_place(s5.world["ports"]["highspire"]["berth"], 0.0, 0.0)
		run_steps(s5, 90, {})
		check(s5.beacons_lit == 1 and bool(s5.last_result.get("beacon", false)), "Beacon 1 lit by the lens run")

func test_collision() -> void:
	var sim = calm_voyage(5)
	var isl: Dictionary = sim.world["islands"][3]
	var dirv: Vector2 = Vector2.from_angle(0.7)
	sim.dbg_place((isl["pos"] as Vector2) + dirv * (float(isl["r"]) + 12.0), (0.7 + PI), 5.0)
	sim.wind_base_dir = 0.7 + PI
	var h0: float = sim.hull
	run_steps(sim, 60, {"boom_set": 40.0})
	check(sim.hull < h0 or sim.grounded or sim.speed < 3.0, "island stops the skiff (hull %.1f)" % sim.hull)
	check(sim.pos.distance_to(isl["pos"]) >= float(isl["r"]) + Rules.BOAT_R - 0.01, "never inside an island")

func test_save() -> void:
	var sim = Sim.new(6)
	sim.brass = 321
	sim.scrap = 7
	sim.upgrades["storm_sail"] = true
	sim.beacons_lit = 1
	sim.voyages_done = 2
	var js: String = JSON.stringify(sim.to_save())
	var parsed = JSON.parse_string(js)
	var sim2 = Sim.new(6)
	sim2.from_save(parsed)
	check(sim2.brass == 321 and sim2.scrap == 7 and sim2.has_up("storm_sail") and sim2.beacons_lit == 1 and sim2.voyages_done == 2, "save and load round trip")

func test_determinism() -> void:
	var a = Sim.new(7)
	var b = Sim.new(7)
	for sim in [a, b]:
		sim.accept_offer(0)
		sim.depart()
	var bot_a = Bot.new()
	var bot_b = Bot.new()
	a.assist = false
	b.assist = false
	for i in range(600):
		a.step(bot_a.think(a))
		b.step(bot_b.think(b))
	check(a.pos == b.pos and a.heel == b.heel and a.hull == b.hull, "same seed and inputs give the same voyage")

func test_bot() -> void:
	var wins: int = 0
	var times: Array = []
	for sd in [1, 2, 3, 4, 5]:
		var sim = Sim.new(sd)
		sim.accept_offer(0)
		sim.accept_offer(0)
		sim.depart()
		sim.assist = false
		var bot = Bot.new()
		var steps: int = 0
		while sim.mode == "voyage" and steps < 30 * 420:
			sim.step(bot.think(sim))
			steps += 1
		var ok: bool = sim.mode == "result" and sim.last_result["total"] > 0
		if ok:
			wins += 1
			times.append(snappedf(float(steps) / 30.0, 0.1))
		print("  bot leg 1 seed %d: mode=%s steps=%d (%.0fs) hull=%.0f water=%.0f heel=%.0f brass=%d" % [sd, sim.mode, steps, steps / 30.0, sim.hull, sim.water, sim.heel, sim.brass])
	print("  bot leg 1 wins: %d/5, times %s" % [wins, str(times)])
	check(wins >= 4, "bot completes the tutorial run on at least 4 of 5 seeds (got %d)" % wins)
