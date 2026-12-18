extends Node
## The film director. Run with:  godot --path . --resolution 1920x1080 -- --film stills --out DIR [--only a,b,c]
## or under Movie Maker:        godot --path . --write-movie out.avi --fixed-fps 30 -- --film walkthrough|trailer
## It drives the real game (Sim, WorldView, Cockpit, UI, Audio) so the footage is the game.

const R = preload("res://scripts/rules.gd")
const SimC = preload("res://scripts/sim.gd")
const Bot = preload("res://tests/bot.gd")
const P = preload("res://scripts/profile.gd")

const FPS := 30.0

var main
var args := {}
var sim
var mem := {}
var out_dir := ""
var backdrop := false
var cam_fn: Callable = Callable()
var cam_t := 0.0
var frames_done := 0
var shot_t := 0.0


func _ready() -> void:
	var ua := OS.get_cmdline_user_args()
	var i := 0
	while i < ua.size():
		var a: String = ua[i]
		if a.begins_with("--") and i + 1 < ua.size():
			args[a.substr(2)] = ua[i + 1]
			i += 2
		else:
			i += 1
	out_dir = String(args.get("out", "user://film"))
	var w := get_window()
	print("WIN before size=", w.size, " mode=", w.mode, " vp=", get_viewport().size, " movie=", DisplayServer.get_name())
	if String(args.get("film", "stills")) != "stills":
		w.mode = Window.MODE_WINDOWED
		w.size = Vector2i(1920, 1080)
		w.position = Vector2i(0, 0)
	print("WIN after size=", w.size, " vp=", get_viewport().size)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	print("WIN later size=", get_window().size, " vp=", get_viewport().size, " visible=", get_viewport().get_visible_rect().size)
	var mode := String(args.get("film", "stills"))
	match mode:
		"stills":
			await run_stills()
		"walkthrough":
			var wt: Node = load("res://scripts/film_walkthrough.gd").new()
			wt.d = self
			add_child(wt)
			await wt.run()
		"trailer":
			var tr: Node = load("res://scripts/film_trailer.gd").new()
			tr.d = self
			add_child(tr)
			await tr.run()
	print("FILM DONE ", mode)
	get_tree().quit()


# ===================================================================== overlay + segments
var fade_rect: ColorRect
var card_title: Label
var card_sub: Label
var fade_a := 0.0
var card_a := 0.0
var seg_f0 := 0
var seg_len := 0


func _mk_label(size: int, col: Color, y0: float, y1: float, parent: Node) -> Label:
	var l := Label.new()
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = y0
	l.anchor_bottom = y1
	l.offset_left = 0.0
	l.offset_right = 0.0
	l.offset_top = 0.0
	l.offset_bottom = 0.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	parent.add_child(l)
	return l


func _ensure_overlay() -> void:
	if fade_rect != null:
		return
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(holder)
	card_title = _mk_label(92, Color(0.96, 0.74, 0.38), 0.34, 0.56, holder)
	card_sub = _mk_label(30, Color(0.62, 0.96, 0.92), 0.56, 0.68, holder)
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fade_rect)
	# the black fade sits under the text so cards can read over black
	holder.move_child(fade_rect, 0)


func _apply_overlay() -> void:
	_ensure_overlay()
	fade_rect.color.a = clampf(fade_a, 0.0, 1.0)
	card_title.modulate.a = clampf(card_a, 0.0, 1.0)
	card_sub.modulate.a = clampf(card_a, 0.0, 1.0)


func set_fade(a: float) -> void:
	fade_a = a
	_apply_overlay()


func set_card(title: String, sub: String = "", a: float = -1.0, style: String = "hero") -> void:
	_ensure_overlay()
	card_title.text = title
	card_sub.text = sub
	var t_top := 0.34
	var t_bot := 0.56
	var s_top := 0.56
	var s_bot := 0.68
	var t_size := 92
	var s_size := 30
	match style:
		"lower":
			t_top = 0.105
			t_bot = 0.20
			s_top = 0.20
			s_bot = 0.25
			t_size = 52
			s_size = 26
		"end":
			t_size = 50
			s_size = 28
	card_title.anchor_top = t_top
	card_title.anchor_bottom = t_bot
	card_sub.anchor_top = s_top
	card_sub.anchor_bottom = s_bot
	card_title.add_theme_font_size_override("font_size", t_size)
	card_sub.add_theme_font_size_override("font_size", s_size)
	if a >= 0.0:
		card_a = a
	_apply_overlay()


