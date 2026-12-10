extends RefCounted
## Sub-Zero Signal simulation core. Pure game logic, no nodes: step(dt, input) advances everything and
## pushes dictionaries onto `events` for the view/audio layers. The headless tests and the bot drive this
## class directly, so every rule here is exercised without a GPU.

const R = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")

const SAVE_VERSION := 1
const POD_CONTENT := [
	[{"diesel": 8, "kerosene": 1, "wire": 1}, {"tube": 1, "coil": 1, "flare": 1}],
	[{"tape": 2, "diesel": 6, "coil": 1}, {"wire": 2, "kerosene": 1, "tube": 1}],
	[{"diesel": 8, "wire": 2, "coil": 1}, {"flare": 2, "tube": 1, "kerosene": 1}],
]
const TAPE_SITES := ["Ice Core Shed breaker", "Mast 9 hut hatch", "Supply pod K-7", "Relay Alpha control box"]
const STATION_SPOTS := {
	"console": Vector2(0.0, -4.1), "map": Vector2(4.2, -4.4), "workbench": Vector2(-6.6, -2.0),
	"generator": Vector2(6.6, -2.5), "bunk": Vector2(-6.4, 3.0),
}
const BREAKER_POS := Vector2(74.6, -120.3)
const HATCH_POS := Vector2(125.6, 58.0)
const DISH_BOX_POS := Vector2(-127.6, -99.6)

var world: World
var rng := RandomNumberGenerator.new()
var run_seed := 0
var mode := "guided"            # guided | expert
var day_length := "standard"    # standard | short
var phase_len: Array = []

var day := 1
var phase := 0
var phase_time := 0.0
var total_time := 0.0
var siren_sent := false
var sleeping := false
var outcome := ""               # "" | win | collapse | boiler

# --- player
var pos := Vector2(0.0, 2.5)
var yaw := 0.0
var pitch := 0.0
var crouch := false
var sprinting := false
var moving := false
var still_time := 0.0
var stamina := 100.0
var core := R.CORE_START
var heater_on := false
var radio_on := true
var flashlight := false
var cranking := false
var battery := 100.0
var kerosene := 3.0
var flares := 2
var inv := {}
var fuses := 0
var bridge_kits := 0
var tapes: Array = []
var decoded: Array = []
var logs_found: Array = []
var upgrades: Dictionary = {}
var hallucination := 0.0
var ping_timer := 0.0
var muzzle_timer := 0.0
var flare_cooldown := 0.0
var inside := ""
var bearings: Array = []
var discovered: Dictionary = {}
var heat_sig := 1.0

# --- radio
var freq := 2.5
var signals: Array = []
var dead_bands: Array = []
var lock_timer: Dictionary = {}
var dead_air_timer := 0.0
var mimic_listen := 0.0
var radio: Dictionary = {}
var stalker_static := 0.0

# --- station
var diesel := 30.0
var gen_mode := 1
var heater_split := 0.6
var interior := 12.0
var window_state: Array = []
var decode_slot := -1
var decode_progress := 0.0
var transmitting := false
var transmit_progress := 0.0
var dish_repaired := false
var dish_searched := false
var fuse_installed := false
var hatch_opened := false
var cipher: Array = []
var dry_warned := false

# --- dynamic world
var loot: Array = []
var pods: Array = []
var stalkers: Array = []
var weaver: Dictionary = {}
var flare_list: Array = []
var next_uid := 1
var target: Dictionary = {}
var hold := 0.0
var hold_latch := false
var events: Array = []
var messages: Array = []
var stats: Dictionary = {}


func _init(p_world: World = null) -> void:
	world = p_world if p_world != null else World.new()


func new_game(seed_value: int = 0, p_mode: String = "guided", p_days: String = "standard") -> void:
	run_seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system() * 1000.0) % 2147483000 + 1
	rng.seed = run_seed
	mode = p_mode
	day_length = p_days
	phase_len = (R.PHASE_LEN_SHORT if p_days == "short" else R.PHASE_LEN_STANDARD).duplicate()
	day = 1
	phase = R.PHASE_CALM
	phase_time = 0.0
	total_time = 0.0
	siren_sent = false
	sleeping = false
	outcome = ""
	pos = Vector2(0.0, 2.5)
	yaw = 0.0
	pitch = 0.0
	crouch = false
	sprinting = false
	moving = false
	still_time = 0.0
	stamina = 100.0
	core = R.CORE_START
	heater_on = false
	radio_on = true
	flashlight = false
	cranking = false
	battery = 100.0
	kerosene = 3.0
	flares = 2
	inv = {"wire": 2, "tube": 1, "coil": 1, "diesel": 0.0}
	fuses = 0
	bridge_kits = 0
	tapes = []
	decoded = []
	logs_found = []
	upgrades = {}
	hallucination = 0.0
	ping_timer = 0.0
	muzzle_timer = 0.0
	flare_cooldown = 0.0
	inside = "station"
	bearings = []
	discovered = {"home": true}
	freq = 2.5
	lock_timer = {}
	dead_air_timer = 0.0
	mimic_listen = 0.0
	diesel = 30.0
	gen_mode = 1
	heater_split = 0.6
	interior = 12.0
	window_state = []
	for i in 3:
		window_state.append({"integrity": R.WINDOW_MAX, "breached": false})
	decode_slot = -1
	decode_progress = 0.0
	transmitting = false
	transmit_progress = 0.0
	dish_repaired = false
	dish_searched = false
	fuse_installed = false
	hatch_opened = false
	dry_warned = false
	cipher = []
	for i in 4:
		cipher.append(rng.randi_range(0, 9))
	world.set_bridge(false)
	stalkers = []
	flare_list = []
	weaver = {"active": false, "pos": Vector2.ZERO, "angle": 0.0, "goal": 0.0, "expose": 0.0, "slide": 8.0, "warn_cd": 0.0}
	next_uid = 1
	target = {}
	hold = 0.0
	hold_latch = false
	events = []
	messages = []
	stats = {"flares": 0, "lunges": 0, "breaches": 0, "pings": 0, "repels": 0, "drains": 0, "mimics": 0}
	_make_loot()
	_make_signals()
	pods = []
	_drop_pods(1)
	_update_radio(0.0, {})
	_msg("Day 1 of 3. The boiler will not survive a fourth night.")
	_msg("Find the four cipher tapes, rebuild Relay Alpha, transmit the evacuation cipher.")
	_msg("Home beacon: 2.50 MHz. Scroll to tune. Frost-Wraiths see heat, not light.")


# ======================================================================== helpers

func stiffness() -> float:
	return clampf((36.0 - core) / 4.0, 0.0, 1.0)


func eye_height() -> float:
	return R.CROUCH_EYE if crouch else R.EYE


func facing() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


static func bearing_to(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)


func _msg(text: String) -> void:
	messages.append({"text": text, "t": total_time})
	if messages.size() > 8:
		messages.pop_front()
	events.append({"type": "msg", "text": text})


func _ev(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type}
	e.merge(extra)
	events.append(e)


func pop_events() -> Array:
	var out := events
	events = []
	return out


func phase_name() -> String:
	return R.PHASE_NAMES[phase]


func clock_minutes() -> float:
	# 06:00 at dawn, 18:00 at the start of the storm, 22:00 at blizzard, 06:00 at the end of the night.
	var starts := [6.0, 18.0, 22.0]
	var ends := [18.0, 22.0, 30.0]
	var f := phase_time / float(phase_len[phase])
	return fmod(lerpf(starts[phase], ends[phase], f) * 60.0, 1440.0)


func time_to_phase_end() -> float:
	return float(phase_len[phase]) - phase_time


