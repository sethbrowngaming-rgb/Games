extends Control
## The diegetic cockpit: brass frame, analogue gauges, tactile breakers, cracked glass.
## Reads the Sim, draws everything with _draw(), and publishes clickable regions.

const R = preload("res://scripts/rules.gd")

const GLASS := Rect2(150, 36, 980, 460)
const BRASS := Color(0.74, 0.52, 0.2)
const BRASS_D := Color(0.42, 0.28, 0.11)
const IRON := Color(0.075, 0.09, 0.1)
const IRON2 := Color(0.12, 0.14, 0.15)
const AMBER := Color(1.0, 0.72, 0.28)
const GREEN := Color(0.4, 0.95, 0.5)
const RED := Color(1.0, 0.26, 0.2)
const CREAM := Color(0.9, 0.84, 0.68)
const SW := 1280.0
const SH := 720.0

const SimC = preload("res://scripts/sim.gd")
var sim: SimC
var buttons: Array = []
var msgs: Array = []
var touch_mode := false
var time_s := 0.0
var flash := 0.0
var hud_on := true
var frame_on := true
var hover_id := ""
var mouse_pos := Vector2.ZERO
var pressed := {}
var cracks: Array = []
var rim: PackedVector2Array = PackedVector2Array()
var fillets: Array = []
var font: Font
var sweep_t := 0.0
var last_hull := 100.0
var stick_vec := Vector2.ZERO
var stick_origin := Vector2(120, 400)
var rng := RandomNumberGenerator.new()
var boot_t := 0.0
var contract_name := ""


func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_shapes()


func _build_shapes() -> void:
	var r := 46.0
	var g := GLASS
	rim = PackedVector2Array()
	var corners: Array = [
		[Vector2(g.position.x + r, g.position.y + r), PI, 1.5 * PI],
		[Vector2(g.end.x - r, g.position.y + r), 1.5 * PI, 2.0 * PI],
		[Vector2(g.end.x - r, g.end.y - r), 0.0, 0.5 * PI],
		[Vector2(g.position.x + r, g.end.y - r), 0.5 * PI, PI],
	]
	fillets.clear()
	var corner_pts: Array = [g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)]
	for i in range(4):
		var ctr: Vector2 = corners[i][0]
		var a0: float = corners[i][1]
		var a1: float = corners[i][2]
		var poly := PackedVector2Array()
		poly.append(corner_pts[i])
		for k in range(13):
			var a := lerpf(a0, a1, float(k) / 12.0)
			var p := ctr + Vector2(cos(a), sin(a)) * r
			poly.append(p)
			rim.append(p)
		fillets.append(poly)
	rim.append(rim[0])


func build_cracks(seed_v: int) -> void:
	rng.seed = seed_v
	cracks.clear()
	for k in range(7):
		var side := rng.randi() % 4
		var p := Vector2.ZERO
		match side:
			0:
				p = Vector2(rng.randf_range(GLASS.position.x + 60, GLASS.end.x - 60), GLASS.position.y)
			1:
				p = Vector2(GLASS.end.x, rng.randf_range(GLASS.position.y + 60, GLASS.end.y - 60))
			2:
				p = Vector2(rng.randf_range(GLASS.position.x + 60, GLASS.end.x - 60), GLASS.end.y)
			_:
				p = Vector2(GLASS.position.x, rng.randf_range(GLASS.position.y + 60, GLASS.end.y - 60))
		var ctr := GLASS.get_center()
		var dir := (ctr - p).normalized().rotated(rng.randf_range(-0.7, 0.7))
		var pts := PackedVector2Array()
		pts.append(p)
		var branches: Array = []
		for s in range(8):
			p += dir * rng.randf_range(22, 46)
			dir = dir.rotated(rng.randf_range(-0.5, 0.5))
			pts.append(p)
			if s > 1 and rng.randf() < 0.45:
				var bp := PackedVector2Array()
				var q := p
				var bd := dir.rotated(rng.randf_range(0.6, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0))
				bp.append(q)
				for u in range(3):
					q += bd * rng.randf_range(14, 28)
					bd = bd.rotated(rng.randf_range(-0.4, 0.4))
					bp.append(q)
				branches.append(bp)
		cracks.append({"pts": pts, "br": branches, "at": 88.0 - float(k) * 11.0})


func attach(p_sim) -> void:
	sim = p_sim
	msgs.clear()
	pressed.clear()
	flash = 0.0
	last_hull = float(sim.hull)
	boot_t = 0.0
	build_cracks(int(sim.contract["seed"]) * 7 + 3)


