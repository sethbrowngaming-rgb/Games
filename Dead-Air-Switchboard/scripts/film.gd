extends Node
## Film director. Drives the real game through the same pointer functions a player uses, and records
## stills, the walkthrough or the trailer. Situations are staged (calls placed on cue, meters set).
## --portrait re-frames the trailer for phones (record it with tools/film_portrait.cfg).
##   --film --cut=stills|walk|trailer --shots=<dir> [--timeline=<json>] [--only=a,b]

const W := 1920.0
## Upright cameras: position, target, vertical field of view.
const TALL := {
	"desk": [Vector3(0, 8.6, 14.6), Vector3(0, 4.2, -1.0), 62.0],
	"board": [Vector3(0, 6.2, 11.0), Vector3(0, 3.7, -2.6), 60.0],
	"scope": [Vector3(-7.6, 5.4, 6.6), Vector3(-8.1, 4.5, -2.6), 56.0],
	"tape": [Vector3(8.1, 5.2, 7.8), Vector3(8.5, 3.0, -2.6), 54.0],
	"map": [Vector3(6.9, 11.2, 4.6), Vector3(6.9, 0.0, 2.3), 54.0],
	"left": [Vector3(-3.5, 6.4, 5.5), Vector3(-14.0, 4.8, 1.2), 62.0],
	"right": [Vector3(0.6, 6.8, 8.6), Vector3(15.0, 4.6, 3.6), 66.0],
	"window": [Vector3(0.2, 8.6, 2.2), Vector3(-1.3, 9.3, -7.0), 56.0],
	"title": [Vector3(4.0, 9.2, 17.5), Vector3(-0.6, 5.0, -3.0), 64.0],
}
var main
var cut := "stills"
var out := ""
var plan: Array = []
var i := -1
var bt := 0.0
var t := 0.0
var done := 0
var log_beats: Array = []
var narr := {}
var from := Vector2(1200, 700)
var to = null
var mv := 0.0
var mv_len := 1.0
var release_at := -1.0
var drag_to_jack := -1
var card: Label
var card_sub: Label
var band: TextureRect
var card_a := 0.0
var card_want := 0.0
var fade := 1.0
var fade_want := 0.0
var fade_speed := 2.0
var holding_temp = null
var holding_presence = null
var spoil := {}

func _ready() -> void:
	cut = main.args.get("cut", "stills")
	out = main.args.get("shots", "user://shots")
	seed(4)
	main.hud.film = cut != "walk"
	if main.args.has("timeline"):
		narr = JSON.parse_string(FileAccess.get_file_as_string(main.args.timeline))
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(0.01, 0.01, 0.03, 0.92), Color(0.01, 0.01, 0.03, 0.0)])
	g.gradient.offsets = PackedFloat32Array([0.35, 1.0])
	g.fill_to = Vector2(0, 1)
	band = TextureRect.new()
	band.texture = g
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.anchor_right = 1.0
	band.anchor_bottom = 0.27
	band.modulate.a = 0.0
	cl.add_child(band)
	card = _mk(cl, 92, 0.035)
	card_sub = _mk(cl, 40, 0.16)
	if main.args.has("portrait"):
		_upright()
	plan = {"walk": _walk, "trailer": _trailer, "stills": _stills}[cut].call()
	if main.args.has("part"):
		var at := 0
		while plan[at].id != "drift":
			at += 1
		plan = plan.slice(0, at) if main.args.part == "1" else plan.slice(at)
	if main.args.has("only"):
		var keep: PackedStringArray = main.args.only.split(",")
		plan = plan.filter(func(b): return keep.has(b.id))
	print("FILM ", cut, " beats ", plan.size())

func _upright() -> void:
	main.view.tall = TALL
	# keep words out of the strips that phone apps cover with their own buttons
	band.anchor_bottom = 0.36
	for l in [card, card_sub]:
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.anchor_top = 0.105
	card.anchor_bottom = 0.105
	card.add_theme_constant_override("line_spacing", -14)
	card_sub.anchor_top = 0.17
	card_sub.anchor_bottom = 0.17
	var h: CanvasLayer = main.hud
	h.toast.visible = false
	h.sub_box.offset_left = -440
	h.sub_box.offset_right = 440
	h.sub_box.anchor_top = 0.8
	h.sub_box.anchor_bottom = 0.8
	for k in ["normal", "bold", "italics"]:
		h.sub_label.add_theme_font_size_override(k + "_font_size", 40)

