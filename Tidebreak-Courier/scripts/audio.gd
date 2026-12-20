extends Node
## All sound is synthesized at start-up: wind, sea, creaks, bells, pump, flares and a calm pad theme.

const RATE := 22050

var streams: Dictionary = {}
var wind_p: AudioStreamPlayer
var wave_p: AudioStreamPlayer
var rumble_p: AudioStreamPlayer
var music_p: AudioStreamPlayer
var sfx_pool: Array = []
var sfx_i: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var creak_cd: float = 2.0
var pump_cd: float = 0.0
var gust_cd: float = 0.0
var muted: bool = false
var music_vol: float = 0.0
var music_target: float = 0.65
var ready_ok: bool = false
var last_slam: float = 0.0
var last_heel_a: float = 0.0
var sfx_scale: float = 1.0

func _ready() -> void:
	rng.seed = 2024
	_build_streams()
	wind_p = _loop_player("wind", -80.0)
	wave_p = _loop_player("waves", -80.0)
	rumble_p = _loop_player("rumble", -80.0)
	music_p = _loop_player("music", -80.0)
	for i in range(10):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		sfx_pool.append(p)
	ready_ok = true

func _loop_player(key: String, db: float) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.stream = streams[key]
	p.volume_db = db
	add_child(p)
	p.play()
	return p

# ------------------------------------------------------------------ synthesis

func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w: AudioStreamWAV = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

func _noise_loop(seconds: float, lp_a: float, lp_b: float, gain: float, wob: float) -> PackedFloat32Array:
	var n: int = int(seconds * RATE)
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(n)
	for i in range(n):
		raw[i] = rng.randf_range(-1.0, 1.0)
	# two-pass circular smoothing so the loop point is seamless
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var y1: float = 0.0
	var y2: float = 0.0
	for pass_i in range(2):
		for i in range(n):
			y1 += (raw[i] - y1) * lp_a
			y2 += (y1 - y2) * lp_b
			if pass_i == 1:
				var t: float = float(i) / float(n)
				var m: float = 1.0 + wob * sin(TAU * t * 3.0) * 0.5 + wob * 0.5 * sin(TAU * t * 5.0 + 1.0)
				out[i] = y2 * gain * m
	return out

