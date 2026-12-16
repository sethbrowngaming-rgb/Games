extends Node3D
## Owns the state machine: title -> safe booth -> run -> result. Gathers input from
## keyboard/mouse, gamepad or touch into one dictionary and steps the Sim with it.

var state := "title"
var profile := Profile.new()
var sim: Sim
var view: WorldView
var booth_view: BoothView
var cam: Camera3D
var rig: Rig
var torch: SpotLight3D
var audio: AudioRig
var hud: Hud
var touch: TouchControls
var menus: Menus
var post: ColorRect
var post_mat: ShaderMaterial
var yaw := 0.0
var pitch := 0.0
var look_delta := Vector2.ZERO
var wheel := 0.0
var edge := {}
var crouch_toggle := false
var hurt := 0.0
var shake := 0.0
var blackout := 1.0
var end_t := -1.0
var clock := 0.0
var film: Node = null
var film_input: Callable = Callable()

const SENS := 0.0023

func _ready() -> void:
	_input_map()
	cam = Camera3D.new()
	cam.fov = 72
	cam.near = 0.05
	cam.far = 400
	add_child(cam)
	rig = Rig.new()
	cam.add_child(rig)
	torch = SpotLight3D.new()
	torch.spot_range = 14.0
	torch.spot_angle = 30.0
	torch.light_energy = 2.2
	torch.light_color = Color(1.0, 0.92, 0.72)
	torch.position = Vector3(-0.15, -0.15, 0)
	torch.visible = false
	cam.add_child(torch)
	audio = AudioRig.new()
	add_child(audio)
	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	add_child(post_layer)
	post = ColorRect.new()
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/crt.gdshader")
	post.material = post_mat
	post_layer.add_child(post)
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ui := CanvasLayer.new()
	ui.layer = 2
	add_child(ui)
	hud = Hud.new()
	ui.add_child(hud)
	touch = TouchControls.new()
	touch.visible = false
	ui.add_child(touch)
	menus = Menus.new()
	ui.add_child(menus)
	menus.profile = profile
	menus.start_sector.connect(start_run)
	menus.resume.connect(_resume)
	menus.abandon.connect(_abandon)
	menus.goto_booth.connect(open_booth)
	menus.goto_title.connect(open_title)
	menus.play_reel.connect(func(id: int) -> void: audio.play_log(id))
	var args := OS.get_cmdline_user_args()
	if args.has("--touch") or OS.has_feature("mobile"):
		_enable_touch()
	if args.has("--film"):
		profile.path = "user://echoes_film.json"
		film = load("res://scripts/film.gd").new()
		film.game = self
		add_child(film)
		return
	profile.load_file()
	open_title()

