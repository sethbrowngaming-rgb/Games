extends Node
## Glue: builds the scene tree in code, registers input actions at run time, feeds the Sim one input dictionary per
## frame, turns Sim events into UI/sound, and owns the game-state machine (title / play / pause / harbor / won).

enum State { TITLE, PLAY, PAUSED, HARBOR, WON }

const SETTINGS_PATH := "user://tidebound_settings.cfg"
const AUTOSAVE_EVERY := 45.0
const MAX_STEP := 1.0 / 30.0
const ZOOM_MIN := 0.55
const ZOOM_MAX := 1.9
const ZOOM_DEFAULT := 1.15

var state: int = State.TITLE
var sim: Sim
var settings := {"cycle_idx": 1, "assist": true, "touch_mode": 0, "tilt": false, "volume": 0.8, "labels": true}

var world: Node2D
var terrain_view: TerrainView
var world_view: WorldView
var cam: Camera2D
var ui: CanvasLayer
var hud: Hud
var touch: TouchControls
var menus: Menus
var sfx: Sfx

var zoom := ZOOM_DEFAULT
var zoom_target := ZOOM_DEFAULT
var anim := 0.0
var _shake := 0.0
var _autosave_t := 0.0
var _title_t := 0.0
var _siren_t := 0.0
var _cancel_pending := false
var _buoy_click := false
var _buoy_click_to := Vector2.ZERO
var _prev_lens := 0
var _tilt_cal := Vector3.ZERO
var _tilt_have := false
var _tilt_warned := false
var _headless_ui := false


func _ready() -> void:
	_register_actions()
	_load_settings()

	world = Node2D.new()
	add_child(world)
	terrain_view = TerrainView.new()
	world.add_child(terrain_view)
	world_view = WorldView.new()
	world.add_child(world_view)
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(Rules.WORLD_W)
	cam.limit_bottom = int(Rules.WORLD_H)
	world.add_child(cam)
	cam.enabled = true

	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	hud = Hud.new()
	ui.add_child(hud)
	touch = TouchControls.new()
	ui.add_child(touch)
	menus = Menus.new()
	menus.settings = settings
	menus.action.connect(_on_menu_action)
	ui.add_child(menus)
	touch.world_tap.connect(_on_world_tap)
	touch.pinch.connect(_on_pinch)

	sfx = Sfx.new()
	add_child(sfx)

	get_viewport().size_changed.connect(_on_resized)
	_start_title()


# ------------------------------------------------------------------------------------------------
#  setup helpers
# ------------------------------------------------------------------------------------------------

func _register_actions() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"mode_1": [KEY_1, KEY_KP_1], "mode_2": [KEY_2, KEY_KP_2], "mode_3": [KEY_3, KEY_KP_3],
		"ping": [KEY_SPACE], "freq": [KEY_F], "act": [KEY_E],
		"buoy": [KEY_B], "torch": [KEY_T], "silent": [KEY_SHIFT], "surface": [KEY_X],
		"chart": [KEY_M], "pause": [KEY_ESCAPE, KEY_P], "help": [KEY_H],
	}
	for name in map.keys():
		if InputMap.has_action(name):
			InputMap.action_erase_events(name)
		else:
			InputMap.add_action(name)
		for k in map[name]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(name, ev)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var ci: Variant = cfg.get_value("s", "cycle_idx", 1)
	if typeof(ci) == TYPE_INT and int(ci) >= 0 and int(ci) < Rules.CYCLE_SECONDS.size():
		settings.cycle_idx = int(ci)
	var tm: Variant = cfg.get_value("s", "touch_mode", 0)
	if typeof(tm) == TYPE_INT and int(tm) >= 0 and int(tm) <= 2:
		settings.touch_mode = int(tm)
	var vol: Variant = cfg.get_value("s", "volume", 0.8)
	if typeof(vol) == TYPE_FLOAT or typeof(vol) == TYPE_INT:
		settings.volume = clampf(float(vol), 0.0, 1.0)
	for k in ["assist", "tilt", "labels"]:
		var v: Variant = cfg.get_value("s", k, settings[k])
		if typeof(v) == TYPE_BOOL:
			settings[k] = bool(v)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("s", k, settings[k])
	cfg.save(SETTINGS_PATH)


func touch_on() -> bool:
	match int(settings.touch_mode):
		1:
			return true
		2:
			return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")