func _mk(p: Node, sz: int, y: float) -> Label:
	var l := Label.new()
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", main.hud.bold)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color("fff0d0"))
	l.add_theme_constant_override("outline_size", int(sz / 4.0))
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.03, 0.95))
	l.modulate.a = 0.0
	p.add_child(l)
	return l

# ------------------------------------------------------------------ engine

func step(dt: float) -> void:
	t += dt
	if i < 0 or bt >= _len(plan[i]):
		i += 1
		if i >= plan.size():
			_finish()
			i = plan.size() - 1
			bt = -999.0
			return
		bt = 0.0
		done = 0
		log_beats.append({"id": plan[i].id, "t0": t})
		print("BEAT %s %.2f" % [plan[i].id, t])
	else:
		bt += dt
	var acts: Array = plan[i].acts
	while done < acts.size() and bt >= acts[done][0]:
		(acts[done][1] as Callable).call()
		done += 1
	_pointer(dt)
	if holding_temp != null:
		main.sim.temp = holding_temp
	if holding_presence != null:
		main.sim.presence = holding_presence
	card_a = move_toward(card_a, card_want, dt * 3.0)
	card.modulate.a = card_a
	band.modulate.a = card_a if cut == "trailer" and band.visible else 0.0
	card_sub.modulate.a = card_a
	fade = move_toward(fade, fade_want, dt * fade_speed)
	main.post.set_shader_parameter("fade", fade)
	if plan[i].has("shot") and not plan[i].get("taken", false) and bt >= plan[i].shot:
		plan[i]["taken"] = true
		_save_shot.call_deferred(plan[i].name)

func _save_shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _len(b: Dictionary) -> float:
	var l: float = b.len
	if narr.has(b.id):
		l = maxf(l, float(b.get("at", 0.3)) + float(narr[b.id]) + float(b.get("pad", 0.5)))
	return l

func _finish() -> void:
	var f := FileAccess.open("%s/beats_%s.json" % [out, cut + String(main.args.get("part", ""))], FileAccess.WRITE)
	f.store_string(JSON.stringify({"beats": log_beats, "end": t}))
	f.close()
	print("FILM done %.2f" % t)
	get_tree().quit()

func _where(x) -> Vector2:
	if x is Vector2:
		return x
	if String(x) == "edge_l": return Vector2(94, 416)
	if String(x) == "edge_r": return Vector2(W - 94, 416)
	if String(x) == "back": return Vector2(190, 62)
	return main.view.pick_center(x)

func _pointer(dt: float) -> void:
	var h: CanvasLayer = main.hud
	if to != null:
		mv += dt / mv_len
		var k := smoothstep(0.0, 1.0, clampf(mv, 0.0, 1.0))
		h.pointer_at = from.lerp(_where(to), k)
		main.pointer_move(h.pointer_at)
		if mv >= 1.0 and drag_to_jack >= 0:
			drag_to_jack = -1
			main.pointer_release(h.pointer_at)
			h.pointer_down = false
	if release_at >= 0.0:
		release_at -= dt
		if release_at < 0.0:
			main.pointer_release(h.pointer_at)
			h.pointer_down = false

func ptr(x, secs := 0.7) -> void:
	from = main.hud.pointer_at if main.hud.pointer_at != Vector2.ZERO else Vector2(1200, 760)
	to = x
	mv = 0.0
	mv_len = secs
	main.hud.pointer_on = true

func click() -> void:
	main.hud.pointer_down = true
	main.pointer_press(main.hud.pointer_at)
	release_at = 0.12

func drag(jack: int, secs := 1.0) -> void:
	main.hud.pointer_down = true
	main.pointer_press(main.hud.pointer_at)
	ptr("jack%d" % jack, secs)
	drag_to_jack = jack

func go(v: String, sp := 4.0) -> void:
	main.view.go(v, sp)

func snap(v: String) -> void:
	main.view.snap(v)

