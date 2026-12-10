class_name Sim
extends RefCounted
## The whole game simulation, with no rendering and no scene-tree access. main.gd feeds it an input
## dictionary every frame and reads back `events` (toasts, sounds, menu requests). Tests drive it directly.

const CHART_CELL := 24.0
const CHART_COLS := 100
const CHART_ROWS := 70
const ASCENT_RATE := 6.0       # metres per second while blowing ballast
const LENS_TARGET := 1         # demo goal: first of seven lenses

var terrain: Terrain
var spots: Array[Spot] = []
var creatures: Array[Creature] = []
var hazards: Array[Dictionary] = []
var buoys: Array[Dictionary] = []
var strikes: Array[Dictionary] = []
var noises: Array[Dictionary] = []
var events: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

# ---- tide clock ----
var cycle_len := 300.0
var t := 0.0                    # position inside the cycle
var clock := 0.0                # total sim seconds
var cycle_no := 1
var phase := Rules.Phase.HIGH
var level_here := 0.0           # sea level at the vessel's x
var front := Rules.WORLD_W + 1.0
var wave_on := false
var siren_on := false
var time_scale := 1.0
var wind := Vector2.RIGHT
var demand := "ore"             # what the pier pays extra for this cycle

# ---- vessel ----
var pos := WorldGen.START_POS
var vel := Vector2.ZERO
var angle := 0.0
var mode := Rules.Mode.SKIFF
var mode_cd := 0.0
var hull := 100.0
var battery := 100.0
var oxygen := 100.0
var cargo := {"scrap": 0, "ore": 0, "tablet": 0, "lens": 0}
var docked := false
var dock_spot: Spot = null
var stun := 0.0
var snared: Creature = null
var husk: Creature = null
var ascending := 0.0
var silent := false
var waypoint := Vector2.ZERO
var has_waypoint := false
var walk_phase := 0.0
var block_t := 0.0
var freq_idx := 1
var ping_cd := 0.0
var ping_pos := Vector2.ZERO
var ping_t := 99.0
var ping_radius := 0.0
var ping_freq := 1
var torch_cd := 0.0
var torch_t := 99.0
var buoy_stock := 3
var focus_spot: Spot = null
var focus_text := ""
var work_progress := 0.0
var lock: Dictionary = {}
var strike_cd := 6.0
var toast_cd := {}              # throttle for repeated toasts

# ---- progression ----
var assist := true
var stash_scrap := 0
var shards := 0
var tablets_found := 0
var tablets_decoded := 0
var lens_delivered := 0
var tiers := {"hull": 1, "legs": 1, "sonar": 1, "winch": 1}
var walk_time := 0.0
var vault_cracks := 0
var ping_count := 0
var rescues := 0
var won := false
var flags := {}                 # one-shot hints / objective ticks
var chart := PackedByteArray()

var _spot_index := {}
var _prev_wave_on := false
var last_surge_clock := -999.0


# ================================================================================================
#  setup
# ================================================================================================

static func empty_input() -> Dictionary:
	return {
		"move": Vector2.ZERO, "mode": -1, "ping": false, "freq": false,
		"act_held": false, "act_pressed": false, "buoy": false, "buoy_to": Vector2.ZERO,
		"torch": false, "silent": false, "surface": false, "cancel": false,
	}


func setup(p_cycle: float = 300.0, p_assist: bool = true, p_seed: int = WorldGen.SEED) -> void:
	cycle_len = p_cycle
	assist = p_assist
	var w: Dictionary = WorldGen.build(p_seed)
	terrain = w.terrain
	spots = []
	for s in w.spots:
		spots.append(s)
	creatures = []
	for c in w.creatures:
		creatures.append(c)
	hazards = []
	for hz in w.hazards:
		hazards.append(hz)
	_spot_index = {}
	for s in spots:
		_spot_index[s.id] = s
	rng.seed = p_seed + 99
	chart = PackedByteArray()
	chart.resize(CHART_COLS * CHART_ROWS)
	chart.fill(0)
	t = 0.0
	clock = 0.0
	cycle_no = 1
	phase = Rules.Phase.HIGH
	pos = WorldGen.START_POS
	angle = 0.0
	_refresh_level()
	_pick_demand()
	toast("Welcome aboard, Archivist. Ping the water with [SPACE].", "hint")


func spot(id: String) -> Spot:
	return _spot_index.get(id) as Spot


# ================================================================================================
#  small helpers
# ================================================================================================

func toast(text: String, kind: String = "info") -> void:
	events.append({"type": "toast", "text": text, "kind": kind})


func toast_once(key: String, text: String, kind: String = "hint", cooldown: float = 20.0) -> void:
	var last: float = toast_cd.get(key, -999.0)
	if clock - last >= cooldown:
		toast_cd[key] = clock
		toast(text, kind)


func sfx(name: String) -> void:
	events.append({"type": "sfx", "name": name})


func noise(p: Vector2, loud: float, ttl: float = 0.12) -> void:
	noises.append({"pos": p, "loud": loud, "ttl": ttl})


func _pick_demand() -> void:
	demand = "ore" if rng.randf() < 0.5 else "tablet"


func depth_at(p: Vector2) -> float:
	return Rules.level_at(cycle_len, t, p.x) - terrain.height_at(p)


func depth_here() -> float:
	return depth_at(pos)


func tier(key: String) -> int:
	return int(tiers[key])


func walk_speed() -> float:
	return float(Rules.tier_val(Rules.WALK_SPEED, tier("legs")))


func slope_limit() -> float:
	return float(Rules.tier_val(Rules.SLOPE_LIMIT, tier("legs")))


func sonar_range() -> float:
	return float(Rules.tier_val(Rules.SONAR_RANGE, tier("sonar")))


func cargo_cap() -> int:
	return int(Rules.tier_val(Rules.CARGO_CAP, tier("winch")))


func pressure_rating() -> float:
	return float(Rules.tier_val(Rules.PRESSURE_RATING, tier("hull")))


func cargo_weight() -> int:
	return Rules.cargo_weight(cargo)


func rank() -> int:
	return Rules.rank_for(tablets_decoded)


func phase_name() -> String:
	return Rules.PHASE_NAMES[phase]


func exposed(p: Vector2) -> bool:
	return depth_at(p) <= Rules.EXPOSED_DEPTH


func in_safe_zone() -> bool:
	if docked:
		return true
	for s in spots:
		if s.kind == Spot.Kind.PIER or (s.kind == Spot.Kind.RELAY and s.restored):
			if pos.distance_to(s.pos) < s.radius * 0.8:
				return true
	return false


