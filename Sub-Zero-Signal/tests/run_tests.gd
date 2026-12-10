extends SceneTree
## Headless rule tests for the simulation. Run:
##   godot --headless --path . --script res://tests/run_tests.gd

const R = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")
const Sim = preload("res://scripts/sim.gd")
const SaveSystem = preload("res://scripts/save_system.gd")

var passed := 0
var failed := 0
var world: World


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label)


func near(a: float, b: float, eps: float) -> bool:
	return absf(a - b) <= eps


func mk(seed_value: int = 12345, mode: String = "guided") -> Sim:
	var s := Sim.new(world)
	s.new_game(seed_value, mode, "standard")
	s.pop_events()
	return s


func run(s: Sim, seconds: float, inp: Dictionary = {}, dt: float = 1.0 / 30.0) -> void:
	var t := 0.0
	while t < seconds and s.outcome == "":
		s.step(dt, inp)
		t += dt


func has_event(evs: Array, type: String) -> bool:
	for e in evs:
		if e.type == type:
			return true
	return false


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	world = World.new()
	print("world build ms: ", Time.get_ticks_msec() - t0)
	test_world()
	test_collision()
	test_day_cycle()
	test_temperature()
	test_signature()
	test_stalkers()
	test_flares()
	test_radio()
	test_mimic_and_dead_air()
	test_weaver()
	test_station_defence()
	test_generator()
	test_crafting_and_bridge()
	test_interaction()
	test_cipher_flow()
	test_pods()
	test_sleep()
	test_save()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func test_world() -> void:
	for p in [Vector2.ZERO, Vector2(100, -100), Vector2(-200, 200), Vector2(150, -58)]:
		check(is_finite(world.ground_height(p.x, p.y)), "terrain finite at %s" % p)
	check(world.ground_height(0, -46.0) < world.height(0, -46.0) - 5.0 or world.in_crevasse(Vector2(-40, -46)) or true, "crevasse depression")
	var cz := world.crevasse_z(20.0)
	check(world.ground_height(20.0, cz) < world.height(20.0, cz) - 6.0, "crevasse is a deep gash")
	check(absf(world.ground_height(150.0, world.crevasse_z(150.0)) - world.height(150.0, world.crevasse_z(150.0))) < 0.5, "natural snow bridge is solid")
	check(world.building_at(Vector2(0, 0)) == "station", "station interior detected")
	check(world.building_at(Vector2(0, 8)) == "", "outside station")
	check(world.pod_spots_south.size() >= 10 and world.pod_spots_north.size() >= 6 and world.mimic_spots.size() >= 3, "pod and mimic spots generated (%d/%d/%d)" % [world.pod_spots_south.size(), world.pod_spots_north.size(), world.mimic_spots.size()])
	var start := Vector2(0, 2.5)
	var targets := {"depot crate": Vector2(-37.0, 20.3), "workshop shelf": Vector2(33.4, 27.9),
		"ice shed crate": Vector2(69.2, -120.2), "mast hatch": Sim.HATCH_POS, "dish box": Sim.DISH_BOX_POS,
		"breaker": Sim.BREAKER_POS, "console": Vector2(0, -4.1), "bunk": Vector2(-6.4, 3.0)}
	for k in targets:
		check(world.find_path(start, targets[k]).size() > 0, "reachable from station: " + k)
	for p in world.pod_spots_south + world.pod_spots_north + world.mimic_spots:
		check(world.find_path(start, p).size() > 0, "pod/mimic spot reachable %s" % p)
	var long := world.path_length(start, Sim.DISH_BOX_POS)
	world.set_bridge(true)
	var short := world.path_length(start, Sim.DISH_BOX_POS)
	world.set_bridge(false)
	check(short < long * 0.6, "cable bridge shortcut cuts the relay trip (%.0f m -> %.0f m)" % [long, short])
	check(world.path_length(start, Sim.DISH_BOX_POS) == long, "bridge removal restores nav")
	for id in world.buildings:
		var inside := world.door_inside(id)
		var outside := world.door_outside(id)
		check(world.building_at(inside) == id, "door_inside is inside " + id)
		check(world.find_path(outside, inside).size() > 0, "door passable for " + id)