func gen_output() -> float:
	return float(R.GEN_OUTPUT[gen_mode]) if diesel > 0.0 else 0.0


func any_breach() -> bool:
	for w in window_state:
		if w.breached:
			return true
	return false


func heater_watts() -> float:
	var hw := gen_output() * heater_split
	if any_breach():
		hw *= 0.5
	return hw


func ward_watts() -> float:
	return gen_output() * (1.0 - heater_split)


func window_max() -> float:
	return R.WINDOW_MAX_REINFORCED if upgrades.has("windows") else R.WINDOW_MAX


func station_sig() -> float:
	var s := 0.6 + 3.0 * heater_watts() / 3000.0
	if transmitting:
		s += R.TRANSMIT_SIG
	if decode_slot >= 0:
		s += 0.5
	return s


func _signal(id: String) -> Dictionary:
	for s in signals:
		if s.id == id:
			return s
	return {}


func _free_freq(lo: float, hi: float, gap: float = 0.3) -> float:
	for _t in 200:
		var f := snappedf(rng.randf_range(lo, hi), 0.01)
		var ok := true
		for s in signals:
			if absf(float(s.freq) - f) < gap:
				ok = false
				break
		if ok:
			for b in dead_bands:
				if absf(float(b) - f) < gap:
					ok = false
					break
		if ok:
			return f
	return snappedf(rng.randf_range(lo, hi), 0.01)


# ======================================================================== setup

func _make_loot() -> void:
	loot = [
		{"id": "st_locker", "pos": Vector2(-4.0, 4.2), "label": "Search supply locker", "items": {"kerosene": 1, "log": 0}},
		{"id": "dp_drum1", "pos": Vector2(-40.4, 20.7), "label": "Siphon diesel drum", "items": {"diesel": 12}},
		{"id": "dp_drum2", "pos": Vector2(-40.4, 23.3), "label": "Siphon diesel drum", "items": {"diesel": 12}},
		{"id": "dp_crate", "pos": Vector2(-37.0, 20.3), "label": "Search fuel-shed crate", "items": {"kerosene": 2, "flare": 1}},
		{"id": "ws_crate1", "pos": Vector2(36.4, 24.3), "label": "Search parts crate", "items": {"wire": 3, "tube": 1}},
		{"id": "ws_crate2", "pos": Vector2(36.4, 27.7), "label": "Search parts crate", "items": {"coil": 1, "flare": 1}},
		{"id": "ws_shelf", "pos": Vector2(33.4, 27.9), "label": "Search radio shelf", "items": {"tube": 1, "log": 1}},
		{"id": "is_crate", "pos": Vector2(69.2, -120.2), "label": "Search core-sample crate", "items": {"coil": 2, "tube": 1, "log": 2}},
	]
	for l in loot:
		l["searched"] = false


func _make_signals() -> void:
	signals = []
	dead_bands = []
	signals.append({"id": "home", "name": "KESTREL HOME BEACON", "freq": 2.5, "pos": Vector2.ZERO, "range": 420.0,
		"kind": "home", "active": true, "boost": 0.0, "pattern": 0})
	var specs := [
		["iceshed", "ICE CORE SHED - EMERG XMTR", 3.2, 4.8, Vector2(72, -118), 240.0, 1],
		["mast", "MAST 9 TELEMETRY", 5.2, 6.8, Vector2(124, 58), 230.0, 2],
		["relay", "RELAY ALPHA - FAULT", 7.0, 8.4, Vector2(-130, -102), 280.0, 3],
	]
	for sp in specs:
		signals.append({"id": sp[0], "name": sp[1], "freq": _free_freq(sp[2], sp[3]), "pos": sp[4], "range": sp[5],
			"kind": "site", "active": true, "boost": 0.0, "pattern": sp[6]})
	for i in 3:
		dead_bands.append(_free_freq(2.9, 11.6, 0.35))


func _drop_pods(d: int) -> void:
	for s in signals:
		if s.kind == "mimic":
			s.active = false
	var content: Array = POD_CONTENT[clampi(d - 1, 0, 2)]
	var new_pods: Array = []
	for k in 2:
		var north := (d == 2 and k == 0) or (d == 3 and k == 1)
		var spot := _pick_spot(world.pod_spots_north if north else world.pod_spots_south)
		var n := pods.size() + 1
		var label := "SUPPLY POD K-7" if (content[k] as Dictionary).has("tape") else "SUPPLY POD P-%d" % n
		var pod := {"id": "pod%d" % n, "label": label, "pos": spot, "items": (content[k] as Dictionary).duplicate(),
			"opened": false, "day": d}
		pods.append(pod)
		new_pods.append(pod)
		signals.append({"id": pod.id, "name": label, "freq": _free_freq(8.6, 11.8), "pos": spot, "range": 170.0,
			"kind": "pod", "active": true, "boost": 0.0, "pattern": 4 + n})
	if d >= 2:
		var copy: Dictionary = _signal(new_pods[rng.randi_range(0, 1)].id)
		var f := float(copy.freq)
		var off := rng.randf_range(0.22, 0.32) * (1.0 if rng.randf() < 0.5 else -1.0)
		if f + off > R.BAND_MAX - 0.1 or f + off < 8.4:
			off = -off
		var spot := _pick_spot(world.mimic_spots)
		signals.append({"id": "mimic%d" % d, "name": copy.name, "freq": snappedf(f + off, 0.01), "pos": spot,
			"range": 200.0, "kind": "mimic", "active": true, "boost": 0.0, "pattern": int(copy.pattern)})
	if d > 1:
		_msg("Day %d. Two new supply pods dropped - listen between 8.6 and 11.8 MHz." % d)


func _pick_spot(arr: Array) -> Vector2:
	var free: Array = []
	for p in arr:
		var taken := false
		for pod in pods:
			if (pod.pos as Vector2).distance_to(p) < 1.0:
				taken = true
		for s in signals:
			if s.kind == "mimic" and (s.pos as Vector2).distance_to(p) < 1.0:
				taken = true
		if not taken:
			free.append(p)
	if free.is_empty():
		return arr[rng.randi_range(0, arr.size() - 1)]
	return free[rng.randi_range(0, free.size() - 1)]


# ======================================================================== main step

func step(dt: float, inp: Dictionary = {}) -> void:
	if outcome != "":
		return
	total_time += dt
	_advance_time(dt)
	if outcome != "":
		return
	_update_player(dt, inp)
	inside = world.building_at(pos)
	heat_sig = _compute_sig()
	_update_radio(dt, inp)
	_check_mimic()
	_update_temperature(dt)
	_update_flares(dt)
	_update_stalkers(dt)
	_update_weaver(dt)
	_update_station(dt)
	_update_interaction(dt, inp)
	if core <= R.CORE_COLLAPSE and outcome == "":
		outcome = "collapse"
		_ev("collapse")


func _advance_time(dt: float) -> void:
	phase_time += dt
	if phase == R.PHASE_STORM and not siren_sent and phase_time >= float(phase_len[1]) - R.SIREN_LEAD:
		siren_sent = true
		_ev("siren")
		_msg("BLIZZARD WARNING. Get inside the station before visibility drops to zero.")
	if phase_time < float(phase_len[phase]):
		return
	phase_time -= float(phase_len[phase])
	if phase < R.PHASE_NIGHT:
		phase += 1
		_on_phase_start()
	else:
		if day >= R.DEMO_DAYS:
			outcome = "boiler"
			_ev("boiler")
			return
		_dawn()


