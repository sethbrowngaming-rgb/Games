extends Control
## Title, settings, how-to-play, pause and end screens.

signal start_game(mode: String, days: String)
signal continue_game
signal resume_game
signal quit_to_title
signal quit_app
signal settings_changed(settings: Dictionary)
signal ui_click

const UI = preload("res://scripts/ui_theme.gd")
const R = preload("res://scripts/rules.gd")

var settings: Dictionary = {}
var screen := ""
var back_to := "title"
var has_save := false
var save_day := 0
var end_info: Dictionary = {}
var root_box: VBoxContainer
var panel: PanelContainer
var s := 1.0


func setup(p_settings: Dictionary) -> void:
	settings = p_settings
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func show_screen(name: String) -> void:
	screen = name
	visible = true
	_build()


func hide_menus() -> void:
	visible = false
	screen = ""


func _clear() -> void:
	for c in get_children():
		c.queue_free()


func _build() -> void:
	_clear()
	var vs := get_viewport_rect().size
	s = clampf(minf(vs.x / 1280.0, vs.y / 720.0), 0.75, 1.5)
	theme = UI.make_theme(s)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.02, 0.05, 0.25 if screen == "title" else 0.6)
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(28 * s))
	add_child(margin)
	var holder: Container
	if screen == "title":
		var h := HBoxContainer.new()
		margin.add_child(h)
		holder = h
	else:
		var c := CenterContainer.new()
		margin.add_child(c)
		holder = c
	panel = PanelContainer.new()
	holder.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	root_box = VBoxContainer.new()
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(root_box)
	var max_h := vs.y - 70 * s
	match screen:
		"title": _title_screen()
		"settings": _settings_screen()
		"howto": _howto_screen()
		"pause": _pause_screen()
		"end": _end_screen()
	scroll.custom_minimum_size = Vector2(root_box.get_combined_minimum_size().x, minf(root_box.get_combined_minimum_size().y, max_h))
	if screen == "howto":
		scroll.custom_minimum_size = Vector2(minf(820 * s, vs.x - 80 * s), max_h)
	_focus_first.call_deferred()


func _focus_first() -> void:
	for c in root_box.get_children():
		if c is Button and not (c as Button).disabled:
			(c as Button).grab_focus()
			return


func _btn(text: String, cb: Callable) -> Button:
	var b := UI.button(text, func():
		ui_click.emit()
		cb.call(), 300 * s)
	root_box.add_child(b)
	return b


func _title_screen() -> void:
	root_box.add_child(UI.label("SUB-ZERO", int(54 * s), Color(0.8, 0.9, 1.0)))
	root_box.add_child(UI.label("SIGNAL", int(54 * s), UI.AMBER))
	root_box.add_child(UI.label("Kestrel Polar Station, 1984  -  Demo: the first 3 days", int(15 * s), Color(0.65, 0.7, 0.78)))
	root_box.add_child(HSeparator.new())
	if has_save:
		_btn("Continue  (dawn, day %d)" % save_day, func(): continue_game.emit())
	_btn("New expedition", func(): start_game.emit(String(settings.mode), String(settings.day_length)))
	var mode := OptionButton.new()
	mode.add_item("Guided - lock lamp, direction arrows, signal names")
	mode.add_item("Expert - raw needles and carrier patterns only")
	mode.selected = 0 if settings.mode == "guided" else 1
	mode.item_selected.connect(func(i: int):
		settings.mode = "guided" if i == 0 else "expert"
		settings_changed.emit(settings))
	root_box.add_child(mode)
	var days := OptionButton.new()
	days.add_item("Standard days (about 7.5 min each)")
	days.add_item("Short days (about 5.5 min each)")
	days.selected = 0 if settings.day_length == "standard" else 1
	days.item_selected.connect(func(i: int):
		settings.day_length = "standard" if i == 0 else "short"
		settings_changed.emit(settings))
	root_box.add_child(days)
	_btn("How to survive", func():
		back_to = "title"
		show_screen("howto"))
	_btn("Settings", func():
		back_to = "title"
		show_screen("settings"))
	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		_btn("Quit", func(): quit_app.emit())