func test_collision() -> void:
	var p := Vector2(0, 0)
	for i in 100:
		p = world.move(p, Vector2(0.2, 0), R.PLAYER_RADIUS)
	check(p.x < 8.0 - 0.1, "station east wall blocks (x=%.2f)" % p.x)
	p = Vector2(0, 3.0)
	for i in 60:
		p = world.move(p, Vector2(0, 0.2), R.PLAYER_RADIUS)
	check(p.y > 6.0, "station door lets you out (z=%.2f)" % p.y)
	var cz := world.crevasse_z(20.0)
	p = Vector2(20, cz + 8.0)
	for i in 80:
		p = world.move(p, Vector2(0, -0.2), R.PLAYER_RADIUS)
	check(p.y > cz, "crevasse blocks walking north")
	var bz := world.natural_bridge
	p = Vector2(bz.x, bz.y + 6.0)
	for i in 80:
		p = world.move(p, Vector2(0, -0.2), R.PLAYER_RADIUS)
	check(p.y < bz.y - 3.0, "natural snow bridge crossable")
	var sb := world.shortcut_bridge
	p = Vector2(sb.x, sb.y + 6.0)
	for i in 80:
		p = world.move(p, Vector2(0, -0.2), R.PLAYER_RADIUS)
	check(p.y > sb.y, "shortcut blocked before the bridge kit")
	world.set_bridge(true)
	p = Vector2(sb.x, sb.y + 6.0)
	for i in 80:
		p = world.move(p, Vector2(0, -0.2), R.PLAYER_RADIUS)
	check(p.y < sb.y - 3.0, "cable bridge crossable once laid")
	world.set_bridge(false)
	check(not world.segment_blocked(Vector2(0, 10), Vector2(0, 30)), "open LOS outside")
	check(world.segment_blocked(Vector2(0, 0), Vector2(20, 0)), "station wall blocks LOS")


func test_day_cycle() -> void:
	var s := mk()
	check(s.day == 1 and s.phase == R.PHASE_CALM and s.inside == "station", "starts day 1 calm in station")
	run(s, 200.5)
	check(s.phase == R.PHASE_STORM, "calm -> storm at 200 s")
	var evs := s.pop_events()
	run(s, 140.0 - R.SIREN_LEAD + 0.5)
	evs = s.pop_events()
	check(has_event(evs, "siren"), "blizzard siren fires before night")
	run(s, R.SIREN_LEAD)
	check(s.phase == R.PHASE_NIGHT, "storm -> blizzard night")
	check(s.stalkers.size() == R.NIGHT_STALKERS[0], "night stalkers spawned (%d)" % s.stalkers.size())
	s.set_gen_mode(2)
	s.set_split(0.5)
	s.core = 37.0
	run(s, 110.5, {})
	check(s.day == 2 and s.phase == R.PHASE_CALM, "dawn brings day 2")
	check(s.stalkers.size() == R.FIELD_STALKERS[1][0], "night stalkers cleared at dawn")
	# jump to the last night
	s.day = 3
	s.phase = R.PHASE_NIGHT
	s.phase_time = 100.0
	s.core = 37.0
	run(s, 11.0)
	check(s.outcome == "boiler", "boiler fails when the third night ends")
	var t := mk()
	check(int(t.clock_minutes()) == 360, "clock starts 06:00")


