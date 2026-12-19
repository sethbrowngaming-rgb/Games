extends Node
## Glue: input, the fixed-step loop, the title / pause / help / end states, and event dispatch to the view, HUD and audio.
## Launch options (after "--"):  --film MODE --out DIR   (film director, see film.gd)    --smoke SECONDS   (bot plays headless-safe)

const R = preload("res://scripts/rules.gd")
const SimC = preload("res://scripts/sim.gd")
const ViewC = preload("res://scripts/world_view.gd")
const HudC = preload("res://scripts/hud.gd")
const AudioC = preload("res://scripts/audio.gd")
const STEP := 1.0 / 60.0
const SEEDS := [23, 11, 3, 7, 19]

var sim
var view
var hud
var audio
var layer: CanvasLayer
var state := "title"
var prev_state := "title"
var seed_i := 0
var acc := 0.0
var pending: Array = []
var end_t := -1.0
var film_active := false
var smoke_left := -1.0
var bot_mem := {}
var held_actions: Array = []


func _ready() -> void:
	get_window().title = "Thawline"
	_map_inputs()
	view = ViewC.new()
	add_child(view)
	audio = AudioC.new()
	add_child(audio)
	audio.build()
	layer = CanvasLayer.new()
	add_child(layer)
	hud = HudC.new()
	layer.add_child(hud)
	new_game(SEEDS[0])
	set_state("title")
	var args := OS.get_cmdline_user_args()
	var film_mode := ""
	var out := ""
	var i := 0
	while i < args.size():
		var a: String = args[i]
		if a == "--film" and i + 1 < args.size():
			film_mode = args[i + 1]
			i += 1
		elif a == "--out" and i + 1 < args.size():
			out = args[i + 1]
			i += 1
		elif a == "--smoke" and i + 1 < args.size():
			smoke_left = float(args[i + 1])
			i += 1
		i += 1
	if film_mode != "":
		film_active = true
		var f = load("res://scripts/film.gd").new()
		add_child(f)
		f.run(self, film_mode, out)
	elif smoke_left > 0.0:
		set_state("play")


func _map_inputs() -> void:
	var defs := {
		"mv_left": [KEY_A, KEY_LEFT], "mv_right": [KEY_D, KEY_RIGHT], "mv_up": [KEY_W, KEY_UP], "mv_down": [KEY_S, KEY_DOWN],
		"run": [KEY_SHIFT], "use": [KEY_E], "thump": [KEY_SPACE, KEY_T], "flare": [KEY_F], "shroud": [KEY_G], "craft": [KEY_C],
		"cam_left": [KEY_Q], "cam_right": [KEY_R], "help": [KEY_H, KEY_F1], "pause": [KEY_ESCAPE, KEY_P],
		"start": [KEY_ENTER, KEY_KP_ENTER], "mute": [KEY_M], "fullscreen": [KEY_F11],
		"buy1": [KEY_1, KEY_KP_1], "buy2": [KEY_2, KEY_KP_2], "buy3": [KEY_3, KEY_KP_3], "buy4": [KEY_4, KEY_KP_4],
	}
	for nm in defs.keys():
		if not InputMap.has_action(nm):
			InputMap.add_action(nm)
		for k in defs[nm]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(nm, ev)


# =================================================================== game flow
func new_game(seed_v: int) -> void:
	sim = SimC.new()
	sim.setup(seed_v, true)
	view.build(sim)
	audio.setup(sim)
	hud.sim = sim
	hud.msgs.clear()
	hud.end_info = {}
	view.cam_yaw = 0.0
	acc = 0.0
	end_t = -1.0
	pending.clear()
	bot_mem = {}


func set_state(s: String) -> void:
	if s == "help":
		prev_state = state
	state = s
	var map := {"title": "title", "play": "none", "pause": "pause", "help": "help", "end": "end"}
	hud.screen = map[s]
	view.menu_mode = (s == "title")


func start_game() -> void:
	seed_i = (seed_i + 1) % SEEDS.size() if state == "end" or state == "pause" else seed_i
	new_game(SEEDS[seed_i])
	set_state("play")


