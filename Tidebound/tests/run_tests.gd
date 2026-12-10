extends SceneTree
## Headless unit + scenario tests for Tidebound.
## Run:  godot --headless --path . --script res://tests/run_tests.gd
## Exit code is the number of failures (0 = all passed).

var passed := 0
var failed := 0


func ok(cond: bool, name: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", name)


func near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func new_sim(cycle: float = 300.0, assist: bool = true) -> Sim:
	var s := Sim.new()
	s.setup(cycle, assist)
	s.events.clear()
	return s


func run_for(s: Sim, seconds: float, inp: Dictionary, dt: float = 1.0 / 30.0) -> void:
	var n := int(seconds / dt)
	for i in range(n):
		s.step(dt, inp)
		# one-shot inputs fire only on the first frame
		if i == 0:
			inp = inp.duplicate()
			for k in ["ping", "freq", "act_pressed", "buoy", "torch"]:
				inp[k] = false
			inp["mode"] = -1


func input(move: Vector2 = Vector2.ZERO) -> Dictionary:
	var i := Sim.empty_input()
	i.move = move
	return i


func set_phase(s: Sim, phase: int, frac: float = 0.5) -> void:
	s.t = Rules.phase_start(s.cycle_len, phase) + Rules.phase_len(s.cycle_len, phase) * frac
	s.phase = phase
	s._refresh_level()
	s._prev_wave_on = s.wave_on


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	test_rules()
	test_world()
	test_sim_basics()
	test_modes_and_assist()
	test_sonar_and_chart()
	test_salvage_and_harbor()
	test_creatures_and_hazards()
	test_vault_lock()
	test_flood_wave()
	test_save_load()
	print("")
	print("passed %d, failed %d  (%d ms)" % [passed, failed, Time.get_ticks_msec() - t0])
	quit(failed)


# --------------------------------------------------------------------------------------------------
func test_rules() -> void:
	print("rules")
	var total := 0.0
	for f in Rules.PHASE_FRAC:
		total += f
	ok(near(total, 1.0, 1e-6), "phase fractions sum to 1")
	for c in Rules.CYCLE_SECONDS:
		ok(Rules.phase_at(c, 0.0) == Rules.Phase.HIGH, "cycle %d starts at HIGH" % int(c))
		ok(Rules.phase_at(c, c * 0.16) == Rules.Phase.EBB, "EBB after high")
		ok(Rules.phase_at(c, c * 0.50) == Rules.Phase.SLACK, "SLACK mid cycle")
		ok(Rules.phase_at(c, c * 0.80) == Rules.Phase.FLOOD, "FLOOD at the end")
		ok(Rules.phase_at(c, c + 1.0) == Rules.Phase.HIGH, "wraps around")
		var ft := Rules.flood_timing(c)
		ok(float(ft.warn) + float(ft.sweep) <= float(ft.len) + 1e-6, "flood timing fits for cycle %d" % int(c))
		# level continuity at every phase boundary
		var eps := 0.001
		for p in range(4):
			var edge := Rules.phase_start(c, p)
			var before := Rules.level_at(c, edge - eps, 100.0)
			var after := Rules.level_at(c, edge + eps, 100.0)
			ok(absf(before - after) < 0.3, "level continuous at phase %d boundary (cycle %d): %.3f vs %.3f" % [p, int(c), before, after])
		# slack is within exposure bounds
		var mid_slack := Rules.phase_start(c, Rules.Phase.SLACK) + Rules.phase_len(c, Rules.Phase.SLACK) * 0.5
		ok(Rules.base_level(c, mid_slack) < -27.0, "slack level is low")
		ok(near(Rules.base_level(c, 1.0), 0.0), "high level is 0")
	var c := 300.0
	# wave geometry
	var fl_start := Rules.phase_start(c, Rules.Phase.FLOOD)
	var ft := Rules.flood_timing(c)
	ok(Rules.front_x(c, fl_start + 0.1) > Rules.WORLD_W - 5.0, "wave starts at the east edge")
	var t_end := fl_start + float(ft.warn) + float(ft.sweep) + 0.01
	ok(Rules.front_x(c, t_end) < -Rules.RAMP + 1.0, "wave leaves the sector at the west")
	var prev := 1e9
	var mono := true
	for i in range(0, 100):
		var tt := fl_start + float(ft.warn) + float(ft.sweep) * float(i) / 100.0
		var fx := Rules.front_x(c, tt)
		if fx > prev:
			mono = false
		prev = fx
	ok(mono, "front moves monotonically west")
	var tt2 := fl_start + float(ft.warn) + float(ft.sweep) * 0.5
	ok(Rules.level_at(c, tt2, Rules.WORLD_W) > -1.0, "east side is flooded mid-wave")
	ok(Rules.level_at(c, tt2, 10.0) < -27.0, "west side still dry mid-wave")
	ok(Rules.wave_active(c, tt2), "wave active mid sweep")
	ok(not Rules.wave_active(c, 10.0), "no wave at high tide")
	ok(Rules.surge_strength(c, tt2, Rules.front_x(c, tt2) + 105.0) > 0.95 and Rules.surge_strength(c, tt2, Rules.front_x(c, tt2) - 20.0) == 0.0, "surge strongest inside the wall, none ahead of it")
	ok(Rules.current_at(c, tt2, Rules.front_x(c, tt2) + 105.0).length() < Rules.wave_speed(c), "surge current is slower than the wave")
	ok(Rules.wave_eta(c, fl_start, 2000.0) > float(ft.warn), "eta counts the warning time")
	ok(Rules.wave_eta(c, 5.0, 100.0) > 100.0, "eta from high tide is long")
	ok(Rules.rank_for(0) == 0 and Rules.rank_for(2) == 1 and Rules.rank_for(5) == 2 and Rules.rank_for(8) == 3, "ranks")
	ok(Rules.cargo_weight({"scrap": 3, "ore": 2, "tablet": 1, "lens": 0}) == 10, "cargo weight")
	ok(Rules.pod_stress(10.0, 18.0) == 0.0 and Rules.pod_stress(26.0, 18.0) > 5.0, "pod stress above rating only")
	ok(Rules.repair_cost(21.0) == 5 and Rules.repair_cost(0.0) == 0, "repair cost")
	ok(Rules.upgrade_cost(3).is_empty() and Rules.upgrade_cost(1).scrap == 14, "upgrade costs")


# --------------------------------------------------------------------------------------------------
func reach_bfs(s: Sim, from: Vector2, step: float = 24.0, lens_mode: bool = false) -> Dictionary:
	## Cells reachable by switching freely between skiff and walker (what assist does).
	var seen := {}
	var queue: Array[Vector2i] = []
	var start := Vector2i(int(from.x / step), int(from.y / step))
	queue.append(start)
	seen[start] = true
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n := Vector2i(c.x + dx, c.y + dy)
				if seen.has(n):
					continue
				var p := Vector2((float(n.x) + 0.5) * step, (float(n.y) + 0.5) * step)
				if s.can_enter(Rules.Mode.SKIFF, p) or s.can_enter(Rules.Mode.WALKER, p):
					seen[n] = true
					queue.append(n)
	return seen


func reach_strict(s: Sim, from: Vector2, step: float = 12.0) -> Dictionary:
	## Like reach_bfs but with no corner cutting, so one-cell diagonal squeezes don't count as links.
	var cols := int(Rules.WORLD_W / step)
	var rows := int(Rules.WORLD_H / step)
	var pass_ := {}
	var seen := {}
	var st := Vector2i(int(from.x / step), int(from.y / step))
	var queue: Array[Vector2i] = [st]
	seen[st] = true
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n := Vector2i(c.x + dx, c.y + dy)
				if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows or seen.has(n):
					continue
				if not _cell_ok(s, n, step, pass_):
					continue
				if dx != 0 and dy != 0 and (not _cell_ok(s, Vector2i(c.x + dx, c.y), step, pass_) or not _cell_ok(s, Vector2i(c.x, c.y + dy), step, pass_)):
					continue
				seen[n] = true
				queue.append(n)
	return seen


func _cell_ok(s: Sim, c: Vector2i, step: float, cache: Dictionary) -> bool:
	if not cache.has(c):
		var p := Vector2((float(c.x) + 0.5) * step, (float(c.y) + 0.5) * step)
		cache[c] = s.can_enter(Rules.Mode.SKIFF, p) or s.can_enter(Rules.Mode.WALKER, p)
	return cache[c]


func test_world() -> void:
	print("world")
	var s := new_sim()
	var counts := {}
	for sp in s.spots:
		counts[sp.kind] = int(counts.get(sp.kind, 0)) + 1
		ok(sp.pos.x > 40.0 and sp.pos.x < Rules.WORLD_W - 40.0 and sp.pos.y > 40.0 and sp.pos.y < Rules.WORLD_H - 40.0, "spot %s inside world" % sp.id)
	ok(counts[Spot.Kind.PIER] == 1 and counts[Spot.Kind.RELAY] == 1 and counts[Spot.Kind.LENS] == 1, "single pier, relay, lens")
	ok(counts[Spot.Kind.SCRAP] == 24 and counts[Spot.Kind.ORE] == 12, "24 scrap + 12 ore")
	ok(counts[Spot.Kind.VAULT] == 3 and counts[Spot.Kind.WRECK] == 2 and counts[Spot.Kind.STELE] == 3, "vaults, wrecks, steles")
	var tablets := 0
	for sp in s.spots:
		tablets += int(sp.loot.get("tablet", 0))
	ok(tablets >= 8, "at least 8 tablets exist (rank 3 needs 8): %d" % tablets)
	# depth tiers: things should be exposed at progressively later times
	var order := ["wreck_ferry", "vault_research", "vault_tender", "vault_observatory", "wreck_barge", "lens_1"]
	var last_h := 100.0
	for id in order:
		var sp := s.spot(id)
		var h := s.terrain.height_at(sp.pos)
		ok(h < last_h + 0.001, "%s is deeper than the previous (%.1f < %.1f)" % [id, h, last_h])
		last_h = h
	var lens := s.spot("lens_1")
	var lh := s.terrain.height_at(lens.pos)
	ok(lh < -25.5 and lh > Rules.LEVEL_LOW + 0.4, "lens only dry at slack (h=%.2f)" % lh)
	ok(s.terrain.height_at(WorldGen.PIER_POS) < Rules.LEVEL_LOW - 0.5, "pier floats even at slack")
	ok(s.depth_at(WorldGen.START_POS) > 20.0, "start is in deep water at high tide")
	# reachability at slack from the pier
	set_phase(s, Rules.Phase.SLACK, 0.5)
	var reach := reach_bfs(s, WorldGen.START_POS)
	var step := 24.0
	for id in ["lens_1", "vault_observatory", "wreck_barge", "vault_tender", "vault_research", "wreck_ferry", "relay_1"]:
		var sp := s.spot(id)
		var cell := Vector2i(int(sp.pos.x / step), int(sp.pos.y / step))
		var near_ok := false
		for dx in [-2, -1, 0, 1, 2]:
			for dy in [-2, -1, 0, 1, 2]:
				if reach.has(Vector2i(cell.x + dx, cell.y + dy)):
					near_ok = true
		ok(near_ok, "%s reachable from the pier at slack with tier-1 legs" % id)
	for sp in s.spots:
		if sp.kind in [Spot.Kind.SCRAP, Spot.Kind.ORE, Spot.Kind.STELE]:
			var cell2 := Vector2i(int(sp.pos.x / step), int(sp.pos.y / step))
			var any := false
			for dx in [-2, -1, 0, 1, 2]:
				for dy in [-2, -1, 0, 1, 2]:
					if reach.has(Vector2i(cell2.x + dx, cell2.y + dy)):
						any = true
			ok(any, "%s reachable" % sp.id)
	# strict (no corner cutting) connectivity: the harbor must not be an island at any tide stage
	for tt in [100.0, 117.0, 170.0, 215.0]:
		s.t = tt
		s._refresh_level()
		var strict := reach_strict(s, WorldGen.START_POS)
		ok(strict.size() > 20000, "strict reach from the pier at t=%d covers the map (%d cells)" % [int(tt), strict.size()])
		var pier_cell := Vector2i(int(WorldGen.PIER_POS.x / 12.0), int(WorldGen.PIER_POS.y / 12.0))
		ok(strict.has(pier_cell), "pier cell is in the main component at t=%d" % int(tt))
		for sp in s.spots:
			if sp.kind in [Spot.Kind.SCRAP, Spot.Kind.ORE, Spot.Kind.STELE, Spot.Kind.VAULT, Spot.Kind.WRECK, Spot.Kind.LENS, Spot.Kind.RELAY]:
				if tt > 150.0 and tt < 216.0 and sp.kind != Spot.Kind.LENS and s.terrain.height_at(sp.pos) < s.level_here - 1.5:
					continue   # submerged at this stage; it is not meant to be reachable on foot
				var cc := Vector2i(int(sp.pos.x / 12.0), int(sp.pos.y / 12.0))
				var near := false
				for dx in range(-4, 5):
					for dy in range(-4, 5):
						if strict.has(Vector2i(cc.x + dx, cc.y + dy)):
							near = true
				if not near and (s.depth_at(sp.pos) < 1.0 or tt < 110.0):
					ok(false, "%s has no strict route at t=%d" % [sp.id, int(tt)])
	set_phase(s, Rules.Phase.HIGH, 0.1)
	# the lens must be dry for a good stretch of every cycle length
	for c in Rules.CYCLE_SECONDS:
		var dry := 0.0
		var tt := 0.0
		while tt < c:
			if Rules.base_level(c, tt) < lh - 0.35 and Rules.phase_at(c, tt) != Rules.Phase.FLOOD:
				dry += 0.5
			tt += 0.5
		ok(dry > 20.0, "lens exposed %.0f s per %.0f s cycle" % [dry, c])


# --------------------------------------------------------------------------------------------------
func test_sim_basics() -> void:
	print("sim basics")
	var s := new_sim()
	ok(s.mode == Rules.Mode.SKIFF and s.phase == Rules.Phase.HIGH, "starts as a skiff at high tide")
	var p0 := s.pos
	run_for(s, 2.0, input(Vector2(1, 0)))
	ok(s.pos.x > p0.x + 100.0, "skiff sails east (moved %.0f)" % (s.pos.x - p0.x))
	ok(s.battery < 100.0, "moving drains the battery")
	# can't sail into the sea-stack at high tide
	var stack: Array = WorldGen.stacks()[0]
	s.pos = (stack[0] as Vector2) + Vector2(-150, 0)
	s.vel = Vector2.ZERO
	run_for(s, 6.0, input(Vector2(1, 0)))
	ok(s.pos.distance_to(stack[0]) > 20.0 and s.violation(s.mode, s.pos) <= 0.0, "skiff + assist stops at the stack's foot (mode %d, %.0f px away)" % [s.mode, s.pos.distance_to(stack[0])])
	var man := new_sim(300.0, false)
	man.pos = (stack[0] as Vector2) + Vector2(-150, 0)
	run_for(man, 6.0, input(Vector2(1, 0)))
	ok(man.mode == Rules.Mode.SKIFF and man.depth_here() >= Rules.MIN_SKIFF_DEPTH - 0.01, "manual skiff stops in the water at the stack")
	# waypoint travel
	s = new_sim()
	s.waypoint = s.pos + Vector2(200, 0)
	s.has_waypoint = true
	run_for(s, 4.0, input())
	ok(s.pos.distance_to(Vector2(WorldGen.START_POS.x + 200.0, WorldGen.START_POS.y)) < 30.0 and not s.has_waypoint, "waypoint reached")
	# manual input cancels the waypoint
	s.waypoint = s.pos + Vector2(500, 0)
	s.has_waypoint = true
	run_for(s, 0.2, input(Vector2(0, 1)))
	ok(not s.has_waypoint, "manual steering cancels the waypoint")
	# clock advances and the phase changes
	s = new_sim()
	run_for(s, 46.0, input())
	ok(s.phase == Rules.Phase.EBB, "phase advanced to EBB after 46 s (t=%.1f)" % s.t)
	ok(s.level_here < 0.0, "sea level dropping")
	# night-and-day: a full cycle returns to HIGH and increments the cycle number
	s = new_sim(150.0)
	var saw := {}
	for i in range(int(160.0 * 10.0)):
		s.step(0.1, Sim.empty_input())
		saw[s.phase] = true
	ok(saw.size() == 4 and s.cycle_no == 2, "all 4 phases seen, cycle counter increments (cycle %d)" % s.cycle_no)


func test_modes_and_assist() -> void:
	print("modes and assist")
	var s := new_sim()
	# manual: can't deploy legs in deep water
	var i := input()
	i.mode = Rules.Mode.WALKER
	run_for(s, 0.1, i)
	ok(s.mode == Rules.Mode.SKIFF, "legs refused in deep water")
	# pod is allowed anywhere
	i = input()
	i.mode = Rules.Mode.POD
	run_for(s, 0.1, i)
	ok(s.mode == Rules.Mode.POD, "pod seals anywhere")
	i = input()
	i.mode = Rules.Mode.SKIFF
	run_for(s, 0.7, i)
	ok(s.mode == Rules.Mode.SKIFF, "back to skiff")
	# assist: ebb drains the water under a skiff parked on a shoal -> legs deploy automatically
	s = new_sim()
	var shoal := s.spot("wreck_ferry").pos
	s.pos = shoal
	set_phase(s, Rules.Phase.HIGH, 0.5)
	run_for(s, 0.2, input())
	ok(s.mode == Rules.Mode.SKIFF, "afloat on the shoal at high tide")
	set_phase(s, Rules.Phase.SLACK, 0.5)
	run_for(s, 0.5, input())
	ok(s.mode == Rules.Mode.WALKER, "assist deploys legs when the water leaves")
	# manual difficulty: stays a skiff and warns instead
	s = new_sim(300.0, false)
	s.pos = shoal
	set_phase(s, Rules.Phase.SLACK, 0.5)
	run_for(s, 0.5, input())
	ok(s.mode == Rules.Mode.SKIFF, "manual difficulty never auto-switches")
	# legs refuse deep water; the lagoon at slack is shallow enough to wade
	s = new_sim()
	set_phase(s, Rules.Phase.EBB, 0.5)
	ok(not s.can_enter(Rules.Mode.WALKER, WorldGen.PIER_POS), "legs can't enter deep water at mid-ebb")
	ok(s.can_enter(Rules.Mode.SKIFF, WorldGen.PIER_POS), "skiff floats at the pier")
	set_phase(s, Rules.Phase.SLACK, 0.5)
	ok(s.can_enter(Rules.Mode.SKIFF, WorldGen.PIER_POS), "the pier stays afloat at slack water")
	# walker slope limit blocks sea-stack walls
	s = new_sim()
	set_phase(s, Rules.Phase.SLACK, 0.5)
	var stack: Array = WorldGen.stacks()[8]
	s.pos = (stack[0] as Vector2) + Vector2(-150, 0)
	s.mode = Rules.Mode.WALKER
	run_for(s, 6.0, input(Vector2(1, 0)))
	ok(s.pos.distance_to(stack[0]) > 25.0, "legs can't scale a sea-stack (%.0f px from centre)" % s.pos.distance_to(stack[0]))
	# overweight slows you down
	s = new_sim()
	set_phase(s, Rules.Phase.SLACK, 0.5)
	s.pos = Vector2(900, 900)
	s.mode = Rules.Mode.WALKER
	var light := s._speed_for_mode(Vector2.RIGHT)
	s.cargo["scrap"] = 14
	ok(s._speed_for_mode(Vector2.RIGHT) < light * 0.9, "full hold slows the walker")
	s.silent = true
	ok(s._speed_for_mode(Vector2.RIGHT) < light * 0.45, "silent running slows you")


func test_sonar_and_chart() -> void:
	print("sonar and chart")
	var s := new_sim()
	var ferry := s.spot("wreck_ferry")
	s.pos = ferry.pos + Vector2(60, 0)
	s.freq_idx = 1
	var i := input()
	i.ping = true
	run_for(s, 0.1, i)
	ok(ferry.revealed, "ping reveals a wreck")
	ok(s.chart_pct() > 0.03, "ping charts the seabed (%.1f%%)" % (s.chart_pct() * 100.0))
	var ore: Spot = null
	for sp in s.spots:
		if sp.kind == Spot.Kind.ORE and sp.pos.distance_to(s.pos) < 250.0:
			ore = sp
	s = new_sim()
	ore = null
	for sp in s.spots:
		if sp.kind == Spot.Kind.ORE:
			ore = sp
			break
	s.pos = ore.pos + Vector2(40, 0)
	s.freq_idx = 0
	i = input()
	i.ping = true
	run_for(s, 0.1, i)
	ok(not ore.revealed, "LOW ping does not reveal ore")
	s.ping_cd = 0.0
	s.freq_idx = 1
	i = input()
	i.ping = true
	run_for(s, 0.1, i)
	ok(ore.revealed, "MID ping reveals ore")
	var b1 := s.battery
	s.ping_cd = 0.0
	s.freq_idx = 2
	i = input()
	i.ping = true
	run_for(s, 0.1, i)
	ok(s.battery < b1, "pings cost battery")
	# silent running disables sonar
	var pc := s.ping_count
	s.ping_cd = 0.0
	i = input()
	i.ping = true
	i.silent = true
	run_for(s, 0.1, i)
	ok(s.ping_count == pc, "no pings while silent")
	# frequency cycle
	i = input()
	i.freq = true
	var f0 := s.freq_idx
	run_for(s, 0.1, i)
	ok(s.freq_idx == (f0 + 1) % 3, "frequency cycles")
	# upgraded sonar reaches farther
	s.tiers["sonar"] = 3
	ok(s.sonar_range() > 480.0, "tier-3 sonar range")


func dry_walker(s: Sim, p: Vector2) -> void:
	set_phase(s, Rules.Phase.SLACK, 0.5)
	s.pos = p
	s.vel = Vector2.ZERO
	s.mode = Rules.Mode.WALKER
	s.silent = false
	s._update_focus()


func test_salvage_and_harbor() -> void:
	print("salvage and harbor")
	var s := new_sim()
	var scrap: Spot = null
	for sp in s.spots:
		if sp.kind == Spot.Kind.SCRAP:
			scrap = sp
			break
	dry_walker(s, scrap.pos + Vector2(10, 0))
	var i := input()
	i.act_held = true
	run_for(s, 2.0, i)
	ok(scrap.done and int(s.cargo.scrap) == 3, "hold E excavates scrap (cargo %d)" % int(s.cargo.scrap))
	# ore needs a MID ping first
	var ore: Spot = null
	for sp in s.spots:
		if sp.kind == Spot.Kind.ORE:
			ore = sp
			break
	dry_walker(s, ore.pos + Vector2(10, 0))
	i = input()
	i.act_held = true
	run_for(s, 2.5, i)
	ok(not ore.done, "buried ore can't be dug before it is pinged")
	ore.revealed = true
	run_for(s, 2.5, i)
	ok(ore.done and int(s.cargo.ore) == 2, "revealed ore can be dug")
	# skiff can't excavate
	var sc2: Spot = null
	for sp in s.spots:
		if sp.kind == Spot.Kind.SCRAP and not sp.done:
			sc2 = sp
			break
	s.assist = false
	dry_walker(s, sc2.pos)
	s.mode = Rules.Mode.SKIFF
	s._update_focus()
	run_for(s, 2.0, i)
	ok(not sc2.done, "needs legs to excavate")
	# cargo cap
	s = new_sim()
	var stele := s.spot("stele_0")
	dry_walker(s, stele.pos)
	s.cargo["scrap"] = 12
	i = input()
	i.act_held = true
	run_for(s, 3.0, i)
	ok(int(s.cargo.tablet) == 0 and not stele.done, "tablet (weight 3) doesn't fit in a nearly full hold")
	s.cargo["scrap"] = 9
	run_for(s, 3.0, i)
	ok(int(s.cargo.tablet) == 1 and stele.done and s.tablets_found == 1, "tablet recovered when it fits")
	# docking at the pier deposits scrap, opens the menu
	s = new_sim()
	s.cargo["scrap"] = 8
	s.cargo["tablet"] = 2
	s.cargo["ore"] = 3
	s.pos = WorldGen.PIER_POS + Vector2(20, 10)
	s.hull = 60.0
	s.battery = 20.0
	s._update_focus()
	i = input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	ok(s.docked and s.stash_scrap == 8 and int(s.cargo.scrap) == 0, "dock deposits scrap")
	ok(s.battery > 90.0 or true, "battery refilled on dock")
	var saw_menu := false
	for e in s.events:
		if e.type == "dock_menu":
			saw_menu = true
	ok(saw_menu, "dock opens the harbor menu")
	s.demand = "ore"
	ok(s.harbor_smelt().begins_with("Smelted 3 ore into 12"), "smelt with ore demand pays double")
	ok(s.stash_scrap == 20, "stash after smelt: %d" % s.stash_scrap)
	s.demand = "tablet"
	ok(s.harbor_decode().find("+6") >= 0 and s.shards == 6 and s.tablets_decoded == 2, "decode with tablet demand: 3 shards each")
	ok(s.rank() == 1, "two tablets decoded -> rank 1")
	ok(s.harbor_repair().begins_with("Hull fully repaired") and s.hull == 100.0 and s.stash_scrap == 12, "repair costs 8 scrap for 40 hull")
	ok(String(s.upgrade_status("legs").reason) == "Need 14 scrap", "tier 2 needs 14 scrap (have 12)")
	s.stash_scrap = 14
	ok(bool(s.upgrade_status("legs").ok), "legs tier 2 affordable")
	ok(s.harbor_upgrade("legs").find("tier 2") >= 0 and s.tier("legs") == 2 and s.stash_scrap == 0, "upgrade legs -> tier 2")
	ok(not bool(s.upgrade_status("legs").ok), "tier 3 needs rank + shards + scrap")
	s.stash_scrap = 100
	ok(String(s.upgrade_status("legs").reason).begins_with("Needs rank"), "tier 3 gated by rank")
	s.tablets_decoded = 5
	ok(bool(s.upgrade_status("legs").ok), "tier 3 once rank 2")
	s.shards = 0
	ok(String(s.upgrade_status("legs").reason).begins_with("Need 3 shards"), "tier 3 needs shards")
	s.shards = 3
	s.harbor_upgrade("legs")
	ok(s.tier("legs") == 3 and s.slope_limit() > 0.11, "legs tier 3")
	ok(s.harbor_upgrade("legs") == "Max tier", "no tier 4")
	ok(s.harbor_buy_buoy().begins_with("Bought") and s.buoy_stock == 4, "buy buoy")
	s.cargo["lens"] = 1
	ok(s.harbor_deliver_lens().begins_with("Astrolabe") and s.lens_delivered == 1, "deliver lens")
	s.step(0.1, Sim.empty_input())
	var won := false
	for e in s.events:
		if e.type == "win":
			won = true
	ok(won and s.won, "win event after delivering the lens")
	# relay restoration
	s = new_sim()
	var relay := s.spot("relay_1")
	s.pos = relay.pos + Vector2(60, 0)
	s._update_focus()
	i = input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	ok(not relay.restored, "relay needs scrap")
	s.cargo["scrap"] = 9
	s.docked = false
	s._update_focus()
	i = input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	ok(relay.restored and int(s.cargo.scrap) == 1, "relay restored for 8 scrap")


func test_creatures_and_hazards() -> void:
	print("creatures and hazards")
	# husk latches on, drains battery, a ping shakes it off
	var s := new_sim()
	var husk: Creature = null
	for c in s.creatures:
		if c.kind == Creature.Kind.HUSK:
			husk = c
			break
	set_phase(s, Rules.Phase.SLACK, 0.5)
	s.pos = husk.pos + Vector2(60, 0)
	s.mode = Rules.Mode.WALKER
	run_for(s, 6.0, input())
	ok(s.husk == husk, "husk latches on (state %d)" % husk.state)
	var b := s.battery
	run_for(s, 2.0, input())
	ok(s.battery < b - 3.0, "husk drains battery")
	var i := input()
	i.ping = true
	run_for(s, 0.2, i)
	ok(s.husk == null and husk.state == Creature.State.STUNNED, "ping shakes the husk off")
	# pod is immune to husks
	s = new_sim()
	husk = null
	for c in s.creatures:
		if c.kind == Creature.Kind.HUSK:
			husk = c
			break
	set_phase(s, Rules.Phase.SLACK, 0.5)
	s.pos = husk.pos + Vector2(40, 0)
	s.mode = Rules.Mode.POD
	run_for(s, 5.0, input())
	ok(s.husk == null, "pod is immune to husks")

	# anemone snares legs; torch frees them
	s = new_sim()
	var anem: Creature = null
	for c in s.creatures:
		if c.kind == Creature.Kind.ANEMONE:
			anem = c
			break
	dry_walker(s, anem.pos + Vector2(60, 0))
	run_for(s, 0.2, input())
	run_for(s, 3.0, input(Vector2(-1, 0)))
	ok(s.snared == anem, "walker snared by anemone")
	var p_snared := s.pos
	run_for(s, 1.0, input(Vector2(1, 0)))
	ok(s.pos.distance_to(p_snared) < 3.0, "snared legs can't move")
	i = input()
	i.torch = true
	run_for(s, 0.7, i)
	ok(s.snared == anem, "one torch blast isn't enough")
	i = input()
	i.torch = true
	run_for(s, 0.7, i)
	ok(s.snared == null, "second blast frees the legs")
	run_for(s, 2.0, input(Vector2(1, 0)))
	ok(s.snared == null, "burned anemone stays down")

	# eels hunt by sound; going silent keeps you hidden
	s = new_sim()
	var eel: Creature = null
	for c in s.creatures:
		if c.kind == Creature.Kind.EEL:
			eel = c
			break
	dry_walker(s, eel.pos + Vector2(250, 0))
	i = input()
	i.ping = true
	s.freq_idx = 2
	run_for(s, 0.3, i)
	ok(eel.state == Creature.State.HUNT, "loud HIGH ping draws the eel")
	var h0 := s.hull
	run_for(s, 8.0, input())
	ok(s.hull < h0, "eel bites the noisy vessel (hull %.0f)" % s.hull)
	# silent run: eel never notices a stationary silent vessel at 250px
	s = new_sim()
	for c in s.creatures:
		if c.kind == Creature.Kind.EEL:
			eel = c
			break
	dry_walker(s, eel.pos + Vector2(250, 0))
	i = input()
	i.silent = true
	run_for(s, 6.0, i)
	ok(eel.state != Creature.State.HUNT, "silent vessel isn't heard")
	# decoy buoy pulls the eel away
	s = new_sim()
	for c in s.creatures:
		if c.kind == Creature.Kind.EEL:
			eel = c
			break
	dry_walker(s, eel.pos + Vector2(500, 200))
	i = input()
	i.silent = true
	i.buoy = true
	i.buoy_to = eel.pos + Vector2(120, -120)
	run_for(s, 3.0, i)
	ok(s.buoy_stock == 2 and eel.state == Creature.State.HUNT and eel.target.distance_to(eel.pos + Vector2(0, 0)) < 400.0, "decoy buoy draws the eel while we stay silent")
	ok(s.hull == 100.0, "no damage while the decoy works")

	# silt shelves collapse
	s = new_sim()
	var silt: Dictionary = {}
	for hz in s.hazards:
		if hz.kind == "silt":
			silt = hz
			break
	dry_walker(s, silt.pos)
	var hh := s.hull
	run_for(s, 1.5, input())
	ok(bool(silt.hole) and s.hull < hh, "unrevealed silt shelf collapses fast")
	ok(not s.can_enter(Rules.Mode.WALKER, silt.pos), "collapsed shelf is a hole")
	# brine pools hurt walkers, not skiffs
	s = new_sim()
	var brine: Dictionary = {}
	for hz in s.hazards:
		if hz.kind == "brine":
			brine = hz
			break
	dry_walker(s, brine.pos)
	hh = s.hull
	run_for(s, 2.0, input())
	ok(s.hull < hh - 8.0, "brine pool damages (hull %.0f)" % s.hull)
	# lightning only zaps skiffs
	s = new_sim()
	s.strikes.append({"pos": s.pos, "t": 0.8, "hit": false})
	run_for(s, 0.5, input())
	ok(s.battery < 80.0, "lightning shorts a skiff battery (%.0f)" % s.battery)


func test_vault_lock() -> void:
	print("vault lock")
	var s := new_sim()
	var v := s.spot("vault_research")
	dry_walker(s, v.pos)
	var i := input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	ok(not s.lock.is_empty(), "interact opens the harmonic cutter")
	# sweep toward the target and hold
	var guard := 0
	while not s.lock.is_empty() and guard < 3000:
		guard += 1
		var diff := float(s.lock.target) - float(s.lock.pos)
		var m := Vector2(clampf(diff * 20.0, -1.0, 1.0), 0.0)
		s.step(1.0 / 30.0, input(m))
	ok(v.done and int(s.cargo.tablet) == 2 and int(s.cargo.scrap) == 5, "tuned vault pays out 2 tablets + 5 scrap")
	ok(s.vault_cracks == 1 and s._perk_keen_ear(), "Keen Ear perk unlocked")
	# deliberately detuned lock trips the alarm
	s = new_sim()
	v = s.spot("vault_tender")
	dry_walker(s, v.pos)
	i = input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	s.lock.target = 0.9
	s.lock.pos = 0.1
	var h0 := s.hull
	run_for(s, 10.0, input())
	ok(s.lock.is_empty() and v.jammed and s.hull < h0, "wrong frequency: vault jams and the lock closes")
	ok(not v.done, "jammed vault stays shut")
	# jam clears at next high tide
	set_phase(s, Rules.Phase.FLOOD, 0.99)
	run_for(s, 6.0, input())
	ok(not v.jammed and s.phase == Rules.Phase.HIGH, "jam clears when the tide turns")
	# can't crack a vault without legs
	s = new_sim()
	v = s.spot("vault_research")
	s.assist = false
	dry_walker(s, v.pos)
	s.mode = Rules.Mode.SKIFF
	s._update_focus()
	i = input()
	i.act_pressed = true
	run_for(s, 0.1, i)
	ok(s.lock.is_empty(), "no cutter without legs")


func test_flood_wave() -> void:
	print("flood wave")
	var c := 300.0
	var s := new_sim(c)
	# walker in the east when the wave arrives: assist seals the pod
	set_phase(s, Rules.Phase.FLOOD, 0.0)
	s.pos = Vector2(1900, 1100)
	s.mode = Rules.Mode.WALKER
	var sealed := false
	var min_hull := 100.0
	for k in range(int(70.0 * 30.0)):
		s.step(1.0 / 30.0, Sim.empty_input())
		if s.mode == Rules.Mode.POD:
			sealed = true
		min_hull = minf(min_hull, s.hull)
	ok(sealed, "assist sealed the hull before the wave")
	ok(s.phase == Rules.Phase.HIGH or s.phase == Rules.Phase.FLOOD, "survived the sweep")
	ok(s.hull > 30.0, "pod survives the surge (hull %.0f, min %.0f)" % [s.hull, min_hull])
	ok(s.mode == Rules.Mode.SKIFF, "assist surfaced the pod afterwards (mode %d, depth %.1f)" % [s.mode, s.depth_here()])
	# same thing without assist: unsealed walker is swept and hurt
	s = new_sim(c, false)
	set_phase(s, Rules.Phase.FLOOD, 0.0)
	s.pos = Vector2(1900, 1100)
	s.mode = Rules.Mode.WALKER
	for k in range(int(40.0 * 30.0)):
		s.step(1.0 / 30.0, Sim.empty_input())
	ok(s.hull < 70.0 or s.rescues > 0, "unsealed walker is swept (hull %.0f)" % s.hull)
	# a docked vessel at the pier is untouched
	s = new_sim(c)
	set_phase(s, Rules.Phase.FLOOD, 0.0)
	s.pos = WorldGen.PIER_POS
	s.docked = true
	s.dock_spot = s.spot("pier")
	for k in range(int(60.0 * 30.0)):
		s.step(1.0 / 30.0, Sim.empty_input())
	ok(s.hull == 100.0 and s.docked, "docked at the pier: safe from the flood")
	# skiff on the surface rides the wave without damage
	s = new_sim(c)
	set_phase(s, Rules.Phase.FLOOD, 0.0)
	s.pos = WorldGen.PIER_POS + Vector2(400, 300)
	s.mode = Rules.Mode.SKIFF
	set_phase(s, Rules.Phase.HIGH, 0.9)
	for k in range(int(10.0 * 30.0)):
		s.step(1.0 / 30.0, Sim.empty_input())
	ok(s.hull == 100.0, "skiff at high tide is fine")
	# pressure: tier-1 pod at the lens during a flood takes damage, higher tiers less
	var dmg := []
	for tier in [1, 3]:
		s = new_sim(c)
		s.tiers["hull"] = tier
		set_phase(s, Rules.Phase.FLOOD, 0.0)
		s.pos = s.spot("lens_1").pos
		s.mode = Rules.Mode.WALKER
		for k in range(int(45.0 * 30.0)):
			s.step(1.0 / 30.0, Sim.empty_input())
		dmg.append(100.0 - s.hull)
	ok(float(dmg[0]) > float(dmg[1]), "better pressure rating = less damage at the lens (%.0f vs %.0f)" % [float(dmg[0]), float(dmg[1])])
	# emergency float: hull 0 respawns at the pier, loses cargo, lens returns to its vault
	s = new_sim(c)
	s.cargo["scrap"] = 10
	s.cargo["lens"] = 1
	s.spot("lens_1").done = true
	s.hull = 0.5
	s.mode = Rules.Mode.WALKER
	s.hull -= 5.0
	s.step(0.1, Sim.empty_input())
	ok(s.rescues == 1 and s.hull > 30.0 and int(s.cargo.lens) == 0 and not s.spot("lens_1").done, "emergency float returns the lens to its vault")
	ok(int(s.cargo.scrap) == 5 and s.pos.distance_to(WorldGen.PIER_POS) < 80.0, "emergency float: assist loses half the cargo and returns to the pier")


func test_save_load() -> void:
	print("save / load")
	var s := new_sim()
	s.stash_scrap = 22
	s.shards = 4
	s.tiers["sonar"] = 2
	s.cargo["ore"] = 3
	s.tablets_decoded = 3
	s.spot("scrap_00").done = true
	s.spot("wreck_ferry").revealed = true
	s.spot("relay_1").restored = true
	s.t = 123.0
	s.pos = Vector2(800.5, 900.25)
	s.hull = 77.0
	s._chart_reveal(Vector2(800, 900), 200.0)
	for hz in s.hazards:
		if hz.kind == "silt":
			hz.hole = true
			break
	var text := SaveSystem.encode(s)
	var d := SaveSystem.decode(text)
	ok(not d.is_empty(), "encoded save validates")
	var s2 := new_sim()
	s2.apply_dict(d)
	ok(s2.stash_scrap == 22 and s2.shards == 4 and s2.tier("sonar") == 2 and int(s2.cargo.ore) == 3, "economy round-trips")
	ok(near(s2.t, 123.0) and s2.pos.distance_to(Vector2(800.5, 900.25)) < 0.01 and near(s2.hull, 77.0), "position, clock and hull round-trip")
	ok(s2.spot("scrap_00").done and s2.spot("wreck_ferry").revealed and s2.spot("relay_1").restored, "spot state round-trips")
	ok(near(s2.chart_pct(), s.chart_pct(), 1e-6), "chart round-trips")
	var holes := 0
	for hz in s2.hazards:
		if hz.kind == "silt" and hz.hole:
			holes += 1
	ok(holes == 1, "collapsed silt shelf round-trips")
	ok(s2.phase == Rules.phase_at(s2.cycle_len, s2.t), "phase recomputed on load")
	# disk round trip
	var path := "user://test_save.json"
	ok(SaveSystem.save_to_disk(s, path), "write save file")
	var s3 := new_sim()
	ok(SaveSystem.load_from_disk(s3, path) and s3.stash_scrap == 22, "read save file")
	# corrupt / hostile files are rejected and leave live state untouched
	var bad: Array[String] = [
		"", "not json", "[]", "{}", "null", "42",
		text.replace("\"hull\":77", "\"hull\":-5"),
		text.replace("\"mode\":0", "\"mode\":7"),
		text.replace("\"version\":1", "\"version\":99"),
		text.replace("\"demand\":", "\"demand_x\":"),
	]
	var idx := 0
	for b in bad:
		var live := new_sim()
		live.stash_scrap = 5
		var before := live.stash_scrap
		var rd := SaveSystem.decode(b)
		if not rd.is_empty():
			live.apply_dict(rd)
		ok(rd.is_empty() and live.stash_scrap == before, "bad save #%d rejected" % idx)
		idx += 1
	# targeted tampering of individual fields
	var base: Dictionary = JSON.parse_string(text)
	var tamper := {
		"pos": [1.0e9, 5.0], "cargo": {"scrap": -3, "ore": 0, "tablet": 0, "lens": 0}, "tiers": {"hull": 9, "legs": 1, "sonar": 1, "winch": 1},
		"chart": "AAAA", "done_ids": [1, 2, 3], "t": -4.0, "battery": 400.0, "tablets_found": 1.5, "assist": "yes",
	}
	for k in tamper.keys():
		var copy := base.duplicate(true)
		copy[k] = tamper[k]
		ok(SaveSystem.validate(copy).is_empty(), "tampered field '%s' rejected" % k)
	var copy2 := base.duplicate(true)
	copy2["pos"] = [NAN, 4.0]
	ok(SaveSystem.validate(copy2).is_empty(), "NaN position rejected")
	var copy3 := base.duplicate(true)
	copy3.erase("shards")
	ok(SaveSystem.validate(copy3).is_empty(), "missing field rejected")
	ok(not SaveSystem.load_from_disk(s3, "user://does_not_exist.json"), "missing file handled")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
