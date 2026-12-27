extends RefCounted
## The whole game as plain logic: no nodes, no input, no drawing. main.gd calls the actions,
## world_view/hud/audio read the state and the `events` list. Tests and the bot drive this directly.

const Rules = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")

var world
var rng := RandomNumberGenerator.new()
var events: Array = []

var phase := "title"            # title, night, dawn, over, end
var ending := ""                # frozen, taken, relieved, dawn, true
var night := 1
var t := 0.0
var clock := 0.0                # 0..1 from midnight to 6 AM
var tutorial := true

var lines: Array = []           # each: null or a line Dictionary
var active := -1
var speech := {"clip": "", "at": 0.0, "line": -1, "rate": 1.0}
var bev_queue: Array = []
var bev_done: Dictionary = {}
var bev_gap := 0.0
var todo: Array = []

var fuel := 100.0
var temp := Rules.START_TEMP
var cold := 0.0
var presence := 0.0
var dish := true
var heater := true
var breaker := {"main": true, "heater": true, "dish": true, "lights": true}
var blown := {"main": false, "heater": false}
var bodge := 0
var crawler := 0.0              # seconds left before it shorts the heater
var frozen: Array = []          # seconds of ice left on each jack
var chips: Array = []
var fuses := 2
var flares := 1
var flare_t := 0.0

var tape := {"state": "empty", "call": "", "clip": "", "t": 0.0}
var freq := 74.0
var log_hold := 0.0
var logs_found: Array = [false, false]

var money := 0
var upgrades: Dictionary = {}
var status: Dictionary = {}     # ledger key -> text once you change it
var stats: Dictionary = {}
var totals := {"saved": 0, "clean": 0, "misroute": 0, "lost": 0, "let_in": 0}
var pay_lines: Array = []
var used_a := ""
var knock_level := 0

func _init(seed_value: int = 1) -> void:
	world = World.new()
	rng.seed = seed_value
	_clear_board()

func emit(n: String, d: Dictionary = {}) -> void:
	d["name"] = n
	events.append(d)

func _clear_board() -> void:
	lines = [null, null, null, null]
	active = -1
	speech = {"clip": "", "at": 0.0, "line": -1, "rate": 1.0}
	frozen = [0.0, 0.0, 0.0, 0.0, 0.0]
	chips = [0, 0, 0, 0, 0]

func start_night(n: int) -> void:
	night = n
	phase = "night"
	ending = ""
	t = 0.0
	clock = 0.0
	_clear_board()
	temp = Rules.START_TEMP
	cold = 0.0
	presence = 0.0 if n == 1 else minf(presence * 0.4, 25.0)
	knock_level = 0
	breaker = {"main": true, "heater": true, "dish": true, "lights": true}
	blown = {"main": false, "heater": false}
	bodge = 0
	crawler = 0.0
	dish = true
	heater = true
	tape = {"state": "empty", "call": "", "clip": "", "t": 0.0}
	stats = {"saved": 0, "clean": 0, "misroute": 0, "lost": 0, "let_in": 0, "fuse": 0}
	todo = world.schedule(n, rng, used_a)
	if n == 1:
		for e in todo:
			if Rules.POOL_A.has(e.id):
				used_a = e.id
	bev_queue = ["b1"] if tutorial and n == 1 else []
	bev_done = {}
	bev_gap = 1.4
	emit("night", {"n": n})

# ------------------------------------------------------------------ derived state

func gen_on() -> bool:
	return fuel > 0.0 and breaker.main and not blown.main

func dish_on() -> bool:
	return dish and breaker.dish and gen_on()

func heater_on() -> bool:
	return heater and breaker.heater and not blown.heater and gen_on()

func lights_on() -> bool:
	return breaker.lights and gen_on()

func heat_share() -> float:
	if not heater_on():
		return 0.0
	if dish_on():
		return Rules.HEAT_WITH_DISH_THERMO if upgrades.has("thermo") else Rules.HEAT_WITH_DISH
	return 1.0

