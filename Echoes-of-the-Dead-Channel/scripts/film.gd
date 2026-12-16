extends Node
## Film director: drives the real game to record the walkthrough, the trailer and the
## screenshots. Not used in normal play.
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film walkthrough cues.json
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film trailer
##   godot --path . --fixed-fps 30 -- --film stills /absolute/output/folder

var game
var mode := ""
var arg := ""
var scenes: Array = []
var si := -1
var t := 0.0
var dur := 1.0
var actions: Array = []
var tick := Callable()
var cam_fn := Callable()
var fade_in := 0.35
var fade_out := 0.3
var black := false
var frames := 0
var cues := {}
var preview := OS.get_environment("ECHOES_PREVIEW")
var shot_i := 0

# What the virtual player is doing right now.
var goal = null
var stop_at := 0.3
var look_pt = null
var yaw_t := 0.0
var pitch_t := -0.04
var turn_rate := 4.5
var dial_t := -1.0
var dial_rate := 4.0
var hold_use := false
var gain := false
var sprint := false
var crouch := false
var edges := {}

func owns_camera() -> bool:
	return cam_fn.is_valid()

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--film")
	mode = args[i + 1] if args.size() > i + 1 else "stills"
	arg = args[i + 2] if args.size() > i + 2 else ""
	game.profile.reset()
	game.profile.copper = 11
	game.profile.tubes = 6
	game.profile.logs = [1, 2, 3]
	game.film_input = _drive
	match mode:
		"walkthrough":
			cues = JSON.parse_string(FileAccess.get_file_as_string(arg))
			scenes = _walkthrough()
		"trailer":
			scenes = _trailer()
		_:
			game.audio.enabled = false
			if arg == "":
				arg = OS.get_user_data_dir() + "/stills"
			DirAccess.make_dir_recursive_absolute(arg)
			scenes = _stills()
			fade_in = 0.0
			fade_out = 0.0
	var only := OS.get_environment("ECHOES_ONLY")
	if only != "":
		var names := only.split(",")
		scenes = scenes.filter(func(d: Dictionary) -> bool: return names.has(d.name))
	_next()

func _drive(delta: float) -> Dictionary:
	var s: Sim = game.sim
	var inp := {}
	if goal != null:
		var to: Vector2 = goal - s.pos
		if to.length() > stop_at:
			var nxt := s.route_step(s.pos, goal)
			var d: Vector2 = nxt - s.pos
			if d.length() > 0.01:
				d = d.normalized()
				if look_pt == null:
					yaw_t = atan2(-d.x, -d.y)
				var f := Vector2(-sin(game.yaw), -cos(game.yaw))
				var r := Vector2(cos(game.yaw), -sin(game.yaw))
				inp.move = Vector2(d.dot(r), d.dot(f))
		else:
			goal = null
	if look_pt != null:
		var v: Vector2 = look_pt - s.pos
		if v.length() > 0.2:
			yaw_t = atan2(-v.x, -v.y)
	game.yaw = lerp_angle(game.yaw, yaw_t, 1.0 - exp(-turn_rate * delta))
	game.pitch = lerpf(game.pitch, pitch_t, 1.0 - exp(-turn_rate * delta))
	inp.yaw = game.yaw
	if dial_t >= 0.0:
		inp.dial_set = move_toward(s.dial, dial_t, dial_rate * delta)
	inp.use_held = hold_use
	inp.gain = gain
	inp.sprint = sprint
	inp.crouch = crouch
	for k in edges:
		inp[k] = edges[k]
	edges.clear()
	return inp

func _reset_ctl() -> void:
	goal = null; look_pt = null; stop_at = 0.3; turn_rate = 4.5
	pitch_t = -0.04; dial_t = -1.0; dial_rate = 4.0
	hold_use = false; gain = false; sprint = false; crouch = false
	edges = {}
	actions = []
	tick = Callable()
	cam_fn = Callable()
	black = false
	game.hud.caption = ""
	game.hud.caption_a = 0.0
	game.hud.cinematic = false
	game.hud.touch = false
	game.touch.visible = false
	game.rig.base = Vector3(0.215, -0.165, -0.43)