func push_msg(text: String, dur: float = 4.0) -> void:
	for m in msgs:
		if m["text"] == text and m["age"] < 1.0:
			return
	msgs.append({"text": text, "age": 0.0, "dur": dur})
	if msgs.size() > 4:
		msgs.pop_front()


func press(id: String) -> void:
	pressed[id] = 0.22


func hit_test(p: Vector2) -> String:
	for i in range(buttons.size() - 1, -1, -1):
		var b: Dictionary = buttons[i]
		if (b["rect"] as Rect2).has_point(p):
			return String(b["id"])
	return ""


func in_glass(p: Vector2) -> bool:
	return GLASS.has_point(p)


func glass_aim(p: Vector2) -> Vector2:
	var c := GLASS.get_center()
	return Vector2(clampf((p.x - c.x) / (GLASS.size.x * 0.5), -1.0, 1.0), clampf((p.y - c.y) / (GLASS.size.y * 0.5), -1.0, 1.0))


func _process(dt: float) -> void:
	time_s += dt
	boot_t += dt
	for k in pressed.keys():
		pressed[k] = float(pressed[k]) - dt
		if float(pressed[k]) <= 0.0:
			pressed.erase(k)
	for m in msgs:
		m["age"] = float(m["age"]) + dt
	while msgs.size() > 0 and float(msgs[0]["age"]) > float(msgs[0]["dur"]) + 0.6:
		msgs.pop_front()
	if sim != null:
		var h: float = float(sim.hull)
		if h < last_hull - 0.5:
			flash = 1.0
		last_hull = h
	flash = maxf(0.0, flash - dt * 1.8)
	queue_redraw()