func temp_target() -> float:
	var ins := Rules.INSULATION if upgrades.has("insulation") else 0.0
	return float(Rules.OUTSIDE[night]) + ins + Rules.HEAT_GAIN * heat_share()

func seat_time() -> float:
	var s := Rules.SEAT_TIME + maxf(0.0, Rules.SHIVER_AT - temp) * Rules.SEAT_PER_DEG
	if upgrades.has("gloves"):
		s = Rules.SEAT_TIME + (s - Rules.SEAT_TIME) * 0.4
	return minf(s, Rules.SEAT_MAX)

func shiver() -> float:
	return clampf((Rules.SHIVER_AT - temp) / 12.0, 0.0, 1.0)

func line_static() -> float:
	if dish_on():
		return 0.06 if night == 1 else 0.12
	return Rules.STATIC_FILTER if upgrades.has("filter") else Rules.STATIC_NO_DISH

func active_call() -> Dictionary:
	return lines[active].call if active >= 0 and lines[active] != null else {}

## 0 = steady north, 1 = spinning. Phantoms pull it, but so do iron hills and surges.
func compass_pull() -> float:
	var p := presence / 100.0 * 0.12
	var c := active_call()
	if not c.is_empty() and lines[active].state == "open":
		if (c.tells as Array).has("compass"):
			p = maxf(p, 0.95)
		p = maxf(p, float(c.get("wobble", 0.0)))
	return p

## What the oscilloscope shows for the line you are on.
func scope() -> Dictionary:
	var c := active_call()
	if c.is_empty():
		return {"live": false, "voice": 0.0, "bpm": 0.0, "ghost": false, "wind": 0.0, "noise": line_static()}
	return {"live": true, "voice": speech_level(), "bpm": float(c.bpm), "ghost": (c.tells as Array).has("echo"),
		"wind": world.wind_of(c, night), "noise": line_static()}

func speech_level() -> float:
	return world.clip_level(speech.clip, speech.at) if speech.clip != "" and not String(speech.clip).begins_with("bev") else 0.0

func speaking() -> bool:
	return speech.clip != ""

func status_of(key: String) -> String:
	if status.has(key):
		return status[key]
	for e in world.data.ledger:
		if e.key == key:
			return e.status
	return ""

func clock_text() -> String:
	var m := int(clamp(clock, 0.0, 1.0) * 360.0)
	var h := int(m / 60.0)
	return "%d:%02d" % [12 if h == 0 else h, m % 60]

func calls_left() -> int:
	var n := 0
	for e in todo:
		if e.type == "call":
			n += 1
	for l in lines:
		if l != null:
			n += 1
	return n

# ------------------------------------------------------------------ player actions

func answer(i: int) -> void:
	if phase != "night" or lines[i] == null or active == i:
		return
	var l: Dictionary = lines[i]
	if l.state == "done":
		return
	active = i
	if tape.state == "play" or tape.state == "rec":
		tape.state = "ready" if tape.clip != "" else "empty"
	_stop_speech()
	var first: bool = l.state == "ring"
	l.state = "open"
	emit("answer", {"line": i, "first": first})
	if l.call.has("open") and not l.heard:
		_speak(l.call.id + "_open", i, -0.45)

func hang_back() -> void:              # take the headset off without cutting anyone
	if active >= 0:
		_stop_speech()
		active = -1
		emit("hold")

func say_again() -> void:
	if not _can_talk():
		return
	var c := active_call()
	emit("mic")
	var clip: String = c.id + "_again"
	if (c.tells as Array).has("repeat") or not c.has("again"):
		clip = c.id + "_open"          # the dead only have the one recording
	lines[active].asked = true
	_speak(clip, active, -0.5)

func ask_see() -> void:
	if not _can_talk():
		return
	emit("mic")
	lines[active].asked = true
	_speak(active_call().id + "_see", active, -0.5)

func _can_talk() -> bool:
	return phase == "night" and active >= 0 and lines[active] != null and lines[active].state == "open" and active_call().has("open")

