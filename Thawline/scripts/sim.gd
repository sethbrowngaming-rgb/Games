extends RefCounted
## Pure game logic. Nothing here touches a node: the view, HUD and audio only read this state and its events,
## so the whole game can be tested headless.
##
## Input dict for step(): {"move": Vector3 (world xz, length <= 1), "run": bool, "drill": bool (held), "actions": [String]}
## Actions: use, thump, flare, shroud, craft, close, buy_drill, buy_suit, buy_probe, buy_power

const R = preload("res://scripts/rules.gd")
const WorldC = preload("res://scripts/world.gd")


class Core:
	var id := 0
	var kind := "small"
	var pos := Vector3.ZERO
	var box := false
	var state := "buried"    # buried, carried, thawing, burned
	var reveal_t := 0.0
	var btu := 40.0
	var res := 8.0


class Echo:
	var id := 0
	var kind := "static"     # static, walker
	var pos := Vector3.ZERO
	var dir := Vector3(0, 0, 1)
	var home := Vector3.ZERO
	var target := Vector3.ZERO
	var state := "patrol"    # patrol, investigate, search, stunned, fade
	var stun_t := 0.0
	var cool_t := 0.0
	var lunge_t := 0.0
	var wait_t := 0.0
	var age := 0.0
	var low_t := 0.0
	var trail := 0.0
	var fade_t := 0.0
	var deaf_t := 0.0


var world: WorldC
var rng := RandomNumberGenerator.new()
var seed_v := 7
var t := 0.0
var finished := false
var result := ""            # "win" or "frozen"
var win_t := -1.0
var events: Array = []
var guided := true

# player
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var facing := PI
var body := R.BODY_START
var stamina := 100.0
var carry := -1
var drilling := false
var drill_id := -1
var drill_p := 0.0
var stagger_t := 0.0
var run_on := false
var moving := false
var noise_now := 0.0
var thump_cd := 0.0
var flares := R.FLARE_START
var flare_list: Array = []  # {pos, t}
var fp_touch := false
var shake := 0.0

# rig
var shroud := false
var furnace := 0.0
var fuel := R.FUEL_START
var thaw_job: Core = null
var thaw_t := 0.0
var thaw_dur := 6.0
var thaw_mult := 1.0
var engine_frozen := 0.0
var res := 0.0

# progress
var data := 0
var data_found := 0
var upg := {"drill": false, "suit": false, "probe": false}
var relay_open := false
var relay_on := false

# world state
var storm := 0.0
var cores: Array = []
var echoes: Array = []
var noises: Array = []      # {pos, rad, ttl}
var footprints: Array = []  # {pos, age}
var mimic := {"on": false, "pos": Vector3.ZERO, "ttl": 0.0, "beep": 0.0}
var mimic_cd := 70.0
var walker_cd := 0.0
var spawn_t := 25.0
var next_id := 1
var tips_done := {}
var stats := {"cores": 0, "btu": 0.0, "hits": 0, "falls": 0, "min_body": 100.0, "thumps": 0, "flares": 0}


func setup(s: int = 7, guided_on: bool = true) -> void:
	seed_v = s
	guided = guided_on
	rng.seed = s * 31 + 5
	world = WorldC.new()
	world.setup(s)
	cores.clear()
	var i := 0
	for c in world.core_specs:
		var k := Core.new()
		k.id = i
		k.kind = c["kind"]
		k.pos = c["pos"]
		k.box = c["box"]
		k.btu = R.CORE_BTU[k.kind]
		k.res = R.CORE_RES[k.kind]
		cores.append(k)
		i += 1
	pos = Vector3(3.2, 0.0, 8.5)
	pos.y = world.height(pos.x, pos.z)
	facing = PI
	furnace = clampf(22.0 + fuel * 0.42, 0.0, 100.0) * 0.5
	storm = 0.0


# =================================================================== queries
func eff_heat() -> float:
	return furnace * (0.12 if shroud else 1.0)