func ring(id: String, line: int, heard := false) -> void:
	main.sim.lines[line] = {"call": main.sim.world.by_id[id], "state": "ring", "age": 0.0, "ring": 0.0, "heard": heard,
		"asked": false, "jack": -1, "seat": 0.0, "left": 0.0, "freeze": 0.0}
	main.sim.emit("ring", {"line": line, "id": id})

func clear() -> void:
	main.sim._clear_board()
	main.audio.hush()
	main.hud.hush()
	main.view.drag_line = -1

func night(n: int, clock := 0.0) -> void:
	main.sim.tutorial = false
	if main.sim.phase == "title" or main.sim.night != n or main.sim.phase != "night":
		main.sim.start_night(n)
		main.view.set_storm(n)
		main.view.refresh_papers()
	main.hud.close()
	main.sim.todo = [{"t": 99999.0, "type": "call", "id": "gus"}]
	main.sim.clock = clock
	main.sim.temp = 17.0
	main.sim.cold = 0.0
	holding_presence = 0.0
	holding_temp = null

func status(k: String, s: String) -> void:
	main.sim.status[k] = s
	main.view.refresh_papers()

func title_card(a: String, b := "") -> void:
	card.text = a if main.view.tall.is_empty() else _narrow(a, 16)
	card_sub.text = b
	card_want = 1.0

func _narrow(s: String, most: int) -> String:   # break a title into lines by hand; auto-wrap was not reliable here
	var lines: Array = [""]
	for w in s.split(" "):
		if lines[-1] != "" and lines[-1].length() + 1 + w.length() > most:
			lines.append("")
		lines[-1] += (" " if lines[-1] != "" else "") + w
	return "\n".join(lines)

func uncard() -> void:
	card_want = 0.0

func do(n: String) -> void:
	main.do(n)

func set_dish(on: bool) -> void:
	if main.sim.dish != on:
		main.sim.toggle_dish()

func f(c: Callable) -> Callable:
	return c

# ------------------------------------------------------------------ stills

func _still(n: String, setup: Callable, at := 2.4, name := "") -> Dictionary:
	return {"id": n, "len": at + 0.25, "shot": at, "name": name if name != "" else n, "acts": [[0.0, func(): clear(); fade = 0.0; uncard(); main.hud.pointer_on = false; to = null; main.hud.toast_t = 0.0; setup.call()]]}