func _apply_settings() -> void:
	sfx.set_volume(float(settings.volume))
	world_view.show_labels = bool(settings.labels)
	if sim != null:
		sim.assist = bool(settings.assist)
	var t := touch_on()
	hud.set_touch(t)
	menus.touch_ui = t
	touch.mouse_emulation = t and not DisplayServer.is_touchscreen_available() and not OS.has_feature("mobile")
	_refresh_touch_enabled()


func _refresh_touch_enabled() -> void:
	touch.set_enabled(touch_on() and state == State.PLAY)


func _on_resized() -> void:
	pass


func _bind(s: Sim) -> void:
	sim = s
	terrain_view.setup(s)
	world_view.bind(s)
	hud.bind(s, terrain_view.height_tex)
	touch.sim = s
	menus.sim = s
	cam.position = s.pos
	_prev_lens = int(s.cargo.lens)
	_siren_t = 0.0
	_apply_settings()


func _start_title() -> void:
	var s := Sim.new()
	s.setup(300.0, true)
	s.time_scale = 12.0
	_bind(s)
	state = State.TITLE
	_title_t = 0.0
	zoom = 0.9
	zoom_target = 0.9
	hud.visible = false
	menus.has_save = SaveSystem.has_save()
	menus.show_title()
	_refresh_touch_enabled()
	sfx.start_ambient()


func start_new_game() -> void:
	var s := Sim.new()
	s.setup(Rules.CYCLE_SECONDS[int(settings.cycle_idx)], bool(settings.assist))
	_bind(s)
	_enter_play()
	zoom = ZOOM_DEFAULT
	zoom_target = ZOOM_DEFAULT
	hud.show_banner("TIDEBOUND", "Ping the water. Find a wreck. Mind the tide.", Color(0.95, 0.8, 0.4))


func continue_game() -> void:
	var s := Sim.new()
	s.setup(300.0, bool(settings.assist))
	if SaveSystem.load_from_disk(s):
		_bind(s)
		sim.assist = bool(settings.assist)
		_enter_play()
		zoom = ZOOM_DEFAULT
		zoom_target = ZOOM_DEFAULT
		hud.push_toast("Game loaded. You wake at your last position.", "good")
	else:
		menus.title_note = "That save could not be read, so it was ignored."
		menus.show_title()


func _enter_play() -> void:
	state = State.PLAY
	menus.close()
	hud.visible = true
	hud.help_t = 0.0
	_autosave_t = 0.0
	_cancel_pending = false
	_refresh_touch_enabled()
	touch.reset()


func _save(quiet: bool = true) -> void:
	if sim == null:
		return
	var ok := SaveSystem.save_to_disk(sim)
	if not quiet:
		hud.push_toast("Game saved." if ok else "Could not write the save file.", "good" if ok else "warn")


# ------------------------------------------------------------------------------------------------
#  menu actions
# ------------------------------------------------------------------------------------------------

func _on_menu_action(name: String) -> void:
	match name:
		"new_game":
			start_new_game()
		"continue":
			continue_game()
		"quit_app":
			get_tree().quit()
		"settings":
			_save_settings()
			_apply_settings()
		"resume":
			_enter_play()
		"save":
			_save(false)
		"quit_title":
			if state != State.TITLE and sim != null:
				_save()
			_start_title()
		"undock":
			_save()
			_enter_play()
		"harbor_changed":
			_save()
		"keep_exploring":
			_enter_play()


func _open_pause() -> void:
	state = State.PAUSED
	touch.reset()
	_refresh_touch_enabled()
	menus.sim = sim
	menus.back_to = "pause"
	menus.show_pause()


func _open_harbor(msg: String = "") -> void:
	state = State.HARBOR
	touch.reset()
	_refresh_touch_enabled()
	menus.sim = sim
	menus.harbor_message = msg
	menus.show_harbor()
	_save()