func can_patch(i: int, jack: int) -> bool:
	return phase == "night" and lines[i] != null and lines[i].state == "open" and frozen[jack] <= 0.0

func patch(i: int, jack: int) -> bool:
	if phase != "night" or lines[i] == null:
		return false
	if lines[i].state == "ring":
		answer(i)
	if frozen[jack] > 0.0:
		emit("jack_frozen", {"jack": jack})
		return false
	if lines[i].state != "open":
		return false
	for l in lines:
		if l != null and l.jack == jack:
			return false
	lines[i].state = "seat"
	lines[i].jack = jack
	lines[i].seat = seat_time()
	emit("seat", {"line": i, "jack": jack, "time": lines[i].seat})
	return true

func cut() -> void:
	if phase != "night":
		return
	emit("lever")
	if active < 0 or lines[active] == null or lines[active].state != "open":
		return
	var i := active
	var l: Dictionary = lines[i]
	var c: Dictionary = l.call
	if c.kind == "real":
		_lose(c)
		emit("cut_real", {"id": c.id})
	else:
		stats.clean += 1
		_presence(Rules.P_CLEAN)
		emit("cut_clean", {"id": c.id})
	if c.ledger != "" and c.kind != "real" and status_of(c.ledger) == "OUT":
		status[c.ledger] = "LINE CUT"
	_finish(i, c.id + "_cut" if c.has("cut") else "", 0.5)

func toggle_dish() -> void:
	dish = not dish
	emit("switch", {"on": dish})

func toggle_heater() -> void:
	heater = not heater
	emit("switch", {"on": heater})

func flip(which: String) -> void:
	if which == "heater" and crawler > 0.0:
		crawler = 0.0
		emit("crawler_clear")
		emit("breaker", {"which": which, "on": true})
		return
	if blown.get(which, false):
		if fuses > 0:
			fuses -= 1
			blown[which] = false
			breaker[which] = true
			stats.fuse += 1
			emit("fuse", {"which": which})
			emit("breaker", {"which": which, "on": true})
		else:
			bodge += 1
			emit("bodge", {"n": bodge})
			if bodge >= Rules.BODGE_TAPS:
				bodge = 0
				blown[which] = false
				breaker[which] = true
				_presence(10.0)
				emit("breaker", {"which": which, "on": true})
		return
	breaker[which] = not breaker[which]
	emit("breaker", {"which": which, "on": breaker[which]})

func record() -> void:
	if phase != "night" or not _can_talk():
		emit("button")
		return
	_stop_speech()
	tape = {"state": "rec", "call": active_call().id, "clip": "", "t": 0.0}
	emit("tape_rec")

func play_slow() -> void:
	if tape.clip == "" or tape.state == "rec":
		emit("button")
		return
	if tape.state == "play":
		tape.state = "ready"
		_stop_speech()
		emit("button")
		return
	tape.state = "play"
	emit("tape_play")
	var reveal: String = String(tape.call) + "_tape"
	if world.voices.has(reveal):
		_speak(reveal, active, -0.3)
	else:
		_speak(String(tape.call) + "_open", active, -0.3, 0.5)

func use_flare() -> void:
	if flares <= 0 or flare_t > 0.0 or phase != "night":
		emit("button")
		return
	flares -= 1
	flare_t = 6.0
	temp += Rules.FLARE_HEAT
	cold = maxf(0.0, cold - 40.0)
	_presence(Rules.P_FLARE)
	emit("flare")

func chip(jack: int) -> void:
	if frozen[jack] <= 0.0:
		return
	chips[jack] += 1
	emit("chip", {"jack": jack})
	if chips[jack] >= Rules.CHIPS:
		frozen[jack] = 0.0
		chips[jack] = 0
		emit("thaw", {"jack": jack})

func tune(f: float) -> void:
	freq = clampf(f, 50.0, 100.0)