func chart_pct() -> float:
	var n := 0
	for b in chart:
		if b > 0:
			n += 1
	return float(n) / float(chart.size())


func _in_hole(p: Vector2) -> bool:
	for hz in hazards:
		if hz.kind == "silt" and hz.hole and p.distance_to(hz.pos) < float(hz.r) * 0.8:
			return true
	return false


## How wrong is it for a given mode to be at p? 0 means allowed.
func violation(m: int, p: Vector2) -> float:
	if p.x < 20.0 or p.y < 20.0 or p.x > Rules.WORLD_W - 20.0 or p.y > Rules.WORLD_H - 20.0:
		return 10.0
	var d := depth_at(p)
	var g := terrain.gradient_at(p).length()
	match m:
		Rules.Mode.SKIFF:
			return maxf(0.0, Rules.MIN_SKIFF_DEPTH - d)
		Rules.Mode.WALKER:
			var v := maxf(0.0, d - Rules.MAX_WALK_DEPTH) + maxf(0.0, g - slope_limit()) * 30.0
			if _in_hole(p):
				v += 5.0
			return v
		_:
			var v2 := maxf(0.0, g - slope_limit() * 1.15) * 30.0
			if _in_hole(p):
				v2 += 5.0
			return v2


func can_enter(m: int, p: Vector2) -> bool:
	return violation(m, p) <= 0.0


# ================================================================================================
#  main step
# ================================================================================================

func step(dt: float, inp: Dictionary) -> void:
	if dt <= 0.0:
		return
	_update_clock(dt)
	_update_weather(dt)
	_update_vessel(dt, inp)
	_update_actions(dt, inp)
	_update_lock(dt, inp)
	_update_creatures(dt)
	_update_hazards(dt)
	_update_buoys(dt)
	_update_noises(dt)
	_update_focus()
	_check_state(dt)


# ---- clock ------------------------------------------------------------------------------------

func _refresh_level() -> void:
	level_here = Rules.level_at(cycle_len, t, pos.x)
	front = Rules.front_x(cycle_len, t)
	wave_on = Rules.wave_active(cycle_len, t)
	siren_on = Rules.siren_active(cycle_len, t)


func _update_clock(dt: float) -> void:
	var prev := phase
	clock += dt
	t += dt * time_scale
	if t >= cycle_len:
		t = fposmod(t, cycle_len)
	phase = Rules.phase_at(cycle_len, t)
	_refresh_level()
	wind = Vector2.from_angle(clock * 0.02 + 0.6)
	if phase != prev:
		_on_phase_change(prev, phase)
	if wave_on and not _prev_wave_on:
		toast("THE WAVE IS COMING - it sweeps in from the east!", "danger")
		sfx("wave")
	_prev_wave_on = wave_on


func _on_phase_change(_prev: int, now: int) -> void:
	events.append({"type": "phase", "phase": now})
	match now:
		Rules.Phase.HIGH:
			cycle_no += 1
			_pick_demand()
			for s in spots:
				s.jammed = false
				if (s.kind == Spot.Kind.SCRAP or s.kind == Spot.Kind.ORE) and s.done and rng.randf() < 0.7:
					s.done = false
					s.loot = {"scrap": 3} if s.kind == Spot.Kind.SCRAP else {"ore": 2}
					s.progress = 0.0
			toast("High tide. Pier demand this cycle: %s pays double." % ("raw ore" if demand == "ore" else "tablets"), "info")
		Rules.Phase.EBB:
			toast("Ebb tide: the water is draining.", "info")
		Rules.Phase.SLACK:
			toast("SLACK WATER - the deepest trenches are open!", "good")
		Rules.Phase.FLOOD:
			toast("FLOOD TIDE - sirens! Get to an anchorage or seal the hull [3].", "danger")
			sfx("siren")


# ---- weather -----------------------------------------------------------------------------------

func _update_weather(dt: float) -> void:
	var squall := phase == Rules.Phase.HIGH or (phase == Rules.Phase.EBB and Rules.phase_progress(cycle_len, t) < 0.1)
	if squall and not docked:
		strike_cd -= dt
		if strike_cd <= 0.0:
			strike_cd = rng.randf_range(7.0, 12.0)
			var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10.0, 220.0)
			strikes.append({"pos": pos + off, "t": 0.0, "hit": false})
	var keep: Array[Dictionary] = []
	for st in strikes:
		st.t = float(st.t) + dt
		if not st.hit and float(st.t) >= 0.9:
			st.hit = true
			noise(st.pos, 0.6, 0.5)
			sfx("thunder")
			if not docked and mode == Rules.Mode.SKIFF and (st.pos as Vector2).distance_to(pos) < 48.0:
				battery = maxf(0.0, battery - 25.0)
				stun = maxf(stun, 1.0)
				toast("Lightning strike! Battery shorted.", "danger")
		if float(st.t) < 1.4:
			keep.append(st)
	strikes = keep


# ---- vessel -----------------------------------------------------------------------------------

func _try_mode(m: int, auto: bool) -> bool:
	if m == mode:
		return true
	if snared != null:
		if not auto:
			toast("Legs are snared! Burn the anemone free [T].", "warn")
		return false
	if docked:
		return false
	var d := depth_at(pos)
	if m == Rules.Mode.SKIFF and d < Rules.MIN_SKIFF_DEPTH:
		if not auto:
			toast("Not enough water for the skiff.", "warn")
		return false
	if m == Rules.Mode.WALKER and d > Rules.MAX_WALK_DEPTH:
		if not auto:
			toast("Too deep for legs. Use the skiff or seal the pod.", "warn")
		return false
	if m == Rules.Mode.WALKER and violation(Rules.Mode.WALKER, pos) > 0.4:
		if not auto:
			toast("Too steep for the legs here.", "warn")
		return false
	if mode == Rules.Mode.POD:
		ascending = 0.0
	mode = m
	mode_cd = 0.5
	block_t = 0.0
	sfx("mode")
	if auto:
		match m:
			Rules.Mode.SKIFF:
				toast("Afloat: skiff mode.", "hint")
			Rules.Mode.WALKER:
				toast("Aground: hydraulic legs deployed.", "hint")
			_:
				toast("Hull sealed: submersible pod.", "hint")
	return true