func _next() -> void:
	si += 1
	if si >= scenes.size():
		print("film done, frames=", frames)
		get_tree().quit()
		return
	_reset_ctl()
	var sc: Dictionary = scenes[si]
	t = 0.0
	dur = float(sc.get("dur", cues.get(sc.name, 6.0)))
	(sc.setup as Callable).call()
	if mode != "stills":
		print("scene %s frame %d dur %.2f" % [sc.name, frames, dur])

func _process(delta: float) -> void:
	if si >= scenes.size():
		return
	frames += 1
	t += delta
	while not actions.is_empty() and t >= actions[0][0]:
		var a: Array = actions.pop_front()
		(a[1] as Callable).call()
	if tick.is_valid():
		tick.call(t)
	if cam_fn.is_valid() and game.view:
		var c: Array = cam_fn.call(t)
		game.cam.position = c[0]
		game.cam.look_at(c[1])
	var b := 1.0 if black else 0.0
	if not black:
		if fade_in > 0.0 and t < fade_in:
			b = 1.0 - t / fade_in
		if fade_out > 0.0 and t > dur - fade_out:
			b = maxf(b, (t - (dur - fade_out)) / fade_out)
	game.post_mat.set_shader_parameter("blackout", clampf(b, 0.0, 1.0))
	if preview != "" and shot_i < 4 and t >= dur * [0.2, 0.47, 0.72, 0.93][shot_i]:
		var pv := get_viewport().get_texture().get_image()
		pv.resize(320, 180)
		pv.save_png("%s/%02d_%s_%d.png" % [preview, si, scenes[si].name, shot_i])
		shot_i += 1
	if t >= dur:
		shot_i = 0
		if mode == "stills":
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [arg, scenes[si].name])
			print("saved ", scenes[si].name)
		_next()

func at(time: float, f: Callable) -> void:
	actions.append([time, f])
	actions.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

# ------------------------------------------------------------- staging helpers
func P(x: float, y: float) -> Vector2:
	return Vector2((x + 0.5) * Rules.CELL, (y + 0.5) * Rules.CELL)

func V(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, h, p.y)

func run(sector: int, cell: Vector2, yaw: float, dial: float, msg := false) -> Sim:
	game.start_run(sector, 7)
	var s: Sim = game.sim
	s.god = true
	s.time_left = 263.0
	s.pos = P(cell.x, cell.y)
	s.dial = dial
	game.yaw = yaw
	yaw_t = yaw
	game.pitch = -0.04
	game.cam.position = Vector3(s.pos.x, 1.66, s.pos.y)
	if not msg:
		game.hud.clear()
	for st in s.statics:
		park(st)
	return s

func park(st: Dictionary) -> void:
	st.pos = Vector2(-999, -999)
	st.path = [st.pos, st.pos]
	st.wp = 0
	st.state = "stunned"
	st.timer = 9999.0

func place(st: Dictionary, path: Array, face := 0.0) -> void:
	st.pos = path[0]
	st.path = path if path.size() > 1 else [path[0], path[0]]
	st.wp = 1
	st.state = "patrol"
	st.lock = 0.0
	st.timer = 0.0
	st.face = face

func press(k: String) -> void:
	edges[k] = true

func cinematic() -> void:
	game.hud.cinematic = true
	game.hud.clear()
	game.rig.visible = false

func card(text: String, sub := "", start := 0.0, length := 99.0) -> void:
	var prev := tick
	tick = func(tt: float) -> void:
		if prev.is_valid():
			prev.call(tt)
		var lt := tt - start
		if lt >= 0.0 and lt <= length:
			game.hud.caption = text
			game.hud.caption_sub = sub
			game.hud.caption_a = clampf(minf(lt * 3.0, (length - lt) * 3.0), 0.0, 1.0)
		else:
			game.hud.caption_a = 0.0

func orbit(centre: Vector3, radius: float, height: float, a0: float, speed: float, look_h: float) -> void:
	cam_fn = func(tt: float) -> Array:
		var a := a0 + tt * speed
		return [centre + Vector3(cos(a) * radius, height, sin(a) * radius), centre + Vector3(0, look_h, 0)]

func dolly(a: Vector3, b: Vector3, look_a: Vector3, look_b: Vector3) -> void:
	cam_fn = func(tt: float) -> Array:
		var k := smoothstep(0.0, 1.0, clampf(tt / dur, 0.0, 1.0)) * 0.6 + clampf(tt / dur, 0.0, 1.0) * 0.4
		return [a.lerp(b, k), look_a.lerp(look_b, k)]