func begin_seg(dur: float) -> void:
	seg_f0 = frames_done
	seg_len = int(round(dur * FPS))


## Play real frames until `frac` of the current segment has elapsed, ramping the black fade / text card.
func play_to(frac: float, driver: Callable = Callable(), fade_to: float = -1.0, card_to: float = -1.0) -> void:
	var target := seg_f0 + int(round(frac * float(seg_len)))
	var n := maxi(target - frames_done, 1)
	var fa0 := fade_a
	var ca0 := card_a
	var k := 0
	while frames_done < target:
		k += 1
		if fade_to >= 0.0:
			fade_a = lerpf(fa0, fade_to, float(k) / float(n))
		if card_to >= 0.0:
			card_a = lerpf(ca0, card_to, float(k) / float(n))
		await tick(driver)


## Run `sec` of sim time without drawing (setup between shots; hidden behind black).
func warm(sec: float, driver: Callable = Callable()) -> void:
	var was: bool = main.audio.sfx_on
	main.audio.sfx_on = false
	var n := int(round(sec * 60.0))
	for k in range(n):
		sim_step(1.0 / 60.0, driver)
	main.audio.sfx_on = was
	main.cockpit._process(0.0)
	main.view.update(0.0)


# ===================================================================== plumbing
func frame(n: int = 1) -> void:
	for k in range(n):
		await get_tree().process_frame


## One rendered frame: two sim sub-steps, then view / audio / cockpit refresh.
func tick(driver: Callable = Callable()) -> void:
	var dt := 1.0 / FPS
	shot_t += dt
	if frames_done == 0:
		print("FIRST_TICK process_frame=", Engine.get_process_frames())
	frames_done += 1
	_apply_overlay()
	if sim != null and not backdrop:
		for k in range(2):
			sim_step(1.0 / 60.0, driver)
	if backdrop:
		main._menu_camera(dt)
	elif not cam_fn.is_null():
		cam_t += dt
		cam_fn.call(sim, cam_t)
	main.view.update(dt)
	if sim != null and not backdrop:
		main.audio.update(sim, dt)
	await get_tree().process_frame


func sim_step(dt: float, driver: Callable) -> void:
	var inp := {}
	if not driver.is_null():
		inp = driver.call(sim, mem)
	if sim.finished:
		return
	sim.step(dt, inp)
	for e in sim.events:
		if e["t"] == "say":
			main.cockpit.push_msg(String(e["text"]), float(e["dur"]))
		else:
			main.audio.handle(e, sim)
	sim.events.clear()


## Play `sec` seconds of real frames.
func play(sec: float, driver: Callable = Callable()) -> void:
	var n := int(round(sec * FPS))
	for k in range(n):
		await tick(driver)


## Simulate without rendering (stills only).
func skip(sec: float, driver: Callable = Callable()) -> void:
	var n := int(round(sec * 60.0))
	for k in range(n):
		sim_step(1.0 / 60.0, driver)
	main.cockpit._process(0.0)


func shoot(name: String) -> void:
	await frame(3)
	var img: Image = get_viewport().get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("SHOT ", path, " ", img.get_width(), "x", img.get_height())


# ---------------------------------------------------------------- scenes
func show_menu(screen: String, prof: Dictionary = {}) -> void:
	main.audio.silence_loops()
	backdrop = true
	sim = null
	cam_fn = Callable()
	main._build_menu_world()
	main.cockpit.visible = false
	main.ui.profile = prof if not prof.is_empty() else P.fresh()
	main.ui.screen = screen
	main.ui.has_save = true
	main.menu_t = 6.0
	main.ping_t = 0.0


func new_dive(cid: String, enemies: bool = true, seed_v: int = -1, upgrades: Array = [], p_guided: bool = true, drop: Array = []) -> void:
	backdrop = false
	var prof := P.fresh()
	for u in upgrades:
		(prof["upgrades"] as Dictionary)[u] = true
	sim = SimC.new()
	sim.enemies_enabled = enemies
	sim.guided = p_guided
	sim.setup(prof, cid, seed_v)
	if drop.has("eels"):
		sim.eels.clear()
	if drop.has("jellies"):
		sim.jellies.clear()
	if drop.has("stalkers"):
		sim.stalkers.clear()
	main.sim = sim
	main.view.build(sim)
	main.view.free_cam = false
	main.view.light_on_override = -1
	main.view.show_bell_in_cockpit = false
	main.cockpit.attach(sim)
	main.cockpit.contract_name = String(sim.contract["name"])
	main.cockpit.visible = true
	main.cockpit.frame_on = true
	main.cockpit.hud_on = true
	main.ui.screen = "none"
	cam_fn = Callable()
	cam_t = 0.0
	mem = {}