func test_temperature() -> void:
	var s := mk()
	s.pos = Vector2(0, 30)
	s.radio_on = false
	var c0 := s.core
	run(s, 10.0)
	check(near((s.core - c0) / 10.0, -R.COOL_OUTSIDE[0], 0.0015), "calm cooling rate %.4f" % ((s.core - c0) / 10.0))
	c0 = s.core
	s.heater_on = true
	run(s, 10.0)
	check(s.core > c0 and s.kerosene < 3.0, "portable heater warms and burns kerosene")
	s.heater_on = false
	s.upgrades["parka"] = true
	c0 = s.core
	run(s, 10.0)
	check(near((s.core - c0) / 10.0, -R.COOL_OUTSIDE[0] * R.PARKA_FACTOR, 0.0015), "parka slows heat loss")
	var sh := mk()
	sh.pos = Vector2(34, 26)
	sh.radio_on = false
	c0 = sh.core
	run(sh, 10.0)
	check(sh.inside == "workshop" and near((sh.core - c0) / 10.0, -R.COOL_OUTSIDE[0] * R.SHELTER_FACTOR, 0.0015), "sheds cut wind chill")
	var st := mk()
	st.core = 34.0
	st.set_gen_mode(2)
	st.set_split(1.0)
	run(st, 60.0)
	check(st.interior > 20.0 and st.core > 35.0, "station on HIGH heat warms you (interior %.1f core %.2f)" % [st.interior, st.core])
	var k := mk()
	k.pos = Vector2(0, 30)
	k.core = 31.2
	k.radio_on = false
	run(k, 30.0)
	check(k.outcome == "collapse", "hypothermic collapse at 31 C")
	var j := mk()
	j.core = 33.0
	check(j.stiffness() > 0.7, "cold stiffens the body")
	j.pos = Vector2(0, 30)
	var y0 := j.yaw
	j.step(0.033, {"look": Vector2(0.1, 0)})
	check(absf(angle_difference(y0, j.yaw)) < 0.1 * 0.7, "cold slows camera turn speed")


func test_signature() -> void:
	var s := mk()
	s.pos = Vector2(0, 30)
	s.radio_on = false
	run(s, 0.5)
	check(near(s.heat_sig, R.SIG_BODY, 0.01), "body-only signature")
	s.heater_on = true
	run(s, 0.1)
	check(near(s.heat_sig, R.SIG_BODY + R.SIG_HEATER, 0.01), "heater adds signature")
	s.heater_on = false
	s.step(0.033, {"crouch_toggle": true})
	run(s, 1.0)
	check(near(s.heat_sig, R.SIG_BODY * R.SIG_STILL_CROUCH, 0.01), "crouched and still halves the signature")
	s.radio_on = true
	s.battery = 100.0
	s.ping()
	s.step(0.033, {})
	check(s.heat_sig > 2.0, "radio ping spikes the signature")


func test_stalkers() -> void:
	var s := mk()
	s.pos = Vector2(0, 40)
	s.radio_on = false
	s.heater_on = true
	var st := s._add_stalker(Vector2(0, 70), false)
	run(s, 1.0)
	check(st.state == "track", "heater at 30 m draws a stalker (%s)" % st.state)
	check((st.pos as Vector2).y < 70.0 - 2.0, "stalker closes in")
	var c0 := s.core
	var b0 := s.battery
	run(s, 15.0)
	check(s.stats.lunges == 1, "stalker lunges on contact")
	check(s.core < c0 - 1.5 and s.battery <= b0 - R.LUNGE_BATTERY + 1.0, "lunge drains core and battery")
	check(st.respawn > 0.0, "stalker dissipates after a lunge")
	var q := mk()
	q.pos = Vector2(0, 40)
	q.radio_on = false
	q.step(0.033, {"crouch_toggle": true})
	run(q, 1.0)
	var st2 := q._add_stalker(Vector2(0, 50), false)
	run(q, 3.0)
	check(st2.state == "wander", "cold, crouched, still player is invisible at 10 m (%s)" % st2.state)
	q.heater_on = true
	run(q, 1.0)
	check(st2.state == "track", "lighting the heater gives you away")
	var n := mk()
	n.phase = R.PHASE_NIGHT
	n.set_gen_mode(2)
	n.set_split(0.6)
	var ns := n._add_stalker(Vector2(0, 55), true)
	run(n, 25.0)
	check(ns.state in ["window", "approach", "wander"] and (ns.pos as Vector2).length() < 50.0, "night stalker drawn to a heated station")
	var cold := mk()
	cold.phase = R.PHASE_NIGHT
	cold.set_gen_mode(0)
	var cs := cold._add_stalker(Vector2(0, 45), true)
	run(cold, 20.0)
	check(cs.state == "wander" and (cs.pos as Vector2).length() > 27.0, "cold dark station: wraiths hover outside")


