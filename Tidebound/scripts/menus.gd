class_name Menus
extends Control
## Every menu screen (title, settings, how to play, pause, harbor, win), built from plain Controls in code.
## It never touches the game directly: it mutates the shared `settings` dictionary, calls the harbor functions on
## the Sim it was handed, and emits `action(name)` for everything else.

signal action(name: String)

const BRASS := Color(0.90, 0.70, 0.32)
const CREAM := Color(0.97, 0.93, 0.84)

var settings: Dictionary = {}
var sim: Sim
var has_save := false
var title_note := ""
var screen := ""
var back_to := "title"
var harbor_message := ""
var touch_ui := false

var _root: Control
var _dim: ColorRect


func _ready() -> void:
	theme = make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	visible = false


static func _sb(bg: Color, edge: Color, width: int = 2, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	th.set_stylebox("normal", "Button", _sb(Color(0.08, 0.14, 0.18, 0.92), Color(0.9, 0.7, 0.32, 0.6)))
	th.set_stylebox("hover", "Button", _sb(Color(0.16, 0.26, 0.30, 0.95), Color(1.0, 0.85, 0.5, 0.95)))
	th.set_stylebox("pressed", "Button", _sb(Color(0.50, 0.36, 0.14, 0.95), Color(1.0, 0.9, 0.6, 1.0)))
	th.set_stylebox("focus", "Button", _sb(Color(0, 0, 0, 0), Color(1.0, 0.95, 0.7, 1.0), 3))
	th.set_stylebox("disabled", "Button", _sb(Color(0.07, 0.09, 0.11, 0.8), Color(0.4, 0.42, 0.45, 0.5)))
	th.set_color("font_color", "Button", Color(0.97, 0.93, 0.84))
	th.set_color("font_hover_color", "Button", Color(1, 1, 1))
	th.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	th.set_color("font_disabled_color", "Button", Color(0.5, 0.52, 0.55))
	var p := _sb(Color(0.03, 0.06, 0.09, 0.95), Color(0.9, 0.7, 0.32, 0.8), 2, 8)
	p.content_margin_left = 26
	p.content_margin_right = 26
	p.content_margin_top = 20
	p.content_margin_bottom = 20
	th.set_stylebox("panel", "PanelContainer", p)
	th.set_color("font_color", "Label", Color(0.93, 0.95, 0.98))
	return th


# ------------------------------------------------------------------------------------------------
#  builders
# ------------------------------------------------------------------------------------------------

func _clear() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()


func _label(text: String, size: int = 20, col: Color = Color(0.93, 0.95, 0.98), align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _btn(text: String, cb: Callable, disabled: bool = false, min_w: float = 320.0) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(min_w, 52.0 if touch_ui else 44.0)
	b.pressed.connect(cb)
	return b


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _center_box(panel: bool = true, sep: int = 8) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", sep)
	if panel:
		var pc := PanelContainer.new()
		cc.add_child(pc)
		pc.add_child(vb)
	else:
		cc.add_child(vb)
	return vb


func _focus_first(vb: Control) -> void:
	for c in vb.find_children("*", "Button", true, false):
		if not (c as Button).disabled:
			(c as Button).call_deferred("grab_focus")
			return


func _open_howto(from: String) -> void:
	back_to = from
	show_howto()


func _open_settings(from: String) -> void:
	back_to = from
	show_settings()


func is_open() -> bool:
	return visible


func close() -> void:
	visible = false
	screen = ""
	_clear()


func handle_cancel() -> bool:
	## Escape / back. Returns true when the menu consumed it.
	if not visible:
		return false
	match screen:
		"settings", "howto":
			if back_to == "pause":
				show_pause()
			else:
				show_title()
			return true
		"pause":
			action.emit("resume")
			return true
		"harbor":
			action.emit("undock")
			return true
		"win":
			action.emit("keep_exploring")
			return true
	return true


# ------------------------------------------------------------------------------------------------
#  title
# ------------------------------------------------------------------------------------------------

func show_title() -> void:
	screen = "title"
	visible = true
	_dim.color = Color(0.0, 0.02, 0.05, 0.38)
	_clear()
	var vb := _center_box(false, 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := _label("TIDEBOUND", 78, BRASS, HORIZONTAL_ALIGNMENT_CENTER)
	t.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.08))
	t.add_theme_constant_override("outline_size", 14)
	vb.add_child(t)
	var st := _label("The Salt-Glass Archivist", 30, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	st.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.08))
	st.add_theme_constant_override("outline_size", 8)
	vb.add_child(st)
	vb.add_child(_label("playable demo  -  recover the first Astrolabe Lens", 16, Color(0.75, 0.88, 0.95), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_spacer(18))
	if has_save:
		vb.add_child(_btn("Continue", func(): action.emit("continue")))
	vb.add_child(_btn("New Game", func(): action.emit("new_game")))
	vb.add_child(_btn("How to Play", func(): _open_howto("title")))
	vb.add_child(_btn("Settings", func(): _open_settings("title")))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		vb.add_child(_btn("Quit", func(): action.emit("quit_app")))
	if title_note != "":
		vb.add_child(_spacer(6))
		vb.add_child(_label(title_note, 15, Color(1.0, 0.8, 0.5), HORIZONTAL_ALIGNMENT_CENTER))
	_focus_first(vb)


# ------------------------------------------------------------------------------------------------
#  settings
# ------------------------------------------------------------------------------------------------

func show_settings() -> void:
	screen = "settings"
	visible = true
	_dim.color = Color(0.0, 0.02, 0.05, 0.6)
	_clear()
	var vb := _center_box(true, 10)
	vb.add_child(_label("SETTINGS", 30, BRASS, HORIZONTAL_ALIGNMENT_CENTER))
	var in_game := sim != null and back_to == "pause"

	var b_cycle := _btn("", func(): pass, in_game, 520.0)
	var upd_cycle := func():
		b_cycle.text = "Tide cycle: %s%s" % [Rules.CYCLE_LABELS[int(settings.cycle_idx)], "   (new game only)" if in_game else ""]
	b_cycle.pressed.connect(func():
		settings.cycle_idx = (int(settings.cycle_idx) + 1) % Rules.CYCLE_LABELS.size()
		upd_cycle.call()
		action.emit("settings"))
	upd_cycle.call()
	vb.add_child(b_cycle)

	var b_assist := _btn("", func(): pass, false, 520.0)
	var upd_assist := func():
		b_assist.text = "Piloting: %s" % ("Guided - auto modes, pod seals itself" if bool(settings.assist) else "Expert - fully manual")
	b_assist.pressed.connect(func():
		settings.assist = not bool(settings.assist)
		upd_assist.call()
		action.emit("settings"))
	upd_assist.call()
	vb.add_child(b_assist)

	var b_touch := _btn("", func(): pass, false, 520.0)
	var upd_touch := func():
		b_touch.text = "Touch controls: %s" % ["Auto-detect", "Always on", "Off"][int(settings.touch_mode)]
	b_touch.pressed.connect(func():
		settings.touch_mode = (int(settings.touch_mode) + 1) % 3
		upd_touch.call()
		action.emit("settings"))
	upd_touch.call()
	vb.add_child(b_touch)

	var b_tilt := _btn("", func(): pass, false, 520.0)
	var upd_tilt := func():
		b_tilt.text = "Tilt steering (experimental): %s" % ("On" if bool(settings.tilt) else "Off")
	b_tilt.pressed.connect(func():
		settings.tilt = not bool(settings.tilt)
		upd_tilt.call()
		action.emit("settings"))
	upd_tilt.call()
	vb.add_child(b_tilt)

	var b_labels := _btn("", func(): pass, false, 520.0)
	var upd_labels := func():
		b_labels.text = "World labels: %s" % ("Shown" if bool(settings.labels) else "Hidden")
	b_labels.pressed.connect(func():
		settings.labels = not bool(settings.labels)
		upd_labels.call()
		action.emit("settings"))
	upd_labels.call()
	vb.add_child(b_labels)

	var vl := _label("Volume %d%%" % int(float(settings.volume) * 100.0), 18)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(settings.volume)
	sl.custom_minimum_size = Vector2(520, 34)
	sl.value_changed.connect(func(v: float):
		settings.volume = v
		vl.text = "Volume %d%%" % int(v * 100.0)
		action.emit("settings"))
	vb.add_child(vl)
	vb.add_child(sl)
	vb.add_child(_spacer(6))
	vb.add_child(_btn("Back", func(): handle_cancel(), false, 520.0))
	_focus_first(vb)


# ------------------------------------------------------------------------------------------------
#  how to play
# ------------------------------------------------------------------------------------------------

const HOWTO := [
	["GOAL", "Dive the drowned sector, crack the Lens Vault in the trench, and bring the first Astrolabe Lens (1 of 7) back to Sanctuary Pier. Tablets decoded at the pier pay for upgrades."],
	["THE TIDE CLOCK", "HIGH: storms and deep water, sail and ping.   EBB: the sea drains, switch to legs when you run aground.   SLACK: lowest water, the trench is open, work fast.   FLOOD: sirens, then a wall of water sweeps in from the east. Dock at the pier or the lit relay, or seal the pod and surface."],
	["YOUR VESSEL", "Skiff (1) sails on water.  Legs (2) walk the seabed, wading up to about a metre of water and up to a slope limit.  Pod (3) is the sealed submersible: slow, but it works under water; a flood in deep water crushes it past its pressure rating. In Guided mode the vessel changes form for you."],
	["SONAR", "SPACE pings, F cycles frequency.  LOW finds collapsing floors, MID finds ore and scrap, HIGH shows sea creatures and wrecks.  Louder pings carry further, and Echo Eels hunt by sound. Shift = silent running (slow, quiet). B throws a decoy buoy, T torches a Siphon Anemone."],
	["SALVAGE", "Stand on dry seabed and hold E to excavate. Vaults and the Lens Vault need the Harmonic Cutter: press E, then tune with A / D (or the stick) to hold the resonance. Wander off the tone and the alarm climbs; trip it and the vault jams until the next high tide."],
	["THE PIER", "Press E at the pier to dock: scrap is banked, battery and oxygen refill. Smelt ore, decode tablets into Salt-Glass Shards, repair, buy buoys and upgrade four systems. Rank (from tablets decoded) gates the better upgrades. The relay (8 scrap) is a second safe anchorage."],
	["CONTROLS", "WASD / arrows steer, click sets a waypoint, right-click throws a buoy, mouse wheel zooms, M opens the chart, Esc pauses.  Touch: left half = joystick, right side buttons, tap to set a waypoint, pinch to zoom, tap the chart to enlarge it."],
]


func show_howto() -> void:
	screen = "howto"
	visible = true
	_dim.color = Color(0.0, 0.02, 0.05, 0.7)
	_clear()
	var vb := _center_box(true, 8)
	vb.add_child(_label("HOW TO PLAY", 30, BRASS, HORIZONTAL_ALIGNMENT_CENTER))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(780, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var inner := VBoxContainer.new()
	inner.custom_minimum_size = Vector2(750, 0)
	inner.add_theme_constant_override("separation", 6)
	sc.add_child(inner)
	for sec in HOWTO:
		inner.add_child(_label(String(sec[0]), 18, BRASS))
		var l := _label(String(sec[1]), 17, Color(0.9, 0.93, 0.97))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(740, 0)
		inner.add_child(l)
	vb.add_child(_btn("Back", func(): handle_cancel(), false, 320.0))
	_focus_first(vb)


# ------------------------------------------------------------------------------------------------
#  pause
# ------------------------------------------------------------------------------------------------

func show_pause() -> void:
	screen = "pause"
	visible = true
	_dim.color = Color(0.0, 0.02, 0.05, 0.6)
	_clear()
	var vb := _center_box(true, 10)
	vb.add_child(_label("PAUSED", 34, BRASS, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Objective: " + (sim.current_objective() if sim != null else ""), 16, CREAM, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_spacer(6))
	vb.add_child(_btn("Resume", func(): action.emit("resume")))
	vb.add_child(_btn("Save Game", func(): action.emit("save")))
	vb.add_child(_btn("How to Play", func(): _open_howto("pause")))
	vb.add_child(_btn("Settings", func(): _open_settings("pause")))
	vb.add_child(_btn("Save and Quit to Title", func(): action.emit("quit_title")))
	_focus_first(vb)


# ------------------------------------------------------------------------------------------------
#  harbor
# ------------------------------------------------------------------------------------------------

func show_harbor(msg: String = "") -> void:
	screen = "harbor"
	visible = true
	if msg != "":
		harbor_message = msg
	_dim.color = Color(0.0, 0.02, 0.05, 0.55)
	_clear()
	var vb := _center_box(true, 7)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 40)
	head.add_child(_label("SANCTUARY PIER", 30, BRASS))
	head.add_child(_label("Rank: %s    Lenses: %d / 7" % [Rules.RANK_NAMES[sim.rank()], sim.lens_delivered], 18, CREAM))
	vb.add_child(head)
	vb.add_child(_label("Stash: %d Scrap Alloy    %d Salt-Glass Shards    Buoys %d/%d    Hull %d%%" % [sim.stash_scrap, sim.shards, sim.buoy_stock, Rules.MAX_BUOYS, int(sim.hull)], 18, Color(1.0, 0.9, 0.6)))
	var dem := "RAW ORE (smelts x%d)" % Rules.smelt_yield("ore") if sim.demand == "ore" else "TABLETS (decode x%d)" % Rules.decode_yield("tablet")
	vb.add_child(_label("Hold: %d scrap  %d ore  %d tablets  %d lens        The pier is paying extra for %s" % [int(sim.cargo.scrap), int(sim.cargo.ore), int(sim.cargo.tablet), int(sim.cargo.lens), dem], 15, Color(0.8, 0.9, 1.0)))
	vb.add_child(_spacer(2))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)
	var ore := int(sim.cargo.ore)
	var tab := int(sim.cargo.tablet)
	var missing := 100.0 - sim.hull
	grid.add_child(_btn("Smelt %d ore  ->  %d scrap" % [ore, ore * Rules.smelt_yield(sim.demand)], func(): _harbor_do(sim.harbor_smelt()), ore <= 0, 380.0))
	grid.add_child(_btn("Decode %d tablet%s  ->  %d shards" % [tab, "" if tab == 1 else "s", tab * Rules.decode_yield(sim.demand)], func(): _harbor_do(sim.harbor_decode()), tab <= 0, 380.0))
	grid.add_child(_btn("Repair hull  (%d scrap)" % Rules.repair_cost(missing) if missing >= 0.5 else "Hull is sound", func(): _harbor_do(sim.harbor_repair()), missing < 0.5 or sim.stash_scrap <= 0, 380.0))
	grid.add_child(_btn("Buy decoy buoy  (%d scrap)" % Rules.WINCH_BUOY_COST, func(): _harbor_do(sim.harbor_buy_buoy()), sim.stash_scrap < Rules.WINCH_BUOY_COST or sim.buoy_stock >= Rules.MAX_BUOYS, 380.0))
	if int(sim.cargo.lens) > 0:
		var bl := _btn("DELIVER ASTROLABE LENS", func(): _harbor_do(sim.harbor_deliver_lens()), false, 380.0)
		grid.add_child(bl)

	vb.add_child(_label("UPGRADES", 18, BRASS))
	for key in Rules.UPGRADE_KEYS:
		var st: Dictionary = sim.upgrade_status(key)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var nm := _label("%s   T%d/%d" % [Rules.UPGRADE_NAME[key], sim.tier(key), Rules.MAX_TIER], 17, CREAM)
		nm.custom_minimum_size = Vector2(290, 0)
		row.add_child(nm)
		var ds := _label(String(Rules.UPGRADE_TEXT[key]), 14, Color(0.72, 0.8, 0.88))
		ds.custom_minimum_size = Vector2(350, 0)
		ds.clip_text = true
		row.add_child(ds)
		var cost: Dictionary = st.cost
		var txt := "Max" if cost.is_empty() else ("Upgrade: %d scrap%s" % [int(cost.scrap), "" if int(cost.shards) == 0 else " + %d shards" % int(cost.shards)])
		var ub := _btn(txt, func(): _harbor_do(sim.harbor_upgrade(key)), not bool(st.ok), 240.0)
		if not bool(st.ok) and not cost.is_empty():
			ub.tooltip_text = String(st.reason)
		row.add_child(ub)
		if not bool(st.ok) and not cost.is_empty():
			row.add_child(_label(String(st.reason), 13, Color(1.0, 0.7, 0.5)))
		vb.add_child(row)

	vb.add_child(_spacer(2))
	var ml := _label(harbor_message, 17, Color(0.7, 1.0, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	ml.custom_minimum_size = Vector2(0, 26)
	vb.add_child(ml)
	var go := _btn("Set Sail", func(): action.emit("undock"), false, 320.0)
	vb.add_child(go)
	go.call_deferred("grab_focus")


func _harbor_do(msg: String) -> void:
	harbor_message = msg
	action.emit("harbor_changed")
	show_harbor()


# ------------------------------------------------------------------------------------------------
#  win
# ------------------------------------------------------------------------------------------------

func show_win() -> void:
	screen = "win"
	visible = true
	_dim.color = Color(0.0, 0.03, 0.06, 0.7)
	_clear()
	var vb := _center_box(true, 10)
	vb.add_child(_label("THE FIRST LENS IS HOME", 36, BRASS, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Astrolabe Lens 1 of 7 recovered.", 22, CREAM, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_spacer(4))
	var mins := int(sim.clock) / 60
	var secs := int(sim.clock) % 60
	vb.add_child(_label("Time %d:%02d    Tide cycles %d    Pings %d    Vaults cracked %d" % [mins, secs, sim.cycle_no, sim.ping_count, sim.vault_cracks], 18, Color(0.85, 0.92, 1.0), HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(_label("Tablets decoded %d    Rank %s    Chart %d%%    Emergency floats %d" % [sim.tablets_decoded, Rules.RANK_NAMES[sim.rank()], int(sim.chart_pct() * 100.0), sim.rescues], 18, Color(0.85, 0.92, 1.0), HORIZONTAL_ALIGNMENT_CENTER))
	var tease := _label("Six lenses remain. The trench goes deeper than this demo does.", 16, Color(1.0, 0.9, 0.65), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(tease)
	vb.add_child(_spacer(8))
	vb.add_child(_btn("Keep Exploring", func(): action.emit("keep_exploring")))
	vb.add_child(_btn("Back to Title", func(): action.emit("quit_title")))
	_focus_first(vb)
