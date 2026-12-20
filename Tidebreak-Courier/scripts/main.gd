extends Node
## Tidebreak Courier: wires the simulation to the views, HUD, harbor screens, audio and input.

const Sim = preload("res://scripts/sim.gd")
const Rules = preload("res://scripts/rules.gd")
const Bot = preload("res://scripts/bot.gd")
const WorldView = preload("res://scripts/world_view.gd")
const BoatView = preload("res://scripts/boat_view.gd")
const Puffs = preload("res://scripts/puffs.gd")
const Hud = preload("res://scripts/hud.gd")
const PortUi = preload("res://scripts/port_ui.gd")
const AudioMgr = preload("res://scripts/audio.gd")

const SAVE_PATH := "user://tidebreak_save.json"

var args: Dictionary = {}
var sim = null
var bot = null
var world_view: Node3D = null
var boat_view: Node3D = null
var puffs: Node3D = null
var hud: Control = null
var port_ui: Control = null
var audio: Node = null
var ui_layer: CanvasLayer = null
var film: Node = null

var state: String = "title"        # title | port | voyage | result | failed | pause
var paused_from: String = "port"
var autopilot: bool = false
var accum: float = 0.0
var p_prev: Dictionary = {}
var p_cur: Dictionary = {}
var touch_ui: bool = false
var touches: Dictionary = {}
var touch_rudder: float = 0.0
var touch_boom: float = NAN
var touch_hold: Dictionary = {"pump": false, "patch": false, "winch": false, "flare": false}
var shake: float = 0.0
var wake_acc: float = 0.0
var spray_acc: float = 0.0
var last_slam: float = 0.0
var key_edge: Dictionary = {}
var elapsed: float = 0.0
var frame_dt: float = 1.0 / 60.0
var manual_cam: bool = false

func _ready() -> void:
	args = _parse_args()
	randomize()
	var seed_v: int = int(args.get("seed", "1"))
	sim = Sim.new(seed_v)
	bot = Bot.new()
	touch_ui = OS.has_feature("mobile") or args.has("touch")
	world_view = WorldView.new()
	world_view.name = "WorldView"
	add_child(world_view)
	boat_view = BoatView.new()
	boat_view.name = "Boat"
	add_child(boat_view)
	puffs = Puffs.new()
	puffs.name = "Puffs"
	add_child(puffs)
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	hud = Hud.new()
	hud.sim = sim
	hud.touch_ui = touch_ui
	ui_layer.add_child(hud)
	port_ui = PortUi.new()
	port_ui.sim = sim
	port_ui.touch_ui = touch_ui
	ui_layer.add_child(port_ui)
	audio = AudioMgr.new()
	add_child(audio)
	boat_view.wave_h = Callable(world_view, "wave_height")
	world_view.puffs = puffs
	world_view.build(sim.world)
	port_ui.start_pressed.connect(_on_start)
	port_ui.continue_pressed.connect(_on_start)
	port_ui.new_game_pressed.connect(_on_new_game)
	port_ui.depart_pressed.connect(do_depart)
	port_ui.resume_pressed.connect(_on_resume)
	port_ui.quit_title_pressed.connect(_on_quit_title)
	port_ui.recover_pressed.connect(_on_recover)
	port_ui.result_continue_pressed.connect(_on_result_continue)
	port_ui.assist_toggled.connect(_on_assist)
	if not args.has("fresh"):
		_load()
	if args.has("autopilot"):
		autopilot = true
	_snap_view()
	world_view.snap_camera(sim)
	_set_state("title")
	if args.has("skip_title"):
		_on_start()
	if args.has("film"):
		var script: Script = load("res://scripts/film.gd")
		if script != null:
			film = script.new()
			film.main = self
			film.name = "Film"
			add_child(film)
	if args.has("mute"):
		audio.set_muted(true)

func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		var s: String = String(a)
		if s.begins_with("--"):
			var kv: PackedStringArray = s.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out

# ------------------------------------------------------------------ state changes

func _set_state(s: String) -> void:
	state = s
	var voyage_like: bool = s == "voyage" or (s == "pause" and paused_from == "voyage")
	hud.visible = voyage_like or s == "failed" or s == "result"
	match s:
		"title":
			port_ui.has_save = FileAccess.file_exists(SAVE_PATH)
			port_ui.show_screen("title")
			audio.music(true, 0.8)
		"port":
			port_ui.show_screen("port")
			audio.music(true, 0.7)
		"voyage":
			port_ui.show_screen("none")
			audio.music(true, 0.45)
		"result":
			port_ui.show_screen("result")
			audio.sfx("win", -2.0)
		"failed":
			port_ui.show_screen("failed")
		"pause":
			port_ui.show_screen("pause")
	_update_mood_override()

