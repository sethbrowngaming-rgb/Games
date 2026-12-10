extends SceneTree
## Headless "can this game be finished?" bot. It plays the Sim through the same input dictionary the real game uses:
## walk to a stele, bring the tablet to the pier, decode it, wait for the trench to open, crack the Lens Vault with the
## Harmonic Cutter, run home before the flood and deliver the lens. Run:
##   godot --headless --path . --script res://tests/bot.gd [-- quick|demo|standard] [expert]

const CELL := 12.0
const COLS := 200
const ROWS := 140
const DT := 1.0 / 30.0

var sim: Sim
var stage := "tablet"
var path: Array[Vector2] = []
var replan := 0.0
var steps := 0
var act_cd := 0.0
var torch_cd := 0.0
var log_lines: Array[String] = []
var toast_count := 0
var last_stage_log := ""
var depart_check := 0.0
var depart_ok := false
var diag := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cycles: Array = [150.0, 300.0]
	var assist := true
	for a in args:
		match a:
			"quick":
				cycles = [150.0]
			"demo":
				cycles = [300.0]
			"standard":
				cycles = [900.0]
			"all":
				cycles = [150.0, 300.0, 900.0]
			"expert":
				assist = false
			"diag":
				diag = true
	var fails := 0
	for c in cycles:
		if not _play(float(c), assist):
			fails += 1
	print("BOT RESULT: %s" % ("ALL RUNS WON" if fails == 0 else "%d RUN(S) DID NOT WIN" % fails))
	quit(1 if fails > 0 else 0)


func _say(msg: String) -> void:
	print("[%6.1fs c%d %s] %s" % [sim.clock, sim.cycle_no, Rules.PHASE_SHORT[sim.phase], msg])


func _play(cycle: float, assist: bool) -> bool:
	sim = Sim.new()
	sim.setup(cycle, assist)
	stage = "tablet"
	steps = 0
	path.clear()
	var max_steps := int(cycle * 8.0 / DT)
	print("== bot run: cycle %ds, %s ==" % [int(cycle), "guided" if assist else "expert"])
	while not sim.won and steps < max_steps:
		var inp := Sim.empty_input()
		_decide(inp)
		sim.step(DT, inp)
		for e in sim.events:
			if String(e.type) == "toast" and String(e.kind) in ["danger", "good"]:
				_say(String(e.text))
		sim.events.clear()
		steps += 1
		if diag and steps % 300 == 0:
			_say("pos %s mode %d docked %s snared %s batt %d stun %.1f stage %s hull %d replan %.1f path %d" % [str(sim.pos.round()), sim.mode, str(sim.docked), str(sim.snared != null), int(sim.battery), sim.stun, stage, int(sim.hull), replan, path.size()])
		if stage != last_stage_log:
			last_stage_log = stage
			_say("stage -> %s" % stage)
	var ok := sim.won
	print("%s after %.0f s (cycle %d): hull %d, rescues %d, pings %d, tablets %d, vault cracks %d" % [
		"WON" if ok else "NOT WON", sim.clock, sim.cycle_no, int(sim.hull), sim.rescues, sim.ping_count, sim.tablets_decoded, sim.vault_cracks])
	return ok


# ------------------------------------------------------------------------------------------------

var _pcache := PackedByteArray()
var banned := {}
var stuck_ref := Vector2.ZERO
var stuck_t := 0.0


func _cell_of(p: Vector2) -> int:
	return clampi(int(p.y / CELL), 0, ROWS - 1) * COLS + clampi(int(p.x / CELL), 0, COLS - 1)


func _center(k: int) -> Vector2:
	return Vector2((float(k % COLS) + 0.5) * CELL, (float(k / COLS) + 0.5) * CELL)


func _passable_k(k: int) -> bool:
	if _pcache[k] == 0:
		var c := _center(k)
		var ok := false
		if banned.has(k) and sim.clock < float(banned[k]):
			ok = false
		else:
			ok = sim.can_enter(Rules.Mode.SKIFF, c) or sim.can_enter(Rules.Mode.WALKER, c)
		_pcache[k] = 1 if ok else 2
	return _pcache[k] == 1


func _passable(p: Vector2) -> bool:
	return _passable_k(_cell_of(p))