# ===================================================================== helpers
func _txt(s: String, pos: Vector2, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(font, pos, s, align, width, size, col)


func _bolt(p: Vector2, r: float = 3.0) -> void:
	draw_circle(p, r, BRASS_D)
	draw_circle(p + Vector2(-0.6, -0.6), r * 0.6, BRASS)


func _panel(r: Rect2, col: Color = IRON2) -> void:
	draw_rect(r, col, true)
	draw_rect(r, BRASS_D, false, 2.0)
	_bolt(r.position + Vector2(6, 6))
	_bolt(Vector2(r.end.x - 6, r.position.y + 6))
	_bolt(Vector2(r.position.x + 6, r.end.y - 6))
	_bolt(r.end - Vector2(6, 6))


func _dial(c: Vector2, r: float, frac: float, title: String, readout: String, red_from: float = -1.0, red_to: float = -1.0, ticks: int = 10, alarm: bool = false) -> void:
	var a0 := 0.75 * PI
	var sweep := 1.5 * PI
	draw_circle(c, r + 5.0, BRASS_D)
	draw_circle(c, r + 2.0, BRASS)
	draw_circle(c, r - 2.0, Color(0.93, 0.88, 0.74) if not alarm or fmod(time_s, 0.5) < 0.25 else Color(1.0, 0.7, 0.6))
	if red_from >= 0.0:
		draw_arc(c, r - 8.0, a0 + red_from * sweep, a0 + red_to * sweep, 16, Color(0.8, 0.12, 0.1), 5.0, true)
	draw_arc(c, r - 4.0, a0, a0 + sweep, 36, Color(0.15, 0.12, 0.08), 1.2, true)
	for i in range(ticks + 1):
		var f := float(i) / float(ticks)
		var a := a0 + f * sweep
		var d := Vector2(cos(a), sin(a))
		var l := 0.2 if i % 5 == 0 or ticks <= 10 else 0.1
		draw_line(c + d * (r - 5.0), c + d * (r - 5.0 - r * l), Color(0.1, 0.08, 0.05), 1.6 if l > 0.15 else 1.0, true)
	_txt(title, c + Vector2(-r, r * 0.46), int(r * 0.2), Color(0.2, 0.15, 0.08), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	_txt(readout, c + Vector2(-r, r * 0.78), int(r * 0.27), Color(0.35, 0.1, 0.06), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)
	var fv := clampf(frac, 0.0, 1.0) + sin(time_s * 17.0 + r) * 0.004
	var na := a0 + clampf(fv, 0.0, 1.0) * sweep
	var nd := Vector2(cos(na), sin(na))
	draw_line(c - nd * r * 0.12, c + nd * r * 0.8, Color(0.55, 0.06, 0.04), 2.6, true)
	draw_circle(c, r * 0.1, Color(0.18, 0.13, 0.08))
	# glass glint
	draw_arc(c, r - 6.0, 3.6, 4.4, 8, Color(1, 1, 1, 0.22), 3.0, true)


func _button(rect: Rect2, id: String, label: String, sub: String = "", enabled: bool = true, lit: bool = false, hot: Color = AMBER) -> void:
	buttons.append({"rect": rect, "id": id})
	var pr := pressed.has(id)
	var hov := hover_id == id
	var base := IRON2
	if lit:
		base = base.lerp(hot, 0.35)
	if pr:
		base = base.lerp(hot, 0.7)
	draw_rect(rect, base, true)
	draw_rect(rect, hot if (lit or hov) else BRASS_D, false, 2.0)
	var col := CREAM if enabled else Color(0.45, 0.42, 0.36)
	if pr:
		col = Color(0.1, 0.07, 0.03)
	_txt(label, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + (2.0 if sub != "" else 6.0)), 15, col, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)
	if sub != "":
		_txt(sub, Vector2(rect.position.x, rect.position.y + rect.size.y - 7.0), 11, col.darkened(0.25), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)


func _toggle(c: Vector2, id: String, label: String, on: bool, tripped: bool, key: String) -> void:
	var rect := Rect2(c.x - 34, c.y - 44, 68, 112)
	buttons.append({"rect": rect, "id": id})
	draw_rect(rect, IRON2, true)
	draw_rect(rect, BRASS_D, false, 2.0)
	draw_rect(Rect2(c.x - 11, c.y - 24, 22, 48), Color(0.03, 0.04, 0.05), true)
	var lever_end := c + Vector2(0, -26 if on else 26)
	if pressed.has(id):
		lever_end += Vector2(0, -3 if on else 3)
	draw_line(c, lever_end, Color(0.65, 0.65, 0.68), 7.0, true)
	draw_circle(lever_end, 8.0, BRASS)
	draw_circle(lever_end + Vector2(-2, -2), 3.0, Color(1.0, 0.9, 0.6))
	var lamp := GREEN if on else Color(0.25, 0.08, 0.06)
	if tripped:
		lamp = RED if fmod(time_s, 0.4) < 0.2 else Color(0.3, 0.05, 0.05)
	draw_circle(c + Vector2(0, -36), 5.0, lamp)
	if on and not tripped:
		draw_circle(c + Vector2(0, -36), 9.0, Color(lamp.r, lamp.g, lamp.b, 0.2))
	_txt(label, Vector2(c.x - 34, c.y + 44), 13, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 68.0)
	_txt(key, Vector2(c.x - 34, c.y + 60), 11, Color(0.6, 0.5, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 68.0)


func _bar(rect: Rect2, frac: float, col: Color, label: String, vertical: bool = false) -> void:
	draw_rect(rect, Color(0.02, 0.03, 0.03), true)
	var f := clampf(frac, 0.0, 1.0)
	if vertical:
		var h := rect.size.y * f
		draw_rect(Rect2(rect.position.x, rect.end.y - h, rect.size.x, h), col, true)
	else:
		draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x * f, rect.size.y), col, true)
	draw_rect(rect, BRASS_D, false, 1.5)
	if label != "":
		_txt(label, Vector2(rect.position.x, rect.position.y - 4), 11, CREAM, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x)


# ===================================================================== main draw
func _draw() -> void:
	buttons.clear()
	if sim == null or not visible:
		return
	if frame_on:
		_draw_frame()
	_draw_glass_overlays()
	if frame_on:
		_draw_left_panel()
		_draw_right_panel()
		_draw_console()
	if touch_mode:
		_draw_touch()
	_draw_messages()