func buy(id: String) -> bool:
	for s in Rules.SHOP:
		if s.id == id:
			if money < s.cost or (not s.stock and upgrades.has(id)) or (id == "diesel" and fuel >= 100.0):
				return false
			money -= s.cost
			match id:
				"diesel": fuel = minf(100.0, fuel + 35.0)
				"fuse": fuses += 1
				"flare": flares += 1
				_: upgrades[id] = true
			emit("buy", {"id": id})
			return true
	return false

# ------------------------------------------------------------------ speech

func _speak(clip: String, line: int, delay: float = 0.0, rate: float = 1.0) -> void:
	speech = {"clip": clip, "at": delay, "line": line, "rate": rate}
	if delay >= 0.0:
		emit("speak", {"clip": clip, "rate": rate})

func _stop_speech() -> void:
	if speech.clip != "":
		speech = {"clip": "", "at": 0.0, "line": -1, "rate": 1.0}
		emit("hush")

func _bev(id: String) -> void:
	if tutorial and night == 1 and not bev_done.has(id) and not bev_queue.has(id):
		bev_queue.append(id)

func _tick_speech(dt: float) -> void:
	if speech.clip != "":
		var before: float = speech.at
		speech.at += dt * (speech.rate if speech.at >= 0.0 else 1.0)
		if before < 0.0 and speech.at >= 0.0:
			emit("speak", {"clip": speech.clip, "rate": speech.rate})
		if speech.at >= world.clip_len(speech.clip):
			var clip: String = speech.clip
			speech = {"clip": "", "at": 0.0, "line": -1, "rate": 1.0}
			emit("speech_end", {"clip": clip})
			bev_gap = 0.5
			if tape.state == "play":
				tape.state = "ready"
			if clip.ends_with("_open") and active >= 0 and lines[active] != null:
				lines[active].heard = true
				if clip == "june_open":
					_bev("b2")
				elif clip == "cole_open":
					_bev("b5")
	elif not bev_queue.is_empty():
		bev_gap -= dt
		if bev_gap <= 0.0:
			var b: String = bev_queue.pop_front()
			bev_done[b] = true
			_speak("bev_" + b, -1)

# ------------------------------------------------------------------ outcomes

func _presence(d: float) -> void:
	presence = clampf(presence + d, 0.0, 100.0)

func _lose(c: Dictionary) -> void:
	stats.lost += 1
	_presence(Rules.P_LOST)
	if c.ledger != "":
		status[c.ledger] = "LOST " + clock_text()

func _finish(i: int, clip: String, tail: float) -> void:
	lines[i].state = "done"
	if clip != "" and active == i:
		_stop_speech()
		_speak(clip, i, -0.25)
		lines[i].left = world.clip_len(clip) + 0.25 + tail
	else:
		lines[i].left = tail

func _connect(i: int) -> void:
	var l: Dictionary = lines[i]
	var c: Dictionary = l.call
	var jack: int = l.jack
	emit("patched", {"line": i, "jack": jack, "kind": c.kind})
	if c.kind == "real":
		if world.tower_of(c) == jack:
			stats.saved += 1
			status[c.ledger] = "HOME " + clock_text()
			emit("saved", {"id": c.id})
			_finish(i, c.id + "_ok", 0.6)
			if c.id == "june":
				_bev("b3")
		else:
			stats.misroute += 1
			status[c.ledger] = "LOST " + clock_text()
			_presence(Rules.P_LOST)
			emit("misroute", {"id": c.id})
			_finish(i, c.id + "_cut", 0.6)
		return
	stats.let_in += 1
	fuel = maxf(0.0, fuel - Rules.BAD_PATCH_FUEL)
	_presence(Rules.P_CABIN if jack == 4 else Rules.P_TOWER)
	emit("let_in", {"id": c.id, "jack": jack})
	_finish(i, c.id + "_ok" if c.has("ok") else "", 0.8)
	if c.id == "hal" and jack == 4:
		lines[i]["relieved"] = true

func _over(why: String) -> void:
	phase = "over"
	ending = why
	_stop_speech()
	active = -1
	_add_totals()
	emit("over", {"why": why})

