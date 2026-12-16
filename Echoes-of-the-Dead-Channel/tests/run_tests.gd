extends SceneTree
## Headless checks. Run:  godot --headless --path . --script res://tests/run_tests.gd

var passed := 0
var failed := 0
const DT := 1.0 / 60.0

func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", what)

func fresh(sector: int = 1, loadout: Dictionary = {}) -> Sim:
	var s := Sim.new()
	s.start(sector, loadout)
	return s

func quiet(s: Sim) -> void:
	for st in s.statics:
		st.state = "stunned"
		st.timer = 9999.0

func run(s: Sim, secs: float, inp: Dictionary = {}) -> void:
	for i in int(secs / DT):
		s.step(DT, inp.duplicate())

func item(s: Sim, kind: String) -> Dictionary:
	for it in s.items:
		if it.kind == kind and not it.taken:
			return it
	return {}

func _initialize() -> void:
	levels()
	tuner()
	items()
	statics()
	repeater()
	hazards()
	dead_air()
	work()
	profile()
	bot_runs()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

func levels() -> void:
	for n in [1, 2, 3]:
		var s := fresh(n)
		var w := s.grid[0].length()
		for row in s.grid:
			ok(row.length() == w, "sector %d rows are rectangular (%s)" % [n, row])
		for it in s.items:
			var c: Vector2i = s.cell_of(it.pos)
			ok(s.tile(c) != "#", "sector %d %s at %s is not inside a wall" % [n, it.kind, c])
			ok(s.elev_dist[c.y * s.W + c.x] >= 0, "sector %d %s at %s is reachable" % [n, it.kind, c])
		for st in s.statics:
			for p in st.path:
				var c: Vector2i = s.cell_of(p)
				ok(s.elev_dist[c.y * s.W + c.x] >= 0, "sector %d waypoint %s is reachable" % [n, c])
		for b in s.breakers:
			ok(s.elev_dist[b.cell.y * s.W + b.cell.x] >= 0, "sector %d breaker reachable" % n)
		for r in s.repeaters:
			var c: Vector2i = s.cell_of(r.pos)
			ok(s.elev_dist[c.y * s.W + c.x] >= 0, "sector %d repeater reachable" % n)
		if not s.doors.is_empty():
			var shut := s.bfs(s.elevator)
			var tc: Vector2i = s.transmitter.cell
			ok(shut[tc.y * s.W + tc.x] < 0, "sector %d transmitter is sealed until the door opens" % n)
			s.doors[0].open = true
			var opened := s.bfs(s.elevator)
			ok(opened[tc.y * s.W + tc.x] >= 0, "sector %d transmitter is reachable once it opens" % n)

func tuner() -> void:
	ok(is_equal_approx(Sim.band(0.0), 1.0), "exact frequency fully reveals")
	ok(is_equal_approx(Sim.band(2.0), 0.0), "far frequency reveals nothing")
	ok(Sim.band(0.75) > 0.3 and Sim.band(0.75) < 0.7, "partial reveal in between")
	var s := fresh()
	quiet(s)
	s.step(DT, {"dial_set": 120.0})
	ok(s.dial == 108.0, "dial clamps high")
	s.step(DT, {"dial_set": 10.0})
	ok(s.dial == 88.0, "dial clamps low")
	s.step(DT, {"dial_set": 100.0})
	run(s, 1.0, {"dial_axis": 1.0})
	ok(absf(s.dial - 104.0) < 0.2, "base sweep speed is 4 MHz/s")
	var fast := fresh(1, {"upg": {"sweep": 2}})
	quiet(fast)
	fast.dial = 95.0
	run(fast, 1.0, {"dial_axis": 1.0})
	ok(absf(fast.dial - 103.5) < 0.3, "upgraded sweep speed is 8.5 MHz/s")
	var a := fresh()
	quiet(a)
	run(a, 10.0)
	var idle := 100.0 - a.battery
	var b := fresh()
	quiet(b)
	run(b, 10.0, {"gain": true})
	ok(100.0 - b.battery > idle * 3.0, "high gain drains much faster")
	var m := fresh()
	quiet(m)
	m.step(DT, {"detune": true})
	ok(m.muted, "de-tune mutes the rig")
	run(m, 10.0)
	ok(100.0 - m.battery < idle * 0.4, "a muted rig barely draws power")
	m.step(DT, {"dial_delta": 0.1})
	ok(not m.muted, "touching the dial un-mutes")
	var e := fresh(1, {"upg": {"cell": 2}})
	quiet(e)
	run(e, 10.0)
	ok(100.0 - e.battery < idle * 0.8, "battery upgrade lowers the draw")
	var p := fresh(1, {"packs": 1})
	quiet(p)
	p.battery = 0.01
	run(p, 1.0)
	ok(p.packs == 0 and p.battery > 50.0, "a battery pack swaps in at zero")
	var z := fresh()
	quiet(z)
	z.battery = 0.0
	z.step(DT, {"dial_set": 103.2})
	ok(z.reveal_of(103.2, z.pos) == 0.0, "a dead rig reveals nothing")
	var g := fresh()
	var far := g.pos + Vector2(13, 0)
	g.dial = 100.0
	ok(g.reveal_of(100.0, far) == 0.0, "13 m is beyond normal range")
	g.gain = true
	ok(g.reveal_of(100.0, far) > 0.3, "13 m is visible on high gain")