func _stills() -> Array:
	var s: Array = []
	s.append(_still("01_title", func(): snap("title"); main.hud.title()))
	s.append(_still("02_night_desk", func(): night(1, 0.06); snap("desk"); ring("june", 0); main.sim.answer(0)))
	s.append(_still("03_drag_to_patch", func(): night(1, 0.1); snap("board"); ring("dale", 2, true); main.sim.answer(2); main.view.drag_line = 2; main.view.drag_at = Vector3(-2.6, 2.4, 0.75)))
	s.append(_still("04_sector_map", func(): night(1, 0.1); snap("map")))
	s.append(_still("05_station_ledger", func(): night(1, 0.4); status("june", "HOME 12:19"); status("dale", "HOME 1:24"); status("ruth", "LOST 2:50"); snap("ledger")))
	s.append(_still("06_a_living_caller", func(): night(1, 0.2); snap("scope"); ring("dale", 1); main.sim.answer(1)))
	s.append(_still("07_no_pulse", func(): night(1, 0.3); snap("scope"); ring("cole", 3); main.sim.answer(3)))
	s.append(_still("08_the_echo", func(): night(1, 0.8); snap("scope"); ring("echo_dale", 1); main.sim.answer(1)))
	s.append(_still("09_half_speed_tape", func(): night(1, 0.8); snap("tape"); ring("echo_dale", 3, true); main.sim.answer(3); main.sim.tape = {"state": "ready", "call": "echo_dale", "clip": "echo_dale_open", "t": 0.0}; main.sim.play_slow(), 3.4))
	s.append(_still("10_cut_the_line", func(): night(1, 0.35); snap("desk"); ring("cole", 1, true); main.sim.answer(1); main.view.press("lever"); main.view.pressed["lever"] = 9.0; main.sim.cut(), 1.9))
	s.append(_still("11_breaker_panel", func(): night(1, 0.45); main.view.pressed.clear(); snap("left"); main.sim.crawler = 15.0, 2.47))
	s.append(_still("12_blackout", func(): night(1, 0.7); snap("desk"); main.sim.breaker.main = false; ring("ruth", 2); main.sim.answer(2)))
	s.append(_still("13_frozen_jacks", func(): night(2, 0.25); main.sim.breaker.main = true; snap("board"); main.sim.frozen[1] = 40.0; main.sim.frozen[3] = 40.0; ring("drift", 0); main.sim.answer(0); holding_temp = -3.0))
	s.append(_still("14_freezing_cabin", func(): night(2, 0.5); main.sim.frozen = [0.0, 0.0, 0.0, 0.0, 0.0]; snap("desk"); ring("teddy", 3); main.sim.answer(3); holding_temp = -9.0; main.sim.cold = 40.0))
	s.append(_still("15_static_choir", func(): night(2, 0.6); main.sim.cold = 0.0; snap("board"); ring("choir", 0); ring("choir", 1); ring("sam", 2); ring("choir", 3); for l in [0, 1, 3]: main.sim.lines[l].state = "open"; main.sim.answer(2), 1.6))
	s.append(_still("16_at_the_window", func(): night(2, 0.75); snap("window"); holding_presence = 70.0; main.view.figure = 0.7))
	s.append(_still("17_flare", func(): night(2, 0.8); snap("right"); holding_presence = 80.0; main.view.figure = 0.8; main.sim.flares = 2; main.sim.use_flare(), 1.2))
	s.append(_still("18_dawn_pay_slip", func(): main.sim.start_night(1); main.view.figure = 0.0; holding_presence = null; main.sim.stats = {"saved": 4, "clean": 3, "misroute": 0, "lost": 0, "let_in": 0, "fuse": 0}; main.sim.fuel = 38.0; main.sim.flare_t = 0.0; main.sim.money = 0; main.sim.logs_found[0] = true; main.sim._dawn(); main.sim._stop_speech(); snap("title"); main.hud.dawn()))
	s.append(_still("cover", func(): main.hud.close(); night(2, 0.95); main.sim.phase = "night"; main.view.dawn = 0.0; snap("desk"); main.view.cam_pos = Vector3(-0.4, 6.4, 9.6); main.view.cam_look = Vector3(-0.4, 6.1, -2.0); main.view.cam_speed = 0.0; holding_presence = 72.0; main.view.figure = 0.72; ring("hal", 1, true); main.sim.answer(1); main.hud.hush(); card.anchor_top = 0.0; card.anchor_bottom = 0.0; card_sub.anchor_top = 0.215; card_sub.anchor_bottom = 0.215; card.add_theme_font_size_override("font_size", 190); card_sub.add_theme_font_size_override("font_size", 62); title_card("DEAD AIR", "S W I T C H B O A R D")))
	return s

# ------------------------------------------------------------------ walkthrough