func _update_mood_override() -> void:
	if world_view == null:
		return
	if film != null and film.mood_lock != "":
		world_view.mood_override = film.mood_lock
		return
	if state == "voyage" or (state == "pause" and paused_from == "voyage") or state == "failed" or state == "result":
		world_view.mood_override = ""
	else:
		var idx: int = int(Rules.SEASON_ORDER[sim.voyages_done % Rules.SEASON_ORDER.size()])
		world_view.mood_override = String(Rules.SEASONS[idx]["id"])

func _on_start() -> void:
	audio.sfx("ui")
	if sim.mode == "voyage":
		_set_state("voyage")
	else:
		_set_state("port")

func _on_new_game() -> void:
	audio.sfx("ui")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	sim = Sim.new(sim.seed_value)
	hud.sim = sim
	port_ui.sim = sim
	world_view.build(sim.world)
	_snap_view()
	_set_state("port")

func do_depart() -> void:
	if not sim.depart():
		return
	audio.sfx("bell", -6.0)
	accum = 0.0
	_snap_view()
	world_view.snap_camera(sim)
	hud.toasts.clear()
	_set_state("voyage")
	_save()

func _on_resume() -> void:
	_set_state(paused_from)

func _on_quit_title() -> void:
	_save()
	_set_state("title")

func _on_recover() -> void:
	sim.recover_from_failure()
	_snap_view()
	_set_state("port")
	_save()

func _on_result_continue() -> void:
	audio.sfx("ui")
	sim.continue_from_result()
	_set_state("port")
	_save()

func _on_assist(on: bool) -> void:
	sim.assist = on
	port_ui.mark_dirty()
	audio.sfx("ui")

func set_autopilot(on: bool) -> void:
	autopilot = on

# ------------------------------------------------------------------ save

func _save() -> void:
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(sim.to_save()))

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		sim.from_save(d)

# ------------------------------------------------------------------ frame loop

func _snap_state() -> Dictionary:
	return {"pos": sim.pos, "hdg": sim.hdg, "heel": sim.heel, "boom": sim.boom, "rudder": sim.rudder}

func _snap_view() -> void:
	p_cur = _snap_state()
	p_prev = p_cur.duplicate()

func _process(dt: float) -> void:
	frame_dt = minf(dt, 0.1)
	elapsed += frame_dt
	_hotkeys()
	if state == "voyage":
		_advance(frame_dt)
	_update_views(frame_dt)
	if film != null and film.has_method("late_update"):
		film.late_update(frame_dt)

func _hotkeys() -> void:
	if _edge(KEY_ESCAPE):
		if state == "voyage" or state == "port":
			paused_from = state
			_set_state("pause")
		elif state == "pause":
			_set_state(paused_from)
	if _edge(KEY_M):
		audio.set_muted(not audio.muted)
	if _edge(KEY_F11):
		var m: int = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if _edge(KEY_F9):
		autopilot = not autopilot
		hud.toast("Autopilot %s" % ("ON" if autopilot else "OFF"), "info")
	if _edge(KEY_H) and OS.is_debug_build():
		hud.visible_hud = not hud.visible_hud

func _edge(k: Key) -> bool:
	var now: bool = Input.is_key_pressed(k)
	var was: bool = bool(key_edge.get(k, false))
	key_edge[k] = now
	return now and not was

func _advance(dt: float) -> void:
	accum += dt
	var n: int = 0
	while accum >= Rules.STEP and n < 6:
		var inp: Dictionary = _gather_input()
		sim.step(inp)
		_consume_events()
		p_prev = p_cur
		p_cur = _snap_state()
		accum -= Rules.STEP
		n += 1
		if sim.mode != "voyage":
			_on_voyage_end()
			break
	if n >= 6:
		accum = 0.0

func _on_voyage_end() -> void:
	_consume_events()
	_snap_view()
	if sim.mode == "result":
		_set_state("result")
		_save()
	elif sim.mode == "failed":
		audio.handle_event("fail")
		_set_state("failed")
	else:
		_set_state("port")
		_save()

