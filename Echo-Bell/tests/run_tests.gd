extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const World = preload("res://scripts/world.gd")
const Bot = preload("res://tests/bot.gd")

var passed := 0
var failed := 0


func check(cond: bool, name: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", name)


func new_profile() -> Dictionary:
	return {"credits": R.START_CREDITS, "upgrades": {}, "decoys": R.START_DECOYS, "foam": R.START_FOAM, "hull": 100.0, "dives": 0}


func make_sim(cid: String, enemies: bool = true, up: Dictionary = {}, seed_v: int = -1):
	var s = Sim.new()
	s.enemies_enabled = enemies
	var p := new_profile()
	p["upgrades"] = up
	s.setup(p, cid, seed_v)
	return s


func run_steps(s, secs: float, inp: Dictionary = {}) -> void:
	var n := int(secs * 60.0)
	for i in range(n):
		s.step(1.0 / 60.0, inp)
		s.events.clear()


func _init() -> void:
	test_world()
	test_buoyancy()
	test_noise_and_creatures()
	test_emp_and_stalker()
	test_claw_and_cargo()
	test_leaks_and_end()
	test_bot_runs()
	print("")
	print("Echo Bell tests: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
func test_world() -> void:
	print("-- world")
	var w = World.new(11, "shallow")
	check(w.heights.size() == (R.GX + 1) * (R.GZ + 1), "grid size")
	var cx: float = w.center_x(0.0)
	check(w.floor_at(cx, 0.0) < -8.0, "start water is deep enough: %.1f" % w.floor_at(cx, 0.0))
	check(w.floor_at(w.center_x(400.0), 400.0) < -100.0, "far canyon is deep: %.1f" % w.floor_at(w.center_x(400.0), 400.0))
	var x2: float = R.X0 + 8.0 * R.CELL
	var z2: float = R.Z0 + 9.0 * R.CELL
	check(absf(w.floor_at(x2, z2) - w.raw_height(x2, z2)) < 0.01, "grid node equals raw height")
	check(w.pillars.size() >= 6, "pillar count %d" % w.pillars.size())
	var wb = World.new(23, "boxes")
	check(not wb.wreck_by_kind("freighter").is_empty(), "freighter exists for boxes")
	var wc = World.new(37, "caldera1")
	check(not wc.wreck_by_kind("caldera").is_empty(), "caldera exists")
	check(wc.vents.size() == 4, "four vents")
	# the canyon floor must stay deeper than the bell at the wreck sites
	var fw: Dictionary = wb.wreck_by_kind("freighter")
	check(wb.wreck_world(fw, Vector3(7.1, 3.5, -9.0)).y < -20.0, "freighter box is underwater")


func test_buoyancy() -> void:
	print("-- buoyancy")
	var s = make_sim("shallow", false)
	s.pos = Vector3(s.pos.x, -30.0, 40.0)
	s.pos.x = s.world.center_x(40.0)
	run_steps(s, 6.0, {"ballast": 1.0})
	check(s.vel.y > 0.8, "blown ballast rises: vy=%.2f" % s.vel.y)
	var s2 = make_sim("shallow", false)
	s2.pos = Vector3(s2.world.center_x(40.0), -10.0, 40.0)
	run_steps(s2, 6.0, {"ballast": -1.0})
	check(s2.vel.y < -0.8, "flooded ballast sinks: vy=%.2f" % s2.vel.y)
	# cargo makes the bell heavier
	var s3 = make_sim("shallow", false)
	s3.pos = Vector3(s3.world.center_x(200.0), -20.0, 200.0)
	for i in range(4):
		s3.cargo.append({"type": "safe", "id": i})
	run_steps(s3, 4.0, {})
	check(s3.vel.y < -0.4, "loaded bell sinks at neutral ballast: vy=%.2f" % s3.vel.y)
	# thrust moves the bell, power gating
	var s4 = make_sim("shallow", false)
	run_steps(s4, 4.0, {"thrust": 1.0})
	check(Vector2(s4.vel.x, s4.vel.z).length() > 2.0, "thrust moves the bell")
	var s5 = make_sim("shallow", false)
	s5.breakers[0] = false
	run_steps(s5, 3.0, {"thrust": 1.0})
	check(Vector2(s5.vel.x, s5.vel.z).length() < 0.5, "breaker off kills propulsion")
	# oxygen and battery drain
	var s6 = make_sim("shallow", false)
	run_steps(s6, 30.0, {})
	check(s6.oxygen < 100.0 and s6.oxygen > 90.0, "oxygen drains slowly: %.1f" % s6.oxygen)
	check(s6.battery < s6.battery_cap, "battery drains")
	var s7 = make_sim("shallow", false)
	s7.breakers[3] = false
	run_steps(s7, 30.0, {})
	check(s7.oxygen < s6.oxygen - 3.0, "scrubber off burns air faster")
	# floor collision
	var s8 = make_sim("shallow", false)
	s8.pos = Vector3(s8.world.center_x(30.0), -14.0, 30.0)
	run_steps(s8, 12.0, {"ballast": -1.0})
	var fl: float = s8.world.floor_at(s8.pos.x, s8.pos.z)
	check(s8.pos.y > fl + 0.5, "bell does not sink into the floor (y=%.1f floor=%.1f)" % [s8.pos.y, fl])
	# hull rating: deeper than rating hurts
	var s9 = make_sim("shallow", false)
	s9.pos = Vector3(s9.world.center_x(300.0), -150.0, 300.0)
	var h0: float = s9.hull
	run_steps(s9, 10.0, {"ballast": -0.2})
	check(s9.hull < h0, "pressure damages hull beyond rating")


func test_noise_and_creatures() -> void:
	print("-- noise & creatures")
	var s = make_sim("shallow", true)
	var e: Dictionary = s.eels[0]
	check(e["state"] == "sleep", "eel starts asleep")
	# bell far from the eel, quiet: eel stays asleep
	s.pos = Vector3(s.world.center_x(20.0), -12.0, 20.0)
	run_steps(s, 3.0, {})
	check(s.eels[0]["state"] == "sleep", "quiet bell far away: eel sleeps")
	# narrow ping nearly silent
	s.step(1.0 / 60.0, {"actions": ["mode"]})
	s.ping_cd = 0.0
	s.step(1.0 / 60.0, {"actions": ["ping"]})
	check(s.noise_level < 12.0 and s.noise_level > 5.0, "narrow ping is quiet: %.1f" % s.noise_level)
	# wide ping very loud
	var s2 = make_sim("shallow", true)
	s2.pos = Vector3(s2.world.center_x(20.0), -12.0, 20.0)
	s2.step(1.0 / 60.0, {"actions": ["ping"]})
	check(s2.noise_level > 95.0, "wide ping is loud: %.1f" % s2.noise_level)
	check(s2.pings.size() == 1, "ping recorded")
	run_steps(s2, 1.0, {})
	check(s2.eels[0]["state"] == "hunt", "wide ping wakes the Echo-Eater (state %s)" % s2.eels[0]["state"])
	check(s2.woke, "woke flag set")
	# a quiet bell lets it lose interest
	var s3 = make_sim("shallow", true)
	var ep: Vector3 = s3.eels[0]["pos"]
	s3.pos = ep + Vector3(0, 0, -45.0)
	s3.step(1.0 / 60.0, {"actions": ["ping"]})
	run_steps(s3, 0.5, {})
	s3.breakers = [false, false, false, false]
	for k in range(3):
		s3.pos = ep + Vector3(0, 0, -150.0)
		s3.vel = Vector3.ZERO
		run_steps(s3, 8.0, {})
	check(s3.eels[0]["state"] in ["linger", "roam"], "silent bell: eel gives up (%s)" % s3.eels[0]["state"])
	# decoy draws the eel
	var s4 = make_sim("shallow", true)
	s4.pos = Vector3(s4.world.center_x(50.0), -20.0, 50.0)
	s4.eels[0]["pos"] = s4.pos + Vector3(40, 3, 60)
	s4.eels[0]["state"] = "roam"
	s4.eels[0]["wp"] = s4.eels[0]["pos"]
	s4.breakers = [false, false, false, true]
	s4.step(1.0 / 60.0, {"actions": ["decoy"]})
	check(s4.decoys.size() == 1, "decoy launched")
	check(s4.decoys_left == R.START_DECOYS - 1, "decoy consumed")
	run_steps(s4, 3.0, {})
	check(s4.eels[0]["state"] == "hunt" and s4.eels[0]["target_kind"] == "decoy", "eel chases the decoy")
	# bite damages the hull
	var s5 = make_sim("shallow", true)
	s5.pos = Vector3(s5.world.center_x(60.0), -25.0, 60.0)
	s5.eels[0]["pos"] = s5.pos + Vector3(4.0, 0, 3.0)
	s5.eels[0]["state"] = "hunt"
	s5.step(1.0 / 60.0, {"actions": ["blow"]})
	run_steps(s5, 1.5, {})
	check(s5.bites >= 1 and s5.hull < 100.0, "loud bell gets bitten (hull %.1f)" % s5.hull)


func test_emp_and_stalker() -> void:
	print("-- jellies & stalker")
	var s = make_sim("boxes", true)
	check(s.jellies.size() == 4, "jelly clusters spawn")
	var jp: Vector3 = s.jellies[0]["pos"]
	s.pos = jp + Vector3(3, 0, 0)
	run_steps(s, 0.2, {})
	check(s.emp_t > 5.0, "jelly EMP trips the breakers")
	check(not s.power_on(1), "lights gated during EMP")
	run_steps(s, 11.0, {})
	check(s.emp_t <= 0.0 and s.power_on(1), "breakers return after 10 s")
	var c = make_sim("caldera1", true)
	check(c.stalkers.size() == 1, "stalker spawns for Caldera")
	var sp: Vector3 = c.stalkers[0]["pos"]
	c.pos = sp + Vector3(0, 6.0, -36.0)
	run_steps(c, 1.0, {})
	check(c.stalkers[0]["state"] == "chase", "lit bell near the Stalker is hunted")
	var d = make_sim("caldera1", true)
	var sp2: Vector3 = d.stalkers[0]["pos"]
	d.pos = sp2 + Vector3(0, 9.0, -36.0)
	d.breakers = [false, false, false, false]
	run_steps(d, 3.0, {})
	check(d.stalkers[0]["state"] == "patrol", "dark bell is ignored by the Stalker")
	# silent running breaks a lock: lit bell is hunted, then goes cold and the Stalker gives up without biting
	var f = make_sim("caldera1", true)
	var sp3: Vector3 = f.stalkers[0]["pos"]
	f.pos = sp3 + Vector3(0, 3.0, -30.0)
	f.thrust = 0.5
	run_steps(f, 1.0, {})
	check(f.stalkers[0]["state"] == "chase", "stalker locks on before silent running")
	f.breakers = [false, false, false, true]
	f.thrust = 0.0
	run_steps(f, 6.0, {})
	check(f.stalkers[0]["state"] != "chase", "cutting the power breaks the Stalker's lock")
	check(f.bites == 0, "no bite while running cold")


func test_claw_and_cargo() -> void:
	print("-- claw & cargo")
	var s = make_sim("shallow", false)
	var it: Dictionary = {}
	for i in s.items:
		if i["type"] == "scrap":
			it = i
			break
	s.pos = (it["pos"] as Vector3) + Vector3(0, 1.5, -3.0)
	s.vel = Vector3.ZERO
	s.heading = 0.0
	var iv: Vector3 = (it["pos"] as Vector3) - s.pos
	var aim := {"aim_yaw": atan2(iv.x, iv.z), "aim_pitch": atan2(iv.y, Vector2(iv.x, iv.z).length())}
	var inp := aim.duplicate()
	inp["actions"] = ["claw"]
	s.step(1.0 / 60.0, inp)
	check(s.claw["active"], "claw starts")
	run_steps(s, 2.5, aim)
	check(s.cargo_count("scrap") == 1, "scrap secured")
	check(s.cargo_weight() == 7.0, "cargo weight 7")
	# chain needs cutting, takes longer
	var s2 = make_sim("shallow", false)
	var safe: Dictionary = {}
	for i2 in s2.items:
		if i2["type"] == "safe":
			safe = i2
			break
	s2.pos = (safe["pos"] as Vector3) + Vector3(-4.0, 1.0, 0)
	s2.vel = Vector3.ZERO
	var iv2: Vector3 = (safe["pos"] as Vector3) - s2.pos
	var aim2 := {"aim_yaw": atan2(iv2.x, iv2.z), "aim_pitch": atan2(iv2.y, Vector2(iv2.x, iv2.z).length())}
	var inp2 := aim2.duplicate()
	inp2["actions"] = ["claw"]
	s2.step(1.0 / 60.0, inp2)
	run_steps(s2, 1.0, aim2)
	check(s2.noise_level >= R.NOISE_CHAIN - 1.0, "chain cutting is loud: %.0f" % s2.noise_level)
	run_steps(s2, 1.2, aim2)
	check(s2.cargo_count("safe") == 0, "chain cut done, safe not yet grabbed at 2.2 s")
	run_steps(s2, 2.0, aim2)
	check(s2.cargo_count("safe") == 1, "safe secured after chain cut")
	# drop returns it to the sea floor
	s2.step(1.0 / 60.0, {"actions": ["drop"]})
	check(s2.cargo.is_empty(), "drop empties rack")
	run_steps(s2, 15.0, {})
	var dropped: Dictionary = s2.items[s2.items.size() - 1]
	check(not dropped["falling"], "dropped item reached the floor")
	# rack full
	var s3 = make_sim("shallow", false)
	for k in range(R.MAX_CARGO):
		s3.cargo.append({"type": "scrap", "id": 100 + k})
	s3.step(1.0 / 60.0, {"actions": ["claw"]})
	check(not s3.claw["active"], "claw refuses when rack full")


func test_leaks_and_end() -> void:
	print("-- leaks, foam, settlement")
	var s = make_sim("shallow", false)
	s.damage(22.0, "test")
	check(s.leaks.size() >= 2, "damage opens leaks")
	var h1: float = s.hull
	run_steps(s, 5.0, {})
	check(s.hull < h1, "leaks drain hull")
	var n0: int = s.leaks.size()
	s.step(1.0 / 60.0, {"actions": ["foam"]})
	check(s.leaks.size() == n0 - 1 and s.foam_left == R.START_FOAM - 1, "foam seals a leak")
	# silent running
	var s2 = make_sim("shallow", false)
	s2.step(1.0 / 60.0, {"actions": ["silent"]})
	check(not s2.breakers[0] and not s2.breakers[1] and not s2.breakers[2] and s2.breakers[3], "silent running keeps the scrubber")
	s2.step(1.0 / 60.0, {"actions": ["silent"]})
	check(s2.breakers[0] and s2.breakers[1] and s2.breakers[2], "silent running toggles back")
	# oxygen out
	var s3 = make_sim("shallow", false)
	s3.oxygen = 0.01
	run_steps(s3, 1.0, {})
	check(s3.finished and s3.result == "oxygen", "out of air ends the dive")
	check(s3.summary_data["fee"] == R.FEE_RESCUE, "rescue fee charged")
	# blow ballast rises and surfaces; settlement pays
	var s4 = make_sim("shallow", false)
	s4.pos = Vector3(s4.world.center_x(50.0), -35.0, 50.0)
	s4.max_depth = 35.0
	s4.t = 30.0
	s4.cargo.append({"type": "safe", "id": 1})
	for k in range(3):
		s4.cargo.append({"type": "scrap", "id": 10 + k})
	s4.step(1.0 / 60.0, {"actions": ["blow"]})
	run_steps(s4, 25.0, {"ballast": 1.0})
	check(s4.finished and s4.result == "surfaced", "blown ballast reaches the surface (%s y=%.1f)" % [s4.result, s4.pos.y])
	var sm: Dictionary = s4.summary_data
	check(sm["done"], "contract complete with safe + 3 scrap")
	check(sm["value"] == 400 + 45, "sale value 445, got %d" % int(sm["value"]))
	check(sm["pay"] == 120, "contract pay")
	check(sm["bonus"] == 0 or sm["bonus"] == 150, "ghost bonus is 0 or 150")


func test_bot_runs() -> void:
	print("-- autopilot dives")
	for cid in ["shallow", "boxes", "caldera1"]:
		var up := {}
		if cid != "shallow":
			up = {"hull1": true, "battery1": true}
		var s = make_sim(cid, false, up)
		var mem := {}
		var steps := 0
		var limit := 60 * 560
		while not s.finished and steps < limit:
			var inp: Dictionary = Bot.think(s, mem)
			s.step(1.0 / 60.0, inp)
			s.events.clear()
			steps += 1
		var res: String = s.result if s.finished else "timeout"
		print("   %s (no enemies): %s in %.0f s, depth %.0f, hull %.0f, O2 %.0f, batt %.0f, cargo %d" % [cid, res, s.t, s.max_depth, s.hull, s.oxygen, s.battery, s.cargo.size()])
		check(s.finished and s.result == "surfaced", "%s: bot surfaces" % cid)
		if s.finished:
			check(s.summary_data["done"], "%s: bot completes the contract" % cid)
	# with creatures: report how often the dumb bot makes it
	for cid2 in ["shallow", "boxes", "caldera1"]:
		var wins := 0
		var tries := 4
		for k in range(tries):
			var up2 := {}
			if cid2 != "shallow":
				up2 = {"hull1": true, "battery1": true}
			var s2 = make_sim(cid2, true, up2, 100 + k * 17)
			var mem2 := {}
			var n := 0
			while not s2.finished and n < 60 * 600:
				s2.step(1.0 / 60.0, Bot.think(s2, mem2))
				s2.events.clear()
				n += 1
			if s2.finished and s2.result == "surfaced" and s2.summary_data["done"]:
				wins += 1
		print("   %s (with creatures, loud bot): %d/%d complete" % [cid2, wins, tries])
		var swins := 0
		for k2 in range(tries):
			var up3 := {}
			if cid2 != "shallow":
				up3 = {"hull1": true, "battery1": true}
			var s3 = make_sim(cid2, true, up3, 100 + k2 * 17)
			var mem3 := {"stealth": true}
			var n3 := 0
			while not s3.finished and n3 < 60 * 600:
				s3.step(1.0 / 60.0, Bot.think(s3, mem3))
				s3.events.clear()
				n3 += 1
			if s3.finished and s3.result == "surfaced" and s3.summary_data["done"]:
				swins += 1
		print("   %s (with creatures, stealth bot: lights+sonar off, half thrust): %d/%d complete" % [cid2, swins, tries])