func _draw_frame() -> void:
	var g := GLASS
	draw_rect(Rect2(0, 0, SW, g.position.y), IRON, true)
	draw_rect(Rect2(0, g.end.y, SW, SH - g.end.y), IRON, true)
	draw_rect(Rect2(0, g.position.y, g.position.x, g.size.y), IRON, true)
	draw_rect(Rect2(g.end.x, g.position.y, SW - g.end.x, g.size.y), IRON, true)
	for poly in fillets:
		draw_colored_polygon(poly, IRON)
	draw_polyline(rim, BRASS_D, 12.0, true)
	draw_line(Vector2(g.position.x + 46, g.position.y), Vector2(g.end.x - 46, g.position.y), BRASS_D, 12.0, true)
	draw_line(Vector2(g.position.x + 46, g.end.y), Vector2(g.end.x - 46, g.end.y), BRASS_D, 12.0, true)
	draw_line(Vector2(g.position.x, g.position.y + 46), Vector2(g.position.x, g.end.y - 46), BRASS_D, 12.0, true)
	draw_line(Vector2(g.end.x, g.position.y + 46), Vector2(g.end.x, g.end.y - 46), BRASS_D, 12.0, true)
	draw_polyline(rim, BRASS, 5.0, true)
	for i in range(0, 980, 49):
		_bolt(Vector2(g.position.x + 20 + float(i), g.position.y - 8))
		_bolt(Vector2(g.position.x + 20 + float(i), g.end.y + 8))
	for i in range(0, 460, 46):
		_bolt(Vector2(g.position.x - 8, g.position.y + 20 + float(i)))
		_bolt(Vector2(g.end.x + 8, g.position.y + 20 + float(i)))
	# top plate
	_txt("ECHO BELL  MK II", Vector2(g.position.x + 60, 22), 15, BRASS, HORIZONTAL_ALIGNMENT_LEFT)
	if contract_name != "":
		_txt(contract_name, Vector2(g.end.x - 360, 22), 14, Color(0.7, 0.55, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, 300.0)


func _draw_glass_overlays() -> void:
	var g := GLASS
	var c := g.get_center()
	var hull: float = sim.hull
	# edge vignette, drawn as nested translucent rings
	for i in range(8):
		var k := float(i)
		var a := 0.07 * (8.0 - k) / 8.0
		draw_rect(Rect2(g.position + Vector2(k * 7, k * 7), g.size - Vector2(k * 14, k * 14)), Color(0, 0.03, 0.05, a), false, 8.0)
	# cracks
	for cr in cracks:
		if hull < float(cr["at"]):
			var pts: PackedVector2Array = cr["pts"]
			draw_polyline(pts, Color(0.85, 0.95, 1.0, 0.55), 1.5, true)
			draw_polyline(pts, Color(0, 0, 0, 0.35), 3.2, true)
			for bp in cr["br"]:
				draw_polyline(bp, Color(0.85, 0.95, 1.0, 0.4), 1.0, true)
	# leaks
	for i in range(sim.leaks.size()):
		var lk: Dictionary = sim.leaks[i]
		var ang: float = lk["ang"]
		var d := Vector2(cos(ang), sin(ang))
		var p := Vector2(c.x + d.x * g.size.x * 0.46, c.y + d.y * g.size.y * 0.46)
		for k in range(10):
			var ph := fmod(time_s * 1.6 + float(k) * 0.11 + float(i), 1.0)
			var off := Vector2(sin(float(k) * 3.1 + float(i)) * 6.0, ph * 70.0)
			draw_circle(p + off, 2.6 * (1.0 - ph) + 0.8, Color(0.55, 0.9, 1.0, 0.8 * (1.0 - ph)))
		draw_circle(p, 5.0, Color(0.2, 0.5, 0.65, 0.9))
		draw_arc(p, 11.0 + sin(time_s * 6.0) * 1.5, 0, TAU, 14, Color(1.0, 0.8, 0.3, 0.7), 2.0, true)
		if sim.foam_left > 0:
			buttons.append({"rect": Rect2(p.x - 22, p.y - 22, 44, 60), "id": "leak:" + str(i)})
	# damage flash
	if flash > 0.01:
		draw_rect(g, Color(0.9, 0.05, 0.03, flash * 0.2), true)
	# EMP static
	if sim.emp_t > 0.0:
		var rr := RandomNumberGenerator.new()
		rr.seed = int(time_s * 24.0)
		draw_rect(g, Color(0.0, 0.05, 0.1, 0.55), true)
		for k in range(34):
			var y := g.position.y + rr.randf() * g.size.y
			var x := g.position.x + rr.randf() * g.size.x
			draw_line(Vector2(x, y), Vector2(x + rr.randf() * 140.0, y), Color(0.5, 0.8, 1.0, rr.randf() * 0.45), 1.5)
		_txt("BREAKERS TRIPPED  " + str(snappedf(sim.emp_t, 0.1)) + " s", Vector2(g.position.x, c.y - 70), 24, Color(1.0, 0.4, 0.3), HORIZONTAL_ALIGNMENT_CENTER, g.size.x)
	# reticle
	if hud_on:
		_draw_reticle(c)
		_draw_compass()
		_draw_alerts()
	if sim.battery <= 0.0:
		draw_rect(g, Color(0, 0, 0, 0.6), true)
		_txt("BATTERY DEAD", Vector2(g.position.x, c.y), 30, RED, HORIZONTAL_ALIGNMENT_CENTER, g.size.x)


func _draw_reticle(c: Vector2) -> void:
	var col := Color(0.6, 1.0, 0.8, 0.85) if sim.power_on(2) else Color(0.5, 0.4, 0.4, 0.5)
	if sim.wide_mode:
		draw_arc(c, 30.0, 0, TAU, 40, col, 1.6, true)
		for i in range(12):
			var a := float(i) / 12.0 * TAU + time_s * 0.15
			draw_arc(c, 62.0, a, a + 0.28, 6, Color(col.r, col.g, col.b, 0.5), 1.4, true)
		draw_circle(c, 2.0, col)
	else:
		draw_line(c + Vector2(-26, 0), c + Vector2(-8, 0), col, 1.6, true)
		draw_line(c + Vector2(8, 0), c + Vector2(26, 0), col, 1.6, true)
		draw_line(c + Vector2(0, -26), c + Vector2(0, -8), col, 1.6, true)
		draw_line(c + Vector2(0, 8), c + Vector2(0, 26), col, 1.6, true)
		draw_arc(c, 14.0, 0, TAU, 24, Color(col.r, col.g, col.b, 0.6), 1.2, true)
	var cdmax: float = R.WIDE_CD if sim.wide_mode else R.NARROW_CD
	if sim.ping_cd > 0.0:
		var f: float = 1.0 - sim.ping_cd / cdmax
		draw_arc(c, 38.0, -PI / 2.0, -PI / 2.0 + TAU * f, 48, Color(1.0, 0.75, 0.3, 0.9), 3.0, true)
	if sim.claw["active"]:
		var ph: String = sim.claw["phase"]
		var f2: float = float(sim.claw["t"]) / maxf(0.01, float(sim.claw["need"]))
		draw_arc(c, 46.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(f2, 0.0, 1.0), 48, Color(0.5, 0.9, 1.0, 0.95), 4.0, true)
		_txt(ph.to_upper() + "...", c + Vector2(-80, 72), 14, Color(0.6, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 160.0)


func _draw_compass() -> void:
	var g := GLASS
	var cx := g.get_center().x
	var y := g.position.y + 16.0
	draw_rect(Rect2(cx - 190, y - 4, 380, 26), Color(0, 0.03, 0.04, 0.5), true)
	var hd: float = fposmod(-rad_to_deg(sim.heading), 360.0)
	for d in range(-70, 71, 5):
		var deg := roundf(hd / 5.0) * 5.0 + float(d)
		var off := (deg - hd) * 2.7
		if absf(off) > 185.0:
			continue
		var big := int(fposmod(deg, 15.0)) == 0
		draw_line(Vector2(cx + off, y), Vector2(cx + off, y + (10.0 if big else 5.0)), Color(0.6, 1.0, 0.8, 0.8), 1.2)
		if big:
			var dd := int(fposmod(deg, 360.0))
			var lab := str(dd)
			_txt(lab, Vector2(cx + off - 14, y + 22), 10, Color(0.6, 1.0, 0.8, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 28.0)
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 5, y - 6), Vector2(cx + 5, y - 6), Vector2(cx, y + 2)]), AMBER)
	_txt(str(int(hd)) + "°", Vector2(cx - 30, y - 8), 12, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 60.0)