func _pause_screen() -> void:
	root_box.add_child(UI.label("PAUSED", int(36 * s), UI.AMBER))
	root_box.add_child(UI.label("Progress is saved at each dawn.", int(14 * s), Color(0.65, 0.7, 0.78)))
	_btn("Resume", func(): resume_game.emit())
	_btn("How to survive", func():
		back_to = "pause"
		show_screen("howto"))
	_btn("Settings", func():
		back_to = "pause"
		show_screen("settings"))
	_btn("Quit to title", func(): quit_to_title.emit())


func _slider_row(label: String, key: String, lo: float, hi: float, step: float) -> void:
	var row := HBoxContainer.new()
	var l := UI.label(label, int(16 * s))
	l.custom_minimum_size.x = 210 * s
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = float(settings[key])
	sl.custom_minimum_size = Vector2(260 * s, 26 * s)
	var val := UI.label("%.2f" % float(settings[key]), int(15 * s), UI.TUBE)
	sl.value_changed.connect(func(v: float):
		settings[key] = v
		val.text = "%.2f" % v
		settings_changed.emit(settings))
	row.add_child(sl)
	row.add_child(val)
	root_box.add_child(row)


func _check_row(label: String, key: String) -> void:
	var cb := CheckBox.new()
	cb.text = label
	cb.button_pressed = bool(settings[key])
	cb.toggled.connect(func(on: bool):
		settings[key] = on
		settings_changed.emit(settings))
	root_box.add_child(cb)


func _settings_screen() -> void:
	root_box.add_child(UI.label("SETTINGS", int(32 * s), UI.AMBER))
	_slider_row("Look sensitivity", "mouse_sens", 0.2, 3.0, 0.05)
	_slider_row("Master volume", "volume", 0.0, 1.0, 0.05)
	_slider_row("Frost & whiteout FX", "frost_fx", 0.0, 1.0, 0.05)
	_check_row("Invert look Y", "invert_y")
	_check_row("Fine tuning (wheel steps 0.005 MHz)", "fine_tune")
	var row := HBoxContainer.new()
	row.add_child(UI.label("Touch controls", int(16 * s)))
	var tc := OptionButton.new()
	for t in ["Auto (touchscreens)", "Always on", "Off"]:
		tc.add_item(t)
	tc.selected = ["auto", "on", "off"].find(String(settings.touch))
	tc.item_selected.connect(func(i: int):
		settings.touch = ["auto", "on", "off"][i]
		settings_changed.emit(settings))
	row.add_child(tc)
	root_box.add_child(row)
	_btn("Back", func(): show_screen(back_to))


