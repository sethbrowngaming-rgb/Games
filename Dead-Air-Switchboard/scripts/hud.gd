extends CanvasLayer
## The little that is not on the desk: subtitles, turn buttons, menus, and the pay slip at dawn.

signal act(what: String)

const Rules = preload("res://scripts/rules.gd")
const PAPER := Color("ead9b2")
const INK := Color("2a2430")
const RED := Color("a5301f")
const AMBER := Color("ffc270")

var sim = null
var root: Control
var bold: FontVariation
var sub_box: PanelContainer
var sub_label: RichTextLabel
var tip: Label
var toast: Label
var toast_t := 0.0
var b_left: Button
var b_right: Button
var b_back: Button
var b_pause: Button
var screen: Control            # the open menu, if any
var screen_name := ""
var subtitles := true
var volume := 1.0
var has_save := false
var pointer: Control
var pointer_on := false
var pointer_at := Vector2.ZERO
var pointer_down := false
var film := false

func setup(s) -> void:
	sim = s
	layer = 10
	bold = FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.85
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	sub_box = PanelContainer.new()
	sub_box.add_theme_stylebox_override("panel", _box(Color(0.02, 0.02, 0.04, 0.78), 14, 0))
	sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_box.anchor_left = 0.5
	sub_box.anchor_right = 0.5
	sub_box.anchor_top = 1.0
	sub_box.anchor_bottom = 1.0
	sub_box.offset_left = -640
	sub_box.offset_right = 640
	sub_box.offset_top = -40
	sub_box.offset_bottom = -34
	sub_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(sub_box)
	sub_label = RichTextLabel.new()
	sub_label.bbcode_enabled = true
	sub_label.fit_content = true
	sub_label.scroll_active = false
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_label.add_theme_font_size_override("normal_font_size", 34)
	sub_label.add_theme_font_size_override("bold_font_size", 34)
	sub_label.add_theme_font_size_override("italics_font_size", 30)
	sub_box.add_child(sub_label)
	sub_box.visible = false
	tip = _label("", 26, AMBER)
	tip.add_theme_constant_override("outline_size", 10)
	tip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	root.add_child(tip)
	toast = _label("", 32, AMBER, true)
	toast.add_theme_constant_override("outline_size", 12)
	toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.offset_left = -800
	toast.offset_right = 800
	toast.offset_top = 26
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast)
	b_left = _edge("<\nBREAKERS", 0.0, "left")
	b_right = _edge(">\nDOOR", 1.0, "right")
	b_back = _button("BACK TO DESK", "back", 30, Vector2(330, 76))
	b_back.position = Vector2(24, 24)
	root.add_child(b_back)
	b_pause = _button("II", "pause", 30, Vector2(76, 76))
	b_pause.anchor_left = 1.0
	b_pause.anchor_right = 1.0
	b_pause.offset_left = -100
	b_pause.offset_right = -24
	b_pause.offset_top = 24
	b_pause.offset_bottom = 100
	root.add_child(b_pause)
	pointer = Control.new()
	pointer.set_anchors_preset(Control.PRESET_FULL_RECT)
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.draw.connect(_draw_pointer)
	pointer.z_index = 50
	root.add_child(pointer)

func _box(c: Color, r: int, border: int, bc := AMBER) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(r)
	b.set_border_width_all(border)
	b.border_color = bc
	b.content_margin_left = 24
	b.content_margin_right = 24
	b.content_margin_top = 12
	b.content_margin_bottom = 12
	return b

func _label(s: String, sz: int, c: Color, b := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	if b:
		l.add_theme_font_override("font", bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(s: String, what: String, sz: int, mn: Vector2, paper := false) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = mn
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", sz)
	var fg := INK if paper else AMBER
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.35))
	b.add_theme_stylebox_override("normal", _box(Color("d9c28e") if paper else Color(0.05, 0.04, 0.06, 0.72), 10, 2, Color(fg, 0.6)))
	b.add_theme_stylebox_override("hover", _box(Color("f3d38a") if paper else Color(0.22, 0.13, 0.05, 0.9), 10, 3, fg))
	b.add_theme_stylebox_override("pressed", _box(Color("c9a860") if paper else Color(0.4, 0.2, 0.05, 0.95), 10, 3, fg))
	b.add_theme_stylebox_override("disabled", _box(Color(0.5, 0.45, 0.35, 0.18) if paper else Color(0, 0, 0, 0.4), 10, 2, Color(fg, 0.2)))
	b.pressed.connect(func(): act.emit(what))
	return b

