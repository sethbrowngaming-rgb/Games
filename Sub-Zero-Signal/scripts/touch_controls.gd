extends Control
## Mobile layer: floating move stick (left), drag-to-look (right), drag the radio band dial to tune,
## and tactile buttons. Produces the same input dictionary keys as the keyboard/mouse path.

const UI = preload("res://scripts/ui_theme.gd")

signal menu_button(id: String)

var radio_rect := Rect2()       # set by main from the HUD each frame
var look_sens := 1.0
var invert_y := false
var buttons: Array = []         # {id, label, pos, r, hold}
var held: Dictionary = {}       # id -> touch index
var pressed: Dictionary = {}    # id -> true (edge, cleared on consume)
var stick_index := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var look_index := -1
var look_last := Vector2.ZERO
var look_acc := Vector2.ZERO
var dial_index := -1
var dial_last := Vector2.ZERO
var tune_acc := 0.0
var s := 1.0
var toggles: Dictionary = {}    # id -> bool lit state supplied by main


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var vs := get_viewport_rect().size
	s = clampf(minf(vs.x / 1280.0, vs.y / 720.0), 0.7, 1.6)
	var big := 58.0 * s
	var mid := 44.0 * s
	var small := 32.0 * s
	var rx := vs.x - 90.0 * s
	var by := vs.y - 100.0 * s
	buttons = [
		{"id": "interact", "label": "USE", "pos": Vector2(rx, by - 20 * s), "r": big, "hold": true},
		{"id": "fire_flare", "label": "FLARE", "pos": Vector2(rx - 130 * s, by + 18 * s), "r": mid, "hold": false},
		{"id": "heater_toggle", "label": "HEAT", "pos": Vector2(rx - 10 * s, by - 150 * s), "r": mid, "hold": false},
		{"id": "crouch_toggle", "label": "CROUCH", "pos": Vector2(rx - 125 * s, by - 95 * s), "r": mid, "hold": false},
		{"id": "sprint", "label": "RUN", "pos": Vector2(rx - 230 * s, by - 10 * s), "r": mid, "hold": true},
		{"id": "crank", "label": "CRANK", "pos": Vector2(rx - 115 * s, by - 205 * s), "r": small * 1.15, "hold": true},
		{"id": "flashlight_toggle", "label": "TORCH", "pos": Vector2(vs.x - 50 * s, 120 * s), "r": small, "hold": false},
		{"id": "ping", "label": "PING", "pos": Vector2(vs.x - 125 * s, 120 * s), "r": small, "hold": false},
		{"id": "radio_toggle", "label": "RADIO", "pos": Vector2(vs.x - 200 * s, 120 * s), "r": small, "hold": false},
		{"id": "menu:pause", "label": "II", "pos": Vector2(vs.x - 50 * s, 46 * s), "r": small, "hold": false},
		{"id": "menu:map", "label": "MAP", "pos": Vector2(vs.x - 125 * s, 46 * s), "r": small, "hold": false},
		{"id": "menu:satchel", "label": "BAG", "pos": Vector2(vs.x - 200 * s, 46 * s), "r": small, "hold": false},
	]


func reset_state() -> void:
	held.clear()
	pressed.clear()
	stick_index = -1
	look_index = -1
	dial_index = -1
	look_acc = Vector2.ZERO
	tune_acc = 0.0


func _button_at(p: Vector2) -> Dictionary:
	for b in buttons:
		if p.distance_to(b.pos) <= float(b.r) * 1.15:
			return b
	return {}


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var b := _button_at(t.position)
			if not b.is_empty():
				var id := String(b.id)
				if id.begins_with("menu:"):
					menu_button.emit(id.substr(5))
				elif b.hold:
					held[id] = t.index
					if id == "interact":
						pressed["interact_pressed"] = true
				else:
					pressed[id] = true
				get_viewport().set_input_as_handled()
				return
			if radio_rect.has_point(t.position) and dial_index < 0:
				dial_index = t.index
				dial_last = t.position
			elif t.position.x < size.x * 0.42 and stick_index < 0:
				stick_index = t.index
				stick_origin = t.position
				stick_pos = t.position
			elif look_index < 0:
				look_index = t.index
				look_last = t.position
			get_viewport().set_input_as_handled()
		else:
			for k in held.keys():
				if int(held[k]) == t.index:
					held.erase(k)
			if t.index == stick_index:
				stick_index = -1
			if t.index == look_index:
				look_index = -1
			if t.index == dial_index:
				dial_index = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == stick_index:
			stick_pos = d.position
			var off := stick_pos - stick_origin
			var maxr := 70.0 * s
			if off.length() > maxr * 1.6:
				stick_origin = stick_pos - off.normalized() * maxr * 1.6
		elif d.index == look_index:
			var delta := d.position - look_last
			look_last = d.position
			look_acc += Vector2(delta.x, delta.y * (-1.0 if invert_y else 1.0)) * 0.0042 * look_sens
		elif d.index == dial_index:
			var dx := d.position.x - dial_last.x
			dial_last = d.position
			tune_acc += dx / maxf(radio_rect.size.x, 1.0) * 10.0 * 0.35


func move_vector() -> Vector2:
	if stick_index < 0:
		return Vector2.ZERO
	var off := (stick_pos - stick_origin) / (70.0 * s)
	off = off.limit_length(1.0)
	if off.length() < 0.12:
		return Vector2.ZERO
	return Vector2(off.x, -off.y)


func consume() -> Dictionary:
	var out := {"move": move_vector(), "look": look_acc, "tune": tune_acc}
	for k in held:
		out[k] = true
	for k in pressed:
		out[k] = true
	look_acc = Vector2.ZERO
	tune_acc = 0.0
	pressed.clear()
	return out


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if stick_index >= 0:
		draw_circle(stick_origin, 70.0 * s, Color(1, 1, 1, 0.08))
		draw_arc(stick_origin, 70.0 * s, 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)
		var knob := stick_origin + (stick_pos - stick_origin).limit_length(70.0 * s)
		draw_circle(knob, 28.0 * s, Color(1.0, 0.68, 0.26, 0.45))
	else:
		var hint := Vector2(150 * s, size.y - 250 * s)
		draw_arc(hint, 60.0 * s, 0, TAU, 40, Color(1, 1, 1, 0.12), 2.0)
		draw_string(font, hint + Vector2(-22 * s, 5 * s), "MOVE", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s), Color(1, 1, 1, 0.25))
	for b in buttons:
		var id := String(b.id)
		var lit: bool = held.has(id) or bool(toggles.get(id, false))
		var c := Color(0.1, 0.12, 0.14, 0.55)
		draw_circle(b.pos, b.r, c)
		draw_arc(b.pos, b.r, 0, TAU, 32, UI.AMBER if lit else Color(1, 1, 1, 0.35), 2.5 * s, true)
		var fs := int(maxf(10.0, float(b.r) * 0.36))
		var w := font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, b.pos + Vector2(-w * 0.5, fs * 0.35), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			UI.AMBER if lit else Color(1, 1, 1, 0.8))
	if radio_rect.size.x > 0.0:
		draw_string(font, radio_rect.position + Vector2(radio_rect.size.x * 0.5 - 70 * s, -8 * s), "< drag dial to tune >",
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * s), Color(1, 1, 1, 0.45))
