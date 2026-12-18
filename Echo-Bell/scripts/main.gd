extends Node
## Game flow: title -> barge -> briefing -> dive -> debrief. Also routes all input.

const R = preload("res://scripts/rules.gd")
const SimC = preload("res://scripts/sim.gd")
const ViewC = preload("res://scripts/world_view.gd")
const CockpitC = preload("res://scripts/cockpit.gd")
const UiC = preload("res://scripts/ui.gd")
const AudioC = preload("res://scripts/audio.gd")
const P = preload("res://scripts/profile.gd")
const FilmC = preload("res://scripts/film.gd")

var view
var cockpit
var ui
var audio
var layer: CanvasLayer
var sim
var menu_sim
var profile: Dictionary = {}
var state := "title"
var sel := 0
var menu_t := 0.0
var ping_t := 2.0
var paused := false
var film_mode := false
var film
var end_timer := -1.0

var queued: Array = []
var leak_pick := -1
var aim := Vector2.ZERO
var aim_s := Vector2.ZERO
var pointers := {}
var stick := Vector2.ZERO
var hold_sink := false
var hold_rise := false
var touch_seen := false
var accum := 0.0


func _ready() -> void:
	randomize()
	film_mode = "--film" in OS.get_cmdline_user_args()
	view = ViewC.new()
	add_child(view)
	audio = AudioC.new()
	add_child(audio)
	layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	cockpit = CockpitC.new()
	cockpit.size = Vector2(1280, 720)
	cockpit.position = Vector2.ZERO
	layer.add_child(cockpit)
	ui = UiC.new()
	ui.size = Vector2(1280, 720)
	ui.position = Vector2.ZERO
	layer.add_child(ui)
	view.cam_shift_frac = (360.0 - CockpitC.GLASS.get_center().y) / 360.0
	profile = P.load_or_new()
	ui.has_save = FileAccess.file_exists(P.SAVE_PATH)
	ui.profile = profile
	audio.sfx_on = bool(profile.get("sound", true))
	if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile"):
		touch_seen = true
		cockpit.touch_mode = true
	if film_mode:
		film = FilmC.new()
		film.main = self
		add_child(film)
		return
	_build_menu_world()
	_goto("title")


# ===================================================================== states
func _build_menu_world() -> void:
	menu_sim = SimC.new()
	menu_sim.enemies_enabled = false
	var pf := P.fresh()
	(pf["upgrades"] as Dictionary)["hull1"] = true
	menu_sim.setup(pf, "boxes", 23)
	var mz := 206.0
	var mx: float = menu_sim.world.center_x(mz)
	menu_sim.pos = Vector3(mx, menu_sim.world.floor_at(mx, mz) + 11.0, mz)
	menu_sim.heading = 0.4
	view.build(menu_sim)
	view.free_cam = true
	view.light_on_override = 1
	view.show_bell_in_cockpit = true
	cockpit.visible = false


func _goto(s: String) -> void:
	state = s
	ui.has_save = FileAccess.file_exists(P.SAVE_PATH)
	ui.profile = profile
	ui.selected = sel
	match s:
		"title":
			ui.screen = "title"
		"barge":
			ui.screen = "barge"
			ui.tip_i = randi() % 100
		"brief":
			ui.screen = "brief"
		"debrief":
			ui.screen = "debrief"
		"dive":
			ui.screen = "none"
	cockpit.visible = (s == "dive")
	if s != "dive":
		audio.silence_loops()
		if sim != null and view.sim != menu_sim:
			view.build(menu_sim)
			view.free_cam = true
			view.light_on_override = 1
			view.show_bell_in_cockpit = true


func start_dive(cid: String) -> void:
	sim = SimC.new()
	sim.guided = int(profile["dives"]) < 3
	sim.setup(profile, cid)
	view.build(sim)
	view.free_cam = false
	view.light_on_override = -1
	view.show_bell_in_cockpit = false
	cockpit.attach(sim)
	cockpit.contract_name = String(sim.contract["name"])
	aim = Vector2.ZERO
	aim_s = Vector2.ZERO
	queued.clear()
	paused = false
	end_timer = -1.0
	_goto("dive")
	cockpit.push_msg(String(sim.contract["name"]), 4.0)


func finish_dive() -> void:
	var out: Dictionary = P.apply_dive(profile, sim.summary_data, sim.decoys_left, sim.foam_left)
	P.save(profile)
	ui.summary = sim.summary_data
	ui.found_log = out["log"]
	_goto("debrief")


# ===================================================================== frame
func _process(dt: float) -> void:
	if film_mode:
		return
	aim_s = aim_s.lerp(aim, clampf(dt * 14.0, 0.0, 1.0))
	if state == "dive":
		view.update(dt)
		audio.update(sim, dt)
	else:
		_menu_camera(dt)
		view.update(dt)
		audio.set_loop("ambient", -26.0)


