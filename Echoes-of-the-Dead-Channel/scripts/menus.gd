class_name Menus
extends Control
## Title screen, Safe Booth (sectors, workbench, upgrades, reels, transfer), pause and results.

signal start_sector(n: int)
signal resume
signal abandon
signal goto_booth
signal goto_title
signal play_reel(id: int)

var profile: Profile
var root: Control
var tab := "sectors"
var notice := ""

const INK := Color(0.6, 1.0, 0.74)
const AMBER := Color(1.0, 0.7, 0.28)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _theme()

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color(0, 0.07, 0.03, 0.78), "hover": Color(0.03, 0.2, 0.09, 0.9), "pressed": Color(0.08, 0.34, 0.16, 0.95), "disabled": Color(0.03, 0.04, 0.03, 0.6), "focus": Color(0, 0, 0, 0)}[state]
		sb.border_color = Color(INK, 0.25 if state == "disabled" else 0.75)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(10)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		t.set_stylebox(state, "Button", sb)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.35))
	t.set_color("font_color", "Label", INK)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.0, 0.035, 0.015, 0.84)
	panel.border_color = Color(INK, 0.5)
	panel.set_border_width_all(2)
	panel.set_content_margin_all(22)
	t.set_stylebox("panel", "PanelContainer", panel)
	return t

func clear() -> void:
	if root:
		root.queue_free()
		root = null

func _fresh() -> Control:
	clear()
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root