func _add_totals() -> void:
	for k in totals:
		totals[k] += int(stats.get(k, 0))

func _dawn() -> void:
	phase = "dawn"
	_stop_speech()
	active = -1
	_add_totals()
	pay_lines = []
	var sum := 0
	for row in [["saved", "Callers brought home"], ["clean", "Dead lines cut"], ["misroute", "Sent to the wrong tower"],
			["lost", "Callers lost"], ["fuse", "Fuses used"]]:
		var n: int = stats[row[0]]
		if n > 0:
			var v: int = n * int(Rules.PAY[row[0]])
			sum += v
			pay_lines.append({"label": row[1], "n": n, "pay": v})
	sum = maxi(sum, 0)
	pay_lines.append({"label": "Hazard pay", "n": 0, "pay": sum})
	money += sum
	if night >= Rules.NIGHTS:
		ending = "true" if logs_found[0] and logs_found[1] else "dawn"
	emit("dawn", {"pay": sum})
	if tutorial and night == 1:
		_speak("bev_b7", -1, -1.2)

func next_night() -> void:
	if phase != "dawn":
		return
	if night >= Rules.NIGHTS:
		phase = "end"
		emit("end", {"ending": ending})
	else:
		start_night(night + 1)

# ------------------------------------------------------------------ time

func tick(dt: float) -> void:
	if phase == "dawn":
		_tick_speech(dt)
	if phase != "night":
		return
	t += dt
	var ff := Rules.FAST_FORWARD if calls_left() == 0 and not speaking() else 1.0
	clock += dt * ff / float(Rules.NIGHT_LEN[night])
	_tick_speech(dt)
	_tick_schedule()
	_tick_lines(dt)
	if phase != "night":
		return
	_tick_cabin(dt * minf(ff, 2.0))
	_tick_tape(dt)
	_tick_radio(dt)
	if phase == "night" and clock >= 1.0 and calls_left() == 0:
		_dawn()

func _tick_schedule() -> void:
	while not todo.is_empty() and t >= todo[0].t:
		var e: Dictionary = todo[0]
		if e.type == "call":
			var free: Array = []
			for i in Rules.LINES:
				if lines[i] == null:
					free.append(i)
			if free.is_empty():
				return                      # the exchange holds the call until a line is free
			var pick: int = free[rng.randi() % free.size()]
			lines[pick] = {"call": world.by_id[e.id], "state": "ring", "age": 0.0, "ring": 0.0, "heard": false,
				"asked": false, "jack": -1, "seat": 0.0, "left": 0.0, "freeze": 0.0}
			emit("ring", {"line": pick, "id": e.id})
			if e.id == "cole":
				_bev("b4")
		elif e.type == "crawler":
			if gen_on() and breaker.heater and not blown.heater:
				crawler = Rules.CRAWLER_TIME
				emit("crawler")
				_bev("b6")
		elif e.type == "surge":
			breaker.main = false
			blown.main = night >= 2
			emit("surge")
		todo.pop_front()

func _tick_lines(dt: float) -> void:
	for i in Rules.LINES:
		if lines[i] == null:
			continue
		var l: Dictionary = lines[i]
		l.age += dt
		match l.state:
			"ring":
				l.ring += dt
				if l.ring > float(Rules.RING_PATIENCE[night]) + (14.0 if l.call.kind == "drift" else 0.0):
					_expire(i)
					continue
			"open":
				if l.age > Rules.TALK_PATIENCE + 30.0 and not (speaking() and speech.line == i):
					_expire(i)
					continue
			"seat":
				l.seat -= dt
				if l.seat <= 0.0:
					active = i
					_connect(i)
			"done":
				l.left -= dt
				if l.left <= 0.0:
					var rel: bool = l.get("relieved", false)
					lines[i] = null
					if active == i:
						active = -1
					emit("clear", {"line": i})
					if rel:
						_over("relieved")
						return
		if lines[i] == null or l.state == "done":
			continue
		if l.call.kind == "choir":
			_presence(Rules.P_CHOIR * dt)
		elif l.call.kind == "drift":
			l.freeze += dt
			if l.freeze > Rules.DRIFT_FREEZE:
				l.freeze = 0.0
				var j := rng.randi() % 4
				frozen[j] = Rules.FROZEN_FOR
				chips[j] = 0
				emit("freeze", {"jack": j})
	for j in Rules.JACKS:
		if frozen[j] > 0.0:
			frozen[j] = maxf(0.0, frozen[j] - dt * (1.6 if temp > 14.0 else 1.0))
			if frozen[j] == 0.0:
				chips[j] = 0
				emit("thaw", {"jack": j})