func _unhandled_input(ev: InputEvent) -> void:
	if film_active:
		return
	if ev is InputEventScreenTouch or ev is InputEventScreenDrag:
		hud.touch_event(ev)
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			if state == "title" or state == "end":
				start_game()
		return
	if ev is InputEventMouseMotion and state == "play":
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			view.cam_yaw -= (ev as InputEventMouseMotion).relative.x * 0.006
		return
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.is_action_pressed("fullscreen"):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif ev.is_action_pressed("mute"):
		audio.muted = not audio.muted
	elif ev.is_action_pressed("start"):
		if state == "title" or state == "end" or state == "pause":
			start_game()
	elif ev.is_action_pressed("help"):
		if state == "help":
			set_state(prev_state)
		elif state != "end":
			set_state("help")
	elif ev.is_action_pressed("pause"):
		if state == "play":
			if sim.relay_open:
				pending.append("close")
			else:
				set_state("pause")
		elif state == "pause":
			set_state("play")
		elif state == "help":
			set_state(prev_state)
	elif state == "play":
		for pair in [["use", "use"], ["thump", "thump"], ["flare", "flare"], ["shroud", "shroud"], ["craft", "craft"]]:
			if ev.is_action_pressed(pair[0]):
				pending.append(pair[1])
		for pair in [["buy1", "buy_drill"], ["buy2", "buy_suit"], ["buy3", "buy_probe"], ["buy4", "buy_power"]]:
			if ev.is_action_pressed(pair[0]) and sim.relay_open:
				pending.append(pair[1])


func _gather_input(dt: float) -> Dictionary:
	var mv := Vector2(Input.get_axis("mv_left", "mv_right"), Input.get_axis("mv_up", "mv_down"))
	if hud.stick_id >= 0:
		mv = hud.stick_vec
	view.cam_yaw += Input.get_axis("cam_left", "cam_right") * 1.9 * dt
	view.cam_yaw -= hud.cam_delta * 0.006
	hud.cam_delta = 0.0
	var yaw: float = view.cam_yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move := right * mv.x + fwd * (-mv.y)
	if move.length() > 1.0:
		move = move.normalized()
	var acts: Array = pending.duplicate()
	pending.clear()
	acts.append_array(hud.touch_actions)
	hud.touch_actions.clear()
	return {
		"move": move,
		"run": Input.is_action_pressed("run") or hud.touch_run,
		"drill": Input.is_action_pressed("use") or hud.touch_drill,
		"actions": acts,
	}


## One frame of the live game with a given input. The film director calls this directly.
func tick(dt: float, inp: Dictionary) -> void:
	# Keep one-shot actions (key presses) until a sim step actually runs. On a fast display a frame can pass without one.
	if held_actions.size() > 0:
		var merged: Array = held_actions.duplicate()
		merged.append_array(inp.get("actions", []))
		inp["actions"] = merged
		held_actions = []
	acc += dt
	var n := 0
	var first := true
	while acc >= STEP and n < 6:
		var use_inp: Dictionary = inp
		if not first:
			use_inp = inp.duplicate()
			use_inp["actions"] = []
		sim.step(STEP, use_inp)
		first = false
		acc -= STEP
		n += 1
	if n >= 6:
		acc = 0.0
	if n == 0:
		held_actions = inp.get("actions", []).duplicate()
	for e in sim.events:
		view.handle(e)
		audio.handle(e)
		hud.handle(e)
		var t := String(e["t"])
		if t == "win":
			end_t = 0.8
		elif t == "lose":
			end_t = 2.4
	sim.events.clear()
	view.update(dt)
	audio.update(dt, true)
	hud.update_state(dt)
	if end_t > 0.0 and not film_active:
		end_t -= dt
		if end_t <= 0.0:
			set_state("end")


func _process(dt: float) -> void:
	if film_active:
		return
	dt = minf(dt, 0.1)
	if smoke_left > 0.0:
		var bot = load("res://tests/bot.gd")
		var inp: Dictionary = bot.think(sim, bot_mem)
		var sdt := 1.0 / 30.0
		tick(sdt, inp)
		smoke_left -= sdt
		if sim.finished or smoke_left <= 0.0:
			print("SMOKE done t=%.1f result=%s body=%.0f res=%.0f data=%d cores=%d" % [sim.t, sim.result, sim.body, sim.res, sim.data, int(sim.stats["cores"])])
			get_tree().quit()
		return
	match state:
		"title":
			view.update(dt)
			audio.update(dt, false)
			hud.update_state(dt)
		"play":
			tick(dt, _gather_input(dt))
		"end":
			view.update(dt)
			audio.update(dt, false)
			hud.update_state(dt)
		_:
			audio.update(dt, false)
			hud.update_state(dt)
