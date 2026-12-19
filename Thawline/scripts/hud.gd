extends Control
## The minimal, mostly diegetic interface: frost on the goggles, an acoustic needle, a small wrist readout,
## radio messages, and the menu screens. Everything is drawn in code.

const R = preload("res://scripts/rules.gd")

var sim
var screen := "none"          # none, title, help, pause, end
var time := 0.0
var msgs: Array = []
var hit_flash := 0.0
var touch_on := false
var hud_on := true
var end_info := {}
var frost_rect: ColorRect
var frost_mat: ShaderMaterial
var font: Font
var needle_disp := 0.0
var rng := RandomNumberGenerator.new()

# touch state
var stick_id := -1
var stick_origin := Vector2.ZERO
var stick_vec := Vector2.ZERO
var cam_id := -1
var cam_delta := 0.0
var btn_ids := {}
var touch_actions: Array = []
var touch_drill := false
var touch_run := false


func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = get_viewport_rect().size
	frost_rect = ColorRect.new()
	frost_rect.size = size
	frost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frost_mat = ShaderMaterial.new()
	frost_mat.shader = load("res://shaders/frost.gdshader")
	frost_rect.material = frost_mat
	add_child(frost_rect)
	rng.seed = 5


func push_msg(text: String, dur: float = 5.0) -> void:
	msgs.append({"text": text, "t": 0.0, "dur": dur})
	while msgs.size() > 3:
		msgs.remove_at(0)


func handle(e: Dictionary) -> void:
	match String(e["t"]):
		"say":
			push_msg(String(e["text"]), float(e["dur"]))
		"hit":
			hit_flash = 1.0
		"fall":
			hit_flash = 1.0
		"win":
			end_info = {"result": "win"}
		"lose":
			end_info = {"result": "frozen"}


func update_state(dt: float) -> void:
	time += dt
	var vs := get_viewport_rect().size
	if size != vs:
		size = vs
		frost_rect.size = vs
	hit_flash = maxf(0.0, hit_flash - dt * 2.2)
	var i := msgs.size() - 1
	while i >= 0:
		var m: Dictionary = msgs[i]
		m["t"] = float(m["t"]) + dt
		if float(m["t"]) > float(m["dur"]):
			msgs.remove_at(i)
		i -= 1
	if sim != null:
		var body: float = sim.body
		var fk := clampf((78.0 - body) / 78.0, 0.0, 1.0)
		frost_mat.set_shader_parameter("frost", pow(fk, 1.1) if screen != "title" else 0.0)
		frost_mat.set_shader_parameter("res", clampf((sim.res - 25.0) / 75.0, 0.0, 1.0) if screen != "title" else 0.0)
		frost_mat.set_shader_parameter("hit", hit_flash)
		frost_mat.set_shader_parameter("storm", sim.storm if screen != "title" else 0.0)
		frost_mat.set_shader_parameter("t", time)
		var nv: float = sim.needle()
		needle_disp = lerpf(needle_disp, nv, minf(1.0, 9.0 * dt))
	frost_rect.visible = hud_on or screen == "none"
	queue_redraw()


# =================================================================== drawing
func _txt(p: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(font, p + Vector2(2, 2), s, align, w, size, Color(0, 0, 0, col.a * 0.8))
	draw_string(font, p, s, align, w, size, col)


func _bar(p: Vector2, w: float, h: float, k: float, col: Color) -> void:
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.02, 0.05, 0.1, 0.62))
	draw_rect(Rect2(p + Vector2(1, 1), Vector2((w - 2.0) * clampf(k, 0.0, 1.0), h - 2.0)), col)
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.6, 0.8, 0.95, 0.45), false, 1.0)


