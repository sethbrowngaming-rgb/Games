extends Control
## Station panels (workbench, console, generator board, wall map) plus the satchel and audio-log reader.
## Panels call Sim's UI-facing actions; the sim keeps running while a panel is open.

signal closed
signal action(name: String)

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const UI = preload("res://scripts/ui_theme.gd")

var sim: Sim
var current := ""
var frame: PanelContainer
var body: VBoxContainer
var dyn: Dictionary = {}      # name -> Control updated every frame
var map_texture: Texture2D
var log_index := -1
var ui_scale := 1.0


func setup(p_sim: Sim, p_map_texture: Texture2D) -> void:
	sim = p_sim
	map_texture = p_map_texture
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	frame = PanelContainer.new()
	center.add_child(frame)
	body = VBoxContainer.new()
	frame.add_child(body)
	visible = false


func is_open() -> bool:
	return visible


func open(id: String) -> void:
	current = id
	visible = true
	_rebuild()


func close() -> void:
	if not visible:
		return
	visible = false
	current = ""
	closed.emit()


func _rebuild() -> void:
	for c in body.get_children():
		c.queue_free()
	dyn.clear()
	var vs := get_viewport_rect().size
	ui_scale = clampf(minf(vs.x / 1280.0, vs.y / 720.0), 0.75, 1.5)
	theme = UI.make_theme(ui_scale)
	frame.custom_minimum_size = Vector2(minf(760.0 * ui_scale, vs.x - 40.0), 0)
	match current:
		"workbench": _build_workbench()
		"console": _build_console()
		"generator": _build_generator()
		"map": _build_map()
		"satchel": _build_satchel()
		"logs": _build_logs()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(UI.button("Close  [Esc]", close, 160 * ui_scale))
	body.add_child(row)


func _title(t: String, sub: String = "") -> void:
	body.add_child(UI.label(t, int(26 * ui_scale), UI.AMBER))
	if sub != "":
		var l := UI.label(sub, int(14 * ui_scale), Color(0.7, 0.72, 0.75))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	body.add_child(HSeparator.new())


func _inv_line() -> String:
	return "Wire %d   Tubes %d   Coils %d   Flares %d   Kerosene %.1f" % [
		int(sim.inv.wire), int(sim.inv.tube), int(sim.inv.coil), sim.flares, sim.kerosene]


# ------------------------------------------------------------------------ workbench

func _build_workbench() -> void:
	_title("SOLDERING BENCH", "Scrap wire, vacuum tubes and copper coils from the sheds and supply pods.")
	var inv := UI.label(_inv_line(), int(16 * ui_scale), UI.TUBE)
	body.add_child(inv)
	dyn["inv"] = inv
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(14 * ui_scale))
	grid.add_theme_constant_override("v_separation", int(6 * ui_scale))
	body.add_child(grid)
	for id in R.RECIPES:
		var rec: Dictionary = R.RECIPES[id]
		var left := VBoxContainer.new()
		left.add_theme_constant_override("separation", 0)
		left.custom_minimum_size.x = 380 * ui_scale
		left.add_child(UI.label(rec.name, int(17 * ui_scale)))
		var d := UI.label(rec.desc, int(12 * ui_scale), Color(0.65, 0.67, 0.7))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(d)
		grid.add_child(left)
		var parts: Array = []
		for k in rec.cost:
			parts.append("%d %s" % [int(rec.cost[k]), R.ITEM_NAMES[k]])
		grid.add_child(UI.label(", ".join(parts), int(14 * ui_scale), Color(0.85, 0.8, 0.65)))
		var b := UI.button("Craft", _craft.bind(id), 110 * ui_scale)
		grid.add_child(b)
		dyn["craft_" + id] = b


func _decode() -> void:
	if sim.console_decode():
		action.emit("decode")


func _transmit() -> void:
	if sim.start_transmit():
		action.emit("transmit")


func _gen_mode(m: int) -> void:
	sim.set_gen_mode(m)
	action.emit("switch")