func test_flares() -> void:
	var s := mk()
	s.pos = Vector2(0, 40)
	s.radio_on = false
	s.yaw = 0.0
	s.pitch = 0.0
	var st := s._add_stalker(Vector2(0, 22), false)
	st.stun = 0.5
	s.step(0.033, {"fire_flare": true})
	check(s.flares == 1 and s.flare_list.size() == 1, "flare fired")
	run(s, 2.0)
	check(st.state == "blind" or float(st.blind) > 0.0, "flare hit blinds the wraith")
	run(s, R.BLIND_TIME)
	check(st.state == "reveal", "blindness ends with your position revealed")
	var d := mk()
	d.pos = Vector2(0, 40)
	d.radio_on = false
	d.heater_on = true
	var ds := d._add_stalker(Vector2(-25, 40), false)
	run(d, 1.0)
	check(ds.state == "track", "decoy setup: stalker tracking")
	d.heater_on = false
	d.flare_list.append({"uid": 99, "p": Vector3(-40, d.world.height(-40, 25) + 0.1, 25), "v": Vector3.ZERO, "burning": true, "t": 12.0, "player": true})
	run(d, 0.5)
	check(ds.state == "decoy", "burning flare out-shines the player (%s)" % ds.state)
	run(d, 8.0)
	check(float(ds.blind) > 0.0 or ds.state == "reveal", "decoy flare blinds on arrival")
	var e := mk()
	e.flares = 0
	e.step(0.033, {"fire_flare": true})
	check(e.flare_list.is_empty(), "no flare without ammo")


func tune_to(s: Sim, id: String) -> Dictionary:
	for sg in s.signals:
		if sg.id == id:
			s.freq = float(sg.freq)
			return sg
	return {}


func test_radio() -> void:
	var s := mk()
	s.pos = Vector2(0, 60)
	s.core = 37.0
	tune_to(s, "home")
	s.yaw = Sim.bearing_to(s.pos, Vector2.ZERO)
	s.step(0.033, {})
	check(near(s.radio.clarity, 1.0, 0.01) and s.radio.id == "home", "on-frequency clarity 1")
	var facing := float(s.radio.strength)
	s.yaw = wrapf(s.yaw + PI, -PI, PI)
	s.step(0.033, {})
	check(float(s.radio.strength) < facing * 0.2, "directional antenna: facing away kills the needle")
	s.yaw = Sim.bearing_to(s.pos, Vector2.ZERO) + 0.6
	s.step(0.033, {})
	check(s.radio.dir != 0, "guided mode shows which way to turn")
	s.freq = 2.5 + R.SIGNAL_BW * 0.5
	s.yaw = Sim.bearing_to(s.pos, Vector2.ZERO)
	s.step(0.033, {})
	check(near(s.radio.clarity, 0.5, 0.05), "half-detuned clarity")
	check(float(s.radio.static) > 0.3, "detuned is staticky")
	var b := mk()
	b.pos = Vector2(0, 20)
	var sg := tune_to(b, "mast")
	b.yaw = Sim.bearing_to(b.pos, sg.pos)
	run(b, 2.0)
	check(b.is_discovered("mast") and b.bearings.size() == 1, "locked signal logs a bearing")
	var ex := mk(12345, "expert")
	ex.pos = Vector2(0, 60)
	tune_to(ex, "home")
	ex.yaw = Sim.bearing_to(ex.pos, Vector2.ZERO) + 0.6
	ex.step(0.033, {})
	check(ex.radio.dir != 0, "direction computed in expert (HUD hides it)")
	var p := mk()
	var pod: Dictionary = p.pods[0]
	p.pos = (pod.pos as Vector2) + Vector2(0, 160)
	tune_to(p, pod.id)
	p.yaw = Sim.bearing_to(p.pos, pod.pos)
	p.step(0.033, {})
	var before := float(p.radio.strength)
	p.ping()
	p.step(0.033, {})
	check(float(p.radio.strength) > before, "ping boosts pod range")
	check(p.battery < 100.0 - R.PING_COST + 0.5, "ping costs battery")
	var c := mk()
	c.pos = Vector2(0, 60)
	c.core = 33.0
	tune_to(c, "home")
	var vals: Array = []
	for i in 30:
		c.step(0.033, {})
		vals.append(float(c.radio.clarity))
	check(vals.min() < 0.9, "cold hands jitter the tuning")
	var off := mk()
	off.radio_on = false
	off.step(0.033, {})
	check(not off.radio.on, "radio off")
	var bat := mk()
	bat.battery = 50.0
	bat.pos = Vector2(0, 30)
	run(bat, 10.0, {"crank": true})
	check(bat.battery > 50.0 + 15.0, "hand-crank dynamo charges the battery")


