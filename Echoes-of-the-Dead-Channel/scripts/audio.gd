class_name AudioRig
extends Node
## All sound effects are synthesised at startup. Loops are mixed from Sim state so the
## soundscape shifts as the dial turns.

const SR := 22050
var loops := {}
var shots := {}
var pool: Array = []
var pool_i := 0
var voice: AudioStreamPlayer
var enabled := true
var heart_t := 0.0
var drip_t := 2.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 5
	_loop("static", _noise_loop(2.0, 0.55, 0.35))
	_loop("hum", _make(2.0, func(t: float) -> float: return 0.32 * sin(TAU * 60 * t) + 0.14 * sin(TAU * 120 * t) + 0.06 * sin(TAU * 180 * t)))
	_loop("whine", _make(1.0, func(t: float) -> float: return 0.3 * sin(TAU * 3150 * t + 3.0 * sin(TAU * 6 * t)) + 0.08 * sin(TAU * 6300 * t)))
	_loop("music", _make(8.0, _radio_music))
	_loop("danger", _make(2.0, func(t: float) -> float: return (0.35 * sin(TAU * 41 * t) + 0.25 * sin(TAU * 43.5 * t) + 0.12 * sin(TAU * 87 * t)) * (0.7 + 0.3 * sin(TAU * 2 * t))))
	_loop("rain", _noise_loop(3.0, 0.16, 0.6))
	_loop("siren", _make(3.0, func(t: float) -> float: return 0.3 * sin(TAU * (520.0 * t - 140.0 / (TAU / 3.0) * cos(TAU * t / 3.0)))))
	shots["step"] = _make(0.16, func(t: float) -> float: return (rng.randf() - 0.5) * 0.7 * exp(-t * 38) + 0.3 * sin(TAU * 90 * t) * exp(-t * 30))
	shots["splash"] = _make(0.42, func(t: float) -> float: return (rng.randf() - 0.5) * 0.85 * exp(-t * 9) * minf(1.0, t * 60))
	shots["drip"] = _make(0.5, func(t: float) -> float: return 0.3 * sin(TAU * (900 + 900 * t) * t) * exp(-t * 13))
	shots["ring"] = _make(2.0, func(t: float) -> float:
		var on := 1.0 if (t < 0.55 or (t > 0.8 and t < 1.35)) else 0.0
		return on * 0.3 * (sin(TAU * 1180 * t) + sin(TAU * 1480 * t)) * (0.5 + 0.5 * signf(sin(TAU * 22 * t))))
	shots["zap"] = _make(0.8, func(t: float) -> float: return ((rng.randf() - 0.5) * 0.8 + 0.3 * signf(sin(TAU * 110 * t))) * exp(-t * 4.5))
	shots["pickup"] = _make(0.45, func(t: float) -> float: return 0.3 * sin(TAU * (660 if t < 0.12 else 990) * t) * exp(-t * 7))
	shots["click"] = _make(0.09, func(t: float) -> float: return (rng.randf() - 0.5) * exp(-t * 90) + 0.4 * sin(TAU * 1400 * t) * exp(-t * 80))
	shots["door"] = _make(1.6, func(t: float) -> float: return (0.4 * sin(TAU * 70 * t) + (rng.randf() - 0.5) * 0.45) * exp(-t * 2.0) * minf(1.0, t * 30))
	shots["screech"] = _make(1.5, func(t: float) -> float: return (0.34 * sin(TAU * (380 + 1400 * t) * t + 5 * sin(TAU * 31 * t)) + (rng.randf() - 0.5) * 0.55) * exp(-t * 2.2) * minf(1.0, t * 25))
	shots["hit"] = _make(0.9, func(t: float) -> float: return (0.75 * sin(TAU * (130 - 70 * t) * t) + (rng.randf() - 0.5) * 0.6) * exp(-t * 4.5))
	shots["emp"] = _make(2.0, func(t: float) -> float: return (0.6 * sin(TAU * (240 - 90 * t) * t) + (rng.randf() - 0.5) * 0.7) * exp(-t * 2.0))
	shots["power"] = _make(2.4, func(t: float) -> float: return 0.34 * sin(TAU * (50 + 75 * t) * t) * minf(1.0, t * 3) * exp(-maxf(0.0, t - 1.4) * 2.5))
	shots["bad"] = _make(0.55, func(t: float) -> float: return 0.3 * signf(sin(TAU * 140 * t)) * exp(-t * 6))
	shots["thunder"] = _make(3.5, func(t: float) -> float: return (rng.randf() - 0.5) * 1.1 * exp(-t * 1.3) * (0.55 + 0.45 * sin(TAU * 3.3 * t)) * minf(1.0, t * 12))
	shots["exposed"] = _make(1.8, func(t: float) -> float: return (0.3 * sin(TAU * (900 - 380 * t) * t) + 0.2 * sin(TAU * (1350 - 560 * t) * t)) * exp(-t * 1.9))
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	voice = AudioStreamPlayer.new()
	voice.volume_db = -2.0
	add_child(voice)

