extends Node
## Every loop keeps playing; the sim's state only moves the volumes. That is the whole mix.

const LOOPS := ["wind", "linewind", "generator", "static", "heater", "buzz", "tape", "drift", "choir", "night"]
var sim = null
var loops := {}
var target := {}
var voice: AudioStreamPlayer
var pool: Array = []
var pool_i := 0
var cache := {}
var beat := 0.0
var master := 1.0
var music_only := false

func setup(s) -> void:
	sim = s
	for n in LOOPS:
		var st: AudioStreamOggVorbis = load("res://assets/sfx/%s_loop.ogg" % n)
		st.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.volume_db = -80.0
		add_child(p)
		p.play()
		loops[n] = p
		target[n] = 0.0
	voice = AudioStreamPlayer.new()
	add_child(voice)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)

func sfx(n: String, vol := 1.0, pitch := 1.0) -> void:
	if not cache.has(n):
		cache[n] = load("res://assets/sfx/%s.ogg" % n)
	var p: AudioStreamPlayer = pool[pool_i]
	pool_i = (pool_i + 1) % pool.size()
	p.stream = cache[n]
	p.volume_db = linear_to_db(maxf(vol, 0.001))
	p.pitch_scale = pitch
	p.play()

func say(clip: String, rate: float) -> void:
	voice.stream = load("res://assets/voice/%s.ogg" % clip)
	voice.pitch_scale = rate
	voice.play()

func hush() -> void:
	voice.stop()

func update(dt: float) -> void:
	for n in LOOPS:
		target[n] = 0.0
	var night: bool = sim.phase == "night"
	target.wind = 0.30 + 0.12 * float(sim.night - 1) if sim.phase != "dawn" and sim.phase != "end" else 0.07
	target.night = {"title": 0.55, "night": 0.10, "dawn": 0.2, "end": 0.5, "over": 0.25}.get(sim.phase, 0.1)
	if sim.gen_on():
		target.generator = 0.13 if night else 0.08
	if sim.heater_on() and night:
		target.heater = 0.05 + 0.05 * sim.heat_share()
	var clear := 1.0
	if night:
		if sim.crawler > 0.0:
			target.buzz = 0.42
		if sim.tape.state in ["rec", "play"]:
			target.tape = 0.4
		var c: Dictionary = sim.active_call()
		var st: float = sim.line_static()
		clear = 1.0 - st * 0.45
		if not c.is_empty():
			target.static = 0.05 + st * 0.42
			target.linewind = sim.world.wind_of(c, sim.night) * 0.5
			if sim.lines[sim.active].state == "open":
				if c.kind == "drift": target.drift = 0.75
				if c.kind == "choir": target.choir = 0.8
			_heart(dt, c)
		else:
			var k := 0
			for l in sim.lines:
				if l != null and l.call.kind == "choir":
					k += 1
			target.choir = 0.10 * k
			var sg: float = sim.log_signal()
			if sim.world.data.logs.size() >= sim.night and not sim.logs_found[sim.night - 1] and sg > 0.0:
				target.static = 0.10 + 0.22 * sg
				target.drift = 0.12 * sg
	var duck := 0.6 if voice.playing else 1.0
	for n in LOOPS:
		var p: AudioStreamPlayer = loops[n]
		var want: float = target[n] * (duck if n in ["wind", "generator", "night", "static", "linewind"] else 1.0)
		var cur := db_to_linear(p.volume_db)
		p.volume_db = linear_to_db(maxf(lerpf(cur, want, 1.0 - exp(-dt * 7.0)), 0.0001))
	voice.volume_db = linear_to_db(1.25 * clear)

func _heart(dt: float, c: Dictionary) -> void:
	if float(c.bpm) <= 0.0 or sim.tape.state == "play" or sim.lines[sim.active].state != "open":
		return
	beat += dt * float(c.bpm) / 60.0
	if beat >= 1.0:
		beat -= 1.0
		sfx("heart", 0.42)
		if (c.tells as Array).has("echo"):
			get_tree().create_timer(0.17).timeout.connect(func(): sfx("heart", 0.24, 0.94))