func warm_radius() -> float:
	return 4.0 + 0.16 * eff_heat()


func rig_dist() -> float:
	return _dxz(pos, world.rig_pos)


func storm_next_in() -> float:
	for s in R.STORMS:
		var st: float = s[0]
		if t < st:
			return st - t
	return 9999.0


func core_by_id(i: int) -> Core:
	if i < 0 or i >= cores.size():
		return null
	return cores[i]


func near_core() -> Core:
	var best: Core = null
	var bd := 2.3
	for c in cores:
		var k: Core = c
		if k.state != "buried":
			continue
		var d := _dxz(pos, k.pos)
		if d < bd:
			bd = d
			best = k
	return best


func near_hatch() -> bool:
	return _dxz(pos, world.hatch_pos()) < R.HATCH_RANGE


func near_relay() -> bool:
	return _dxz(pos, world.relay_pos) < 3.6


func near_rig() -> bool:
	return rig_dist() < 6.8


func echo_dist() -> float:
	var best := 9999.0
	for e in echoes:
		var ec: Echo = e
		if ec.state == "stunned" or ec.state == "fade":
			continue
		best = minf(best, _dxz(ec.pos, pos))
	return best


## 0..1 position of the acoustic needle: how close the nearest awake Echo is, with a floor from Resonance.
func needle() -> float:
	var d := echo_dist()
	var v := clampf(1.0 - d / 46.0, 0.0, 1.0)
	v = pow(v, 1.15)
	return clampf(maxf(v, res / 100.0 * 0.22), 0.0, 1.0)


func objective() -> String:
	if relay_on:
		return "RELAY 1 ONLINE"
	if data >= R.DATA_NEEDED:
		return "Take the Archive Data to the radio relay"
	if carry >= 0:
		return "Feed the core to the furnace hatch"
	return "Thaw cores for Archive Data  %d / %d" % [mini(data, R.DATA_NEEDED), R.DATA_NEEDED]


## Lines for the interaction prompt: [primary, secondary]
func prompt_lines() -> Array:
	var a := ""
	var b := ""
	if relay_open:
		return ["", ""]
	if near_hatch() and carry >= 0:
		if engine_frozen > 0.0:
			a = "ENGINE FROZEN"
		elif thaw_job != null:
			a = "FURNACE BUSY"
		else:
			a = "[E]  FEED CORE TO FURNACE"
	elif carry < 0 and near_core() != null:
		a = "HOLD [E]  DRILL ICE CORE"
	elif near_relay() and not relay_on:
		a = "[E]  RELAY TERMINAL"
	if near_rig():
		b = "[G] SHROUD %s    [C] CRAFT FLARE  %d BTU" % ["OFF" if shroud else "ON", int(R.FLARE_COST)]
	return [a, b]


# =================================================================== step
func step(dt: float, inp: Dictionary) -> void:
	if finished:
		return
	t += dt
	var acts: Array = inp.get("actions", [])
	shake = maxf(0.0, shake - dt * 2.5)
	_weather(dt)
	_player(dt, inp)
	_actions(dt, inp, acts)
	_rig(dt)
	_echoes(dt)
	_mimic(dt)
	_body(dt)
	_flares_and_noises(dt)
	_timers(dt)
	stats["min_body"] = minf(float(stats["min_body"]), body)
	if win_t > 0.0:
		win_t -= dt
		if win_t <= 0.0:
			_finish("win")


func _finish(r: String) -> void:
	finished = true
	result = r
	events.append({"t": "win" if r == "win" else "lose"})


func say(text: String, dur: float = 5.5) -> void:
	events.append({"t": "say", "text": text, "dur": dur})


func _tip(key: String) -> void:
	if guided and not tips_done.has(key):
		tips_done[key] = true
		say(R.TIPS[key], 7.0)


