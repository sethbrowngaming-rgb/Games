extends Node
## Glue: turns taps into sim actions, sim events into sound and motion.
## Command line (after --): --shot=<png> --night=N --film --cut=... --seed=N --autoplay

const Rules = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const Bot = preload("res://scripts/bot.gd")
const WorldView = preload("res://scripts/world_view.gd")
const Hud = preload("res://scripts/hud.gd")
const Audio = preload("res://scripts/audio.gd")
const SAVE := "user://dead_air_save.json"

var sim
var view: Node3D
var hud: CanvasLayer
var audio: Node
var post: ShaderMaterial
var args := {}
var paused := false
var hover := {}
var mouse := Vector2.ZERO
var press_pick := {}
var press_at := Vector2.ZERO
var dragging := false
var breath := 0.0
var film: Node = null
var bot = null
var last_clip := ""
var last_clear := true
var night_start := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	sim = Sim.new(int(args.get("seed", str(randi() % 100000 + 1))))
	view = WorldView.new()
	add_child(view)
	view.setup(sim)
	view.set_storm(1)
	var pl := CanvasLayer.new()
	pl.layer = 5
	add_child(pl)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/post.gdshader")
	r.material = post
	pl.add_child(r)
	hud = Hud.new()
	add_child(hud)
	hud.setup(sim)
	hud.act.connect(_menu)
	audio = Audio.new()
	add_child(audio)
	audio.setup(sim)
	hud.has_save = FileAccess.file_exists(SAVE)
	if args.has("film"):
		film = load("res://scripts/film.gd").new()
		film.main = self
		add_child(film)
		return
	if args.has("autoplay"):
		bot = Bot.new(sim, args.autoplay if args.autoplay != "1" else "careful")
		begin(1)
		return
	hud.title()

# ------------------------------------------------------------------ flow

func new_sim() -> void:
	var s = Sim.new(int(args.get("seed", str(randi() % 100000 + 1))))
	_use(s)

func _use(s) -> void:
	sim = s
	view.sim = s
	hud.sim = s
	audio.sim = s
	for k in view.paper_ctl:
		view.paper_ctl[k].sim = s
	if bot:
		bot.sim = s

func begin(n: int) -> void:
	hud.close()
	night_start = JSON.parse_string(JSON.stringify(sim.save_data()))
	sim.start_night(n)
	view.set_storm(n)
	view.refresh_papers()
	view.go("desk", 2.2)
	hud.note("Night %d.  Midnight to six." % n, 5.0)
	paused = false

func _menu(what: String) -> void:
	audio.sfx("button", 0.7)
	if what.begins_with("buy_"):
		if sim.buy(what.substr(4)):
			hud.dawn()
		return
	match what:
		"new":
			new_sim()
			begin(1)
		"continue":
			new_sim()
			sim.load_data(JSON.parse_string(FileAccess.get_file_as_string(SAVE)))
			begin(2)
		"help":
			hud.help()
		"help_close":
			if sim.phase == "night":
				hud.pause()
			else:
				hud.title()
		"quit":
			get_tree().quit()
		"pause":
			paused = true
			audio.voice.stream_paused = true
			hud.pause()
		"resume":
			paused = false
			audio.voice.stream_paused = false
			hud.close()
		"subs":
			hud.subtitles = not hud.subtitles
			hud.sub_box.visible = hud.subtitles and sim.speaking()
			hud.pause()
		"vol":
			hud.volume = 0.25 if hud.volume >= 0.99 else hud.volume + 0.25
			AudioServer.set_bus_volume_db(0, linear_to_db(hud.volume))
			hud.pause()
		"menu":
			paused = false
			audio.voice.stream_paused = false
			audio.hush()
			hud.hush()
			new_sim()
			view.refresh_papers()
			view.go("title", 2.0)
			hud.has_save = FileAccess.file_exists(SAVE)
			hud.title()
		"retry":
			var d := night_start
			var n: int = sim.night
			new_sim()
			if n > 1:
				sim.load_data(d)
			begin(n)
		"next":
			hud.close()
			if sim.night < Rules.NIGHTS:
				_save()
				begin_next()
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
				sim.next_night()
				hud.over()
		"left", "right":
			view.go(what)
			audio.sfx("paper", 0.3)
		"back":
			view.go("desk")