func _on_phase_start() -> void:
	if phase == R.PHASE_STORM:
		_msg("Dusk. The storm front is in - visibility falling, temperature dropping.")
		_spawn_field(int(R.FIELD_STALKERS[day - 1][1]))
		_ev("phase", {"phase": phase})
	elif phase == R.PHASE_NIGHT:
		stalkers = stalkers.filter(func(s): return s.night)
		for i in int(R.NIGHT_STALKERS[day - 1]):
			var a := rng.randf() * TAU
			_add_stalker(Vector2(cos(a), sin(a)) * rng.randf_range(85.0, 100.0), true)
		_msg("Night. Level-3 blizzard. Balance heaters against the Static Wards.")
		if inside != "station":
			_msg("You are still outside. Find the amber beacon - follow 2.50 MHz home.")
		_ev("phase", {"phase": phase})


func _dawn() -> void:
	day += 1
	phase = R.PHASE_CALM
	phase_time = 0.0
	siren_sent = false
	sleeping = false
	stalkers = []
	flare_list = []
	weaver.active = false
	weaver.expose = 0.0
	_drop_pods(day)
	_spawn_field(int(R.FIELD_STALKERS[day - 1][0]))
	_ev("dawn", {"day": day})
	_ev("phase", {"phase": phase})


# ======================================================================== player

func _update_player(dt: float, inp: Dictionary) -> void:
	ping_timer = maxf(0.0, ping_timer - dt)
	muzzle_timer = maxf(0.0, muzzle_timer - dt)
	flare_cooldown = maxf(0.0, flare_cooldown - dt)
	if sleeping:
		moving = false
		sprinting = false
		cranking = false
		still_time += dt
		return
	var stiff := stiffness()
	var look: Vector2 = inp.get("look", Vector2.ZERO)
	var turn_mult := 1.0 - 0.55 * stiff
	yaw = wrapf(yaw - look.x * turn_mult, -PI, PI)
	pitch = clampf(pitch - look.y * turn_mult, -R.PITCH_LIMIT, R.PITCH_LIMIT)
	if inp.get("crouch_toggle", false):
		crouch = not crouch
	var mv: Vector2 = inp.get("move", Vector2.ZERO)
	mv = mv.limit_length(1.0)
	moving = mv.length() > 0.05
	cranking = bool(inp.get("crank", false))
	sprinting = bool(inp.get("sprint", false)) and moving and not crouch and not cranking and stamina > 1.0
	var speed := R.WALK
	if crouch:
		speed = R.CROUCH_SPEED
	elif sprinting:
		speed = R.SPRINT
	if cranking:
		speed *= R.CRANK_SPEED_MULT
	if core < 33.0:
		speed *= 0.7
	if sprinting:
		stamina = maxf(0.0, stamina - R.STAMINA_DRAIN * dt)
	else:
		stamina = minf(100.0, stamina + R.STAMINA_REGEN * dt * (0.5 if moving else 1.0))
	var fwd := facing()
	var right := Vector2(cos(yaw), -sin(yaw))
	var d := (fwd * mv.y + right * mv.x) * speed * dt
	if moving:
		pos = world.move(pos, d, R.PLAYER_RADIUS)
		still_time = 0.0
	else:
		still_time += dt
	if cranking:
		battery = minf(100.0, battery + R.CRANK_CHARGE * dt)
	if inp.get("heater_toggle", false):
		if heater_on:
			heater_on = false
			_ev("heater", {"on": false})
		elif kerosene > 0.0:
			heater_on = true
			_ev("heater", {"on": true})
		else:
			_msg("Portable heater: out of kerosene.")
	if inp.get("flashlight_toggle", false):
		flashlight = not flashlight and battery > 0.0
		_ev("flashlight", {"on": flashlight})
	if inp.get("radio_toggle", false):
		radio_on = not radio_on
		_ev("radio", {"on": radio_on})
	var tune: float = float(inp.get("tune", 0.0))
	if tune != 0.0 and radio_on and battery > 0.0:
		freq = clampf(freq + tune, R.BAND_MIN, R.BAND_MAX)
	if inp.get("fire_flare", false):
		fire_flare()
	if inp.get("ping", false):
		ping()


func _compute_sig() -> float:
	var s := R.SIG_BODY * (R.SIG_PARKA if upgrades.has("parka") else 1.0)
	if heater_on:
		s += R.SIG_HEATER
	if radio_on and battery > 0.0:
		s += R.SIG_RADIO
	if flashlight and battery > 0.0:
		s += R.SIG_FLASHLIGHT
	if sprinting:
		s += R.SIG_SPRINT
	if cranking:
		s += R.SIG_CRANK
	s += R.SIG_PING * clampf(ping_timer / 1.5, 0.0, 1.0)
	s += R.SIG_FLARE_MUZZLE * clampf(muzzle_timer / 2.0, 0.0, 1.0)
	if crouch and still_time > 0.6:
		s *= R.SIG_STILL_CROUCH
	return s


func _update_temperature(dt: float) -> void:
	var rate := 0.0
	if inside == "station":
		var felt := interior + (R.SLEEP_BLANKET if sleeping else 0.0)
		rate = clampf((felt - R.STATION_COMFORT) * R.STATION_RATE, R.STATION_RATE_MIN, R.STATION_RATE_MAX)
	else:
		var cool: float = R.COOL_OUTSIDE[phase]
		if inside != "":
			cool *= R.SHELTER_FACTOR
		if upgrades.has("parka"):
			cool *= R.PARKA_FACTOR
		rate = -cool
	if heater_on:
		if kerosene > 0.0:
			rate += R.HEATER_WARM
			kerosene = maxf(0.0, kerosene - R.KEROSENE_BURN * dt)
		if kerosene <= 0.0:
			heater_on = false
			_ev("heater", {"on": false})
			_msg("The portable heater sputters out - no kerosene left.")
	if sprinting:
		rate += R.SPRINT_WARM
	if cranking:
		rate += R.CRANK_WARM
	rate -= hallucination * R.HALLUCINATION_COOL
	core = clampf(core + rate * dt, 25.0, R.CORE_MAX)
	if flashlight:
		battery = maxf(0.0, battery - R.FLASH_DRAIN * dt)
		if battery <= 0.0:
			flashlight = false


# ======================================================================== radio