func _draw_alerts() -> void:
	var g := GLASS
	var y := g.end.y - 30.0
	var on := fmod(time_s, 0.8) < 0.5
	var alerts: Array = []
	if sim.oxygen < 18.0:
		alerts.append("LOW OXYGEN")
	if sim.hull < 25.0:
		alerts.append("HULL FAILING")
	if sim.battery < 18.0 and sim.battery > 0.0:
		alerts.append("LOW BATTERY")
	if sim.depth() > sim.hull_rating - 6.0:
		alerts.append("HULL RATING " + str(int(sim.hull_rating)) + " m")
	if sim.depth() > sim.hull_rating + 12.0:
		alerts.append("HULL CRUSHING")
	if alerts.is_empty() or not on:
		return
	_txt("  ".join(alerts), Vector2(g.position.x, y - 120.0), 22, RED, HORIZONTAL_ALIGNMENT_CENTER, g.size.x)


func _draw_messages() -> void:
	var g := GLASS
	var y := g.end.y - 28.0
	for i in range(msgs.size() - 1, -1, -1):
		var m: Dictionary = msgs[i]
		var a := 1.0
		var age: float = m["age"]
		var dur: float = m["dur"]
		if age < 0.15:
			a = age / 0.15
		if age > dur:
			a = 1.0 - (age - dur) / 0.6
		a = clampf(a, 0.0, 1.0)
		var s: String = m["text"]
		var w := float(s.length()) * 8.6 + 28.0
		var cx := g.get_center().x
		draw_rect(Rect2(cx - w * 0.5, y - 20.0, w, 28.0), Color(0.0, 0.03, 0.04, 0.62 * a), true)
		draw_rect(Rect2(cx - w * 0.5, y - 20.0, 3.0, 28.0), Color(AMBER.r, AMBER.g, AMBER.b, a), true)
		_txt(s, Vector2(cx - w * 0.5, y), 16, Color(AMBER.r, AMBER.g, AMBER.b, a), HORIZONTAL_ALIGNMENT_CENTER, w)
		y -= 34.0