func _env_noise(seconds: float, lp: float, attack: float, decay_pow: float, gain: float) -> PackedFloat32Array:
	var n: int = int(seconds * RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var y: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(n)
		var e: float = minf(t / maxf(attack, 0.001), 1.0) * pow(1.0 - t, decay_pow)
		y += (rng.randf_range(-1.0, 1.0) - y) * lp
		out[i] = y * e * gain
	return out

func _tone(freq: float, seconds: float, decay: float, gain: float, partials: Array = [1.0]) -> PackedFloat32Array:
	var n: int = int(seconds * RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t: float = float(i) / float(RATE)
		var e: float = exp(-t * decay) * minf(t / 0.004, 1.0)
		var s: float = 0.0
		for k in range(partials.size()):
			s += float(partials[k]) * sin(TAU * freq * float(k + 1) * t)
		out[i] = s * e * gain
	return out

func _mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, at_s: float) -> void:
	var off: int = int(at_s * RATE)
	for i in range(src.size()):
		if off + i < dst.size():
			dst[off + i] += src[i]

func _silence(seconds: float) -> PackedFloat32Array:
	var a: PackedFloat32Array = PackedFloat32Array()
	a.resize(int(seconds * RATE))
	return a

func _build_streams() -> void:
	streams["wind"] = _wav(_noise_loop(5.0, 0.07, 0.12, 5.2, 0.55), true)
	streams["waves"] = _wav(_noise_loop(7.0, 0.035, 0.05, 9.0, 0.9), true)
	streams["rumble"] = _wav(_noise_loop(4.0, 0.012, 0.02, 16.0, 0.5), true)
	streams["music"] = _wav(_make_pad(), true)
	# one-shots
	var bell: PackedFloat32Array = _silence(2.4)
	_mix_into(bell, _tone(660.0, 2.3, 1.7, 0.34, [1.0, 0.45, 0.22, 0.12]), 0.0)
	_mix_into(bell, _tone(990.0, 1.4, 2.6, 0.12, [1.0, 0.3]), 0.0)
	streams["bell"] = _wav(bell, false)
	var thud: PackedFloat32Array = _tone(62.0, 0.42, 9.0, 0.9, [1.0, 0.4])
	_mix_into(thud, _env_noise(0.25, 0.10, 0.01, 3.0, 1.2), 0.0)
	streams["thud"] = _wav(thud, false)
	streams["splash"] = _wav(_env_noise(0.9, 0.34, 0.03, 2.2, 1.7), false)
	streams["spray"] = _wav(_env_noise(0.5, 0.5, 0.02, 2.0, 1.0), false)
	var creak: PackedFloat32Array = PackedFloat32Array()
	creak.resize(int(0.7 * RATE))
	var ph: float = 0.0
	for i in range(creak.size()):
		var t: float = float(i) / float(RATE)
		var f: float = 150.0 + 80.0 * sin(t * 9.0) + 60.0 * t
		ph += f / float(RATE)
		var saw: float = fposmod(ph, 1.0) * 2.0 - 1.0
		creak[i] = saw * sin(PI * t / 0.7) * 0.26 * (0.6 + 0.4 * sin(t * 53.0))
	streams["creak"] = _wav(creak, false)
	var pump: PackedFloat32Array = _silence(0.5)
	_mix_into(pump, _env_noise(0.22, 0.2, 0.05, 1.6, 1.0), 0.0)
	_mix_into(pump, _tone(95.0, 0.3, 11.0, 0.5), 0.2)
	streams["pump"] = _wav(pump, false)
	var patch: PackedFloat32Array = _silence(0.8)
	for k in range(3):
		_mix_into(patch, _tone(880.0 + 90.0 * float(k), 0.12, 30.0, 0.45, [1.0, 0.5]), 0.18 * float(k))
	streams["patch"] = _wav(patch, false)
	var flare: PackedFloat32Array = _env_noise(1.6, 0.38, 0.12, 1.4, 1.2)
	_mix_into(flare, _env_noise(0.25, 0.7, 0.02, 3.0, 0.9), 0.0)
	streams["flare"] = _wav(flare, false)
	var snap: PackedFloat32Array = _env_noise(0.1, 0.8, 0.01, 4.0, 1.2)
	_mix_into(snap, _tone(260.0, 0.1, 40.0, 0.7), 0.0)
	streams["snap"] = _wav(snap, false)
	var chime: PackedFloat32Array = _silence(1.3)
	var notes: Array = [659.3, 784.0, 987.8]
	for k in range(3):
		_mix_into(chime, _tone(float(notes[k]), 0.9, 4.0, 0.24, [1.0, 0.3]), 0.09 * float(k))
	streams["chime"] = _wav(chime, false)
	streams["ui"] = _wav(_tone(520.0, 0.07, 40.0, 0.5, [1.0, 0.5]), false)
	var gust: PackedFloat32Array = _env_noise(1.6, 0.1, 0.4, 1.0, 2.2)
	streams["gust"] = _wav(gust, false)
	var horn: PackedFloat32Array = _silence(2.2)
	_mix_into(horn, _tone(98.0, 1.9, 1.2, 0.5, [1.0, 0.6, 0.35]), 0.0)
	_mix_into(horn, _tone(147.0, 1.9, 1.2, 0.25, [1.0, 0.4]), 0.0)
	streams["horn"] = _wav(horn, false)
	var win: PackedFloat32Array = _silence(2.2)
	var wn: Array = [523.3, 659.3, 784.0, 1046.5]
	for k in range(4):
		_mix_into(win, _tone(float(wn[k]), 1.3, 3.0, 0.3, [1.0, 0.35, 0.15]), 0.14 * float(k))
	streams["win"] = _wav(win, false)
	var fail: PackedFloat32Array = _silence(2.4)
	var fn: Array = [392.0, 330.0, 262.0, 196.0]
	for k in range(4):
		_mix_into(fail, _tone(float(fn[k]), 1.2, 3.0, 0.3, [1.0, 0.4]), 0.28 * float(k))
	streams["fail"] = _wav(fail, false)
	var gull: PackedFloat32Array = PackedFloat32Array()
	gull.resize(int(0.6 * RATE))
	var gph: float = 0.0
	for i in range(gull.size()):
		var t2: float = float(i) / float(RATE)
		var gf: float = 1500.0 + 700.0 * sin(t2 * 7.0 + 2.0 * sin(t2 * 25.0)) - 600.0 * t2
		gph += gf / float(RATE)
		gull[i] = sin(TAU * gph) * sin(PI * t2 / 0.6) * 0.18
	streams["gull"] = _wav(gull, false)

func _make_pad() -> PackedFloat32Array:
	# 16 s loop: Am - F - C - G, soft pad with a plucked arpeggio on top
	var secs: float = 16.0
	var n: int = int(secs * RATE)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var chords: Array = [
		[110.0, 164.8, 220.0, 261.6, 329.6],
		[87.3, 130.8, 174.6, 220.0, 261.6],
		[130.8, 196.0, 261.6, 329.6, 392.0],
		[98.0, 146.8, 196.0, 246.9, 293.7],
	]
	var seg: float = secs / 4.0
	for ci in range(4):
		var ch: Array = chords[ci]
		var start: int = int(float(ci) * seg * RATE)
		var len: int = int(seg * RATE)
		for k in range(ch.size()):
			var f: float = float(ch[k])
			var amp: float = 0.07 if k < 2 else 0.04
			for i in range(len):
				var t: float = float(i) / float(RATE)
				var env: float = minf(t / 0.9, 1.0) * minf((seg - t) / 0.9, 1.0)
				var idx: int = (start + i) % n
				out[idx] += (sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.003 * t)) * env * amp
	# plucked arpeggio
	var step: float = seg / 8.0
	var pat: Array = [0, 2, 3, 4, 3, 2, 3, 1]
	for ci in range(4):
		var ch2: Array = chords[ci]
		for k in range(8):
			var f2: float = float(ch2[int(pat[k])]) * 2.0
			var tstart: float = float(ci) * seg + float(k) * step
			var pl: PackedFloat32Array = _tone(f2, 0.8, 4.2, 0.10, [1.0, 0.25])
			var off: int = int(tstart * RATE)
			for i in range(pl.size()):
				out[(off + i) % n] += pl[i]
	return out