func _auto_assist(_dt: float) -> void:
	if not assist or docked or snared != null:
		return
	var d := depth_at(pos)
	if mode == Rules.Mode.SKIFF and d < 0.45:
		_try_mode(Rules.Mode.WALKER, true)
	elif mode == Rules.Mode.WALKER:
		# wave about to hit? seal the hull
		if wave_on and oxygen > 8.0 and not in_safe_zone():
			var dist := front - pos.x
			if dist < 150.0 and dist > -Rules.RAMP * 1.6:
				_try_mode(Rules.Mode.POD, true)
		elif d > Rules.MAX_WALK_DEPTH + 0.3:
			_try_mode(Rules.Mode.SKIFF if d >= Rules.MIN_SKIFF_DEPTH else Rules.Mode.POD, true)
	elif mode == Rules.Mode.POD and ascending <= 0.0:
		var after_surge := clock - last_surge_clock < 40.0 and (not wave_on or pos.x > front + Rules.RAMP)
		if d > 2.5 and after_surge:
			_start_ascent()
		elif d > 1.0 and oxygen < 25.0:
			_start_ascent()


func _start_ascent() -> void:
	if mode != Rules.Mode.POD or ascending > 0.0:
		return
	var d := depth_at(pos)
	if d < Rules.MIN_SKIFF_DEPTH:
		return
	ascending = maxf(1.0, d / ASCENT_RATE)
	toast("Blowing ballast - surfacing.", "hint")
	sfx("mode")


func _speed_for_mode(want: Vector2) -> float:
	var sp := 0.0
	match mode:
		Rules.Mode.SKIFF:
			sp = Rules.SKIFF_SPEED * (1.0 + 0.15 * wind.dot(want.normalized() if want.length() > 0.01 else Vector2.ZERO))
		Rules.Mode.WALKER:
			sp = walk_speed()
			var g := terrain.gradient_at(pos).length()
			sp *= 1.0 - 0.45 * clampf(g / slope_limit(), 0.0, 1.0)
			if terrain.height_at(pos) < -20.0 and not _perk_steady():
				sp *= 0.88
		_:
			sp = Rules.POD_SPEED
	var ratio := float(cargo_weight()) / float(cargo_cap())
	sp *= 1.0 - 0.2 * clampf((ratio - 0.7) / 0.3, 0.0, 1.0)
	if silent:
		sp *= Rules.SILENT_FACTOR
	if husk != null:
		sp *= 0.75
	if battery <= 0.0:
		sp *= 0.35
	return sp


func _perk_steady() -> bool:
	return walk_time >= 90.0


func _perk_keen_ear() -> bool:
	return vault_cracks >= 1


func _update_vessel(dt: float, inp: Dictionary) -> void:
	stun = maxf(0.0, stun - dt)
	mode_cd = maxf(0.0, mode_cd - dt)
	ping_t += dt
	ping_cd = maxf(0.0, ping_cd - dt)
	torch_cd = maxf(0.0, torch_cd - dt)
	torch_t += dt
	silent = bool(inp.get("silent", false))
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	if move.length() > 1.0:
		move = move.normalized()

	# --- docked: parked, regenerating
	if docked:
		vel = Vector2.ZERO
		battery = minf(100.0, battery + 30.0 * dt)
		oxygen = minf(100.0, oxygen + 40.0 * dt)
		if dock_spot != null and dock_spot.kind == Spot.Kind.RELAY:
			hull = minf(100.0, hull + 4.0 * dt)
		if move.length() > 0.35 and not bool(inp.get("menu_open", false)):
			docked = false
			dock_spot = null
		return

	var want_mode := int(inp.get("mode", -1))
	if want_mode >= 0 and want_mode <= 2 and lock.is_empty():
		_try_mode(want_mode, false)
	_auto_assist(dt)

	if bool(inp.get("surface", false)) and mode == Rules.Mode.POD:
		_start_ascent()

	# --- waypoint steering
	var want := move
	if want.length() > 0.12:
		has_waypoint = false
	elif has_waypoint:
		var to := waypoint - pos
		if to.length() < 14.0:
			has_waypoint = false
			want = Vector2.ZERO
		else:
			want = to.normalized() * clampf(to.length() / 60.0, 0.35, 1.0)
	else:
		want = Vector2.ZERO

	var can_move := stun <= 0.0 and snared == null and lock.is_empty()
	var spd := _speed_for_mode(want)
	if mode_cd > 0.0:
		spd *= 0.2
	var desired := want * spd if can_move else Vector2.ZERO
	var accel := 560.0 if mode == Rules.Mode.SKIFF else 900.0
	vel = vel.move_toward(desired, accel * dt)

	# --- surge current
	var cur := Vector2.ZERO
	if not in_safe_zone():
		cur = Rules.current_at(cycle_len, t, pos.x)
		if wave_on and pos.x >= front:
			last_surge_clock = clock
	var cur_mult := 0.5 if mode == Rules.Mode.SKIFF else (0.7 if mode == Rules.Mode.POD else 1.0)
	var delta := (vel + cur * cur_mult) * dt
	var moved := _move_vessel(delta)
	if want.length() > 0.1 and moved < delta.length() * 0.3 and delta.length() > 0.01 and cur.length() < 1.0:
		block_t += dt
	else:
		block_t = 0.0
	# blocked against an edge: let assist swap to the mode that can cross it
	if assist and block_t > 0.3 and snared == null:
		var ahead := pos + want.normalized() * 30.0
		if mode == Rules.Mode.WALKER and can_enter(Rules.Mode.SKIFF, ahead):
			_try_mode(Rules.Mode.SKIFF, true)
		elif mode == Rules.Mode.SKIFF and can_enter(Rules.Mode.WALKER, ahead):
			_try_mode(Rules.Mode.WALKER, true)
		block_t = 0.0

	var speed := vel.length()
	if speed > 8.0:
		angle = lerp_angle(angle, vel.angle(), clampf(dt * 8.0, 0.0, 1.0))
		walk_phase += speed * dt * 0.07
		if mode == Rules.Mode.WALKER:
			walk_time += dt
	# --- noise made by moving
	if not silent and speed > 8.0:
		var base := 0.22 if mode == Rules.Mode.SKIFF else (0.15 if mode == Rules.Mode.WALKER else 0.07)
		noise(pos, base * clampf(speed / 150.0, 0.3, 1.4), 0.12)

	_vessel_resources(dt, speed)
	_vessel_hazards(dt)


func _move_vessel(delta: Vector2) -> float:
	var start := pos
	var cur_v := violation(mode, pos)
	var tries: Array[Vector2] = [delta, Vector2(delta.x, 0.0), Vector2(0.0, delta.y)]
	for d in tries:
		if d.length() < 0.0001:
			continue
		var np := pos + d
		var nv := violation(mode, np)
		if nv <= 0.0 or nv < cur_v - 0.0001:
			pos = np
			break
	if pos == start:
		vel *= 0.5
	return pos.distance_to(start)


