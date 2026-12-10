extends Node
## Entry point: owns the Sim, steps it at a fixed 60 Hz from player input, routes Sim events to the view, HUD,
## audio and panels, and runs the title / play / pause / panel / end state machine.
## Extra modes (after `--`): --smoke N (headless random-input soak), --shots DIR (render reference screenshots),
## --film walkthrough|trailer CUES.json LOG.json (scripted shots for Movie Maker; see scripts/film.gd).

const R = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")
const Sim = preload("res://scripts/sim.gd")
const SaveSystem = preload("res://scripts/save_system.gd")
const WorldView = preload("res://scripts/world_view.gd")
const HUD = preload("res://scripts/hud.gd")
const Panels = preload("res://scripts/panels.gd")
const Menus = preload("res://scripts/menus.gd")
const Touch = preload("res://scripts/touch_controls.gd")
const Audio = preload("res://scripts/audio.gd")
const Film = preload("res://scripts/film.gd")

const DT := 1.0 / 60.0
const MAX_STEPS := 12

var sim: Sim
var view: WorldView
var hud: HUD
var panels: Panels
var menus: Menus
var touch: Touch
var audio: Audio
var layer: CanvasLayer
var settings: Dictionary = {}
var state := "title"
var acc := 0.0
var mouse_look := Vector2.ZERO
var wheel_tune := 0.0
var pending: Dictionary = {}
var touch_active := false
var smoke_frames := 0
var smoke_rng := RandomNumberGenerator.new()
var smoke_log: Dictionary = {}
var shots_dir := ""
var film: Film = null


func _ready() -> void:
	_register_inputs()
	settings = SaveSystem.load_settings()
	var film_args := OS.get_cmdline_user_args()
	if film_args.size() >= 2 and film_args[0] == "--film":
		settings.mode = "guided"
		settings.day_length = "standard"
		settings.volume = 1.0
		settings.frost_fx = 1.0
	sim = Sim.new(World.new())
	sim.new_game(1984, String(settings.mode), String(settings.day_length))
	var low_end := OS.has_feature("mobile") or OS.has_feature("web")
	view = WorldView.new()
	add_child(view)
	view.setup(sim, low_end)
	audio = Audio.new()
	add_child(audio)
	audio.setup(sim)
	audio.set_master(float(settings.volume))
	audio.breathed.connect(_on_breath)
	layer = CanvasLayer.new()
	add_child(layer)
	hud = HUD.new()
	layer.add_child(hud)
	hud.setup(sim)
	touch = Touch.new()
	layer.add_child(touch)
	touch.menu_button.connect(_on_touch_menu)
	panels = Panels.new()
	layer.add_child(panels)
	panels.setup(sim, view.map_texture)
	panels.closed.connect(_on_panel_closed)
	panels.action.connect(func(_n: String): audio.play("click", 0.6))
	menus = Menus.new()
	layer.add_child(menus)
	menus.setup(settings)
	menus.start_game.connect(_on_start_game)
	menus.continue_game.connect(_on_continue)
	menus.resume_game.connect(_resume)
	menus.quit_to_title.connect(_to_title)
	menus.quit_app.connect(func(): get_tree().quit())
	menus.settings_changed.connect(_on_settings_changed)
	menus.ui_click.connect(func(): audio.play("click", 0.6))
	_apply_touch_setting()
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "--smoke":
		smoke_frames = int(args[1])
		smoke_rng.seed = 77
		_on_start_game("guided", "short")
		return
	if args.size() >= 2 and args[0] == "--film":
		film = Film.new()
		add_child(film)
		film.setup(self, args[1], args[2] if args.size() > 2 else "", args[3] if args.size() > 3 else "user://film_log.json")
		film.run.call_deferred()
		return
	if args.size() >= 2 and args[0] == "--shots":
		shots_dir = args[1]
		_run_shots.call_deferred()
		return
	_to_title()


# ======================================================================== input map

func _key(action: String, keys: Array, pad_buttons: Array = [], mouse_buttons: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in pad_buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)
	for m in mouse_buttons:
		var mb := InputEventMouseButton.new()
		mb.button_index = m
		InputMap.action_add_event(action, mb)