func sc(name_: String, setup: Callable, d := -1.0) -> Dictionary:
	var out := {"name": name_, "setup": setup}
	if d > 0.0:
		out.dur = d
	return out

# ------------------------------------------------------------- walkthrough
func _walkthrough() -> Array:
	var out: Array = []
	out.append(sc("title", func() -> void:
		game.open_title()))
	out.append(sc("booth", func() -> void:
		game.open_booth()
		at(dur * 0.36, func() -> void:
			game.menus.tab = "bench"
			game.menus.booth())
		at(dur * 0.58, func() -> void:
			game.menus.tab = "rig"
			game.menus.booth())
		at(dur * 0.82, func() -> void:
			game.menus.tab = "sectors"
			game.menus.booth())))
	out.append(sc("rig", func() -> void:
		run(1, Vector2(7, 7), -1.571, 98.0)
		goal = P(8.6, 7)
		at(6.8, func() -> void:
			goal = P(10.6, 7))
		at(3.5, func() -> void:
			dial_t = 103.5
			dial_rate = 2.0)))
	out.append(sc("salvage", func() -> void:
		run(1, Vector2(8, 1), -1.571, 97.4)
		look_pt = P(12, 1.3)
		at(6.4, func() -> void:
			pitch_t = -0.2)
		at(2.0, func() -> void:
			dial_t = 105.1
			dial_rate = 2.4)
		at(5.6, func() -> void:
			goal = P(11.55, 1))
		at(9.3, func() -> void:
			press("use")
			pitch_t = -0.04)))
	out.append(sc("log", func() -> void:
		run(1, Vector2(9.5, 1.2), 1.571, 102.5)
		look_pt = P(7, 1)
		dial_t = 98.8
		dial_rate = 1.6
		at(3.4, func() -> void:
			goal = P(7.45, 1))
		at(float(cues.get("log_voice", 7.0)), func() -> void:
			press("use"))
		at(float(cues.get("log_voice", 7.0)) + 0.6, func() -> void:
			look_pt = null
			yaw_t = 3.6)))
	out.append(sc("static", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 100.8)
		place(s.statics[0], [P(9.1, 7)], -1.571)
		look_pt = P(10, 7)
		at(2.6, func() -> void:
			dial_t = 94.25
			dial_rate = 2.2)
		tick = func(tt: float) -> void:
			var st: Dictionary = game.sim.statics[0]
			st.lock = minf(st.lock, 0.35)
			st.face = lerp_angle(-1.571, 1.571, smoothstep(dur - 3.4, dur - 1.6, tt))))
	out.append(sc("lunge", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 94.6)
		place(s.statics[0], [P(9.9, 7)], 1.571)
		look_pt = P(10, 7)
		at(1.6, func() -> void:
			dial_t = 93.6
			dial_rate = 1.0)
		var fired := [-1.0]
		tick = func(tt: float) -> void:
			var st: Dictionary = game.sim.statics[0]
			if st.state == "hunt" and fired[0] < 0.0:
				fired[0] = tt
			if fired[0] >= 0.0 and tt > fired[0] + 0.75 and fired[0] < 900.0:
				fired[0] = 999.0
				dial_t = -1.0
				press("detune")))
	out.append(sc("decoy", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 94.35)
		place(s.statics[0], [P(8.65, 7)], 1.571)
		look_pt = P(10, 7)
		at(2.6, func() -> void:
			press("decoy"))
		at(dur - 3.2, func() -> void:
			look_pt = null
			goal = P(7, 3.6))
		tick = func(tt: float) -> void:
			var st: Dictionary = game.sim.statics[0]
			st.lock = minf(st.lock, 0.3)
			if tt < 2.6:
				st.state = "patrol"
				st.pos = P(8.65, 7)
				st.face = 1.571))
	out.append(sc("gain", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 94.3)
		place(s.statics[0], [P(10.85, 7)], 1.571)
		look_pt = P(13, 7)
		at(2.3, func() -> void:
			gain = true)
		at(dur - 1.6, func() -> void:
			gain = false)
		tick = func(_tt: float) -> void:
			var st: Dictionary = game.sim.statics[0]
			st.lock = minf(st.lock, 0.3)
			st.state = "patrol"
			st.pos = P(10.85, 7)))
	out.append(sc("objective", func() -> void:
		var s := run(1, Vector2(17.6, 14), -1.571, 101.0)
		dial_t = 103.2
		dial_rate = 2.0
		look_pt = P(20, 14)
		at(1.5, func() -> void:
			goal = P(19.6, 14))
		at(3.5, func() -> void:
			press("use"))
		at(4.6, func() -> void:
			game.sim.pos = P(19, 9.3)
			game.yaw = 0.0
			look_pt = null
			yaw_t = 0.0
			goal = P(19, 6.72)
			stop_at = 0.25
			dial_t = 99.5)
		at(6.9, func() -> void:
			hold_use = true)
		at(9.4, func() -> void:
			hold_use = false
			goal = P(19, 2.55)
			dial_t = 101.7)
		at(11.9, func() -> void:
			yaw_t = 0.0
			hold_use = true)
		at(17.6, func() -> void:
			hold_use = false)))
	out.append(sc("water", func() -> void:
		var s := run(2, Vector2(5.6, 9), -1.571, 99.0)
		s.t = 4.0
		goal = P(7.6, 9)
		look_pt = P(11, 10)
		pitch_t = -0.2
		at(9.2, func() -> void:
			look_pt = null
			pitch_t = -0.08
			goal = P(14.2, 9))))
	out.append(sc("repeater", func() -> void:
		var s := run(2, Vector2(5, 12.3), PI, 100.6)
		s.repeaters[0].ring = 1.2
		look_pt = P(5.35, 17)
		goal = P(5, 14.5)
		at(dur * 0.42, func() -> void:
			dial_t = 96.1
			dial_rate = 3.2)
		at(dur * 0.72, func() -> void:
			dial_t = 95.4
			dial_rate = 1.5)))
	out.append(sc("fuse", func() -> void:
		run(2, Vector2(20, 15.2), PI, 104.5)
		look_pt = P(20, 17.6)
		at(1.2, func() -> void:
			dial_t = 100.8
			dial_rate = 2.4)
		at(4.6, func() -> void:
			goal = P(22.55, 15.55)
			look_pt = P(23.45, 16.0))
		for k in 4:
			at(6.6 + k * 0.75, func() -> void:
				edges["switch"] = game.sim.fusebox.order[game.sim.fusebox.entered.size()])))
	out.append(sc("deadair", func() -> void:
		var s := run(1, Vector2(8.2, 2), -1.571, 99.0)
		s.time_left = 0.6
		look_pt = P(15, 2)
		at(1.0, func() -> void:
			game.sim.fog_front = 40.0)
		at(dur * 0.55, func() -> void:
			look_pt = null
			sprint = true
			goal = P(2.5, 2.3)
			turn_rate = 6.0)))
	out.append(sc("roof", func() -> void:
		var s := run(3, Vector2(10, 16.2), 0.0, 92.25)
		s.time_left = 214.0
		place(s.statics[0], [P(8.6, 13.6), P(11.4, 13.6)], -1.571)
		place(s.statics[1], [P(11.4, 13.0), P(8.6, 13.0)], 1.571)
		pitch_t = 0.06
		at(dur * 0.3, func() -> void:
			dial_t = 95.45
			dial_rate = 5.0)
		at(dur * 0.58, func() -> void:
			dial_t = 98.6
			dial_rate = 3.0
			pitch_t = -0.04
			goal = P(10, 10.45))
		at(dur * 0.58 + 3.4, func() -> void:
			hold_use = true)
		tick = func(_tt: float) -> void:
			for st in game.sim.statics:
				st.lock = minf(st.lock, 0.3)
				st.state = "patrol"))
	out.append(sc("win", func() -> void:
		var s := run(3, Vector2(10, 10.45), 0.0, 106.1)
		s.console.idx = 2
		s.console.progress = 0.5
		at(0.4, func() -> void:
			hold_use = true)
		at(3.9, func() -> void:
			hold_use = false
			game._finish())))
	out.append(sc("touch", func() -> void:
		game._enable_touch()
		run(1, Vector2(7.4, 1), -1.571, 97.4)
		game.touch.visible = true
		look_pt = P(12, 1)
		at(1.4, func() -> void:
			dial_t = 105.1
			dial_rate = 2.0)
		at(3.6, func() -> void:
			goal = P(10.6, 1))))
	out.append(sc("end", func() -> void:
		game.open_title()
		game.menus.clear()
		game.state = "film"
		cinematic()
		orbit(Vector3(31.5, 0, 27), 31.0, 9.0, 1.4, 0.05, 12.5)
		card("ECHOES OF THE DEAD CHANNEL", "Playable demo  -  made in Godot 4.7", 0.6)))
	return out