func _walk() -> Array:
	var p: Array = []
	p.append({"id": "intro", "len": 8.0, "acts": [
		[0.0, func(): snap("title"); main.hud.title()],
		[4.2, func(): night(1); snap("title"); go("desk", 1.3)]]})
	p.append({"id": "answer", "len": 14.6, "acts": [
		[0.2, func(): ring("june", 1); ptr("line1", 1.6)],
		[2.6, func(): click()],
		[4.4, func(): go("board", 2.0)]]})
	p.append({"id": "map", "len": 8.5, "acts": [
		[0.0, func(): go("desk", 5.0); ptr("map", 0.9)],
		[1.0, func(): click()],
		[2.6, func(): ptr(Vector2(620, 520), 1.0)]]})
	p.append({"id": "patch", "len": 10.5, "acts": [
		[0.0, func(): go("board", 5.0); ptr("line1", 1.1)],
		[1.5, func(): drag(1, 1.5)],
		[6.6, func(): ptr("ledger", 0.8); go("ledger", 3.0)]]})
	p.append({"id": "cole", "len": 12.6, "at": 0.2, "acts": [
		[0.0, func(): main.sim.clock = 0.22; go("desk", 4.0); ring("cole", 2); ptr("line2", 1.2)],
		[2.6, func(): click()]]})
	p.append({"id": "check", "len": 7.0, "acts": [
		[0.0, func(): go("ledger", 4.0); ptr(Vector2(900, 300), 1.0)],
		[3.4, func(): go("map", 4.0); ptr(Vector2(980, 560), 1.2)]]})
	p.append({"id": "scope", "len": 8.0, "acts": [
		[0.0, func(): go("scope", 4.0); ptr(Vector2(830, 420), 1.0)],
		[3.8, func(): ptr(Vector2(980, 560), 0.9)]]})
	p.append({"id": "again", "len": 15.4, "acts": [
		[0.0, func(): go("desk", 4.0); ptr("again", 1.0)],
		[5.8, func(): click()],
		[6.3, func(): go("scope", 1.6)]]})
	p.append({"id": "cut", "len": 6.4, "acts": [
		[0.0, func(): go("desk", 5.0); ptr("lever", 0.9)],
		[1.9, func(): click()]]})
	p.append({"id": "dish", "len": 14.0, "at": 0.3, "acts": [
		[0.0, func(): main.sim.clock = 0.36; ring("gus", 0); main.sim.answer(0); ptr("dish", 1.0)],
		[3.2, func(): click()],
		[6.0, func(): click()],
		[8.0, func(): main.sim._stop_speech(); main.hud.hush()]]})
	p.append({"id": "cold", "len": 9.0, "acts": [
		[0.0, func(): holding_temp = -7.0; go("board", 3.0); ptr("line0", 1.0)],
		[2.2, func(): drag(2, 1.4)],
		[8.4, func(): main.sim._stop_speech(); main.hud.hush()]]})
	p.append({"id": "crawler", "len": 9.0, "acts": [
		[0.0, func(): clear(); holding_temp = null; main.sim.temp = 14.0; go("desk", 4.0); main.sim.crawler = 19.0; main.sim.emit("crawler"); ptr("edge_l", 1.0)],
		[1.5, func(): go("left", 4.0); ptr("br_heater", 1.6)],
		[5.4, func(): click()]]})
	p.append({"id": "surge", "len": 8.0, "acts": [
		[0.0, func(): go("desk", 5.0)],
		[0.7, func(): main.sim.breaker.main = false; main.sim.emit("surge")],
		[3.4, func(): go("left", 4.0); ptr("br_main", 1.2)],
		[5.6, func(): click()]]})
	p.append({"id": "drift", "len": 12.0, "acts": [
		[0.0, func():
			if main.sim.phase == "title": night(1); snap("left"); fade = 0.0
			main.sim.clock = 0.62; go("board", 4.0); ring("drift", 3); ptr("line3", 1.0)],
		[1.4, func(): click()],
		[4.6, func(): main.sim.frozen[2] = 45.0; main.sim.emit("freeze", {"jack": 2}); ptr("jack2", 0.9)],
		[6.4, func(): click()], [6.8, func(): click()], [7.2, func(): click()], [7.6, func(): click()], [8.0, func(): click()],
		[8.8, func(): go("desk", 5.0); ptr("lever", 0.8)],
		[10.2, func(): click()]]})
	p.append({"id": "echo", "len": 19.5, "at": 10.6, "acts": [
		[0.0, func(): main.sim.clock = 0.80; status("dale", "HOME 1:24"); go("desk", 4.0); ring("echo_dale", 0); ptr("line0", 0.8)],
		[1.1, func(): click()],
		[10.4, func(): go("ledger", 4.0); ptr(Vector2(1230, 268), 1.0)],
		[14.6, func(): go("desk", 2.0); ptr("compass", 1.0)],
		[16.8, func(): go("scope", 3.0)]]})
	p.append({"id": "tape", "len": 16.5, "acts": [
		[0.0, func(): go("tape", 4.0); ptr("rec", 0.9)],
		[1.2, func(): click()],
		[3.6, func(): ptr("play", 0.6)],
		[4.4, func(): click()]]})
	p.append({"id": "letin", "len": 13.0, "acts": [
		[0.0, func(): main.sim._stop_speech(); main.sim.tape.state = "ready"; go("board", 4.0); ptr("line0", 0.9)],
		[1.4, func(): drag(4, 1.3)],
		[3.4, func(): holding_presence = 74.0],
		[6.2, func(): go("window", 2.4); main.view.figure = maxf(main.view.figure, 0.42); main.hud.pointer_on = false]]})
	p.append({"id": "flare", "len": 7.0, "acts": [
		[0.0, func(): clear(); go("right", 4.0); ptr("flare", 1.2)],
		[2.4, func(): holding_presence = 28.0; click()]]})
	p.append({"id": "choir", "len": 15.5, "acts": [
		[0.0, func(): night(2, 0.6); main.view.figure = 0.1; go("board", 4.0); ring("choir", 0)],
		[0.4, func(): ring("choir", 2)],
		[0.8, func(): ring("choir", 3)],
		[1.2, func(): ring("sam", 1); ptr("line0", 1.0)],
		[2.6, func(): click()],
		[4.4, func(): main.view.press("lever"); main.sim.cut()],
		[5.2, func(): ptr("line1", 0.8)],
		[6.2, func(): click()],
		[13.2, func(): drag(3, 1.0)]]})
	p.append({"id": "pay", "len": 10.0, "acts": [
		[0.0, func(): clear(); main.sim.start_night(1); holding_presence = null; main.sim.stats = {"saved": 4, "clean": 3, "misroute": 0, "lost": 0, "let_in": 1, "fuse": 1}; main.sim.fuel = 41.0; main.sim.money = 0; main.sim._dawn(); main.sim._stop_speech(); main.hud.pointer_on = false],
		[1.6, func(): main.hud.dawn(); main.hud.pointer_on = true; ptr(Vector2(1250, 330), 1.0)],
		[5.0, func(): main._menu("buy_diesel")],
		[6.6, func(): ptr(Vector2(1250, 610), 0.7)],
		[7.6, func(): main._menu("buy_insulation")]]})
	p.append({"id": "dial", "len": 17.0, "acts": [
		[0.0, func(): main.sim.phase = "title"; night(1, 0.5); main.sim.temp = 16.0; main.sim.logs_found[0] = false; main.sim.freq = 78.0; snap("desk"); go("scope", 2.0); ptr("dial", 1.2)],
		[2.0, func(): spoil["dial"] = true]]})
	p.append({"id": "outro", "len": 9.0, "acts": [
		[0.0, func(): main.sim._stop_speech(); main.hud.hush(); main.sim.phase = "title"; main.hud.pointer_on = false; main.view.figure = 0.0; snap("title"); main.hud.title()],
		[8.0, func(): pass]]})
	return p