## A* over 12 px cells (8-neighbour, no corner cutting). Returns world-space cell centres from the cell after the
## start up to the goal cell, or [] when there is no route.
func _plan(target: Vector2) -> Array[Vector2]:
	if _pcache.size() != COLS * ROWS:
		_pcache.resize(COLS * ROWS)
	_pcache.fill(0)
	var start := _cell_of(sim.pos)
	var goal := _cell_of(target)
	var g := {start: 0.0}
	var prev := {}
	var heap_f: Array[float] = [0.0]
	var heap_k: Array[int] = [start]
	var closed := {}
	var found := false
	var gx := goal % COLS
	var gy := goal / COLS
	while not heap_k.is_empty():
		# pop min
		var best := 0
		var last := heap_k.size() - 1
		for i in range(heap_k.size()):
			if heap_f[i] < heap_f[best]:
				best = i
		var cur: int = heap_k[best]
		heap_k[best] = heap_k[last]
		heap_f[best] = heap_f[last]
		heap_k.pop_back()
		heap_f.pop_back()
		if closed.has(cur):
			continue
		closed[cur] = true
		if cur == goal:
			found = true
			break
		var cx := cur % COLS
		var cy := cur / COLS
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, 1], [1, -1], [-1, -1]]:
			var nx: int = cx + int(d[0])
			var ny: int = cy + int(d[1])
			if nx < 0 or ny < 0 or nx >= COLS or ny >= ROWS:
				continue
			var nk := ny * COLS + nx
			if closed.has(nk):
				continue
			if nk != goal and not _passable_k(nk):
				continue
			var step := 1.0
			if int(d[0]) != 0 and int(d[1]) != 0:
				if not _passable_k(cy * COLS + nx) or not _passable_k(ny * COLS + cx):
					continue
				step = 1.4142
			var ng: float = float(g[cur]) + step
			if g.has(nk) and float(g[nk]) <= ng:
				continue
			g[nk] = ng
			prev[nk] = cur
			var dx := absf(float(nx - gx))
			var dy := absf(float(ny - gy))
			var h := (dx + dy) + (1.4142 - 2.0) * minf(dx, dy)
			heap_k.append(nk)
			heap_f.append(ng + h)
	var out: Array[Vector2] = []
	if not found:
		return out
	var c2 := goal
	while c2 != start:
		out.push_front(_center(c2))
		c2 = int(prev[c2])
	return out


func _path_len(p: Array[Vector2]) -> float:
	return float(p.size()) * CELL


func _pier() -> Spot:
	return sim.spot("pier")


func _decide(inp: Dictionary) -> void:
	act_cd = maxf(0.0, act_cd - DT)
	torch_cd = maxf(0.0, torch_cd - DT)
	# --- vault lock mini-game: steer the cursor onto the target tone
	if not sim.lock.is_empty():
		var ax := clampf((float(sim.lock.target) - float(sim.lock.pos)) * 10.0, -1.0, 1.0)
		inp.move = Vector2(ax, 0.0)
		return
	if sim.snared != null:
		if torch_cd <= 0.0:
			inp.torch = true
			torch_cd = 0.8
		return
	if sim.husk != null and torch_cd <= 0.0:
		inp.torch = true
		torch_cd = 0.8
	# --- docked: do business, then decide whether to leave
	if sim.docked:
		_harbor_business()
		depart_check -= DT
		if depart_check <= 0.0:
			depart_check = 1.0
			depart_ok = _may_depart()
		if depart_ok:
			inp.move = Vector2(0.0, 0.5)    # cast off
			path.clear()
			replan = 0.0
		return
	replan -= DT
	var target := _pick_target()
	if target == null:
		inp.move = Vector2.ZERO
		return
	var tpos := target.pos
	var dist := sim.pos.distance_to(tpos)
	var work_r := maxf(target.radius * 0.6, 14.0)
	if dist <= work_r:
		_work(inp, target)
		return
	# stuck detection: not moving although we want to -> ban the cell ahead for a while and replan
	stuck_t += DT
	if stuck_t >= 2.0:
		if sim.pos.distance_to(stuck_ref) < 6.0 and not path.is_empty():
			var ahead := sim.pos + (path[mini(2, path.size() - 1)] - sim.pos).normalized() * CELL * 1.5
			banned[_cell_of(ahead)] = sim.clock + 40.0
			replan = 0.0
			if diag:
				_say("stuck at %s, banning cell ahead" % str(sim.pos.round()))
		stuck_ref = sim.pos
		stuck_t = 0.0
	if replan <= 0.0:
		replan = 3.0
		path = _plan(tpos)
		if diag:
			_say("plan to %s: %d cells, pos %s" % [target.id, path.size(), str(sim.pos.round())])
	if path.is_empty():
		inp.move = Vector2.ZERO
		replan = 3.0
		return
	while path.size() > 1 and sim.pos.distance_to(path[0]) < CELL * 1.2:
		path.pop_front()
	var look: Vector2 = path[mini(3, path.size() - 1)]
	var dir := look - sim.pos
	if dir.length() > 1.0:
		inp.move = dir.normalized()
		# expert play: pick the vessel that can actually enter the next stretch (guided mode does this itself)
		var nxt: Vector2 = path[mini(1, path.size() - 1)]
		var ahead := sim.pos + (nxt - sim.pos).normalized() * CELL * 1.5
		if not sim.can_enter(sim.mode, ahead):
			if sim.can_enter(Rules.Mode.SKIFF, ahead) and sim.mode != Rules.Mode.SKIFF:
				inp.mode = Rules.Mode.SKIFF
			elif sim.can_enter(Rules.Mode.WALKER, ahead) and sim.mode != Rules.Mode.WALKER:
				inp.mode = Rules.Mode.WALKER


