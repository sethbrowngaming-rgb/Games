extends Control
## Harbor screens: title, contracts, rig & cargo, upgrades, logbook, payout, failure, pause.
## Built from real Control nodes so mouse and touch both work.

const Rules = preload("res://scripts/rules.gd")

signal start_pressed
signal continue_pressed
signal depart_pressed
signal resume_pressed
signal quit_title_pressed
signal recover_pressed
signal result_continue_pressed
signal assist_toggled(on: bool)
signal new_game_pressed

const INK := Color(0.05, 0.09, 0.13, 0.93)
const INK2 := Color(0.09, 0.15, 0.21, 0.96)
const BRASS := Color(0.90, 0.72, 0.30)
const PARCH := Color(0.97, 0.92, 0.80)
const DIM := Color(0.70, 0.72, 0.70)
const GOOD := Color(0.48, 0.88, 0.52)
const WARN := Color(1.0, 0.78, 0.30)
const BAD := Color(1.0, 0.40, 0.32)
const SEA := Color(0.30, 0.78, 0.86)

var sim = null
var screen: String = "none"      # none | title | port | result | failed | pause
var tab: int = 0
var selected_crate: int = -1
var has_save: bool = false
var root: Control
var theme_main: Theme
var _dirty: bool = true
var _last_sig: String = ""
var touch_ui: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_theme()
	theme = theme_main
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _sb(col: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 10, pad: int = 10) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s

func _make_theme() -> void:
	theme_main = Theme.new()
	theme_main.set_stylebox("normal", "Button", _sb(Color(0.14, 0.24, 0.32, 0.95), Color(0.55, 0.62, 0.66, 0.7), 1, 9, 14))
	theme_main.set_stylebox("hover", "Button", _sb(Color(0.20, 0.34, 0.44, 0.98), BRASS, 2, 9, 14))
	theme_main.set_stylebox("pressed", "Button", _sb(Color(0.10, 0.18, 0.24, 1.0), BRASS, 2, 9, 14))
	theme_main.set_stylebox("disabled", "Button", _sb(Color(0.10, 0.14, 0.18, 0.7), Color(0.3, 0.33, 0.35, 0.5), 1, 9, 14))
	theme_main.set_stylebox("focus", "Button", _sb(Color(0, 0, 0, 0), BRASS, 2, 9, 14))
	theme_main.set_color("font_color", "Button", PARCH)
	theme_main.set_color("font_hover_color", "Button", Color.WHITE)
	theme_main.set_color("font_disabled_color", "Button", Color(0.5, 0.52, 0.52))
	theme_main.set_font_size("font_size", "Button", 22)
	theme_main.set_color("font_color", "Label", PARCH)
	theme_main.set_font_size("font_size", "Label", 20)
	theme_main.set_stylebox("panel", "PanelContainer", _sb(INK, Color(0.45, 0.52, 0.56, 0.7), 2, 14, 16))