func items() -> void:
	var s := fresh()
	quiet(s)
	var k := item(s, "keycard")
	s.pos = k.pos + Vector2(0, 0.5)
	s.step(DT, {"dial_set": 90.0, "use": true})
	ok(not k.taken, "a hidden keycard can't be taken on the wrong frequency")
	s.step(DT, {"dial_set": 103.2})
	ok(k.reveal > 0.9, "the keycard appears on its frequency")
	s.step(DT, {"use": true})
	ok(k.taken and s.carried.keycard, "and can then be taken")
	var b := item(s, "battery")
	s.battery = 20.0
	s.pos = b.pos
	s.step(DT, {"use": true})
	ok(b.taken and s.battery > 55.0, "batteries recharge the rig")
	var c := item(s, "copper")
	s.pos = c.pos
	s.step(DT, {"dial_set": c.freq if c.freq > 0 else 98.0})
	s.step(DT, {"use": true})
	ok(s.carried.copper == int(c.amount), "copper adds to what you carry")

func statics() -> void:
	var s := fresh()
	var st: Dictionary = s.statics[0]
	s.pos = s.cell_center(Vector2i(12, 7))
	st.pos = s.cell_center(Vector2i(14, 7))
	st.path = [st.pos, st.pos]
	run(s, 2.0, {"dial_set": 100.0})
	ok(st.state != "hunt" and st.lock < 0.05, "it ignores you on another frequency")
	run(s, 4.0, {"dial_set": st.freq})
	ok(st.state == "hunt" or s.hp < 3, "holding its frequency makes it lunge")
	var a := fresh()
	var sa: Dictionary = a.statics[0]
	a.pos = a.cell_center(Vector2i(8, 7))
	sa.pos = a.cell_center(Vector2i(14, 7))
	sa.state = "hunt"
	a.dial = sa.freq
	a.step(DT, {"detune": true})
	run(a, 1.3)
	ok(sa.state != "hunt", "de-tuning breaks a hunt")
	var h := fresh()
	var sh: Dictionary = h.statics[0]
	h.pos = h.cell_center(Vector2i(12, 7))
	sh.pos = h.pos + Vector2(1.5, 0)
	sh.state = "hunt"
	h.dial = sh.freq
	run(h, 1.0)
	ok(h.hp == 2 and sh.state == "stunned", "a lunge that lands costs one hit and staggers it")
	var d := fresh(1, {"decoys": 1})
	var sd: Dictionary = d.statics[0]
	d.pos = d.cell_center(Vector2i(8, 7))
	sd.pos = d.cell_center(Vector2i(14, 2))
	d.step(DT, {"yaw": -PI / 2, "decoy": true})
	ok(d.decoys == 0 and d.live_decoys.size() == 1, "a decoy can be thrown")
	run(d, 1.0)
	ok(sd.state == "investigate" and sd.target == d.live_decoys[0].pos, "the Static goes to the decoy")
	run(d, 10.0)
	ok(d.live_decoys.is_empty(), "decoys burn out")
	var f := fresh(3, {"flares": 1})
	f.pos = f.cell_center(Vector2i(6, 5))
	f.statics[0].pos = f.cell_center(Vector2i(8, 5))
	f.step(DT, {"flare": true})
	ok(f.statics[0].state == "stunned" and f.flares == 0, "an EMP flare stuns nearby Statics")
	var k := fresh()
	var sk: Dictionary = k.statics[0]
	sk.pos = k.breakers[0].pos + Vector2(-3, 0)
	k.pos = k.breakers[0].pos + Vector2(0, 0.6)
	k.dial = 107.0
	k.step(DT, {"use": true})
	ok(k.breakers[0].used and sk.state == "stunned", "overloading a breaker stuns nearby Statics")
	var n := fresh()
	var sn: Dictionary = n.statics[0]
	sn.pos = n.cell_center(Vector2i(14, 2))
	n.noise(n.cell_center(Vector2i(8, 7)), 40.0)
	ok(sn.state == "investigate", "noise pulls a patrolling Static")
	var l := fresh()
	ok(not l.los(l.cell_center(Vector2i(2, 2)), l.cell_center(Vector2i(10, 2))), "walls block line of sight")