func _timers(dt: float) -> void:
	if t >= 1.2:
		_tip("start")
	var nxt := storm_next_in()
	if nxt < 22.0 and nxt > 1.0:
		_tip("storm")


# ------------------------------------------------------------------- weather
func _weather(dt: float) -> void:
	var want := 0.0
	for s in R.STORMS:
		var st: float = s[0]
		var ln: float = s[1]
		if t >= st and t < st + ln:
			want = 1.0
	storm = move_toward(storm, want, dt / 6.0)


# ------------------------------------------------------------------- player
func _player(dt: float, inp: Dictionary) -> void:
	var mv: Vector3 = inp.get("move", Vector3.ZERO)
	mv.y = 0.0
	if mv.length() > 1.0:
		mv = mv.normalized()
	if stagger_t > 0.0:
		stagger_t -= dt
		mv *= 0.2
	if relay_open or drilling:
		mv = Vector3.ZERO
	var want_run: bool = bool(inp.get("run", false)) and stamina > 4.0 and mv.length() > 0.25
	var spd: float = R.SPEED_RUN if want_run else R.SPEED_WALK
	if carry >= 0:
		spd *= R.CARRY_MULT
	spd *= 1.0 - 0.12 * storm
	spd *= 0.6 + 0.4 * clampf(body / 35.0, 0.0, 1.0)
	vel = vel.move_toward(mv * spd, R.ACCEL * dt)
	var np := pos + vel * dt
	var d := Vector2(np.x, np.z).length()
	if d > R.FIELD - 2.0:
		var k := (R.FIELD - 2.0) / d
		np.x *= k
		np.z *= k
		if t - float(tips_done.get("edge_t", -99.0)) > 12.0:
			tips_done["edge_t"] = t
			say("Whiteout ahead. Nothing out there is a signal. Turn back.", 4.5)
	var ci := world.crevasse_at(np)
	if ci >= 0:
		_fall(ci)
	else:
		pos.x = np.x
		pos.z = np.z
	pos.y = world.height(pos.x, pos.z)
	moving = vel.length() > 0.4
	run_on = want_run and moving
	if mv.length() > 0.1:
		facing = lerp_angle(facing, atan2(mv.x, mv.z), minf(1.0, 14.0 * dt))
	if run_on:
		stamina -= R.STAMINA_RUN * dt
	else:
		stamina += (9.0 if moving else 16.0) * dt
	fp_touch = false
	for f in footprints:
		var age: float = f["age"]
		var fp: Vector3 = f["pos"]
		if age < 16.0 and _dxz(fp, pos) < 1.15:
			fp_touch = true
	if fp_touch:
		stamina -= 32.0 * dt
		body -= 3.0 * dt
	stamina = clampf(stamina, 0.0, 100.0)
	noise_now = 0.0
	if moving:
		noise_now = R.NOISE_RUN if run_on else R.NOISE_WALK


func _fall(ci: int) -> void:
	var c: Dictionary = world.crevasses[ci]
	var cp: Vector3 = c["pos"]
	var r: float = c["r"]
	var away := Vector3(world.rig_pos.x - cp.x, 0.0, world.rig_pos.z - cp.z).normalized()
	var edge := cp + away * (r + 2.6)
	edge.y = world.height(edge.x, edge.z)
	if carry >= 0:
		var k: Core = cores[carry]
		k.state = "buried"
		k.pos = edge + away * 1.5
		k.pos.y = world.height(k.pos.x, k.pos.z)
		carry = -1
	pos = edge
	vel = Vector3.ZERO
	body -= 16.0
	stamina = 20.0
	stagger_t = 1.6
	shake = 1.0
	stats["falls"] = int(stats["falls"]) + 1
	events.append({"t": "fall", "pos": cp})
	say("The ice gave. Hauled back by the line. Core lost to the snow.", 5.0)


