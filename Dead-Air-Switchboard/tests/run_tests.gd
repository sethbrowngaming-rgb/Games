extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd
const Rules = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const Bot = preload("res://scripts/bot.gd")
var passed := 0
var failed := 0

func ok(c: bool, what: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("  FAIL ", what)

func fresh(n := 1, s := 1):
	var sim = Sim.new(s)
	sim.tutorial = false
	sim.start_night(n)
	return sim

func run(sim, secs: float) -> void:
	for i in int(secs * 20.0):
		sim.tick(0.05)

func put(sim, id: String, line := 0) -> void:
	sim.todo = [{"t": 9999.0, "type": "call", "id": "gus"}]
	sim.lines[line] = {"call": sim.world.by_id[id], "state": "ring", "age": 0.0, "ring": 0.0, "heard": false,
		"asked": false, "jack": -1, "seat": 0.0, "left": 0.0, "freeze": 0.0}

func play(style: String, s: int):
	var sim = Sim.new(s)
	var bot = Bot.new(sim, style)
	sim.start_night(1)
	var guard := 0
	while guard < 60000:
		guard += 1
		sim.tick(0.05)
		bot.tick(0.05)
		sim.events.clear()
		if sim.phase == "dawn":
			bot.shop()
			sim.next_night()
		if sim.phase in ["over", "end"]:
			break
	return sim

func _init() -> void:
	var sim = fresh()
	var w = sim.world
	# --- data
	for c in w.data.calls:
		for k in ["open", "see", "ok", "cut"]:
			ok(w.clip_len(c.id + "_" + k) > 0.3, "voice clip " + c.id + "_" + k)
			ok(ResourceLoader.exists("res://assets/voice/%s_%s.ogg" % [c.id, k]), "file " + c.id + "_" + k)
		if c.kind == "real":
			ok(w.clip_len(c.id + "_again") > 0.3, "real callers rephrase: " + c.id)
			ok(w.sector_of(c.marker) != "", "marker exists: " + c.id)
			ok((c.tells as Array).is_empty(), "real callers have no tells: " + c.id)
		else:
			ok((c.tells as Array).size() >= 3, "phantoms have three tells or more: " + c.id)
		if (c.tells as Array).has("tape"):
			ok(w.voices.has(c.id + "_tape"), "tape reveal: " + c.id)
		if (c.tells as Array).has("wind") and c.marker != "station" and w.sector_of(c.marker) != "":
			ok(w.storm_at(2, c.marker) and float(c.wind) == 0.0, "wind tell contradicts the radar: " + c.id)
	# --- answering, asking, patching
	put(sim, "june")
	sim.answer(0)
	run(sim, 1.0)
	ok(sim.speech.clip == "june_open", "caller speaks when answered")
	sim.say_again()
	ok(sim.speech.clip == "june_again", "a living caller rephrases")
	ok(sim.patch(0, 1), "patch accepted")
	run(sim, 1.0)
	ok(sim.stats.saved == 1 and sim.status_of("june").begins_with("HOME"), "right tower saves, ledger updated")
	run(sim, 8.0)
	ok(sim.lines[0] == null, "line clears after the goodbye")
	put(sim, "dale")
	sim.patch(0, 2)
	run(sim, 1.0)
	ok(sim.stats.misroute == 1, "wrong tower is a misroute")
	sim = fresh()
	put(sim, "echo_dale")
	sim.answer(0)
	run(sim, 1.0)
	sim.say_again()
	ok(sim.speech.clip == "echo_dale_open", "an echo repeats itself exactly")
	ok(sim.compass_pull() > 0.9, "compass reacts to an echo")
	ok(sim.scope().ghost, "scope shows a double trace")
	sim.record()
	run(sim, 2.5)
	sim.play_slow()
	ok(sim.speech.clip == "echo_dale_tape", "slow tape plays the hidden voice")
	sim.cut()
	ok(sim.stats.clean == 1, "cutting a phantom is a clean line")
	sim = fresh()
	put(sim, "echo_dale")
	sim.patch(0, 4)
	run(sim, 1.0)
	ok(sim.presence > 50.0 and sim.fuel < 93.0, "patching a phantom home costs dearly")
	put(sim, "june", 1)
	sim.answer(1)
	sim.cut()
	ok(sim.stats.lost == 1, "cutting a real caller loses them")
	sim = fresh()
	put(sim, "june")
	run(sim, 36.0)
	ok(sim.stats.lost == 1 and sim.lines[0] == null, "ignored callers give up")
	# --- cabin
	sim = fresh()
	put(sim, "gus")
	sim.lines[0] = null
	sim.dish = false
	run(sim, 200.0)
	var warm: float = sim.temp
	sim.dish = true
	run(sim, 200.0)
	ok(warm > 18.0 and sim.temp < 8.0, "dish steals heat (%.1f vs %.1f)" % [warm, sim.temp])
	ok(sim.seat_time() > 0.6, "cold hands patch slowly")
	sim = fresh()
	put(sim, "drift")
	run(sim, 16.0)
	var ice := -1
	for j in 5:
		if sim.frozen[j] > 0.0:
			ice = j
	ok(ice >= 0, "the Drift freezes a jack")
	put(sim, "june", 1)
	ok(not sim.patch(1, ice), "frozen jack refuses a plug")
	for i in Rules.CHIPS:
		sim.chip(ice)
	ok(sim.frozen[ice] == 0.0, "ice can be chipped off")
	sim = fresh()
	sim.todo = [{"t": 0.1, "type": "crawler", "id": ""}, {"t": 9999.0, "type": "call", "id": "gus"}]
	run(sim, 22.0)
	ok(sim.blown.heater, "ignored Line-Crawler shorts the heater")
	sim.flip("heater")
	ok(sim.heater_on() and sim.fuses == 1, "a fuse brings it back")
	sim = fresh(2)
	sim.todo = [{"t": 0.1, "type": "surge", "id": ""}, {"t": 9999.0, "type": "call", "id": "gus"}]
	run(sim, 1.0)
	ok(not sim.lights_on() and not sim.dish_on(), "surge blacks out the cabin")
	sim.fuses = 0
	for i in 3:
		sim.flip("main")
	ok(sim.gen_on(), "no fuses: it can still be bodged")
	sim.breaker.main = false
	sim.temp = -10.0
	sim.cold = 99.0
	run(sim, 5.0)
	ok(sim.ending == "frozen", "you can freeze")
	# --- radio log, shop, save
	sim = fresh()
	put(sim, "gus")
	sim.lines[0] = null
	sim.tune(87.2)
	run(sim, 2.5)
	ok(sim.logs_found[0] and sim.speech.clip == "log_0", "hidden log found by tuning")
	sim.money = 100
	sim.fuel = 50.0
	ok(sim.buy("diesel") and sim.fuel == 85.0 and sim.money == 65, "diesel")
	ok(sim.buy("gloves") and not sim.buy("gloves"), "upgrades sell once")
	var d = JSON.parse_string(JSON.stringify(sim.save_data()))
	var s2 = Sim.new(3)
	s2.load_data(d)
	ok(s2.money == sim.money and s2.upgrades.has("gloves") and s2.logs_found[0], "save round trip")
	# --- Hal
	sim = fresh(2)
	put(sim, "hal")
	sim.patch(0, 4)
	run(sim, 12.0)
	ok(sim.ending in ["relieved"], "putting Hal through is its own ending (%s)" % sim.ending)
	# --- whole shifts
	var wins := 0
	var fuel_low := 100.0
	for s in range(1, 13):
		var r = play("careful", s)
		if r.phase == "end":
			wins += 1
		else:
			print("  careful seed ", s, " ended ", r.ending, " night ", r.night, " t ", int(r.t))
		fuel_low = minf(fuel_low, r.fuel)
		if s == 1:
			print("  careful: ", r.totals, " money ", r.money, " fuel ", int(r.fuel), " temp ", int(r.temp), " presence ", int(r.presence))
	print("  careful bot: ", wins, "/12, lowest final fuel ", int(fuel_low))
	ok(wins == 12, "careful bot survives both nights")
	var bad := 0
	for s in range(1, 7):
		var r = play("careless", s)
		if r.phase == "over":
			bad += 1
		if s == 1:
			print("  careless: ", r.ending, " night ", r.night, " t ", int(r.t), " ", r.totals)
	ok(bad == 6, "patching everybody gets you killed (%d/6)" % bad)
	var idle = play("idle", 1)
	print("  idle: ", idle.phase, " ", idle.ending, " night ", idle.night, " ", idle.totals)
	ok(idle.phase == "over", "doing nothing loses")
	print("PASSED ", passed, "  FAILED ", failed)
	quit(1 if failed > 0 else 0)
