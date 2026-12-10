extends Node3D
## Procedural sound: every loop and one-shot is synthesized at startup into AudioStreamWAV (22.05 kHz mono).
## Loops are mixed each frame from Sim state; wraith whispers and the Weaver's drone are positional.

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const HUD = preload("res://scripts/hud.gd")

const RATE := 22050

var sim: Sim
var loops: Dictionary = {}        # name -> AudioStreamPlayer
var shots: Dictionary = {}        # name -> Array[AudioStreamWAV]
var shot_players: Array = []
var whisper_players: Array = []
var weaver_player: AudioStreamPlayer3D
var rng := RandomNumberGenerator.new()
var step_acc := 0.0
var last_pos := Vector2.ZERO
var breath_t := 0.0
var master := 0.8
var title_mode := true
var t := 0.0
signal breathed(heavy: bool)


func setup(p_sim: Sim) -> void:
	sim = p_sim
	rng.seed = 1984
	_make_loops()
	_make_shots()
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		shot_players.append(p)
	var whisper := _wav(_whisper_loop(3.0), true)
	for i in 4:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = whisper
		p3.unit_size = 6.0
		p3.max_distance = 40.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.volume_db = -80.0
		p3.pitch_scale = 0.85 + i * 0.09
		add_child(p3)
		p3.play(i * 0.7)
		whisper_players.append(p3)
	weaver_player = AudioStreamPlayer3D.new()
	weaver_player.stream = _wav(_drone(4.0, [27.5, 41.0, 55.25], 0.5), true)
	weaver_player.unit_size = 30.0
	weaver_player.max_distance = 120.0
	weaver_player.volume_db = -80.0
	add_child(weaver_player)
	weaver_player.play()


func set_master(v: float) -> void:
	master = v
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))


# ======================================================================== synthesis helpers