# ------------------------------------------------------------------- actions
func _actions(dt: float, inp: Dictionary, acts: Array) -> void:
	thump_cd = maxf(0.0, thump_cd - dt)
	var drill_held: bool = bool(inp.get("drill", false))
	# drilling
	var nc := near_core()
	if drill_held and nc != null and carry < 0 and not relay_open and stagger_t <= 0.0:
		if not drilling:
			events.append({"t": "drill_start", "pos": nc.pos})
		drilling = true
		drill_id = nc.id
		drill_p += dt / float(R.DRILL_TIME[nc.kind])
		body += 2.0 * dt
		facing = lerp_angle(facing, atan2(nc.pos.x - pos.x, nc.pos.z - pos.z), minf(1.0, 12.0 * dt))
		if drill_p >= 1.0:
			_core_out(nc)
	else:
		if drilling:
			events.append({"t": "drill_end"})
		drilling = false
		drill_p = maxf(0.0, drill_p - dt * 0.8)
	for a in acts:
		match String(a):
			"use":
				_use()
			"thump":
				_thump()
			"flare":
				_flare()
			"shroud":
				if near_rig():
					shroud = not shroud
					events.append({"t": "shroud", "on": shroud})
					say("Shroud over the stack. Furnace banked. It is very quiet." if shroud else "Shroud off. Furnace roars back.", 4.0)
			"craft":
				if near_rig() and fuel >= R.FLARE_COST and flares < R.FLARE_MAX:
					fuel -= R.FLARE_COST
					flares += 1
					events.append({"t": "craft"})
			"close":
				relay_open = false
			"buy_drill", "buy_suit", "buy_probe", "buy_power":
				_buy(String(a).substr(4))


func _core_out(c: Core) -> void:
	drilling = false
	drill_p = 0.0
	c.state = "carried"
	carry = c.id
	events.append({"t": "core_out", "id": c.id, "pos": c.pos})
	_tip("drilled")
	# opening the vent wakes what was sealed in it
	var n := 2 if c.kind == "volatile" else 1
	for k in range(n):
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(12.0, 17.0)
		_spawn_static(c.pos + Vector3(cos(a) * d, 0.0, sin(a) * d), c.pos, false)


func _use() -> void:
	if relay_open:
		relay_open = false
		return
	if near_hatch() and carry >= 0 and engine_frozen <= 0.0 and thaw_job == null:
		var c: Core = cores[carry]
		carry = -1
		c.state = "thawing"
		thaw_job = c
		thaw_t = 0.0
		thaw_dur = float(R.THAW_TIME[c.kind])
		thaw_mult = 1.0
		if c.kind == "volatile" and eff_heat() >= R.CHAIN_HEAT:
			thaw_mult = 2.0
		events.append({"t": "thaw_start", "id": c.id, "chain": thaw_mult > 1.0})
		_tip("thaw")
		if c.kind != "small":
			_spawn_static(_far_point(40.0, 54.0), world.rig_pos, true)
		return
	if near_relay() and not relay_on:
		relay_open = true
		events.append({"t": "relay_open"})
		_tip("relay")


func _buy(what: String) -> void:
	if not relay_open or relay_on:
		return
	var cost: int = int(R.COSTS[what])
	if data < cost:
		events.append({"t": "deny"})
		return
	if what != "power" and bool(upg[what]):
		events.append({"t": "deny"})
		return
	data -= cost
	if what == "power":
		relay_on = true
		relay_open = false
		win_t = 5.5
		say(R.TIPS["win"], 6.0)
		events.append({"t": "relay_on", "pos": world.relay_pos})
	else:
		upg[what] = true
		events.append({"t": "buy", "what": what})


func _thump() -> void:
	if thump_cd > 0.0 or relay_open:
		return
	thump_cd = R.THUMP_CD
	var rad: float = R.PROBE_RADIUS_UP if bool(upg["probe"]) else R.PROBE_RADIUS
	for c in cores:
		var k: Core = c
		if k.state == "buried" and _dxz(k.pos, pos) < rad:
			k.reveal_t = R.REVEAL_TIME
	noises.append({"pos": pos, "rad": R.NOISE_THUMP, "ttl": R.NOISE_THUMP_TTL})
	stats["thumps"] = int(stats["thumps"]) + 1
	events.append({"t": "thump", "pos": pos, "rad": rad})
	_tip("thump")