func _vessel_resources(dt: float, speed: float) -> void:
	var d := depth_at(pos)
	# battery
	var drain := 0.0
	if speed > 8.0:
		drain = 0.35 if mode == Rules.Mode.SKIFF else (0.6 if mode == Rules.Mode.WALKER else 0.25)
		drain *= clampf(speed / 150.0, 0.3, 1.4)
	if husk != null:
		drain += 3.0
	if drain > 0.0:
		battery = maxf(0.0, battery - drain * dt)
	elif battery < 100.0:
		battery = minf(100.0, battery + 0.5 * dt)
	if battery <= 0.0:
		toast_once("batt", "Battery dead - cranking by hand. Wait for it to trickle back.", "warn", 30.0)
	# oxygen (only used up when sealed beneath the surface)
	if mode == Rules.Mode.POD and d > 1.0:
		oxygen = maxf(0.0, oxygen - 2.2 * dt)
		if oxygen < 30.0:
			toast_once("o2", "OXYGEN LOW - blow ballast [X]!", "danger", 8.0)
		if oxygen <= 0.0:
			hull -= 10.0 * dt
			_start_ascent()
	else:
		oxygen = minf(100.0, oxygen + 12.0 * dt)
	# pod ascent + pressure
	if mode == Rules.Mode.POD:
		if d > 1.0:
			var stress := Rules.pod_stress(d, pressure_rating())
			if stress > 0.0:
				hull -= stress * dt
				toast_once("press", "Hull groaning - pressure beyond rating!", "danger", 6.0)
		if ascending > 0.0:
			ascending -= dt
			if ascending <= 0.0:
				ascending = 0.0
				if depth_at(pos) >= Rules.MIN_SKIFF_DEPTH:
					mode = Rules.Mode.SKIFF
					mode_cd = 0.4
					toast("Surfaced.", "good")
				else:
					mode = Rules.Mode.WALKER
	# swept off legs by the wave
	if mode == Rules.Mode.WALKER and d > Rules.MAX_WALK_DEPTH + 0.3 and not in_safe_zone():
		hull -= 14.0 * dt
		toast_once("swept", "SWEPT AWAY - seal the hull [3] or take the skiff [1]!", "danger", 4.0)
	# manual mode: skiff left high and dry
	if mode == Rules.Mode.SKIFF and d < 0.2 and not assist:
		toast_once("dry", "Aground! Deploy legs [2].", "warn", 8.0)
	if hull <= 0.0:
		_emergency_float()


func _vessel_hazards(dt: float) -> void:
	if docked:
		return
	for hz in hazards:
		var dist := pos.distance_to(hz.pos)
		if hz.kind == "brine":
			if dist < float(hz.r) and exposed(hz.pos) and mode != Rules.Mode.SKIFF:
				hull -= 6.0 * dt
				toast_once("brine", "Corrosive brine! Back out of the pool.", "danger", 3.0)
		elif hz.kind == "silt":
			if hz.hole:
				continue
			if dist < float(hz.r) and exposed(hz.pos) and mode != Rules.Mode.SKIFF:
				hz.timer = float(hz.timer) + dt
				var limit := 2.4 if hz.revealed else 1.0
				if float(hz.timer) > limit:
					hz.hole = true
					hz.timer = 0.0
					hull -= 12.0
					stun = maxf(stun, 1.2)
					noise(hz.pos, 0.5, 0.6)
					sfx("crash")
					toast("The silt shelf collapsed!", "danger")
				elif float(hz.timer) > 0.4:
					toast_once("silt", "The floor is crumbling - move!", "warn", 3.0)
			else:
				hz.timer = maxf(0.0, float(hz.timer) - dt * 2.0)


func _emergency_float() -> void:
	rescues += 1
	var frac := 0.5 if assist else 1.0
	for k in cargo.keys():
		var lost := int(ceil(float(cargo[k]) * frac))
		if k == "lens" and int(cargo[k]) > 0:
			var lv := spot("lens_1")
			if lv != null:
				lv.done = false
				lv.loot = {"lens": 1}
			cargo[k] = 0
			continue
		cargo[k] = maxi(0, int(cargo[k]) - lost)
	hull = 45.0
	battery = maxf(battery, 60.0)
	oxygen = 100.0
	mode = Rules.Mode.SKIFF
	ascending = 0.0
	snared = null
	if husk != null:
		husk.state = Creature.State.STUNNED
		husk.timer = 5.0
		husk = null
	lock.clear()
	var pier := spot("pier")
	pos = pier.pos + Vector2(40.0, 30.0)
	vel = Vector2.ZERO
	docked = false
	has_waypoint = false
	toast("EMERGENCY FLOAT! Hauled back to Sanctuary Pier. Some cargo was lost.", "danger")
	sfx("crash")
	events.append({"type": "respawn"})


# ---- actions ------------------------------------------------------------------------------------

func _update_actions(dt: float, inp: Dictionary) -> void:
	if bool(inp.get("freq", false)):
		freq_idx = (freq_idx + 1) % 3
		toast("Sonar: %s %d Hz - reveals %s" % [Rules.FREQ_NAMES[freq_idx], int(Rules.FREQ_HZ[freq_idx]), Rules.FREQ_REVEALS[freq_idx]], "hint")
	if bool(inp.get("ping", false)) and lock.is_empty() and not docked:
		_do_ping()
	if bool(inp.get("buoy", false)) and not docked:
		_throw_buoy(inp.get("buoy_to", pos))
	if bool(inp.get("torch", false)) and not docked:
		_use_torch()

	# excavation (hold)
	var act_held := bool(inp.get("act_held", false))
	var s := focus_spot
	var working := false
	if act_held and s != null and lock.is_empty() and not docked and stun <= 0.0:
		if s.kind in [Spot.Kind.SCRAP, Spot.Kind.ORE, Spot.Kind.WRECK, Spot.Kind.STELE]:
			if mode != Rules.Mode.WALKER:
				toast_once("legs", "Deploy legs [2] to salvage.", "hint", 6.0)
			elif silent:
				toast_once("silent_work", "Silent running: no power tools.", "hint", 6.0)
			elif _free_capacity() <= 0:
				toast_once("full", "Cargo hold full. Return to the pier.", "warn", 6.0)
			else:
				working = true
				s.progress += dt / s.work_time
				noise(pos, 0.3, 0.12)
				if s.progress >= 1.0:
					s.progress = 0.0
					_collect(s)
	for sp in spots:
		if sp != s or not working:
			sp.progress = maxf(0.0, sp.progress - dt * 1.5)
	work_progress = s.progress if (s != null and working) else 0.0

	if bool(inp.get("act_pressed", false)) and s != null and lock.is_empty():
		_interact(s)