# ------------------------------------------------------------------ playback

func sfx(name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not ready_ok or muted or not streams.has(name):
		return
	var p: AudioStreamPlayer = sfx_pool[sfx_i % sfx_pool.size()]
	sfx_i += 1
	p.stream = streams[name]
	p.volume_db = db + linear_to_db(sfx_scale)
	p.pitch_scale = pitch
	p.play()

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)

func music(on: bool, vol: float = 0.65) -> void:
	music_target = vol if on else 0.0

func handle_event(kind: String) -> void:
	match kind:
		"dock":
			sfx("bell", -2.0)
		"chain", "upgrade", "repair":
			sfx("chime", -4.0)
		"squall":
			sfx("gust", -6.0)
		"shift", "slam":
			sfx("thud", -3.0, rng.randf_range(0.9, 1.1))
		"bump":
			sfx("thud", -1.0, rng.randf_range(0.7, 0.95))
		"leak":
			sfx("splash", -4.0, 0.8)
		"crab":
			sfx("snap", -2.0)
		"fail":
			sfx("fail", -2.0)
		"salvage":
			sfx("chime", -3.0, 1.2)
		"flare":
			sfx("flare", -2.0)
		"fog":
			sfx("horn", -8.0)

func update(dt: float, sim, active: bool) -> void:
	if not ready_ok:
		return
	music_vol = move_toward(music_vol, music_target, dt * 0.35)
	music_p.volume_db = linear_to_db(maxf(music_vol * 0.42, 0.0001)) if not muted else -80.0
	if not active or sim.mode == "port" or sim.mode == "result":
		# harbor ambience: gentle waves, light breeze
		wind_p.volume_db = linear_to_db(0.10)
		wave_p.volume_db = linear_to_db(0.26)
		rumble_p.volume_db = -80.0
		gust_cd -= dt
		if gust_cd <= 0.0:
			gust_cd = rng.randf_range(5.0, 11.0)
			sfx("gull", -9.0, rng.randf_range(0.85, 1.2))
		return
	var wspd: float = sim.wind_here.length()
	var sk: float = sim.squall_k_here
	var wv: float = clampf(wspd / 13.0, 0.0, 1.0)
	wind_p.volume_db = linear_to_db(0.07 + 0.55 * wv * wv + 0.25 * sk)
	wind_p.pitch_scale = 0.85 + 0.35 * wv + 0.2 * sk
	var sv: float = clampf(sim.speed / 7.5, 0.0, 1.0)
	wave_p.volume_db = linear_to_db(0.10 + 0.30 * sv + 0.35 * sim.wave_s)
	wave_p.pitch_scale = 0.9 + 0.25 * sv
	rumble_p.volume_db = linear_to_db(clampf(0.02 + 0.55 * sk, 0.0001, 1.0)) if sk > 0.04 else -80.0
	# creaks follow heel
	creak_cd -= dt
	var heel_a: float = absf(sim.heel)
	if creak_cd <= 0.0 and heel_a > 12.0:
		sfx("creak", -8.0 + minf(heel_a - 12.0, 24.0) * 0.25, rng.randf_range(0.8, 1.15))
		creak_cd = rng.randf_range(1.6, 4.0) * (1.5 - clampf(heel_a / 40.0, 0.0, 1.0))
	# pump
	pump_cd -= dt
	if sim.pumping and pump_cd <= 0.0:
		sfx("pump", -3.0)
		pump_cd = 0.55
	if sim.patching and pump_cd <= 0.0:
		sfx("patch", -4.0)
		pump_cd = 0.9
	# wave slam flash edge
	if sim.slam_flash > 0.9 and last_slam <= 0.9:
		sfx("splash", -1.0)
		sfx("thud", -6.0)
	last_slam = sim.slam_flash
