class_name RigScreen
extends Control
## Draws the face of the rig's CRT into a SubViewport.

var sim: Sim
var clock := 0.0
var font: Font = ThemeDB.fallback_font

func _txt(at: Vector2, text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, at, text, align, width, size, col)

func _draw() -> void:
	if sim == null:
		return
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.015, 0.045, 0.025))
	var dead := sim.battery <= 0.0
	if dead:
		if fmod(clock, 1.0) < 0.6:
			_txt(Vector2(0, h * 0.5), "NO POWER", 58, Color(0.9, 0.25, 0.1), HORIZONTAL_ALIGNMENT_CENTER, w)
		return
	var threat_side := sim.dial < Rules.THREAT_BAND_TOP
	var ink := Color(1.0, 0.68, 0.25) if threat_side else Color(0.42, 1.0, 0.6)
	var dim := Color(ink, 0.38)
	var locked := 0.0
	var hunting := sim.any_hunting()
	for s in sim.statics:
		locked = maxf(locked, s.lock)
	if hunting:
		ink = Color(1.0, 0.25, 0.15)
	# frequency
	_txt(Vector2(12, 84), "%.1f" % sim.dial, 86, ink if not sim.muted else dim)
	_txt(Vector2(262, 48), "MHz", 26, dim)
	_txt(Vector2(262, 82), "THREAT" if threat_side else "SALVAGE", 27, ink)
	# dial scale
	var x0 := 16.0
	var x1 := w - 16.0
	var split: float = lerpf(x0, x1, (Rules.THREAT_BAND_TOP - 88.0) / 20.0)
	draw_line(Vector2(x0, 108), Vector2(split, 108), Color(1.0, 0.6, 0.2, 0.7), 3)
	draw_line(Vector2(split, 108), Vector2(x1, 108), Color(0.4, 1.0, 0.6, 0.7), 3)
	for i in 21:
		var x: float = lerpf(x0, x1, i / 20.0)
		draw_line(Vector2(x, 102), Vector2(x, 114 if i % 5 else 120), dim, 2)
	var nx: float = lerpf(x0, x1, (sim.dial - 88.0) / 20.0)
	draw_rect(Rect2(nx - 3, 96, 6, 30), ink)
	# scope
	var sig := maxf(sim.signal_loot, sim.danger)
	if sim.muted:
		sig = 0.0
	var mid := 174.0
	draw_rect(Rect2(14, 132, w - 28, 84), Color(ink, 0.06))
	var pts := PackedVector2Array()
	var freq := 0.05 + sim.danger * 0.06
	for i in 94:
		var x := 16.0 + i * 3.95
		var y := sin(i * freq * 6.0 + clock * 9.0) * (4.0 + sig * 32.0)
		y += sin(i * 1.7 + clock * 31.0) * (2.0 + sim.danger * 11.0)
		if sim.muted:
			y = 0.0
		pts.append(Vector2(x, mid + clampf(y, -40, 40)))
	draw_polyline(pts, ink, 2.5)
	if sim.muted:
		_txt(Vector2(0, 160), "DE-TUNED", 34, Color(0.7, 0.8, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
	elif hunting:
		if fmod(clock, 0.5) < 0.32:
			_txt(Vector2(0, 158), "!! IT HEARS YOU !!", 34, Color(1, 0.3, 0.2), HORIZONTAL_ALIGNMENT_CENTER, w)
	elif locked > 0.08:
		_txt(Vector2(0, 156), "LOCKING", 28, Color(1, 0.45, 0.2), HORIZONTAL_ALIGNMENT_CENTER, w)
		draw_rect(Rect2(90, 196, 220 * locked, 12), Color(1, 0.3, 0.15))
		draw_rect(Rect2(90, 196, 220, 12), Color(1, 0.3, 0.15, 0.5), false, 2)
	if sim.gain:
		_txt(Vector2(20, 156), "GAIN", 24, Color(1, 0.8, 0.3))
	# battery
	_txt(Vector2(16, 250), "BAT", 24, dim)
	var b := sim.battery / 100.0
	var bc := ink if b > 0.25 else Color(1, 0.3, 0.15)
	draw_rect(Rect2(66, 230, 124, 24), dim, false, 2)
	draw_rect(Rect2(69, 233, 118 * b, 18), bc)
	_txt(Vector2(196, 251), "%d%%" % int(ceil(sim.battery)), 26, bc)
	# health tubes
	for i in Rules.MAX_HP:
		var c := Vector2(294 + i * 36, 242)
		var on := i < sim.hp
		draw_circle(c, 14, Color(1.0, 0.55, 0.15, 0.95) if on else Color(0.3, 0.1, 0.05, 0.6))
		draw_arc(c, 14, 0, TAU, 20, dim, 2)
	# tools, water, dead air
	_txt(Vector2(16, 288), "DECOY %d   EMP %d" % [sim.decoys, sim.flares], 24, ink)
	if sim.surge:
		if fmod(clock, 0.7) < 0.45:
			_txt(Vector2(236, 288), "DEAD AIR", 28, Color(1, 0.25, 0.15))
	elif sim.water_depth > 0.05 and fmod(clock, 4.0) > 2.0:
		_txt(Vector2(236, 288), "H2O %.2fm" % sim.water_depth, 24, Color(0.4, 0.8, 1.0))
	else:
		var tl := int(ceil(sim.time_left))
		var tc := ink if sim.time_left > 30.0 else Color(1, 0.3, 0.15)
		_txt(Vector2(236, 288), "AIR %d:%02d" % [tl / 60, tl % 60], 28, tc)
	for y in range(0, int(h), 4):
		draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.16), 1)