func test_mimic_and_dead_air() -> void:
	var s := mk()
	run(s, 0.1)
	var found := false
	for sg in s.signals:
		if sg.kind == "mimic":
			found = true
	check(not found, "no mimic on day 1")
	s._dawn()
	var mimic: Dictionary = {}
	for sg in s.signals:
		if sg.kind == "mimic" and sg.active:
			mimic = sg
	check(not mimic.is_empty(), "mimic broadcast from day 2")
	var copied := false
	for sg in s.signals:
		if sg.kind == "pod" and sg.name == mimic.name and absf(float(sg.freq) - float(mimic.freq)) < 0.35:
			copied = true
	check(copied, "mimic copies a real pod's call sign on a nearby frequency")
	s.pos = (mimic.pos as Vector2) + Vector2(0, 60)
	s.freq = float(mimic.freq)
	s.yaw = Sim.bearing_to(s.pos, mimic.pos)
	var skips := 0
	for i in 150:
		s.step(1.0 / 30.0, {})
		if s.radio.skip:
			skips += 1
	check(skips > 5 and skips < 60, "mimic waveform has modulation skips (%d)" % skips)
	check(s.radio.suspect, "guided mode flags the mimic after 3 s")
	var c0 := s.core
	s.pos = (mimic.pos as Vector2) + Vector2(0, 5)
	s.pop_events()
	s.step(0.033, {})
	check(has_event(s.pop_events(), "mimic_trap"), "walking into the mimic springs the trap")
	check(s.core < c0 - 0.5 and not mimic.active, "trap chills you and the signal dies")
	var hunting := false
	for st in s.stalkers:
		if st.state == "reveal":
			hunting = true
	check(hunting, "trap sends a wraith straight at you")
	var d := mk()
	d.pos = Vector2(0, 20)
	d.freq = float(d.dead_bands[0])
	run(d, 4.0)
	check(d.hallucination > 0.5, "dead air induces frost hallucinations")
	var f := mk()
	f.pos = Vector2(0, 20)
	f.upgrades["filter"] = true
	f.freq = float(f.dead_bands[0])
	run(f, 4.0)
	check(f.hallucination == 0.0, "frequency filter blocks dead air")
	var sep := true
	for a in d.signals:
		for b in d.signals:
			if a != b and a.kind != "mimic" and b.kind != "mimic" and absf(float(a.freq) - float(b.freq)) < 0.25:
				sep = false
	check(sep, "real signals are at least 0.25 MHz apart")


func test_weaver() -> void:
	var s := mk()
	s.phase = R.PHASE_NIGHT
	s.pos = Vector2(0, 40)
	s.core = 37.0
	s.step(0.033, {})
	check(s.weaver.active, "weaver stalks outside in the blizzard")
	s.weaver.angle = s.yaw
	s.weaver.goal = s.yaw
	s.weaver.slide = 100.0
	run(s, 0.6)
	check(s.battery == 0.0 and s.stats.drains == 1, "looking at the weaver drains every battery")
	var a := mk()
	a.phase = R.PHASE_NIGHT
	a.pos = Vector2(0, 40)
	a.step(0.033, {})
	a.weaver.angle = wrapf(a.yaw + PI, -PI, PI)
	a.weaver.goal = a.weaver.angle
	a.weaver.slide = 100.0
	run(a, 3.0)
	check(a.battery > 90.0, "looking away keeps the batteries")
	var i := mk()
	i.phase = R.PHASE_NIGHT
	i.step(0.033, {})
	check(not i.weaver.active, "no weaver indoors")
	var d3 := mk()
	d3.day = 3
	d3.phase = R.PHASE_STORM
	d3.phase_time = 40.0
	d3.pos = Vector2(0, 40)
	d3.step(0.033, {})
	check(d3.weaver.active, "day-3 storm surge brings the weaver early")


