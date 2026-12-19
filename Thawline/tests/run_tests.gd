extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd
## Logic tests for the simulation, plus a bot balance report.

const R = preload("res://scripts/rules.gd")
const SimC = preload("res://scripts/sim.gd")
const Bot = preload("res://tests/bot.gd")

var passed := 0
var failed := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL  ", label)


func fresh(seed_v: int = 7) -> SimC:
	var s := SimC.new()
	s.setup(seed_v, false)
	return s


func run_for(s: SimC, sec: float, inp: Dictionary = {}) -> void:
	var n := int(sec * 60.0)
	for i in range(n):
		s.step(1.0 / 60.0, inp)
		s.events.clear()


func _init() -> void:
	# --- world
	var s := fresh()
	check(s.cores.size() == 8, "eight cores")
	check(absf(s.world.height(0.0, 0.0)) < 0.05, "ground flat under the rig")
	check(absf(s.world.height(s.world.relay_pos.x, s.world.relay_pos.z)) < 0.6, "ground flat at the relay")
	check(s.world.height(R.FIELD + 5.0, 0.0) > 5.0, "the rim rises")
	for c in s.cores:
		check(s.world.crevasse_at(c.pos, 3.0) < 0, "core %d clear of crevasses" % c.id)
	var boxes := 0
	for c in s.cores:
		if c.box:
			boxes += 1
	check(boxes >= R.DATA_NEEDED + 1, "enough black boxes to also buy something")

	# --- determinism
	var a := fresh(3)
	var b := fresh(3)
	var m1 := {}
	var m2 := {}
	for i in range(1800):
		a.step(1.0 / 60.0, Bot.think(a, m1))
		b.step(1.0 / 60.0, Bot.think(b, m2))
		a.events.clear()
		b.events.clear()
	check(a.pos.is_equal_approx(b.pos) and is_equal_approx(a.body, b.body), "same seed, same run")

	# --- thump reveals cores in range only
	s = fresh()
	s.step(1.0 / 60.0, {"actions": ["thump"]})
	check(s.cores[0].reveal_t > 0.0, "thump reveals the near core")
	check(s.cores[7].reveal_t == 0.0, "thump leaves the far core hidden")
	check(s.noises.size() == 1, "thump makes noise")
	var cd0: float = s.thump_cd
	s.step(1.0 / 60.0, {"actions": ["thump"]})
	check(s.noises.size() == 1 and s.thump_cd <= cd0, "thump has a cooldown")

	# --- drilling and carrying
	s = fresh()
	var c0: SimC.Core = s.cores[0]
	s.pos = c0.pos + Vector3(5.0, 0.0, 0.0)
	run_for(s, 4.0, {"drill": true})
	check(not s.drilling and s.carry < 0, "cannot drill from 5 m")
	s.pos = c0.pos + Vector3(1.0, 0.0, 0.0)
	run_for(s, 1.0, {"drill": true})
	check(s.drilling and s.carry < 0, "drilling takes time")
	check(s.noise_now == 0.0 and s._sources().size() >= 1, "drilling is a noise source")
	run_for(s, 2.0, {"drill": true})
	check(s.carry == 0 and c0.state == "carried", "core comes out after the drill time")
	check(s.echoes.size() >= 1, "opening the vent wakes a Static")

	# --- feeding the furnace
	var fuel0: float = s.fuel
	var res0: float = s.res
	s.pos = s.world.hatch_pos() + Vector3(0.5, 0.0, 0.5)
	s.step(1.0 / 60.0, {"actions": ["use"]})
	check(s.thaw_job != null and s.carry < 0, "core goes into the hatch")
	run_for(s, 7.0)
	check(s.fuel > fuel0 + 20.0, "burning ice adds BTU")
	check(s.res > res0 + 4.0, "burning ice raises Resonance")
	check(s.thaw_job == null and c0.state == "burned", "thaw completes")

	# --- chain-thaw doubles a volatile core when the furnace is hot
	s = fresh()
	s.fuel = 200.0
	s.furnace = 90.0
	var v: SimC.Core = s.cores[7]
	v.state = "carried"
	s.carry = 7
	s.pos = s.world.hatch_pos()
	s.step(1.0 / 60.0, {"actions": ["use"]})
	check(s.thaw_mult == 2.0, "hot furnace chain-thaws a volatile core")

	# --- black box gives Archive Data
	s = fresh()
	var mb: SimC.Core = s.cores[4]
	mb.state = "carried"
	s.carry = 4
	s.pos = s.world.hatch_pos()
	s.step(1.0 / 60.0, {"actions": ["use"]})
	run_for(s, 8.0)
	check(s.data == 1, "a thawed black box gives Archive Data")

	# --- shroud
	s = fresh()
	s.fuel = 200.0
	s.furnace = 80.0
	s.pos = s.world.rig_pos + Vector3(0.0, 0.0, 5.0)
	var heat_open: float = s.eff_heat()
	s.step(1.0 / 60.0, {"actions": ["shroud"]})
	check(s.shroud and s.eff_heat() < heat_open * 0.3, "shroud cuts the furnace signature")
	s.pos = Vector3(60.0, 0.0, 60.0)
	s.step(1.0 / 60.0, {"actions": ["shroud"]})
	check(s.shroud, "shroud only toggles near the rig")
	s.res = 60.0
	var rs := s.res
	run_for(s, 10.0)
	check(s.res < rs - 8.0, "shroud drains Resonance fast")

	# --- cold, warmth, freezing
	s = fresh()
	s.pos = Vector3(60.0, 0.0, 0.0)
	var bd: float = s.body
	run_for(s, 10.0)
	check(s.body < bd - 3.0, "outdoors you lose heat")
	s = fresh()
	s.body = 40.0
	s.fuel = 150.0
	s.furnace = 70.0
	s.pos = s.world.rig_pos + Vector3(0.0, 0.0, 4.5)
	run_for(s, 10.0)
	check(s.body > 50.0, "the furnace warms you")
	s = fresh()
	s.body = 2.0
	s.pos = Vector3(70.0, 0.0, 0.0)
	run_for(s, 8.0)
	check(s.finished and s.result == "frozen", "freezing ends the run")

	# --- Static: hears noise, ignores silence, hunts the drill
	s = fresh()
	s.pos = Vector3(60.0, 0.0, 60.0)
	s.furnace = 0.0
	s.fuel = 0.0
	s._spawn_static(Vector3(70.0, 0.0, 60.0), Vector3(70.0, 0.0, 60.0), false)
	var e: SimC.Echo = s.echoes[0]
	run_for(s, 6.0)
	check(e.state != "investigate", "a Static ignores a silent, still player 10 m away")
	s.step(1.0 / 60.0, {"actions": ["thump"]})
	check(e.state == "investigate", "a thump brings the Static")
	var d_before: float = Vector2(e.pos.x - s.pos.x, e.pos.z - s.pos.z).length()
	run_for(s, 3.0)
	var d_after: float = Vector2(e.pos.x - s.pos.x, e.pos.z - s.pos.z).length()
	check(d_after < d_before - 2.0 or s.stats["hits"] > 0, "the Static closes in")

	# --- flare blinds
	s = fresh()
	s.pos = Vector3(60.0, 0.0, 60.0)
	s.facing = 0.0
	s._spawn_static(Vector3(60.0, 0.0, 69.0), Vector3(60.0, 0.0, 69.0), false)
	s.step(1.0 / 60.0, {"actions": ["flare"]})
	check(s.echoes[0].state == "stunned" and s.flares == R.FLARE_START - 1, "flare blinds a Static")

	# --- Static hit
	s = fresh()
	s.pos = Vector3(60.0, 0.0, 60.0)
	var bh: float = s.body
	s._spawn_static(s.pos + Vector3(0.5, 0.0, 0.0), s.pos, false)
	run_for(s, 0.3)
	check(s.body < bh - 10.0 and s.stagger_t > 0.0, "a touching Static hurts and staggers")

	# --- Frost-Walker
	s = fresh()
	s.res = 90.0
	s.fuel = 300.0
	s.furnace = 100.0
	run_for(s, 0.5)
	var has_w := false
	for x in s.echoes:
		if x.kind == "walker":
			has_w = true
	check(has_w, "critical Resonance raises a Frost-Walker")
	run_for(s, 8.0)
	check(s.footprints.size() > 0, "it leaves cold prints")

	# --- crevasse
	s = fresh()
	var cv: Dictionary = s.world.crevasses[0]
	var cvp: Vector3 = cv["pos"]
	var kc: SimC.Core = s.cores[1]
	kc.state = "carried"
	s.carry = 1
	s.pos = cvp + Vector3(0.0, 0.0, 12.0)
	var toward := Vector3(cvp.x - s.pos.x, 0.0, cvp.z - s.pos.z).normalized()
	run_for(s, 4.0, {"move": toward})
	check(s.stats["falls"] >= 1 and s.carry < 0, "a crevasse swallows the core and hauls you back")

	# --- relay
	s = fresh()
	s.data = 2
	s.pos = s.world.relay_pos + Vector3(1.0, 0.0, 1.0)
	s.step(1.0 / 60.0, {"actions": ["use"]})
	check(s.relay_open, "terminal opens")
	s.step(1.0 / 60.0, {"actions": ["buy_power"]})
	check(s.relay_on and s.data == 0, "powering the relay costs two Archive Data")
	run_for(s, 6.5)
	check(s.finished and s.result == "win", "powered relay wins the sector")
	s = fresh()
	s.data = 1
	s.pos = s.world.relay_pos + Vector3(1.0, 0.0, 1.0)
	s.step(1.0 / 60.0, {"actions": ["use"]})
	s.step(1.0 / 60.0, {"actions": ["buy_power"]})
	check(not s.relay_on, "one Archive Data is not enough to power it")
	s.step(1.0 / 60.0, {"actions": ["buy_suit"]})
	check(s.upg["suit"] and s.data == 0, "the insulated suit costs one")

	# --- weather
	s = fresh()
	run_for(s, 160.0)
	check(s.storm > 0.4, "the first blizzard has arrived by t=160")

	# --- mimic flare
	s = fresh()
	s.pos = Vector3(40.0, 0.0, 10.0)
	s.t = 100.0
	s.res = 20.0
	s.mimic_cd = 0.0
	s.step(1.0 / 60.0, {})
	check(bool(s.mimic["on"]), "a false flare lights when you are far out")

	# --- bot: balance report
	var wins := 0
	var times: Array = []
	for sd in [3, 7, 11, 19, 23]:
		var bs := fresh(sd)
		bs.guided = false
		var bm := {}
		var steps := 0
		while not bs.finished and steps < 60 * 1500:
			bs.step(1.0 / 60.0, Bot.think(bs, bm))
			bs.events.clear()
			steps += 1
		var tag := "%s %ds cores=%d data=%d hits=%d falls=%d res_end=%d body_min=%d" % [bs.result if bs.finished else "timeout", int(bs.t), bs.stats["cores"], bs.data_found, bs.stats["hits"], bs.stats["falls"], int(bs.res), int(bs.stats["min_body"])]
		print("BOT seed ", sd, " ", tag)
		if bs.result == "win":
			wins += 1
			times.append(bs.t)
	print("BOT wins ", wins, "/5")

	print("TESTS passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)
