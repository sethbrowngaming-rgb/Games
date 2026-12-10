class_name Sfx
extends Node
## Procedurally synthesised placeholder sound effects (no audio files). Built once at start-up as
## AudioStreamWAV buffers. These are stand-ins: they are meant to be replaced by authored audio.

const RATE := 22050
const POOL := 10

var streams := {}
var players: Array[AudioStreamPlayer] = []
var ambient: AudioStreamPlayer
var _last := {}
var _next := 0
var _rng := RandomNumberGenerator.new()
var volume := 0.8


func _ready() -> void:
	_rng.seed = 777
	build()
	for i in range(POOL):
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	ambient = AudioStreamPlayer.new()
	ambient.stream = streams["ambient"]
	ambient.volume_db = -22.0
	add_child(ambient)
	set_volume(volume)


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)


func start_ambient() -> void:
	if ambient != null and not ambient.playing:
		ambient.play()


func stop_ambient() -> void:
	if ambient != null:
		ambient.stop()


## `tension` 0..1 lifts the ambience volume and pitch (used for the flood wave)
func set_tension(tension: float) -> void:
	if ambient != null:
		ambient.volume_db = lerpf(-24.0, -9.0, clampf(tension, 0.0, 1.0))
		ambient.pitch_scale = lerpf(1.0, 0.8, clampf(tension, 0.0, 1.0))