func _axis(action: String, axis: int, dir: float) -> void:
	var j := InputEventJoypadMotion.new()
	j.axis = axis
	j.axis_value = dir
	InputMap.action_add_event(action, j)


func _register_inputs() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_key("look_left", [])
	_key("look_right", [])
	_key("look_up", [])
	_key("look_down", [])
	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_key("sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK])
	_key("crouch", [KEY_C, KEY_CTRL], [JOY_BUTTON_B])
	_key("interact", [KEY_E], [JOY_BUTTON_A])
	_key("heater", [KEY_H], [JOY_BUTTON_Y])
	_key("flashlight", [KEY_F], [JOY_BUTTON_DPAD_UP])
	_key("flare", [KEY_Q], [JOY_BUTTON_X], [MOUSE_BUTTON_RIGHT])
	_key("ping", [KEY_R], [JOY_BUTTON_DPAD_DOWN])
	_key("radio", [KEY_T], [JOY_BUTTON_DPAD_LEFT])
	_key("crank", [KEY_V], [JOY_BUTTON_RIGHT_STICK])
	_key("tune_down", [KEY_BRACKETLEFT, KEY_Z], [JOY_BUTTON_LEFT_SHOULDER])
	_key("tune_up", [KEY_BRACKETRIGHT, KEY_X], [JOY_BUTTON_RIGHT_SHOULDER])
	_key("map", [KEY_M], [JOY_BUTTON_BACK])
	_key("satchel", [KEY_TAB, KEY_I])
	_key("logs", [KEY_L])
	_key("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])


# ======================================================================== state changes

func _apply_touch_setting() -> void:
	var t := String(settings.touch)
	touch_active = t == "on" or (t == "auto" and (OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())))
	touch.look_sens = float(settings.mouse_sens)
	touch.invert_y = bool(settings.invert_y)


func _set_mouse(captured: bool) -> void:
	if smoke_frames > 0 or shots_dir != "" or film != null or DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if (captured and not touch_active) else Input.MOUSE_MODE_VISIBLE


func _to_title() -> void:
	state = "title"
	panels.visible = false
	hud.visible = false
	touch.visible = false
	sim.new_game(1984, String(settings.mode), String(settings.day_length))
	sim.phase = R.PHASE_STORM
	sim.phase_time = float(sim.phase_len[1]) * 0.45
	sim.inside = ""
	view.reset()
	_refresh_save_info()
	menus.show_screen("title")
	_set_mouse(false)


func _refresh_save_info() -> void:
	var d := SaveSystem.read_save()
	menus.has_save = not d.is_empty() and Sim.validate_save(d) == ""
	menus.save_day = int(d.get("day", 1)) if menus.has_save else 0


func _on_start_game(mode: String, days: String) -> void:
	settings.mode = mode
	settings.day_length = days
	SaveSystem.save_settings(settings)
	sim.new_game(0, mode, days)
	view.reset()
	hud.reset()
	sim.pop_events()
	for m in sim.messages:
		hud.on_event({"type": "msg", "text": m.text})
	SaveSystem.save_game(sim)
	_enter_play()


func _on_continue() -> void:
	var d := SaveSystem.read_save()
	if d.is_empty() or Sim.validate_save(d) != "" or not sim.load_save(d):
		_refresh_save_info()
		menus.show_screen("title")
		return
	view.reset()
	hud.reset()
	sim.pop_events()
	hud.on_event({"type": "msg", "text": "Dawn, day %d. Snapshot restored." % sim.day})
	_enter_play()


func _enter_play() -> void:
	state = "play"
	acc = 0.0
	pending.clear()
	menus.hide_menus()
	panels.visible = false
	hud.visible = true
	touch.visible = touch_active
	touch.reset_state()
	_set_mouse(true)


func _pause() -> void:
	if state != "play":
		return
	state = "pause"
	menus.show_screen("pause")
	touch.visible = false
	_set_mouse(false)


func _resume() -> void:
	menus.hide_menus()
	state = "play"
	touch.visible = touch_active
	touch.reset_state()
	_set_mouse(true)


func _open_panel(id: String) -> void:
	if state != "play" and state != "panel":
		return
	state = "panel"
	panels.open(id)
	touch.visible = false
	touch.reset_state()
	_set_mouse(false)


func _on_panel_closed() -> void:
	if state == "panel":
		state = "play"
		touch.visible = touch_active
		_set_mouse(true)


func _on_touch_menu(id: String) -> void:
	if id == "pause":
		_pause()
	else:
		_open_panel(id)


func _on_settings_changed(s: Dictionary) -> void:
	settings = s
	audio.set_master(float(settings.volume))
	_apply_touch_setting()
	SaveSystem.save_settings(settings)


func _end(outcome: String) -> void:
	state = "end"
	panels.visible = false
	touch.visible = false
	if outcome == "win":
		SaveSystem.delete_save()
	_refresh_save_info()
	menus.end_info = {"outcome": outcome, "stats": sim.stats.duplicate(), "day": sim.day, "mode": sim.mode,
		"decoded": sim.decoded.size(), "bearings": sim.bearings.size()}
	menus.show_screen("end")
	_set_mouse(false)


# ======================================================================== input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and String(settings.touch) == "auto" and not touch_active:
		touch_active = true
		touch.visible = state == "play"
	if state == "panel":
		if event.is_action_pressed("pause") or event.is_action_pressed("map") or event.is_action_pressed("satchel") or event.is_action_pressed("logs"):
			panels.close()
			get_viewport().set_input_as_handled()
		return
	if state == "pause" and event.is_action_pressed("pause"):
		if menus.screen == "pause":
			_resume()
		else:
			menus.show_screen("pause")
		get_viewport().set_input_as_handled()
		return
	if state != "play":
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		mouse_look += Vector2(m.relative.x, m.relative.y * (-1.0 if settings.invert_y else 1.0)) * 0.0024 * float(settings.mouse_sens)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not touch_active and mb.button_index == MOUSE_BUTTON_LEFT:
			_set_mouse(true)
		var fine := bool(settings.fine_tune) or mb.ctrl_pressed
		var stepv := R.TUNE_WHEEL_FINE if fine else R.TUNE_WHEEL
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			wheel_tune += stepv
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			wheel_tune -= stepv
	if event is InputEventKey and event.pressed and not event.echo and sim.sleeping:
		sim.sleeping = false
		hud.on_event({"type": "msg", "text": "You wake and pull on your boots."})
	if event.is_action_pressed("pause"):
		_pause()
	elif event.is_action_pressed("map"):
		_open_panel("map")
	elif event.is_action_pressed("satchel"):
		_open_panel("satchel")
	elif event.is_action_pressed("logs"):
		_open_panel("logs")
	var edge_map := {"crouch": "crouch_toggle", "heater": "heater_toggle", "flashlight": "flashlight_toggle",
		"radio": "radio_toggle", "flare": "fire_flare", "ping": "ping", "interact": "interact_pressed"}
	for a in edge_map:
		if event.is_action_pressed(a):
			pending[edge_map[a]] = true


func _gather_input(frame_dt: float) -> Dictionary:
	if film != null:
		return film.take_input()
	var inp := {}
	var mv := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var look := mouse_look
	mouse_look = Vector2.ZERO
	var pad_look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	look += pad_look * 2.6 * frame_dt * float(settings.mouse_sens) * Vector2(1.0, -1.0 if settings.invert_y else 1.0)
	var tune := wheel_tune
	wheel_tune = 0.0
	tune += (Input.get_action_strength("tune_up") - Input.get_action_strength("tune_down")) * R.TUNE_KEY_RATE * frame_dt
	inp.sprint = Input.is_action_pressed("sprint")
	inp.interact = Input.is_action_pressed("interact")
	inp.crank = Input.is_action_pressed("crank")
	if touch_active and touch.visible:
		var t := touch.consume()
		if (t.move as Vector2).length() > mv.length():
			mv = t.move
		look += t.look
		tune += float(t.tune)
		for k in t:
			if not (k in ["move", "look", "tune"]):
				if k in ["sprint", "interact", "crank"]:
					inp[k] = true
				else:
					pending[k] = true
		touch.toggles = {"heater_toggle": sim.heater_on, "flashlight_toggle": sim.flashlight, "crouch_toggle": sim.crouch,
			"radio_toggle": sim.radio_on}
		touch.radio_rect = hud.radio_rect
	inp.move = mv
	inp.look = look
	inp.tune = tune
	return inp


# ======================================================================== frame

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	if smoke_frames > 0:
		_smoke_frame()
	if state == "play" or state == "panel":
		var inp := _gather_input(delta) if state == "play" else {"move": Vector2.ZERO, "look": Vector2.ZERO, "tune": 0.0}
		var speed := R.SLEEP_SPEED if sim.sleeping else 1.0
		acc += delta * speed
		var steps := 0
		var first := true
		while acc >= DT and steps < MAX_STEPS * int(speed):
			var step_inp := inp.duplicate()
			if first:
				for k in pending:
					step_inp[k] = true
				pending.clear()
				first = false
			else:
				step_inp.look = Vector2.ZERO
				step_inp.tune = 0.0
			sim.step(DT, step_inp)
			acc -= DT
			steps += 1
			_dispatch_events()
			if sim.outcome != "":
				break
		if steps >= MAX_STEPS * int(speed):
			acc = 0.0
		if sim.outcome != "" and state != "end":
			_end(sim.outcome)
	view.update_view(delta, state == "title")
	audio.update_audio(delta, state == "title", view.camera)
	hud.update_hud(delta, settings, touch_active)
	panels.update_panel(delta)


func _dispatch_events() -> void:
	for e in sim.pop_events():
		if film != null:
			film.on_event(e)
		hud.on_event(e)
		audio.on_event(e)
		match String(e.type):
			"open_panel":
				_open_panel(String(e.panel))
			"dawn":
				SaveSystem.save_game(sim)
				hud.on_event({"type": "msg", "text": "Dawn snapshot saved."})
			"lunge":
				view.shake = 1.0
			"breach", "mimic_trap":
				view.shake = maxf(view.shake, 0.5)


func _on_breath(heavy: bool) -> void:
	if state == "title":
		return
	var cold_inside := sim.inside == "station" and sim.interior < 4.0
	if sim.inside != "station" or cold_inside:
		view.puff_breath(heavy)


# ======================================================================== smoke test (headless soak)

func _smoke_frame() -> void:
	smoke_frames -= 1
	if state == "play":
		var r := smoke_rng.randf()
		if r < 0.02:
			pending["fire_flare"] = true
		elif r < 0.03:
			pending["heater_toggle"] = true
		elif r < 0.04:
			pending["crouch_toggle"] = true
		elif r < 0.05:
			pending["ping"] = true
		elif r < 0.055:
			_open_panel(["workbench", "console", "generator", "map", "satchel", "logs"][smoke_rng.randi_range(0, 5)])
		elif r < 0.06:
			sim.sleeping = true
		mouse_look += Vector2(smoke_rng.randf_range(-0.05, 0.05), smoke_rng.randf_range(-0.02, 0.02))
		wheel_tune += smoke_rng.randf_range(-0.05, 0.05)
		Input.action_press("move_forward", smoke_rng.randf())
		if smoke_rng.randf() < 0.01:
			sim.pos = Vector2(smoke_rng.randf_range(-150, 150), smoke_rng.randf_range(-150, 150))
			sim.pos = sim.world.push_out(sim.pos, R.PLAYER_RADIUS)
		if smoke_rng.randf() < 0.002:
			sim.phase_time = float(sim.phase_len[sim.phase]) - 1.0
	elif state == "panel":
		if smoke_rng.randf() < 0.05:
			if panels.current == "workbench":
				for id in R.RECIPES:
					sim.craft(id)
			elif panels.current == "generator":
				sim.set_gen_mode(smoke_rng.randi_range(0, 2))
			panels.close()
	elif state == "end":
		smoke_log["ended"] = sim.outcome
		_on_start_game("expert", "short")
	smoke_log["max_day"] = maxi(int(smoke_log.get("max_day", 1)), sim.day)
	if smoke_frames == 0:
		Input.action_release("move_forward")
		print("SMOKE OK  day=%d phase=%d outcome=%s log=%s stalkers=%d" % [sim.day, sim.phase, sim.outcome, smoke_log, sim.stalkers.size()])
		get_tree().quit()


# ======================================================================== reference screenshots

func _snap(name: String, frames: int = 20) -> void:
	for i in frames:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(name + ".png"))
	print("shot ", name)