func _process(dt: float) -> void:
	if spoil.get("dial", false) and main.sim.phase == "night":
		main.sim.tune(move_toward(main.sim.freq, 87.4, dt * 2.6))

# ------------------------------------------------------------------ trailer: cards and music, no narration

func _trailer() -> Array:
	var p: Array = []
	var cutto := func(): fade = 0.55; fade_want = 0.0; fade_speed = 3.0
	p.append({"id": "snow", "len": 5.0, "acts": [
		[0.0, func(): night(1, 0.02); snap("window"); fade_speed = 0.8],
		[1.2, func(): title_card("JANUARY 1975", "Station 9, Hollow Ridge")],
		[4.2, func(): uncard()]]})
	p.append({"id": "ring", "len": 4.6, "acts": [
		[0.0, func(): cutto.call(); snap("board"); go("desk", 0.35); ring("june", 1)],
		[0.7, func(): title_card("PEOPLE ARE LOST OUT THERE")],
		[2.4, func(): main.sim.answer(1)],
		[3.8, func(): uncard()]]})
	p.append({"id": "drag", "len": 4.6, "acts": [
		[0.0, func(): cutto.call(); snap("board"); ptr("line1", 0.5)],
		[0.6, func(): drag(1, 1.3)],
		[1.4, func(): title_card("PATCH THEM HOME")],
		[3.8, func(): uncard()]]})
	p.append({"id": "map", "len": 2.0, "acts": [
		[0.0, func(): cutto.call(); clear(); main.hud.pointer_on = false; to = null; snap("map"); go("map", 1.0)]]})
	p.append({"id": "cole", "len": 5.0, "acts": [
		[0.0, func(): cutto.call(); snap("desk"); go("scope", 0.8); ring("cole", 2); main.sim.answer(2)],
		[1.0, func(): title_card("BUT CHECK THE PULSE")],
		[4.2, func(): uncard()]]})
	p.append({"id": "compass", "len": 3.6, "acts": [
		[0.0, func(): cutto.call(); clear(); snap("ledger"); main.view.cam_pos = Vector3(0.75, 4.2, 4.4); main.view.cam_look = Vector3(0.75, 0.2, 1.3); main.view.cam_speed = 0.0; ring("echo_dale", 0, true); main.sim.answer(0); main.view.needle_v = 9.0],
		[0.6, func(): title_card("WATCH THE NEEDLE")],
		[2.9, func(): uncard()]]})
	p.append({"id": "tape", "len": 5.0, "acts": [
		[0.0, func(): cutto.call(); snap("tape"); go("tape", 1.0); main.sim.tape = {"state": "ready", "call": "echo_dale", "clip": "echo_dale_open", "t": 0.0}; main.sim.play_slow()],
		[0.6, func(): title_card("LISTEN UNDERNEATH")],
		[4.2, func(): uncard()]]})
	p.append({"id": "lever", "len": 3.6, "acts": [
		[0.0, func(): cutto.call(); main.sim._stop_speech(); main.hud.hush(); snap("desk"); main.view.cam_pos = Vector3(3.0, 5.2, 10.6); main.view.cam_look = Vector3(2.6, 1.6, 0.0); main.view.cam_speed = 0.0; ptr("lever", 0.6)],
		[0.9, func(): click()],
		[1.0, func(): title_card("CUT THE LINE")],
		[2.9, func(): uncard()]]})
	p.append({"id": "heat", "len": 4.0, "acts": [
		[0.0, func(): cutto.call(); clear(); main.hud.pointer_on = false; to = null; snap("board"); go("desk", 0.4); holding_temp = -10.0; main.sim.cold = 45.0 if main.view.tall.is_empty() else 34.0; ring("teddy", 3); main.sim.answer(3)],
		[0.5, func(): title_card("HEAT OR SIGNAL. NOT BOTH.")],
		[3.2, func(): uncard()]]})
	p.append({"id": "choir", "len": 3.4, "acts": [
		[0.0, func(): cutto.call(); clear(); holding_temp = null; main.sim.temp = 15.0; main.sim.cold = 0.0; snap("desk"); go("board", 0.5); ring("choir", 0); ring("choir", 1)],
		[0.5, func(): ring("sam", 2)],
		[0.9, func(): ring("choir", 3)]]})
	p.append({"id": "blackout", "len": 4.0, "acts": [
		[0.0, func(): main.sim.breaker.main = false; main.sim.emit("surge"); main.hud.toast_t = 0.0],
		[1.6, func(): go("left", 3.0)]]})
	p.append({"id": "figure", "len": 6.0, "acts": [
		[0.0, func(): cutto.call(); clear(); snap("window"); holding_presence = 90.0; main.view.figure = 0.40],
		[0.8, func(): title_card("EVERY MISTAKE BRINGS IT CLOSER")],
		[5.2, func(): uncard()]]})
	p.append({"id": "door", "len": 3.4, "acts": [
		[0.0, func(): cutto.call(); snap("right"); main.view.bump(0.6)],
		[1.0, func(): main.sim.flares = 1; main.sim.use_flare()]]})
	p.append({"id": "hal", "len": 6.2, "acts": [
		[0.0, func(): cutto.call(); main.sim.flare_t = 0.0; night(2, 0.95); main.view.figure = 0.0; main.sim.breaker.main = true; snap("desk"); go("board", 0.3); ring("hal", 0); main.sim.answer(0)]]})
	p.append({"id": "end", "len": 7.0, "acts": [
		[0.0, func(): clear(); fade = 1.0; fade_want = 0.66; fade_speed = 0.5; main.sim.phase = "title"; snap("title"); main.view.cam_speed = 0.0],
		[0.5, func(): band.visible = false; card.anchor_top = 0.36; card.anchor_bottom = 0.36; card_sub.anchor_top = 0.54; card_sub.anchor_bottom = 0.54; card.add_theme_font_size_override("font_size", 150); title_card("DEAD AIR", "S W I T C H B O A R D\n\nWindows demo on itch.io")],
		[5.8, func(): fade_want = 1.0; uncard()]]})
	return p
