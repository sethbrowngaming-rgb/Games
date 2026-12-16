class_name TouchControls
extends Control
## Multi-touch layout: floating stick on the left, drag-to-look on the right, a rotary
## tuning dial, and action buttons. Each finger is tracked by its touch index.

var move := Vector2.ZERO
var look := Vector2.ZERO
var dial_delta := 0.0
var held := {}
var pressed := {}
var switches_visible := false
var dial_value := 98.0
var _fingers := {}
var font: Font = ThemeDB.fallback_font

func _ready() -> void:
	set_anchors_and_offsets_preset.call_deferred(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func dial_center() -> Vector2:
	return Vector2(size.x - 150, size.y - 150)

func buttons() -> Array:
	var s := size
	var out := [
		{"id": "use", "label": "USE", "at": Vector2(s.x - 330, s.y - 110), "r": 58.0},
		{"id": "detune", "label": "DE-TUNE", "at": Vector2(s.x - 330, s.y - 250), "r": 52.0},
		{"id": "gain", "label": "GAIN", "at": Vector2(s.x - 175, s.y - 335), "r": 46.0},
		{"id": "decoy", "label": "DECOY", "at": Vector2(s.x - 455, s.y - 100), "r": 46.0},
		{"id": "flare", "label": "EMP", "at": Vector2(s.x - 450, s.y - 215), "r": 46.0},
		{"id": "flashlight", "label": "LIGHT", "at": Vector2(s.x - 60, s.y - 345), "r": 42.0},
		{"id": "sprint", "label": "RUN", "at": Vector2(285, s.y - 90), "r": 46.0},
		{"id": "crouch", "label": "CROUCH", "at": Vector2(285, s.y - 210), "r": 46.0},
		{"id": "pause", "label": "II", "at": Vector2(s.x - 48, 48), "r": 34.0},
	]
	if switches_visible:
		for i in 4:
			out.append({"id": "sw%d" % (i + 1), "label": str(i + 1), "at": Vector2(s.x * 0.5 - 180 + i * 120, s.y * 0.76), "r": 50.0})
	return out

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var f: Dictionary = _fingers[event.index]
		match f.kind:
			"stick":
				move = ((event.position - f.origin) / 85.0).limit_length(1.0)
			"look":
				look += event.relative
			"dial":
				var a: float = (event.position - dial_center()).angle()
				var d := wrapf(a - f.angle, -PI, PI)
				f.angle = a
				dial_delta += d * 1.6

func _down(index: int, at: Vector2) -> void:
	for b in buttons():
		if at.distance_to(b.at) <= b.r * 1.12:
			_fingers[index] = {"kind": "button", "id": b.id}
			held[b.id] = true
			pressed[b.id] = true
			return
	if at.distance_to(dial_center()) < 135:
		_fingers[index] = {"kind": "dial", "angle": (at - dial_center()).angle()}
	elif at.x < size.x * 0.4:
		_fingers[index] = {"kind": "stick", "origin": at}
	else:
		_fingers[index] = {"kind": "look"}

func _up(index: int) -> void:
	if not _fingers.has(index):
		return
	var f: Dictionary = _fingers[index]
	if f.kind == "stick":
		move = Vector2.ZERO
	elif f.kind == "button":
		held.erase(f.id)
	_fingers.erase(index)

func release_all() -> void:
	_fingers.clear()
	held.clear()
	pressed.clear()
	move = Vector2.ZERO
	look = Vector2.ZERO
	dial_delta = 0.0

func _draw() -> void:
	var ink := Color(0.55, 1.0, 0.72, 0.55)
	for b in buttons():
		draw_circle(b.at, b.r, Color(0, 0.05, 0.02, 0.6 if held.has(b.id) else 0.34))
		draw_arc(b.at, b.r, 0, TAU, 40, ink, 2.0)
		var fs := 22 if b.r > 45 else 18
		draw_string(font, b.at + Vector2(-b.r, fs * 0.36), b.label, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, fs, ink)
	var c := dial_center()
	draw_circle(c, 122, Color(0, 0.05, 0.02, 0.38))
	draw_arc(c, 122, 0, TAU, 64, ink, 2.5)
	draw_arc(c, 78, 0, TAU, 48, Color(ink, 0.25), 2.0)
	for i in 40:
		var a := i * TAU / 40.0
		draw_line(c + Vector2.from_angle(a) * 108, c + Vector2.from_angle(a) * 120, Color(ink, 0.4), 2)
	var ang := (dial_value - 88.0) * 1.0 / 1.6
	draw_circle(c + Vector2.from_angle(ang) * 98, 17, Color(1.0, 0.7, 0.3, 0.85))
	draw_string(font, c + Vector2(-90, 12), "%.1f" % dial_value, HORIZONTAL_ALIGNMENT_CENTER, 180, 42, Color(0.7, 1.0, 0.8, 0.9))
	draw_string(font, c + Vector2(-90, 42), "TUNE", HORIZONTAL_ALIGNMENT_CENTER, 180, 18, ink)
	var origin := Vector2(150, size.y - 150)
	for f in _fingers.values():
		if f.kind == "stick":
			origin = f.origin
	draw_arc(origin, 96, 0, TAU, 48, Color(ink, 0.35), 2.0)
	draw_circle(origin + move * 80, 42, Color(0.55, 1.0, 0.72, 0.28))