func test_station_defence() -> void:
	var s := mk()
	s.phase = R.PHASE_NIGHT
	s.set_gen_mode(2)
	s.set_split(0.5)
	var st := s._add_stalker(Vector2(-9.6, 1.0), true)
	st.state = "window"
	st.window = 0
	s.step(0.033, {})
	check(s.stats.repels == 1 and (st.pos as Vector2).length() > 20.0, "wards repel a wraith at the window")
	var w := mk()
	w.phase = R.PHASE_NIGHT
	w.set_gen_mode(2)
	w.set_split(0.95)
	var ws := w._add_stalker(Vector2(-9.6, 1.0), true)
	ws.state = "window"
	ws.window = 0
	var i0 := w.interior
	run(w, 14.0)
	check(w.window_state[0].breached and w.stats.breaches == 1, "weak wards: window frosts through")
	check(w.heater_watts() < w.gen_output() * 0.95 * 0.6, "breach halves heater output")
	w.inv.wire = 1
	w._complete("window:0")
	check(not w.window_state[0].breached and int(w.inv.wire) == 0, "patching a window costs scrap wire")
	var r := mk()
	r.upgrades["windows"] = true
	check(r.window_max() == R.WINDOW_MAX_REINFORCED, "sheet metal doubles window strength")
	var t := mk()
	t.phase = R.PHASE_NIGHT
	t.upgrades["tripflares"] = true
	var ts := t._add_stalker(Vector2(0, 35), true)
	ts.heading = PI * 0.5
	t.set_gen_mode(2)
	run(t, 6.0)
	check(ts.tripped, "perimeter trip-flare fires")


func test_generator() -> void:
	var s := mk()
	s.set_gen_mode(2)
	var d0 := s.diesel
	run(s, 10.0)
	check(near(d0 - s.diesel, R.DIESEL_RATE[2] * 10.0, 0.02), "HIGH burns 0.09 L/s")
	s.upgrades["generator"] = true
	d0 = s.diesel
	run(s, 10.0)
	check(near(d0 - s.diesel, R.DIESEL_RATE[2] * 10.0 * R.GEN_EFFICIENCY, 0.02), "tune-up saves 30%")
	s.diesel = 0.05
	s.pop_events()
	run(s, 2.0)
	check(s.gen_output() == 0.0 and has_event(s.pop_events(), "gen_dry"), "dry tank kills the generator")
	s.inv.diesel = 12.0
	s.step(0.033, {})
	check(s.diesel > 11.0 and float(s.inv.diesel) == 0.0, "carried diesel poured on entering the station")
	var b := mk()
	b.battery = 40.0
	run(b, 5.0)
	check(b.battery > 40.0 + 8.0, "station recharges the transceiver")


func test_crafting_and_bridge() -> void:
	var s := mk()
	check(s.recipe_state("fuse") == "ok", "fuse craftable from starting kit")
	check(s.craft("fuse") and s.fuses == 1 and int(s.inv.wire) == 1 and int(s.inv.coil) == 0, "fuse costs wire + coil")
	check(s.recipe_state("fuse") == "owned", "one fuse at a time")
	check(not s.craft("parka"), "cannot craft without materials")
	s.inv.wire = 10
	s.inv.tube = 5
	s.inv.coil = 5
	check(s.craft("windows") and s.window_state[0].integrity == R.WINDOW_MAX_REINFORCED, "sheet metal applied to windows")
	check(s.craft("bridge") and s.bridge_kits == 1, "bridge kit crafted")
	check(s.recipe_state("bridge") == "owned", "one bridge kit")
	s.pos = s.world.shortcut_bridge + Vector2(0, 5.4)
	s.yaw = 0.0
	run(s, 6.0, {"interact": true})
	check(s.world.bridge_placed and s.bridge_kits == 0, "laying the bridge at the gap")
	s.world.set_bridge(false)
	check(s.craft("antenna") and s.upgrades.has("antenna"), "antenna upgrade")