func _read_log(i: int) -> void:
	log_index = i
	_rebuild()
	action.emit("tape")


func _craft(id: String) -> void:
	if sim.craft(id):
		action.emit("craft")


# ------------------------------------------------------------------------ console

func _build_console() -> void:
	_title("KESTREL MAINFRAME", "Four magnetic tapes each hold one digit of the evacuation cipher. Decoding needs generator power.")
	var cipher := UI.label("", int(44 * ui_scale), UI.TUBE)
	cipher.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(cipher)
	dyn["cipher"] = cipher
	var tapes := UI.label("", int(15 * ui_scale))
	tapes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(tapes)
	dyn["tapes"] = tapes
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 18 * ui_scale
	bar.max_value = 1.0
	bar.show_percentage = false
	body.add_child(bar)
	dyn["bar"] = bar
	var row := HBoxContainer.new()
	body.add_child(row)
	var dec := UI.button("Decode next tape", _decode, 220 * ui_scale)
	row.add_child(dec)
	dyn["decode"] = dec
	var tx := UI.button("TRANSMIT CIPHER", _transmit, 220 * ui_scale)
	row.add_child(tx)
	dyn["transmit"] = tx
	var why := UI.label("", int(14 * ui_scale), Color(1.0, 0.55, 0.4))
	body.add_child(why)
	dyn["why"] = why
	var note := UI.label("Transmitting takes %d s on generator power and pulls every wraith on the plateau to the station. Set wards high first." % int(R.TRANSMIT_TIME),
		int(13 * ui_scale), Color(0.65, 0.67, 0.7))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)


# ------------------------------------------------------------------------ generator

func _build_generator() -> void:
	_title("GENERATOR & POWER BOARD", "Split the output between the heaters (you) and the Static Wards (the windows). Each wraith at a window needs %d W of ward power." % int(R.WARD_NEED))
	var row := HBoxContainer.new()
	body.add_child(row)
	row.add_child(UI.label("Generator:", int(16 * ui_scale)))
	for m in 3:
		var b := UI.button(["OFF", "LOW 1.5 kW", "HIGH 3 kW"][m], _gen_mode.bind(m), 130 * ui_scale)
		b.toggle_mode = true
		row.add_child(b)
		dyn["mode%d" % m] = b
	var srow := HBoxContainer.new()
	body.add_child(srow)
	srow.add_child(UI.label("WARDS", int(14 * ui_scale), Color(0.55, 0.85, 1.0)))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = sim.heater_split
	slider.custom_minimum_size = Vector2(420 * ui_scale, 28 * ui_scale)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float): sim.set_split(v))
	srow.add_child(slider)
	srow.add_child(UI.label("HEATERS", int(14 * ui_scale), UI.AMBER))
	dyn["slider"] = slider
	var read := UI.label("", int(15 * ui_scale), UI.TUBE)
	read.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(read)
	dyn["read"] = read
	var wins := HBoxContainer.new()
	body.add_child(wins)
	for i in 3:
		var v := VBoxContainer.new()
		v.add_child(UI.label(["West window", "North window", "East window"][i], int(13 * ui_scale)))
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(200 * ui_scale, 16 * ui_scale)
		pb.show_percentage = false
		v.add_child(pb)
		wins.add_child(v)
		dyn["win%d" % i] = pb


# ------------------------------------------------------------------------ map