func _edge(s: String, side: float, what: String) -> Button:
	var b := _button(s, what, 24, Vector2(150, 130))
	b.anchor_left = side
	b.anchor_right = side
	b.anchor_top = 0.5
	b.anchor_bottom = 0.5
	b.offset_left = 18 if side == 0.0 else -168
	b.offset_right = 168 if side == 0.0 else -18
	b.offset_top = -190
	b.offset_bottom = -60
	root.add_child(b)
	return b

# ------------------------------------------------------------------ in play

func say(who: String, text: String) -> void:
	sub_label.text = "[center][b][color=#ffc270]%s[/color][/b]  %s[/center]" % [who, text]
	sub_box.visible = subtitles
	sub_box.offset_top = -40
	sub_box.offset_bottom = -34

func hush() -> void:
	sub_box.visible = false

func note(s: String, secs := 4.0) -> void:
	toast.text = s
	toast_t = secs

func update(dt: float, view: String, hover: Dictionary, mouse: Vector2) -> void:
	var play: bool = sim.phase == "night" and screen == null
	b_left.visible = play and view in ["desk", "board"] and not film
	b_right.visible = b_left.visible
	b_back.visible = play and view != "desk" and not film
	b_pause.visible = play and not film
	b_left.modulate = Color(1.0, 0.45, 0.35) if (sim.crawler > 0.0 or not sim.breaker.main or sim.blown.heater) and fmod(Time.get_ticks_msec() / 1000.0, 0.7) < 0.4 else Color.WHITE
	toast_t -= dt
	toast.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
	tip.visible = play and not hover.is_empty() and not DisplayServer.is_touchscreen_available() and (pointer_on or not film)
	if tip.visible:
		tip.text = hover.tip
		var vs := root.get_viewport_rect().size
		tip.position = Vector2(clampf(mouse.x + 26, 8, vs.x - tip.size.x - 8), clampf(mouse.y - 44, 8, vs.y - 50))
		if sub_box.visible and tip.get_rect().intersects(sub_box.get_rect()):
			tip.position.y = sub_box.position.y - tip.size.y - 4   # never print over the subtitles
	pointer.visible = pointer_on
	if pointer_on:
		pointer.queue_redraw()

func _draw_pointer() -> void:
	var p := pointer_at
	if pointer_down:
		pointer.draw_circle(p, 26, Color(1, 0.75, 0.4, 0.35))
	var pts := PackedVector2Array([p, p + Vector2(0, 40), p + Vector2(10, 31), p + Vector2(17, 46), p + Vector2(24, 43), p + Vector2(17, 28), p + Vector2(30, 28)])
	pointer.draw_colored_polygon(pts, Color("fff2d8"))
	pts.append(p)
	pointer.draw_polyline(pts, Color.BLACK, 3.0, true)

# ------------------------------------------------------------------ menus

func close() -> void:
	if screen:
		screen.queue_free()
	screen = null
	screen_name = ""

func _open(n: String, dim := 0.0) -> Control:
	close()
	screen_name = n
	var c := ColorRect.new()
	c.color = Color(0.01, 0.01, 0.03, dim)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	root.move_child(c, pointer.get_index())
	screen = c
	return c