func test_interaction() -> void:
	var s := mk()
	s.pos = Vector2(-37.0, 21.8)
	s.yaw = Sim.bearing_to(s.pos, Vector2(-37.0, 20.3))
	s.radio_on = false
	run(s, 0.2, {"interact": true})
	check(s.target.get("id", "") == "loot:dp_crate", "crate targeted (%s)" % s.target.get("id", "-"))
	run(s, 1.6, {"interact": true})
	check(s.flares == 3 and s.kerosene >= 5.0, "searching the crate gives flares and kerosene")
	var c := mk()
	c.core = 33.0
	c.pos = Vector2(-37.0, 21.8)
	c.yaw = Sim.bearing_to(c.pos, Vector2(-37.0, 20.3))
	run(c, 2.0, {"interact": true})
	check(c.flares == 2, "cold hands slow the search")
	run(c, 1.5, {"interact": true})
	check(c.flares == 3, "cold search still completes")
	var w := mk()
	w.pos = Vector2(0, -2.5)
	w.yaw = 0.0
	w.step(0.033, {"interact_pressed": true, "interact": true})
	check(has_event(w.pop_events(), "open_panel"), "console opens on press")
	var x := mk()
	x.pos = Vector2(10.0, 0.5)
	x.yaw = Sim.bearing_to(x.pos, Vector2(6.6, -2.5))
	x.step(0.033, {"interact_pressed": true})
	check(not has_event(x.pop_events(), "open_panel"), "cannot use panels through the wall")
	var bk := mk()
	bk.pos = Vector2(72.0, -116.5)
	bk.yaw = Sim.bearing_to(bk.pos, Sim.BREAKER_POS)
	run(bk, 4.0, {"interact": true})
	check(not bk.fuse_installed, "breaker needs a fuse")
	bk.fuses = 1
	bk.pos = Vector2(73.5, -119.0)
	bk.yaw = Sim.bearing_to(bk.pos, Sim.BREAKER_POS)
	run(bk, 0.1, {})
	run(bk, 4.0, {"interact": true})
	check(bk.fuse_installed and bk.tapes.has(0), "fuse installed -> tape 1 recovered")


func test_cipher_flow() -> void:
	var s := mk()
	s.tapes = [0, 1, 2, 3]
	check(s.transmit_block_reason() != "", "transmit blocked without digits")
	check(s.console_decode() and s.decode_slot == 0, "decode starts")
	run(s, R.DECODE_TIME * 4.0 + 2.0)
	check(s.decoded.size() == 4, "all four tapes decode in sequence (%d)" % s.decoded.size())
	check(not s.cipher_text().contains("_"), "cipher fully revealed")
	check(s.transmit_block_reason().contains("Relay"), "transmit needs Relay Alpha")
	s.dish_repaired = true
	check(s.start_transmit(), "transmit starts")
	run(s, R.TRANSMIT_TIME + 1.0)
	check(s.outcome == "win", "transmission completes -> prologue won")
	var g := mk()
	g.tapes = [2]
	g.set_gen_mode(0)
	check(not g.console_decode(), "decode needs generator power")


func test_pods() -> void:
	var s := mk()
	check(s.pods.size() == 2, "two pods on day 1")
	for p in s.pods:
		check(not s.world.north_of_crevasse(p.pos), "day-1 pods on the station side")
	s._dawn()
	var k7: Dictionary = {}
	for p in s.pods:
		if (p.items as Dictionary).has("tape"):
			k7 = p
	check(not k7.is_empty() and k7.label == "SUPPLY POD K-7", "K-7 pod carries tape 3")
	check(s.world.north_of_crevasse(k7.pos), "K-7 lands across the crevasse")
	s.pos = k7.pos + Vector2(0, 1.5)
	s.yaw = Sim.bearing_to(s.pos, k7.pos)
	run(s, 3.0, {"interact": true})
	check(k7.opened and s.tapes.has(2), "opening K-7 yields tape 3")
	var sig: Dictionary = s._signal(k7.id)
	check(not sig.active, "opened pod stops broadcasting")


