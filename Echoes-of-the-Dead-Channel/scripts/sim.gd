class_name Sim
extends RefCounted
## Pure game logic. No nodes, no rendering: the view, audio and tests all read this.
## Step it at 1/60 s with an input dictionary; drain `events` afterwards.

const C := Rules.CELL

var lvl: Dictionary
var grid: Array[String] = []
var W := 0
var H := 0
var rng := RandomNumberGenerator.new()
var t := 0.0
var time_left := 0.0
var outcome := ""                 # "", "extracted", "dead", "won"
var events: Array = []

var pos := Vector2.ZERO           # world x, z
var yaw := 0.0
var moving := 0.0
var sprinting := false
var crouching := false
var dial := 98.0
var gain := false
var muted := false
var flashlight := false
var battery := 100.0
var packs := 0
var hp := Rules.MAX_HP
var invuln := 0.0
var decoys := 0
var flares := 0
var upg := {"sweep": 0, "cell": 0, "decoy": 0, "boots": 0}
var carried := {"copper": 0, "tapes": 0, "logs": [], "keycard": false}
var god := false                  # film mode only

var items: Array = []
var doors: Array = []
var transmitter := {}
var console := {}
var fusebox := {}
var breakers: Array = []
var junctions: Array = []
var statics: Array = []
var repeaters: Array = []
var live_decoys: Array = []

var surge := false
var surge_t := 0.0
var fog_front := 9999.0
var fog_tick := 0.0
var in_fog := false
var elev_dist: PackedInt32Array = PackedInt32Array()
var elevator := Vector2i.ZERO

var signal_loot := 0.0
var danger := 0.0
var water_depth := 0.0
var prompt := ""
var work := 0.0                    # progress bar for held actions, 0..1
var working := false
var step_acc := 0.0
var gain_noise_t := 0.0
var warned := false

func start(sector: int, loadout: Dictionary, seed_value: int = 7) -> void:
	lvl = Levels.get_sector(sector)
	rng.seed = seed_value
	grid.clear()
	for row in lvl.map:
		grid.append(row)
	H = grid.size()
	W = grid[0].length()
	time_left = lvl.time
	elevator = _v(lvl.elevator)
	pos = cell_center(elevator)
	yaw = atan2(-1.0, -1.0) if sector != 3 else -PI * 0.25
	decoys = int(loadout.get("decoys", 2))
	flares = int(loadout.get("flares", 1))
	packs = int(loadout.get("packs", 0))
	for k in upg:
		upg[k] = int(loadout.get("upg", {}).get(k, 0))
	items.clear()
	for d in lvl.items:
		var it: Dictionary = d.duplicate()
		it.pos = cell_center(_v(d.cell))
		it.taken = false
		it.reveal = 0.0
		items.append(it)
	doors.clear()
	for d in lvl.doors:
		doors.append({"cell": _v(d.cell), "freq": d.freq, "open": false, "progress": 0.0, "pos": cell_center(_v(d.cell))})
	transmitter = {}
	if lvl.has("transmitter"):
		transmitter = {"cell": _v(lvl.transmitter.cell), "pos": cell_center(_v(lvl.transmitter.cell)), "freq": lvl.transmitter.freq, "progress": 0.0, "done": false}
	console = {}
	if lvl.has("console"):
		console = {"cell": _v(lvl.console.cell), "pos": cell_center(_v(lvl.console.cell)), "carriers": lvl.console.carriers.duplicate(), "idx": 0, "progress": 0.0, "done": false}
	fusebox = {}
	if lvl.has("fusebox"):
		var order := [1, 2, 3, 4]
		for i in range(3, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = order[i]; order[i] = order[j]; order[j] = tmp
		fusebox = {"cell": _v(lvl.fusebox.cell), "pos": cell_center(_v(lvl.fusebox.cell)), "order": order, "entered": [], "timer": 0.0, "done": false,
			"hint_pos": cell_center(_v(lvl.fusebox.hint_cell)), "hint_freq": lvl.fusebox.hint_freq, "hint_reveal": 0.0}
	breakers.clear()
	for b in lvl.breakers:
		breakers.append({"cell": _v(b), "pos": cell_center(_v(b)), "used": false})
	junctions.clear()
	for j in lvl.junctions:
		junctions.append({"pos": cell_center(_v(j.cell)), "radius": j.radius * C, "phase": j.phase, "on": false})
	statics.clear()
	for s in lvl.statics:
		var path: Array = []
		for p in s.path:
			path.append(cell_center(_v(p)))
		statics.append({"freq": s.freq, "path": path, "wp": 1, "pos": path[0], "state": "patrol", "lock": 0.0, "lose": 0.0,
			"timer": 0.0, "target": Vector2.ZERO, "reveal": 0.0, "face": 0.0, "speed": 0.0})
	repeaters.clear()
	for r in lvl.repeaters:
		repeaters.append({"freq": r.freq, "pos": cell_center(_v(r.cell)), "state": "lure", "expose": 0.0, "timer": 0.0, "ring": 3.0, "mimic": 7.0, "reveal": 0.0})
	elev_dist = bfs(elevator, true)

static func _v(a) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))

func cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * C, (c.y + 0.5) * C)

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / C)), int(floor(p.y / C)))

func tile(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= W or c.y >= H:
		return "#"
	return grid[c.y][c.x]

func solid(c: Vector2i) -> bool:
	var ch := tile(c)
	if ch == "#":
		return true
	if ch == "D":
		for d in doors:
			if d.cell == c:
				return not d.open
	return false

func is_water(c: Vector2i) -> bool:
	return tile(c) == "~"

## Breadth-first distance (in cells) from `from` to every cell.
func bfs(from: Vector2i, through_doors: bool = false) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(W * H)
	dist.fill(-1)
	var q: Array[Vector2i] = [from]
	dist[from.y * W + from.x] = 0
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
				continue
			if dist[n.y * W + n.x] >= 0:
				continue
			if tile(n) == "#" or (solid(n) and not through_doors):
				continue
			dist[n.y * W + n.x] = dist[c.y * W + c.x] + 1
			q.append(n)
	return dist

## Next point to walk toward on the shortest route from a to b.
func route_step(a: Vector2, b: Vector2) -> Vector2:
	var ca := cell_of(a)
	var cb := cell_of(b)
	if ca == cb:
		return b
	var dist := bfs(cb)
	var here := dist[ca.y * W + ca.x]
	if here < 0:
		return a
	var best := ca
	var bd := here
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = ca + d
		if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
			continue
		var v := dist[n.y * W + n.x]
		if v >= 0 and v < bd:
			bd = v
			best = n
	if best == ca:
		return b
	var cc := cell_center(ca)
	var bc := cell_center(best)
	# Re-centre before turning a corner so bodies don't snag on walls.
	var axis := Vector2(best - ca)
	var off := a - cc
	var lateral := absf(off.x * axis.y - off.y * axis.x)
	if lateral > 0.55:
		return cc
	return bc

func los(a: Vector2, b: Vector2) -> bool:
	var d := a.distance_to(b)
	var n := int(ceil(d / 0.6))
	for i in range(1, n):
		if solid(cell_of(a.lerp(b, float(i) / n))):
			return false
	return true

static func band(diff: float) -> float:
	return clampf(1.0 - (absf(diff) - Rules.BAND_FULL) / Rules.BAND_FADE, 0.0, 1.0)

func tuner_live() -> bool:
	return battery > 0.0 and not muted

func tuner_range() -> float:
	return Rules.RANGE_GAIN if gain and tuner_live() else Rules.RANGE

func reveal_of(freq: float, p: Vector2) -> float:
	if not tuner_live():
		return 0.0
	var r := tuner_range()
	var d := pos.distance_to(p)
	return band(dial - freq) * clampf(1.0 - (d - r * 0.6) / (r * 0.4), 0.0, 1.0)

func emit(type: String, data: Dictionary = {}) -> void:
	data.type = type
	events.append(data)

func noise(at: Vector2, radius: float) -> void:
	for s in statics:
		if s.state in ["patrol", "investigate", "search"] and s.pos.distance_to(at) <= radius:
			s.state = "investigate"
			s.target = at
			s.timer = 0.0

func damage(cause: String) -> void:
	if invuln > 0.0 or god or outcome != "":
		return
	hp -= 1
	invuln = Rules.INVULN
	emit("hit", {"cause": cause, "hp": hp})
	if hp <= 0:
		outcome = "dead"
		emit("dead", {"cause": cause})

func step(dt: float, inp: Dictionary) -> void:
	if outcome != "":
		return
	t += dt
	invuln = maxf(0.0, invuln - dt)
	_tuner(dt, inp)
	_move(dt, inp)
	_battery(dt)
	_items()
	_interact(dt, inp)
	_tools(inp)
	_statics(dt)
	_repeaters(dt)
	_junctions()
	_dead_air(dt)
	_meters()

func _tuner(dt: float, inp: Dictionary) -> void:
	var d: float = inp.get("dial_delta", 0.0) + inp.get("dial_axis", 0.0) * Rules.SWEEP[upg.sweep] * dt
	if d != 0.0:
		dial = clampf(dial + d, Rules.DIAL_MIN, Rules.DIAL_MAX)
		if muted and absf(inp.get("dial_delta", 0.0)) > 0.0:
			muted = false
			emit("retune")
	if inp.has("dial_set"):
		dial = clampf(inp.dial_set, Rules.DIAL_MIN, Rules.DIAL_MAX)
	if inp.get("detune", false):
		muted = not muted
		emit("detune" if muted else "retune")
	gain = inp.get("gain", false) and tuner_live()
	if inp.get("flashlight", false):
		flashlight = not flashlight
		emit("click")
	if gain:
		gain_noise_t -= dt
		if gain_noise_t <= 0.0:
			gain_noise_t = 0.5
			noise(pos, Rules.NOISE_GAIN)

func _move(dt: float, inp: Dictionary) -> void:
	yaw = inp.get("yaw", yaw)
	var mv: Vector2 = inp.get("move", Vector2.ZERO)
	if mv.length() > 1.0:
		mv = mv.normalized()
	crouching = inp.get("crouch", false)
	sprinting = inp.get("sprint", false) and not crouching and mv.length() > 0.1
	var speed := Rules.CROUCH if crouching else (Rules.SPRINT if sprinting else Rules.WALK)
	var wet := is_water(cell_of(pos)) or (surge and surge_t > 8.0)
	if wet:
		speed *= Rules.WATER_SLOW[upg.boots]
	# mv.x = strafe right, mv.y = forward. yaw 0 looks down -Z.
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var vel := (fwd * mv.y + right * mv.x) * speed
	var before := pos
	pos.x = _slide(pos.x + vel.x * dt, pos.y, true)
	pos.y = _slide(pos.y + vel.y * dt, pos.x, false)
	moving = before.distance_to(pos) / dt
	if moving > 0.4:
		step_acc += before.distance_to(pos)
		var stride := 2.3 if sprinting else 1.85
		if step_acc >= stride:
			step_acc = 0.0
			emit("step", {"water": wet, "sprint": sprinting, "crouch": crouching})
			if not crouching:
				if sprinting:
					noise(pos, Rules.NOISE_SPRINT_WATER if wet else Rules.NOISE_SPRINT)
				else:
					noise(pos, Rules.NOISE_WALK_WATER if wet else Rules.NOISE_WALK)
	water_depth = 0.45 if is_water(cell_of(pos)) else 0.0
	if surge:
		water_depth = maxf(water_depth, 0.34 * clampf(surge_t / Rules.FLOOD_RISE_TIME, 0.0, 1.0))

func _slide(moved: float, other: float, is_x: bool) -> float:
	var r := Rules.RADIUS
	var cur := pos.x if is_x else pos.y
	for off in [-r * 0.95, r * 0.95]:
		var edge: float = moved + (r if moved > cur else -r)
		var p := Vector2(edge, other + off) if is_x else Vector2(other + off, edge)
		if solid(cell_of(p)):
			return cur
	return moved

func _battery(dt: float) -> void:
	var draw := Rules.DRAIN_MUTED if muted else Rules.DRAIN_BASE
	if gain:
		draw += Rules.DRAIN_GAIN
	if flashlight:
		draw += Rules.DRAIN_LIGHT
	var was := battery
	battery = maxf(0.0, battery - draw * Rules.CELL_EFFICIENCY[upg.cell] * dt)
	if battery <= 0.0:
		if packs > 0:
			packs -= 1
			battery = Rules.PACK_CHARGE
			emit("pack")
		elif was > 0.0:
			emit("battery_dead")

func _items() -> void:
	for it in items:
		if it.taken:
			it.reveal = 0.0
		else:
			it.reveal = 1.0 if it.freq <= 0.0 else reveal_of(it.freq, it.pos)
	if not fusebox.is_empty():
		fusebox.hint_reveal = reveal_of(fusebox.hint_freq, fusebox.hint_pos)

func _facing(p: Vector2, reach: float) -> bool:
	var to := p - pos
	var d := to.length()
	if d > reach:
		return false
	if d < 1.0:
		return true
	return Vector2(-sin(yaw), -cos(yaw)).dot(to / d) > 0.25

func _interact(dt: float, inp: Dictionary) -> void:
	prompt = ""
	work = 0.0
	working = false
	var press: bool = inp.get("use", false)
	var hold: bool = inp.get("use_held", false)

	if not fusebox.is_empty() and not fusebox.done and fusebox.entered.size() > 0:
		fusebox.timer -= dt
		if fusebox.timer <= 0.0:
			fusebox.entered.clear()
			emit("fuse_reset")

	for it in items:
		if it.taken or it.reveal < 0.4 or not _facing(it.pos, 2.1):
			continue
		prompt = "TAKE " + _item_name(it)
		if press:
			_take(it)
		return

	for d in doors:
		if d.open or not _facing(d.pos, 3.0):
			continue
		if not carried.keycard:
			prompt = "MAGNETIC LOCK - NEEDS A KEYCARD"
			return
		if not tuner_live() or absf(dial - d.freq) > Rules.TUNE_TOLERANCE:
			prompt = "MAGNETIC LOCK - TUNE TO %.1f" % d.freq
			return
		prompt = "HOLD USE TO UNLOCK"
		if hold:
			working = true
			d.progress += dt / Rules.DOOR_TIME
			if d.progress >= 1.0:
				d.open = true
				emit("door")
		else:
			d.progress = maxf(0.0, d.progress - dt)
		work = d.progress
		return

	if not fusebox.is_empty() and not fusebox.done and _facing(fusebox.pos, 2.4):
		var n: int = fusebox.entered.size()
		prompt = "FUSE REROUTE  %d/4   PRESS 1-4 IN ORDER" % n
		var sw: int = inp.get("switch", 0)
		if sw >= 1 and sw <= 4:
			press_switch(sw)
		if n > 0:
			work = fusebox.timer / Rules.FUSE_WINDOW
		return

	if not transmitter.is_empty() and not transmitter.done and _facing(transmitter.pos, 2.6):
		if not fusebox.is_empty() and not fusebox.done:
			prompt = "TRANSMITTER DEAD - REROUTE THE FUSE BOX"
			return
		if not tuner_live() or absf(dial - transmitter.freq) > Rules.TUNE_TOLERANCE:
			prompt = "SUB-STATION TRANSMITTER - TUNE TO %.1f" % transmitter.freq
			return
		prompt = "HOLD USE TO RESTORE POWER"
		if hold:
			working = true
			if fmod(transmitter.progress, 0.2) < dt / Rules.TRANSMITTER_TIME:
				noise(pos, Rules.NOISE_WORK)
			transmitter.progress += dt / Rules.TRANSMITTER_TIME
			if transmitter.progress >= 1.0:
				transmitter.done = true
				emit("transmitter")
		else:
			transmitter.progress = maxf(0.0, transmitter.progress - dt * 0.15)
		work = transmitter.progress
		return

	if not console.is_empty() and not console.done and _facing(console.pos, 2.8):
		var f: float = console.carriers[console.idx]
		if not tuner_live() or absf(dial - f) > Rules.TUNE_TOLERANCE:
			prompt = "CARRIER %d OF 3 - TUNE TO %.1f" % [console.idx + 1, f]
			work = console.progress
			return
		prompt = "HOLD USE - CARRIER %d OF 3" % (console.idx + 1)
		if hold:
			working = true
			if fmod(console.progress, 0.3) < dt / Rules.CARRIER_TIME:
				noise(pos, 9.0)
			console.progress += dt / Rules.CARRIER_TIME
			if console.progress >= 1.0:
				console.progress = 0.0
				console.idx += 1
				emit("carrier", {"n": console.idx})
				if console.idx >= console.carriers.size():
					console.idx = console.carriers.size() - 1
					console.done = true
					outcome = "won"
					emit("won")
		else:
			console.progress = maxf(0.0, console.progress - dt * 0.1)
		work = console.progress
		return

	for b in breakers:
		if b.used or not _facing(b.pos, 2.1):
			continue
		prompt = "OVERLOAD BREAKER"
		if press:
			b.used = true
			for s in statics:
				if s.pos.distance_to(b.pos) <= Rules.BREAKER_RANGE:
					_stun(s, Rules.BREAKER_STUN)
			emit("breaker", {"pos": b.pos})
		return

	if _facing(cell_center(elevator), 2.2):
		prompt = "EXTRACT TO THE SAFE BOOTH"
		if press and t > 2.0:
			outcome = "extracted"
			emit("extracted")

func press_switch(sw: int) -> void:
	if fusebox.is_empty() or fusebox.done:
		return
	var i: int = fusebox.entered.size()
	if fusebox.order[i] == sw:
		if i == 0:
			fusebox.timer = Rules.FUSE_WINDOW
		fusebox.entered.append(sw)
		emit("switch", {"ok": true})
		if fusebox.entered.size() == 4:
			fusebox.done = true
			emit("fuse_done")
	else:
		fusebox.entered.clear()
		emit("switch", {"ok": false})
		noise(fusebox.pos, Rules.NOISE_WORK)

func _item_name(it: Dictionary) -> String:
	match it.kind:
		"keycard": return "KEYCARD"
		"copper": return "COPPER SPOOLS x%d" % it.amount
		"battery": return "ALKALINE BATTERY"
		"tape": return "BROADCAST TAPE"
		"log": return "REEL %d" % it.id
	return "?"

func _take(it: Dictionary) -> void:
	it.taken = true
	match it.kind:
		"keycard": carried.keycard = true
		"copper": carried.copper += int(it.amount)
		"battery": battery = minf(100.0, battery + Rules.BATTERY_PICKUP)
		"tape": carried.tapes += 1
		"log": carried.logs.append(int(it.id))
	emit("pickup", {"kind": it.kind, "id": it.get("id", 0)})

func _tools(inp: Dictionary) -> void:
	if inp.get("decoy", false) and decoys > 0:
		decoys -= 1
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var land := pos
		for i in range(1, int(Rules.DECOY_THROW / 0.3)):
			var p := pos + fwd * (i * 0.3)
			if solid(cell_of(p)):
				break
			land = p
		live_decoys.append({"pos": land, "from": pos, "t": 0.0})
		emit("decoy", {"pos": land})
	if inp.get("flare", false) and flares > 0:
		flares -= 1
		for s in statics:
			if s.pos.distance_to(pos) <= Rules.EMP_RANGE:
				_stun(s, Rules.EMP_STUN)
		for r in repeaters:
			if r.state == "lure" and r.pos.distance_to(pos) <= Rules.EMP_RANGE:
				r.state = "dissolved"
				r.timer = Rules.EMP_STUN
		emit("emp")

func _stun(s: Dictionary, secs: float) -> void:
	s.state = "stunned"
	s.timer = secs
	s.lock = 0.0
	s.lose = 0.0

func _statics(dt: float) -> void:
	for i in range(live_decoys.size() - 1, -1, -1):
		live_decoys[i].t += dt
		if live_decoys[i].t > Rules.DECOY_LIFE:
			live_decoys.remove_at(i)
			emit("decoy_end")
	for s in statics:
		s.reveal = reveal_of(s.freq, s.pos)
		if s.state == "stunned":
			s.speed = 0.0
			s.timer -= dt
			if s.timer <= 0.0:
				s.state = "patrol"
			continue
		var d: float = pos.distance_to(s.pos)
		var seen := los(s.pos, pos)
		var listening := tuner_live() and absf(dial - s.freq) < Rules.LOCK_BAND and d < tuner_range() + 1.0 and seen
		if s.state != "hunt":
			if listening:
				s.lock += dt / float(lvl.lock_time) * (1.0 - 0.5 * absf(dial - s.freq) / Rules.LOCK_BAND)
			else:
				s.lock = maxf(0.0, s.lock - dt * 0.6)
			if d < 1.25 and not crouching and seen:
				s.lock += dt * 0.9
			if s.lock >= 1.0:
				s.lock = 1.0
				s.state = "hunt"
				s.lose = 0.0
				emit("lunge", {"pos": s.pos})
		var goal: Vector2 = s.pos
		var spd := 0.0
		var lure: Dictionary = {}
		for dc in live_decoys:
			if dc.t > 0.6 and s.pos.distance_to(dc.pos) < Rules.DECOY_RANGE:
				lure = dc
		if not lure.is_empty():
			if s.state == "hunt":
				emit("lost")
			s.state = "investigate"
			s.target = lure.pos
			s.timer = 0.0
			s.lock = minf(s.lock, 0.5)
		match s.state:
			"patrol":
				goal = s.path[s.wp]
				spd = Rules.PATROL_SPEED
				if s.pos.distance_to(goal) < 0.25:
					s.wp = (s.wp + 1) % s.path.size()
			"investigate":
				goal = s.target
				spd = Rules.INVESTIGATE_SPEED
				if s.pos.distance_to(goal) < 0.6:
					spd = 0.0
					s.timer += dt
					if s.timer > 3.0 and lure.is_empty():
						s.state = "patrol"
			"search":
				goal = s.target
				spd = Rules.INVESTIGATE_SPEED
				s.timer += dt
				if s.pos.distance_to(goal) < 0.6:
					spd = 0.0
				if s.timer > Rules.SEARCH_TIME:
					s.state = "patrol"
			"hunt":
				goal = pos
				spd = float(lvl.hunt_speed)
				if muted or battery <= 0.0 or absf(dial - s.freq) > Rules.LOSE_BAND:
					s.lose += dt
					spd *= 0.55
				else:
					s.lose = maxf(0.0, s.lose - dt)
				if s.lose > Rules.LOSE_TIME:
					s.state = "search"
					s.target = pos
					s.timer = 0.0
					s.lock = 0.0
					emit("lost")
				elif d < Rules.HIT_RANGE:
					damage("static")
					_stun(s, Rules.HIT_STUN)
					continue
		s.speed = spd
		if spd > 0.0:
			var nxt := route_step(s.pos, goal)
			var step_v: Vector2 = nxt - s.pos
			if step_v.length() > 0.01:
				s.face = lerp_angle(s.face, atan2(-step_v.x, -step_v.y), 1.0 - exp(-8.0 * dt))
				s.pos += step_v.limit_length(spd * dt)

func _repeaters(dt: float) -> void:
	for r in repeaters:
		r.reveal = reveal_of(r.freq, r.pos)
		if r.state == "dissolved":
			r.timer -= dt
			r.reveal = 0.0
			if r.timer <= 0.0:
				r.state = "lure"
				r.expose = 0.0
			continue
		var d: float = pos.distance_to(r.pos)
		r.ring -= dt
		if r.ring <= 0.0:
			r.ring = 6.0
			if d < 34.0:
				emit("ring", {"pos": r.pos})
		r.mimic -= dt
		if r.mimic <= 0.0:
			r.mimic = 9.5
			if d < 26.0:
				emit("mimic", {"pos": r.pos})
		var listening := tuner_live() and absf(dial - r.freq) < Rules.LOCK_BAND and d < Rules.EXPOSE_RANGE and los(r.pos, pos)
		if listening:
			r.expose += dt / Rules.EXPOSE_TIME
			if r.expose >= 1.0:
				r.state = "dissolved"
				r.timer = Rules.DISSOLVE_TIME
				emit("exposed", {"pos": r.pos})
				continue
		else:
			r.expose = maxf(0.0, r.expose - dt * 0.5)
		if d < Rules.SPRING_RANGE:
			damage("repeater")
			r.state = "dissolved"
			r.timer = 9.0
			emit("sprung", {"pos": r.pos})

func _junctions() -> void:
	for j in junctions:
		var was: bool = j.on
		j.on = fmod(t + j.phase, Rules.ZAP_PERIOD) > Rules.ZAP_PERIOD - Rules.ZAP_ON
		if j.on and not was and pos.distance_to(j.pos) < j.radius + 14.0:
			emit("zap", {"pos": j.pos})
		if j.on and upg.boots < 2 and is_water(cell_of(pos)) and pos.distance_to(j.pos) < j.radius:
			damage("shock")

func _dead_air(dt: float) -> void:
	if not surge:
		time_left = maxf(0.0, time_left - dt)
		if time_left <= Rules.SURGE_WARNING and not warned:
			warned = true
			emit("surge_warning")
		if time_left <= 0.0:
			surge = true
			surge_t = 0.0
			var far := 0
			for v in elev_dist:
				far = maxi(far, v)
			fog_front = (far + 2) * C
			emit("surge")
	else:
		surge_t += dt
		fog_front = maxf(0.0, fog_front - Rules.FOG_SPEED * dt)
		var c := cell_of(pos)
		var dcell := elev_dist[c.y * W + c.x]
		in_fog = dcell * C > fog_front and dcell > 1
		if in_fog:
			battery = maxf(0.0, battery - Rules.FOG_DRAIN * dt)
			fog_tick += dt
			if fog_tick >= Rules.FOG_HIT_EVERY:
				fog_tick = 0.0
				damage("dead_air")
		else:
			fog_tick = maxf(0.0, fog_tick - dt)

func _meters() -> void:
	signal_loot = 0.0
	danger = 0.0
	if tuner_live():
		for it in items:
			if not it.taken and it.freq > 0.0:
				var d: float = pos.distance_to(it.pos)
				signal_loot = maxf(signal_loot, clampf(1.0 - absf(dial - it.freq) / 2.2, 0.0, 1.0) * clampf(1.0 - d / 34.0, 0.0, 1.0))
	for s in statics:
		var d: float = pos.distance_to(s.pos)
		var v := clampf(1.0 - d / 16.0, 0.0, 1.0)
		if s.state == "hunt":
			v = maxf(v, 0.75)
		elif s.state == "stunned":
			v *= 0.2
		danger = maxf(danger, v * (0.45 + 0.55 * s.lock))
	if in_fog:
		danger = 1.0

func any_hunting() -> bool:
	for s in statics:
		if s.state == "hunt":
			return true
	return false
