extends Node
## Film director. It drives the real game (the same sim, view, HUD and audio as normal play) to record screenshots,
## the narrated walkthrough and the music-only trailer. Not used in normal play.
##
##   godot --path . -- --film stills --out C:/path/to/folder
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film walkthrough      (env THAW_CUES = cue json)
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film trailer
## Env: THAW_ONLY=name1,name2 renders only those scenes.  THAW_PREVIEW=dir saves small preview frames.

const SimC = preload("res://scripts/sim.gd")
const Bot = preload("res://tests/bot.gd")
const Trailer = preload("res://scripts/film_trailer.gd")
const Walk = preload("res://scripts/film_walkthrough.gd")
const SEED := 23

var main
var mode := ""
var out := ""
var scenes: Array = []
var si := -1
var t := 0.0
var dur := 1.0
var frames := 0
var cues := {}
var fade_in := 0.35
var fade_out := 0.3
var black := false
var shot_i := 0
var preview := OS.get_environment("THAW_PREVIEW")

var actions: Array = []
var tick_fn := Callable()
var cam_fn := Callable()
var follow_on := true
var yaw_off := 0.0
var goal = null
var stop_at := 0.7
var run_f := false
var drill_f := false
var auto := false
var bot_mem := {}
var edges: Array = []

var layer: CanvasLayer
var fade_rect: ColorRect
var card_a: Label
var card_b: Label
var card_t := ""
var card_s := ""
var card_k := 0.0


func run(m, md: String, o: String) -> void:
	main = m
	mode = md
	out = o
	layer = CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 1)
	fade_rect.size = get_viewport().get_visible_rect().size
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade_rect)
	card_a = _label(76, Color(0.93, 0.98, 1.0), -0.06)
	card_b = _label(30, Color(1.0, 0.82, 0.55), 0.07)
	main.audio.muted = (mode == "stills")
	match mode:
		"walkthrough":
			var cf := OS.get_environment("THAW_CUES")
			cues = JSON.parse_string(FileAccess.get_file_as_string(cf)) if cf != "" else {}
			scenes = Walk.scenes(self)
		"trailer":
			scenes = Trailer.scenes(self)
			fade_in = 0.0
			fade_out = 0.0
		_:
			if out == "":
				out = OS.get_user_data_dir() + "/stills"
			DirAccess.make_dir_recursive_absolute(out)
			scenes = stills()
			fade_in = 0.0
			fade_out = 0.0
	var only := OS.get_environment("THAW_ONLY")
	if only != "":
		var names := only.split(",")
		scenes = scenes.filter(func(d: Dictionary) -> bool: return names.has(d["name"]))
	_next()


func _label(sz: int, col: Color, y: float) -> Label:
	var l := Label.new()
	var vs := get_viewport().get_visible_rect().size
	l.size = vs
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0.02, 0.06, 0.95))
	l.add_theme_constant_override("outline_size", 10)
	l.position = Vector2(0, y * vs.y)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate = Color(1, 1, 1, 0)
	layer.add_child(l)
	return l


# ------------------------------------------------------------------ scene runner
func sc(name: String, d: float, setup: Callable) -> Dictionary:
	return {"name": name, "dur": d, "setup": setup}


func at(time: float, f: Callable) -> void:
	actions.append([time, f])
	actions.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))


func press(a: String) -> void:
	edges.append(a)


func card(text: String, sub: String = "") -> void:
	card_t = text
	card_s = sub
	card_a.text = text
	card_b.text = sub


func _reset() -> void:
	actions = []
	tick_fn = Callable()
	cam_fn = Callable()
	follow_on = true
	yaw_off = 0.0
	goal = null
	stop_at = 0.7
	run_f = false
	drill_f = false
	auto = false
	bot_mem = {}
	edges = []
	black = false
	card("")
	card_k = 0.0
	main.view.free_cam = false
	main.hud.hud_on = true
	main.hud.msgs.clear()
	main.hud.hit_flash = 0.0


func _next() -> void:
	si += 1
	if si >= scenes.size():
		print("film done, frames=", frames)
		get_tree().quit()
		return
	_reset()
	var s: Dictionary = scenes[si]
	t = 0.0
	dur = float(cues.get(s["name"], s.get("dur", 5.0)))
	(s["setup"] as Callable).call()
	if mode != "stills":
		print("scene %s frame %d dur %.2f" % [s["name"], frames, dur])