func _free_capacity() -> int:
	return cargo_cap() - cargo_weight()


func _do_ping() -> void:
	if silent:
		toast_once("silent_ping", "Silent running: sonar is off.", "hint", 6.0)
		return
	if ping_cd > 0.0:
		return
	var cost: float = Rules.FREQ_COST[freq_idx]
	if battery < cost:
		toast_once("batt_ping", "Not enough battery to ping.", "warn", 6.0)
		return
	battery -= cost
	ping_cd = 0.7
	ping_pos = pos
	ping_t = 0.0
	ping_freq = freq_idx
	ping_radius = sonar_range() * float(Rules.FREQ_RANGE[freq_idx])
	ping_count += 1
	noise(pos, float(Rules.FREQ_LOUD[freq_idx]), 1.4)
	sfx("ping")
	var found := 0
	for s in spots:
		if pos.distance_to(s.pos) > ping_radius or s.revealed:
			continue
		var hit := false
		match s.kind:
			Spot.Kind.WRECK, Spot.Kind.VAULT, Spot.Kind.LENS, Spot.Kind.STELE:
				hit = true
			Spot.Kind.SCRAP, Spot.Kind.ORE:
				hit = freq_idx == 1
		if hit:
			s.revealed = true
			found += 1
	for hz in hazards:
		if hz.kind == "silt" and freq_idx == 0 and not hz.revealed and pos.distance_to(hz.pos) < ping_radius:
			hz.revealed = true
			found += 1
	if freq_idx == 2:
		for c in creatures:
			if pos.distance_to(c.pos) < ping_radius:
				c.seen_until = clock + 25.0
				found += 1
	# a ping shakes off barnacle husks
	if husk != null:
		_detach_husk("The ping shook the Barnacle Husk loose!")
	_chart_reveal(pos, ping_radius * 0.95)
	if found > 0:
		toast("Ping returned %d contact%s." % [found, "" if found == 1 else "s"], "info")
		flags["pinged_something"] = true
	else:
		toast_once("ping_empty", "Nothing new in range on %s." % Rules.FREQ_NAMES[freq_idx], "hint", 10.0)


func _chart_reveal(p: Vector2, r: float) -> void:
	var cx0 := maxi(0, int((p.x - r) / CHART_CELL))
	var cx1 := mini(CHART_COLS - 1, int((p.x + r) / CHART_CELL))
	var cy0 := maxi(0, int((p.y - r) / CHART_CELL))
	var cy1 := mini(CHART_ROWS - 1, int((p.y + r) / CHART_CELL))
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var cp := Vector2((float(cx) + 0.5) * CHART_CELL, (float(cy) + 0.5) * CHART_CELL)
			if cp.distance_to(p) <= r:
				chart[cy * CHART_COLS + cx] = 255


func _throw_buoy(to: Vector2) -> void:
	if buoy_stock <= 0:
		toast_once("nobuoy", "No decoy buoys left. Buy more at the pier.", "warn", 8.0)
		return
	var dir := to - pos
	if dir.length() > 320.0:
		dir = dir.normalized() * 320.0
	buoys.append({"pos": pos + dir, "ttl": 9.0, "t": 0.0})
	buoy_stock -= 1
	sfx("buoy")
	toast("Decoy buoy away - it blares fake engine noise.", "hint")


func _use_torch() -> void:
	if torch_cd > 0.0:
		return
	if battery < 8.0:
		toast_once("torch_batt", "Torch needs 8% battery.", "warn", 6.0)
		return
	battery -= 8.0
	torch_cd = 0.6
	torch_t = 0.0
	sfx("torch")
	if snared != null:
		snared.burn += 0.55
		if snared.burn >= 1.0:
			snared.disabled_until = clock + 45.0
			snared.burn = 0.0
			snared = null
			toast("Anemone burned away - legs free!", "good")
		else:
			toast("The anemone is smoking... again!", "hint")
	elif husk != null:
		_detach_husk("Torch scorched the Barnacle Husk off.")


func _detach_husk(msg: String) -> void:
	if husk == null:
		return
	husk.state = Creature.State.STUNNED
	husk.timer = 6.0
	husk = null
	toast(msg, "good")


func _collect(s: Spot) -> void:
	var order := ["lens", "tablet", "ore", "scrap"]
	var taken: Dictionary = {}
	var left_over := false
	for item in order:
		var n := int(s.loot.get(item, 0))
		if n <= 0:
			continue
		var w := int(Rules.ITEM_WEIGHT[item])
		var fit := mini(n, _free_capacity() / w)
		if fit > 0:
			cargo[item] = int(cargo[item]) + fit
			taken[item] = fit
			s.loot[item] = n - fit
		if fit < n:
			left_over = true
	var total := 0
	for k in taken.keys():
		total += int(taken[k])
	if total == 0:
		toast("Cargo hold full!", "warn")
		return
	if not left_over:
		s.done = true
	var parts: Array[String] = []
	for k in taken.keys():
		parts.append("%d %s" % [int(taken[k]), Rules.ITEM_NAME[k]])
	toast("Recovered: %s%s" % [", ".join(parts), "  (cargo full - some left behind)" if left_over else ""], "good")
	sfx("pickup")
	if taken.has("tablet"):
		tablets_found += int(taken["tablet"])
		flags["found_tablet"] = true
	if taken.has("lens"):
		flags["got_lens"] = true
		toast("THE ASTROLABE LENS! Get it back to Sanctuary Pier before the flood.", "good")
	s.revealed = true


func _interact(s: Spot) -> void:
	match s.kind:
		Spot.Kind.PIER:
			_dock(s)
		Spot.Kind.RELAY:
			if s.restored:
				_dock(s)
			elif int(cargo["scrap"]) >= 8:
				cargo["scrap"] = int(cargo["scrap"]) - 8
				s.restored = true
				flags["relay_restored"] = true
				toast("Lighthouse relay restored! A new safe anchorage is online.", "good")
				sfx("pickup")
			else:
				toast("Restoring the relay needs 8 Scrap Alloy in the hold.", "warn")
		Spot.Kind.VAULT, Spot.Kind.LENS:
			if mode != Rules.Mode.WALKER:
				toast("Deploy legs [2] to use the Harmonic Cutter.", "hint")
			elif s.done:
				pass
			elif s.jammed:
				toast("Vault is jammed shut until the next high tide.", "warn")
			elif silent:
				toast("Silent running: the cutter is off.", "hint")
			else:
				lock = {"spot": s, "target": rng.randf_range(0.18, 0.82), "pos": 0.5, "prog": 0.0, "alarm": 0.0, "err": 0.5}
				toast("Harmonic Cutter: tune [A/D] to the resonance and hold it.", "hint")
				sfx("cutter")