func _menu_camera(dt: float) -> void:
	menu_t += dt
	ping_t -= dt
	for p in menu_sim.pings:
		p["t"] = float(p["t"]) + dt
	while menu_sim.pings.size() > 0 and float(menu_sim.pings[0]["t"]) > float(menu_sim.pings[0]["dur"]):
		menu_sim.pings.pop_front()
	if ping_t <= 0.0:
		ping_t = 7.0
		menu_sim.pings.append({"pos": menu_sim.pos, "dir": Vector3(0, 0, 1), "wide": true, "t": 0.0, "range": R.WIDE_RANGE, "dur": R.WIDE_DUR, "cos": -1.0})
	var c: Vector3 = menu_sim.pos
	var a := menu_t * 0.1 + 0.5
	var r := 13.5 + sin(menu_t * 0.23) * 2.5
	var p := c + Vector3(sin(a) * r, 2.2 + sin(menu_t * 0.31) * 1.0, cos(a) * r)
	var look := c + Vector3(0, 0.5, 0)
	view.free_xform = Transform3D(Basis.looking_at((look - p).normalized(), Vector3.UP), p)
	view.free_fov = 58.0
	menu_sim.heading = a + PI + 0.5
	menu_sim.aim_yaw = 0.0
	menu_sim.aim_pitch = -0.1


func _physics_process(dt: float) -> void:
	if film_mode or state != "dive" or paused or sim == null:
		return
	var inp := {}
	var thr := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		thr += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		thr -= 1.0
	thr += -stick.y
	var trn := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		trn += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		trn -= 1.0
	trn += -stick.x
	var bl := 0.0
	if Input.is_key_pressed(KEY_E) or hold_rise:
		bl += 1.0
	if Input.is_key_pressed(KEY_Q) or hold_sink:
		bl -= 1.0
	inp["thrust"] = clampf(thr, -1.0, 1.0)
	inp["turn"] = clampf(trn, -1.0, 1.0)
	inp["ballast"] = bl
	inp["aim_yaw"] = -aim_s.x * R.AIM_YAW_MAX
	inp["aim_pitch"] = -aim_s.y * R.AIM_PITCH_MAX
	inp["actions"] = queued.duplicate()
	inp["leak"] = leak_pick
	queued.clear()
	leak_pick = -1
	sim.step(dt, inp)
	_drain_events()
	if sim.finished and end_timer < 0.0:
		end_timer = 2.6
	if end_timer >= 0.0:
		end_timer -= dt
		if end_timer < 0.0:
			finish_dive()


func _drain_events() -> void:
	for e in sim.events:
		if e["t"] == "say":
			cockpit.push_msg(String(e["text"]), float(e["dur"]))
		else:
			audio.handle(e, sim)
	sim.events.clear()


func queue(a: String, leak: int = -1) -> void:
	if state != "dive" or paused:
		return
	queued.append(a)
	if leak >= 0:
		leak_pick = leak
	cockpit.press(a)


# ===================================================================== input
func _input(event: InputEvent) -> void:
	if film_mode:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pointer_down(event.position, -1)
			else:
				_pointer_up(-1)
	elif event is InputEventMouseMotion:
		_pointer_move(event.position, -1)
	elif event is InputEventScreenTouch:
		if not touch_seen:
			touch_seen = true
			cockpit.touch_mode = true
		if event.pressed:
			_pointer_down(event.position, event.index)
		else:
			_pointer_up(event.index)
	elif event is InputEventScreenDrag:
		_pointer_move(event.position, event.index)


func _key(k: int) -> void:
	if state == "dive":
		if k == KEY_ESCAPE or k == KEY_P:
			_toggle_pause()
			return
		if paused:
			return
		match k:
			KEY_SPACE:
				queue("ping")
			KEY_R, KEY_TAB:
				queue("mode")
			KEY_C:
				queue("claw")
			KEY_X:
				queue("decoy")
			KEY_F:
				queue("foam")
			KEY_B:
				queue("blow")
			KEY_V:
				queue("drop")
			KEY_0, KEY_BACKSPACE:
				queue("silent")
			KEY_1:
				queue("b0")
			KEY_2:
				queue("b1")
			KEY_3:
				queue("b2")
			KEY_4:
				queue("b3")
			KEY_H:
				_open_help()
	elif ui.screen == "help":
		if k == KEY_ESCAPE or k == KEY_H or k == KEY_ENTER:
			_close_help()
	elif state == "title" and (k == KEY_ENTER or k == KEY_SPACE):
		_ui_action("title:dive")
	elif state == "brief":
		if k == KEY_ENTER:
			_ui_action("brief:go")
		elif k == KEY_ESCAPE:
			_ui_action("brief:back")
	elif state == "debrief" and (k == KEY_ENTER or k == KEY_SPACE):
		_ui_action("debrief:ok")


func _toggle_pause() -> void:
	if state != "dive" or sim.finished:
		return
	paused = not paused
	ui.screen = "pause" if paused else "none"
	if paused:
		audio.silence_loops()