func repeater() -> void:
	var s := fresh(2)
	quiet(s)
	var r: Dictionary = s.repeaters[0]
	s.pos = r.pos + Vector2(0, -7)
	run(s, 2.2, {"dial_set": r.freq})
	ok(r.state == "dissolved" and s.hp == 3, "tuning to the Repeater exposes it safely")
	var u := fresh(2)
	quiet(u)
	var ru: Dictionary = u.repeaters[0]
	u.pos = ru.pos + Vector2(0, -1.5)
	u.step(DT, {"dial_set": 106.0})
	ok(u.hp == 2 and ru.state == "dissolved", "walking up to it unexposed springs it")

func hazards() -> void:
	var s := fresh()
	quiet(s)
	var j: Dictionary = s.junctions[0]
	s.pos = j.pos
	run(s, Rules.ZAP_PERIOD)
	ok(s.hp < 3, "live water shocks you")
	var b := fresh(1, {"upg": {"boots": 2}})
	quiet(b)
	b.pos = b.junctions[0].pos
	run(b, Rules.ZAP_PERIOD * 2)
	ok(b.hp == 3, "level 2 boots ignore live water")
	var w := fresh()
	quiet(w)
	w.pos = w.cell_center(Vector2i(11, 13))
	w.god = true
	var p0 := w.pos
	run(w, 0.5, {"move": Vector2(0, 1), "yaw": PI / 2})
	var wet_d := p0.distance_to(w.pos)
	var d := fresh()
	quiet(d)
	d.pos = d.cell_center(Vector2i(12, 7))
	p0 = d.pos
	run(d, 0.5, {"move": Vector2(0, 1), "yaw": PI / 2})
	ok(wet_d < p0.distance_to(d.pos) * 0.75, "water slows you down")
	var c := fresh()
	quiet(c)
	run(c, 6.0, {"move": Vector2(0, 1), "yaw": 0.0})
	ok(not c.solid(c.cell_of(c.pos)), "you can't walk through walls")

func dead_air() -> void:
	var s := fresh()
	quiet(s)
	s.time_left = Rules.SURGE_WARNING + 0.5
	run(s, 1.0)
	ok(s.warned and not s.surge, "a warning fires 30 s before the surge")
	s.time_left = 0.02
	run(s, 0.2)
	ok(s.surge, "the Dead Air starts when the timer expires")
	var f0 := s.fog_front
	run(s, 5.0)
	ok(s.fog_front < f0, "the fog advances on the elevator")
	s.fog_front = 6.0
	s.pos = s.cell_center(Vector2i(20, 14))
	run(s, 12.0)
	ok(s.hp < 3, "standing in the fog hurts")
	var e := fresh()
	quiet(e)
	e.time_left = 0.02
	run(e, 1.0)
	e.fog_front = 0.0
	run(e, 2.0)
	ok(not e.in_fog, "the elevator itself stays safe")