func _process(delta: float) -> void:
	if si >= scenes.size():
		return
	frames += 1
	t += delta
	while not actions.is_empty() and t >= float(actions[0][0]):
		var a: Array = actions.pop_front()
		(a[1] as Callable).call()
	if tick_fn.is_valid():
		tick_fn.call(t)
	if follow_on and not cam_fn.is_valid():
		main.view.cam_yaw = lerp_angle(main.view.cam_yaw, float(main.sim.facing) + PI + yaw_off, 1.0 - exp(-2.2 * delta))
	if cam_fn.is_valid():
		var c: Array = cam_fn.call(t)
		main.view.look(c[0], c[1], float(c[2]) if c.size() > 2 else 62.0)
	main.tick(delta, _drive_input())
	# fades and cards
	var b := 1.0 if black else 0.0
	if not black:
		if fade_in > 0.0 and t < fade_in:
			b = 1.0 - t / fade_in
		if fade_out > 0.0 and t > dur - fade_out:
			b = maxf(b, (t - (dur - fade_out)) / fade_out)
	fade_rect.color.a = clampf(b, 0.0, 1.0)
	var want := 1.0 if card_t != "" else 0.0
	card_k = move_toward(card_k, want, delta * 3.0)
	card_a.modulate.a = card_k
	card_b.modulate.a = card_k if card_s != "" else 0.0
	if preview != "" and shot_i < 3 and t >= dur * [0.25, 0.6, 0.9][shot_i]:
		var pv := get_viewport().get_texture().get_image()
		pv.resize(480, 270)
		pv.save_png("%s/%02d_%s_%d.png" % [preview, si, scenes[si]["name"], shot_i])
		shot_i += 1
	if t >= dur:
		shot_i = 0
		if mode == "stills":
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [out, scenes[si]["name"]])
			print("saved ", scenes[si]["name"])
		_next()


func _drive_input() -> Dictionary:
	var s = main.sim
	if auto:
		return Bot.think(s, bot_mem)
	var mv := Vector3.ZERO
	if goal != null:
		var g: Vector3 = goal
		var d := Vector3(g.x - s.pos.x, 0.0, g.z - s.pos.z)
		if d.length() > stop_at:
			mv = d.normalized()
		else:
			goal = null
	var acts: Array = edges.duplicate()
	edges.clear()
	return {"move": mv, "run": run_f, "drill": drill_f, "actions": acts}


# ------------------------------------------------------------------ staging helpers
func fresh(seed_v: int = SEED, hud_on: bool = true):
	main.new_game(seed_v)
	main.set_state("play")
	main.end_t = -1.0
	main.hud.hud_on = hud_on
	main.view.free_cam = false
	main.view.menu_mode = false
	return main.sim


func place(p: Vector3, face: float) -> void:
	var s = main.sim
	s.pos = Vector3(p.x, s.world.height(p.x, p.z), p.z)
	s.vel = Vector3.ZERO
	s.facing = face
	main.view.cam_yaw = face + PI
	main.view.update(0.0)


func face_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


func dirv(face: float) -> Vector3:
	return Vector3(sin(face), 0.0, cos(face))


func ahead(p: Vector3, face: float, d: float) -> Vector3:
	var q := p + dirv(face) * d
	q.y = main.sim.world.height(q.x, q.z)
	return q


func core_near(p: Vector3, kinds: Array = []):
	var best = null
	var bd := 1e9
	for c in main.sim.cores:
		if kinds.size() > 0 and not kinds.has(c.kind):
			continue
		var d := Vector2(c.pos.x - p.x, c.pos.z - p.z).length()
		if d < bd:
			bd = d
			best = c
	return best


func spawn_static(at_p: Vector3, target: Vector3, state: String = "investigate") -> Variant:
	var s = main.sim
	s._spawn_static(at_p, at_p, false)
	var e = s.echoes[s.echoes.size() - 1]
	e.state = state
	e.target = target
	e.wait_t = 0.0
	e.dir = Vector3(target.x - at_p.x, 0.0, target.z - at_p.z).normalized()
	return e


func spawn_walker(at_p: Vector3, target: Vector3) -> Variant:
	var s = main.sim
	var w = SimC.Echo.new()
	w.id = s.next_id
	s.next_id += 1
	w.kind = "walker"
	w.pos = Vector3(at_p.x, s.world.height(at_p.x, at_p.z), at_p.z)
	w.state = "investigate"
	w.target = target
	w.dir = Vector3(target.x - at_p.x, 0.0, target.z - at_p.z).normalized()
	s.echoes.append(w)
	s.walker_cd = 60.0
	return w


func quiet_echoes() -> void:
	main.sim.echoes.clear()


func ff(s, secs: float) -> void:
	var mem := {}
	for i in range(int(secs * 60.0)):
		if s.finished:
			break
		s.step(1.0 / 60.0, Bot.think(s, mem))
	s.events.clear()
	main.hud.msgs.clear()