func _radio_music(t: float) -> float:
	# A slow, detuned waltz that sounds like it is coming from another room.
	var chords := [[220.0, 261.6, 329.6], [196.0, 246.9, 293.7], [174.6, 220.0, 261.6], [164.8, 207.7, 246.9]]
	var c: Array = chords[int(t / 2.0) % 4]
	var lt := fmod(t, 2.0)
	var env := minf(1.0, lt * 6.0) * exp(-lt * 0.9)
	var v := 0.0
	for f in c:
		v += sin(TAU * f * t + 1.8 * sin(TAU * 0.6 * t)) * 0.1
	return v * env

func _make(secs: float, f: Callable) -> AudioStreamWAV:
	var n := int(secs * SR)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(f.call(float(i) / SR), -1.0, 1.0) * 32000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.data = data
	return s

func _noise_loop(secs: float, amp: float, smooth: float) -> AudioStreamWAV:
	var state := [0.0]
	return _make(secs, func(_t: float) -> float:
		state[0] = lerpf(rng.randf() - 0.5, state[0], smooth)
		return state[0] * amp * 2.0)

func _loop(name_: String, s: AudioStreamWAV) -> void:
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = s.data.size() / 2
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	p.play()
	loops[name_] = {"p": p, "v": 0.0}

func play(name_: String, vol := 1.0, pitch := 1.0) -> void:
	if not enabled or not shots.has(name_) or vol <= 0.01:
		return
	var p: AudioStreamPlayer = pool[pool_i]
	pool_i = (pool_i + 1) % pool.size()
	p.stream = shots[name_]
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.5))
	p.pitch_scale = pitch
	p.play()

func play_log(id: int) -> float:
	var path := "res://audio/reel_%d.ogg" % id
	if not ResourceLoader.exists(path):
		return 9.0
	var st: AudioStream = load(path)
	voice.stream = st
	voice.play()
	return st.get_length() + 1.0

func stop_log() -> void:
	voice.stop()

func _set_loop(name_: String, target: float, delta: float, pitch := 1.0) -> void:
	var L: Dictionary = loops[name_]
	L.v = lerpf(L.v, target if enabled else 0.0, 1.0 - exp(-5.0 * delta))
	var p: AudioStreamPlayer = L.p
	p.volume_db = linear_to_db(maxf(L.v, 0.0001))
	p.pitch_scale = pitch

func update(delta: float, sim: Sim, playing: bool) -> void:
	if not playing or sim == null:
		_set_loop("static", 0.05, delta)
		_set_loop("hum", 0.10, delta)
		_set_loop("music", 0.22, delta)
		_set_loop("whine", 0.0, delta)
		_set_loop("danger", 0.0, delta)
		_set_loop("rain", 0.0, delta)
		_set_loop("siren", 0.0, delta)
		return
	var live := sim.tuner_live()
	var t := (sim.dial - 88.0) / 20.0
	var sig := maxf(sim.signal_loot, sim.danger)
	_set_loop("static", (0.05 + 0.3 * sig) if live else 0.01, delta, 0.75 + t * 0.6)
	_set_loop("hum", 0.11, delta)
	var between := 0.5 + 0.5 * sin(sim.dial * 2.1)
	_set_loop("music", (0.20 * between * (1.0 - sim.danger)) if live else 0.0, delta, 0.8 + t * 0.45)
	_set_loop("whine", 0.13 if sim.gain else 0.0, delta)
	_set_loop("danger", sim.danger * 0.5 if live or sim.in_fog else 0.0, delta, 1.0 + sim.danger * 0.25)
	_set_loop("rain", 0.3 if sim.lvl.outdoor else 0.0, delta)
	_set_loop("siren", 0.16 if (sim.warned and not sim.surge) or (sim.surge and sim.surge_t < 8.0) else 0.0, delta)
	if sim.danger > 0.3:
		heart_t -= delta
		if heart_t <= 0.0:
			heart_t = lerpf(1.1, 0.48, sim.danger)
			play("step", 0.28, 0.5)
	if not sim.lvl.outdoor:
		drip_t -= delta
		if drip_t <= 0.0:
			drip_t = rng.randf_range(1.5, 5.0)
			play("drip", 0.3, rng.randf_range(0.8, 1.3))