func _howto_screen() -> void:
	root_box.add_child(UI.label("HOW TO SURVIVE", int(30 * s), UI.AMBER))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.custom_minimum_size.x = 760 * s
	rt.add_theme_font_size_override("normal_font_size", int(15 * s))
	rt.add_theme_font_size_override("bold_font_size", int(16 * s))
	rt.text = """[b][color=#ffad42]The goal[/color][/b]
Kestrel Station's boiler will fail on the fourth night. Recover the four cipher tapes (Ice Core Shed breaker, Mast 9 hatch, supply pod K-7, Relay Alpha control box), decode them at the console, rewire Relay Alpha, and transmit the evacuation cipher.

[b][color=#ffad42]Frost-Wraiths see heat, not light[/color][/b]
They are blind and deaf. They track your [b]heat signature[/b]: your body, the portable heater (huge), sprinting, cranking, radio pings, flare launches. Crouch and stay still to almost vanish. Your flashlight is nearly free - light is safe, warmth is not.
A wraith near you crackles the radio's WRAITH lamp and STATIC needle. With the radio on you can see their shimmer.
[b]Flares[/b] (Q) burn hotter than anything alive: a hit blinds a wraith for 8 s and a flare in the snow drags them to it. Afterwards they know where it came from - move.

[b][color=#ffad42]Cold[/color][/b]
Your wristwatch shows the time, day and core temperature. Below 35°C your hands shake (slower interactions, drifting tuning); at 31°C you collapse. The heater (H) warms you fast but makes you a beacon. The station interior warms you if the generator feeds the heaters.

[b][color=#ffad42]Radio[/color][/b]
Scroll the mouse wheel (or [ and ], or Z/X) to tune 2-12 MHz. Turn to face the source: the SIGNAL needle peaks when you look straight at it. Hold a strong, clean signal for 1.5 s to log a bearing on the field map (M). Two bearings from different places cross on the source. The home beacon is always 2.50 MHz.
[b]Dead Air[/b] bands distort the display and cause hallucinations - tune away. [b]Mimic Broadcasts[/b] copy a supply pod a little off-frequency; their carrier skips a beat every 1.3 s. Walk up to one and something is waiting.
Look at the [b]Whiteout Weaver[/b] during a blizzard and every battery dies. Crank the dynamo (V) to recharge.

[b][color=#ffad42]Calm - Storm - Blizzard[/color][/b]
Days are calm. Dusk brings the storm and more wraiths. At night a level-3 blizzard pins you inside. Split generator power between heaters and the [b]Static Wards[/b] on the three windows: each wraith at a window needs 450 W of ward power or the glass frosts and breaks. Sleep in the bunk to fast-forward the night.

[b][color=#ffad42]Controls (PC)[/color][/b]
WASD move, mouse look, Shift sprint, C crouch, E interact (hold), H heater, F flashlight, Q flare, R radio ping, T radio on/off, V crank dynamo, M map, Tab satchel, L audio logs, Esc pause. Gamepads: left stick move, right stick look, A interact, B crouch, X flare, Y heater, bumpers tune.
[b][color=#ffad42]Controls (touch)[/color][/b]
Left thumb: move stick. Right side: drag to look. Drag the radio's band dial left/right to tune. Buttons for use, flare, heater, crouch, sprint, torch, ping, crank, map and bag."""
	root_box.add_child(rt)
	_btn("Back", func(): show_screen(back_to))


func _end_screen() -> void:
	var outcome := String(end_info.get("outcome", ""))
	var title: String = {"win": "EVACUATION CONFIRMED", "collapse": "HYPOTHERMIA", "boiler": "THE BOILER FAILED"}.get(outcome, "")
	var sub: String = {"win": "A Twin Otter is inbound at first light. The station's last transmission is yours.",
		"collapse": "Your core temperature fell below 31°C. The Frost-Wraiths gather where the warmth was.",
		"boiler": "The fourth night came and the boiler gave out. The cipher was never sent."}.get(outcome, "")
	root_box.add_child(UI.label(title, int(38 * s), UI.AMBER if outcome == "win" else Color(1.0, 0.45, 0.35)))
	var l := UI.label(sub, int(16 * s), Color(0.8, 0.84, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 560 * s
	root_box.add_child(l)
	var st: Dictionary = end_info.get("stats", {})
	var lines := "Day %d   Mode %s   Digits decoded %d/4\nBearings logged %d   Flares fired %d   Wraith contacts %d\nWindow breaches %d   Mimics sprung %d   Batteries drained by the Weaver %d" % [
		int(end_info.get("day", 1)), String(end_info.get("mode", "")), int(end_info.get("decoded", 0)),
		int(end_info.get("bearings", 0)), int(st.get("flares", 0)), int(st.get("lunges", 0)),
		int(st.get("breaches", 0)), int(st.get("mimics", 0)), int(st.get("drains", 0))]
	root_box.add_child(UI.label(lines, int(15 * s), UI.TUBE))
	if outcome != "win":
		root_box.add_child(UI.label("This demo covers the mobile prologue: the first 3 days.", int(13 * s), Color(0.6, 0.62, 0.66)))
	if has_save and outcome != "win":
		_btn("Retry from dawn, day %d" % save_day, func(): continue_game.emit())
	_btn("New expedition", func(): start_game.emit(String(settings.mode), String(settings.day_length)))
	_btn("Title screen", func(): quit_to_title.emit())