func _wav(data: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w


func _seam(a: PackedFloat32Array, n: int, fade: int) -> PackedFloat32Array:
	# a has n + fade samples: blend the tail into the head so the loop point is seamless.
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = a[i]
	for i in fade:
		var k := float(i) / fade
		out[i] = a[i] * k + a[n + i] * (1.0 - k)
	return out


func _noise_loop(secs: float, lp: float, gain: float, mod_hz: float = 0.0, mod_depth: float = 0.0) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var fade := 2048
	var a := PackedFloat32Array()
	a.resize(n + fade)
	var y := 0.0
	var y2 := 0.0
	for i in n + fade:
		var x := rng.randf_range(-1.0, 1.0)
		y += (x - y) * lp
		y2 += (y - y2) * lp
		var m := 1.0
		if mod_hz > 0.0:
			var tt := float(i % n) / RATE
			m = 1.0 - mod_depth * (0.5 + 0.5 * sin(tt * TAU * mod_hz) * sin(tt * TAU * mod_hz * 0.37 + 1.0))
		a[i] = y2 * gain * m
	return _seam(a, n, fade)


func _band_noise(secs: float, lp: float, hp: float, gain: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var fade := 1024
	var a := PackedFloat32Array()
	a.resize(n + fade)
	var low := 0.0
	var lowlow := 0.0
	for i in n + fade:
		var x := rng.randf_range(-1.0, 1.0)
		low += (x - low) * lp
		lowlow += (low - lowlow) * hp
		a[i] = (low - lowlow) * gain
	return _seam(a, n, fade)


func _drone(secs: float, freqs: Array, gain: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var tt := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			var f := float(freqs[k])
			v += sin(tt * TAU * f + sin(tt * TAU * 0.25) * 2.0) / freqs.size()
		a[i] = v * gain
	return a


func _whisper_loop(secs: float) -> PackedFloat32Array:
	# breathy formant noise with irregular swells: a voice that is not a voice
	var n := int(secs * RATE)
	var fade := 2048
	var a := PackedFloat32Array()
	a.resize(n + fade)
	var b1 := 0.0
	var b2 := 0.0
	var env := 0.0
	var target := 0.0
	for i in n + fade:
		if i % 2200 == 0:
			target = rng.randf_range(0.0, 1.0) * (1.0 if rng.randf() < 0.6 else 0.15)
		env += (target - env) * 0.0015
		var x := rng.randf_range(-1.0, 1.0)
		b1 += (x - b1) * 0.35
		b2 += (b1 - b2) * 0.08
		var tt := float(i % n) / RATE
		a[i] = (b1 - b2) * env * 0.9 * (0.6 + 0.4 * sin(tt * TAU * 5.5))
	return _seam(a, n, fade)


func _env_shot(secs: float, gen: Callable) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		a[i] = float(gen.call(float(i) / RATE, float(i) / n))
	return a


# ======================================================================== loops

func _add_loop(name: String, data: PackedFloat32Array) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _wav(data, true)
	p.volume_db = -80.0
	add_child(p)
	p.play(rng.randf() * 0.5)
	loops[name] = p


func _make_loops() -> void:
	_add_loop("wind_out", _noise_loop(4.0, 0.05, 2.2, 0.5, 0.7))
	_add_loop("wind_in", _noise_loop(4.0, 0.012, 4.5, 0.25, 0.5))
	_add_loop("static", _band_noise(2.0, 0.6, 0.1, 0.5))
	# carrier: 1000 Hz tone (integer cycles in 1 s) with a soft second harmonic
	var tone := PackedFloat32Array()
	tone.resize(RATE)
	for i in RATE:
		var tt := float(i) / RATE
		tone[i] = (sin(tt * TAU * 1000.0) * 0.7 + sin(tt * TAU * 2000.0) * 0.15) * 0.5
	_add_loop("carrier", tone)
	var dead := _drone(2.0, [110.0, 113.5, 221.0], 0.55)
	for i in dead.size():
		dead[i] *= 0.6 + 0.4 * sin(float(i) / RATE * TAU * 7.0)
	_add_loop("dead_air", dead)
	var crackle := PackedFloat32Array()
	crackle.resize(RATE * 2)
	var y := 0.0
	for i in crackle.size():
		if rng.randf() < 0.004:
			y = rng.randf_range(-1.0, 1.0)
		y *= 0.93
		crackle[i] = y * 0.8
	_add_loop("crackle", crackle)
	_add_loop("heater", _band_noise(2.0, 0.3, 0.05, 0.35))
	var gen := PackedFloat32Array()
	gen.resize(RATE * 2)
	for i in gen.size():
		var tt := float(i) / RATE
		gen[i] = (sin(tt * TAU * 60.0) * 0.5 + sin(tt * TAU * 120.0) * 0.25 + sin(tt * TAU * 180.0) * 0.12) * (0.75 + 0.25 * sin(tt * TAU * 8.0)) * 0.5
	_add_loop("generator", gen)
	var crank := PackedFloat32Array()
	crank.resize(RATE)
	for i in crank.size():
		var tt := float(i) / RATE
		var ph := fmod(tt * 14.0, 1.0)
		crank[i] = (sin(tt * TAU * 240.0) * 0.3 + rng.randf_range(-0.3, 0.3)) * (1.0 - ph) * 0.6
	_add_loop("crank", crank)
	_add_loop("transmit", _drone(2.0, [440.0, 660.0, 880.5], 0.3))


# ======================================================================== one-shots

func _make_shots() -> void:
	shots["step"] = []
	for k in 4:
		var lp := 0.15 + k * 0.05
		var st := PackedFloat32Array()
		st.resize(int(0.16 * RATE))
		var y := 0.0
		for i in st.size():
			var e := float(i) / st.size()
			y += (rng.randf_range(-1.0, 1.0) - y) * lp
			var grain := 1.0 if rng.randf() < 0.3 else 0.4
			st[i] = y * grain * pow(1.0 - e, 2.0) * 1.6
		shots["step"].append(_wav(st, false))
	shots["click"] = [_wav(_env_shot(0.04, func(tt, e): return sin(tt * TAU * 1800.0) * (1.0 - e) * 0.5), false)]
	shots["switch"] = [_wav(_env_shot(0.12, func(tt, e): return (sin(tt * TAU * 90.0) + rng.randf_range(-0.6, 0.6)) * pow(1.0 - e, 3.0) * 0.7), false)]
	shots["ping"] = [_wav(_env_shot(0.5, func(tt, e): return sin(tt * TAU * (1200.0 if e < 0.4 else 1800.0)) * (0.5 if fmod(e, 0.4) < 0.3 else 0.0) * 0.6), false)]
	shots["bearing"] = [_wav(_env_shot(0.4, func(tt, e): return sin(tt * TAU * 1500.0) * (0.45 if (e < 0.3 or (e > 0.5 and e < 0.8)) else 0.0)), false)]
	shots["pickup"] = [_wav(_env_shot(0.35, func(tt, e): return rng.randf_range(-1.0, 1.0) * sin(e * PI) * 0.35 * (0.5 + 0.5 * sin(tt * TAU * 30.0))), false)]
	shots["flare"] = [_wav(_env_shot(1.2, func(tt, e): return (rng.randf_range(-1.0, 1.0) * 0.7 * (1.0 - e) + sin(tt * TAU * 70.0) * (1.0 - e) * 0.5 * float(e < 0.15)) * 0.8), false)]
	shots["blind"] = [_wav(_env_shot(1.0, func(tt, e): return (rng.randf_range(-1.0, 1.0) * 0.4 + sin(tt * TAU * (300.0 - 250.0 * e)) * 0.5) * (1.0 - e)), false)]
	shots["siren"] = [_wav(_env_shot(4.0, func(tt, e): return sin(TAU * (400.0 * tt + 120.0 * sin(tt * TAU * 0.5) / (TAU * 0.5))) * 0.45 * minf(1.0, (1.0 - e) * 4.0)), false)]
	shots["lunge"] = [_wav(_env_shot(1.3, func(tt, e): return (rng.randf_range(-1.0, 1.0) * pow(e, 0.5) * float(e < 0.6) * 1.2 + sin(tt * TAU * 45.0) * (1.0 - e) * float(e >= 0.55)) * 0.8), false)]
	shots["breach"] = [_wav(_env_shot(1.0, func(tt, e): return rng.randf_range(-1.0, 1.0) * pow(1.0 - e, 2.0) * (0.6 + 0.4 * sin(tt * TAU * 3100.0)) * 0.9), false)]
	shots["repel"] = [_wav(_env_shot(0.6, func(tt, e): return (fmod(tt * (900.0 - 600.0 * e), 1.0) * 2.0 - 1.0) * (1.0 - e) * 0.45), false)]
	shots["craft"] = [_wav(_env_shot(0.8, func(tt, e): return rng.randf_range(-1.0, 1.0) * 0.3 * float(fmod(tt * 11.0, 1.0) < 0.6) * (1.0 - e)), false)]
	shots["tape"] = [_wav(_env_shot(0.25, func(tt, e): return (rng.randf_range(-0.5, 0.5) + sin(tt * TAU * 160.0)) * pow(1.0 - e, 4.0) * 0.6), false)]
	shots["decoded"] = [_wav(_env_shot(0.7, func(tt, e): return sin(tt * TAU * (660.0 if e < 0.33 else (880.0 if e < 0.66 else 1320.0))) * 0.4 * (1.0 - fmod(e * 3.0, 1.0) * 0.6)), false)]
	shots["win"] = [_wav(_env_shot(4.0, func(tt, e): return (sin(tt * TAU * 220.0) + sin(tt * TAU * 277.2) + sin(tt * TAU * 329.6) + sin(tt * TAU * 440.0)) * 0.15 * sin(e * PI)), false)]
	shots["lose"] = [_wav(_env_shot(4.0, func(tt, e): return (sin(tt * TAU * 55.0) + sin(tt * TAU * 58.3) + rng.randf_range(-0.3, 0.3)) * 0.3 * (1.0 - e)), false)]
	shots["mimic"] = [_wav(_env_shot(2.0, func(tt, e): return sin(tt * TAU * 1000.0 * (1.0 - e * 0.7)) * 0.5 * (1.0 - e) * float(fmod(tt * 6.0, 1.0) < 0.7)), false)]
	shots["breath"] = []
	for k in 2:
		var dur := 0.9 if k == 0 else 0.6
		var lpv := 0.08 if k == 0 else 0.14
		var br := PackedFloat32Array()
		br.resize(int(dur * RATE))
		var y2 := 0.0
		for i in br.size():
			var e := float(i) / br.size()
			y2 += (rng.randf_range(-1.0, 1.0) - y2) * lpv
			br[i] = y2 * sin(e * PI) * 0.5
		shots["breath"].append(_wav(br, false))
	shots["weaver"] = [_wav(_env_shot(3.0, func(tt, e): return (sin(tt * TAU * 33.0) + sin(tt * TAU * 49.5) + rng.randf_range(-0.2, 0.2)) * 0.4 * sin(e * PI)), false)]


func play(name: String, vol: float = 1.0, pitch: float = 1.0) -> void:
	if not shots.has(name):
		return
	var arr: Array = shots[name]
	var stream: AudioStreamWAV = arr[rng.randi_range(0, arr.size() - 1)]
	for p in shot_players:
		var ap := p as AudioStreamPlayer
		if not ap.playing:
			ap.stream = stream
			ap.volume_db = linear_to_db(maxf(vol, 0.0001))
			ap.pitch_scale = pitch
			ap.play()
			return
	var ap0 := shot_players[0] as AudioStreamPlayer
	ap0.stream = stream
	ap0.volume_db = linear_to_db(maxf(vol, 0.0001))
	ap0.pitch_scale = pitch
	ap0.play()


func on_event(e: Dictionary) -> void:
	match String(e.type):
		"siren": play("siren", 0.8)
		"ping": play("ping", 0.8)
		"bearing": play("bearing", 0.8)
		"loot", "pod_open": play("pickup", 0.9)
		"tape", "log": play("tape", 0.9)
		"flare_fire": play("flare", 0.9)
		"stalker_blind": play("blind", 0.7, rng.randf_range(0.8, 1.1))
		"lunge": play("lunge", 1.0)
		"breach": play("breach", 1.0)
		"ward_repel": play("repel", 0.6)
		"craft": play("craft", 0.8)
		"decoded": play("decoded", 0.8)
		"win": play("win", 0.9)
		"collapse", "boiler": play("lose", 0.9)
		"mimic_trap": play("mimic", 0.9)
		"weaver_near": play("weaver", 0.7)
		"weaver_drain": play("lunge", 0.7, 0.6)
		"heater", "flashlight", "radio", "gen_mode": play("switch", 0.6)
		"window_patch", "bridge", "dish_repaired": play("craft", 0.8)
		"tripflare": play("flare", 0.6, 1.3)


func _vol(name: String, v: float, delta: float, speed: float = 6.0) -> void:
	var p: AudioStreamPlayer = loops[name]
	var cur := db_to_linear(p.volume_db)
	var nv := lerpf(cur, clampf(v, 0.0, 1.5), clampf(delta * speed, 0.0, 1.0))
	p.volume_db = linear_to_db(maxf(nv, 0.00001))


func update_audio(delta: float, p_title: bool, camera: Camera3D) -> void:
	title_mode = p_title
	t += delta
	var outside := sim.inside != "station"
	var wind_amt: float = [0.25, 0.55, 1.0][sim.phase]
	if p_title:
		_vol("wind_out", 0.35, delta)
		_vol("wind_in", 0.0, delta)
		for k in ["static", "carrier", "dead_air", "crackle", "heater", "generator", "crank", "transmit"]:
			_vol(k, 0.0, delta)
		for w in whisper_players:
			(w as AudioStreamPlayer3D).volume_db = -80.0
		weaver_player.volume_db = -80.0
		return
	_vol("wind_out", wind_amt * (1.0 if outside and sim.inside == "" else 0.25), delta, 2.0)
	_vol("wind_in", wind_amt * (0.7 if not outside or sim.inside != "" else 0.0), delta, 2.0)
	var rd: Dictionary = sim.radio
	var on: bool = rd.get("on", false)
	var cl := float(rd.get("clarity", 0.0)) * float(rd.get("range", 0.0))
	var gate := HUD._beep_on(int(rd.get("pattern", 0)), t)
	if rd.get("skip", false):
		gate = false
	_vol("static", (clampf(float(rd.get("static", 0.0)), 0.0, 1.5) * 0.45) if on else 0.0, delta, 12.0)
	_vol("carrier", (cl * 0.55 * (1.0 if gate else 0.04)) if on else 0.0, delta, 40.0)
	(loops.carrier as AudioStreamPlayer).pitch_scale = 0.8 + int(rd.get("pattern", 0)) % 5 * 0.08
	_vol("dead_air", float(rd.get("dead", 0.0)) * 0.7 if on else 0.0, delta)
	_vol("crackle", clampf(float(rd.get("stalker", 0.0)), 0.0, 1.0) * 0.8 if on else 0.0, delta)
	_vol("heater", 0.35 if sim.heater_on else 0.0, delta)
	_vol("generator", ([0.0, 0.35, 0.6][sim.gen_mode] if sim.gen_output() > 0.0 else 0.0) * (1.0 if sim.inside == "station" else 0.12), delta, 2.0)
	_vol("crank", 0.5 if sim.cranking else 0.0, delta, 12.0)
	_vol("transmit", 0.25 if sim.transmitting else 0.0, delta)
	# positional whispers on the nearest wraiths
	var near: Array = []
	for st in sim.stalkers:
		if float(st.respawn) <= 0.0:
			near.append(st)
	near.sort_custom(func(a, b): return (a.pos as Vector2).distance_squared_to(sim.pos) < (b.pos as Vector2).distance_squared_to(sim.pos))
	for i in whisper_players.size():
		var wp: AudioStreamPlayer3D = whisper_players[i]
		if i < near.size():
			var sp: Vector2 = near[i].pos
			wp.global_position = Vector3(sp.x, sim.world.height(sp.x, sp.y) + 2.0, sp.y)
			wp.volume_db = -4.0 if float(near[i].blind) <= 0.0 else -14.0
		else:
			wp.volume_db = -80.0
	if sim.weaver.get("active", false):
		var wv: Vector2 = sim.weaver.pos
		weaver_player.global_position = Vector3(wv.x, sim.world.height(wv.x, wv.y) + 6.0, wv.y)
		weaver_player.volume_db = 2.0
	else:
		weaver_player.volume_db = -80.0
	# footsteps
	var moved := sim.pos.distance_to(last_pos)
	last_pos = sim.pos
	if moved < 2.0 and sim.moving:
		step_acc += moved
		var stride := 0.85 if sim.sprinting else (0.55 if sim.crouch else 0.7)
		if step_acc >= stride:
			step_acc = 0.0
			var v := 0.25 if sim.crouch else (0.7 if sim.sprinting else 0.5)
			if sim.inside != "":
				v *= 0.6
			play("step", v, rng.randf_range(0.85, 1.15))
	# breathing: faster and heavier when sprinting or freezing
	breath_t -= delta
	if breath_t <= 0.0:
		var heavy := sim.sprinting or sim.stamina < 40.0
		breath_t = (1.6 if heavy else 3.4) - sim.stiffness() * 0.8
		breathed.emit(heavy)
		if heavy or sim.stiffness() > 0.3:
			play("breath", 0.35 + sim.stiffness() * 0.3, rng.randf_range(0.9, 1.1))