func orbit(center: Vector3, r: float, h: float, a0: float, a1: float, d: float, look_h: float = 1.6, fov: float = 60.0) -> Callable:
	return func(tt: float) -> Array:
		var k := clampf(tt / d, 0.0, 1.0)
		var a := lerpf(a0, a1, k)
		var c := center + Vector3(cos(a) * r, h, sin(a) * r)
		return [c, center + Vector3(0, look_h, 0), fov]


func dolly(f0: Vector3, f1: Vector3, a0: Vector3, a1: Vector3, d: float, fov: float = 60.0, ease: bool = true) -> Callable:
	return func(tt: float) -> Array:
		var k := clampf(tt / d, 0.0, 1.0)
		if ease:
			k = k * k * (3.0 - 2.0 * k)
		return [f0.lerp(f1, k), a0.lerp(a1, k), fov]


## A camera tied to the player: back/up/side relative to where the player faces, looking ahead of them.
func rel(back: float, up: float, side: float, look_ahead: float, look_h: float, fov: float = 62.0, sway: float = 0.0) -> Callable:
	return func(tt: float) -> Array:
		var s = main.sim
		var f := dirv(float(s.facing) + sway * sin(tt * 0.6))
		var r := Vector3(f.z, 0.0, -f.x)
		var p: Vector3 = s.pos
		var c := p - f * back + r * side + Vector3(0, up, 0)
		return [c, p + f * look_ahead + Vector3(0, look_h, 0), fov]


func ground_cam(p: Vector3, h: float) -> Vector3:
	return Vector3(p.x, main.sim.world.height(p.x, p.z) + h, p.z)