# ------------------------------------------------------------- trailer (72 bpm, cuts on the beat)
func _trailer() -> Array:
	var B := 25.0 / 30.0
	var out: Array = []
	out.append(sc("spire", func() -> void:
		game.open_title()
		game.menus.clear()
		game.state = "film"
		cinematic()
		orbit(Vector3(31.5, 0, 27), 34.0, 6.0, 0.3, 0.055, 13.0)
		card("KDCH  88 - 108", "", 0.8, 4.6), B * 8))
	out.append(sc("under", func() -> void:
		run(2, Vector2(3, 7), PI, 99.0)
		cinematic()
		dolly(V(P(2.2, 9), 0.95), V(P(10.5, 9), 1.25), V(P(8, 9), 1.0), V(P(13, 9), 1.0))
		card("THE STATION WENT UNDER.", "", 1.2, 4.6), B * 8))
	out.append(sc("didnt", func() -> void:
		run(1, Vector2(2, 2), 0.0, 99.0)
		cinematic()
		dolly(V(P(7.2, 7), 1.7), V(P(13.5, 7), 1.55), V(P(15, 7), 1.5), V(P(15.3, 7), 1.5))
		card("THE BROADCAST DIDN'T.", "", 1.2, 4.6), B * 8))
	out.append(sc("cantsee", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 101.5)
		place(s.statics[0], [P(9.2, 7)], 1.571)
		look_pt = P(10, 7)
		game.hud.cinematic = false
		at(2.7, func() -> void:
			dial_t = 94.25
			dial_rate = 3.6)
		tick = func(_tt: float) -> void:
			game.sim.statics[0].lock = minf(game.sim.statics[0].lock, 0.3)
		card("YOU CAN'T SEE THEM", "", 0.2, 2.6), B * 8))
	out.append(sc("tunein", func() -> void:
		var s := run(1, Vector2(2, 2), 0.0, 99.0)
		place(s.statics[0], [P(11.5, 7)], 1.571)
		s.statics[0].state = "stunned"
		s.statics[0].timer = 999.0
		cinematic()
		game.view.force_reveal = 1.0
		cam_fn = func(tt: float) -> Array:
			var c := V(P(11.5, 7), 0)
			var a := PI * 0.78 + tt * 0.14
			return [c + Vector3(cos(a) * 2.9, 1.55, sin(a) * 1.15), c + Vector3(0, 1.5, 0)]
		card("UNTIL YOU TUNE IN.", "", 0.8, 3.6), B * 6))
	out.append(sc("lunge", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 93.6)
		place(s.statics[0], [P(10.0, 7)], 1.571)
		s.statics[0].lock = 0.35
		look_pt = P(10, 7)
		game.hud.cinematic = true, B * 7))
	out.append(sc("hear", func() -> void:
		run(1, Vector2(2, 2), 0.0, 99.0)
		cinematic()
		black = true
		game.audio.play("screech", 0.9, 0.7)
		card("THEY CAN HEAR YOU.", "", 0.1, B * 4 - 0.1), B * 4))
	out.append(sc("phone", func() -> void:
		var s := run(2, Vector2(5, 12), PI, 95.4)
		s.repeaters[0].ring = 0.3
		cinematic()
		game.view.force_reveal = 1.0
		dolly(V(P(4.2, 13.6), 1.5), V(P(5.2, 15.4), 1.45), V(P(5, 17), 1.5), V(P(5, 17), 1.6)), B * 5))
	out.append(sc("loot", func() -> void:
		run(1, Vector2(18.3, 14), -1.571, 99.5)
		look_pt = P(20, 14)
		game.hud.cinematic = true
		dial_t = 103.2
		dial_rate = 4.5
		at(1.3, func() -> void:
			goal = P(19.6, 14)), B * 4))
	out.append(sc("decoy", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 94.35)
		place(s.statics[0], [P(8.65, 7)], 1.571)
		look_pt = P(10, 7)
		game.hud.cinematic = true
		at(0.9, func() -> void:
			press("decoy"))
		tick = func(tt: float) -> void:
			var st: Dictionary = game.sim.statics[0]
			st.lock = minf(st.lock, 0.3)
			if tt < 0.9:
				st.state = "patrol"
				st.pos = P(8.65, 7)
				st.face = 1.571, B * 5))
	out.append(sc("door", func() -> void:
		var s := run(1, Vector2(19, 8.6), 0.0, 99.5)
		s.carried.keycard = true
		s.doors[0].progress = 0.55
		goal = P(19, 6.72)
		stop_at = 0.25
		game.hud.cinematic = true
		at(1.5, func() -> void:
			hold_use = true), B * 5))
	out.append(sc("emp", func() -> void:
		var s := run(3, Vector2(10, 16), 0.0, 92.2)
		place(s.statics[0], [P(10, 12.6), P(10, 16)], PI)
		look_pt = P(10, 12)
		game.hud.cinematic = true
		at(1.6, func() -> void:
			press("flare"))
		tick = func(tt: float) -> void:
			if tt < 1.6:
				game.sim.statics[0].lock = minf(game.sim.statics[0].lock, 0.3)
				game.sim.statics[0].state = "patrol", B * 5))
	out.append(sc("deadair", func() -> void:
		var s := run(1, Vector2(9.5, 2), -1.571, 99.0)
		s.time_left = 0.05
		look_pt = P(15, 2)
		game.hud.cinematic = true
		at(0.3, func() -> void:
			game.sim.fog_front = 40.0)
		at(2.8, func() -> void:
			look_pt = null
			sprint = true
			goal = P(2.5, 2.3)
			turn_rate = 7.0)
		card("RUN.", "", 2.9, 2.0), B * 7))
	out.append(sc("roof", func() -> void:
		var s := run(3, Vector2(10, 16), 0.0, 92.0)
		place(s.statics[0], [P(5, 13), P(15, 13)], -1.571)
		place(s.statics[1], [P(15, 16), P(5, 16)], 1.571)
		cinematic()
		game.view.force_reveal = 1.0
		game.view.lightning_t = 1.6
		dolly(V(P(3.2, 17), 1.5), V(P(9.5, 17.2), 2.6), V(P(10, 10), 4.5), V(P(10, 9), 8.5))
		tick = func(_tt: float) -> void:
			for st in game.sim.statics:
				st.state = "patrol"
				st.lock = 0.0, B * 8))
	out.append(sc("beacon", func() -> void:
		var s := run(3, Vector2(10, 10.45), 0.0, 106.1)
		s.console.idx = 2
		s.console.progress = 0.72
		game.hud.cinematic = true
		at(0.2, func() -> void:
			hold_use = true)
		at(1.9, func() -> void:
			hold_use = false
			cinematic()
			game.view.lightning_t = 0.6
			orbit(Vector3(31.5, 0, 27), 27.0, 5.0, 1.75, 0.06, 16.0)), B * 6))
	out.append(sc("end", func() -> void:
		game.open_title()
		game.menus.clear()
		game.state = "film"
		cinematic()
		orbit(Vector3(31.5, 0, 27), 36.0, 10.0, 2.2, 0.035, 12.0)
		card("ECHOES OF THE DEAD CHANNEL", "PLAYABLE DEMO   -   PC & MOBILE", 0.6), B * 12))
	return out