func _label(parent: Node, text: String, size_: int, col: Color = INK, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 200
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, f: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(f)
	parent.add_child(b)
	return b

func _focus_first(node: Node) -> bool:
	if node is Button and not node.disabled:
		node.grab_focus.call_deferred()
		return true
	for c in node.get_children():
		if _focus_first(c):
			return true
	return false

func title() -> void:
	var r := _fresh()
	var col := VBoxContainer.new()
	col.position = Vector2(84, 120)
	col.add_theme_constant_override("separation", 14)
	r.add_child(col)
	_label(col, "K D C H   8 8 - 1 0 8", 24, AMBER)
	_label(col, "ECHOES OF THE", 58)
	_label(col, "DEAD CHANNEL", 84)
	_label(col, "You can only see them by tuning in.", 26, AMBER)
	var sp := Control.new()
	sp.custom_minimum_size.y = 40
	col.add_child(sp)
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	b.custom_minimum_size.x = 340
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(b)
	_button(b, "ENTER THE STATION", func() -> void: goto_booth.emit())
	_button(b, "HOW TO PLAY", func() -> void: how_to())
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		_button(b, "QUIT", func() -> void: get_tree().quit())
	_focus_first(b)

func how_to() -> void:
	var r := _fresh()
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 120; p.offset_right = -120; p.offset_top = 50; p.offset_bottom = -50
	r.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_label(v, "HOW TO PLAY", 38, AMBER)
	_label(v, "Turn the dial. 97-108 MHz shows salvage: caches, tapes, reels, keycards. 88-97 MHz shows what is hunting you.\nHold a Static's exact frequency too long and it lunges. De-tune or spin away and it loses you.\nHigh gain sees further, drains the battery and makes a whine they can hear.\nRestore the transmitters in sectors 1 and 2, then broadcast the beacon from the roof. Get back to the elevator before the Dead Air does.", 22, INK, true)
	_label(v, "PC      WASD move   Mouse look   Wheel or Z / C tune   Right mouse gain   Space de-tune\n           E use   G decoy   Q EMP flare   F flashlight   Shift run   Ctrl crouch   1-4 fuse switches   Esc pause", 20, AMBER, true)
	_label(v, "PAD    Sticks move and look   LB / RB tune   LT gain   B de-tune   A use   X decoy   Y EMP   D-pad fuse switches", 20, AMBER, true)
	_label(v, "TOUCH  Left thumb moves, right thumb looks, spin the dial to tune. Buttons for everything else.", 20, AMBER, true)
	var b := _button(v, "BACK", func() -> void: title())
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_focus_first(v)

func booth() -> void:
	var r := _fresh()
	var p := PanelContainer.new()
	p.position = Vector2(48, 44)
	p.custom_minimum_size = Vector2(760, 632)
	r.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_label(v, "THE SAFE BOOTH", 38, AMBER)
	_label(v, "Copper %d     Vacuum tubes %d     Decoys %d/%d     EMP %d/%d     Battery packs %d" % [profile.copper, profile.tubes, profile.decoys, profile.decoy_cap(), profile.flares, Rules.FLARE_CAP, profile.packs], 19)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	for t in [["sectors", "SECTORS"], ["bench", "WORKBENCH"], ["rig", "RIG"], ["reels", "REELS"], ["transfer", "TRANSFER"]]:
		var b := _button(tabs, t[1], func() -> void:
			tab = t[0]; notice = ""; booth())
		b.add_theme_font_size_override("font_size", 19)
		if tab == t[0]:
			b.add_theme_color_override("font_color", AMBER)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	v.add_child(body)
	match tab:
		"sectors":
			for n in [1, 2, 3]:
				var lv := Levels.get_sector(n)
				var open := profile.unlocked(n)
				var mark: String = "   [RESTORED]" if profile.done[str(n)] and n < 3 else ("   [BEACON SENT]" if profile.done[str(n)] else "")
				var text: String = "SECTOR %d  -  %s%s" % [n, lv.name, mark] if open else "SECTOR %d  -  LOCKED" % n
				var btn := _button(body, text, func() -> void: start_sector.emit(n), not open)
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				var hint: String = lv.blurb if open else ("Restore the transmitter in sector %d first." % (n - 1) if n == 2 else "Restore both transmitters first.")
				_label(body, "    " + hint, 18, Color(INK, 0.7))
		"bench":
			_label(body, "Craft with copper spools.", 19, Color(INK, 0.7))
			_button(body, "Magnetic tape decoy   (2 copper)   -   pulls Statics to it for 10 s", func() -> void: _did(profile.craft("decoy"), "Decoy spooled."))
			_button(body, "EMP flare   (3 copper)   -   stuns everything nearby for 5 s", func() -> void: _did(profile.craft("flare"), "Flare packed."))
			_button(body, "Battery pack   (1 vacuum tube)   -   swaps in when the rig hits zero", func() -> void: _did(profile.buy_pack(), "Pack charged."))
		"rig":
			_label(body, "Permanent upgrades, paid in vacuum tubes. Each broadcast tape you extract is worth 2.", 19, Color(INK, 0.7), true)
			for key in Rules.UPGRADES:
				var u: Dictionary = Rules.UPGRADES[key]
				var lv := int(profile.upg[key])
				var tail: String = "MAX" if lv >= u.costs.size() else "%d tubes" % u.costs[lv]
				_button(body, "%s   %s   -   %s   (%s)" % [u.name, "[" + "#".repeat(lv) + "-".repeat(2 - lv) + "]", u.desc, tail], func() -> void: _did(profile.buy_upgrade(key), "Upgrade fitted."), lv >= u.costs.size())
		"reels":
			_label(body, "The Last Transmission   %d / %d reels recovered   (8 are in this demo)" % [profile.logs.size(), Rules.TOTAL_LOGS_FULL_GAME], 19, AMBER)
			var grid := GridContainer.new()
			grid.columns = 4
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			body.add_child(grid)
			for id in range(1, 13):
				var have := profile.logs.has(id)
				var b := _button(grid, "REEL %02d" % id, func() -> void:
					notice = "REEL %02d\n%s" % [id, Rules.LOGS[id]]
					play_reel.emit(id)
					booth(), not have)
				b.custom_minimum_size.x = 168
		"transfer":
			_label(body, "Cross-progression: copy this code on one device and paste it on the other.", 19, Color(INK, 0.7), true)
			var out := LineEdit.new()
			out.text = profile.export_code()
			out.editable = false
			body.add_child(out)
			_button(body, "COPY CODE", func() -> void:
				DisplayServer.clipboard_set(profile.export_code())
				notice = "Code copied."
				booth())
			var inp := LineEdit.new()
			inp.placeholder_text = "Paste a KDCH- code here"
			body.add_child(inp)
			_button(body, "LOAD CODE", func() -> void: _did(profile.import_code(inp.text), "Save loaded.", "That code isn't valid."))
	if notice != "":
		_label(v, notice, 20, AMBER, true)
	var back := _button(v, "BACK TO TITLE", func() -> void: goto_title.emit())
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_focus_first(body if tab == "sectors" else tabs)

func _did(success: bool, yes: String, no := "Not enough materials, or you're already full.") -> void:
	notice = yes if success else no
	if success:
		profile.save()
	booth()

func pause() -> void:
	var r := _fresh()
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	r.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 420
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_label(v, "SIGNAL PAUSED", 38, AMBER)
	_button(v, "RESUME", func() -> void: resume.emit())
	_button(v, "ABANDON RUN  (lose what you're carrying)", func() -> void: abandon.emit())
	_focus_first(v)

func result(sim: Sim, gained: Dictionary) -> void:
	var r := _fresh()
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	r.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 620
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	match sim.outcome:
		"won":
			_label(v, "BEACON TRANSMITTED", 46)
			_label(v, "Three carriers, in order. Out in the valley, a boat light turns toward the spire.", 22, AMBER, true)
			_label(v, "End of the demo. Four reels of the Last Transmission are still missing.", 20, INK, true)
		"extracted":
			_label(v, "EXTRACTED", 46)
			var restored: bool = not sim.transmitter.is_empty() and sim.transmitter.done
			_label(v, "Sub-station transmitter restored." if restored else "You made it back. The transmitter is still dark.", 22, AMBER, true)
		_:
			_label(v, "SIGNAL LOST", 46, Color(1, 0.35, 0.25))
			_label(v, "Everything you were carrying went under with you.", 22, AMBER, true)
	if sim.outcome != "dead":
		_label(v, "Copper spools  +%d\nVacuum tubes   +%d\nNew reels      %s" % [gained.copper, gained.tubes, "none" if gained.logs.is_empty() else ", ".join(gained.logs.map(func(i: int) -> String: return "#%d" % i))], 22)
	_label(v, "Time in sector  %d:%02d" % [int(sim.t) / 60, int(sim.t) % 60], 20, Color(INK, 0.7))
	_button(v, "BACK TO THE SAFE BOOTH", func() -> void: goto_booth.emit())
	_focus_first(v)