func _flare() -> void:
	if flares <= 0 or relay_open:
		return
	flares -= 1
	var f := Vector3(sin(facing), 0.0, cos(facing))
	var fp := pos + f * 9.0
	fp.y = world.height(fp.x, fp.z)
	flare_list.append({"pos": fp, "t": 0.0})
	stats["flares"] = int(stats["flares"]) + 1
	events.append({"t": "flare", "pos": fp})
	for e in echoes:
		var ec: Echo = e
		if _dxz(ec.pos, fp) < R.FLARE_RADIUS:
			if ec.kind == "static":
				ec.state = "stunned"
				ec.stun_t = 4.8
			else:
				ec.stun_t = 1.6
				ec.state = "stunned"
			events.append({"t": "blind", "pos": ec.pos})
	if bool(mimic["on"]) and _dxz(mimic["pos"], fp) < 28.0:
		_pop_mimic("The orange light gutters. Nobody was there.")


# ------------------------------------------------------------------- rig
func _rig(dt: float) -> void:
	engine_frozen = maxf(0.0, engine_frozen - dt)
	if thaw_job != null:
		thaw_t += dt
		var k := dt / thaw_dur
		var add: float = thaw_job.btu * thaw_mult * k
		fuel = minf(R.FUEL_MAX, fuel + add)
		stats["btu"] = float(stats["btu"]) + add
		res += thaw_job.res * (1.5 if thaw_mult > 1.0 else 1.0) * k
		if thaw_t >= thaw_dur:
			var c: Core = thaw_job
			c.state = "burned"
			stats["cores"] = int(stats["cores"]) + 1
			thaw_job = null
			events.append({"t": "thaw_done", "id": c.id})
			if c.box:
				data += 1
				data_found += 1
				events.append({"t": "data"})
				_tip("data")
	var target := 0.0
	if fuel > 0.0 and engine_frozen <= 0.0:
		target = clampf(22.0 + fuel * 0.42, 0.0, 100.0)
	if furnace < target:
		furnace = minf(target, furnace + 14.0 * dt)
	else:
		furnace = maxf(target, furnace - 5.0 * dt)
	if engine_frozen > 0.0:
		furnace = maxf(0.0, furnace - 40.0 * dt)
	if furnace > 0.5:
		fuel = maxf(0.0, fuel - (0.24 + 0.0065 * furnace) * (0.35 if shroud else 1.0) * dt)
	# Resonance: spikes when ice burns, then drains. Hot furnaces keep a floor under it.
	var eh := eff_heat()
	var floor_v := 0.3 * eh
	var decay := (0.15 + 0.3 * (1.0 - eh / 100.0)) * (4.0 if shroud else 1.0)
	res = maxf(res - decay * dt, floor_v)
	res = minf(res, 100.0)
	if res >= 40.0:
		_tip("res40")


# ------------------------------------------------------------------- body
func _warmth() -> float:
	var d := rig_dist()
	var zr := warm_radius()
	if d > zr:
		return 0.0
	var eh := eff_heat()
	var rate: float = R.WARM_MAX * (0.2 + 0.8 * eh / 100.0) * (1.0 - 0.6 * d / zr)
	if shroud:
		rate *= 0.35
	return rate


func _body(dt: float) -> void:
	var cold: float = R.COLD_BASE * (1.0 + 0.7 * storm)
	if bool(upg["suit"]):
		cold *= 0.68
	if run_on:
		cold *= R.COLD_RUN
	body += (_warmth() - cold) * dt
	body = clampf(body, 0.0, 100.0)
	if body <= 0.0 and not finished:
		_finish("frozen")