func _input_map() -> void:
	var keys := {"fwd": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"tune_down": [KEY_Z], "tune_up": [KEY_C], "gain": [], "detune": [KEY_SPACE], "use": [KEY_E], "decoy": [KEY_G],
		"flare": [KEY_Q], "flashlight": [KEY_F], "sprint": [KEY_SHIFT], "crouch": [KEY_CTRL],
		"sw1": [KEY_1], "sw2": [KEY_2], "sw3": [KEY_3], "sw4": [KEY_4], "pause": [KEY_ESCAPE]}
	var pad := {"tune_down": JOY_BUTTON_LEFT_SHOULDER, "tune_up": JOY_BUTTON_RIGHT_SHOULDER, "detune": JOY_BUTTON_B, "use": JOY_BUTTON_A,
		"decoy": JOY_BUTTON_X, "flare": JOY_BUTTON_Y, "flashlight": JOY_BUTTON_BACK, "sprint": JOY_BUTTON_LEFT_STICK, "crouch": JOY_BUTTON_RIGHT_STICK,
		"sw1": JOY_BUTTON_DPAD_UP, "sw2": JOY_BUTTON_DPAD_RIGHT, "sw3": JOY_BUTTON_DPAD_DOWN, "sw4": JOY_BUTTON_DPAD_LEFT, "pause": JOY_BUTTON_START}
	var axes := {"fwd": [JOY_AXIS_LEFT_Y, -1.0], "back": [JOY_AXIS_LEFT_Y, 1.0], "left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "gain": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.25)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if pad.has(a):
			var b := InputEventJoypadButton.new()
			b.button_index = pad[a]
			InputMap.action_add_event(a, b)
		if axes.has(a):
			var m := InputEventJoypadMotion.new()
			m.axis = axes[a][0]
			m.axis_value = axes[a][1]
			InputMap.action_add_event(a, m)
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("gain", rmb)

func _enable_touch() -> void:
	touch.visible = state == "play"
	hud.touch = true
	rig.base = Vector3(0.03, -0.2, -0.5)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not hud.touch:
		_enable_touch()
	if state != "play" or film:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * SENS
		pitch = clampf(pitch - event.relative.y * SENS, -1.2, 1.2)
		look_delta += event.relative * 0.0006
	elif event is InputEventMouseButton and event.pressed:
		var step_ := 1.0 if event.shift_pressed else 0.1
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			wheel += step_
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			wheel -= step_
		elif event.button_index == MOUSE_BUTTON_LEFT and not hud.touch:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _clear_world() -> void:
	if booth_view:
		booth_view.queue_free()
		booth_view = null
	if view:
		view.queue_free()
		view = null

func _build_world(sector: int, loadout: Dictionary, seed_value: int) -> void:
	_clear_world()
	sim = Sim.new()
	sim.start(sector, loadout, seed_value)
	view = WorldView.new()
	add_child(view)
	view.build(sim)
	yaw = sim.yaw
	pitch = -0.04

func open_title() -> void:
	state = "title"
	_build_world(3, {}, 3)
	rig.visible = false
	torch.visible = false
	touch.visible = false
	hud.sim = null
	hud.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus.title()

func open_booth() -> void:
	state = "booth"
	_clear_world()
	sim = null
	booth_view = BoothView.new()
	add_child(booth_view)
	rig.visible = false
	torch.visible = false
	touch.visible = false
	hud.sim = null
	hud.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus.notice = ""
	menus.tab = "sectors"
	menus.booth()

func start_run(sector: int, seed_value: int = -1) -> void:
	audio.stop_log()
	menus.clear()
	_build_world(sector, profile.loadout(), seed_value if seed_value >= 0 else randi())
	state = "play"
	end_t = -1.0
	blackout = 1.0
	hurt = 0.0
	crouch_toggle = false
	wheel = 0.0
	edge.clear()
	touch.release_all()
	touch.visible = hud.touch
	rig.visible = true
	torch.visible = false
	hud.clear()
	hud.sim = sim
	hud.say(String(sim.lvl.name) + ("  -  restore the transmitter, then get back" if sector < 3 else "  -  hold all three carriers"), 5.0)
	if not hud.touch and not film:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _resume() -> void:
	menus.clear()
	state = "play"
	touch.visible = hud.touch
	if not hud.touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _pause() -> void:
	state = "pause"
	touch.release_all()
	touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus.pause()

func _abandon() -> void:
	sim.outcome = "dead"
	_finish()

func _finish() -> void:
	var gained := profile.finish_run(sim)
	profile.save()
	state = "result"
	touch.release_all()
	touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus.result(sim, gained)

func _gather(delta: float) -> Dictionary:
	if film_input.is_valid():
		return film_input.call(delta)
	var inp := {}
	var mv := Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "fwd"))
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.18:
		yaw -= stick.x * 2.6 * delta
		pitch = clampf(pitch - stick.y * 1.9 * delta, -1.2, 1.2)
	inp.dial_axis = Input.get_axis("tune_down", "tune_up")
	inp.dial_delta = wheel
	wheel = 0.0
	inp.gain = Input.is_action_pressed("gain")
	inp.sprint = Input.is_action_pressed("sprint")
	inp.crouch = Input.is_action_pressed("crouch")
	inp.use_held = Input.is_action_pressed("use")
	for a in ["use", "detune", "decoy", "flare", "flashlight"]:
		if edge.get(a, false):
			inp[a] = true
	for i in range(1, 5):
		if edge.get("sw%d" % i, false):
			inp.switch = i
	edge.clear()
	if hud.touch:
		mv += Vector2(touch.move.x, -touch.move.y)
		yaw -= touch.look.x * 0.005
		pitch = clampf(pitch - touch.look.y * 0.004, -1.2, 1.2)
		touch.look = Vector2.ZERO
		inp.dial_delta += touch.dial_delta
		touch.dial_delta = 0.0
		var p := touch.pressed
		for a in ["use", "detune", "decoy", "flare", "flashlight"]:
			if p.has(a):
				inp[a] = true
		for i in range(1, 5):
			if p.has("sw%d" % i):
				inp.switch = i
		if p.has("crouch"):
			crouch_toggle = not crouch_toggle
		touch.pressed = {}
		inp.use_held = inp.use_held or touch.held.has("use")
		inp.gain = inp.gain or touch.held.has("gain")
		inp.sprint = inp.sprint or touch.held.has("sprint")
		inp.crouch = inp.crouch or crouch_toggle
	inp.move = mv
	inp.yaw = yaw
	return inp