func _update_radio(dt: float, _inp: Dictionary) -> void:
	stalker_static = 0.0
	for s in stalkers:
		if s.respawn <= 0.0:
			stalker_static += clampf(1.0 - (s.pos as Vector2).distance_to(pos) / 35.0, 0.0, 1.0)
	for s in signals:
		s.boost = maxf(0.0, float(s.boost) - dt)
	var powered := radio_on and battery > 0.0
	radio = {"on": powered, "freq": freq, "clarity": 0.0, "strength": 0.0, "range": 0.0, "id": "", "name": "",
		"static": 0.0, "skip": false, "dir": 0, "dead": 0.0, "suspect": false, "lock": false, "pattern": 0,
		"stalker": stalker_static, "kind": ""}
	if not powered:
		dead_air_timer = 0.0
		mimic_listen = 0.0
		hallucination = maxf(0.0, hallucination - 0.2 * dt)
		for k in lock_timer.keys():
			lock_timer[k] = 0.0
		return
	battery = maxf(0.0, battery - R.RADIO_DRAIN * dt)
	var stiff := stiffness()
	var f := freq + stiff * (0.03 * sin(total_time * 7.3) + 0.015 * sin(total_time * 13.1))
	var best: Dictionary = {}
	var best_c := 0.0
	for s in signals:
		if not s.active:
			continue
		var c := clampf(1.0 - absf(f - float(s.freq)) / R.SIGNAL_BW, 0.0, 1.0)
		if c > best_c:
			best_c = c
			best = s
	var weather := float(phase) * 0.12
	if not best.is_empty():
		var sp: Vector2 = best.pos
		var dist := pos.distance_to(sp)
		var rng_eff: float = float(best.range) * (R.ANTENNA_UPGRADE if upgrades.has("antenna") else 1.0)
		if float(best.boost) > 0.0:
			rng_eff *= 2.0
		var rf := sqrt(clampf(1.0 - dist / rng_eff, 0.0, 1.0))
		var ang := bearing_to(pos, sp)
		var diff := angle_difference(yaw, ang)
		var gain := 0.08 + 0.92 * pow(maxf(0.0, cos(diff)), 2.0)
		var strength := best_c * rf * gain
		radio.clarity = best_c
		radio.range = rf
		radio.strength = strength
		radio.id = best.id
		radio.kind = best.kind
		radio.name = best.name
		radio.pattern = best.pattern
		if best_c > 0.6 and rf > 0.0 and absf(diff) > 0.25:
			radio.dir = 1 if diff > 0.0 else -1
		if best.kind == "mimic":
			radio.skip = fmod(total_time, R.MIMIC_SKIP_PERIOD) < R.MIMIC_SKIP_LEN
			if best_c > 0.7 and rf > 0.0:
				mimic_listen += dt
			radio.suspect = mimic_listen > 3.0 and (mode == "guided" or upgrades.has("filter"))
		else:
			mimic_listen = 0.0
		var id: String = best.id
		if best_c >= R.LOCK_CLARITY and strength >= R.LOCK_STRENGTH:
			radio.lock = true
			lock_timer[id] = float(lock_timer.get(id, 0.0)) + dt
			if lock_timer[id] >= R.LOCK_TIME and not discovered.has(id):
				discovered[id] = true
				bearings.append({"sig": id, "from": pos, "ang": ang, "name": best.name, "kind": best.kind})
				_ev("bearing", {"sig": id})
				_msg("Bearing logged on the field map: %s." % ("signal %.2f MHz" % float(best.freq) if mode == "expert" else String(best.name)))
		else:
			lock_timer[id] = 0.0
		radio.static = clampf(0.9 - best_c * rf * 0.85 + stalker_static * 0.6 + weather, 0.0, 1.5)
	else:
		mimic_listen = 0.0
		radio.static = clampf(0.9 + stalker_static * 0.6 + weather, 0.0, 1.5)
	var dead := 0.0
	for b in dead_bands:
		dead = maxf(dead, clampf(1.0 - absf(f - float(b)) / R.DEAD_AIR_BW, 0.0, 1.0))
	radio.dead = dead
	if dead > 0.6 and not upgrades.has("filter"):
		dead_air_timer += dt
		if dead_air_timer > R.DEAD_AIR_TIME:
			if hallucination == 0.0:
				_ev("dead_air")
			hallucination = minf(1.0, hallucination + 0.45 * dt)
	else:
		dead_air_timer = 0.0
		hallucination = maxf(0.0, hallucination - 0.2 * dt)


func _check_mimic() -> void:
	for s in signals:
		if s.kind == "mimic" and s.active and pos.distance_to(s.pos) < R.MIMIC_SPRING_RADIUS:
			s.active = false
			stats.mimics += 1
			core -= 1.0
			var a := rng.randf() * TAU
			var st := _add_stalker(pos + Vector2(cos(a), sin(a)) * 20.0, false)
			st.state = "reveal"
			st.reveal = R.REVEAL_TIME * 2.0
			st.target = pos
			_ev("mimic_trap")
			_msg("Empty snow. No pod - the broadcast was a Mimic. Something is coming for your heat.")


func ping() -> void:
	if not radio_on or battery < R.PING_COST:
		_msg("Not enough battery to transmit a ping.")
		return
	battery -= R.PING_COST
	ping_timer = 1.5
	stats.pings += 1
	var answered := 0
	for s in signals:
		if not s.active or s.kind == "home":
			continue
		var rng_eff: float = float(s.range) * (R.ANTENNA_UPGRADE if upgrades.has("antenna") else 1.0)
		if pos.distance_to(s.pos) < rng_eff * 1.6:
			s.boost = R.PING_BOOST_TIME
			answered += 1
	_ev("ping", {"answered": answered})


# ======================================================================== flares

func fire_flare() -> void:
	if flare_cooldown > 0.0:
		return
	if flares <= 0:
		_msg("Flare gun: empty.")
		_ev("flare_empty")
		return
	flares -= 1
	stats.flares += 1
	muzzle_timer = 2.0
	flare_cooldown = R.FLARE_RELOAD
	var fwd3 := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var start := Vector3(pos.x, world.height(pos.x, pos.y) + eye_height(), pos.y) + fwd3 * 0.6
	flare_list.append({"uid": next_uid, "p": start, "v": fwd3 * R.FLARE_SPEED + Vector3(0, 3.5, 0),
		"burning": false, "t": R.FLARE_BURN, "player": true})
	next_uid += 1
	_ev("flare_fire")


func _update_flares(dt: float) -> void:
	var keep: Array = []
	for f in flare_list:
		if not f.burning:
			var v: Vector3 = f.v
			v.y -= 9.8 * dt
			f.v = v
			var p: Vector3 = f.p + v * dt
			f.p = p
			var p2 := Vector2(p.x, p.z)
			for s in stalkers:
				if _can_blind(s, int(f.uid)) and (s.pos as Vector2).distance_to(p2) < R.FLARE_HIT_RADIUS:
					_blind(s, int(f.uid), true)
			var g := world.height(p.x, p.z)
			if absf(p.x) > R.MAP_HALF or absf(p.z) > R.MAP_HALF:
				continue
			if p.y <= g + 0.1 or world.building_at(p2) != "" or world.segment_blocked(p2 - Vector2(v.x, v.z) * dt, p2):
				f.burning = true
				f.p = Vector3(p.x, g + 0.1, p.z)
				_ev("flare_land", {"pos": p2})
			keep.append(f)
		else:
			f.t = float(f.t) - dt
			if f.t > 0.0:
				var fp: Vector3 = f.p
				var fp2 := Vector2(fp.x, fp.z)
				for s in stalkers:
					if _can_blind(s, int(f.uid)) and (s.pos as Vector2).distance_to(fp2) < R.FLARE_DECOY_RADIUS:
						_blind(s, int(f.uid), bool(f.player))
				keep.append(f)
	flare_list = keep


# ======================================================================== stalkers

func _add_stalker(p: Vector2, night: bool) -> Dictionary:
	var s := {"id": next_uid, "pos": p, "state": "wander", "heading": rng.randf() * TAU, "turn": 0.0,
		"blind": 0.0, "reveal": 0.0, "reveal_pending": false, "target": Vector2.ZERO, "window": -1,
		"respawn": 0.0, "stun": 0.0, "immune": [], "tripped": false, "night": night}
	next_uid += 1
	stalkers.append(s)
	return s


func _spawn_field(n: int) -> void:
	for i in n:
		_add_stalker(_spawn_point(), false)


func _spawn_point() -> Vector2:
	for _t in 40:
		var a := rng.randf() * TAU
		var p := pos + Vector2(cos(a), sin(a)) * rng.randf_range(75.0, 110.0)
		if absf(p.x) < R.MAP_HALF - 10.0 and absf(p.y) < R.MAP_HALF - 10.0 and p.length() > 45.0:
			return p
	return Vector2(rng.randf_range(-150, 150), 150.0)


func _stalker_active(s: Dictionary) -> bool:
	return float(s.respawn) <= 0.0


func _can_blind(s: Dictionary, flare_uid: int) -> bool:
	return _stalker_active(s) and float(s.blind) <= 0.0 and not (s.immune as Array).has(flare_uid)


