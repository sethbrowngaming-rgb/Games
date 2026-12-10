class_name TouchControls
extends Control
## On-screen controls: floating joystick on the left, action buttons on the right.
## Multi-touch is tracked per finger index (the same pattern as the reference repos' multitouch demos), so the
## stick, a button and a pinch can all be active at the same time. With `mouse_emulation` the mouse acts as
## finger -1 so the layout can be tried on a desktop.

signal world_tap(screen_pos: Vector2)
signal pinch(ratio: float)

const STICK_R := 74.0
const DEAD := 0.12

var enabled := false
var mouse_emulation := false
var sim: Sim

var move := Vector2.ZERO
var silent_on := false
var act_held := false
var pulses := {}

var _fingers := {}            # index -> {role, origin, pos, t0, moved, button}
var _stick_idx := -999
var _hold_buttons := {}       # button name -> true while held
var _anim := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)
	set_process_input(true)


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		reset()
	visible = on
	queue_redraw()


func reset() -> void:
	_fingers.clear()
	_stick_idx = -999
	_hold_buttons.clear()
	move = Vector2.ZERO
	act_held = false
	pulses.clear()


func consume(name: String) -> bool:
	if pulses.has(name):
		pulses.erase(name)
		return true
	return false


# ------------------------------------------------------------------------------------------------
#  layout
# ------------------------------------------------------------------------------------------------

func _buttons() -> Dictionary:
	var w := size.x
	var h := size.y
	var b := {
		"ping": {"c": Vector2(w - 105.0, h - 118.0), "r": 62.0, "label": "PING", "hold": false},
		"act": {"c": Vector2(w - 250.0, h - 86.0), "r": 50.0, "label": "ACT", "hold": true},
		"mode": {"c": Vector2(w - 62.0, h - 252.0), "r": 36.0, "label": "MODE", "hold": false},
		"torch": {"c": Vector2(w - 160.0, h - 240.0), "r": 36.0, "label": "TORCH", "hold": false},
		"buoy": {"c": Vector2(w - 258.0, h - 196.0), "r": 36.0, "label": "BUOY", "hold": false},
		"freq": {"c": Vector2(w - 352.0, h - 62.0), "r": 34.0, "label": "FREQ", "hold": false},
		"silent": {"c": Vector2(w - 352.0, h - 150.0), "r": 34.0, "label": "QUIET", "hold": false},
		"pause": {"c": Vector2(38.0, h - 38.0), "r": 24.0, "label": "II", "hold": false},
	}
	if sim != null and sim.mode == Rules.Mode.POD:
		b["surface"] = {"c": Vector2(w - 160.0, h - 330.0), "r": 34.0, "label": "SURF", "hold": false}
	return b


func _button_at(p: Vector2) -> String:
	var bs := _buttons()
	for k in bs.keys():
		var d: Dictionary = bs[k]
		if p.distance_to(d.c) <= float(d.r) + 8.0:
			return String(k)
	return ""


func _in_stick_zone(p: Vector2) -> bool:
	return p.x < size.x * 0.42 and p.y > 150.0


# ------------------------------------------------------------------------------------------------
#  input
# ------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		_touch(int(event.index), event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(int(event.index), event.position)
	elif mouse_emulation and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(-1, event.position, event.pressed)
	elif mouse_emulation and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_drag(-1, event.position)


func _touch(idx: int, p: Vector2, pressed: bool) -> void:
	if pressed:
		var btn := _button_at(p)
		if btn != "":
			_fingers[idx] = {"role": "button", "button": btn, "pos": p, "origin": p, "t0": _anim, "moved": 0.0}
			_press(btn)
			return
		if _in_stick_zone(p) and _stick_idx == -999:
			_stick_idx = idx
			_fingers[idx] = {"role": "stick", "origin": p, "pos": p, "t0": _anim, "moved": 0.0, "button": ""}
			move = Vector2.ZERO
			return
		_fingers[idx] = {"role": "free", "origin": p, "pos": p, "t0": _anim, "moved": 0.0, "button": ""}
		return
	if not _fingers.has(idx):
		return
	var f: Dictionary = _fingers[idx]
	match String(f.role):
		"button":
			_release(String(f.button))
		"stick":
			_stick_idx = -999
			move = Vector2.ZERO
		"free":
			if _anim - float(f.t0) < 0.4 and float(f.moved) < 26.0 and not bool(f.get("pinched", false)):
				world_tap.emit(p)
	_fingers.erase(idx)