func _column(p: Control, l: float, t: float, r: float, sep := 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = l
	v.anchor_top = t
	v.anchor_right = r
	v.anchor_bottom = t
	v.add_theme_constant_override("separation", sep)
	p.add_child(v)
	return v

func title() -> void:
	var s := _open("title")
	var gr := GradientTexture2D.new()
	gr.gradient = Gradient.new()
	gr.gradient.colors = PackedColorArray([Color(0.02, 0.015, 0.04, 0.9), Color(0.02, 0.015, 0.04, 0.0)])
	var shade := TextureRect.new()
	shade.texture = gr
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_right = 0.5
	shade.anchor_bottom = 1.0
	s.add_child(shade)
	var v := _column(s, 0.055, 0.10, 0.5, 6)
	var a := _label("DEAD AIR", 150, Color("fff0d0"), true)
	a.add_theme_constant_override("outline_size", 26)
	a.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.03, 0.9))
	v.add_child(a)
	var b := _label("S W I T C H B O A R D", 50, Color("ff8a48"), true)
	b.add_theme_constant_override("outline_size", 16)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.03, 0.9))
	v.add_child(b)
	var t := _label("Some of the voices on the line are people.", 32, Color("cfd8f0"))
	t.add_theme_constant_override("outline_size", 10)
	t.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	v.add_child(t)
	var w := _column(s, 0.055, 0.53, 0.28, 14)
	if has_save:
		w.add_child(_button("CONTINUE: NIGHT 2", "continue", 32, Vector2(420, 78)))
	w.add_child(_button("START THE SHIFT", "new", 32, Vector2(420, 78)))
	w.add_child(_button("HOW TO PLAY", "help", 32, Vector2(420, 78)))
	if not OS.has_feature("mobile"):
		w.add_child(_button("QUIT", "quit", 32, Vector2(420, 78)))
	var f := _label("Demo: Nights 1 and 2. Headphones recommended.", 24, Color("a9b4cc"))
	f.add_theme_constant_override("outline_size", 8)
	f.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	f.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	f.offset_left = 106
	f.offset_top = -60
	s.add_child(f)

func _paper_panel(s: Control, w: float, h: float, rot := 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	var st := _box(PAPER, 4, 0)
	st.shadow_color = Color(0, 0, 0, 0.6)
	st.shadow_size = 24
	st.content_margin_left = 48
	st.content_margin_right = 48
	st.content_margin_top = 34
	st.content_margin_bottom = 34
	p.add_theme_stylebox_override("panel", st)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -w / 2
	p.offset_right = w / 2
	p.offset_top = -h / 2
	p.offset_bottom = h / 2
	p.rotation = rot
	p.pivot_offset = Vector2(w, h) / 2
	s.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v

func help() -> void:
	var s := _open("help", 0.6)
	var v := _paper_panel(s, 1420, 900)
	v.add_child(_label("NIGHT OPERATOR'S CARD", 48, INK, true))
	for r in [
		["Answer", "Tap a blinking line."],
		["Find them", "Get their marker number, find it on the map (tap the map). Its color is the tower."],
		["Patch", "Drag the line's plug to that tower's jack. Or tap the line, then the jack."],
		["Doubt them", "SAY AGAIN: the living rephrase, the dead repeat. WHAT DO YOU SEE: check it against the radar."],
		["Watch", "Scope: a pulse, and only one of it. Compass: steady. Ledger: signed out, not already home."],
		["Tape", "REC, then PLAY at half speed. Listen underneath the voice."],
		["Cut", "Pull the red lever. Phantoms only."],
		["Stay warm", "The dish clears the line but steals heat. Cold hands patch slowly. Too cold and you stop."],
		["Breakers", "Turn left. Reset whatever is buzzing or dark. Blown ones eat a fuse."],
		["The door", "Every bad patch brings it closer. Turn right for the flares."]]:
		var h := HBoxContainer.new()
		var k := _label(r[0], 29, RED, true)
		k.custom_minimum_size.x = 210
		h.add_child(k)
		var d := _label(r[1], 27, INK)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(d)
		v.add_child(h)
	v.add_child(_button("GOT IT", "help_close", 32, Vector2(300, 72), true))

func pause() -> void:
	var s := _open("pause", 0.65)
	var v := _paper_panel(s, 640, 700)
	v.add_child(_label("ON HOLD", 54, INK, true))
	v.add_child(_button("BACK TO THE BOARD", "resume", 32, Vector2(0, 80), true))
	v.add_child(_button("HOW TO PLAY", "help", 32, Vector2(0, 80), true))
	v.add_child(_button("SUBTITLES: " + ("ON" if subtitles else "OFF"), "subs", 32, Vector2(0, 80), true))
	v.add_child(_button("VOLUME: %d%%" % int(round(volume * 100)), "vol", 32, Vector2(0, 80), true))
	v.add_child(_button("LEAVE THE SHIFT", "menu", 32, Vector2(0, 80), true))

func dawn() -> void:
	var s := _open("dawn", 0.35)
	var last: bool = sim.night >= Rules.NIGHTS
	var v := _paper_panel(s, 1500, 880)
	var head := HBoxContainer.new()
	var hl := _label("PAY SLIP    NIGHT %d" % sim.night, 46, INK, true)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(_label("ON HAND  $%d" % sim.money, 42, RED, true))
	v.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 46)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var a := VBoxContainer.new()
	a.custom_minimum_size.x = 520
	a.add_theme_constant_override("separation", 12)
	cols.add_child(a)
	for r in sim.pay_lines:
		var h := HBoxContainer.new()
		var tot: bool = r.label == "Hazard pay"
		var l := _label(r.label + ("  x%d" % r.n if r.n > 0 else ""), 34 if tot else 29, INK, tot)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(_label(("-$%d" % -r.pay) if r.pay < 0 else "$%d" % r.pay, 34 if tot else 29, RED if r.pay < 0 else Color("2f6a3a"), true))
		if tot:
			a.add_child(HSeparator.new())
		a.add_child(h)
	if sim.stats.let_in > 0:
		a.add_child(_label("Phantoms put through: %d" % sim.stats.let_in, 29, RED, true))
	a.add_child(HSeparator.new())
	a.add_child(_label("Fuel %d%%     Fuses %d     Flares %d" % [int(sim.fuel), sim.fuses, sim.flares], 29, INK, true))
	if sim.logs_found[sim.night - 1]:
		a.add_child(_label("Mercer's log recovered.", 27, Color("3b4f86")))
	else:
		a.add_child(_label("There was something at %.1f on the dial." % float(sim.world.data.logs[sim.night - 1].freq), 27, Color("3b4f86")))
	var b := VBoxContainer.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("separation", 7)
	cols.add_child(b)
	if last:
		var t := _label("The storm breaks, a little. Five more nights are on the schedule.\n\nThis is the end of the demo.", 34, INK)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_child(t)
	else:
		b.add_child(_label("STORES", 32, INK, true))
		for it in Rules.SHOP:
			var own: bool = not it.stock and sim.upgrades.has(it.id)
			var bt := _button("", "buy_" + it.id, 25, Vector2(0, 62), true)
			bt.text = "%s   %s" % [it.name, "OWNED" if own else "$%d" % it.cost]
			bt.tooltip_text = it.note
			bt.disabled = own or sim.money < it.cost or (it.id == "diesel" and sim.fuel >= 100.0)
			bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var n := _label(it.note, 22, Color("5a5048"))
			n.set_anchors_preset(Control.PRESET_FULL_RECT)
			n.offset_right = -22
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bt.add_child(n)
			b.add_child(bt)
	v.add_child(_button("SIGN OFF" if last else "START NIGHT 2", "next", 34, Vector2(0, 78), true))