func _physics_process(delta: float) -> void:
	if state != "play" or sim == null:
		return
	if not film:
		for a in ["use", "detune", "decoy", "flare", "flashlight", "sw1", "sw2", "sw3", "sw4"]:
			if Input.is_action_just_pressed(a):
				edge[a] = true
		if Input.is_action_just_pressed("pause") or touch.pressed.has("pause"):
			touch.pressed.erase("pause")
			_pause()
			return
	sim.step(delta, _gather(delta))
	for e in sim.events:
		_on_event(e)
	sim.events.clear()
	if sim.outcome != "":
		if end_t < 0.0:
			end_t = 0.0
		end_t += delta
		if end_t > (3.0 if sim.outcome == "won" else 1.8) and not film:
			_finish()

func _rumble(strength: float, secs: float) -> void:
	if hud.touch:
		Input.vibrate_handheld(int(secs * 1000))
	for id in Input.get_connected_joypads():
		Input.start_joy_vibration(id, strength * 0.6, strength, secs)

func _near(p: Vector2, reach: float) -> float:
	return clampf(1.0 - sim.pos.distance_to(p) / reach, 0.0, 1.0)

func _on_event(e: Dictionary) -> void:
	match e.type:
		"step":
			audio.play("splash" if e.water else "step", 0.12 if e.crouch else (0.6 if e.sprint else 0.38), randf_range(0.85, 1.15))
		"hit":
			hurt = 1.0
			shake = 0.5
			audio.play("hit")
			_rumble(1.0, 0.45)
			match e.cause:
				"shock": hud.say("The water is live.", 2.5)
				"dead_air": hud.say("Get out of the fog.", 2.5)
		"lunge":
			audio.play("screech", 0.9)
			shake = 0.25
			hud.say("It heard you. De-tune!" , 2.5)
			_rumble(0.8, 0.3)
		"lost":
			hud.say("It lost the signal.", 2.0)
		"detune", "retune", "click":
			audio.play("click", 0.7)
		"pickup":
			audio.play("pickup", 0.7)
			match e.kind:
				"log":
					var id: int = int(e.id)
					var secs := audio.play_log(id)
					hud.subtitle("REEL %02d" % id, Rules.LOGS[id], secs)
				"keycard": hud.say("Keycard. Find the magnetic door.")
				"tape": hud.say("Broadcast tape. Worth 2 vacuum tubes if you get it home.")
				"battery": hud.say("Battery +%d%%" % int(Rules.BATTERY_PICKUP), 2.0)
		"door":
			audio.play("door")
			hud.say("Magnetic lock released.")
		"switch":
			audio.play("click" if e.ok else "bad", 0.9)
			if not e.ok:
				hud.say("Wrong order. That was loud.")
		"fuse_reset":
			audio.play("bad", 0.6)
			hud.say("Too slow. The fuses reset.")
		"fuse_done":
			audio.play("power")
			hud.say("Power rerouted to the transmitter.")
		"transmitter":
			audio.play("power")
			hud.say("Sub-station restored. Get back to the elevator.", 5.0)
		"carrier":
			audio.play("power", 0.8, 1.0 + 0.15 * e.n)
			if e.n < 3:
				hud.say("Carrier %d locked. Retune." % e.n)
		"won":
			hud.say("Beacon transmitting.", 4.0)
		"breaker":
			audio.play("zap")
			hud.say("Breaker overloaded.")
			shake = 0.3
		"zap":
			audio.play("zap", 0.7 * _near(e.pos, 20.0))
		"decoy":
			audio.play("ring", 0.25, 0.6)
		"emp":
			audio.play("emp")
			shake = 0.35
			_rumble(0.6, 0.5)
		"ring":
			audio.play("ring", 0.75 * _near(e.pos, 34.0))
		"mimic":
			for i in 3:
				get_tree().create_timer(i * 0.55).timeout.connect(func() -> void: audio.play("splash", 0.4, 0.68))
		"exposed":
			audio.play("exposed")
			hud.say("That was never a phone call.")
		"sprung":
			audio.play("screech", 1.0, 0.75)
			hud.say("It was waiting for you.")
		"pack":
			hud.say("Battery pack swapped in.")
		"battery_dead":
			hud.say("The rig is dead. Find a battery, or get out.", 5.0)
		"surge_warning":
			hud.say("DEAD AIR IN 30 SECONDS", 4.0)
		"surge":
			hud.say("DEAD AIR. Run for the elevator.", 5.0)
			shake = 0.5