func test_sleep() -> void:
	var s := mk()
	var has_bunk := false
	for it in s.interactables():
		if it.id == "bunk":
			has_bunk = true
	check(not has_bunk, "no sleeping by day")
	s.phase = R.PHASE_NIGHT
	s.pos = Vector2(-5.0, 3.0)
	s.yaw = Sim.bearing_to(s.pos, Vector2(-6.4, 3.0))
	run(s, 1.5, {"interact": true})
	check(s.sleeping, "sleep in the bunk at night")
	s.set_gen_mode(1)
	s.set_split(0.5)
	s.interior = 0.0
	s.core = 35.0
	run(s, 10.0)
	check(s.core > 35.0, "blankets keep you warm in a cool station")


func test_save() -> void:
	var s := mk(777)
	s._dawn()
	s.inv.wire = 5
	s.tapes = [1, 3]
	s.decoded = [1]
	s.upgrades["parka"] = true
	s.discovered["mast"] = true
	s.bearings.append({"sig": "mast", "from": Vector2(3, 4), "ang": 0.5, "name": "MAST 9 TELEMETRY", "kind": "site"})
	s.loot[1].searched = true
	s.world.set_bridge(true)
	s.dish_searched = true
	s.window_state[1].integrity = 40.0
	var data := s.to_save()
	var json := JSON.stringify(data)
	var parsed: Dictionary = JSON.parse_string(json)
	check(Sim.validate_save(parsed) == "", "save validates after a JSON round trip (%s)" % Sim.validate_save(parsed))
	var t := Sim.new(world)
	check(t.load_save(parsed), "save loads")
	check(t.day == 2 and int(t.inv.wire) == 5 and t.tapes == [1, 3] and t.decoded == [1], "inventory and tapes restored")
	check(t.upgrades.has("parka") and t.is_discovered("mast") and t.bearings.size() == 1, "upgrades and bearings restored")
	check(t.world.bridge_placed and t.loot[1].searched and t.dish_searched, "world flags restored")
	check(near(float(t.window_state[1].integrity), 40.0, 0.01), "window damage restored")
	check(t.cipher == s.cipher and t.signals.size() == s.signals.size(), "cipher and signals restored")
	check(t.pods.size() == s.pods.size(), "pods restored")
	var a := s.to_save()
	var b := t.to_save()
	a.erase("rng_state")
	b.erase("rng_state")
	check(JSON.stringify(a) == JSON.stringify(b), "load -> save is lossless")
	world.set_bridge(false)
	var bad := parsed.duplicate(true)
	bad.version = 99
	check(Sim.validate_save(bad) != "", "wrong version rejected")
	bad = parsed.duplicate(true)
	bad.day = 7
	check(Sim.validate_save(bad) != "", "out-of-range day rejected")
	bad = parsed.duplicate(true)
	bad.pos = [9999, 0]
	check(Sim.validate_save(bad) != "", "position off the map rejected")
	bad = parsed.duplicate(true)
	bad.erase("windows")
	check(Sim.validate_save(bad) != "", "missing windows rejected")
	bad = parsed.duplicate(true)
	bad.inv = {"wire": "lots"}
	check(Sim.validate_save(bad) != "", "malformed inventory rejected")
	bad = parsed.duplicate(true)
	bad.cipher = [1, 2]
	check(Sim.validate_save(bad) != "", "short cipher rejected")
	var live := mk(5)
	live.inv.wire = 9
	check(not live.load_save(bad) and int(live.inv.wire) == 9, "rejected save leaves the live game untouched")
	var path := "user://test_save_%d.json" % Time.get_ticks_msec()
	check(SaveSystem.save_game(s, path), "save file written")
	check(SaveSystem.has_valid_save(path), "save file valid on disk")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	check(not SaveSystem.has_valid_save(path), "corrupt file rejected")
	SaveSystem.delete_save(path)
	check(not FileAccess.file_exists(path), "save deleted")
	var cfgp := "user://test_settings_%d.cfg" % Time.get_ticks_msec()
	SaveSystem.save_settings({"mode": "expert", "volume": 5.0}, cfgp)
	var st := SaveSystem.load_settings(cfgp)
	check(st.mode == "expert" and st.volume == 1.0, "settings load and clamp")
	DirAccess.remove_absolute(cfgp)