func play(name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not streams.has(name) or players.is_empty():
		return
	var now := Time.get_ticks_msec()
	if _last.has(name) and now - int(_last[name]) < 60:
		return
	_last[name] = now
	var p := players[_next]
	_next = (_next + 1) % players.size()
	p.stream = streams[name]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


# ------------------------------------------------------------------------------------------------
#  synthesis
# ------------------------------------------------------------------------------------------------

func _buf(seconds: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(seconds * RATE))
	return a


func _wav(a: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(a.size() * 2)
	var peak := 0.0001
	for v in a:
		peak = maxf(peak, absf(v))
	var g := 0.85 / peak if peak > 0.85 else 1.0
	for i in range(a.size()):
		var s := int(clampf(a[i] * g, -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = a.size()
	return w


func _env(i: int, n: int, attack: float, decay_pow: float) -> float:
	var u := float(i) / float(n)
	var a := minf(1.0, u / maxf(attack, 0.0001))
	return a * pow(1.0 - u, decay_pow)


func _tone(a: PackedFloat32Array, start: float, f0: float, f1: float, dur: float, amp: float, decay_pow: float = 2.0, wave: int = 0) -> void:
	var i0 := int(start * RATE)
	var n := int(dur * RATE)
	var phase := 0.0
	for i in range(n):
		if i0 + i >= a.size():
			break
		var u := float(i) / float(n)
		var f := lerpf(f0, f1, u)
		phase += TAU * f / float(RATE)
		var s := sin(phase)
		if wave == 1:
			s = signf(s) * 0.6
		elif wave == 2:
			s = fposmod(phase / TAU, 1.0) * 2.0 - 1.0
		a[i0 + i] += s * amp * _env(i, n, 0.02, decay_pow)


func _noise(a: PackedFloat32Array, start: float, dur: float, amp: float, lowpass: float, decay_pow: float = 2.0, attack: float = 0.01) -> void:
	var i0 := int(start * RATE)
	var n := int(dur * RATE)
	var y := 0.0
	for i in range(n):
		if i0 + i >= a.size():
			break
		y += (_rng.randf_range(-1.0, 1.0) - y) * lowpass
		a[i0 + i] += y * amp * _env(i, n, attack, decay_pow)


func build() -> void:
	# sonar ping: falling sine with a soft echo
	var a := _buf(1.1)
	_tone(a, 0.0, 1100.0, 520.0, 0.5, 0.7, 2.4)
	_tone(a, 0.22, 1100.0, 520.0, 0.5, 0.25, 2.4)
	_tone(a, 0.45, 1100.0, 520.0, 0.5, 0.1, 2.4)
	streams["ping"] = _wav(a)

	a = _buf(0.4)
	_tone(a, 0.0, 660.0, 660.0, 0.2, 0.5, 1.6)
	_tone(a, 0.1, 990.0, 990.0, 0.28, 0.5, 1.8)
	streams["pickup"] = _wav(a)

	a = _buf(1.5)
	_tone(a, 0.0, 480.0, 820.0, 0.75, 0.5, 0.6, 2)
	_tone(a, 0.75, 820.0, 480.0, 0.75, 0.5, 0.6, 2)
	streams["siren"] = _wav(a)

	a = _buf(3.0)
	_noise(a, 0.0, 3.0, 1.0, 0.04, 0.8, 0.5)
	_tone(a, 0.0, 48.0, 36.0, 3.0, 0.5, 0.8)
	streams["wave"] = _wav(a)

	a = _buf(0.6)
	_noise(a, 0.0, 0.5, 1.0, 0.35, 3.0, 0.002)
	_tone(a, 0.0, 120.0, 45.0, 0.5, 0.8, 2.5)
	streams["crash"] = _wav(a)

	a = _buf(0.3)
	_tone(a, 0.0, 190.0, 150.0, 0.25, 0.5, 3.0, 1)
	_noise(a, 0.0, 0.08, 0.5, 0.6, 3.0, 0.002)
	_tone(a, 0.0, 1400.0, 900.0, 0.12, 0.2, 4.0)
	streams["mode"] = _wav(a)

	a = _buf(0.55)
	_tone(a, 0.0, 230.0, 210.0, 0.5, 0.45, 1.2, 2)
	_tone(a, 0.0, 232.0, 212.0, 0.5, 0.3, 1.2, 1)
	streams["cutter"] = _wav(a)

	a = _buf(1.0)
	for i in range(a.size()):
		var u := float(i) / float(a.size())
		var f := 80.0 + 18.0 * sin(u * 38.0)
		a[i] = sin(TAU * f * float(i) / float(RATE) + 3.0 * sin(TAU * 31.0 * float(i) / float(RATE))) * 0.7 * sin(u * PI)
	streams["growl"] = _wav(a)

	a = _buf(2.0)
	_noise(a, 0.0, 2.0, 1.2, 0.05, 1.6, 0.02)
	_noise(a, 0.0, 0.2, 0.8, 0.5, 3.0, 0.002)
	streams["thunder"] = _wav(a)

	a = _buf(0.45)
	_noise(a, 0.0, 0.25, 0.7, 0.55, 2.5, 0.003)
	_tone(a, 0.12, 700.0, 900.0, 0.2, 0.3, 2.0)
	streams["buoy"] = _wav(a)

	a = _buf(0.6)
	_noise(a, 0.0, 0.55, 0.7, 0.8, 1.6, 0.03)
	streams["torch"] = _wav(a)

	a = _buf(1.0)
	_tone(a, 0.0, 330.0, 330.0, 0.9, 0.5, 2.0)
	_tone(a, 0.0, 660.0, 660.0, 0.6, 0.2, 2.5)
	_noise(a, 0.0, 0.05, 0.4, 0.5, 2.0, 0.001)
	streams["dock"] = _wav(a)

	streams["lens"] = _make_lens_jingle()
	streams["ambient"] = _make_ambient()


func _make_lens_jingle() -> AudioStreamWAV:
	var a := _buf(1.4)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in range(notes.size()):
		_tone(a, 0.12 * float(i), float(notes[i]), float(notes[i]), 0.9, 0.35, 1.8)
	return _wav(a)


func _make_ambient() -> AudioStreamWAV:
	var n := int(4.0 * RATE)
	var tail := int(0.3 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + tail)
	var y := 0.0
	var y2 := 0.0
	for i in range(n + tail):
		y += (_rng.randf_range(-1.0, 1.0) - y) * 0.012
		y2 += (y - y2) * 0.2
		var t := float(i) / float(RATE)
		raw[i] = y2 * 5.0 + sin(TAU * 55.0 * t) * 0.12 + sin(TAU * 0.5 * t) * 0.06 * sin(TAU * 82.5 * t)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		out[i] = raw[i]
		if i < tail:
			var k := float(i) / float(tail)
			out[i] = lerpf(raw[n + i], raw[i], k)
	return _wav(out, true)