class MapView extends Control:
	var sim
	var tex: Texture2D
	const RR = preload("res://scripts/rules.gd")

	func _process(_d: float) -> void:
		queue_redraw()

	func _to_px(p: Vector2) -> Vector2:
		return Vector2((p.x + RR.MAP_HALF) / (RR.MAP_HALF * 2.0) * size.x, (p.y + RR.MAP_HALF) / (RR.MAP_HALF * 2.0) * size.y)

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		var expert: bool = sim.mode == "expert"
		var landmarks := {"station": [Vector2(0, 0), "KESTREL"], "iceshed": [Vector2(72, -118), "ICE CORE SHED"],
			"mast": [Vector2(130, 52), "MAST 9"], "relay": [Vector2(-132, -104), "RELAY ALPHA"],
			"depot": [Vector2(-38, 22), "FUEL"], "workshop": [Vector2(34, 26), "WORKSHOP"]}
		for k in landmarks:
			var p := _to_px(landmarks[k][0])
			draw_string(font, p + Vector2(6, -6), landmarks[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.15, 0.12, 0.1))
		# pencil bearing lines
		for b in sim.bearings:
			if b.kind == "home":
				continue
			var from: Vector2 = b.from
			var ang := float(b.ang)
			var to := from + Vector2(-sin(ang), -cos(ang)) * 420.0
			var col := Color(0.15, 0.2, 0.55, 0.85)
			if b.kind == "pod":
				col = Color(0.75, 0.25, 0.05, 0.85)
			elif b.kind == "mimic":
				col = Color(0.75, 0.25, 0.05, 0.85)
			draw_line(_to_px(from), _to_px(to), col, 1.6, true)
			draw_circle(_to_px(from), 2.5, col)
			if not expert:
				draw_string(font, _to_px(from.lerp(to, 0.12)) + Vector2(4, 0), String(b.name).left(22), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		for p in sim.pods:
			if p.opened:
				var c := _to_px(p.pos)
				draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), Color(0.3, 0.3, 0.3), 2.0)
				draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), Color(0.3, 0.3, 0.3), 2.0)
		if sim.world.bridge_placed:
			var bp := _to_px(sim.world.shortcut_bridge)
			draw_rect(Rect2(bp - Vector2(3, 6), Vector2(6, 12)), Color(0.45, 0.3, 0.15))
		var pp := _to_px(sim.pos)
		var f: Vector2 = sim.facing()
		var side := Vector2(-f.y, f.x)
		draw_colored_polygon(PackedVector2Array([pp + f * 11.0, pp - f * 6.0 + side * 6.0, pp - f * 6.0 - side * 6.0]), Color(0.85, 0.1, 0.05))
		draw_string(font, Vector2(8, 16), "N ^", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.15, 0.12, 0.1))
		draw_string(font, Vector2(8, size.y - 8), "grid 40 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.15, 0.12, 0.1))


func _build_map() -> void:
	_title("FIELD MAP", "Hold a signal (LOCK) for 1.5 s to pencil a bearing. Two bearings from different spots cross on the source.")
	var vs := get_viewport_rect().size
	var side := minf(470.0 * ui_scale, vs.y - 230.0 * ui_scale)
	var mv := MapView.new()
	mv.sim = sim
	mv.tex = map_texture
	mv.custom_minimum_size = Vector2(side, side)
	mv.clip_contents = true
	mv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(mv)


# ------------------------------------------------------------------------ satchel & logs

func _build_satchel() -> void:
	_title("SATCHEL")
	var l := UI.label("", int(16 * ui_scale))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)
	dyn["satchel"] = l
	var row := HBoxContainer.new()
	body.add_child(row)
	row.add_child(UI.button("Audio logs (%d)" % sim.logs_found.size(), func(): open("logs"), 200 * ui_scale))
	row.add_child(UI.button("Field map", func(): open("map"), 160 * ui_scale))


func _satchel_text() -> String:
	var t := _inv_line() + "\n"
	t += "Carried diesel: %.0f L (poured into the tank when you enter the station)\n" % float(sim.inv.diesel)
	t += "Battery: %d%%    Fuses: %d    Bridge kits: %d\n" % [int(sim.battery), sim.fuses, sim.bridge_kits]
	var tape_s: Array = []
	for i in 4:
		tape_s.append(("T%d " % (i + 1)) + ("decoded" if sim.decoded.has(i) else ("carried" if sim.tapes.has(i) else "missing")))
	t += "Tapes: " + ", ".join(tape_s) + "\n"
	var ups: Array = []
	for u in sim.upgrades:
		ups.append(R.RECIPES[u].name)
	t += "Upgrades: " + (", ".join(ups) if not ups.is_empty() else "none") + "\n"
	t += "Relay Alpha: " + ("ONLINE" if sim.dish_repaired else "offline") + "    Cipher: " + sim.cipher_text()
	return t