func work() -> void:
	var s := fresh()
	quiet(s)
	var d: Dictionary = s.doors[0]
	s.pos = d.pos + Vector2(0, 2.3)
	run(s, 3.0, {"yaw": 0.0, "dial_set": d.freq, "use_held": true})
	ok(not d.open, "the door needs a keycard")
	s.carried.keycard = true
	run(s, 3.0, {"yaw": 0.0, "dial_set": 90.0, "use_held": true})
	ok(not d.open, "the door needs the right frequency")
	run(s, 2.5, {"yaw": 0.0, "dial_set": d.freq, "use_held": true})
	ok(d.open, "keycard + frequency + hold opens it")
	s.pos = s.transmitter.pos + Vector2(0, 1.5)
	run(s, 5.5, {"yaw": 0.0, "dial_set": s.transmitter.freq, "use_held": true})
	ok(s.transmitter.done, "holding the carrier restores the transmitter")
	var f := fresh(2)
	quiet(f)
	f.pos = f.transmitter.pos + Vector2(0, 1.5)
	f.doors[0].open = true
	run(f, 6.0, {"yaw": 0.0, "dial_set": f.transmitter.freq, "use_held": true})
	ok(not f.transmitter.done, "sector 2's transmitter is dead until the fuse box is done")
	var wrong: int = f.fusebox.order[1]
	f.press_switch(wrong)
	ok(f.fusebox.entered.is_empty(), "a wrong switch resets the reroute")
	f.press_switch(f.fusebox.order[0])
	f.pos = f.fusebox.pos
	run(f, Rules.FUSE_WINDOW + 1.0)
	ok(f.fusebox.entered.is_empty(), "the reroute times out")
	for sw in f.fusebox.order:
		f.press_switch(sw)
	ok(f.fusebox.done, "the right order finishes the reroute")
	var c := fresh(3)
	quiet(c)
	c.pos = c.console.pos + Vector2(0, 1.5)
	for i in 3:
		run(c, 5.0, {"yaw": 0.0, "dial_set": c.console.carriers[c.console.idx], "use_held": true})
	ok(c.outcome == "won", "holding all three carriers wins")

func profile() -> void:
	var p := Profile.new()
	p.path = "user://echoes_test.json"
	ok(p.unlocked(1) and not p.unlocked(2) and not p.unlocked(3), "only sector 1 starts unlocked")
	p.copper = 5
	p.decoys = 1
	ok(p.craft("decoy") and p.decoys == 2 and p.copper == 3, "crafting a decoy costs 2 copper")
	ok(p.craft("flare") and p.copper == 0, "crafting a flare costs 3 copper")
	ok(not p.craft("flare"), "can't craft without copper")
	p.tubes = 2
	ok(p.buy_upgrade("boots") == false, "can't buy an upgrade you can't afford")
	ok(p.buy_upgrade("sweep") and p.tubes == 0 and p.upg.sweep == 1, "upgrades cost tubes")
	var s := fresh()
	s.carried.copper = 6
	s.carried.tapes = 2
	s.carried.logs = [2, 1]
	s.transmitter.done = true
	s.outcome = "extracted"
	p.finish_run(s)
	ok(p.copper == 6 and p.tubes == 4 and p.logs == [1, 2] and p.done["1"], "extracting banks the haul")
	ok(p.unlocked(2), "sector 2 unlocks after sector 1")
	var dead := fresh()
	dead.carried.copper = 99
	dead.outcome = "dead"
	p.finish_run(dead)
	ok(p.copper == 6, "dying loses the haul")
	ok(p.save(), "profile saves")
	var q := Profile.new()
	q.path = p.path
	ok(q.load_file() and q.to_dict() == p.to_dict(), "profile round-trips through disk")
	var f := FileAccess.open(p.path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	ok(not Profile.new().from_dict("junk"), "a junk save is rejected")
	ok(not q.load_file(), "a corrupt save file is rejected")
	DirAccess.remove_absolute(p.path)
	var code := p.export_code()
	var r := Profile.new()
	ok(r.import_code(code) and r.to_dict() == p.to_dict(), "a transfer code round-trips")
	ok(not r.import_code(code + "A"), "a tampered code is rejected")
	ok(not r.import_code("hello"), "a random string is rejected")

func bot_runs() -> void:
	for n in [1, 2, 3]:
		for seed_value in [11, 22, 33]:
			var s := Sim.new()
			s.start(n, {"decoys": 3, "flares": 2}, seed_value)
			var b := Bot.new()
			b.setup(s)
			var steps := 0
			while s.outcome == "" and steps < 60 * 600:
				s.step(DT, b.decide(s))
				s.events.clear()
				steps += 1
			var want := "won" if n == 3 else "extracted"
			var tx_ok: bool = s.transmitter.is_empty() or s.transmitter.done
			print("  bot  sector %d seed %d -> %s in %ds, hp %d, battery %d, goal %d/%d" % [n, seed_value, s.outcome, int(s.t), s.hp, int(s.battery), b.gi, b.goals.size()])
			ok(s.outcome == want and tx_ok, "bot finishes sector %d (seed %d)" % [n, seed_value])