# ------------------------------------------------------------------- flares and noise
func _flares_and_noises(dt: float) -> void:
	var i := flare_list.size() - 1
	while i >= 0:
		var f: Dictionary = flare_list[i]
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) > R.FLARE_TTL:
			flare_list.remove_at(i)
		i -= 1
	i = noises.size() - 1
	while i >= 0:
		var n: Dictionary = noises[i]
		n["ttl"] = float(n["ttl"]) - dt
		if float(n["ttl"]) <= 0.0:
			noises.remove_at(i)
		i -= 1
	for c in cores:
		var k: Core = c
		k.reveal_t = maxf(0.0, k.reveal_t - dt)
	i = footprints.size() - 1
	while i >= 0:
		var f2: Dictionary = footprints[i]
		f2["age"] = float(f2["age"]) + dt
		if float(f2["age"]) > 18.0:
			footprints.remove_at(i)
		i -= 1


# ------------------------------------------------------------------- echoes
func _sources() -> Array:
	var src: Array = []
	if drilling:
		src.append([pos, R.NOISE_DRILL * (0.6 if bool(upg["drill"]) else 1.0)])
	elif noise_now > 0.0:
		src.append([pos, noise_now])
	var eh := eff_heat()
	if eh > 12.0:
		src.append([world.rig_pos, 5.0 + eh * 0.17 + (6.0 if thaw_job != null else 0.0)])
	for n in noises:
		src.append([n["pos"], n["rad"]])
	return src


func _spawn_static(at: Vector3, home: Vector3, to_rig: bool) -> void:
	var statics := 0
	for e in echoes:
		if (e as Echo).kind == "static":
			statics += 1
	if statics >= R.STATIC_MAX:
		return
	var e2 := Echo.new()
	e2.id = next_id
	next_id += 1
	e2.pos = at
	e2.pos.y = world.height(at.x, at.z)
	e2.home = home
	e2.target = world.rig_pos if to_rig else home
	e2.state = "investigate" if to_rig else "search"
	e2.wait_t = 2.5
	echoes.append(e2)
	events.append({"t": "echo_spawn", "kind": "static", "pos": e2.pos, "id": e2.id})


func _far_point(d0: float, d1: float) -> Vector3:
	for k in range(12):
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(d0, d1)
		var p := Vector3(cos(a) * d, 0.0, sin(a) * d)
		if world.crevasse_at(p, 4.0) < 0:
			p.y = world.height(p.x, p.z)
			return p
	return Vector3(d0, 0.0, 0.0)


func _echoes(dt: float) -> void:
	# Resonance pulls more of them in
	if res >= 40.0:
		spawn_t -= dt
		if spawn_t <= 0.0:
			spawn_t = 24.0 if res < 70.0 else 14.0
			_spawn_static(_far_point(44.0, 60.0), world.rig_pos, true)
	var src := _sources()
	var i := echoes.size() - 1
	while i >= 0:
		var e: Echo = echoes[i]
		if e.kind == "static":
			_static(e, dt, src)
		else:
			_walker(e, dt)
		if e.state == "fade" and e.fade_t <= 0.0:
			echoes.remove_at(i)
			events.append({"t": "echo_gone", "id": e.id})
		i -= 1
	# a Frost-Walker only rises when Resonance is critical
	walker_cd = maxf(0.0, walker_cd - dt)
	if res >= R.WALKER_RES and walker_cd <= 0.0 and not _has_walker():
		var w := Echo.new()
		w.id = next_id
		next_id += 1
		w.kind = "walker"
		var p := _far_point(62.0, 78.0)
		w.pos = p
		w.state = "investigate"
		w.target = world.rig_pos
		echoes.append(w)
		walker_cd = 40.0
		events.append({"t": "echo_spawn", "kind": "walker", "pos": p, "id": w.id})
		events.append({"t": "walker", "pos": p})
		_tip("walker")