func _gather_input() -> Dictionary:
	if autopilot:
		var bi: Dictionary = bot.think(sim)
		if film != null and film.has_method("tweak_input"):
			bi = film.tweak_input(bi)
		return bi
	var inp: Dictionary = {}
	var r: float = 0.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		r += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		r -= 1.0
	if absf(touch_rudder) > 0.02:
		r = touch_rudder
	inp["rudder"] = r
	var bd: float = 0.0
	if Input.is_key_pressed(KEY_E):
		bd += 1.0
	if Input.is_key_pressed(KEY_Q):
		bd -= 1.0
	inp["boom_delta"] = bd
	var bl: float = 0.0
	if Input.is_key_pressed(KEY_C):
		bl += 1.0
	if Input.is_key_pressed(KEY_Z):
		bl -= 1.0
	inp["ballast_delta"] = bl
	if not is_nan(touch_boom):
		inp["boom_set"] = touch_boom
	inp["pump"] = Input.is_key_pressed(KEY_P) or bool(touch_hold["pump"])
	inp["patch"] = Input.is_key_pressed(KEY_X) or bool(touch_hold["patch"])
	inp["winch"] = Input.is_key_pressed(KEY_G) or bool(touch_hold["winch"])
	inp["flare"] = Input.is_key_pressed(KEY_F) or bool(touch_hold["flare"])
	return inp

func _consume_events() -> void:
	for e in sim.take_events():
		var kind: String = String(e["kind"])
		hud.toast(String(e["text"]), kind)
		audio.handle_event(kind)
		match kind:
			"slam":
				shake += 0.5
				hud.flash_white = 0.6
			"bump", "aground", "rub":
				shake += 0.9
				hud.flash_red = 0.7
			"shift", "leak", "crab", "leech", "log":
				shake += 0.4
				hud.flash_red = 0.5
			"flare":
				_flare_fx()

func _flare_fx() -> void:
	var f: Vector2 = Vector2.from_angle(sim.hdg)
	for i in range(14):
		puffs.spark(Vector3(sim.pos.x + f.x * 1.5, 3.2, sim.pos.y + f.y * 1.5), 1)

func lerp_state() -> Dictionary:
	var a: float = clampf(accum / Rules.STEP, 0.0, 1.0) if state == "voyage" else 1.0
	return {
		"pos": (p_prev["pos"] as Vector2).lerp(p_cur["pos"], a),
		"hdg": lerp_angle(float(p_prev["hdg"]), float(p_cur["hdg"]), a),
		"heel": lerpf(float(p_prev["heel"]), float(p_cur["heel"]), a),
		"boom": lerpf(float(p_prev["boom"]), float(p_cur["boom"]), a),
		"rudder": lerpf(float(p_prev["rudder"]), float(p_cur["rudder"]), a),
	}

func _update_views(dt: float) -> void:
	var active: bool = state == "voyage" or state == "failed" or state == "result" or (state == "pause" and paused_from == "voyage")
	if state != "voyage" and state != "pause":
		_snap_view()
	var ls: Dictionary = lerp_state()
	_update_mood_override()
	var run_dt: float = dt if state != "pause" else 0.0
	world_view.update_frame(run_dt, sim)
	boat_view.update_from(sim, ls["pos"], float(ls["hdg"]), float(ls["heel"]), float(ls["boom"]), float(ls["rudder"]), run_dt)
	if state == "voyage" or (state == "pause" and paused_from == "voyage"):
		_fx(run_dt, ls)
	elif state == "port" or state == "title" or state == "result":
		_harbor_fx(run_dt, ls)
	if not manual_cam:
		var cmode: String = "chase" if (state == "voyage" or (state == "pause" and paused_from == "voyage") or state == "failed") else "orbit"
		var sh: float = shake
		shake = 0.0
		world_view.update_camera(run_dt, sim, cmode, sh)
	hud.queue_redraw()
	audio.update(dt, sim, active)

