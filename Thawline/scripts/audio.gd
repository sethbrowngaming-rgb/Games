extends Node
## Every sound in Thawline is synthesized at start-up from noise, sines and filters. No audio files ship with the game.
## Spatial audio matters here: Echoes and the furnace are AudioStreamPlayer3D nodes that the player can locate by ear.

const R = preload("res://scripts/rules.gd")
const RATE := 22050

var sim
var rng := RandomNumberGenerator.new()
var snd := {}
var loops := {}
var pool2: Array = []
var pool3: Array = []
var i2 := 0
var i3 := 0
var furnace_p: AudioStreamPlayer3D
var echo_players := {}
var last_pos := Vector3.ZERO
var step_acc := 0.0
var creak_t := 7.0
var heart_t := 0.0
var time := 0.0
var built := false
var muted := false


# =================================================================== sample helpers
func _new(n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	return a


func _secs(s: float) -> int:
	return int(s * float(RATE))


func _rnd() -> float:
	return rng.randf() * 2.0 - 1.0


func _lp(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / float(RATE))


func _norm(a: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for i in range(a.size()):
		m = maxf(m, absf(a[i]))
	var k := peak / m
	for i in range(a.size()):
		a[i] = a[i] * k
	return a


func _loopify(a: PackedFloat32Array, xf: int) -> PackedFloat32Array:
	var n := a.size() - xf
	var o := _new(n)
	for i in range(n):
		o[i] = a[i]
	for i in range(xf):
		var k := float(i) / float(xf)
		o[i] = a[i] * k + a[n + i] * (1.0 - k)
	return o


func _wav(a: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(a.size() * 2)
	for i in range(a.size()):
		bytes.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32000.0))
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


# =================================================================== generators
func _g_wind() -> PackedFloat32Array:
	var xf := _secs(0.5)
	var n := _secs(7.0) + xf
	var a := _new(n)
	var l1 := 0.0
	var l2 := 0.0
	var l3 := 0.0
	var c1 := _lp(260.0)
	var c2 := _lp(900.0)
	var c3 := _lp(90.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l1 += c1 * (x - l1)
		l2 += c2 * (x - l2)
		l3 += c3 * (x - l3)
		var g1 := 0.55 + 0.45 * sin(TAU * t / 7.0 + 0.7)
		var g2 := 0.5 + 0.5 * sin(TAU * t * 3.0 / 7.0 + 2.1)
		a[i] = l1 * 2.6 * (0.4 + 0.6 * g1) + l2 * 1.4 * g2 * g1 + l3 * 3.0
	return _norm(_loopify(a, xf), 0.7)


func _g_furnace() -> PackedFloat32Array:
	var xf := _secs(0.3)
	var n := _secs(4.0) + xf
	var a := _new(n)
	var l := 0.0
	var c := _lp(150.0)
	var cr := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		if rng.randf() < 0.0011:
			cr = _rnd()
		cr *= 0.9982
		a[i] = l * 3.4 * (0.8 + 0.2 * sin(TAU * t * 0.75)) + sin(TAU * 46.0 * t) * 0.28 + sin(TAU * 92.0 * t) * 0.1 + cr * 0.3
	return _norm(_loopify(a, xf), 0.7)


func _g_drill() -> PackedFloat32Array:
	var xf := _secs(0.05)
	var n := _secs(1.0) + xf
	var a := _new(n)
	var l := 0.0
	var c := _lp(2800.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		var saw := fmod(t * 70.0, 1.0) * 2.0 - 1.0
		var sq := 1.0 if fmod(t * 140.0, 1.0) < 0.5 else -1.0
		var am := 0.7 + 0.3 * sin(TAU * 28.0 * t)
		a[i] = (saw * 0.55 + sq * 0.2) * am + l * 0.9
	return _norm(_loopify(a, xf), 0.65)


func _g_hiss() -> PackedFloat32Array:
	var xf := _secs(0.3)
	var n := _secs(3.0) + xf
	var a := _new(n)
	var l := 0.0
	var c := _lp(1600.0)
	var b := 0.0
	var cb := _lp(300.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l += c * (x - l)
		b += cb * (_rnd() - b)
		var env := 0.6 + 0.4 * sin(TAU * t * 2.0 / 3.0)
		a[i] = (x - l) * 0.9 * env + b * 1.6 * (0.5 + 0.5 * sin(TAU * t * 5.0 / 3.0))
	return _norm(_loopify(a, xf), 0.55)


func _g_drone() -> PackedFloat32Array:
	var n := _secs(8.0)
	var a := _new(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var lfo := 0.5 + 0.5 * sin(TAU * t * 0.25)
		a[i] = sin(TAU * 55.0 * t) * 0.5 + sin(TAU * 58.0 * t) * 0.5 + sin(TAU * 83.0 * t) * 0.18 * lfo + sin(TAU * 165.0 * t) * 0.07 * (1.0 - lfo)
	return _norm(a, 0.6)


func _g_static_loop() -> PackedFloat32Array:
	var xf := _secs(0.2)
	var n := _secs(3.0) + xf
	var a := _new(n)
	var l := 0.0
	var c := _lp(1800.0)
	var gate := 1.0
	var gate_t := 0
	for i in range(n):
		var t := float(i) / float(RATE)
		if gate_t <= 0:
			gate = 1.0 if rng.randf() < 0.62 else 0.0
			gate_t = int(rng.randf_range(0.04, 0.3) * float(RATE))
		gate_t -= 1
		var x := _rnd()
		l += c * (x - l)
		var tone := sin(TAU * 440.0 * t + 3.0 * sin(TAU * 5.0 * t)) * 0.18 * (1.0 if int(t * 2.0) % 2 == 0 else 0.4)
		a[i] = ((x - l) * 0.9 + tone) * gate
	return _norm(_loopify(a, xf), 0.6)


func _g_walker_loop() -> PackedFloat32Array:
	var xf := _secs(0.4)
	var n := _secs(4.0) + xf
	var a := _new(n)
	var l := 0.0
	var c := _lp(420.0)
	var tick := 0.0
	var h := 0.0
	var ch := _lp(3000.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l += c * (x - l)
		h += ch * (x - h)
		if rng.randf() < 0.0006:
			tick = _rnd()
		tick *= 0.994
		var breath := 0.5 + 0.5 * sin(TAU * t * 0.5)
		a[i] = l * 3.0 * breath + sin(TAU * 62.0 * t + 1.5 * sin(TAU * t * 0.5)) * 0.35 + (x - h) * tick * 0.7
	return _norm(_loopify(a, xf), 0.65)


func _g_thump() -> PackedFloat32Array:
	var n := _secs(1.8)
	var a := _new(n)
	var ph := 0.0
	var l := 0.0
	var c := _lp(380.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var f := 38.0 + 80.0 * exp(-t * 6.0)
		ph += TAU * f / float(RATE)
		l += c * (_rnd() - l)
		a[i] = sin(ph) * exp(-t * 3.2) + l * 2.4 * exp(-t * 9.0)
	var o := _new(n)
	for i in range(n):
		var v := a[i]
		var d1 := i - _secs(0.33)
		var d2 := i - _secs(0.68)
		if d1 >= 0:
			v += a[d1] * 0.34
		if d2 >= 0:
			v += a[d2] * 0.16
		o[i] = v
	return _norm(o, 0.85)


func _g_flare() -> PackedFloat32Array:
	var n := _secs(2.2)
	var a := _new(n)
	var l := 0.0
	var c := _lp(2400.0)
	var ph := 0.0
	var cr := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l += c * (x - l)
		if rng.randf() < 0.01:
			cr = _rnd()
		cr *= 0.96
		ph += TAU * (80.0 + 140.0 * exp(-t * 30.0)) / float(RATE)
		var att := minf(1.0, t / 0.02)
		a[i] = (x - l) * 0.8 * exp(-t * 1.5) * att + sin(ph) * exp(-t * 22.0) * 0.8 + cr * 0.3 * exp(-t * 1.1)
	return _norm(a, 0.8)


func _g_alert() -> PackedFloat32Array:
	var n := _secs(0.5)
	var a := _new(n)
	var ph := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var seg := fmod(t, 0.2)
		var on := 1.0 if (t < 0.4 and seg < 0.13) else 0.0
		ph += TAU * (1200.0 + 700.0 * clampf(seg / 0.13, 0.0, 1.0)) / float(RATE)
		a[i] = sin(ph) * on * (1.0 - seg / 0.16) * 0.6 + _rnd() * on * 0.06
	return _norm(a, 0.5)


func _g_zap() -> PackedFloat32Array:
	var n := _secs(0.45)
	var a := _new(n)
	var l := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var c := _lp(5000.0 * exp(-t * 6.0) + 200.0)
		l += c * (_rnd() - l)
		a[i] = l * 2.0 * exp(-t * 6.0) * (1.0 if int(t * 60.0) % 2 == 0 else 0.4)
	return _norm(a, 0.7)


func _g_hit() -> PackedFloat32Array:
	var n := _secs(0.8)
	var a := _new(n)
	var l := 0.0
	var c := _lp(1500.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		var v := sin(TAU * 55.0 * t) * exp(-t * 6.0) + l * 2.0 * exp(-t * 7.0) + _rnd() * 0.25 * exp(-t * 14.0)
		a[i] = floorf(v * 5.0) / 5.0
	return _norm(a, 0.9)


func _g_fall() -> PackedFloat32Array:
	var n := _secs(1.8)
	var a := _new(n)
	var l := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var c := _lp(2200.0 * exp(-t * 2.2) + 150.0)
		l += c * (_rnd() - l)
		var thud := sin(TAU * 48.0 * (t - 1.0)) * exp(-(t - 1.0) * 10.0) if t > 1.0 else 0.0
		a[i] = l * 2.4 * (1.0 - t / 2.4) + thud * 0.9
	return _norm(a, 0.8)


func _g_chime() -> PackedFloat32Array:
	var n := _secs(1.8)
	var a := _new(n)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for k in range(notes.size()):
		var f: float = notes[k]
		var t0 := float(k) * 0.09
		for i in range(_secs(t0), n):
			var t := float(i) / float(RATE) - t0
			a[i] += sin(TAU * f * t) * exp(-t * 3.0) * 0.45 + sin(TAU * f * 2.0 * t) * exp(-t * 5.0) * 0.1
	return _norm(a, 0.6)


func _g_boom() -> PackedFloat32Array:
	var n := _secs(1.6)
	var a := _new(n)
	var l := 0.0
	var c := _lp(900.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		a[i] = sin(TAU * 48.0 * t) * exp(-t * 3.0) + l * 1.2 * exp(-t * 4.0) + sin(TAU * 220.0 * t) * exp(-t * 6.0) * 0.15
	return _norm(a, 0.8)


func _g_crack() -> PackedFloat32Array:
	var n := _secs(0.4)
	var a := _new(n)
	var l := 0.0
	var c := _lp(2500.0)
	var imp := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l += c * (x - l)
		if rng.randf() < 0.004:
			imp = _rnd()
		imp *= 0.97
		a[i] = (x - l) * exp(-t * 12.0) * 0.6 + imp * 0.7
	return _norm(a, 0.7)


func _g_squelch() -> PackedFloat32Array:
	var n := _secs(0.32)
	var a := _new(n)
	var l := 0.0
	var c := _lp(1500.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := _rnd()
		l += c * (x - l)
		var env := exp(-t * 6.0)
		var tail := exp(-(0.32 - t) * 30.0) * 0.6
		a[i] = (x - l) * (env + tail) * 0.9 + (sin(TAU * 1400.0 * t) * 0.35 if t < 0.05 else 0.0)
	return _norm(a, 0.45)


func _g_step(seed_v: int) -> PackedFloat32Array:
	var r2 := RandomNumberGenerator.new()
	r2.seed = 900 + seed_v
	var n := _secs(0.18)
	var a := _new(n)
	var l := 0.0
	var c := _lp(520.0 + float(seed_v) * 220.0)
	var h := 0.0
	var ch := _lp(3500.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var x := r2.randf() * 2.0 - 1.0
		l += c * (x - l)
		h += ch * (x - h)
		a[i] = l * 3.0 * exp(-t * 26.0) + (x - h) * 0.45 * exp(-t * 55.0) * (1.0 if int(t * 400.0) % 3 != 0 else 0.3)
	return _norm(a, 0.6)


func _g_creak() -> PackedFloat32Array:
	var n := _secs(1.8)
	var a := _new(n)
	var ph := 0.0
	var jl := 0.0
	var cj := _lp(35.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		jl += cj * (_rnd() - jl)
		var f := 70.0 + 40.0 * sin(t * 1.7) + jl * 90.0
		ph += TAU * f / float(RATE)
		var v := 0.0
		for k in range(1, 6):
			v += sin(ph * float(k)) / float(k)
		a[i] = v * sin(PI * t / 1.8) * (0.5 + 0.5 * absf(jl) * 4.0)
	return _norm(a, 0.5)


func _g_morse() -> PackedFloat32Array:
	var unit := 0.11
	var pat: Array = []
	for letter in [[1, 1, 1], [3, 3, 3], [1, 1, 1]]:
		for d in letter:
			pat.append([int(d), 1])
		pat.append([0, 2])
	var total := 0.0
	for p in pat:
		total += float(p[0] + p[1]) * unit
	var n := _secs(total + 0.2)
	var a := _new(n)
	var t0 := 0.0
	for p in pat:
		var on_len := float(p[0]) * unit
		if on_len > 0.0:
			for i in range(_secs(t0), _secs(t0 + on_len)):
				var t := float(i) / float(RATE)
				var lt := t - t0
				var env := minf(1.0, lt / 0.01) * minf(1.0, (on_len - lt) / 0.01)
				var tone := sin(TAU * 850.0 * t)
				var sq := 1.0 if tone > 0.0 else -1.0
				a[i] += (tone * 0.6 + sq * 0.25) * env + _rnd() * 0.05
		t0 += on_len + float(p[1]) * unit
	return _norm(a, 0.55)


func _g_bang() -> PackedFloat32Array:
	var n := _secs(0.9)
	var a := _new(n)
	var freqs := [220.0, 331.0, 553.0, 877.0]
	var l := 0.0
	var c := _lp(3000.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		var v := 0.0
		for k in range(freqs.size()):
			v += sin(TAU * float(freqs[k]) * t) * exp(-t * (5.0 + float(k) * 2.0)) * (0.5 / float(k + 1))
		var x := _rnd()
		l += c * (x - l)
		a[i] = v + (x - l) * 0.6 * exp(-t * 30.0)
	return _norm(a, 0.8)


func _g_freeze() -> PackedFloat32Array:
	var n := _secs(1.6)
	var a := _new(n)
	var ph := 0.0
	var cr := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		ph += TAU * (2400.0 * exp(-t * 0.9) + 600.0 + 40.0 * sin(t * 40.0)) / float(RATE)
		if rng.randf() < 0.006:
			cr = _rnd()
		cr *= 0.93
		a[i] = sin(ph) * 0.35 * exp(-t * 1.8) + cr * 0.5 * exp(-t * 1.2)
	return _norm(a, 0.6)


func _g_blip() -> PackedFloat32Array:
	var n := _secs(0.16)
	var a := _new(n)
	var ph := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		ph += TAU * (520.0 + 260.0 * t / 0.16) / float(RATE)
		a[i] = sin(ph) * exp(-t * 14.0)
	return _norm(a, 0.5)


func _g_buzz() -> PackedFloat32Array:
	var n := _secs(0.3)
	var a := _new(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		a[i] = (1.0 if fmod(t * 110.0, 1.0) < 0.5 else -1.0) * 0.5 * (1.0 - t / 0.3)
	return _norm(a, 0.4)


func _g_cloth() -> PackedFloat32Array:
	var n := _secs(0.7)
	var a := _new(n)
	var l := 0.0
	var c := _lp(1100.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		a[i] = l * 3.0 * sin(PI * t / 0.7) * (0.6 + 0.4 * sin(t * 50.0))
	return _norm(a, 0.5)


func _g_clank() -> PackedFloat32Array:
	var n := _secs(0.6)
	var a := _new(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		a[i] = (sin(TAU * 1200.0 * t) + sin(TAU * 1830.0 * t) * 0.7 + sin(TAU * 2760.0 * t) * 0.4) * exp(-t * 9.0) + _rnd() * 0.2 * exp(-t * 60.0)
	return _norm(a, 0.6)


func _g_pop() -> PackedFloat32Array:
	var n := _secs(0.4)
	var a := _new(n)
	var l := 0.0
	var c := _lp(1800.0)
	var ph := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		l += c * (_rnd() - l)
		ph += TAU * (60.0 + 120.0 * exp(-t * 25.0)) / float(RATE)
		a[i] = l * 2.0 * exp(-t * 10.0) + sin(ph) * exp(-t * 14.0)
	return _norm(a, 0.7)


func _g_relay_on() -> PackedFloat32Array:
	var n := _secs(3.2)
	var a := _new(n)
	var ph := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		ph += TAU * (110.0 + 330.0 * minf(1.0, t / 2.0)) / float(RATE)
		var arp := 0.0
		for k in range(4):
			var t1 := 1.4 + float(k) * 0.18
			if t > t1:
				arp += sin(TAU * [440.0, 554.4, 659.3, 880.0][k] * (t - t1)) * exp(-(t - t1) * 2.2) * 0.3
		a[i] = sin(ph) * 0.4 * minf(1.0, t / 0.4) * exp(-maxf(0.0, t - 1.8) * 1.5) + arp
	return _norm(a, 0.7)


func _g_win() -> PackedFloat32Array:
	var n := _secs(4.5)
	var a := _new(n)
	var notes := [261.6, 329.6, 392.0, 523.3, 784.0]
	for i in range(n):
		var t := float(i) / float(RATE)
		var v := 0.0
		for k in range(notes.size()):
			var t1 := float(k) * 0.18
			if t > t1:
				v += sin(TAU * float(notes[k]) * (t - t1)) * minf(1.0, (t - t1) / 0.4) * exp(-(t - t1) * 0.7) * 0.3
		a[i] = v
	return _norm(a, 0.7)


func _g_lose() -> PackedFloat32Array:
	var n := _secs(4.5)
	var a := _new(n)
	var ph := 0.0
	var l := 0.0
	var c := _lp(500.0)
	for i in range(n):
		var t := float(i) / float(RATE)
		ph += TAU * (110.0 - 50.0 * minf(1.0, t / 4.0)) / float(RATE)
		l += c * (_rnd() - l)
		a[i] = (sin(ph) * 0.5 + sin(ph * 1.5) * 0.2 + l * 2.0) * exp(-t * 0.6) * minf(1.0, t / 0.2)
	return _norm(a, 0.7)


func _g_heart() -> PackedFloat32Array:
	var n := _secs(0.5)
	var a := _new(n)
	for i in range(n):
		var t := float(i) / float(RATE)
		var t2 := t - 0.2
		var v := sin(TAU * 55.0 * t) * exp(-t * 20.0)
		if t2 > 0.0:
			v += sin(TAU * 48.0 * t2) * exp(-t2 * 22.0) * 0.7
		a[i] = v
	return _norm(a, 0.8)


func _g_roar() -> PackedFloat32Array:
	var n := _secs(3.0)
	var a := _new(n)
	var ph := 0.0
	var l := 0.0
	var c := _lp(700.0)
	var cr := 0.0
	for i in range(n):
		var t := float(i) / float(RATE)
		ph += TAU * (95.0 - 55.0 * minf(1.0, t / 2.5)) / float(RATE)
		l += c * (_rnd() - l)
		if rng.randf() < 0.002:
			cr = _rnd()
		cr *= 0.985
		var v := 0.0
		for k in range(1, 5):
			v += sin(ph * float(k)) / float(k)
		a[i] = (v * 0.45 + l * 2.0 + cr * 0.4) * minf(1.0, t / 0.3) * exp(-maxf(0.0, t - 1.5) * 1.2)
	return _norm(a, 0.9)


# =================================================================== setup
func build() -> void:
	if built:
		return
	rng.seed = 424242
	snd["wind"] = _wav(_g_wind(), true)
	snd["furnace"] = _wav(_g_furnace(), true)
	snd["drill"] = _wav(_g_drill(), true)
	snd["hiss"] = _wav(_g_hiss(), true)
	snd["drone"] = _wav(_g_drone(), true)
	snd["static_loop"] = _wav(_g_static_loop(), true)
	snd["walker_loop"] = _wav(_g_walker_loop(), true)
	snd["thump"] = _wav(_g_thump())
	snd["flare"] = _wav(_g_flare())
	snd["alert"] = _wav(_g_alert())
	snd["zap"] = _wav(_g_zap())
	snd["hit"] = _wav(_g_hit())
	snd["fall"] = _wav(_g_fall())
	snd["chime"] = _wav(_g_chime())
	snd["boom"] = _wav(_g_boom())
	snd["crack"] = _wav(_g_crack())
	snd["squelch"] = _wav(_g_squelch())
	snd["step0"] = _wav(_g_step(0))
	snd["step1"] = _wav(_g_step(1))
	snd["step2"] = _wav(_g_step(2))
	snd["creak"] = _wav(_g_creak())
	snd["morse"] = _wav(_g_morse())
	snd["bang"] = _wav(_g_bang())
	snd["freeze"] = _wav(_g_freeze())
	snd["blip"] = _wav(_g_blip())
	snd["buzz"] = _wav(_g_buzz())
	snd["cloth"] = _wav(_g_cloth())
	snd["clank"] = _wav(_g_clank())
	snd["pop"] = _wav(_g_pop())
	snd["relay_on"] = _wav(_g_relay_on())
	snd["win"] = _wav(_g_win())
	snd["lose"] = _wav(_g_lose())
	snd["heart"] = _wav(_g_heart())
	snd["roar"] = _wav(_g_roar())
	for i in range(10):
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool2.append(p)
	for i in range(10):
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 110.0
		p3.unit_size = 10.0
		add_child(p3)
		pool3.append(p3)
	for nm in ["wind", "drone", "drill", "hiss"]:
		var lp := AudioStreamPlayer.new()
		lp.stream = snd[nm]
		lp.volume_db = -80.0
		add_child(lp)
		lp.play()
		loops[nm] = lp
	furnace_p = AudioStreamPlayer3D.new()
	furnace_p.stream = snd["furnace"]
	furnace_p.volume_db = -80.0
	furnace_p.unit_size = 9.0
	furnace_p.max_distance = 120.0
	add_child(furnace_p)
	furnace_p.play()
	built = true


func setup(s) -> void:
	sim = s
	last_pos = sim.pos
	step_acc = 0.0
	creak_t = 7.0
	heart_t = 0.0
	for k in echo_players.keys():
		(echo_players[k] as Node).queue_free()
	echo_players.clear()


func play2(nm: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not built or muted:
		return
	var p: AudioStreamPlayer = pool2[i2]
	i2 = (i2 + 1) % pool2.size()
	p.stream = snd[nm]
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func play3(nm: String, at: Vector3, db: float = 0.0, pitch: float = 1.0, unit: float = 10.0) -> void:
	if not built or muted:
		return
	var p: AudioStreamPlayer3D = pool3[i3]
	i3 = (i3 + 1) % pool3.size()
	p.stream = snd[nm]
	p.global_position = at
	p.volume_db = db
	p.unit_size = unit
	p.pitch_scale = pitch
	p.play()


func _vol(nm: String, db: float, dt: float) -> void:
	var p: AudioStreamPlayer = loops[nm]
	p.volume_db = lerpf(p.volume_db, db if not muted else -80.0, 1.0 - exp(-7.0 * dt))


# =================================================================== events
func handle(e: Dictionary) -> void:
	if not built:
		return
	match String(e["t"]):
		"thump":
			play2("thump", -1.0)
		"flare":
			play3("flare", e["pos"], 2.0, 1.0, 14.0)
		"say":
			play2("squelch", -6.0, rng.randf_range(0.92, 1.08))
		"hit":
			play2("hit", 0.0)
		"fall":
			play2("fall", -2.0)
		"thaw_done":
			play2("boom", -3.0)
		"data":
			play2("chime", -4.0)
		"core_out":
			play3("crack", e["pos"], 0.0, 1.0, 12.0)
		"blind":
			play3("zap", e["pos"], 0.0, 1.0, 12.0)
		"echo_spawn":
			if String(e["kind"]) == "static":
				play3("zap", e["pos"], -8.0, 0.7, 10.0)
		"echo_hear":
			play3("alert", e["pos"], -3.0, 1.0, 14.0)
		"walker":
			play2("roar", -2.0)
		"rig_hit":
			play3("bang", e["pos"], 0.0, 1.0, 16.0)
		"rig_frozen":
			play2("freeze", -2.0)
		"sos":
			play3("morse", e["pos"], 0.0, 1.0, 14.0)
		"mimic_pop":
			play3("pop", e["pos"], 0.0, 1.0, 12.0)
		"shroud":
			play2("cloth", -3.0, 0.9 if bool(e["on"]) else 1.15)
		"craft":
			play2("clank", -3.0)
		"buy":
			play2("blip", -3.0, 1.3)
		"deny":
			play2("buzz", -4.0)
		"relay_open":
			play2("blip", -4.0, 0.9)
		"relay_on":
			play2("relay_on", -2.0)
		"win":
			play2("win", -2.0)
		"lose":
			play2("lose", -2.0)


# =================================================================== per-frame
func update(dt: float, playing: bool = true) -> void:
	if not built or sim == null:
		return
	time += dt
	var st: float = sim.storm
	var rk: float = clampf(float(sim.res) / 100.0, 0.0, 1.0)
	var nv: float = sim.needle()
	_vol("wind", lerpf(-25.0, -8.0, st) + 3.0 * rk, dt)
	(loops["wind"] as AudioStreamPlayer).pitch_scale = 0.9 + 0.25 * st
	_vol("drone", lerpf(-46.0, -14.0, clampf(rk * 1.1 + nv * 0.6, 0.0, 1.0)), dt)
	_vol("drill", -8.0 if (sim.drilling and playing) else -80.0, dt)
	_vol("hiss", -11.0 if (sim.thaw_job != null and playing) else -80.0, dt)
	var eh: float = sim.eff_heat()
	var fz: bool = sim.engine_frozen > 0.0
	furnace_p.global_position = sim.world.rig_pos + Vector3(-2.2, 2.0, 2.0)
	var fdb: float = -80.0 if (fz or muted or eh < 4.0) else lerpf(-34.0, -6.0, clampf(eh / 100.0, 0.0, 1.0))
	furnace_p.volume_db = lerpf(furnace_p.volume_db, fdb, 1.0 - exp(-6.0 * dt))
	if not playing:
		return
	# footsteps
	var d := Vector2(sim.pos.x - last_pos.x, sim.pos.z - last_pos.z).length()
	last_pos = sim.pos
	if d < 2.0 and sim.moving:
		step_acc += d
		var stride := 1.05 if not sim.run_on else 1.45
		if step_acc >= stride:
			step_acc = 0.0
			var heavy: bool = sim.carry >= 0
			play2("step%d" % rng.randi_range(0, 2), (-8.0 if not sim.run_on else -3.0) + (2.0 if heavy else 0.0), rng.randf_range(0.88, 1.12) * (0.85 if heavy else 1.0))
	# creaks and cold heartbeat
	creak_t -= dt
	if creak_t <= 0.0:
		creak_t = rng.randf_range(6.0, 15.0)
		var a := rng.randf() * TAU
		play3("creak", sim.pos + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(15.0, 35.0), -4.0, rng.randf_range(0.7, 1.2), 12.0)
	var body: float = sim.body
	if body < 38.0:
		heart_t -= dt
		if heart_t <= 0.0:
			heart_t = lerpf(0.45, 1.0, clampf(body / 38.0, 0.0, 1.0))
			play2("heart", lerpf(-2.0, -9.0, clampf(body / 38.0, 0.0, 1.0)))
	_upd_echo_players()


func _upd_echo_players() -> void:
	var seen := {}
	for e in sim.echoes:
		seen[e.id] = true
		var p: AudioStreamPlayer3D
		if echo_players.has(e.id):
			p = echo_players[e.id]
		else:
			p = AudioStreamPlayer3D.new()
			p.stream = snd["walker_loop"] if e.kind == "walker" else snd["static_loop"]
			p.unit_size = 14.0 if e.kind == "walker" else 9.0
			p.max_distance = 110.0
			p.volume_db = -3.0 if e.kind == "walker" else -5.0
			add_child(p)
			p.play(rng.randf() * 2.0)
			echo_players[e.id] = p
		p.global_position = e.pos + Vector3(0.0, 1.4, 0.0)
		var stunned: bool = e.state == "stunned"
		p.pitch_scale = lerpf(p.pitch_scale, 1.7 if stunned else (0.85 if e.kind == "walker" else 1.0), 0.2)
		p.volume_db = lerpf(p.volume_db, -14.0 if e.state == "fade" else (-3.0 if e.kind == "walker" else -5.0), 0.1)
	for k in echo_players.keys():
		if not seen.has(k):
			(echo_players[k] as Node).queue_free()
			echo_players.erase(k)