func over() -> void:
	var s := _open("over", 0.72)
	var txt := {
		"frozen": ["YOU STOPPED SHIVERING", "They find the cabin at noon. The board is still lit. Your hand is still on line three."],
		"taken": ["IT CAME IN", "Every wrong patch was a step on the stairs. The last one was yours."],
		"relieved": ["RELIEVED OF DUTY", "Hal Mercer clocks in at 5:41 AM. The county has a new missing operator to sign out in the ledger."],
		"dawn": ["END OF SHIFT", "You walked out into a pink morning and did not look at the chair."],
		"true": ["YOU HEARD HIM", "Two logs, one warning. Mercer kept that line shut for a year from the wrong side of the door. Tonight you did it for him."],
	}
	var e: Array = txt[sim.ending]
	var v := _column(s, 0.14, 0.22, 0.86, 20)
	var h := _label(e[0], 92, Color("ff6a4a") if sim.ending in ["frozen", "taken", "relieved"] else Color("ffd9a0"), true)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var d := _label(e[1], 36, Color("dfe6f4"))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	var t: Dictionary = sim.totals
	var st := _label("Brought home %d     Dead lines cut %d     Lost %d     Put through %d" % [t.saved, t.clean, t.lost + t.misroute, t.let_in], 32, AMBER, true)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(st)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 24)
	v.add_child(hb)
	if sim.phase == "over":
		hb.add_child(_button("TRY THE NIGHT AGAIN", "retry", 32, Vector2(420, 84)))
	hb.add_child(_button("MAIN MENU", "menu", 32, Vector2(420, 84)))