func begin_next() -> void:
	audio.hush()
	hud.hush()
	begin(sim.night + 1)

func _save() -> void:
	if film or bot:
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(sim.save_data()))

# ------------------------------------------------------------------ input

func _unhandled_input(e: InputEvent) -> void:
	if film or hud.screen != null:
		return
	if e is InputEventMouseMotion:
		pointer_move(e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			pointer_press(e.position)
		else:
			pointer_release(e.position)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		sim.tune(sim.freq + (0.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.2))
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		view.go("desk")
	elif e is InputEventKey and e.pressed and not e.echo and sim.phase == "night":
		match e.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4: sim.answer(e.keycode - KEY_1)
			KEY_A, KEY_LEFT: view.go("left" if view.view in ["desk", "board"] else "desk")
			KEY_D, KEY_RIGHT: view.go("right" if view.view in ["desk", "board"] else "desk")
			KEY_S, KEY_DOWN: view.go("desk")
			KEY_M: view.go("map" if view.view != "map" else "desk")
			KEY_L: view.go("ledger" if view.view != "ledger" else "desk")
			KEY_SPACE: do("lever")
			KEY_Q: do("again")
			KEY_E: do("see")
			KEY_R: do("rec")
			KEY_T: do("play")
			KEY_F: do("dish")
			KEY_ESCAPE: _menu("pause")

func pointer_move(p: Vector2) -> void:
	if press_pick.get("name", "") == "dial" and dragging:
		sim.tune(sim.freq + (p.x - mouse.x) * 0.03)
	mouse = p
	hover = view.pick_at(p)
	if dragging and view.drag_line >= 0:
		view.drag_to(p)
	elif press_pick.has("name") and String(press_pick.name).begins_with("line") and p.distance_to(press_at) > 18.0:
		var i := int(String(press_pick.name).substr(4))
		if sim.lines[i] != null and sim.lines[i].state in ["ring", "open"]:
			sim.answer(i)
			dragging = true
			view.drag_line = i
			view.drag_to(p)
			audio.sfx("plug_out", 0.6)

func pointer_press(p: Vector2) -> void:
	mouse = p
	press_at = p
	press_pick = view.pick_at(p)
	if press_pick.get("name", "") == "dial":
		dragging = true

func pointer_release(p: Vector2) -> void:
	var was := dragging
	dragging = false
	mouse = p
	if view.drag_line >= 0:
		var i: int = view.drag_line
		view.drag_line = -1
		# closest jack to where the plug was let go
		var best := -1
		var bd := 1.15
		for j in 5:
			var d := Vector2(view.drag_at.x - view.JACK_X[j], view.drag_at.y - view.JACK_Y).length()
			if d < bd:
				bd = d
				best = j
		if best >= 0:
			sim.patch(i, best)
		press_pick = {}
		return
	if not press_pick.is_empty() and p.distance_to(press_at) < 40.0 and not (was and p.distance_to(press_at) > 10.0):
		do(press_pick.name)
	press_pick = {}

## Everything on the desk that reacts to a tap.
func do(n: String) -> void:
	if sim.phase != "night":
		return
	view.press(n)
	if n.begins_with("line"):
		sim.answer(int(n.substr(4)))
	elif n.begins_with("jack"):
		var j := int(n.substr(4))
		if sim.frozen[j] > 0.0:
			sim.chip(j)
		elif sim.active >= 0:
			sim.patch(sim.active, j)
	elif n.begins_with("br_"):
		sim.flip(n.substr(3))
	else:
		match n:
			"lever": sim.cut()
			"again": sim.say_again()
			"see": sim.ask_see()
			"dish": sim.toggle_dish()
			"heater": sim.toggle_heater()
			"rec": sim.record()
			"play": sim.play_slow()
			"flare": sim.use_flare()
			"ledger", "map", "scope", "tape":
				view.go(n if view.view != n else "desk")
				audio.sfx("paper", 0.6)
			"radar":
				view.go("scope" if view.view != "scope" else "desk")
			"compass":
				view.go("board" if view.view == "desk" else "desk")

# ------------------------------------------------------------------ frame

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	if film:
		film.step(dt)
	if bot and not paused:
		bot.tick(dt)
		if sim.phase == "dawn":
			bot.shop()
			_menu("next")
		if sim.phase in ["over", "end"]:
			print("AUTOPLAY ", bot.style, " ", sim.phase, " ", sim.ending, " ", sim.totals, " views ok")
			get_tree().quit()
			return
	if not paused:
		sim.tick(dt)
	_events()
	if not film and hud.screen == null:
		var vs := get_viewport().get_visible_rect().size
		view.sway = view.sway.lerp((mouse / vs - Vector2(0.5, 0.5)) * 1.2, 1.0 - exp(-dt * 3.0))
	view.update(dt)
	audio.update(dt)
	hud.update(dt, view.view, hover if not dragging else {}, mouse)
	breath = fmod(breath + dt / 3.4, 1.0)
	post.set_shader_parameter("time_s", fmod(view.time, 100.0))
	var night: bool = sim.phase == "night"
	post.set_shader_parameter("frost", clampf((6.0 - sim.temp) / 26.0 + sim.cold / 110.0, 0.0, 1.2) if night or sim.ending == "frozen" else 0.0)
	post.set_shader_parameter("breath", (maxf(0.0, sin(breath * TAU)) * clampf((9.0 - sim.temp) / 10.0, 0.0, 1.0)) if night else 0.0)
	post.set_shader_parameter("dread", clampf((sim.presence - 35.0) / 65.0, 0.0, 1.0) if night else 0.0)
	if hud.sub_box.visible and last_clip != "" and not last_clip.begins_with("bev") and (sim.line_static() < 0.3) != last_clear:
		_subtitle(last_clip)

## With the dish off, words fall out of the subtitles just as they drown in the static.
func _subtitle(clip: String) -> void:
	last_clip = clip
	last_clear = sim.line_static() < 0.3
	var text: String = sim.world.clip_text(clip)
	if clip.ends_with("_tape"):
		var id := clip.trim_suffix("_tape")
		hud.say("TAPE, HALF SPEED", "[color=#9fc4ff][i](whispering underneath)[/i]  %s[/color]" % sim.world.by_id[id].secret)
		return
	if clip.begins_with("bev"):
		hud.say("BEV, DISPATCH", text)
		return
	if clip.begins_with("log"):
		hud.say("%.1f" % sim.freq, text)
		return
	if not last_clear and sim.phase == "night":
		var words := text.split(" ")
		var keep: float = 1.0 - sim.line_static() * 0.75
		var kept: PackedStringArray = []
		var gap := "[color=#777788]. . .[/color]"
		for i in words.size():
			if (hash(clip + str(i) + words[i]) / 7 % 100) / 100.0 <= keep:
				kept.append(words[i])
			elif kept.is_empty() or kept[-1] != gap:
				kept.append(gap)
		text = " ".join(kept)
	var who := "TAPE, HALF SPEED" if sim.speech.rate < 0.9 else "LINE %d" % (sim.speech.line + 1)
	hud.say(who, text)

func _events() -> void:
	for e in sim.events:
		match e.name:
			"ring": audio.sfx("ring", 0.55, 1.0 + 0.04 * e.line)
			"answer": audio.sfx("button", 0.7)
			"speak":
				audio.say(e.clip, e.rate)
				_subtitle(e.clip)
			"hush":
				audio.hush()
				hud.hush()
			"speech_end": hud.hush()
			"mic": audio.sfx("button", 0.6, 1.2)
			"seat":
				if e.time > 0.8:
					hud.note("Your hands won't stop shaking.", 2.0)
			"patched":
				audio.sfx("plug_in", 0.9)
				view.bump(0.12)
			"saved": view.refresh_papers()
			"misroute":
				audio.sfx("dread", 0.4)
				hud.note("Wrong tower. Nobody there can reach them.", 4.0)
				view.refresh_papers()
			"let_in":
				audio.sfx("dread", 0.95)
				audio.sfx("rattle", 0.5)
				view.flicker = 1.6
				view.bump(0.5)
			"lever":
				view.press("lever")
				audio.sfx("lever", 0.9)
				view.bump(0.18)
			"cut_real":
				hud.note("That one was breathing.", 4.0)
				view.refresh_papers()
			"cut_clean":
				view.flicker = 0.4
				view.refresh_papers()
			"gave_up":
				hud.note("A line went quiet.", 3.5)
				view.refresh_papers()
			"slipped":
				hud.note("It got tired of waiting. It knows where you are.", 4.0)
				view.flicker = 0.8
			"switch": audio.sfx("switch", 0.8)
			"button": audio.sfx("button", 0.6)
			"tape_rec": audio.sfx("switch", 0.7)
			"tape_ready": audio.sfx("button", 0.8)
			"tape_play": audio.sfx("switch", 0.7, 0.8)
			"breaker":
				audio.sfx("breaker", 0.9)
				if e.on and e.which == "main":
					audio.sfx("power_up", 0.6)
				if not e.on and e.which == "main":
					audio.sfx("power_down", 0.7)
			"fuse": hud.note("Fuse replaced. %d left." % sim.fuses, 3.0)
			"bodge": hud.note("No fuses. Keep hitting it." if e.n < Rules.BODGE_TAPS else "It holds. Something heard you.", 3.0)
			"crawler": hud.note("Something is in the breaker panel.", 3.5)
			"short":
				audio.sfx("short", 0.9)
				view.bump(0.3)
				hud.note("The heater shorted. It needs a fuse.", 4.0)
			"surge":
				audio.sfx("power_down", 0.9)
				view.bump(0.4)
				hud.note("Blackout. The main breaker is on the left wall.", 4.5)
			"out_of_fuel":
				audio.sfx("power_down", 0.9)
				hud.note("The generator is dry.", 5.0)
			"knock":
				audio.sfx("knock", 0.9)
				view.bump(0.25)
				view.flicker = 0.5
			"freeze":
				audio.sfx("ice", 0.8)
				hud.note("Ice in the %s jack. Tap it to chip it out." % String(sim.world.data.towers[e.jack]).capitalize(), 4.0)
			"jack_frozen": audio.sfx("chip", 0.6)
			"chip": audio.sfx("chip", 0.8, randf_range(0.9, 1.15))
			"thaw": audio.sfx("ice", 0.4, 1.3)
			"flare":
				audio.sfx("flare", 0.9)
				view.bump(0.2)
			"log": hud.note("Hidden frequency found.", 4.0)
			"buy": audio.sfx("cash", 0.7)
			"dawn":
				audio.sfx("dawn", 0.6)
				hud.hush()
				view.go("title", 0.8)
				if not film and not bot:
					hud.dawn()
			"over":
				audio.sfx("dread", 1.0)
				hud.hush()
				if e.why == "taken":
					view.go("right", 3.0)
					audio.sfx("knock", 1.0)
				if not film:
					hud.over()
	sim.events.clear()
	if sim.presence > 60.0 and sim.phase == "night":
		view.rattle(0.8 if fmod(view.time, 5.0) < 0.5 else 0.0)
	else:
		view.rattle(0.0)