func _process(delta: float) -> void:
	clock += delta
	hurt = maxf(0.0, hurt - delta * 1.3)
	shake = maxf(0.0, shake - delta * 1.4)
	hud.update(delta)
	if touch.visible and sim:
		touch.dial_value = sim.dial
		touch.switches_visible = not sim.fusebox.is_empty() and not sim.fusebox.done and sim.prompt.begins_with("FUSE")
		touch.queue_redraw()
	if view and sim:
		view.update(delta, cam.global_position)
		if view.thunder_pending:
			view.thunder_pending = false
			audio.play("thunder", 0.7, randf_range(0.8, 1.1))
	var playing := state == "play" or state == "pause" or state == "result"
	audio.update(delta, sim, playing)
	blackout = move_toward(blackout, 1.0 if end_t > 0.6 and state == "play" else 0.0, delta * 0.9)
	if film and film.owns_camera():
		pass
	elif playing:
		var eye := 1.18 if sim.crouching else 1.66
		var bob := sin(clock * (10.0 if sim.sprinting else 7.0)) * 0.035 * clampf(sim.moving / 3.5, 0.0, 1.3)
		var jolt := Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.12
		cam.position = Vector3(sim.pos.x, lerpf(cam.position.y, eye + bob, 1.0 - exp(-12.0 * delta)), sim.pos.y) + jolt
		cam.rotation = Vector3(pitch, yaw, 0)
		torch.visible = sim.flashlight
		rig.update(delta, sim, look_delta)
		look_delta = look_delta.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * delta))
	elif state == "title":
		var a := clock * 0.06 + 0.6
		var c := Vector3(31.5, 0, 27.0)
		cam.position = c + Vector3(cos(a) * 29.0, 7.5, sin(a) * 29.0)
		cam.look_at(c + Vector3(0, 12.0, 0))
		cam.rotate_object_local(Vector3.UP, 0.33)
	elif state == "booth":
		cam.position = Vector3(-1.0 + sin(clock * 0.15) * 0.2, 1.7, 2.3)
		cam.rotation = Vector3(-0.05, -0.12 + sin(clock * 0.11) * 0.05, 0)
	var st := 0.045
	var tear := 0.0
	var dt_ := 0.6
	if playing and sim:
		st = 0.035 + sim.danger * 0.16 + (0.04 if sim.gain else 0.0) + hurt * 0.15
		tear = sim.danger * 0.5 + hurt * 0.6 + (0.5 if sim.in_fog else 0.0)
		dt_ = (sim.dial - 88.0) / 20.0
	post_mat.set_shader_parameter("static_amt", st)
	post_mat.set_shader_parameter("tear", tear)
	post_mat.set_shader_parameter("dial_t", dt_)
	post_mat.set_shader_parameter("hurt", hurt)
	post_mat.set_shader_parameter("blackout", blackout)