func _dock(s: Spot) -> void:
	docked = true
	dock_spot = s
	vel = Vector2.ZERO
	has_waypoint = false
	if husk != null:
		_detach_husk("The husk fell off as you docked.")
	if s.kind == Spot.Kind.PIER:
		if int(cargo["scrap"]) > 0:
			stash_scrap += int(cargo["scrap"])
			toast("Deposited %d Scrap Alloy." % int(cargo["scrap"]), "good")
			cargo["scrap"] = 0
		battery = 100.0
		oxygen = 100.0
		events.append({"type": "dock_menu"})
	else:
		toast("Anchored at the relay: safe from the flood, hull repairing.", "good")
	sfx("dock")


# ---- vault lock mini-game ---------------------------------------------------------------------------

func _update_lock(dt: float, inp: Dictionary) -> void:
	if lock.is_empty():
		return
	var s: Spot = lock.spot
	if bool(inp.get("cancel", false)) or pos.distance_to(s.pos) > s.radius + 30.0 or hull <= 0.0:
		lock.clear()
		return
	var ax := float((inp.get("move", Vector2.ZERO) as Vector2).x)
	lock.pos = clampf(float(lock.pos) + ax * 0.5 * dt, 0.0, 1.0)
	var err := absf(float(lock.pos) - float(lock.target))
	lock.err = err
	var width := 0.065 + (0.035 if _perk_keen_ear() else 0.0)
	if err <= width:
		lock.prog = float(lock.prog) + dt / 2.0
	else:
		lock.prog = maxf(0.0, float(lock.prog) - dt * 0.3)
	if err > 0.22:
		lock.alarm = float(lock.alarm) + dt * 0.22
	else:
		lock.alarm = maxf(0.0, float(lock.alarm) - dt * 0.15)
	noise(pos, 0.45 + 0.35 * float(lock.alarm), 0.12)
	battery = maxf(0.0, battery - 1.5 * dt)
	if float(lock.prog) >= 1.0:
		lock.clear()
		vault_cracks += 1
		s.progress = 0.0
		_collect(s)
		toast("Vault open - the acoustic lock gave way.", "good")
		if vault_cracks == 1:
			toast("Perk unlocked: Keen Ear (wider sweet spot).", "good")
	elif float(lock.alarm) >= 1.0:
		lock.clear()
		s.jammed = true
		hull -= 8.0
		stun = maxf(stun, 0.8)
		noise(pos, 1.0, 1.5)
		sfx("crash")
		toast("ALARM! The vault jammed and the whole sector heard it.", "danger")


# ---- creatures --------------------------------------------------------------------------------------

func _hear(c: Creature) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0.0
	for n in noises:
		var reach := float(n.loud) * Rules.HEAR_RADIUS
		var dist := c.pos.distance_to(n.pos)
		if dist < reach:
			var score := reach - dist
			if score > best_score:
				best_score = score
				best = n
	return best


func _step_toward(c: Creature, target: Vector2, speed: float, dt: float) -> void:
	var to := target - c.pos
	var dist := to.length()
	if dist < 1.0:
		return
	var step := minf(dist, speed * dt)
	c.pos += to / dist * step
	c.heading = lerp_angle(c.heading, to.angle(), clampf(dt * 6.0, 0.0, 1.0))


func _update_creatures(dt: float) -> void:
	for c in creatures:
		c.phase += dt
		match c.kind:
			Creature.Kind.HUSK:
				_ai_husk(c, dt)
			Creature.Kind.EEL:
				_ai_eel(c, dt)
			Creature.Kind.ANEMONE:
				_ai_anemone(c, dt)


func _ai_husk(c: Creature, dt: float) -> void:
	var dry := exposed(c.pos)
	if c.state == Creature.State.ATTACHED:
		c.pos = pos + Vector2(10.0, -8.0).rotated(angle)
		return
	if not dry:
		return
	var dist := pos.distance_to(c.pos)
	match c.state:
		Creature.State.IDLE, Creature.State.WANDER:
			c.timer -= dt
			if c.timer <= 0.0:
				c.timer = rng.randf_range(2.0, 4.5)
				c.target = c.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, c.roam)
				c.state = Creature.State.WANDER
			if c.state == Creature.State.WANDER:
				_step_toward(c, c.target, 24.0, dt)
			if dist < 95.0 and not docked and mode != Rules.Mode.POD and exposed(pos) and not in_safe_zone():
				c.state = Creature.State.HUNT
		Creature.State.HUNT:
			_step_toward(c, pos, 48.0, dt)
			if dist < 24.0 and mode != Rules.Mode.POD and not docked:
				c.state = Creature.State.ATTACHED
				husk = c
				toast("A Barnacle Husk latched on! PING or TORCH to shake it off.", "danger")
			elif dist > 230.0 or docked or mode == Rules.Mode.POD:
				c.state = Creature.State.IDLE
				c.timer = 1.0
		Creature.State.STUNNED:
			c.timer -= dt
			_step_toward(c, c.home, 20.0, dt)
			if c.timer <= 0.0:
				c.state = Creature.State.IDLE
				c.timer = 2.0


func _ai_eel(c: Creature, dt: float) -> void:
	var dist := pos.distance_to(c.pos)
	match c.state:
		Creature.State.IDLE, Creature.State.WANDER:
			var n := _hear(c)
			if dist < 38.0 and not docked and not silent:
				n = {"pos": pos, "loud": 1.0}
			if not n.is_empty():
				c.state = Creature.State.HUNT
				c.target = n.pos
				c.timer = 4.0
				if dist < 460.0:
					toast_once("eel", "ECHO EEL hunting by sound - cut engines and go silent [SHIFT]!", "danger", 18.0)
					sfx("growl")
				return
			c.timer -= dt
			if c.timer <= 0.0:
				c.timer = rng.randf_range(2.5, 5.0)
				c.target = c.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, c.roam)
				c.state = Creature.State.WANDER
			_step_toward(c, c.target, 50.0, dt)
		Creature.State.HUNT:
			var n2 := _hear(c)
			if not n2.is_empty():
				c.target = n2.pos
				c.timer = 3.5
			var spd := 175.0 if not exposed(c.pos) else 125.0
			_step_toward(c, c.target, spd, dt)
			if dist < 34.0 and not docked and mode != Rules.Mode.POD or (dist < 28.0 and mode == Rules.Mode.POD):
				var dmg := 18.0 if mode != Rules.Mode.POD else 9.0
				hull -= dmg
				stun = maxf(stun, 0.7)
				vel += (pos - c.pos).normalized() * 220.0
				c.state = Creature.State.COOLDOWN
				c.timer = 2.5
				toast("The Echo Eel struck!", "danger")
				sfx("crash")
			else:
				c.timer -= dt
				if c.timer <= 0.0:
					c.state = Creature.State.WANDER
					c.timer = 1.0
		Creature.State.COOLDOWN:
			c.timer -= dt
			_step_toward(c, c.home, 60.0, dt)
			if c.timer <= 0.0:
				c.state = Creature.State.WANDER
				c.timer = 1.0