func _has_walker() -> bool:
	for e in echoes:
		if (e as Echo).kind == "walker":
			return true
	return false


func _move_to(e: Echo, to: Vector3, spd: float, dt: float) -> void:
	var v := Vector3(to.x - e.pos.x, 0.0, to.z - e.pos.z)
	if v.length() > 0.05:
		e.dir = v.normalized()
		e.pos += e.dir * minf(spd * dt, v.length())
	e.pos.y = world.height(e.pos.x, e.pos.z)


func _static(e: Echo, dt: float, src: Array) -> void:
	e.age += dt
	e.cool_t = maxf(0.0, e.cool_t - dt)
	if e.stun_t > 0.0:
		e.stun_t -= dt
		if e.stun_t <= 0.0:
			e.state = "search"
			e.wait_t = 2.5
		return
	var hm := 1.0 + res / 100.0
	var best := -1.0
	var bp := Vector3.ZERO
	var bd := 0.0
	e.deaf_t = maxf(0.0, e.deaf_t - dt)
	for s in (src if e.deaf_t <= 0.0 else []):
		var sp: Vector3 = s[0]
		var rad: float = float(s[1]) * hm
		var d := _dxz(e.pos, sp)
		if d < rad and rad - d > best:
			best = rad - d
			bp = sp
			bd = d
	if best >= 0.0:
		e.target = bp
		if e.state != "investigate":
			e.state = "investigate"
			events.append({"t": "echo_hear", "pos": e.pos, "id": e.id})
		if bd < 15.0 and e.cool_t <= 0.0 and e.lunge_t <= 0.0 and best > 7.0:
			e.lunge_t = 1.1
	var spd := 0.0
	match e.state:
		"patrol":
			e.wait_t -= dt
			if e.wait_t <= 0.0 and _dxz(e.pos, e.target) < 1.0:
				e.target = e.home + Vector3(rng.randf_range(-9.0, 9.0), 0.0, rng.randf_range(-9.0, 9.0))
				e.wait_t = rng.randf_range(1.0, 3.0)
			if _dxz(e.pos, e.target) > 1.0:
				spd = 0.9 + res * 0.01
		"investigate":
			spd = 2.3 + res * 0.012
			if e.lunge_t > 0.0:
				e.lunge_t -= dt
				spd = 4.6
			if _dxz(e.pos, e.target) < 1.6 and best < 0.0:
				e.state = "search"
				e.wait_t = rng.randf_range(3.0, 5.0)
		"search":
			e.wait_t -= dt
			if e.wait_t <= 0.0:
				e.state = "patrol"
				e.target = e.home
	if spd > 0.0:
		_move_to(e, e.target, spd, dt)
	# it touches you
	if e.cool_t <= 0.0 and _dxz(e.pos, pos) < 1.4 and stagger_t <= 0.0:
		_hit_player(e, 15.0 + res * 0.1, 7.0)
		e.cool_t = 2.4
		e.deaf_t = 4.0
		e.state = "search"
		e.wait_t = 2.0
	# or it claws the rig
	if e.cool_t <= 0.0 and _dxz(e.pos, world.rig_pos) < 4.4 and furnace > 5.0:
		e.cool_t = 5.0
		e.deaf_t = 12.0
		fuel = maxf(0.0, fuel - 6.0)
		furnace = maxf(0.0, furnace - 8.0)
		events.append({"t": "rig_hit", "pos": e.pos})
		say("Something is clawing the hull. Furnace sputters.", 4.0)
		e.state = "search"
		e.wait_t = 2.0
		e.home = _far_point(28.0, 70.0)    # it wanders off again, out into the white