# ------------------------------------------------------------- screenshots
func _stills() -> Array:
	var out: Array = []
	out.append(sc("01_title", func() -> void:
		game.clock = 3.0
		game.open_title(), 1.5))
	out.append(sc("02_the_spire", func() -> void:
		game.open_title()
		game.menus.clear()
		game.state = "film"
		cinematic()
		game.view.lightning_t = 1.97
		orbit(Vector3(31.5, 0, 27), 33.0, 4.0, 1.25, 0.0, 14.0), 1.5))
	out.append(sc("03_the_static", func() -> void:
		var s := run(1, Vector2(2, 2), 0.0, 99.0)
		place(s.statics[0], [P(11.5, 7)], 1.9)
		s.statics[0].state = "stunned"
		s.statics[0].timer = 999.0
		cinematic()
		game.view.force_reveal = 1.0
		cam_fn = func(_tt: float) -> Array:
			return [V(P(10.35, 7.2), 1.45), V(P(11.7, 6.95), 1.55)], 1.5))
	out.append(sc("04_flooded_vault", func() -> void:
		run(2, Vector2(3, 7), PI, 99.0)
		cinematic()
		cam_fn = func(_tt: float) -> Array:
			return [V(P(2.0, 9.25), 1.0), V(P(10, 9), 1.25)], 1.5))
	out.append(sc("05_the_repeater", func() -> void:
		run(2, Vector2(5, 12), PI, 95.4)
		cinematic()
		game.view.force_reveal = 1.0
		cam_fn = func(_tt: float) -> Array:
			return [V(P(4.35, 15.0), 1.5), V(P(5.15, 17), 1.55)], 1.5))
	out.append(sc("06_dead_air", func() -> void:
		var s := run(1, Vector2(9.5, 2), -1.571, 99.0)
		s.time_left = 0.05
		cinematic()
		at(0.3, func() -> void:
			game.sim.fog_front = 37.0)
		cam_fn = func(_tt: float) -> Array:
			return [V(P(7.3, 1.8), 1.6), V(P(14, 1.6), 1.6)], 1.6))
	out.append(sc("07_rooftop_statics", func() -> void:
		var s := run(3, Vector2(10, 16), 0.0, 92.0)
		place(s.statics[0], [P(8.2, 13.3)], -0.6)
		place(s.statics[1], [P(12.3, 14.1)], 0.7)
		cinematic()
		game.view.force_reveal = 1.0
		cam_fn = func(_tt: float) -> Array:
			return [V(P(10.2, 17.1), 1.35), V(P(10, 10), 5.6)]
		tick = func(_tt: float) -> void:
			for st in game.sim.statics:
				st.state = "stunned"
				st.timer = 99.0, 1.5))
	out.append(sc("08_salvage_frequency", func() -> void:
		run(1, Vector2(10.95, 1.0), -1.571, 105.1)
		look_pt = P(12, 1.3)
		pitch_t = -0.28, 2.2))
	out.append(sc("09_locking_on", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 93.6)
		place(s.statics[0], [P(9.15, 7)], 1.571)
		look_pt = P(10, 7)
		tick = func(_tt: float) -> void:
			game.sim.statics[0].lock = 0.72, 2.0))
	out.append(sc("10_it_hears_you", func() -> void:
		var s := run(1, Vector2(7, 7), -1.571, 93.6)
		place(s.statics[0], [P(8.3, 7.1)], 1.571)
		s.statics[0].state = "hunt"
		look_pt = P(10, 7)
		tick = func(_tt: float) -> void:
			game.sim.statics[0].state = "hunt"
			game.sim.statics[0].lock = 1.0
			game.sim.statics[0].pos = P(8.25, 7.08), 1.7))
	out.append(sc("11_magnetic_lock", func() -> void:
		var s := run(1, Vector2(19, 7.35), 0.0, 99.5)
		s.carried.keycard = true
		at(0.2, func() -> void:
			hold_use = true)
		tick = func(_tt: float) -> void:
			game.sim.doors[0].progress = 0.6, 2.0))
	out.append(sc("12_transmitter_restored", func() -> void:
		var s := run(1, Vector2(19.1, 3.3), 0.12, 101.7)
		s.doors[0].open = true
		s.transmitter.done = true
		s.transmitter.progress = 1.0
		game.hud.say("Sub-station restored. Get back to the elevator.", 9.0), 2.0))
	out.append(sc("13_reel_recovered", func() -> void:
		run(1, Vector2(8.0, 1.0), 1.571, 98.8)
		look_pt = P(7, 1.3)
		pitch_t = -0.26
		game.hud.subtitle("REEL 01", Rules.LOGS[1], 30.0), 2.2))
	out.append(sc("14_fuse_order", func() -> void:
		run(2, Vector2(20, 15.3), PI, 100.8), 2.0))
	out.append(sc("15_safe_booth", func() -> void:
		game.open_booth()
		game.menus.tab = "rig"
		game.menus.booth(), 1.5))
	out.append(sc("16_touch_controls", func() -> void:
		game._enable_touch()
		run(1, Vector2(9.3, 1), -1.571, 105.1)
		game.touch.visible = true
		look_pt = P(12, 1.2)
		pitch_t = -0.1, 2.2))
	return out