func _pick_target() -> Spot:
	var pier := _pier()
	# danger: wave about to reach us or hull low -> pier
	var eta := Rules.wave_eta(sim.cycle_len, sim.t, sim.pos.x)
	var home_t := sim.pos.distance_to(pier.pos) / 100.0
	if sim.siren_on and eta < home_t + 25.0:
		return pier
	if sim.hull < 35.0 or sim.cargo.lens > 0:
		return pier
	if int(sim.cargo.tablet) > 0 and stage == "tablet":
		stage = "decode"
	if int(sim.cargo.lens) > 0:
		stage = "deliver"
	match stage:
		"decode", "deliver":
			return pier
		"tablet":
			return _nearest_open("stele_")
		"lens":
			var l := sim.spot("lens_1")
			if l.jammed:
				return pier
			return l
	return pier


func _nearest_open(prefix: String) -> Spot:
	var best: Spot = null
	var bd := 1e9
	for s in sim.spots:
		if String(s.id).begins_with(prefix) and not s.done and sim.exposed(s.pos):
			var d := sim.pos.distance_to(s.pos)
			if d < bd:
				bd = d
				best = s
	return best


## Only leave the pier for a trip that fits into the time before the flood warning.
func _may_depart() -> bool:
	var target := _pick_target()
	if target == null or target.kind == Spot.Kind.PIER:
		return false
	if not sim.exposed(target.pos):
		return false
	var p := _plan(target.pos)
	if p.is_empty():
		return false
	var trip := _path_len(p) / 100.0
	var ft := Rules.flood_timing(sim.cycle_len)
	var warn_at := Rules.phase_start(sim.cycle_len, Rules.Phase.FLOOD) + float(ft.warn)
	var now := Rules.wrap_t(sim.cycle_len, sim.t)
	var left := warn_at - now
	if left < 0.0:
		return false
	return left > trip * 2.0 + 14.0


func _harbor_business() -> void:
	if sim.dock_spot == null or sim.dock_spot.kind != Spot.Kind.PIER:
		return
	if int(sim.cargo.tablet) > 0:
		sim.harbor_decode()
		_say("decoded tablets -> %d shards" % sim.shards)
	if int(sim.cargo.lens) > 0:
		_say(sim.harbor_deliver_lens())
	if sim.hull < 80.0 and sim.stash_scrap > 0:
		sim.harbor_repair()
	if stage == "decode" and sim.tablets_decoded > 0:
		stage = "lens"
	if int(sim.cargo.ore) > 0:
		sim.harbor_smelt()


func _work(inp: Dictionary, target: Spot) -> void:
	match target.kind:
		Spot.Kind.PIER:
			inp.act_pressed = true
		Spot.Kind.STELE, Spot.Kind.WRECK, Spot.Kind.SCRAP, Spot.Kind.ORE:
			if sim.mode != Rules.Mode.WALKER:
				inp.mode = Rules.Mode.WALKER
			inp.act_held = true
		Spot.Kind.VAULT, Spot.Kind.LENS:
			if sim.mode != Rules.Mode.WALKER:
				inp.mode = Rules.Mode.WALKER
			elif act_cd <= 0.0:
				inp.act_pressed = true
				act_cd = 0.6