func _blind(s: Dictionary, flare_uid: int, from_player: bool) -> void:
	s.blind = R.BLIND_TIME
	(s.immune as Array).append(flare_uid)
	s.state = "blind"
	s.reveal_pending = from_player
	_ev("stalker_blind", {"id": s.id})


func _perceive(sp: Vector2) -> Dictionary:
	var best := {"kind": "", "pos": Vector2.ZERO, "value": 0.0, "uid": -1}
	if inside != "station":
		var v := heat_sig * R.SENSE_K / maxf(sp.distance_to(pos), 1.0)
		if v > float(best.value):
			best = {"kind": "player", "pos": pos, "value": v, "uid": -1}
	if phase == R.PHASE_NIGHT or transmitting:
		var sv := station_sig() * R.SENSE_K / maxf(sp.length() - 6.0, 1.0)
		if phase == R.PHASE_NIGHT:
			sv *= R.NIGHT_STATION_PULL
		if sv > float(best.value):
			best = {"kind": "station", "pos": Vector2.ZERO, "value": sv, "uid": -1}
	for f in flare_list:
		if f.burning:
			var fp: Vector3 = f.p
			var fp2 := Vector2(fp.x, fp.z)
			var fv := R.SIG_FLARE * R.SENSE_K / maxf(sp.distance_to(fp2), 1.0)
			if fv > float(best.value):
				best = {"kind": "flare", "pos": fp2, "value": fv, "uid": int(f.uid)}
	return best


func _nearest_window(sp: Vector2) -> int:
	var bi := 0
	var bd := INF
	for i in world.windows.size():
		var d := sp.distance_to(world.windows[i].outside)
		if d < bd:
			bd = d
			bi = i
	return bi


func _move_toward(s: Dictionary, goal: Vector2, speed: float, dt: float) -> float:
	var sp: Vector2 = s.pos
	var d := goal - sp
	var l := d.length()
	if l > 0.001:
		sp += d / l * minf(l, speed * dt)
		s.heading = atan2(d.y, d.x)
	s.pos = sp
	return sp.distance_to(goal)


func _update_stalkers(dt: float) -> void:
	for s in stalkers:
		if float(s.respawn) > 0.0:
			s.respawn = float(s.respawn) - dt
			if float(s.respawn) <= 0.0:
				s.pos = _spawn_point() if not s.night else Vector2.from_angle(rng.randf() * TAU) * 90.0
				s.state = "wander"
			continue
		if float(s.blind) > 0.0:
			s.blind = float(s.blind) - dt
			s.pos = (s.pos as Vector2) + Vector2(sin(total_time * 3.1 + float(s.id)), cos(total_time * 2.3 + float(s.id))) * 0.4 * dt
			if float(s.blind) <= 0.0:
				s.state = "wander"
				if s.reveal_pending and inside != "station" and (s.pos as Vector2).distance_to(pos) < 70.0:
					s.state = "reveal"
					s.reveal = R.REVEAL_TIME
					s.target = pos
					_ev("stalker_reveal", {"id": s.id})
				s.reveal_pending = false
			continue
		if float(s.stun) > 0.0:
			s.stun = float(s.stun) - dt
			continue
		var sp: Vector2 = s.pos
		if phase == R.PHASE_NIGHT and upgrades.has("tripflares") and not s.tripped and sp.length() < R.TRIPFLARE_RADIUS:
			s.tripped = true
			_blind(s, -2, false)
			_ev("tripflare", {"pos": sp})
			continue
		if s.state == "reveal":
			s.reveal = float(s.reveal) - dt
			_move_toward(s, s.target, R.STALKER_TRACK, dt)
			if (s.pos as Vector2).distance_to(pos) < R.STALKER_LUNGE_RANGE and inside != "station":
				_lunge(s)
			elif float(s.reveal) <= 0.0:
				s.state = "wander"
			continue
		var src := _perceive(sp)
		if float(src.value) >= R.SENSE_THRESHOLD:
			match String(src.kind):
				"flare":
					s.state = "decoy"
					_move_toward(s, src.pos, R.STALKER_DECOY, dt)
				"player":
					s.state = "track"
					if _move_toward(s, pos, R.STALKER_TRACK, dt) < R.STALKER_LUNGE_RANGE:
						_lunge(s)
				"station":
					var wi := _nearest_window(sp)
					var goal: Vector2 = world.windows[wi].outside
					var spd := minf(R.STALKER_TRACK, 1.0 + 0.35 * station_sig())
					if _move_toward(s, goal, spd, dt) < 1.2:
						s.state = "window"
						s.window = wi
					else:
						s.state = "approach"
			continue
		# wander: drift, stay out of the station yard by day, circle it by night
		s.state = "wander"
		s.turn = float(s.turn) - dt
		if float(s.turn) <= 0.0:
			s.turn = rng.randf_range(3.0, 6.0)
			s.heading = float(s.heading) + rng.randf_range(-1.2, 1.2)
		var r := sp.length()
		if phase != R.PHASE_NIGHT and r < 45.0:
			s.heading = atan2(sp.y, sp.x)
		elif phase == R.PHASE_NIGHT and r < 30.0:
			s.heading = atan2(sp.y, sp.x)
		elif phase == R.PHASE_NIGHT and r > 60.0:
			s.heading = atan2(-sp.y, -sp.x)
		if absf(sp.x) > R.MAP_HALF - 15.0 or absf(sp.y) > R.MAP_HALF - 15.0:
			s.heading = atan2(-sp.y, -sp.x)
		s.pos = sp + Vector2(cos(float(s.heading)), sin(float(s.heading))) * R.STALKER_WANDER * dt


func _lunge(s: Dictionary) -> void:
	core -= R.LUNGE_CORE
	battery = maxf(0.0, battery - R.LUNGE_BATTERY)
	flashlight = false
	stats.lunges += 1
	s.respawn = R.STALKER_RESPAWN
	s.state = "gone"
	s.pos = Vector2(9999, 9999)
	sleeping = false
	_ev("lunge")
	_msg("A Frost-Wraith passed through you. Core temperature crashing.")


# ======================================================================== whiteout weaver

func weaver_active_now() -> bool:
	if inside != "":
		return false
	return phase == R.PHASE_NIGHT or (day >= 3 and phase == R.PHASE_STORM and phase_time > 30.0)


func _update_weaver(dt: float) -> void:
	weaver.warn_cd = maxf(0.0, float(weaver.get("warn_cd", 0.0)) - dt)
	if not weaver_active_now():
		weaver.active = false
		weaver.expose = 0.0
		return
	if not weaver.active:
		weaver.active = true
		weaver.angle = wrapf(yaw + PI + rng.randf_range(-1.0, 1.0), -PI, PI)
		weaver.goal = weaver.angle
		weaver.slide = rng.randf_range(10.0, 16.0)
		_ev("weaver_near")
		if float(weaver.warn_cd) <= 0.0:
			_msg("Something vast is moving in the whiteout. Do not look at it - listen for it.")
		weaver.warn_cd = 120.0
	weaver.slide = float(weaver.slide) - dt
	if float(weaver.slide) <= 0.0:
		weaver.slide = rng.randf_range(10.0, 16.0)
		weaver.goal = wrapf(yaw + rng.randf_range(-1.0, 1.0), -PI, PI)
	weaver.angle = lerp_angle(float(weaver.angle), float(weaver.goal), clampf(0.25 * dt, 0.0, 1.0))
	var a := float(weaver.angle)
	weaver.pos = pos + Vector2(-sin(a), -cos(a)) * R.WEAVER_ORBIT
	if battery > 0.0 and is_looking_at(weaver.pos, R.WEAVER_CONE) and not world.segment_blocked(pos, weaver.pos):
		weaver.expose = float(weaver.expose) + dt
		if float(weaver.expose) >= R.WEAVER_EXPOSE:
			battery = 0.0
			flashlight = false
			stats.drains += 1
			weaver.expose = 0.0
			weaver.angle = wrapf(yaw + PI, -PI, PI)
			weaver.goal = weaver.angle
			_ev("weaver_drain")
			_msg("You looked at the Weaver. Every battery you carry is dead. Crank the dynamo.")
	else:
		weaver.expose = maxf(0.0, float(weaver.expose) - dt * 2.0)