func _label(txt: String, size: int = 20, col: Color = PARCH, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

func _wrap_label(txt: String, size: int = 18, col: Color = DIM) -> Label:
	var l: Label = _label(txt, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	return l

func _button(txt: String, cb: Callable, min_size: Vector2 = Vector2(0, 52), size: int = 22) -> Button:
	var b: Button = Button.new()
	b.text = txt
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b

func _card(col: Color = INK2, border: Color = Color(0.45, 0.52, 0.56, 0.6)) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(col, border, 1, 12, 14))
	return p

func _clear() -> void:
	for ch in root.get_children():
		ch.queue_free()

func show_screen(name: String) -> void:
	screen = name
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE if name == "none" else Control.MOUSE_FILTER_PASS
	mouse_filter = Control.MOUSE_FILTER_IGNORE if name == "none" else Control.MOUSE_FILTER_PASS
	_dirty = true
	_last_sig = ""
	rebuild()

func mark_dirty() -> void:
	_dirty = true

func _process(_dt: float) -> void:
	if screen == "port":
		var sg: String = _sig()
		if sg != _last_sig:
			_last_sig = sg
			rebuild()
	elif _dirty:
		rebuild()

func _sig() -> String:
	var s: String = "%d|%d|%d|%d|%d|%d|" % [tab, sim.brass, sim.scrap, sim.contracts.size(), sim.offers.size(), selected_crate]
	s += "%d|%d|%d|" % [int(sim.hull), sim.patch_kits, sim.flares]
	for cr in sim.crates:
		s += "%d," % int(cr["slot"])
	s += str(sim.upgrades.size())
	return s

func rebuild() -> void:
	_dirty = false
	_clear()
	if sim == null:
		return
	match screen:
		"title":
			_build_title()
		"port":
			_build_port()
		"result":
			_build_result()
		"failed":
			_build_failed()
		"pause":
			_build_pause()

# ------------------------------------------------------------------ title

func _build_title() -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.06, 0.10, 0.16)
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad: Gradient = Gradient.new()
	grad.colors = PackedColorArray([Color(0.02, 0.07, 0.12, 0.80), Color(0.02, 0.07, 0.12, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex: GradientTexture2D = GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.0, 0.0)
	gtex.fill_to = Vector2(1.0, 0.0)
	gtex.width = 256
	gtex.height = 4
	var gr: TextureRect = TextureRect.new()
	gr.texture = gtex
	gr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gr.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(gr)
	gr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gr.anchor_right = 0.62
	gr.offset_right = 0.0
	gr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: VBoxContainer = VBoxContainer.new()
	box.position = Vector2(110, 230)
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 12)
	root.add_child(box)
	box.add_child(_label("TIDEBREAK", 96, PARCH))
	var sub: Label = _label("COURIER", 74, BRASS)
	box.add_child(sub)
	box.add_child(_label("Deliver the mail. Trim the sail. Mind the squalls.", 24, SEA))
	var sp: Control = Control.new()
	sp.custom_minimum_size = Vector2(0, 26)
	box.add_child(sp)
	if has_save:
		box.add_child(_button("Continue Voyage", func(): continue_pressed.emit(), Vector2(440, 62), 26))
		box.add_child(_button("New Game", func(): new_game_pressed.emit(), Vector2(440, 52)))
	else:
		box.add_child(_button("Start Delivering", func(): start_pressed.emit(), Vector2(440, 62), 26))
	var assist: Button = _button("Auto-Trim Assist:  %s" % ("ON" if sim.assist else "OFF"), func():
		assist_toggled.emit(not sim.assist), Vector2(440, 48), 20)
	box.add_child(assist)
	var info: PanelContainer = _card()
	var iv: VBoxContainer = VBoxContainer.new()
	info.add_child(iv)
	iv.add_child(_label("CONTROLS", 17, BRASS))
	if touch_ui:
		iv.add_child(_label("Drag left side: steer the wheel", 17, PARCH))
		iv.add_child(_label("Drag right side: trim the sail", 17, PARCH))
		iv.add_child(_label("Tap the round buttons: pump, patch, flare, winch", 17, PARCH))
	else:
		iv.add_child(_label("A / D  rudder        Q / E  trim sail", 17, PARCH))
		iv.add_child(_label("P  pump   X  patch   F  flare   G  winch   Z / C  ballast", 17, PARCH))
		iv.add_child(_label("Esc  pause", 17, PARCH))
	box.add_child(info)
	box.add_child(_label("Free demo: Sector 1, Gull's Crest Lagoon.   Full game: $4.99", 16, DIM))

# ------------------------------------------------------------------ port

func _build_port() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(30, 24)
	panel.custom_minimum_size = Vector2(840, 1020)
	panel.size = Vector2(840, 1020)
	root.add_child(panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	# header
	var head: HBoxContainer = HBoxContainer.new()
	v.add_child(head)
	var pname: VBoxContainer = VBoxContainer.new()
	pname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pname.add_child(_label(sim.port()["name"], 40, PARCH))
	pname.add_child(_label(Rules.PORTS[sim.port_id]["tag"], 18, SEA))
	head.add_child(pname)
	var res: VBoxContainer = VBoxContainer.new()
	res.add_child(_label("%d  Shell-Brass" % sim.brass, 26, BRASS, HORIZONTAL_ALIGNMENT_RIGHT))
	res.add_child(_label("%d  Salvage Scrap" % sim.scrap, 20, PARCH, HORIZONTAL_ALIGNMENT_RIGHT))
	head.add_child(res)
	# tabs
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	var names: Array = ["Contracts", "Rig & Cargo", "Upgrades", "Logbook"]
	for i in range(names.size()):
		var tb: Button = _button(names[i], func():
			tab = i
			selected_crate = -1
			mark_dirty(), Vector2(0, 46), 20)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == tab:
			tb.add_theme_stylebox_override("normal", _sb(Color(0.52, 0.40, 0.14, 0.95), BRASS, 2, 9, 14))
			tb.add_theme_stylebox_override("hover", _sb(Color(0.58, 0.45, 0.16, 0.95), BRASS, 2, 9, 14))
		tabs.add_child(tb)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body: VBoxContainer = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	match tab:
		0:
			_tab_contracts(body)
		1:
			_tab_rig(body)
		2:
			_tab_upgrades(body)
		3:
			_tab_log(body)
	# footer
	var foot: VBoxContainer = VBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	v.add_child(foot)
	var nx: Dictionary = Rules.SEASONS[int(Rules.SEASON_ORDER[sim.voyages_done % Rules.SEASON_ORDER.size()])]
	foot.add_child(_label("Forecast: %s  |  wind %.0f kn" % [nx["name"], float(nx["spd"]) * 1.94], 19, SEA))
	var dep: Button = _button("SET SAIL", func(): depart_pressed.emit(), Vector2(0, 66), 30)
	dep.disabled = sim.contracts.is_empty()
	dep.add_theme_stylebox_override("normal", _sb(Color(0.70, 0.30, 0.18, 0.98), BRASS, 2, 11, 14))
	dep.add_theme_stylebox_override("hover", _sb(Color(0.82, 0.38, 0.22, 1.0), Color.WHITE, 2, 11, 14))
	foot.add_child(dep)
	if sim.contracts.is_empty():
		foot.add_child(_label("Accept at least one contract to set sail.", 16, WARN))

func _cargo_line(c: Dictionary) -> String:
	var info: Dictionary = Rules.CARGO[c["kind"]]
	return "%dx %s" % [int(c["count"]), info["name"]]

func _frag_text(kind: String) -> String:
	var f: float = float(Rules.CARGO[kind]["frag"])
	if f >= 0.9:
		return "very fragile"
	if f >= 0.6:
		return "fragile"
	if f >= 0.4:
		return "sturdy"
	return "rugged"

func _tab_contracts(body: VBoxContainer) -> void:
	body.add_child(_label("ON BOARD  (%d / 3 contracts)" % sim.contracts.size(), 17, BRASS))
	if sim.contracts.is_empty():
		body.add_child(_wrap_label("Nothing aboard. Take a job from the board below.", 18))
	for c in sim.contracts:
		body.add_child(_contract_card(c, true))
	body.add_child(_label("JOB BOARD", 17, BRASS))
	if sim.offers.is_empty():
		body.add_child(_wrap_label("No jobs posted here right now.", 18))
	for i in range(sim.offers.size()):
		body.add_child(_contract_card(sim.offers[i], false, i))

func _contract_card(c: Dictionary, accepted: bool, idx: int = -1) -> PanelContainer:
	var card: PanelContainer = _card(Color(0.10, 0.20, 0.24, 0.96) if accepted else INK2, BRASS if bool(c["main"]) else Color(0.45, 0.52, 0.56, 0.6))
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var chip: ColorRect = ColorRect.new()
	chip.color = Rules.CARGO[c["kind"]]["color"]
	chip.custom_minimum_size = Vector2(12, 74)
	h.add_child(chip)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title: String = _cargo_line(c)
	if bool(c["main"]):
		title += "   [BEACON LENSES]"
	info.add_child(_label(title, 22, PARCH))
	var to_n: String = Rules.PORTS[c["to"]]["name"]
	info.add_child(_label("to %s  |  %d m  |  %s  |  %d s window" % [to_n, int(c["dist"]), _frag_text(c["kind"]), int(c["window"])], 16, DIM))
	var mult: float = float(c.get("mult", 1.0))
	var extra: String = "Pays about %d brass" % int(c["pay"])
	if mult > 1.01:
		extra += "   |   port demand x%.1f" % mult
	info.add_child(_label(extra, 17, BRASS))
	h.add_child(info)
	if accepted:
		var cid: int = int(c["id"])
		h.add_child(_button("Drop", func():
			sim.drop_contract(cid)
			mark_dirty(), Vector2(96, 48), 18))
	else:
		var ok: bool = sim.contracts.size() < 3 and sim.crates.size() + int(c["count"]) <= sim._slots_unlocked()
		var b: Button = _button("Accept", func():
			sim.accept_offer(idx)
			mark_dirty(), Vector2(116, 48), 20)
		b.disabled = not ok
		h.add_child(b)
	return card

func _tab_rig(body: VBoxContainer) -> void:
	body.add_child(_label("CARGO HOLD  (from above, bow at the top)", 17, BRASS))
	var big: bool = sim.has_up("big_bay")
	var levels: int = 2 if big else 1
	var grid_row: HBoxContainer = HBoxContainer.new()
	grid_row.add_theme_constant_override("separation", 22)
	body.add_child(grid_row)
	for lvl in range(levels):
		var col: VBoxContainer = VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.add_child(_label("Lower deck" if lvl == 0 else "Upper stack", 15, DIM))
		var g: GridContainer = GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		for row in range(3):
			for side in range(2):
				var slot: int = lvl * 6 + row * 2 + side
				g.add_child(_slot_button(slot))
		col.add_child(g)
		grid_row.add_child(col)
	var helper: VBoxContainer = VBoxContainer.new()
	helper.add_theme_constant_override("separation", 8)
	helper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helper.add_child(_wrap_label("Tap a crate, then an empty slot to move it. Tap it twice to lift it out. Heavy low and central keeps her steady.", 16))
	helper.add_child(_button("Auto-Stow", func():
		sim.auto_stow()
		selected_crate = -1
		mark_dirty(), Vector2(0, 46), 20))
	grid_row.add_child(helper)
	# stability read-out
	body.add_child(_label("STABILITY", 17, BRASS))
	body.add_child(_bias_row("Lean  port | starboard", sim.lat_bias, 0.4))
	body.add_child(_bias_row("Trim  stern | bow", sim.long_bias, 0.5))
	var cog: float = clampf(sim.cog_h / 0.9, 0.0, 1.0)
	body.add_child(_meter_row("Center of gravity height", cog, GOOD if cog < 0.4 else (WARN if cog < 0.7 else BAD)))
	# ballast
	var bl: VBoxContainer = VBoxContainer.new()
	var bl_lbl: Label = _label("Ballast: %d%%   (heavier = steadier in gusts, slower)" % int(sim.ballast * 100.0), 18, PARCH)
	bl.add_child(bl_lbl)
	var sl: HSlider = HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = sim.ballast
	sl.custom_minimum_size = Vector2(0, 30)
	sl.value_changed.connect(func(val: float):
		sim.set_ballast(val)
		bl_lbl.text = "Ballast: %d%%   (heavier = steadier in gusts, slower)" % int(val * 100.0))
	bl.add_child(sl)
	body.add_child(bl)
	# repairs and supplies
	var rep: HBoxContainer = HBoxContainer.new()
	rep.add_theme_constant_override("separation", 10)
	body.add_child(rep)
	var cost: int = sim.repair_cost()
	var rb: Button = _button("Repair hull  (%d brass)" % cost if cost > 0 else "Hull sound", func():
		sim.repair_hull()
		mark_dirty(), Vector2(0, 50), 19)
	rb.disabled = cost <= 0 or sim.brass < cost
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep.add_child(rb)
	var sb: Button = _button("Restock kits and flares  (20 brass)", func():
		sim.buy_supplies()
		mark_dirty(), Vector2(0, 50), 19)
	sb.disabled = sim.brass < 20 or (sim.patch_kits >= 5 and sim.flares >= sim.flares_max())
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep.add_child(sb)
	body.add_child(_label("Hull %d%%   |   Patch kits %d   |   Flares %d / %d" % [int(sim.hull), sim.patch_kits, sim.flares, sim.flares_max()], 16, DIM))

func _slot_button(slot: int) -> Button:
	var b: Button = Button.new()
	b.custom_minimum_size = Vector2(150, 70)
	b.focus_mode = Control.FOCUS_NONE
	var owner_i: int = sim.slot_owner(slot)
	var unlocked: bool = slot < sim._slots_unlocked()
	b.add_theme_font_size_override("font_size", 16)
	if not unlocked:
		b.text = "locked"
		b.disabled = true
	elif owner_i >= 0:
		var cr: Dictionary = sim.crates[owner_i]
		var nm: String = String(Rules.CARGO[cr["kind"]]["name"])
		b.text = "%s\n%d%%" % [nm, int(cr["integ"])]
		var base: Color = Rules.CARGO[cr["kind"]]["color"]
		var sel: bool = owner_i == selected_crate
		b.add_theme_stylebox_override("normal", _sb(base.darkened(0.55), BRASS if sel else base, 3 if sel else 1, 9, 8))
		b.add_theme_stylebox_override("hover", _sb(base.darkened(0.40), BRASS, 2, 9, 8))
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func():
			if selected_crate == owner_i:
				sim.move_crate(owner_i, -1)
				selected_crate = -1
			else:
				selected_crate = owner_i
			mark_dirty())
	else:
		b.text = "%s\nempty" % Rules.SLOT_NAMES[slot]
		b.disabled = not sim.slot_allowed(slot)
		b.pressed.connect(func():
			if selected_crate >= 0:
				sim.move_crate(selected_crate, slot)
				selected_crate = -1
			mark_dirty())
	return b

func _bias_row(title: String, v: float, span: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_child(_label(title, 16, DIM))
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(0, 18)
	var back: ColorRect = ColorRect.new()
	back.color = Color(0, 0, 0, 0.5)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(back)
	var mid: ColorRect = ColorRect.new()
	mid.color = Color(1, 1, 1, 0.4)
	mid.set_anchors_preset(Control.PRESET_CENTER)
	mid.custom_minimum_size = Vector2(2, 18)
	mid.size = Vector2(2, 18)
	mid.position = Vector2(380, 0)
	holder.add_child(mid)
	var f: float = clampf(v / span, -1.0, 1.0)
	var pip: ColorRect = ColorRect.new()
	pip.color = GOOD if absf(f) < 0.45 else (WARN if absf(f) < 0.8 else BAD)
	pip.size = Vector2(14, 18)
	pip.position = Vector2(380.0 + f * 370.0 - 7.0, 0)
	holder.add_child(pip)
	box.add_child(holder)
	return box

func _meter_row(title: String, f: float, col: Color) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_child(_label(title, 16, DIM))
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(0, 18)
	var back: ColorRect = ColorRect.new()
	back.color = Color(0, 0, 0, 0.5)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(back)
	var fill: ColorRect = ColorRect.new()
	fill.color = col
	fill.size = Vector2(760.0 * clampf(f, 0.0, 1.0), 18)
	holder.add_child(fill)
	box.add_child(holder)
	return box

func _tab_upgrades(body: VBoxContainer) -> void:
	body.add_child(_label("SKIFF WORKSHOP", 17, BRASS))
	for id in Rules.UPGRADES.keys():
		var u: Dictionary = Rules.UPGRADES[id]
		var owned: bool = sim.has_up(id)
		var card: PanelContainer = _card(Color(0.10, 0.20, 0.24, 0.96) if owned else INK2)
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		card.add_child(h)
		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label(String(u["name"]), 20, PARCH))
		info.add_child(_wrap_label(String(u["desc"]), 15, DIM))
		var price: String = "%d brass" % int(u["brass"])
		if int(u["scrap"]) > 0:
			price += " + %d scrap" % int(u["scrap"])
		info.add_child(_label(price, 16, BRASS if sim.can_afford(id) or owned else BAD))
		h.add_child(info)
		var b: Button = _button("Owned" if owned else "Buy", func():
			sim.buy_upgrade(id)
			mark_dirty(), Vector2(110, 48), 19)
		b.disabled = owned or not sim.can_afford(id)
		h.add_child(b)
		body.add_child(card)

func _tab_log(body: VBoxContainer) -> void:
	body.add_child(_label("CAPTAIN'S LOGBOOK", 17, BRASS))
	body.add_child(_label("Deliveries: %d     Voyages: %d" % [int(sim.logbook["deliveries"]), sim.voyages_done], 20, PARCH))
	body.add_child(_label("Outer Reef beacons lit: %d / 5" % sim.beacons_lit, 20, GOOD if sim.beacons_lit > 0 else DIM))
	body.add_child(_label("Ports visited: %d / 3" % sim.logbook["islands"].size(), 18, PARCH))
	body.add_child(_label("BEST TIMES", 17, BRASS))
	if sim.logbook["best"].is_empty():
		body.add_child(_wrap_label("No runs logged yet.", 17))
	for key in sim.logbook["best"].keys():
		var parts: PackedStringArray = String(key).split(">")
		var a: String = Rules.PORTS[parts[0]]["name"]
		var b: String = Rules.PORTS[parts[1]]["name"]
		var tt: float = float(sim.logbook["best"][key])
		body.add_child(_label("%s to %s:  %d:%02d" % [a, b, int(tt) / 60, int(tt) % 60], 18, PARCH))
	body.add_child(_label("CAPTAIN'S TIP", 17, BRASS))
	body.add_child(_wrap_label(String(Rules.TIPS[(sim.voyages_done + sim.contracts.size()) % Rules.TIPS.size()]), 18, PARCH))

# ------------------------------------------------------------------ result / failed / pause

func _center_panel(w: float, h: float) -> VBoxContainer:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.03, 0.06, 0.45)
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(w, h)
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	return v