func _fx(dt: float, ls: Dictionary) -> void:
	if dt <= 0.0:
		return
	var pos: Vector2 = ls["pos"]
	var hdg: float = ls["hdg"]
	var f: Vector2 = Vector2.from_angle(hdg)
	var side: Vector2 = Vector2(-f.y, f.x)
	var spd: float = sim.speed
	wake_acc += dt * (spd * 3.2)
	while wake_acc >= 1.0:
		wake_acc -= 1.0
		var jitter: float = randf_range(-0.7, 0.7)
		var wp: Vector2 = pos - f * 2.6 + side * jitter
		puffs.foam(Vector3(wp.x, world_view.wave_height(wp.x, wp.y) + 0.12, wp.y), 1)
		var bp: Vector2 = pos + f * 2.4 + side * (0.6 if randf() < 0.5 else -0.6)
		if spd > 1.2:
			puffs.foam(Vector3(bp.x, world_view.wave_height(bp.x, bp.y) + 0.12, bp.y), 1)
	spray_acc += dt * clampf(spd - 2.5, 0.0, 6.0) * 2.0
	while spray_acc >= 1.0:
		spray_acc -= 1.0
		var bp2: Vector2 = pos + f * 2.5
		puffs.spray(Vector3(bp2.x, world_view.wave_height(bp2.x, bp2.y) + 0.3, bp2.y), Vector3(side.x * signf(randf() - 0.5), 0.0, side.y * signf(randf() - 0.5)), 1, 0.7)
	if absf(sim.heel) > 28.0 and spd > 1.5 and randf() < 0.5:
		var lee: float = signf(sim.heel)
		var lp: Vector2 = pos + side * lee * 1.0
		puffs.spray(Vector3(lp.x, world_view.wave_height(lp.x, lp.y) + 0.4, lp.y), Vector3(side.x * lee, 0.0, side.y * lee), 2, 0.9)
	if sim.slam_flash > 0.9 and last_slam <= 0.9:
		var bp3: Vector2 = pos + f * 2.2
		puffs.spray(Vector3(bp3.x, world_view.wave_height(bp3.x, bp3.y) + 0.4, bp3.y), Vector3(f.x, 0.0, f.y), 26, 1.5)
		shake += 0.35
	last_slam = sim.slam_flash
	if sim.pumping and randf() < 0.5:
		var sp: Vector2 = pos + side * 1.1
		puffs.spray(Vector3(sp.x, 0.7 + world_view.wave_height(sp.x, sp.y), sp.y), Vector3(side.x, 0.0, side.y), 1, 0.5)
	if sim.flare_t > 0.0:
		var tp: Vector2 = pos + f * 0.7
		if randf() < 0.6:
			puffs.spark(Vector3(tp.x, 5.5 + (Rules.FLARE_TIME - sim.flare_t) * 0.0, tp.y), 1)

func _harbor_fx(dt: float, ls: Dictionary) -> void:
	if dt <= 0.0:
		return
	# lazy foam around the moored skiff
	wake_acc += dt * 1.1
	if wake_acc >= 1.0:
		wake_acc = 0.0
		var pos: Vector2 = ls["pos"]
		var a: float = randf() * TAU
		var wp: Vector2 = pos + Vector2.from_angle(a) * randf_range(1.5, 3.0)
		puffs.foam(Vector3(wp.x, world_view.wave_height(wp.x, wp.y) + 0.1, wp.y), 1)

# ------------------------------------------------------------------ touch

func _input(event: InputEvent) -> void:
	if not touch_ui or state != "voyage" or autopilot:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		var p: Vector2 = _to_ui(st.position)
		if st.pressed:
			var b: String = hud.button_at(p)
			if b != "":
				touch_hold[b] = true
				touches[st.index] = {"kind": "btn", "id": b}
			elif p.x < vp.x * 0.5:
				touches[st.index] = {"kind": "rudder", "x0": p.x}
			else:
				touches[st.index] = {"kind": "trim", "x0": p.x, "b0": sim.boom}
		else:
			if touches.has(st.index):
				var t: Dictionary = touches[st.index]
				if t["kind"] == "btn":
					touch_hold[t["id"]] = false
				elif t["kind"] == "rudder":
					touch_rudder = 0.0
				elif t["kind"] == "trim":
					touch_boom = NAN
				touches.erase(st.index)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if touches.has(sd.index):
			var t2: Dictionary = touches[sd.index]
			var p2: Vector2 = _to_ui(sd.position)
			if t2["kind"] == "rudder":
				touch_rudder = clampf((p2.x - float(t2["x0"])) / 140.0, -1.0, 1.0)
			elif t2["kind"] == "trim":
				touch_boom = clampf(float(t2["b0"]) + (p2.x - float(t2["x0"])) / (vp.x * 0.22) * Rules.MAX_BOOM, -Rules.MAX_BOOM, Rules.MAX_BOOM)

func _to_ui(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p

# ------------------------------------------------------------------ helpers for the film director and tests

func screenshot(path: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(path)

func quit_app() -> void:
	get_tree().quit()