func _ai_anemone(c: Creature, _dt: float) -> void:
	if clock < c.disabled_until:
		return
	if snared == c:
		return
	if snared == null and not docked and (mode == Rules.Mode.WALKER or mode == Rules.Mode.POD) \
			and exposed(c.pos) and pos.distance_to(c.pos) < 20.0:
		snared = c
		c.burn = 0.0
		toast("SIPHON ANEMONE! Legs snared - burn it free [T].", "danger")
		sfx("crash")


func is_creature_visible(c: Creature) -> bool:
	match c.kind:
		Creature.Kind.ANEMONE:
			return exposed(c.pos) and clock >= c.disabled_until
		Creature.Kind.HUSK:
			return exposed(c.pos)
		_:
			return clock < c.seen_until or c.state == Creature.State.HUNT or c.state == Creature.State.COOLDOWN


func _update_hazards(_dt: float) -> void:
	pass


func _update_buoys(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for b in buoys:
		b.ttl = float(b.ttl) - dt
		b.t = float(b.t) + dt
		noise(b.pos, 1.5, 0.12)
		if float(b.ttl) > 0.0:
			keep.append(b)
	buoys = keep


func _update_noises(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for n in noises:
		n.ttl = float(n.ttl) - dt
		if float(n.ttl) > 0.0:
			keep.append(n)
	noises = keep


# ---- focus / prompts ---------------------------------------------------------------------------------

func is_spot_known(s: Spot) -> bool:
	if s.kind == Spot.Kind.PIER or s.kind == Spot.Kind.RELAY:
		return true
	if s.revealed:
		return true
	return s.visible_by_eye() and depth_at(s.pos) <= Rules.EXPOSED_DEPTH


func is_spot_workable(s: Spot) -> bool:
	if s.done:
		return false
	match s.kind:
		Spot.Kind.PIER:
			return true
		Spot.Kind.RELAY:
			return true
		_:
			return is_spot_known(s) and depth_at(s.pos) <= Rules.EXPOSED_DEPTH


func _update_focus() -> void:
	focus_spot = null
	focus_text = ""
	if docked or not lock.is_empty():
		return
	var best := 1e9
	for s in spots:
		if not is_spot_workable(s):
			continue
		var dist := pos.distance_to(s.pos)
		if dist <= s.radius + 18.0 and dist < best:
			best = dist
			focus_spot = s
	var s2 := focus_spot
	if s2 == null:
		return
	match s2.kind:
		Spot.Kind.PIER:
			focus_text = "[E] Dock at Sanctuary Pier"
		Spot.Kind.RELAY:
			focus_text = "[E] Anchor at the relay" if s2.restored else "[E] Restore relay (8 scrap in hold)"
		Spot.Kind.VAULT, Spot.Kind.LENS:
			if s2.jammed:
				focus_text = "%s: jammed until next high tide" % s2.title
			elif mode != Rules.Mode.WALKER:
				focus_text = "Deploy legs [2] to open %s" % s2.title
			else:
				focus_text = "[E] Harmonic Cutter - %s" % s2.title
		_:
			if mode != Rules.Mode.WALKER:
				focus_text = "Deploy legs [2] to salvage %s" % s2.title
			else:
				focus_text = "[Hold E] Excavate %s" % s2.title


# ---- state checks / objectives ------------------------------------------------------------------------

func _check_state(_dt: float) -> void:
	if lens_delivered >= LENS_TARGET and not won:
		won = true
		events.append({"type": "win"})


func objectives() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"text": "Ping the water to find a submerged wreck", "done": bool(flags.get("pinged_something", false))})
	out.append({"text": "Recover a salt-glass tablet", "done": tablets_found > 0})
	out.append({"text": "Decode a tablet at Sanctuary Pier", "done": tablets_decoded > 0})
	out.append({"text": "Recover the first Astrolabe Lens (1/7)", "done": bool(flags.get("got_lens", false)) or lens_delivered > 0})
	out.append({"text": "Deliver the lens to the pier", "done": lens_delivered >= LENS_TARGET})
	return out


func optional_goals() -> Array[Dictionary]:
	var relay := spot("relay_1")
	return [
		{"text": "Chart 60%% of the sector (%d%%)" % int(chart_pct() * 100.0), "done": chart_pct() >= 0.6},
		{"text": "Restore the lighthouse relay", "done": relay != null and relay.restored},
		{"text": "Reach Archivist rank (5 tablets decoded)", "done": rank() >= 2},
	]


func current_objective() -> String:
	for o in objectives():
		if not bool(o.done):
			return String(o.text)
	return "Demo goal complete! Keep exploring - 6 more lenses await in the full game."


# ================================================================================================
#  harbor actions (all return a short result string for the UI)
# ================================================================================================

func harbor_smelt() -> String:
	var n := int(cargo["ore"])
	if n <= 0:
		return "No raw ore in the hold."
	var y := n * Rules.smelt_yield(demand)
	cargo["ore"] = 0
	stash_scrap += y
	sfx("pickup")
	return "Smelted %d ore into %d Scrap Alloy." % [n, y]


func harbor_decode() -> String:
	var n := int(cargo["tablet"])
	if n <= 0:
		return "No tablets to decode."
	var y := n * Rules.decode_yield(demand)
	var rank_before := rank()
	cargo["tablet"] = 0
	tablets_decoded += n
	shards += y
	sfx("pickup")
	var msg := "Decoded %d tablet%s: +%d Salt-Glass Shards." % [n, "" if n == 1 else "s", y]
	if rank() > rank_before:
		msg += "  RANK UP: %s!" % Rules.RANK_NAMES[rank()]
	return msg