func _open_help() -> void:
	ui.last_screen = ui.screen
	ui.screen = "help"
	if state == "dive":
		paused = true


func _close_help() -> void:
	if state == "dive":
		ui.screen = "pause" if paused else "none"
		paused = true
		ui.screen = "pause"
	else:
		ui.screen = ui.last_screen if ui.last_screen != "help" else "title"


func _pointer_down(pos: Vector2, id: int) -> void:
	if ui.screen != "none":
		var hit: String = ui.hit_test(pos)
		if hit != "":
			_ui_action(hit)
		return
	if state != "dive" or paused:
		return
	if cockpit.touch_mode and pos.distance_to(cockpit.stick_origin) < 96.0:
		pointers[id] = {"role": "stick"}
		_stick_to(pos)
		return
	var hit2: String = cockpit.hit_test(pos)
	if hit2 != "":
		pointers[id] = {"role": "button", "id": hit2}
		_cockpit_action(hit2, true)
		return
	if cockpit.in_glass(pos):
		pointers[id] = {"role": "aim", "start": pos, "t": Time.get_ticks_msec()}
		aim = cockpit.glass_aim(pos)
		if id == -1:
			queue("ping")


func _pointer_move(pos: Vector2, id: int) -> void:
	if ui.screen != "none":
		ui.hover_id = ui.hit_test(pos)
		return
	cockpit.hover_id = cockpit.hit_test(pos)
	cockpit.mouse_pos = pos
	if id == -1 and not pointers.has(-1):
		if state == "dive" and cockpit.in_glass(pos):
			aim = cockpit.glass_aim(pos)
		return
	if not pointers.has(id):
		return
	var pr: Dictionary = pointers[id]
	if pr["role"] == "stick":
		_stick_to(pos)
	elif pr["role"] == "aim":
		aim = cockpit.glass_aim(pos)


func _pointer_up(id: int) -> void:
	if not pointers.has(id):
		return
	var pr: Dictionary = pointers[id]
	if pr["role"] == "stick":
		stick = Vector2.ZERO
		cockpit.stick_vec = Vector2.ZERO
	elif pr["role"] == "button":
		_cockpit_action(String(pr["id"]), false)
	pointers.erase(id)


func _stick_to(pos: Vector2) -> void:
	var v: Vector2 = (pos - cockpit.stick_origin) / 70.0
	if v.length() > 1.0:
		v = v.normalized()
	stick = v
	cockpit.stick_vec = v


func _cockpit_action(id: String, down: bool) -> void:
	if id == "flood":
		hold_sink = down
		return
	if id == "bleed":
		hold_rise = down
		return
	if not down:
		return
	if id == "help":
		_open_help()
	elif id.begins_with("leak:"):
		queue("foam", int(id.substr(5)))
	else:
		queue(id)


func _ui_action(id: String) -> void:
	audio.play("ui", -8.0)
	var parts := id.split(":")
	var kind := String(parts[0])
	var arg := String(parts[1]) if parts.size() > 1 else ""
	match kind:
		"title":
			match arg:
				"dive":
					_goto("barge")
				"help":
					_open_help()
				"new":
					profile = P.fresh()
					P.save(profile)
					sel = 0
					ui.has_save = true
					ui.profile = profile
					ui.show_toast("New game started.")
					_goto("barge")
		"barge":
			if arg.begins_with("c"):
				sel = int(arg.substr(1))
				ui.selected = sel
			elif arg == "brief":
				if P.contract_open(profile, R.CONTRACTS[sel]):
					_goto("brief")
			elif arg == "title":
				_goto("title")
		"brief":
			if arg == "go":
				start_dive(String(R.CONTRACTS[sel]["id"]))
			elif arg == "back":
				_goto("barge")
		"debrief":
			_goto("barge")
		"buy":
			var err := P.buy_upgrade(profile, arg, ui.full_game)
			_report(err, "Installed.")
		"sup":
			var err2 := P.buy_supply(profile, arg)
			_report(err2, "Done.")
		"lease":
			var err3 := P.pay_lease(profile, int(arg))
			_report(err3, "Lease payment made.")
			if err3 == "" and int(profile["lease_paid"]) >= R.LEASE_TOTAL:
				ui.show_toast("The barge is yours.")
		"log":
			ui.read_log = int(arg)
		"pause":
			match arg:
				"resume":
					paused = false
					ui.screen = "none"
				"help":
					_open_help()
				"sound":
					profile["sound"] = not bool(profile.get("sound", true))
					audio.sfx_on = bool(profile["sound"])
					P.save(profile)
				"abort":
					paused = false
					P.save(profile)
					_goto("barge")
		"help":
			_close_help()


func _report(err: String, ok: String) -> void:
	if err != "":
		ui.show_toast(err)
		audio.play("fail", -4.0)
	else:
		ui.show_toast(ok)
		audio.play("confirm", -4.0)
		P.save(profile)