func is_looking_at(p: Vector2, cone: float) -> bool:
	if absf(pitch) > 0.7:
		return false
	return absf(angle_difference(yaw, bearing_to(pos, p))) < cone


# ======================================================================== station

func _update_station(dt: float) -> void:
	var out := gen_output()
	if out > 0.0:
		var eff := R.GEN_EFFICIENCY if upgrades.has("generator") else 1.0
		diesel = maxf(0.0, diesel - float(R.DIESEL_RATE[gen_mode]) * eff * dt)
		if diesel <= 0.0 and not dry_warned:
			dry_warned = true
			_ev("gen_dry")
			_msg("The generator coughs and dies - the diesel tank is dry.")
	var breaches := 0
	for w in window_state:
		if w.breached:
			breaches += 1
	var goal: float = float(R.AMBIENT[phase]) + R.INSULATION + heater_watts() * R.HEATER_DEG_PER_W - breaches * 8.0
	interior += (goal - interior) * clampf(R.INTERIOR_RATE * dt, 0.0, 1.0)
	interior = clampf(interior, -45.0, 26.0)
	if inside == "station":
		if float(inv.diesel) > 0.0:
			diesel += float(inv.diesel)
			_ev("pour", {"amount": inv.diesel})
			_msg("Poured %.0f L of diesel into the generator tank." % float(inv.diesel))
			inv.diesel = 0.0
			dry_warned = false
		if out > 0.0:
			battery = minf(100.0, battery + R.STATION_CHARGE * dt)
	if decode_slot >= 0 and out > 0.0:
		decode_progress += dt / R.DECODE_TIME
		if decode_progress >= 1.0:
			decoded.append(decode_slot)
			_ev("decoded", {"slot": decode_slot, "digit": cipher[decode_slot]})
			_msg("Tape %d decoded. Cipher digit %d is %d." % [decode_slot + 1, decode_slot + 1, cipher[decode_slot]])
			decode_slot = -1
			decode_progress = 0.0
			console_decode(true)
	if transmitting:
		if out > 0.0 and dish_repaired:
			transmit_progress += dt / R.TRANSMIT_TIME
			if transmit_progress >= 1.0:
				transmit_progress = 1.0
				transmitting = false
				outcome = "win"
				_ev("win")
				_msg("EVACUATION CIPHER ACKNOWLEDGED.")
				return
	var ward_per := ward_watts() / 3.0
	for i in window_state.size():
		var attackers: Array = []
		for s in stalkers:
			if s.state == "window" and int(s.window) == i and _stalker_active(s) and float(s.blind) <= 0.0 and float(s.stun) <= 0.0:
				if (s.pos as Vector2).distance_to(world.windows[i].outside) < 2.0:
					attackers.append(s)
		if attackers.is_empty():
			continue
		var need := R.WARD_NEED * attackers.size()
		var ws: Dictionary = window_state[i]
		if ward_per >= need:
			for s in attackers:
				_repel(s, i)
		else:
			ws.integrity = float(ws.integrity) - R.FROST_RATE * attackers.size() * (1.0 - ward_per / need) * dt
			if float(ws.integrity) <= 0.0 and not ws.breached:
				ws.integrity = 0.0
				ws.breached = true
				interior -= R.BREACH_DROP
				stats.breaches += 1
				if inside == "station":
					core -= R.BREACH_CORE
				sleeping = false
				_ev("breach", {"window": i})
				_msg("The %s window frosts through and shatters. Patch it with scrap wire." % ["west", "north", "east"][i])


func _repel(s: Dictionary, wi: int) -> void:
	var out: Vector2 = (world.windows[wi].outside as Vector2)
	var dir := out.normalized()
	s.pos = out + dir * 25.0
	s.stun = 5.0
	s.state = "wander"
	stats.repels += 1
	_ev("ward_repel", {"window": wi})


# ======================================================================== interactions

func interactables() -> Array:
	var out: Array = []
	for l in loot:
		if not l.searched:
			out.append({"id": "loot:" + String(l.id), "pos": l.pos, "label": l.label, "dur": 1.6, "ok": true})
	for p in pods:
		if not p.opened:
			out.append({"id": "pod:" + String(p.id), "pos": p.pos, "label": "Open " + String(p.label).capitalize(), "dur": 2.0, "ok": true})
	if not fuse_installed:
		out.append({"id": "breaker", "pos": BREAKER_POS,
			"label": "Solder in the replacement fuse" if fuses > 0 else "Breaker box: fuse blown - craft one at the workbench",
			"dur": 3.0, "ok": fuses > 0})
	if not hatch_opened:
		out.append({"id": "hatch", "pos": HATCH_POS, "label": "Pry open the floor hatch", "dur": 2.5, "ok": true})
	if not dish_searched:
		out.append({"id": "dish_box", "pos": DISH_BOX_POS, "label": "Search the relay control box", "dur": 1.6, "ok": true})
	elif not dish_repaired:
		var can := int(inv.coil) >= 2 and int(inv.tube) >= 1
		out.append({"id": "dish_repair", "pos": DISH_BOX_POS, "label": "Rewire Relay Alpha (2 coils, 1 tube)", "dur": 5.0, "ok": can})
	if not world.bridge_placed:
		out.append({"id": "bridge", "pos": world.shortcut_bridge + Vector2(0, 4.6),
			"label": "Lay the cable bridge" if bridge_kits > 0 else "Narrow gap - a cable bridge kit would span it",
			"dur": 4.0, "ok": bridge_kits > 0})
	for k in STATION_SPOTS:
		if k == "bunk":
			if phase == R.PHASE_NIGHT and not sleeping:
				out.append({"id": "bunk", "pos": STATION_SPOTS[k], "label": "Sleep until dawn (defences run unattended)", "dur": 1.0, "ok": true})
		else:
			var labels := {"console": "Use mainframe console", "map": "Study the wall map", "workbench": "Use workbench",
				"generator": "Generator & power board"}
			out.append({"id": "panel:" + k, "pos": STATION_SPOTS[k], "label": labels[k], "dur": 0.0, "ok": true})
	for i in window_state.size():
		if float(window_state[i].integrity) < window_max():
			out.append({"id": "window:%d" % i, "pos": world.windows[i].inside, "label": "Patch window (1 scrap wire)",
				"dur": 3.0, "ok": int(inv.wire) >= 1})
	return out


func _find_target() -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	var fwd := facing()
	for it in interactables():
		var ip: Vector2 = it.pos
		var d := pos.distance_to(ip)
		if d > R.INTERACT_RANGE:
			continue
		if d > 1.2:
			var dir := (ip - pos).normalized()
			if fwd.dot(dir) < cos(deg_to_rad(65.0)):
				continue
		if world.segment_blocked(pos, ip):
			continue
		if d < best_d:
			best_d = d
			best = it
	return best


