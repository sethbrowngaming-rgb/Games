extends Node
## Every sound is synthesised at start-up. No audio files.

const R = preload("res://scripts/rules.gd")
const SimC = preload("res://scripts/sim.gd")
const RATE := 22050

var streams := {}
var pool: Array = []
var loops := {}
var rng := RandomNumberGenerator.new()
var drip_t := 3.0
var creak_t := 9.0
var master_db := 0.0
var sfx_on := true
var heart_t := 0.0
var ready_done := false


func _ready() -> void:
	rng.seed = 7
	generate_all()
	for i in range(14):
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	for nm in ["thrust", "ambient", "threat", "stalk", "claw", "alarm", "vent"]:
		var p2 := AudioStreamPlayer.new()
		p2.stream = streams[nm]
		p2.volume_db = -80.0
		add_child(p2)
		loops[nm] = p2
		p2.play()
	ready_done = true


# ----------------------------------------------------------------- synthesis
func _wav(samples: PackedFloat32Array, loop: bool = false, gain: float = 0.9) -> AudioStreamWAV:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	var k := gain / peak
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _buf(seconds: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(RATE * seconds))
	return a


func _echo(s: PackedFloat32Array, delay_s: float, amp: float, taps: int) -> PackedFloat32Array:
	var out := s.duplicate()
	var d := int(RATE * delay_s)
	for k in range(1, taps + 1):
		var off := d * k
		var a := amp / float(k)
		for i in range(s.size() - off):
			out[i + off] += s[i] * a
	return out