func _draw_left_panel() -> void:
	_panel(Rect2(8, 44, 134, 448), Color(0.09, 0.105, 0.115))
	# depth dial
	var dmax := 340.0
	var rf: float = sim.hull_rating / dmax
	_dial(Vector2(75, 112), 54.0, sim.depth() / dmax, "DEPTH m", str(int(sim.depth())), rf, 1.0, 17, sim.depth() > sim.hull_rating - 6.0)
	_txt(R.ZONES[sim.zone()]["name"].to_upper(), Vector2(12, 190), 11, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	# hull dial
	_dial(Vector2(75, 260), 44.0, sim.hull / 100.0, "HULL", str(int(sim.hull)) + "%", 0.0, 0.25, 10, sim.hull < 25.0)
	# vertical speed
	_txt("V.SPEED", Vector2(12, 330), 11, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	var vs: float = sim.vel.y
	var vc := Vector2(75, 360)
	draw_rect(Rect2(25, 340, 100, 40), Color(0.02, 0.03, 0.03), true)
	draw_rect(Rect2(25, 340, 100, 40), BRASS_D, false, 1.5)
	draw_line(Vector2(75, 342), Vector2(75, 378), Color(0.4, 0.4, 0.4), 1.0)
	var bx := clampf(vs / 4.0, -1.0, 1.0) * 48.0
	draw_rect(Rect2(minf(75.0, 75.0 + bx), 350, absf(bx), 20), GREEN if vs < 0.0 else AMBER, true)
	_txt(("+" if vs >= 0.0 else "") + str(snappedf(vs, 0.1)), Vector2(12, 394), 12, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	# thrust
	_txt("THRUST", Vector2(12, 416), 11, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	draw_rect(Rect2(25, 422, 100, 14), Color(0.02, 0.03, 0.03), true)
	draw_rect(Rect2(25, 422, 100, 14), BRASS_D, false, 1.5)
	var tb: float = sim.thrust * 48.0
	draw_rect(Rect2(minf(75.0, 75.0 + tb), 424, absf(tb), 10), AMBER, true)
	draw_line(Vector2(75, 422), Vector2(75, 436), Color(0.5, 0.5, 0.5), 1.0)
	# speed
	var sp: float = Vector2(sim.vel.x, sim.vel.z).length()
	_txt(str(snappedf(sp, 0.1)) + " m/s", Vector2(12, 458), 14, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	_txt("W/S  A/D", Vector2(12, 480), 10, Color(0.55, 0.48, 0.32), HORIZONTAL_ALIGNMENT_CENTER, 126.0)


func _draw_right_panel() -> void:
	_panel(Rect2(1138, 44, 134, 448), Color(0.09, 0.105, 0.115))
	# clipboard
	var cb := Rect2(1148, 54, 114, 190)
	draw_rect(cb, Color(0.46, 0.3, 0.14), true)
	draw_rect(Rect2(cb.position.x + 6, cb.position.y + 16, cb.size.x - 12, cb.size.y - 22), Color(0.88, 0.84, 0.7), true)
	draw_rect(Rect2(cb.position.x + 36, cb.position.y + 4, 42, 14), Color(0.65, 0.65, 0.68), true)
	_txt("SALVAGE ORDER", Vector2(cb.position.x + 6, cb.position.y + 34), 11, Color(0.2, 0.12, 0.06), HORIZONTAL_ALIGNMENT_CENTER, cb.size.x - 12)
	var y := cb.position.y + 56.0
	for ts in sim.targets_status():
		var nm: String = R.ITEMS[ts["type"]]["name"]
		var done: bool = int(ts["have"]) >= int(ts["need"])
		var col := Color(0.12, 0.35, 0.15) if done else Color(0.25, 0.12, 0.06)
		_txt(nm.substr(0, 14), Vector2(cb.position.x + 10, y), 11, col, HORIZONTAL_ALIGNMENT_LEFT)
		_txt(str(ts["have"]) + "/" + str(ts["need"]), Vector2(cb.position.x + 10, y + 14), 12, col, HORIZONTAL_ALIGNMENT_RIGHT, cb.size.x - 30)
		if done:
			draw_line(Vector2(cb.position.x + 10, y - 4), Vector2(cb.end.x - 12, y - 4), Color(0.1, 0.3, 0.12, 0.9), 2.0)
		y += 34.0
	_txt("Surface when done", Vector2(cb.position.x + 6, cb.end.y - 10), 10, Color(0.3, 0.2, 0.1), HORIZONTAL_ALIGNMENT_CENTER, cb.size.x - 12)
	# cargo rack
	_txt("CARGO RACK", Vector2(1142, 270), 12, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	var cn: int = sim.cargo.size()
	for i in range(R.MAX_CARGO):
		var r := Rect2(1150 + float(i % 4) * 28.0, 278.0 + float(i / 4) * 28.0, 24, 24)
		draw_rect(r, Color(0.03, 0.04, 0.04), true)
		draw_rect(r, BRASS_D, false, 1.0)
		if i < cn:
			var ty: String = sim.cargo[i]["type"]
			var cc := Color(0.7, 0.45, 0.2)
			match ty:
				"safe":
					cc = Color(0.3, 0.5, 0.35)
				"box":
					cc = Color(1.0, 0.45, 0.1)
				"log":
					cc = Color(0.9, 0.8, 0.5)
				"ti":
					cc = Color(0.8, 0.88, 1.0)
				"helmet":
					cc = Color(0.85, 0.6, 0.2)
				"crate":
					cc = Color(0.5, 0.32, 0.15)
			draw_rect(r.grow(-3), cc, true)
	var wt: float = sim.cargo_weight()
	_bar(Rect2(1150, 346, 110, 10), wt / 120.0, AMBER if wt < 70.0 else RED, "")
	_txt(str(int(wt)) + " kg", Vector2(1142, 374), 13, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 126.0)
	# supplies
	_txt("DECOYS  " + str(sim.decoys_left), Vector2(1148, 404), 12, CREAM)
	_txt("FOAM    " + str(sim.foam_left), Vector2(1148, 422), 12, CREAM)
	_txt("BLOW    " + str(sim.blow_charges), Vector2(1148, 440), 12, CREAM)
	_txt("T " + _clock(sim.t), Vector2(1142, 474), 14, GREEN, HORIZONTAL_ALIGNMENT_CENTER, 126.0)


func _clock(s: float) -> String:
	var m := int(s) / 60
	var sec := int(s) % 60
	return str(m) + ":" + ("0" if sec < 10 else "") + str(sec)


func _draw_console() -> void:
	draw_rect(Rect2(0, 500, SW, 220), Color(0.065, 0.078, 0.085), true)
	draw_line(Vector2(0, 500), Vector2(SW, 500), BRASS_D, 6.0)
	draw_line(Vector2(0, 503), Vector2(SW, 503), BRASS, 1.5)
	# gauges
	var o2f: float = sim.oxygen / 100.0
	_dial(Vector2(88, 604), 62.0, o2f, "OXYGEN", str(int(sim.oxygen)) + "%", 0.0, 0.18, 10, sim.oxygen < 18.0)
	var bf: float = sim.battery / sim.battery_cap
	_dial(Vector2(236, 604), 62.0, bf, "BATTERY", str(int(bf * 100.0)) + "%", 0.0, 0.12, 10, bf < 0.12)
	# noise gauge
	var nv: float = clampf(sqrt(maxf(sim.noise_level, 0.0) / 150.0), 0.0, 1.0)
	var nc := GREEN
	if sim.noise_level > 20.0:
		nc = AMBER
	if sim.noise_level > 55.0:
		nc = RED
	draw_rect(Rect2(330, 514, 520, 28), Color(0.02, 0.03, 0.03), true)
	draw_rect(Rect2(332, 516, 516.0 * nv, 24), nc, true)
	draw_rect(Rect2(330, 514, 520, 28), BRASS_D, false, 2.0)
	var hear_x := 332.0 + 516.0 * sqrt(R.NOISE_HEAR / 150.0)
	draw_line(Vector2(hear_x, 512), Vector2(hear_x, 544), Color(1, 1, 1, 0.6), 1.5)
	_txt("NOISE", Vector2(338, 534), 14, Color(0.05, 0.05, 0.05), HORIZONTAL_ALIGNMENT_LEFT)
	_txt("SILENT", Vector2(hear_x - 60, 558), 10, Color(0.5, 0.5, 0.45), HORIZONTAL_ALIGNMENT_LEFT)
	_txt("LOUD", Vector2(800, 558), 10, Color(0.6, 0.35, 0.3), HORIZONTAL_ALIGNMENT_LEFT)
	# breakers
	var names := ["PROP", "LIGHTS", "SONAR", "SCRUB"]
	var keys := ["1", "2", "3", "4"]
	for i in range(4):
		var tripped: bool = sim.emp_t > 0.0 and bool(sim.breakers[i])
		_toggle(Vector2(404.0 + float(i) * 84.0, 616), "b" + str(i), names[i], bool(sim.breakers[i]), tripped, keys[i])
	# sonar mode + action buttons
	_button(Rect2(756, 574, 94, 52), "mode", "SONAR", "WIDE" if sim.wide_mode else "NARROW", true, sim.wide_mode, AMBER if sim.wide_mode else GREEN)
	_button(Rect2(756, 632, 94, 70), "ping", "PING", "SPACE", sim.ping_cd <= 0.0 and sim.power_on(2), false, GREEN)
	var bx := 874.0
	_button(Rect2(bx, 514, 96, 44), "claw", "CLAW", "C", true, sim.claw["active"], Color(0.5, 0.9, 1.0))
	_button(Rect2(bx + 102, 514, 96, 44), "decoy", "DECOY", str(sim.decoys_left) + "  X", sim.decoys_left > 0)
	_button(Rect2(bx + 204, 514, 96, 44), "foam", "FOAM", str(sim.foam_left) + "  F", sim.foam_left > 0 and not sim.leaks.is_empty(), not sim.leaks.is_empty(), RED)
	_button(Rect2(bx, 566, 96, 44), "drop", "DROP", "V", not sim.cargo.is_empty())
	_button(Rect2(bx + 102, 566, 96, 44), "silent", "SILENT", "0", true, not (sim.breakers[0] or sim.breakers[1] or sim.breakers[2]), GREEN)
	_button(Rect2(bx + 204, 566, 96, 44), "blow", "BLOW", str(sim.blow_charges) + "  B", sim.blow_charges > 0, sim.blow_t > 0.0, RED)
	# ballast
	var bl := Rect2(bx + 320, 514, 34, 190)
	draw_rect(bl, Color(0.02, 0.03, 0.03), true)
	var fh: float = bl.size.y * sim.ballast
	draw_rect(Rect2(bl.position.x, bl.end.y - fh, bl.size.x, fh), Color(0.2, 0.55, 0.8), true)
	draw_rect(bl, BRASS_D, false, 2.0)
	var neutral: float = 0.5 + (sim.cargo_weight() * R.CARGO_ACC + float(sim.leaks.size()) * 0.08) / (2.0 * R.BALLAST_ACC)
	var ny: float = bl.end.y - bl.size.y * clampf(neutral, 0.0, 1.0)
	draw_line(Vector2(bl.position.x - 6, ny), Vector2(bl.end.x + 6, ny), Color(1, 1, 1, 0.9), 2.0)
	_txt("HOVER", Vector2(bl.end.x + 8, ny + 4), 9, Color(1, 1, 1, 0.8))
	_txt("BUOYANCY", Vector2(bx + 300, 706), 10, CREAM, HORIZONTAL_ALIGNMENT_CENTER, 74.0)
	_button(Rect2(bx + 364, 514, 40, 60), "flood", "SINK", "Q", true, sim.flood_hold and sim.ballast > 0.0)
	_button(Rect2(bx + 364, 580, 40, 60), "bleed", "RISE", "E", true)
	_button(Rect2(bx + 364, 646, 40, 58), "help", "?", "H", true)


func _draw_touch() -> void:
	var o := stick_origin
	draw_circle(o, 74.0, Color(1, 1, 1, 0.06))
	draw_arc(o, 74.0, 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0, true)
	draw_circle(o + stick_vec * 60.0, 28.0, Color(1, 1, 1, 0.22))
	var pb := Vector2(1070, 410)
	draw_circle(pb, 54.0, Color(0.4, 1.0, 0.6, 0.18))
	draw_arc(pb, 54.0, 0, TAU, 40, Color(0.4, 1.0, 0.6, 0.6), 2.0, true)
	_txt("PING", pb + Vector2(-30, 6), 18, Color(0.6, 1.0, 0.8, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	buttons.append({"rect": Rect2(pb.x - 54, pb.y - 54, 108, 108), "id": "ping"})
	for pair in [["Q", "flood", Vector2(1000, 330)], ["E", "bleed", Vector2(1066, 330)]]:
		var bc: Vector2 = pair[2]
		draw_circle(bc, 24.0, Color(1, 1, 1, 0.1))
		draw_arc(bc, 24.0, 0, TAU, 24, Color(1, 1, 1, 0.3), 1.5, true)
		_txt("▼" if pair[1] == "flood" else "▲", bc + Vector2(-12, 7), 18, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 24.0)
		buttons.append({"rect": Rect2(bc.x - 24, bc.y - 24, 48, 48), "id": String(pair[1])})