func _update_interaction(dt: float, inp: Dictionary) -> void:
	var held := bool(inp.get("interact", false))
	var pressed := bool(inp.get("interact_pressed", false))
	if not held:
		hold_latch = false
	if sleeping:
		target = {}
		hold = 0.0
		return
	var t := _find_target()
	if t.is_empty() or target.is_empty() or t.id != target.id:
		hold = 0.0
	target = t
	if t.is_empty():
		return
	if float(t.dur) <= 0.0:
		if pressed:
			_complete(String(t.id))
		return
	if not held or hold_latch or not t.ok:
		hold = maxf(0.0, hold - dt * 2.0)
		return
	hold += dt / (float(t.dur) * (1.0 + R.COLD_HANDS * stiffness()))
	if hold >= 1.0:
		hold = 0.0
		hold_latch = true
		_complete(String(t.id))


func _give(items: Dictionary) -> void:
	var parts: Array = []
	for k in items:
		var n = items[k]
		match String(k):
			"diesel":
				inv.diesel = float(inv.diesel) + float(n)
				parts.append("%d L diesel" % int(n))
			"kerosene":
				kerosene += float(n)
				parts.append("%d kerosene" % int(n))
			"flare":
				flares += int(n)
				parts.append("%d flare%s" % [int(n), "s" if int(n) > 1 else ""])
			"tape":
				if not tapes.has(int(n)):
					tapes.append(int(n))
				parts.append("magnetic tape %d" % (int(n) + 1))
				_ev("tape", {"slot": int(n)})
			"log":
				if not logs_found.has(int(n)):
					logs_found.append(int(n))
				parts.append("audio log %02d" % (int(n) + 1))
				_ev("log", {"index": int(n)})
			_:
				inv[k] = int(inv.get(k, 0)) + int(n)
				parts.append("%d %s" % [int(n), R.ITEM_NAMES.get(k, k)])
	_msg("Found: " + ", ".join(parts) + ".")


func _complete(id: String) -> void:
	if id.begins_with("loot:"):
		var lid := id.substr(5)
		for l in loot:
			if l.id == lid and not l.searched:
				l.searched = true
				_give(l.items)
				_ev("loot", {"id": lid})
	elif id.begins_with("pod:"):
		var pid := id.substr(4)
		for p in pods:
			if p.id == pid and not p.opened:
				p.opened = true
				var s := _signal(pid)
				if not s.is_empty():
					s.active = false
				_give(p.items)
				_ev("pod_open", {"id": pid})
	elif id == "breaker":
		if fuses > 0:
			fuses -= 1
			fuse_installed = true
			_msg("The breaker clacks over. Shed lights flicker on and the tape drive spits out a reel.")
			_give({"tape": 0})
			var s := _signal("iceshed")
			s.name = "ICE CORE SHED - NOMINAL"
	elif id == "hatch":
		hatch_opened = true
		_give({"tape": 1, "wire": 2, "coil": 1})
	elif id == "dish_box":
		dish_searched = true
		_give({"tape": 3, "log": 3})
	elif id == "dish_repair":
		if int(inv.coil) >= 2 and int(inv.tube) >= 1:
			inv.coil = int(inv.coil) - 2
			inv.tube = int(inv.tube) - 1
			dish_repaired = true
			var s := _signal("relay")
			s.name = "RELAY ALPHA - ONLINE"
			_ev("dish_repaired")
			_msg("Relay Alpha hums back to life. The console can transmit now.")
	elif id == "bridge":
		if bridge_kits > 0:
			bridge_kits -= 1
			world.set_bridge(true)
			_ev("bridge")
			_msg("Cable bridge anchored across the crevasse. The north-west is a short walk now.")
	elif id.begins_with("panel:"):
		_ev("open_panel", {"panel": id.substr(6)})
	elif id == "bunk":
		sleeping = true
		_ev("sleep")
		_msg("You crawl under the blankets. The station keeps watch...")
	elif id.begins_with("window:"):
		var i := int(id.substr(7))
		if int(inv.wire) >= 1:
			inv.wire = int(inv.wire) - 1
			var ws: Dictionary = window_state[i]
			ws.integrity = minf(window_max(), float(ws.integrity) + R.WINDOW_REPAIR)
			ws.breached = false
			_ev("window_patch", {"window": i})


# ======================================================================== UI-facing actions

func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if int(inv.get(k, 0)) < int(cost[k]):
			return false
	return true


func recipe_state(id: String) -> String:
	if not R.RECIPES.has(id):
		return "unknown"
	if id in ["parka", "antenna", "filter", "windows", "generator", "tripflares"] and upgrades.has(id):
		return "owned"
	if id == "bridge" and (world.bridge_placed or bridge_kits > 0):
		return "owned"
	if id == "fuse" and (fuse_installed or fuses > 0):
		return "owned"
	return "ok" if can_afford(R.RECIPES[id].cost) else "short"


func craft(id: String) -> bool:
	if recipe_state(id) != "ok":
		return false
	var cost: Dictionary = R.RECIPES[id].cost
	for k in cost:
		inv[k] = int(inv[k]) - int(cost[k])
	match id:
		"fuse": fuses += 1
		"bridge": bridge_kits += 1
		"flares": flares += 2
		"windows":
			upgrades[id] = true
			for w in window_state:
				w.integrity = float(w.integrity) + (R.WINDOW_MAX_REINFORCED - R.WINDOW_MAX)
		_: upgrades[id] = true
	_ev("craft", {"id": id})
	_msg("Crafted: %s." % R.RECIPES[id].name)
	return true


func set_gen_mode(m: int) -> void:
	gen_mode = clampi(m, 0, 2)
	_ev("gen_mode", {"mode": gen_mode})


func set_split(v: float) -> void:
	heater_split = clampf(v, 0.0, 1.0)


func console_decode(auto: bool = false) -> bool:
	if decode_slot >= 0:
		return false
	for t in tapes:
		if not decoded.has(t):
			if gen_output() <= 0.0 and not auto:
				_msg("The mainframe is dark - the generator is off.")
				return false
			decode_slot = int(t)
			decode_progress = 0.0
			_ev("decode_start", {"slot": decode_slot})
			return true
	return false


func transmit_block_reason() -> String:
	if transmitting:
		return "Transmitting..."
	if decoded.size() < 4:
		return "Cipher incomplete: %d of 4 digits decoded." % decoded.size()
	if not dish_repaired:
		return "Relay Alpha is offline - rewire it in the field."
	if gen_output() <= 0.0:
		return "No generator power."
	if inside != "station":
		return "Must be at the console."
	return ""


func start_transmit() -> bool:
	if transmit_block_reason() != "":
		return false
	transmitting = true
	_ev("transmit_start")
	_msg("Transmitting the evacuation cipher. The broadcast is pure heat to them - hold the wards.")
	return true


func cipher_text() -> String:
	var out := ""
	for i in 4:
		out += (str(cipher[i]) if decoded.has(i) else "_") + (" " if i < 3 else "")
	return out


func is_discovered(id: String) -> bool:
	return discovered.has(id)


# ======================================================================== save / load

static func _v2(v: Vector2) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]