func teleport(p: Vector3, heading: float) -> void:
	sim.pos = p
	sim.vel = Vector3.ZERO
	sim.heading = heading
	sim.ballast = 0.5
	sim.thrust = 0.0


func to_cockpit() -> void:
	main.view.free_cam = false
	main.view.show_bell_in_cockpit = false
	main.cockpit.visible = true
	cam_fn = Callable()


func to_free(fn: Callable) -> void:
	main.view.free_cam = true
	main.cockpit.visible = false
	cam_fn = fn
	cam_t = 0.0


func look(from: Vector3, at: Vector3, fov: float = 62.0) -> void:
	main.view.free_xform = Transform3D(Basis.looking_at((at - from).normalized(), Vector3.UP), from)
	main.view.free_fov = fov


## Floor-relative position along the canyon.
func canyon_pos(z: float, above: float, side: float = 0.0) -> Vector3:
	var x: float = sim.world.center_x(z) + side
	return Vector3(x, sim.world.floor_at(x, z) + above, z)


func ping(wide: bool = true) -> void:
	if sim.wide_mode != wide:
		sim_step(1.0 / 60.0, func(_s, _m): return {"actions": ["mode"]})
	sim.ping_cd = 0.0
	sim_step(1.0 / 60.0, func(_s, _m): return {"actions": ["ping"]})


# ---------------------------------------------------------------- drivers
func drv_bot(s, m: Dictionary) -> Dictionary:
	var inp: Dictionary = Bot.think(s, m)
	m["t"] = float(m.get("t", 0.0)) + 1.0 / 60.0
	var acts: Array = inp["actions"]
	# periodic pings so the sonar visuals are always alive
	m["pcd"] = float(m.get("pcd", 0.0)) - 1.0 / 60.0
	if m["pcd"] <= 0.0 and s.power_on(2):
		m["pcd"] = float(m.get("ping_every", 3.9))
		acts.append("ping")
	if inp["aim_yaw"] == 0.0 and inp["aim_pitch"] == 0.0:
		inp["aim_yaw"] = 0.32 * sin(float(m["t"]) * 0.55)
		inp["aim_pitch"] = -0.06 + 0.08 * sin(float(m["t"]) * 0.37)
	return inp


func drv_idle(_s, _m: Dictionary) -> Dictionary:
	return {}


## Holds whatever is in mem: thrust, turn, ballast, aim_yaw, aim_pitch, actions (consumed once).
func drv_hold(_s, m: Dictionary) -> Dictionary:
	var inp := {"thrust": m.get("thrust", 0.0), "turn": m.get("turn", 0.0), "ballast": m.get("ballast", 0.0),
		"aim_yaw": m.get("aim_yaw", 0.0), "aim_pitch": m.get("aim_pitch", 0.0), "actions": m.get("actions", [])}
	m["actions"] = []
	return inp


func aim_at(p: Vector3) -> void:
	var v: Vector3 = p - sim.pos
	mem["aim_yaw"] = clampf(wrapf(atan2(v.x, v.z) - sim.heading, -PI, PI), -R.AIM_YAW_MAX, R.AIM_YAW_MAX)
	mem["aim_pitch"] = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -R.AIM_PITCH_MAX, R.AIM_PITCH_MAX)


func face(p: Vector3) -> void:
	sim.heading = atan2(p.x - sim.pos.x, p.z - sim.pos.z)


func hold(sec: float, render: bool = false) -> void:
	if render:
		await play(sec, drv_hold)
	else:
		await skip(sec, drv_hold)
	main.view.update(0.0)


# ===================================================================== stills
const ALL_STILLS := ["01_title", "02_barge", "03_briefing", "04_descent_ping", "05_twilight_wreck", "06_chase_bell",
	"07_narrow_cone", "08_claw_chain", "09_echo_eater", "10_siren_emp", "11_trench_stalker", "12_caldera_wreck",
	"13_cracked_glass", "14_debrief", "15_how_to_play", "16_black_box_hatch", "17_surfacing"]