func _play_at(p: Vector2, yaw_deg: float, phase: int, frac: float) -> void:
	if state != "play":
		_on_start_game("guided", "standard")
	sim.phase = phase
	sim.phase_time = float(sim.phase_len[phase]) * frac
	sim.pos = p
	sim.yaw = deg_to_rad(yaw_deg)
	sim.pitch = 0.0
	acc = 0.0


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(shots_dir)
	_to_title()
	await _snap("01_title", 40)
	menus.hide_menus()
	_on_start_game("guided", "standard")
	_play_at(Vector2(0, 2.5), 0.0, 0, 0.05)
	sim.flashlight = false
	await _snap("02_station_interior")
	_play_at(Vector2(4, 16), 20.0, 0, 0.2)
	await _snap("03_calm_outside_station")
	_play_at(Vector2(26, 34), 0.0, 0, 0.5)
	sim.yaw = Sim.bearing_to(sim.pos, Vector2(34, 26))
	sim.freq = float(sim._signal("iceshed").freq)
	await _snap("04_calm_workshop_radio")
	var pod: Dictionary = sim.pods[0]
	var pp: Vector2 = pod.pos
	_play_at(pp + Vector2(0, 9), 0.0, 1, 0.5)
	sim.freq = float(sim._signal(pod.id).freq)
	await _snap("05_storm_pod")
	_play_at(Vector2(2, 24), 0.0, 2, 0.3)
	sim.flashlight = true
	var st := sim._add_stalker(Vector2(-2, 14), true)
	st.state = "track"
	await _snap("06_night_wraith_station")
	_play_at(Vector2(-116, -94), 0.0, 0, 0.6)
	sim.yaw = Sim.bearing_to(sim.pos, Vector2(-132, -104))
	await _snap("07_relay_dish")
	_play_at(Vector2(100, 74), 0.0, 1, 0.1)
	sim.yaw = Sim.bearing_to(sim.pos, Vector2(124, 58))
	await _snap("08_mast_snowcat")
	_play_at(Vector2(-6, -2), 0.0, 0, 0.2)
	sim.inv.wire = 4
	sim.inv.tube = 2
	_open_panel("workbench")
	await _snap("09_panel_workbench", 6)
	panels.close()
	_open_panel("generator")
	await _snap("10_panel_generator", 6)
	panels.close()
	sim.tapes = [0, 1]
	sim.decoded = [0]
	_open_panel("console")
	await _snap("11_panel_console", 6)
	panels.close()
	sim.bearings.append({"sig": "iceshed", "from": Vector2(0, 10), "ang": Sim.bearing_to(Vector2(0, 10), Vector2(72, -118)), "name": "ICE CORE SHED - EMERG XMTR", "kind": "site"})
	sim.bearings.append({"sig": "iceshed", "from": Vector2(40, 30), "ang": Sim.bearing_to(Vector2(40, 30), Vector2(72, -118)), "name": "ICE CORE SHED - EMERG XMTR", "kind": "site"})
	_open_panel("map")
	await _snap("12_panel_map", 6)
	panels.close()
	touch_active = true
	touch.visible = true
	_play_at(Vector2(10, 40), 200.0, 1, 0.8)
	await _snap("13_touch_layout")
	touch_active = false
	touch.visible = false
	_play_at(Vector2(-60, 80), 90.0, 2, 0.5)
	sim.core = 32.5
	sim.hallucination = 0.7
	await _snap("14_night_cold_deadair")
	sim.core = 37.0
	sim.hallucination = 0.0
	_end("win")
	await _snap("15_end_win", 10)
	get_tree().quit()