func _expire(i: int) -> void:
	var c: Dictionary = lines[i].call
	if c.kind == "real":
		_lose(c)
		emit("gave_up", {"id": c.id})
	else:
		_presence(Rules.P_IGNORED)
		emit("slipped", {"id": c.id})
	if active == i:
		_stop_speech()
		active = -1
	lines[i] = null
	emit("clear", {"line": i})

func _tick_cabin(dt: float) -> void:
	if gen_on():
		fuel -= dt * (Rules.FUEL_BASE + (Rules.FUEL_HEATER if heater_on() else 0.0) + (Rules.FUEL_DISH if dish_on() else 0.0))
		if fuel <= 0.0:
			fuel = 0.0
			emit("out_of_fuel")
	temp += (temp_target() - temp) * dt / Rules.TEMP_TAU
	if temp < Rules.COLD_AT:
		cold += (Rules.COLD_AT - temp) * Rules.COLD_RATE * dt
	else:
		cold = maxf(0.0, cold - 3.0 * dt)
	flare_t = maxf(0.0, flare_t - dt)
	_presence(-Rules.P_DECAY * dt)
	if crawler > 0.0:
		crawler -= dt
		if crawler <= 0.0:
			crawler = 0.0
			blown.heater = true
			breaker.heater = false
			emit("short")
	var lvl := int(presence / 25.0)
	if lvl > knock_level:
		emit("knock", {"level": lvl})
	knock_level = lvl
	if cold >= 100.0:
		_over("frozen")
	elif presence >= 100.0:
		_over("taken")

func _tick_tape(dt: float) -> void:
	if tape.state == "rec":
		tape.t += dt
		if tape.t >= (Rules.REC_TIME_FAST if upgrades.has("tape") else Rules.REC_TIME):
			tape.state = "ready"
			tape.clip = String(tape.call) + "_open"
			emit("tape_ready")

## How close the radio dial is to a hidden log, 0..1.
func log_signal() -> float:
	return clampf(1.0 - absf(freq - float(world.data.logs[night - 1].freq)) / 4.0, 0.0, 1.0)

func _tick_radio(dt: float) -> void:
	var k := night - 1
	if not logs_found[k] and absf(freq - float(world.data.logs[k].freq)) < Rules.LOG_TOLERANCE and not speaking() and active < 0:
		log_hold += dt
		if log_hold > Rules.LOG_HOLD:
			logs_found[k] = true
			bev_queue.clear()
			_speak("log_%d" % k, -1)
			emit("log", {"n": k})
	else:
		log_hold = 0.0

# ------------------------------------------------------------------ save

func save_data() -> Dictionary:
	return {"v": 1, "night": night, "fuel": fuel, "fuses": fuses, "flares": flares, "money": money, "presence": presence,
		"upgrades": upgrades, "status": status, "totals": totals, "logs": logs_found, "used_a": used_a}

func load_data(d: Dictionary) -> void:
	fuel = float(d.fuel)
	fuses = int(d.fuses)
	flares = int(d.flares)
	money = int(d.money)
	presence = float(d.presence)
	upgrades = d.upgrades
	status = d.status
	for k in totals:
		totals[k] = int(d.totals[k])
	logs_found = d.logs
	used_a = d.used_a
	night = int(d.night)