func run_stills() -> void:
	var only: Array = String(args.get("only", "")).split(",", false)
	for nm in ALL_STILLS:
		if only.is_empty() or only.has(nm):
			await still(nm)


func approach(wreck_kind: String, back: float, above: float) -> Vector3:
	var w: Dictionary = sim.world.wreck_by_kind(wreck_kind)
	var wp: Vector3 = w["pos"]
	var bp: Vector3 = canyon_pos(wp.z - back, above)
	teleport(bp, atan2(wp.x - bp.x, wp.z - bp.z))
	return wp


func still(nm: String) -> void:
	print("STILL ", nm)
	match nm:
		"01_title":
			show_menu("title")
			await play(1.2)
			await shoot(nm)
		"02_barge":
			var pr := P.fresh()
			pr["credits"] = 1260
			pr["ti"] = 1
			pr["logs"] = [1, 2]
			(pr["upgrades"] as Dictionary)["battery1"] = true
			(pr["upgrades"] as Dictionary)["hull1"] = true
			pr["lease_paid"] = 1500
			show_menu("barge", pr)
			main.ui.selected = 1
			main.ui.read_log = 2
			await play(1.0)
			await shoot(nm)
		"03_briefing":
			show_menu("brief")
			main.ui.selected = 1
			main.sel = 1
			await play(0.5)
			await shoot(nm)
		"04_descent_ping":
			new_dive("shallow", false, 11)
			teleport(canyon_pos(34.0, 9.0), 0.0)
			mem = {"aim_yaw": 0.0, "aim_pitch": -0.12}
			await hold(1.0)
			mem["actions"] = ["ping"]
			await hold(1.1)
			await shoot(nm)
		"05_twilight_wreck":
			new_dive("boxes", false, 23, ["hull1"])
			approach("freighter", 46.0, 14.0)
			mem = {"aim_yaw": 0.0, "aim_pitch": 0.0}
			await hold(0.8)
			mem["actions"] = ["ping"]
			await hold(1.2)
			await shoot(nm)
		"06_chase_bell":
			new_dive("boxes", false, 23, ["hull1"])
			approach("freighter", 40.0, 14.0)
			mem = {}
			await hold(0.8)
			mem["actions"] = ["ping"]
			await hold(0.9)
			to_free(func(s, _t):
				var f: Vector3 = s.forward()
				look(s.pos - f * 12.0 + Vector3(5.0, 3.5, 0.0), s.pos + f * 8.0 + Vector3(0, -1.0, 0), 64.0))
			await play(0.3, drv_hold)
			await shoot(nm)
		"07_narrow_cone":
			new_dive("boxes", false, 23, ["hull1"])
			approach("freighter", 50.0, 12.0)
			mem = {"aim_yaw": 0.0, "aim_pitch": 0.0, "actions": ["mode"]}
			await hold(0.5)
			mem["actions"] = ["ping"]
			await hold(0.9)
			await shoot(nm)
		"08_claw_chain":
			new_dive("shallow", false, 11)
			var safe_p := Vector3.ZERO
			for it in sim.items:
				if it["type"] == "safe":
					safe_p = it["pos"]
			var cxs: float = sim.world.center_x(safe_p.z)
			var side := signf(cxs - safe_p.x)
			teleport(safe_p + Vector3(side * 4.6, 0.7, 0.0), atan2(-side, 0.0))
			mem = {}
			aim_at(safe_p)
			await hold(0.3)
			mem["actions"] = ["claw"]
			await hold(0.9)
			mem["safe_p"] = safe_p
			to_free(func(s, _t):
				var f: Vector3 = s.forward()
				var r: Vector3 = f.cross(Vector3.UP).normalized()
				var mid: Vector3 = (s.pos + mem["safe_p"]) * 0.5
				look(mid + r * 7.5 + Vector3(0, 1.8, 0) - f * 1.0, mid + Vector3(0, -0.2, 0), 56.0))
			await play(0.3, drv_hold)
			await shoot(nm)
		"09_echo_eater":
			new_dive("shallow", true, 11)
			teleport(canyon_pos(70.0, 7.0), 0.0)
			var e: Dictionary = sim.eels[0]
			var epos: Vector3 = sim.pos + Vector3(2.0, 1.0, 21.0)
			e["pos"] = epos
			e["dir"] = Vector3(-0.1, 0.0, -1.0).normalized()
			e["state"] = "roam"
			e["wp"] = epos + Vector3(0, 0, -30.0)
			e["target"] = sim.pos
			mem = {}
			aim_at(epos)
			await hold(0.2)
			mem["actions"] = ["ping"]
			await hold(0.25)
			sim.eels[0]["speed"] = 2.0
			await hold(0.4)
			await shoot(nm)
		"10_siren_emp":
			new_dive("boxes", true, 23, ["hull1"], true, ["eels"])
			var jp: Vector3 = sim.jellies[1]["pos"]
			teleport(jp + Vector3(1.0, -3.0, -16.0), 0.0)
			face(jp)
			mem = {}
			aim_at(jp)
			await hold(0.3)
			mem["actions"] = ["ping"]
			await hold(0.6)
			sim.pos = jp + Vector3(0.5, -2.0, -5.5)
			await hold(0.5)
			sim.pos = jp + Vector3(0.5, -2.5, -11.5)
			await hold(0.2)
			await shoot(nm)
		"11_trench_stalker":
			new_dive("caldera1", true, 37, ["hull1"], true, ["eels", "jellies"])
			var st: Dictionary = sim.stalkers[0]
			var sp: Vector3 = st["pos"]
			var back := Vector3(0, 0, -1)
			teleport(sp + back * 34.0 + Vector3(0, 2.2, 0), 0.0)
			st["dir"] = Vector3(0, 0, -1)
			st["state"] = "patrol"
			st["wp"] = sp + Vector3(0, 0, -40)
			mem = {}
			aim_at(sp)
			await hold(0.2)
			sim.battery = 190.0
			sim.stalkers[0]["state"] = "chase"
			mem["actions"] = ["ping"]
			await hold(0.5)
			await shoot(nm)
		"12_caldera_wreck":
			new_dive("caldera1", false, 37, ["hull1"])
			var wc := approach("caldera", 30.0, 14.0)
			sim.pos.x += 6.0
			face(wc + Vector3(0, 0, 4))
			mem = {}
			aim_at(wc + Vector3(2.0, 6.0, 0.0))
			await hold(0.5)
			mem["actions"] = ["ping"]
			await hold(1.1)
			await shoot(nm)
		"13_cracked_glass":
			new_dive("boxes", false, 23, ["hull1"])
			approach("freighter", 30.0, 12.0)
			sim.hull = 22.0
			sim.oxygen = 16.0
			sim.leaks = [{"ang": 3.7, "sev": 0.9}, {"ang": 5.5, "sev": 0.8}, {"ang": 1.0, "sev": 0.7}]
			mem = {"aim_yaw": 0.1, "aim_pitch": -0.05}
			await hold(0.3)
			mem["actions"] = ["ping"]
			await hold(1.0)
			main.cockpit.flash = 0.35
			await shoot(nm)
		"14_debrief":
			new_dive("shallow", false, 11)
			mem = {}
			await skip(260.0, drv_bot)
			var guard := 0
			while not sim.finished and guard < 3000:
				await skip(1.0, drv_bot)
				guard += 1
			var summ: Dictionary = sim.summary_data
			print("dive finished ", sim.result, " ", summ.get("total", 0))
			show_menu("debrief")
			main.sel = 0
			main.ui.selected = 0
			main.ui.summary = summ
			main.ui.found_log = null
			await play(0.4)
			await shoot(nm)
		"15_how_to_play":
			show_menu("help")
			await play(0.4)
			await shoot(nm)
		"16_black_box_hatch":
			new_dive("boxes", false, 23, ["hull1"])
			var bx_p := Vector3.ZERO
			for it in sim.items:
				if it["type"] == "box":
					bx_p = it["pos"]
					break
			teleport(bx_p + Vector3(0, 0.4, -5.0), 0.0)
			mem = {}
			aim_at(bx_p)
			await hold(0.2)
			mem["actions"] = ["claw"]
			await hold(1.2)
			await shoot(nm)
		"17_surfacing":
			new_dive("shallow", false, 11)
			teleport(canyon_pos(2.0, 0.0) * Vector3(1, 0, 1) + Vector3(0, -11.0, 2.0), 0.0)
			mem = {}
			await hold(0.2)
			to_free(func(s, _t):
				var cxb: float = s.world.center_x(0.0)
				look(s.pos + Vector3(8.0, -2.0, 12.0), Vector3(cxb, -1.0, -8.0), 66.0))
			await play(0.4, drv_hold)
			await shoot(nm)