# ------------------------------------------------------------------------------------------------
#  input
# ------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if menus.is_open():
			menus.handle_cancel()
		elif state == State.PLAY:
			if sim != null and not sim.lock.is_empty():
				_cancel_pending = true
			elif hud.big_map:
				hud.big_map = false
			else:
				_open_pause()
		get_viewport().set_input_as_handled()
		return
	if state != State.PLAY:
		return
	if event.is_action_pressed("chart"):
		hud.big_map = not hud.big_map
	elif event.is_action_pressed("help"):
		hud.show_help = not hud.show_help
		hud.help_t = 0.0
	if touch.enabled and not touch.mouse_emulation and event is InputEventMouse:
		return          # touch devices also synthesise mouse events: ignore them in the world
	if touch.enabled and touch.mouse_emulation and event is InputEventMouse:
		return          # the on-screen controls own the mouse in touch-UI test mode
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_target = clampf(zoom_target * 1.1, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_target = clampf(zoom_target / 1.1, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_LEFT:
				_on_world_tap(event.position)
			MOUSE_BUTTON_RIGHT:
				_buoy_click = true
				_buoy_click_to = _screen_to_world(event.position)


func _screen_to_world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func _on_world_tap(screen_pos: Vector2) -> void:
	if state != State.PLAY or sim == null:
		return
	if hud.big_map:
		hud.big_map = false
		return
	var mr := hud._map_rect()
	if mr.grow(6.0).has_point(screen_pos):
		hud.big_map = true
		return
	var wp := _screen_to_world(screen_pos)
	wp.x = clampf(wp.x, 0.0, Rules.WORLD_W)
	wp.y = clampf(wp.y, 0.0, Rules.WORLD_H)
	sim.waypoint = wp
	sim.has_waypoint = true


func _on_pinch(ratio: float) -> void:
	zoom_target = clampf(zoom_target * ratio, ZOOM_MIN, ZOOM_MAX)


func _gather() -> Dictionary:
	var inp := Sim.empty_input()
	var mv := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var t_on := touch.enabled
	if t_on and touch.move.length() > 0.0:
		mv = touch.move
	elif t_on and bool(settings.tilt):
		mv = _tilt_vector()
	inp.move = mv
	var want_mode := -1
	for i in range(3):
		if Input.is_action_just_pressed("mode_%d" % (i + 1)):
			want_mode = i
	if t_on and touch.consume("mode"):
		want_mode = (sim.mode + 1) % 3
	inp.mode = want_mode
	inp.ping = Input.is_action_just_pressed("ping") or (t_on and touch.consume("ping"))
	inp.freq = Input.is_action_just_pressed("freq") or (t_on and touch.consume("freq"))
	inp.act_held = Input.is_action_pressed("act") or (t_on and touch.act_held)
	inp.act_pressed = Input.is_action_just_pressed("act") or (t_on and touch.consume("act"))
	var key_buoy := Input.is_action_just_pressed("buoy")
	var touch_buoy := t_on and touch.consume("buoy")
	if key_buoy or touch_buoy or _buoy_click:
		inp.buoy = true
		if _buoy_click:
			inp.buoy_to = _buoy_click_to
		elif touch_buoy or not DisplayServer.window_is_focused():
			inp.buoy_to = sim.pos + Vector2.from_angle(sim.angle) * 220.0
		else:
			inp.buoy_to = _screen_to_world(get_viewport().get_mouse_position())
	_buoy_click = false
	inp.torch = Input.is_action_just_pressed("torch") or (t_on and touch.consume("torch"))
	inp.silent = Input.is_action_pressed("silent") or (t_on and touch.silent_on)
	inp.surface = Input.is_action_just_pressed("surface") or (t_on and touch.consume("surface"))
	inp.cancel = _cancel_pending
	_cancel_pending = false
	if t_on and touch.consume("pause"):
		_open_pause()
	return inp


func _tilt_vector() -> Vector2:
	## Experimental: tilt the device to steer. Falls back to nothing when no motion sensor is reporting.
	var g := Input.get_gravity()
	if g.length() < 1.0:
		if not _tilt_warned:
			_tilt_warned = true
			hud.push_toast("Tilt steering: no motion sensor found, use the stick.", "warn")
		return Vector2.ZERO
	if not _tilt_have:
		_tilt_cal = g
		_tilt_have = true
	var d := Vector2(g.x - _tilt_cal.x, -(g.y - _tilt_cal.y)) / 4.0
	if d.length() < 0.12:
		return Vector2.ZERO
	return d.limit_length(1.0)


# ------------------------------------------------------------------------------------------------
#  per-frame
# ------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	anim += dt
	if sim == null:
		return
	dt = minf(dt, 0.1)
	match state:
		State.TITLE:
			_process_title(dt)
		State.PLAY:
			_process_play(dt)
		_:
			pass
	_update_camera(dt)
	terrain_view.update_from(sim, anim, Hud.strike_flash(sim))
	if state != State.TITLE:
		var tension := 1.0 if sim.wave_on else (0.55 if sim.siren_on else 0.0)
		sfx.set_tension(tension)
	else:
		sfx.set_tension(0.0)


func _process_title(dt: float) -> void:
	_title_t += dt
	sim.step(dt, Sim.empty_input())
	sim.events.clear()
	sim.hull = 100.0


func _process_play(dt: float) -> void:
	var inp := _gather()
	if state != State.PLAY:
		return
	if sim.docked and sim.dock_spot != null and sim.dock_spot.kind == Spot.Kind.PIER and bool(inp.act_pressed):
		_open_harbor()
		return
	var n := maxi(1, ceili(dt / MAX_STEP))
	var h := dt / float(n)
	for i in range(n):
		sim.step(h, inp)
		inp.ping = false
		inp.freq = false
		inp.buoy = false
		inp.torch = false
		inp.surface = false
		inp.act_pressed = false
		inp.mode = -1
		inp.cancel = false
	_process_events()
	if sim.siren_on:
		_siren_t -= dt
		if _siren_t <= 0.0:
			_siren_t = 1.7
			sfx.play("siren", -7.0)
	else:
		_siren_t = 0.0
	var lens_now := int(sim.cargo.lens)
	if lens_now > _prev_lens:
		sfx.play("lens", -2.0)
	_prev_lens = lens_now
	_autosave_t += dt
	if _autosave_t >= AUTOSAVE_EVERY and sim.lock.is_empty() and sim.snared == null:
		_autosave_t = 0.0
		_save()
	_shake = maxf(0.0, _shake - dt * 1.6)


func _process_events() -> void:
	var evs := sim.events.duplicate()
	sim.events.clear()
	for e in evs:
		match String(e.type):
			"toast":
				hud.push_toast(String(e.text), String(e.kind))
				if String(e.kind) == "danger":
					_shake = maxf(_shake, 0.35)
			"sfx":
				_play_sfx(String(e.name))
			"phase":
				var p := int(e.phase)
				hud.show_banner(Rules.PHASE_NAMES[p], Rules.PHASE_HINT[p], Hud.PHASE_COL[p])
			"dock_menu":
				_open_harbor()
				return
			"win":
				state = State.WON
				touch.reset()
				_refresh_touch_enabled()
				_save()
				sfx.play("lens", 0.0)
				menus.sim = sim
				menus.show_win()
				return
			"respawn":
				_shake = 0.8
				hud.show_banner("EMERGENCY FLOAT", "The hull gave way. You drift to safety and lose cargo.", Color(1.0, 0.45, 0.4))


func _play_sfx(name: String) -> void:
	match name:
		"ping":
			sfx.play("ping", -3.0, [0.62, 1.0, 1.55][sim.freq_idx])
		"crash":
			sfx.play("crash", -2.0)
			_shake = maxf(_shake, 0.45)
		"thunder":
			sfx.play("thunder", -4.0)
			_shake = maxf(_shake, 0.2)
		"mode", "pickup", "dock", "buoy", "torch", "cutter", "growl", "wave", "siren":
			sfx.play(name, -3.0)


func _update_camera(dt: float) -> void:
	if state == State.TITLE:
		var c := Vector2(1250.0 + 850.0 * sin(_title_t * 0.045), 840.0 + 430.0 * sin(_title_t * 0.031 + 1.3))
		cam.position = cam.position.lerp(c, 1.0 - exp(-1.5 * dt))
	else:
		var target := sim.pos + sim.vel * 0.3
		cam.position = cam.position.lerp(target, 1.0 - exp(-7.0 * dt))
	zoom = lerpf(zoom, zoom_target, 1.0 - exp(-8.0 * dt))
	cam.zoom = Vector2(zoom, zoom)
	if _shake > 0.0:
		cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake * 14.0
	else:
		cam.offset = Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if state == State.PLAY or state == State.PAUSED or state == State.HARBOR:
			_save()
		if what == NOTIFICATION_APPLICATION_PAUSED and state == State.PLAY:
			_open_pause()