# ------------------------------------------------------------------ screenshots
func stills() -> Array:
	var L: Array = []
	L.append(sc("01-title", 1.6, func() -> void:
		fresh()
		main.set_state("title")))
	L.append(sc("02-snowcat", 1.6, func() -> void:
		var s = fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 110.0
		s.furnace = 75.0
		place(rig + Vector3(7, 0, 9), PI)
		cam_fn = dolly(rig + Vector3(12.5, 3.2, 13.5), rig + Vector3(12.2, 3.2, 13.2), rig + Vector3(-0.6, 2.3, 0.4), rig + Vector3(-0.6, 2.3, 0.4), 1.0, 52.0)))
	L.append(sc("03-first-steps", 2.4, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		goal = rig + Vector3(-9, 0, 22)
		stop_at = 0.5))
	L.append(sc("04-probe-pulse", 1.5, func() -> void:
		var s = fresh()
		var c = core_near(s.world.rig_pos, ["medium", "small"])
		var f := face_to(c.pos, s.world.rig_pos)
		var p: Vector3 = c.pos - dirv(f) * 18.0
		place(p, f)
		at(0.2, func() -> void: press("thump"))))
	L.append(sc("05-drill", 1.5, func() -> void:
		var s = fresh()
		var c = core_near(s.world.rig_pos, ["medium"])
		var p: Vector3 = c.pos + Vector3(-1.5, 0, 1.5)
		place(p, face_to(p, c.pos))
		c.reveal_t = 20.0
		drill_f = true))
	L.append(sc("06-carry", 1.8, func() -> void:
		var s = fresh()
		var c = core_near(s.world.rig_pos, ["medium"])
		c.state = "carried"
		s.carry = c.id
		var f := face_to(c.pos, s.world.rig_pos)
		var p: Vector3 = c.pos + dirv(f) * 8.0
		place(p, f)
		goal = s.world.hatch_pos()))
	L.append(sc("07-thaw", 2.8, func() -> void:
		var s = fresh()
		var c = core_near(s.world.rig_pos, ["medium"])
		c.state = "carried"
		s.carry = c.id
		s.fuel = 40.0
		var h: Vector3 = s.world.hatch_pos()
		place(h + Vector3(0.6, 0, 1.4), face_to(h + Vector3(0.6, 0, 1.4), h))
		cam_fn = orbit(h + Vector3(0, 0, 0.6), 7.5, 2.4, 1.1, 0.7, 3.0, 1.5, 58.0)
		at(0.2, func() -> void: press("use"))))
	L.append(sc("08-static", 1.8, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var f := PI * 0.85
		place(p, f)
		s.res = 38.0
		var e = spawn_static(ahead(p, f, 13.0), p)
		e.state = "investigate"))
	L.append(sc("09-flare", 1.7, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var f := PI * 0.85
		place(p, f)
		s.res = 38.0
		spawn_static(ahead(p, f, 13.0), p)
		at(0.15, func() -> void: press("flare"))))
	L.append(sc("10-frost-walker", 2.0, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(10, 0, 16)
		var f := PI * 0.8
		place(p, f)
		s.res = 84.0
		s.body = 62.0
		var w = spawn_walker(ahead(p, f, 9.5), p)
		cam_fn = func(tt: float) -> Array:
			var wp: Vector3 = w.pos
			var q: Vector3 = s.pos
			var dv := Vector3(wp.x - q.x, 0, wp.z - q.z).normalized()
			var side := Vector3(dv.z, 0, -dv.x)
			return [q + side * 1.6 - dv * 3.2 + Vector3(0, 1.9, 0), wp + Vector3(0, 1.9, 0), 52.0]))
	L.append(sc("11-mimic-flare", 1.8, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(-18, 0, 26)
		var f := face_to(p, rig + Vector3(-60, 0, 62))
		place(p, f)
		s.t = 85.0
		var mp := ahead(p, f, 15.0)
		s.mimic = {"on": true, "pos": mp, "ttl": 30.0, "beep": 1.0}
		s.mimic_cd = 60.0
		cam_fn = func(tt: float) -> Array:
			var q: Vector3 = s.pos
			var dv := Vector3(mp.x - q.x, 0, mp.z - q.z).normalized()
			var side := Vector3(dv.z, 0, -dv.x)
			return [q + side * 1.8 - dv * 3.0 + Vector3(0, 1.8, 0), mp + Vector3(0, 1.3, 0), 52.0]))
	L.append(sc("12-blizzard", 2.4, func() -> void:
		var s = fresh()
		s.t = 165.0
		s.storm = 1.0
		s.body = 48.0
		var rig: Vector3 = s.world.rig_pos
		place(rig + Vector3(-6, 0, 22), PI * 0.9)
		goal = rig + Vector3(-4, 0, 6)))
	L.append(sc("13-shroud", 1.8, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 90.0
		s.furnace = 60.0
		place(rig + Vector3(-2.5, 0, 6.5), face_to(rig + Vector3(-2.5, 0, 6.5), rig))
		cam_fn = orbit(rig, 15.0, 3.8, 1.2, 0.95, 2.0, 2.4, 56.0)
		at(0.15, func() -> void: press("shroud"))))
	L.append(sc("14-relay-terminal", 1.2, func() -> void:
		var s = fresh()
		var rp: Vector3 = s.world.relay_pos
		var p := rp + Vector3(1.4, 0, 2.6)
		place(p, face_to(p, rp))
		s.data = 2
		s.t = 240.0
		s._use()))
	L.append(sc("15-relay-online", 3.2, func() -> void:
		var s = fresh()
		var rp: Vector3 = s.world.relay_pos
		var p := rp + Vector3(1.4, 0, 2.6)
		place(p, face_to(p, rp))
		s.data = 2
		s.t = 240.0
		s._use()
		cam_fn = dolly(rp + Vector3(-10, 3.5, 13), rp + Vector3(-8, 4.5, 11), rp + Vector3(0, 6, 0), rp + Vector3(0, 9, 0), 3.2, 62.0)
		at(0.3, func() -> void: press("buy_power"))))
	L.append(sc("16-help", 0.8, func() -> void:
		fresh()
		main.set_state("help")))
	L.append(sc("17-freezing", 1.8, func() -> void:
		var s = fresh()
		var rig: Vector3 = s.world.rig_pos
		s.body = 13.0
		s.res = 62.0
		s.t = 170.0
		s.storm = 0.8
		place(rig + Vector3(-12, 0, 30), PI * 0.95)
		goal = rig + Vector3(-5, 0, 8)))
	L.append(sc("18-aerial", 1.6, func() -> void:
		var s = fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 120.0
		s.furnace = 80.0
		for c in s.cores:
			c.reveal_t = 30.0
		place(rig + Vector3(3, 0, 12), PI)
		cam_fn = dolly(rig + Vector3(-30, 34, 44), rig + Vector3(-29, 33.5, 43), rig + Vector3(6, 0, 4), rig + Vector3(6, 0, 4), 1.0, 56.0)))
	L.append(sc("19-crevasse-edge", 1.8, func() -> void:
		var s = fresh()
		var cv: Dictionary = s.world.crevasses[0]
		var cp: Vector3 = cv["pos"]
		var rr: float = cv["r"]
		var f := face_to(s.world.rig_pos, cp)
		var p: Vector3 = cp - dirv(f) * (rr + 5.0)
		place(p, f)))
	L.append(sc("20-sector-clear", 1.2, func() -> void:
		var s = fresh()
		ff(s, 420.0)
		main.hud.end_info = {"result": "win" if s.result == "win" else "frozen"}
		main.set_state("end")))
	L.append(sc("21-frozen", 1.2, func() -> void:
		var s = fresh(7)
		ff(s, 420.0)
		main.hud.end_info = {"result": "win" if s.result == "win" else "frozen"}
		main.set_state("end")))
	return L