func _walker(e: Echo, dt: float) -> void:
	e.age += dt
	e.cool_t = maxf(0.0, e.cool_t - dt)
	if e.state == "fade":
		e.fade_t -= dt
		return
	if e.stun_t > 0.0:
		e.stun_t -= dt
		return
	if res < R.WALKER_KEEP:
		e.low_t += dt
		if e.low_t > 6.0:
			e.state = "fade"
			e.fade_t = 2.0
			say("The cold lets go of the ice. It is gone.", 4.0)
			return
	else:
		e.low_t = 0.0
	var tgt := world.rig_pos
	if eff_heat() < 8.0 and _dxz(e.pos, pos) < 48.0:
		tgt = pos
	e.target = tgt
	var before := e.pos
	_move_to(e, tgt, 2.0 + res * 0.012, dt)
	e.trail += (e.pos - before).length()
	if e.trail > 1.5:
		e.trail = 0.0
		footprints.append({"pos": e.pos, "age": 0.0})
	if e.cool_t <= 0.0 and _dxz(e.pos, pos) < 1.6 and stagger_t <= 0.0:
		_hit_player(e, 28.0, 9.0)
		stamina = 0.0
		e.cool_t = 3.5
	if _dxz(e.pos, world.rig_pos) < 4.6:
		engine_frozen = 14.0
		furnace = 0.0
		res = maxf(0.0, res - 25.0)
		e.state = "fade"
		e.fade_t = 3.0
		events.append({"t": "rig_frozen"})
		say("Frost on the hull. Engine frozen. Fourteen seconds of dead cab.", 5.5)


func _hit_player(e: Echo, dmg: float, knock: float) -> void:
	body -= dmg
	stagger_t = 0.9
	shake = 1.0
	var away := Vector3(pos.x - e.pos.x, 0.0, pos.z - e.pos.z)
	if away.length() < 0.01:
		away = Vector3(0, 0, 1)
	vel = away.normalized() * knock
	stats["hits"] = int(stats["hits"]) + 1
	events.append({"t": "hit", "dmg": dmg, "kind": e.kind, "pos": e.pos})
	if e.kind == "static":
		_tip("static")


# ------------------------------------------------------------------- the false flare
func _mimic(dt: float) -> void:
	mimic_cd -= dt
	if not bool(mimic["on"]):
		if mimic_cd <= 0.0 and t > 70.0 and rig_dist() > 36.0 and res >= 5.0:
			var from := pos
			var best := -1
			var bd := 75.0
			var i := 0
			for c in world.crevasses:
				var cp: Vector3 = c["pos"]
				var d := _dxz(cp, from)
				if d < bd and d > 14.0:
					bd = d
					best = i
				i += 1
			var mp := Vector3.ZERO
			if best >= 0:
				var c2: Dictionary = world.crevasses[best]
				var cp2: Vector3 = c2["pos"]
				var r2: float = c2["r"]
				var dir := Vector3(cp2.x - from.x, 0.0, cp2.z - from.z).normalized()
				mp = cp2 + dir * (r2 + 4.0)
			else:
				var a := rng.randf_range(0.0, TAU)
				mp = from + Vector3(cos(a), 0.0, sin(a)) * 26.0
			mp.y = world.height(mp.x, mp.z)
			mimic["on"] = true
			mimic["pos"] = mp
			mimic["ttl"] = 32.0
			mimic["beep"] = 0.2
			mimic_cd = 60.0
			events.append({"t": "mimic", "pos": mp})
			_tip("mimic")
	else:
		mimic["ttl"] = float(mimic["ttl"]) - dt
		mimic["beep"] = float(mimic["beep"]) - dt
		if float(mimic["beep"]) <= 0.0:
			mimic["beep"] = 1.7
			events.append({"t": "sos", "pos": mimic["pos"]})
		if float(mimic["ttl"]) <= 0.0:
			mimic["on"] = false
		elif _dxz(mimic["pos"], pos) < 3.6:
			_pop_mimic("Up close it is only light. It was never a person.")


func _pop_mimic(msg: String) -> void:
	mimic["on"] = false
	events.append({"t": "mimic_pop", "pos": mimic["pos"]})
	say(msg, 4.5)


static func _dxz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