func _build_logs() -> void:
	_title("AUDIO LOGS", "Recovered tape cassettes. The demo carries %d of the 12 logs." % R.LOGS.size())
	var row := HBoxContainer.new()
	body.add_child(row)
	for i in R.LOGS.size():
		var found := sim.logs_found.has(i)
		var b := UI.button("LOG %02d" % (i + 1) if found else "- - -", _read_log.bind(i), 110 * ui_scale)
		b.disabled = not found
		row.add_child(b)
	if log_index >= 0 and sim.logs_found.has(log_index):
		var lg: Dictionary = R.LOGS[log_index]
		body.add_child(UI.label(lg.title, int(17 * ui_scale), UI.AMBER))
		var tx := UI.label(lg.text, int(15 * ui_scale), Color(0.85, 0.88, 0.8))
		tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tx.custom_minimum_size.x = 680 * ui_scale
		body.add_child(tx)


# ------------------------------------------------------------------------ per frame

func update_panel(_delta: float) -> void:
	if not visible:
		return
	match current:
		"workbench":
			(dyn.inv as Label).text = _inv_line()
			for id in R.RECIPES:
				var b: Button = dyn["craft_" + id]
				var st := sim.recipe_state(id)
				b.disabled = st != "ok"
				b.text = "Owned" if st == "owned" else ("Craft" if st == "ok" else "Need parts")
		"console":
			(dyn.cipher as Label).text = sim.cipher_text()
			var lines: Array = []
			for i in 4:
				var st: String = "decoded: %d" % sim.cipher[i] if sim.decoded.has(i) else ("DECODING" if sim.decode_slot == i else ("in satchel" if sim.tapes.has(i) else "not found - " + Sim.TAPE_SITES[i]))
				lines.append("Tape %d  %s" % [i + 1, st])
			(dyn.tapes as Label).text = "\n".join(lines) + "\nRelay Alpha: " + ("ONLINE" if sim.dish_repaired else "OFFLINE - rewire it in the field")
			var bar: ProgressBar = dyn.bar
			bar.value = sim.transmit_progress if sim.transmitting else sim.decode_progress
			var can_decode := sim.decode_slot < 0
			var any := false
			for t in sim.tapes:
				if not sim.decoded.has(t):
					any = true
			(dyn.decode as Button).disabled = not (can_decode and any)
			var why := sim.transmit_block_reason()
			(dyn.transmit as Button).disabled = why != ""
			(dyn.why as Label).text = why
		"generator":
			for m in 3:
				(dyn["mode%d" % m] as Button).set_pressed_no_signal(sim.gen_mode == m)
			var out := sim.gen_output()
			var burn: float = float(R.DIESEL_RATE[sim.gen_mode]) * (R.GEN_EFFICIENCY if sim.upgrades.has("generator") else 1.0)
			var mins_left := (sim.diesel / burn / 60.0) if burn > 0.0 else 0.0
			(dyn.read as Label).text = "Output %d W  ->  heaters %d W, wards %d W (%d W per window)\nTank %.1f L%s    Inside %+.1f°C    Outside %d°C" % [
				int(out), int(sim.heater_watts()), int(sim.ward_watts()), int(sim.ward_watts() / 3.0), sim.diesel,
				("  (~%.1f min at this rate)" % mins_left) if burn > 0.0 else "", sim.interior, int(R.AMBIENT[sim.phase])]
			for i in 3:
				var pb: ProgressBar = dyn["win%d" % i]
				pb.max_value = sim.window_max()
				pb.value = float(sim.window_state[i].integrity)
		"satchel":
			(dyn.satchel as Label).text = _satchel_text()