func to_save() -> Dictionary:
	var sig_out: Array = []
	for s in signals:
		sig_out.append({"id": s.id, "name": s.name, "freq": s.freq, "pos": _v2(s.pos), "range": s.range,
			"kind": s.kind, "active": s.active, "pattern": s.pattern})
	var pod_out: Array = []
	for p in pods:
		pod_out.append({"id": p.id, "label": p.label, "pos": _v2(p.pos), "items": p.items, "opened": p.opened, "day": p.day})
	var bear_out: Array = []
	for b in bearings:
		bear_out.append({"sig": b.sig, "from": _v2(b.from), "ang": b.ang, "name": b.name, "kind": b.kind})
	var searched: Array = []
	for l in loot:
		if l.searched:
			searched.append(l.id)
	var wins: Array = []
	for w in window_state:
		wins.append({"integrity": w.integrity, "breached": w.breached})
	return {
		"version": SAVE_VERSION, "seed": run_seed, "mode": mode, "day_length": day_length, "day": day,
		"pos": _v2(pos), "yaw": yaw, "core": core, "battery": battery, "kerosene": kerosene, "flares": flares,
		"inv": inv.duplicate(), "fuses": fuses, "bridge_kits": bridge_kits, "tapes": tapes.duplicate(),
		"decoded": decoded.duplicate(), "logs": logs_found.duplicate(), "upgrades": upgrades.keys(),
		"discovered": discovered.keys(), "bearings": bear_out, "freq": freq, "signals": sig_out,
		"dead_bands": dead_bands.duplicate(), "diesel": diesel, "gen_mode": gen_mode, "heater_split": heater_split,
		"interior": interior, "windows": wins, "dish_repaired": dish_repaired, "dish_searched": dish_searched,
		"fuse_installed": fuse_installed, "hatch_opened": hatch_opened, "bridge_placed": world.bridge_placed,
		"cipher": cipher.duplicate(), "searched": searched, "pods": pod_out, "stats": stats.duplicate(),
		"rng_state": str(rng.state),
	}


## Validate the whole snapshot before touching live state (pattern from walker-loading-serialization).
## Returns "" when valid, otherwise the first problem found.
static func validate_save(d: Dictionary) -> String:
	var num := func(k: String, lo: float, hi: float) -> bool:
		var v = d.get(k)
		return (v is float or v is int) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi
	if int(d.get("version", -1)) != SAVE_VERSION:
		return "version"
	for spec in [["seed", 1, 2147483647], ["day", 1, R.DEMO_DAYS], ["yaw", -10, 10], ["core", R.CORE_COLLAPSE, 40],
			["battery", 0, 100], ["kerosene", 0, 99], ["flares", 0, 99], ["fuses", 0, 9], ["bridge_kits", 0, 9],
			["freq", R.BAND_MIN, R.BAND_MAX], ["diesel", 0, 999], ["gen_mode", 0, 2], ["heater_split", 0, 1],
			["interior", -60, 40]]:
		if not num.call(spec[0], spec[1], spec[2]):
			return String(spec[0])
	if not (d.get("mode") in ["guided", "expert"]) or not (d.get("day_length") in ["standard", "short"]):
		return "settings"
	var p = d.get("pos")
	if not (p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int)):
		return "pos"
	if absf(float(p[0])) > R.MAP_HALF or absf(float(p[1])) > R.MAP_HALF:
		return "pos"
	var inv_d = d.get("inv")
	if not inv_d is Dictionary:
		return "inv"
	for k in ["wire", "tube", "coil", "diesel"]:
		var v = inv_d.get(k)
		if not (v is float or v is int) or float(v) < 0.0 or float(v) > 999.0:
			return "inv"
	for k in ["tapes", "decoded", "cipher"]:
		var a = d.get(k)
		if not a is Array:
			return k
		for v in a:
			if not (v is float or v is int) or int(v) < 0 or int(v) > 9:
				return k
	if (d.cipher as Array).size() != 4:
		return "cipher"
	for k in ["logs", "upgrades", "discovered", "searched", "dead_bands", "bearings", "signals", "pods", "windows"]:
		if not d.get(k) is Array:
			return k
	if (d.windows as Array).size() != 3:
		return "windows"
	for w in d.windows:
		if not w is Dictionary or not (w.get("integrity") is float or w.get("integrity") is int) or not w.get("breached") is bool:
			return "windows"
	for s in d.signals:
		if not s is Dictionary or not s.get("id") is String or not (s.get("freq") is float or s.get("freq") is int):
			return "signals"
		if not s.get("pos") is Array or (s.pos as Array).size() != 2 or not s.get("active") is bool:
			return "signals"
	for pd in d.pods:
		if not pd is Dictionary or not pd.get("id") is String or not pd.get("items") is Dictionary or not pd.get("opened") is bool:
			return "pods"
		if not pd.get("pos") is Array or (pd.pos as Array).size() != 2:
			return "pods"
	for b in d.bearings:
		if not b is Dictionary or not b.get("from") is Array or not (b.get("ang") is float or b.get("ang") is int):
			return "bearings"
	for k in ["dish_repaired", "dish_searched", "fuse_installed", "hatch_opened", "bridge_placed"]:
		if not d.get(k) is bool:
			return k
	if not d.get("stats") is Dictionary or not d.get("rng_state") is String:
		return "stats"
	return ""


func load_save(d: Dictionary) -> bool:
	if validate_save(d) != "":
		return false
	new_game(int(d.seed), String(d.mode), String(d.day_length))
	events = []
	messages = []
	day = int(d.day)
	pos = Vector2(float(d.pos[0]), float(d.pos[1]))
	yaw = float(d.yaw)
	core = float(d.core)
	battery = float(d.battery)
	kerosene = float(d.kerosene)
	flares = int(d.flares)
	inv = {"wire": int(d.inv.wire), "tube": int(d.inv.tube), "coil": int(d.inv.coil), "diesel": float(d.inv.diesel)}
	fuses = int(d.fuses)
	bridge_kits = int(d.bridge_kits)
	tapes = []
	for v in d.tapes:
		tapes.append(int(v))
	decoded = []
	for v in d.decoded:
		decoded.append(int(v))
	logs_found = []
	for v in d.logs:
		logs_found.append(int(v))
	upgrades = {}
	for k in d.upgrades:
		upgrades[String(k)] = true
	discovered = {}
	for k in d.discovered:
		discovered[String(k)] = true
	bearings = []
	for b in d.bearings:
		bearings.append({"sig": String(b.get("sig", "")), "from": Vector2(float(b.from[0]), float(b.from[1])),
			"ang": float(b.ang), "name": String(b.get("name", "")), "kind": String(b.get("kind", ""))})
	freq = float(d.freq)
	signals = []
	for s in d.signals:
		signals.append({"id": String(s.id), "name": String(s.get("name", "")), "freq": float(s.freq),
			"pos": Vector2(float(s.pos[0]), float(s.pos[1])), "range": float(s.get("range", 200.0)),
			"kind": String(s.get("kind", "site")), "active": bool(s.active), "boost": 0.0, "pattern": int(s.get("pattern", 0))})
	dead_bands = []
	for b in d.dead_bands:
		dead_bands.append(float(b))
	diesel = float(d.diesel)
	gen_mode = int(d.gen_mode)
	heater_split = float(d.heater_split)
	interior = float(d.interior)
	for i in 3:
		window_state[i] = {"integrity": float(d.windows[i].integrity), "breached": bool(d.windows[i].breached)}
	dish_repaired = bool(d.dish_repaired)
	dish_searched = bool(d.dish_searched)
	fuse_installed = bool(d.fuse_installed)
	hatch_opened = bool(d.hatch_opened)
	world.set_bridge(bool(d.bridge_placed))
	cipher = []
	for v in d.cipher:
		cipher.append(int(v))
	for l in loot:
		l.searched = (d.searched as Array).has(l.id)
	pods = []
	for pd in d.pods:
		var items := {}
		for k in pd.items:
			items[String(k)] = int(pd.items[k])
		pods.append({"id": String(pd.id), "label": String(pd.get("label", "SUPPLY POD")),
			"pos": Vector2(float(pd.pos[0]), float(pd.pos[1])), "items": items, "opened": bool(pd.opened),
			"day": int(pd.get("day", 1))})
	for k in d.stats:
		stats[String(k)] = int(d.stats[k])
	rng.state = int(String(d.rng_state))
	inside = world.building_at(pos)
	_spawn_field(int(R.FIELD_STALKERS[day - 1][0]))
	_update_radio(0.0, {})
	_msg("Day %d. Dawn over Kestrel Station." % day)
	return true