func harbor_repair() -> String:
	var missing := 100.0 - hull
	if missing < 0.5:
		return "Hull is already sound."
	var cost := Rules.repair_cost(missing)
	if stash_scrap >= cost:
		stash_scrap -= cost
		hull = 100.0
		sfx("pickup")
		return "Hull fully repaired for %d scrap." % cost
	if stash_scrap <= 0:
		return "You need Scrap Alloy to repair."
	var part := stash_scrap * 5.0
	hull = minf(100.0, hull + part)
	var used := stash_scrap
	stash_scrap = 0
	sfx("pickup")
	return "Patched %d hull with the last %d scrap." % [int(part), used]


func upgrade_status(key: String) -> Dictionary:
	## {ok, reason, cost}
	var tr := tier(key)
	var cost := Rules.upgrade_cost(tr)
	if cost.is_empty():
		return {"ok": false, "reason": "Max tier", "cost": {}}
	if rank() < int(cost.rank):
		return {"ok": false, "reason": "Needs rank: %s" % Rules.RANK_NAMES[int(cost.rank)], "cost": cost}
	if stash_scrap < int(cost.scrap):
		return {"ok": false, "reason": "Need %d scrap" % int(cost.scrap), "cost": cost}
	if shards < int(cost.shards):
		return {"ok": false, "reason": "Need %d shards" % int(cost.shards), "cost": cost}
	return {"ok": true, "reason": "", "cost": cost}


func harbor_upgrade(key: String) -> String:
	var st := upgrade_status(key)
	if not bool(st.ok):
		return String(st.reason)
	var cost: Dictionary = st.cost
	stash_scrap -= int(cost.scrap)
	shards -= int(cost.shards)
	tiers[key] = tier(key) + 1
	sfx("pickup")
	return "%s upgraded to tier %d!" % [Rules.UPGRADE_NAME[key], tier(key)]


func harbor_buy_buoy() -> String:
	if buoy_stock >= Rules.MAX_BUOYS:
		return "Buoy rack is full."
	if stash_scrap < Rules.WINCH_BUOY_COST:
		return "A decoy buoy costs %d scrap." % Rules.WINCH_BUOY_COST
	stash_scrap -= Rules.WINCH_BUOY_COST
	buoy_stock += 1
	sfx("pickup")
	return "Bought a decoy buoy (%d in rack)." % buoy_stock


func harbor_deliver_lens() -> String:
	if int(cargo["lens"]) <= 0:
		return "No Astrolabe Lens in the hold."
	cargo["lens"] = int(cargo["lens"]) - 1
	lens_delivered += 1
	sfx("pickup")
	return "Astrolabe Lens delivered! %d of 7 recovered." % lens_delivered


# ================================================================================================
#  save / load
# ================================================================================================

func to_dict() -> Dictionary:
	var done_ids: Array = []
	var seen_ids: Array = []
	for s in spots:
		if s.done:
			done_ids.append(s.id)
		if s.revealed:
			seen_ids.append(s.id)
	var holes: Array = []
	var silt_seen: Array = []
	for hz in hazards:
		if hz.kind == "silt":
			if hz.hole:
				holes.append(hz.id)
			if hz.revealed:
				silt_seen.append(hz.id)
	var relay := spot("relay_1")
	return {
		"version": 1,
		"cycle_len": cycle_len, "t": t, "cycle_no": cycle_no, "assist": assist, "demand": demand,
		"pos": [pos.x, pos.y], "mode": int(mode),
		"hull": hull, "battery": battery, "oxygen": oxygen,
		"cargo": cargo.duplicate(),
		"stash_scrap": stash_scrap, "shards": shards,
		"tiers": tiers.duplicate(),
		"tablets_found": tablets_found, "tablets_decoded": tablets_decoded, "lens_delivered": lens_delivered,
		"buoy_stock": buoy_stock, "freq_idx": freq_idx,
		"walk_time": walk_time, "vault_cracks": vault_cracks, "ping_count": ping_count, "rescues": rescues,
		"won": won,
		"relay_restored": relay != null and relay.restored,
		"done_ids": done_ids, "seen_ids": seen_ids, "holes": holes, "silt_seen": silt_seen,
		"chart": Marshalls.raw_to_base64(chart),
	}


## `d` must come from SaveSystem.validate(), which guarantees types and ranges.
func apply_dict(d: Dictionary) -> void:
	cycle_len = float(d.cycle_len)
	t = float(d.t)
	cycle_no = int(d.cycle_no)
	assist = bool(d.assist)
	demand = String(d.demand)
	var p: Array = d.pos
	pos = Vector2(float(p[0]), float(p[1]))
	vel = Vector2.ZERO
	mode = int(d.mode)
	hull = float(d.hull)
	battery = float(d.battery)
	oxygen = float(d.oxygen)
	for k in cargo.keys():
		cargo[k] = int((d.cargo as Dictionary)[k])
	stash_scrap = int(d.stash_scrap)
	shards = int(d.shards)
	for k in tiers.keys():
		tiers[k] = int((d.tiers as Dictionary)[k])
	tablets_found = int(d.tablets_found)
	tablets_decoded = int(d.tablets_decoded)
	lens_delivered = int(d.lens_delivered)
	buoy_stock = int(d.buoy_stock)
	freq_idx = int(d.freq_idx)
	walk_time = float(d.walk_time)
	vault_cracks = int(d.vault_cracks)
	ping_count = int(d.ping_count)
	rescues = int(d.rescues)
	won = bool(d.won)
	var done_ids: Array = d.done_ids
	var seen_ids: Array = d.seen_ids
	for s in spots:
		s.done = done_ids.has(s.id)
		s.revealed = seen_ids.has(s.id) or s.kind == Spot.Kind.PIER or s.kind == Spot.Kind.RELAY
		s.progress = 0.0
		s.jammed = false
		if s.kind != Spot.Kind.PIER and s.kind != Spot.Kind.RELAY and not s.done:
			pass
	var relay := spot("relay_1")
	if relay != null:
		relay.restored = bool(d.relay_restored)
	for hz in hazards:
		if hz.kind == "silt":
			hz.hole = (d.holes as Array).has(hz.id)
			hz.revealed = (d.silt_seen as Array).has(hz.id)
			hz.timer = 0.0
	chart = Marshalls.base64_to_raw(String(d.chart))
	docked = false
	dock_spot = null
	snared = null
	husk = null
	ascending = 0.0
	lock.clear()
	has_waypoint = false
	phase = Rules.phase_at(cycle_len, t)
	_prev_wave_on = Rules.wave_active(cycle_len, t)
	_refresh_level()
	for c in creatures:
		c.pos = c.home
		c.state = Creature.State.IDLE
		c.timer = 0.0
	events.append({"type": "loaded"})