func _draw() -> void:
	var sz := size
	if sim == null:
		return
	if screen == "none" or screen == "pause":
		if hud_on:
			_draw_play(sz)
	match screen:
		"title":
			_draw_title(sz)
		"help":
			_draw_help(sz)
		"pause":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0.02, 0.05, 0.55))
			_txt(Vector2(0, sz.y * 0.4), "PAUSED", 64, Color(0.85, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
			_txt(Vector2(0, sz.y * 0.4 + 52), "[ESC] resume     [H] how to play     [ENTER] restart", 24, Color(0.7, 0.85, 0.95), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		"end":
			_draw_end(sz)


func _draw_play(sz: Vector2) -> void:
	# --- radio messages, top centre
	var y := 132.0
	for m in msgs:
		var t: float = m["t"]
		var dur: float = m["dur"]
		var a := clampf(minf(t / 0.3, (dur - t) / 0.6), 0.0, 1.0)
		var s: String = m["text"]
		if sim.res > 55.0 and rng.randf() < (sim.res - 55.0) / 260.0:
			var arr := s.split("")
			for k in range(arr.size()):
				if rng.randf() < 0.05:
					arr[k] = ["#", "%", "/", "?", "|"][rng.randi() % 5]
			s = "".join(arr)
		_txt(Vector2(0, y), s, 24, Color(0.72, 0.97, 1.0, a), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		y += 32.0
	# --- objective and weather, top left
	_txt(Vector2(26, 38), "OBJECTIVE", 15, Color(0.55, 0.75, 0.9, 0.9))
	_txt(Vector2(26, 62), sim.objective(), 22, Color(0.95, 0.98, 1.0, 0.95))
	var nxt: float = sim.storm_next_in()
	if sim.storm > 0.3:
		_txt(Vector2(26, 92), "BLIZZARD  -  HEAT DRAINS FASTER", 18, Color(1.0, 0.8, 0.5, 0.5 + 0.4 * sin(time * 4.0)))
	elif nxt < 45.0:
		_txt(Vector2(26, 92), "BLIZZARD FRONT IN %d s" % int(nxt), 18, Color(1.0, 0.8, 0.5, 0.9))
	# --- wrist readout, bottom left
	var bx := 26.0
	var by := sz.y - 150.0
	_txt(Vector2(bx, by), "BODY", 14, Color(0.7, 0.88, 1.0))
	var bk: float = sim.body / 100.0
	_bar(Vector2(bx + 62, by - 13), 168, 14, bk, Color(0.45, 0.85, 1.0).lerp(Color(1.0, 0.35, 0.3), clampf(1.0 - bk * 1.6, 0.0, 1.0)))
	_txt(Vector2(bx, by + 26), "STAM", 14, Color(0.7, 0.88, 1.0))
	_bar(Vector2(bx + 62, by + 13), 168, 8, sim.stamina / 100.0, Color(0.7, 0.95, 0.7))
	_txt(Vector2(bx, by + 52), "FUEL", 14, Color(1.0, 0.8, 0.5))
	_bar(Vector2(bx + 62, by + 39), 168, 14, sim.fuel / 150.0, Color(1.0, 0.62, 0.2))
	_txt(Vector2(bx, by + 78), "RES", 14, Color(0.9, 0.7, 1.0))
	_bar(Vector2(bx + 62, by + 65), 168, 14, sim.res / 100.0, Color(0.55, 0.9, 1.0).lerp(Color(1.0, 0.25, 0.45), clampf(sim.res / 80.0, 0.0, 1.0)))
	var ix := bx
	var iy := by + 100.0
	for i in range(R.FLARE_MAX):
		var on: bool = i < sim.flares
		draw_circle(Vector2(ix + 8 + float(i) * 22.0, iy), 7.0, Color(1.0, 0.55, 0.2, 0.95) if on else Color(0.2, 0.25, 0.3, 0.6))
	_txt(Vector2(ix + 122, iy + 5), "DATA %d" % sim.data, 16, Color(0.6, 1.0, 0.9))
	if sim.carry >= 0:
		_txt(Vector2(ix + 190, iy + 5), "CORE", 16, Color(0.6, 0.95, 1.0))
	# --- acoustic needle, bottom centre
	_draw_needle(Vector2(sz.x * 0.5, sz.y - 42.0))
	# --- prompts and progress, above the dial
	var pl: Array = sim.prompt_lines()
	var py := sz.y - 208.0
	if sim.drilling:
		_bar(Vector2(sz.x * 0.5 - 130, py - 28), 260, 12, sim.drill_p, Color(1.0, 0.6, 0.2))
		_txt(Vector2(0, py - 38), "DRILLING  -  LOUD", 18, Color(1.0, 0.75, 0.4), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	elif sim.thaw_job != null:
		_bar(Vector2(sz.x * 0.5 - 130, py - 28), 260, 12, sim.thaw_t / sim.thaw_dur, Color(1.0, 0.8, 0.45))
		_txt(Vector2(0, py - 38), "THAWING  -  RESONANCE RISING", 18, Color(1.0, 0.85, 0.55), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if String(pl[0]) != "":
		_txt(Vector2(0, py + 6), String(pl[0]), 28, Color(1.0, 0.95, 0.8), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if String(pl[1]) != "":
		_txt(Vector2(0, py + 38), String(pl[1]), 18, Color(0.75, 0.88, 1.0, 0.85), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if sim.engine_frozen > 0.0:
		_txt(Vector2(0, sz.y * 0.28), "ENGINE FROZEN  %d" % int(ceil(sim.engine_frozen)), 34, Color(0.6, 0.9, 1.0, 0.6 + 0.4 * sin(time * 8.0)), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if sim.relay_open:
		_draw_relay(sz)
	# --- touch controls
	if touch_on:
		_draw_touch(sz)
	_txt(Vector2(sz.x - 190, 30), "[H] help   [ESC] pause", 14, Color(0.6, 0.75, 0.9, 0.55))


func _draw_needle(c: Vector2) -> void:
	var r := 78.0
	draw_arc(c, r + 5.0, PI, TAU, 40, Color(0.02, 0.05, 0.1, 0.7), 12.0)
	draw_arc(c, r, PI, PI + PI * 0.55, 20, Color(0.35, 0.9, 0.6, 0.8), 6.0)
	draw_arc(c, r, PI + PI * 0.55, PI + PI * 0.8, 12, Color(1.0, 0.8, 0.3, 0.85), 6.0)
	draw_arc(c, r, PI + PI * 0.8, TAU, 12, Color(1.0, 0.25, 0.25, 0.9), 6.0)
	for i in range(11):
		var a := PI + PI * float(i) / 10.0
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * (r - 12.0), c + d * (r - 4.0), Color(0.8, 0.92, 1.0, 0.7), 2.0)
	var jit := 0.0
	if sim != null:
		jit = (sin(time * 37.0) * 0.5 + sin(time * 61.0) * 0.5) * (0.01 + 0.06 * needle_disp + 0.03 * sim.res / 100.0)
	var v := clampf(needle_disp + jit, 0.0, 1.0)
	var na := PI + PI * v
	var nd := Vector2(cos(na), sin(na))
	draw_line(c - nd * 8.0, c + nd * (r - 8.0), Color(1.0, 0.92, 0.8), 3.0)
	draw_circle(c, 6.0, Color(0.9, 0.95, 1.0))
	_txt(Vector2(c.x - 50, c.y + 22), "ACOUSTIC", 14, Color(0.7, 0.88, 1.0, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 100.0)


func _draw_relay(sz: Vector2) -> void:
	var w := 640.0
	var h := 330.0
	var p := Vector2((sz.x - w) * 0.5, sz.y * 0.5 - h * 0.5 - 20.0)
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.02, 0.06, 0.10, 0.92))
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.45, 0.95, 0.85, 0.8), false, 2.0)
	_txt(p + Vector2(24, 40), "RELAY 1  //  TERMINAL", 26, Color(0.55, 1.0, 0.9))
	_txt(p + Vector2(w - 230, 40), "ARCHIVE DATA  %d" % sim.data, 22, Color(0.95, 0.98, 1.0))
	var rows := [
		["1", "QUIET DRILL", "Drilling is 40% quieter", "drill", 1],
		["2", "INSULATED SUIT", "Cold drains 30% slower", "suit", 1],
		["3", "LONG PROBE", "Thump reaches 40% further", "probe", 1],
		["4", "POWER THE RELAY", "Decode the beacon. Clears the sector.", "power", 2],
	]
	var y := 90.0
	for r in rows:
		var key: String = r[3]
		var cost: int = r[4]
		var owned: bool = key != "power" and bool(sim.upg[key])
		var ok: bool = sim.data >= cost and not owned
		var col := Color(0.95, 0.98, 1.0, 1.0) if ok else Color(0.5, 0.6, 0.7, 0.8)
		_txt(p + Vector2(24, y), "[%s]  %s" % [r[0], r[1]], 22, col)
		_txt(p + Vector2(60, y + 22), String(r[2]), 16, Color(0.6, 0.8, 0.9, 0.85))
		_txt(p + Vector2(w - 150, y), "OWNED" if owned else ("%d DATA" % cost), 20, col)
		y += 52.0
	_txt(p + Vector2(24, h - 18), "[E] / [ESC] close", 16, Color(0.6, 0.75, 0.9))


func _draw_touch(sz: Vector2) -> void:
	var defs := _touch_defs(sz)
	for k in defs.keys():
		var d: Dictionary = defs[k]
		var c: Vector2 = d["c"]
		var r: float = d["r"]
		var down: bool = btn_ids.has(k)
		draw_circle(c, r, Color(0.05, 0.12, 0.2, 0.55 if not down else 0.85))
		draw_arc(c, r, 0.0, TAU, 32, Color(0.6, 0.85, 1.0, 0.7), 2.0)
		_txt(c + Vector2(-r, 6), String(d["label"]), 16, Color(0.95, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	if stick_id >= 0:
		draw_circle(stick_origin, 64.0, Color(0.05, 0.12, 0.2, 0.4))
		draw_circle(stick_origin + stick_vec * 56.0, 28.0, Color(0.7, 0.9, 1.0, 0.6))
	else:
		draw_circle(Vector2(130, sz.y - 150.0), 60.0, Color(0.05, 0.12, 0.2, 0.25))


func _touch_defs(sz: Vector2) -> Dictionary:
	return {
		"use": {"c": Vector2(sz.x - 120.0, sz.y - 150.0), "r": 70.0, "label": "USE / DRILL"},
		"thump": {"c": Vector2(sz.x - 270.0, sz.y - 90.0), "r": 52.0, "label": "PROBE"},
		"flare": {"c": Vector2(sz.x - 110.0, sz.y - 310.0), "r": 48.0, "label": "FLARE"},
		"shroud": {"c": Vector2(sz.x - 280.0, sz.y - 230.0), "r": 44.0, "label": "SHROUD"},
		"run": {"c": Vector2(sz.x - 400.0, sz.y - 140.0), "r": 44.0, "label": "RUN"},
		"craft": {"c": Vector2(sz.x - 400.0, sz.y - 250.0), "r": 36.0, "label": "CRAFT"},
	}


## Touch input (the main script forwards InputEventScreenTouch / ScreenDrag here).
func touch_event(ev: InputEvent) -> void:
	var sz := size
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed:
			touch_on = true
			var hit := ""
			var defs := _touch_defs(sz)
			for k in defs.keys():
				var d: Dictionary = defs[k]
				var c: Vector2 = d["c"]
				if t.position.distance_to(c) < float(d["r"]) + 10.0:
					hit = String(k)
			if hit != "":
				btn_ids[hit] = t.index
				match hit:
					"use":
						touch_actions.append("use")
						touch_drill = true
					"thump", "flare", "shroud", "craft":
						touch_actions.append(hit)
					"run":
						touch_run = true
			elif t.position.x < sz.x * 0.45 and stick_id < 0:
				stick_id = t.index
				stick_origin = t.position
				stick_vec = Vector2.ZERO
			elif cam_id < 0:
				cam_id = t.index
		else:
			if t.index == stick_id:
				stick_id = -1
				stick_vec = Vector2.ZERO
			if t.index == cam_id:
				cam_id = -1
			for k in btn_ids.keys():
				if btn_ids[k] == t.index:
					btn_ids.erase(k)
					if k == "use":
						touch_drill = false
					if k == "run":
						touch_run = false
	elif ev is InputEventScreenDrag:
		var dr := ev as InputEventScreenDrag
		if dr.index == stick_id:
			stick_vec = ((dr.position - stick_origin) / 64.0).limit_length(1.0)
		elif dr.index == cam_id:
			cam_delta += dr.relative.x


func _draw_title(sz: Vector2) -> void:
	var g := Rect2(Vector2(0, sz.y * 0.45), Vector2(sz.x, sz.y * 0.55))
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.0, 0.02, 0.06, 0.38))
	draw_rect(g, Color(0.0, 0.02, 0.06, 0.35))
	var p := 0.5 + 0.5 * sin(time * 1.4)
	_txt(Vector2(0, sz.y * 0.27), "THAWLINE", 128, Color(0.93, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	draw_rect(Rect2(Vector2(sz.x * 0.5 - 250, sz.y * 0.27 + 22), Vector2(500, 3)), Color(1.0, 0.6, 0.2, 0.9))
	_txt(Vector2(0, sz.y * 0.27 + 66), "Burn the ice.  Silence the dead.", 28, Color(1.0, 0.82, 0.55), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_txt(Vector2(0, sz.y * 0.72), "[ENTER]  or  TAP  -  START THE EXPEDITION", 28, Color(0.95, 0.98, 1.0, 0.6 + 0.4 * p), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_txt(Vector2(0, sz.y * 0.72 + 40), "[H]  how to play", 20, Color(0.7, 0.85, 0.95), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_txt(Vector2(0, sz.y - 30), "SECTOR 1  -  %s" % R.VERSION.to_upper(), 16, Color(0.6, 0.75, 0.9, 0.7), HORIZONTAL_ALIGNMENT_CENTER, sz.x)


func _draw_help(sz: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.0, 0.02, 0.06, 0.88))
	_txt(Vector2(0, 76), "HOW TO PLAY", 52, Color(0.93, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	var left := [
		"Burn ice cores in the Snowcat furnace to stay alive.",
		"Everything you thaw raises RESONANCE. The echoes hear it.",
		"Keep the acoustic needle out of the red.",
		"Hot furnace = warm, loud and visible. Shroud = silent and cold.",
		"Blind Statics with flares. Never step on cold prints.",
		"Trust no orange light you did not fire yourself.",
		"Thaw 2 black boxes, take the Archive Data to the relay.",
	]
	var y := 150.0
	for s in left:
		_txt(Vector2(90, y), "-  " + String(s), 22, Color(0.85, 0.93, 1.0))
		y += 34.0
	var keys := [
		["W A S D / arrows", "move"], ["SHIFT", "run (uses stamina)"], ["SPACE / T", "probe thump: reveals cores, but it is loud"],
		["hold E", "drill a core / feed the furnace / use terminal"], ["F", "fire flare (blinds echoes, checks false lights)"],
		["G", "shroud on / off (near the Snowcat)"], ["C", "craft a flare, 30 BTU (near the Snowcat)"],
		["Q / R or right mouse drag", "turn the camera"], ["ENTER / ESC / H", "start / pause / help"],
	]
	y = 150.0 + 34.0 * 7.0 + 18.0
	var col := 0
	for k in keys:
		var x := 90.0 if col % 2 == 0 else sz.x * 0.5 + 10.0
		_txt(Vector2(x, y), String(k[0]), 18, Color(1.0, 0.8, 0.5))
		_txt(Vector2(x + 190, y), String(k[1]), 18, Color(0.8, 0.9, 1.0))
		col += 1
		if col % 2 == 0:
			y += 28.0
	_txt(Vector2(0, sz.y - 30), "[H] / [ESC] back", 18, Color(0.6, 0.75, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)


func _draw_end(sz: Vector2) -> void:
	var win: bool = String(end_info.get("result", "")) == "win"
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.0, 0.02, 0.06, 0.74))
	if win:
		_txt(Vector2(0, sz.y * 0.26), "SECTOR 1 CLEAR", 84, Color(0.7, 1.0, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_txt(Vector2(0, sz.y * 0.26 + 52), "The beacon answers. Something is awake in the Central Borehole.", 26, Color(1.0, 0.85, 0.6), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	else:
		_txt(Vector2(0, sz.y * 0.26), "FROZEN", 96, Color(0.75, 0.92, 1.0), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_txt(Vector2(0, sz.y * 0.26 + 52), "You stopped shivering. The radio keeps talking.", 26, Color(1.0, 0.85, 0.6), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	var st: Dictionary = sim.stats
	var lines := [
		"Time on the ice    %d:%02d" % [int(sim.t) / 60, int(sim.t) % 60],
		"Cores thawed       %d" % st["cores"],
		"BTU burned         %d" % int(st["btu"]),
		"Archive Data       %d" % sim.data_found,
		"Echo touches       %d" % st["hits"],
		"Crevasse falls     %d" % st["falls"],
		"Coldest moment     %d%%" % int(st["min_body"]),
	]
	var y := sz.y * 0.50
	for s in lines:
		_txt(Vector2(0, y), String(s), 24, Color(0.88, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		y += 34.0
	_txt(Vector2(0, sz.y - 50), "[ENTER] new expedition", 26, Color(1.0, 0.95, 0.8), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