func _drag(idx: int, p: Vector2) -> void:
	if not _fingers.has(idx):
		return
	var f: Dictionary = _fingers[idx]
	var prev: Vector2 = f.pos
	f.pos = p
	f.moved = float(f.moved) + p.distance_to(prev)
	match String(f.role):
		"stick":
			var d := (p - (f.origin as Vector2)) / STICK_R
			if d.length() > 1.0:
				d = d.normalized()
			move = d if d.length() > DEAD else Vector2.ZERO
		"free":
			# pinch: two free fingers
			var other_idx := -999
			for k in _fingers.keys():
				if k != idx and String(_fingers[k].role) == "free":
					other_idx = int(k)
			if other_idx != -999:
				var o: Dictionary = _fingers[other_idx]
				var d_new := p.distance_to(o.pos)
				var d_old := prev.distance_to(o.pos)
				if d_old > 20.0 and d_new > 20.0:
					pinch.emit(d_new / d_old)
				f.pinched = true
				o.pinched = true


func _press(name: String) -> void:
	match name:
		"act":
			act_held = true
			pulses["act"] = true
		"silent":
			silent_on = not silent_on
		_:
			pulses[name] = true
	_hold_buttons[name] = true


func _release(name: String) -> void:
	_hold_buttons.erase(name)
	if name == "act":
		act_held = false


func _process(dt: float) -> void:
	_anim += dt
	if enabled:
		queue_redraw()


# ------------------------------------------------------------------------------------------------
#  drawing
# ------------------------------------------------------------------------------------------------

func _draw() -> void:
	if not enabled:
		return
	var font := ThemeDB.fallback_font
	# joystick
	var base := Vector2(140.0, size.y - 140.0)
	var knob := base
	var active := _stick_idx != -999 and _fingers.has(_stick_idx)
	if active:
		base = _fingers[_stick_idx].origin
		knob = base + move * STICK_R
	draw_circle(base, STICK_R, Color(0.05, 0.12, 0.16, 0.30 if active else 0.16))
	draw_arc(base, STICK_R, 0.0, TAU, 40, Color(0.86, 0.66, 0.30, 0.65 if active else 0.3), 3.0)
	draw_circle(knob, 30.0, Color(0.86, 0.66, 0.30, 0.55 if active else 0.25))
	draw_arc(knob, 30.0, 0.0, TAU, 24, Color(1.0, 0.92, 0.7, 0.8 if active else 0.35), 2.0)
	# buttons
	var bs := _buttons()
	for k in bs.keys():
		var d: Dictionary = bs[k]
		var c: Vector2 = d.c
		var r: float = d.r
		var down: bool = _hold_buttons.has(k) or (k == "silent" and silent_on)
		var fill := Color(0.04, 0.10, 0.14, 0.45)
		var edge := Color(0.86, 0.66, 0.30, 0.7)
		if k == "ping":
			fill = Color(0.05, 0.25, 0.30, 0.5)
			edge = Color(0.4, 0.95, 1.0, 0.85)
		if k == "act":
			fill = Color(0.28, 0.2, 0.06, 0.5)
		if down:
			fill = Color(0.9, 0.7, 0.3, 0.55)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 32, edge, 3.0)
		var label: String = d.label
		var sub := ""
		if sim != null:
			match k:
				"freq":
					sub = Rules.FREQ_NAMES[sim.freq_idx]
				"buoy":
					sub = "x%d" % sim.buoy_stock
				"silent":
					sub = "ON" if silent_on else "off"
				"mode":
					sub = Rules.MODE_NAMES[sim.mode]
			if k == "ping" and sim.ping_cd > 0.0:
				draw_arc(c, r - 6.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(sim.ping_cd / 0.7, 0.0, 1.0), 24, Color(1, 1, 1, 0.6), 4.0)
			if k == "torch" and sim.torch_cd > 0.0:
				draw_arc(c, r - 5.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(sim.torch_cd / 0.6, 0.0, 1.0), 24, Color(1, 0.6, 0.3, 0.7), 4.0)
		var fs := 18 if r > 45.0 else 13
		var dy := 6.0 if sub == "" else 1.0
		draw_string(font, c + Vector2(-r, dy), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(1, 1, 1, 0.95))
		if sub != "":
			draw_string(font, c + Vector2(-r, 15.0), sub, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 11, Color(1.0, 0.92, 0.6, 0.95))