func _build_result() -> void:
	var r: Dictionary = sim.last_result
	var v: VBoxContainer = _center_panel(820, 700)
	v.add_child(_label("MAIL DELIVERED", 44, BRASS, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_label("Moored at %s" % sim.port()["name"], 22, SEA, HORIZONTAL_ALIGNMENT_CENTER))
	for it in r.get("items", []):
		var card: PanelContainer = _card()
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		card.add_child(h)
		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label("%dx %s" % [int(it["count"]), Rules.CARGO[it["kind"]]["name"]], 22, PARCH))
		if bool(it["destroyed"]):
			info.add_child(_label("Cargo destroyed. No pay.", 17, BAD))
		else:
			info.add_child(_label("Condition %d%%   |   %d:%02d of %d:%02d" % [int(float(it["cond"]) * 100.0), int(it["used"]) / 60, int(it["used"]) % 60, int(it["window"]) / 60, int(it["window"]) % 60], 16, DIM))
		h.add_child(info)
		var rank: String = String(it["rank"])
		var rc: Color = GOOD if rank == "S" or rank == "A" else (WARN if rank == "B" else BAD)
		h.add_child(_label(rank, 54, rc, HORIZONTAL_ALIGNMENT_CENTER))
		h.add_child(_label("+%d" % int(it["pay"]), 30, BRASS, HORIZONTAL_ALIGNMENT_RIGHT))
		v.add_child(card)
	if bool(r.get("smooth", false)):
		v.add_child(_label("Gentle docking: +10% pay", 19, GOOD, HORIZONTAL_ALIGNMENT_CENTER))
	if int(r.get("chain", 0)) > 0:
		v.add_child(_label("Best gust chain: x%d" % int(r["chain"]), 18, SEA, HORIZONTAL_ALIGNMENT_CENTER))
	if int(r.get("scrap", 0)) > 0:
		v.add_child(_label("Salvage scrap banked: %d" % int(r["scrap"]), 18, PARCH, HORIZONTAL_ALIGNMENT_CENTER))
	if int(r.get("leeches", 0)) > 0:
		v.add_child(_label("Scraped off %d barnacle leech%s" % [int(r["leeches"]), "" if int(r["leeches"]) == 1 else "es"], 17, DIM, HORIZONTAL_ALIGNMENT_CENTER))
	if bool(r.get("beacon", false)):
		v.add_child(_label("The Highspire beacon is lit: 1 / 5", 24, WARN, HORIZONTAL_ALIGNMENT_CENTER))
	var tot: Label = _label("Total  +%d brass" % int(r.get("total", 0)), 34, BRASS, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(tot)
	v.add_child(_button("Continue", func(): result_continue_pressed.emit(), Vector2(0, 62), 26))

func _build_failed() -> void:
	var v: VBoxContainer = _center_panel(720, 380)
	v.add_child(_label("SKIFF LOST", 52, BAD, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_label("The skiff %s." % sim.fail_reason, 24, PARCH, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_wrap_label("A salvage cutter tows you back to %s. The cargo is gone and the hull needs work, but the sea is patient." % sim.world["ports"][sim.origin_port]["name"], 19, DIM))
	v.add_child(_button("Back to the harbor", func(): recover_pressed.emit(), Vector2(0, 62), 26))

func _build_pause() -> void:
	var v: VBoxContainer = _center_panel(520, 430)
	v.add_child(_label("PAUSED", 48, PARCH, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_button("Resume", func(): resume_pressed.emit(), Vector2(0, 60), 26))
	v.add_child(_button("Auto-Trim Assist:  %s" % ("ON" if sim.assist else "OFF"), func():
		assist_toggled.emit(not sim.assist)
		mark_dirty(), Vector2(0, 52), 21))
	v.add_child(_button("Quit to title", func(): quit_title_pressed.emit(), Vector2(0, 52), 21))
	v.add_child(_wrap_label(String(Rules.TIPS[int(Time.get_ticks_msec() / 6000) % Rules.TIPS.size()]), 17, DIM))