func generate_all() -> void:
	# --- wide ping: deep falling sweep with canyon echoes
	var n := int(RATE * 3.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in range(int(RATE * 1.6)):
		var t := float(i) / RATE
		ph += TAU * (36.0 + 150.0 * exp(-t * 3.4)) / RATE
		var env := (1.0 - exp(-t * 90.0)) * exp(-t * 1.9)
		s[i] = (sin(ph) * 0.8 + sin(ph * 2.0) * 0.25 * exp(-t * 3.0)) * env
	streams["ping_wide"] = _wav(_echo(s, 0.31, 0.5, 3))
	# --- narrow ping: tiny high chirp
	var a := _buf(0.5)
	ph = 0.0
	for i in range(a.size()):
		var t2 := float(i) / RATE
		ph += TAU * (2300.0 + 700.0 * minf(t2 / 0.1, 1.0)) / RATE
		a[i] = sin(ph) * (1.0 - exp(-t2 * 400.0)) * exp(-t2 * 16.0) * 0.6
	streams["ping_narrow"] = _wav(_echo(a, 0.12, 0.35, 2), false, 0.45)
	# --- ping fail: dull click
	a = _buf(0.12)
	for i in range(a.size()):
		var t3 := float(i) / RATE
		a[i] = sin(TAU * 120.0 * t3) * exp(-t3 * 45.0) + (rng.randf() - 0.5) * 0.3 * exp(-t3 * 80.0)
	streams["fail"] = _wav(a, false, 0.6)
	# --- thruster loop (2 s, whole cycles)
	a = _buf(2.0)
	var lp := 0.0
	for i in range(a.size()):
		var t4 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.12 - lp * 0.03
		a[i] = lp * 3.0 + sin(TAU * 62.0 * t4) * 0.45 + sin(TAU * 124.0 * t4) * 0.18 + sin(TAU * 31.0 * t4) * 0.2
	streams["thrust"] = _wav(a, true, 0.8)
	# --- ambient drone loop (8 s, whole cycles)
	a = _buf(8.0)
	lp = 0.0
	for i in range(a.size()):
		var t5 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.05 - lp * 0.01
		a[i] = sin(TAU * 41.0 * t5) * 0.35 + sin(TAU * 61.5 * t5) * 0.25 * (0.6 + 0.4 * sin(TAU * 0.25 * t5)) + sin(TAU * 20.5 * t5) * 0.3 + lp * 2.0
	streams["ambient"] = _wav(a, true, 0.5)
	# --- drip
	a = _buf(0.35)
	ph = 0.0
	for i in range(a.size()):
		var t6 := float(i) / RATE
		ph += TAU * (1500.0 * exp(-t6 * 8.0) + 500.0) / RATE
		a[i] = sin(ph) * (1.0 - exp(-t6 * 600.0)) * exp(-t6 * 22.0)
	streams["drip"] = _wav(_echo(a, 0.09, 0.3, 2), false, 0.5)
	# --- hull creak
	a = _buf(1.9)
	ph = 0.0
	var ph2 := 0.0
	for i in range(a.size()):
		var t7 := float(i) / RATE
		var f := 82.0 + 40.0 * sin(t7 * 1.7) + 22.0 * t7
		ph += TAU * f / RATE
		ph2 += TAU * f * 1.51 / RATE
		var saw := fmod(ph / TAU, 1.0) * 2.0 - 1.0
		var saw2 := fmod(ph2 / TAU, 1.0) * 2.0 - 1.0
		var env2 := sin(PI * t7 / 1.9)
		a[i] = (saw * 0.4 + saw2 * 0.25) * env2 * (0.6 + 0.4 * sin(t7 * 31.0))
	streams["creak"] = _wav(a, false, 0.55)
	# --- breaker clunk and big lever
	a = _buf(0.22)
	for i in range(a.size()):
		var t8 := float(i) / RATE
		a[i] = sin(TAU * 95.0 * t8) * exp(-t8 * 28.0) + (rng.randf() - 0.5) * 0.9 * exp(-t8 * 90.0)
	streams["breaker"] = _wav(a, false, 0.85)
	a = _buf(0.7)
	for i in range(a.size()):
		var t9 := float(i) / RATE
		a[i] = sin(TAU * 52.0 * t9) * exp(-t9 * 9.0) + (rng.randf() - 0.5) * 0.7 * exp(-t9 * 40.0) + sin(TAU * 180.0 * t9) * 0.3 * exp(-t9 * 25.0)
	streams["lever"] = _wav(a, false, 0.9)
	# --- claw hydraulics loop and clack
	a = _buf(0.8)
	lp = 0.0
	for i in range(a.size()):
		var t10 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.25 - lp * 0.25
		a[i] = sin(TAU * 250.0 * t10) * 0.25 + sin(TAU * 375.0 * t10) * 0.12 + lp * 0.7
	streams["claw"] = _wav(a, true, 0.5)
	a = _buf(0.5)
	for i in range(a.size()):
		var t11 := float(i) / RATE
		var c1 := sin(TAU * 700.0 * t11) * exp(-t11 * 60.0)
		var t12 := maxf(0.0, t11 - 0.14)
		var c2 := sin(TAU * 520.0 * t12) * exp(-t12 * 50.0) * (1.0 if t11 > 0.14 else 0.0)
		a[i] = c1 + c2 + (rng.randf() - 0.5) * 0.3 * exp(-t11 * 100.0)
	streams["clack"] = _wav(a, false, 0.8)
	# --- patch foam hiss
	a = _buf(0.9)
	for i in range(a.size()):
		var t13 := float(i) / RATE
		a[i] = (rng.randf() - 0.5) * (1.0 - exp(-t13 * 30.0)) * exp(-t13 * 3.0)
	streams["foam"] = _wav(a, false, 0.55)
	# --- Echo-Eater growl and teeth
	a = _buf(2.2)
	ph = 0.0
	lp = 0.0
	for i in range(a.size()):
		var t14 := float(i) / RATE
		var f2 := 48.0 + 22.0 * sin(t14 * 5.0) + 10.0 * sin(t14 * 1.3)
		ph += TAU * f2 / RATE
		lp += (rng.randf() - 0.5) * 0.2 - lp * 0.12
		var env3 := sin(PI * t14 / 2.2)
		a[i] = (sin(ph) * 0.6 + sin(ph * 2.0) * 0.35 + (fmod(ph / TAU, 1.0) * 2.0 - 1.0) * 0.25 + lp) * env3
	streams["growl"] = _wav(a, false, 0.8)
	a = _buf(0.9)
	for k in range(5):
		var st := int(RATE * (0.04 + float(k) * 0.14 + rng.randf() * 0.02))
		for i in range(int(RATE * 0.05)):
			if st + i < a.size():
				var tt := float(i) / RATE
				a[st + i] += (sin(TAU * (1800.0 + 300.0 * k) * tt) * 0.6 + (rng.randf() - 0.5) * 0.5) * exp(-tt * 120.0)
	streams["teeth"] = _wav(a, false, 0.7)
	# --- bite / crunch
	a = _buf(1.1)
	for i in range(a.size()):
		var t15 := float(i) / RATE
		a[i] = sin(TAU * 58.0 * t15) * exp(-t15 * 6.0) + (rng.randf() - 0.5) * 1.0 * exp(-t15 * 14.0) + sin(TAU * 330.0 * t15) * 0.35 * exp(-t15 * 18.0)
	streams["bite"] = _wav(a, false, 0.95)
	a = _buf(0.5)
	for i in range(a.size()):
		var t16 := float(i) / RATE
		a[i] = sin(TAU * 70.0 * t16) * exp(-t16 * 10.0) + (rng.randf() - 0.5) * 0.8 * exp(-t16 * 25.0)
	streams["scrape"] = _wav(a, false, 0.8)
	# --- alarm loop (two-tone)
	a = _buf(1.0)
	for i in range(a.size()):
		var t17 := float(i) / RATE
		var f3 := 880.0 if fmod(t17, 0.5) < 0.25 else 660.0
		a[i] = sin(TAU * f3 * t17) * (0.7 if fmod(t17, 0.25) < 0.2 else 0.0)
	streams["alarm"] = _wav(a, true, 0.35)
	# --- EMP crackle
	a = _buf(1.3)
	for i in range(a.size()):
		var t18 := float(i) / RATE
		var imp := 1.0 if rng.randf() < 0.012 else 0.0
		a[i] = imp * (rng.randf() - 0.5) * 2.0 * exp(-t18 * 1.5) + sin(TAU * 1200.0 * t18) * 0.1 * exp(-t18 * 7.0)
	streams["emp"] = _wav(_echo(a, 0.05, 0.4, 2), false, 0.9)
	# --- emergency blow
	a = _buf(3.0)
	lp = 0.0
	for i in range(a.size()):
		var t19 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.6 - lp * 0.1
		a[i] = lp * (1.0 - exp(-t19 * 8.0)) * exp(-t19 * 0.9) + sin(TAU * 70.0 * t19) * 0.2 * exp(-t19 * 1.4)
	streams["blow"] = _wav(a, false, 0.95)
	# --- decoy launch + tick
	a = _buf(0.5)
	for i in range(a.size()):
		var t20 := float(i) / RATE
		a[i] = (rng.randf() - 0.5) * exp(-t20 * 12.0) + sin(TAU * 140.0 * t20) * exp(-t20 * 14.0)
	streams["decoy"] = _wav(a, false, 0.7)
	a = _buf(0.12)
	for i in range(a.size()):
		var t21 := float(i) / RATE
		a[i] = sin(TAU * 1900.0 * t21) * exp(-t21 * 70.0)
	streams["tick"] = _wav(a, false, 0.6)
	# --- tremor rumble
	a = _buf(4.0)
	lp = 0.0
	for i in range(a.size()):
		var t22 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.2 - lp * 0.05
		a[i] = (lp * 2.0 + sin(TAU * 34.0 * t22) * 0.5) * sin(PI * t22 / 4.0)
	streams["tremor"] = _wav(a, false, 0.95)
	# --- power down sweep
	a = _buf(1.2)
	ph = 0.0
	for i in range(a.size()):
		var t23 := float(i) / RATE
		ph += TAU * (420.0 * exp(-t23 * 3.5) + 30.0) / RATE
		a[i] = sin(ph) * exp(-t23 * 2.2)
	streams["powerdown"] = _wav(a, false, 0.7)
	# --- surface chime (major chord) and debrief sting
	a = _buf(2.6)
	for i in range(a.size()):
		var t24 := float(i) / RATE
		a[i] = (sin(TAU * 523.25 * t24) + sin(TAU * 659.25 * t24) * 0.8 + sin(TAU * 783.99 * t24) * 0.7 + sin(TAU * 1046.5 * t24) * 0.3) * exp(-t24 * 1.6) * (1.0 - exp(-t24 * 60.0))
	streams["chime"] = _wav(a, false, 0.6)
	a = _buf(1.8)
	for i in range(a.size()):
		var t25 := float(i) / RATE
		a[i] = (sin(TAU * 196.0 * t25) + sin(TAU * 233.08 * t25) * 0.8 + sin(TAU * 293.66 * t25) * 0.5) * exp(-t25 * 1.5) * (1.0 - exp(-t25 * 40.0))
	streams["sad"] = _wav(a, false, 0.6)
	# --- UI click and confirm
	a = _buf(0.08)
	for i in range(a.size()):
		var t26 := float(i) / RATE
		a[i] = sin(TAU * 900.0 * t26) * exp(-t26 * 70.0)
	streams["ui"] = _wav(a, false, 0.5)
	a = _buf(0.35)
	for i in range(a.size()):
		var t27 := float(i) / RATE
		a[i] = (sin(TAU * 660.0 * t27) + sin(TAU * 990.0 * t27) * 0.5) * exp(-t27 * 10.0)
	streams["confirm"] = _wav(a, false, 0.5)
	# --- threat rumble loop (eel nearby) and stalker grind loop
	a = _buf(3.0)
	lp = 0.0
	for i in range(a.size()):
		var t28 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.15 - lp * 0.04
		a[i] = sin(TAU * 43.0 * t28) * 0.5 * (0.5 + 0.5 * sin(TAU * 2.0 * t28)) + lp * 1.5 + sin(TAU * 86.0 * t28) * 0.15
	streams["threat"] = _wav(a, true, 0.85)
	a = _buf(3.0)
	lp = 0.0
	for i in range(a.size()):
		var t29 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.4 - lp * 0.2
		var gate := 1.0 if fmod(t29 * 3.0, 1.0) < 0.5 else 0.45
		a[i] = (lp * 1.2 + sin(TAU * 29.0 * t29) * 0.5) * gate
	streams["stalk"] = _wav(a, true, 0.85)
	a = _buf(2.0)
	lp = 0.0
	for i in range(a.size()):
		var t30 := float(i) / RATE
		lp += (rng.randf() - 0.5) * 0.3 - lp * 0.08
		a[i] = lp * 1.2 + sin(TAU * 55.0 * t30) * 0.3
	streams["vent"] = _wav(a, true, 0.6)


# ----------------------------------------------------------------- playback
func play(nm: String, vol: float = 0.0, pitch: float = 1.0) -> void:
	if not sfx_on or not streams.has(nm):
		return
	for p in pool:
		var pl: AudioStreamPlayer = p
		if not pl.playing:
			pl.stream = streams[nm]
			pl.volume_db = vol + master_db
			pl.pitch_scale = pitch
			pl.play()
			return
	var first: AudioStreamPlayer = pool[0]
	first.stream = streams[nm]
	first.volume_db = vol + master_db
	first.pitch_scale = pitch
	first.play()


func set_loop(nm: String, vol: float, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = loops[nm]
	p.volume_db = (vol + master_db) if sfx_on else -80.0
	p.pitch_scale = pitch


func dist_vol(d: float, base: float = -3.0) -> float:
	return clampf(base - d * 0.1, -45.0, 0.0)


func silence_loops() -> void:
	for nm in loops:
		set_loop(nm, -80.0)


# ----------------------------------------------------------------- game hooks
func handle(e: Dictionary, sim: SimC) -> void:
	match String(e["t"]):
		"ping":
			play("ping_wide" if e["wide"] else "ping_narrow", -2.0 if e["wide"] else -6.0)
		"ping_fail":
			play("fail", -6.0)
		"mode", "breaker":
			play("breaker", -4.0)
			if e.get("i", 0) == -1:
				play("lever", -2.0)
		"claw_start":
			play("clack", -8.0)
		"claw_done":
			play("lever", -8.0)
		"grabbed":
			play("clack", -2.0)
			play("lever", -6.0, 1.4)
		"claw_stop", "claw_miss":
			play("fail", -6.0)
		"decoy":
			play("decoy", -2.0)
		"decoy_tick":
			var dd: float = (e["pos"] as Vector3).distance_to(sim.pos)
			play("tick", dist_vol(dd, -6.0), 1.0 + 0.1 * sin(dd))
		"foam":
			play("foam", -2.0)
		"blow":
			play("blow", 0.0)
		"hit":
			play("bite", -3.0 if e["src"] == "eel" or e["src"] == "stalker" else -8.0, 1.0 if e["src"] != "rock" else 1.3)
		"scrape":
			play("scrape", clampf(-14.0 + float(e["v"]) * 3.0, -14.0, -2.0), 0.9 + rng.randf() * 0.3)
		"growl":
			play("growl", dist_vol(sim.pos.distance_to(e["pos"]), -4.0))
		"bite", "snap":
			play("growl", -2.0, 0.8)
		"glide":
			play("teeth", -6.0, 0.75)
			play("growl", -12.0, 0.6)
		"emp":
			play("emp", -1.0)
		"tremor":
			play("tremor", 0.0)
		"creak":
			play("creak", -4.0, 0.85 + rng.randf() * 0.3)
		"blackout":
			play("powerdown", -2.0)
		"stalker_alert":
			play("alarm_hit", -2.0) if streams.has("alarm_hit") else play("lever", -2.0, 0.6)
		"finished":
			play("chime" if e["result"] == "surfaced" else "sad", -2.0)


func update(sim: SimC, dt: float) -> void:
	if not ready_done:
		return
	var thr_on: bool = sim.power_on(0)
	var tv: float = absf(sim.thrust)
	set_loop("thrust", -80.0 if (not thr_on or tv < 0.03) else lerpf(-26.0, -8.0, tv), 0.85 + tv * 0.35)
	set_loop("ambient", -22.0 - clampf(sim.depth() * 0.03, 0.0, 6.0), 1.0)
	# nearby threats
	var best_eel := 9999.0
	for e in sim.eels:
		best_eel = minf(best_eel, sim.pos.distance_to(e["pos"]))
	set_loop("threat", -80.0 if best_eel > 60.0 else lerpf(-8.0, -42.0, clampf((best_eel - 8.0) / 52.0, 0.0, 1.0)), 1.0 - clampf(best_eel / 200.0, 0.0, 0.2))
	var best_st := 9999.0
	for s in sim.stalkers:
		best_st = minf(best_st, sim.pos.distance_to(s["pos"]))
	set_loop("stalk", -80.0 if best_st > 55.0 else lerpf(-8.0, -42.0, clampf((best_st - 8.0) / 47.0, 0.0, 1.0)), 1.0)
	set_loop("claw", -14.0 if sim.claw["active"] else -80.0, 1.0 if sim.claw["phase"] != "pry" else 0.7)
	var low_air: bool = sim.oxygen < 18.0 or sim.hull < 22.0 or sim.battery < 12.0
	set_loop("alarm", -22.0 if (low_air and not sim.finished) else -80.0, 1.0)
	var near_vent := false
	for v in sim.world.vents:
		if Vector2(sim.pos.x - float(v["x"]), sim.pos.z - float(v["z"])).length() < 40.0:
			near_vent = true
	set_loop("vent", -24.0 if near_vent else -80.0, 1.0)
	drip_t -= dt
	if drip_t <= 0.0:
		drip_t = rng.randf_range(2.5, 7.0)
		play("drip", -12.0, rng.randf_range(0.8, 1.3))
	creak_t -= dt
	if creak_t <= 0.0:
		creak_t = rng.randf_range(8.0, 18.0)
		play("creak", -16.0, rng.randf_range(0.7, 1.0))
