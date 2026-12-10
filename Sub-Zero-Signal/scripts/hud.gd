extends Control
## Diegetic HUD: a wrist watch (clock, day, core temperature), the handheld transceiver (VFD, needles,
## oscilloscope, band dial, lamps), the interaction prompt, a radio-printer message log and the frost overlay.
## Everything is drawn from Sim state; nothing here changes rules.

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const FROST_SHADER = preload("res://shaders/frost_overlay.gdshader")

const AMBER := Color(1.0, 0.68, 0.26)
const VFD := Color(0.35, 1.0, 0.72)
const VFD_DIM := Color(0.12, 0.3, 0.22)
const PAPER := Color(0.93, 0.9, 0.8)

var sim: Sim
var settings: Dictionary = {}
var font: Font
var frost_rect: ColorRect
var frost_mat: ShaderMaterial
var flash := 0.0
var banner := ""
var banner_t := 0.0
var strength_needle := 0.0
var static_needle := 0.0
var batt_needle := 1.0
var scope_phase := 0.0
var lines: Array = []          # {text, t}
var touch_mode := false
var hints := true
var radio_rect := Rect2()
var cinematic := false   # film mode: draw nothing but the frost overlay
var hide_watch := false
var watch_center := Vector2.ZERO
var time_s := 0.0


func setup(p_sim: Sim) -> void:
	sim = p_sim
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	frost_rect = ColorRect.new()
	frost_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frost_mat = ShaderMaterial.new()
	frost_mat.shader = FROST_SHADER
	frost_rect.material = frost_mat
	add_child(frost_rect)
	lines.clear()


func reset() -> void:
	lines.clear()
	flash = 0.0
	banner = ""
	banner_t = 0.0


func on_event(e: Dictionary) -> void:
	match String(e.type):
		"msg":
			lines.append({"text": String(e.text), "t": 0.0})
			if lines.size() > 5:
				lines.pop_front()
		"lunge":
			flash = 1.0
		"weaver_drain":
			flash = 0.7
		"breach":
			flash = maxf(flash, 0.35)
		"phase":
			var p := int(e.phase)
			banner = ["DAWN - CALM", "DUSK - STORM FRONT", "NIGHT - LEVEL 3 BLIZZARD"][p]
			banner_t = 4.0
		"dawn":
			banner = "DAY %d - DAWN" % int(e.day)
			banner_t = 4.0
		"siren":
			banner = "BLIZZARD WARNING"
			banner_t = 3.0


func update_hud(delta: float, p_settings: Dictionary, p_touch: bool) -> void:
	settings = p_settings
	touch_mode = p_touch
	time_s += delta
	flash = maxf(0.0, flash - delta * 1.6)
	banner_t = maxf(0.0, banner_t - delta)
	for l in lines:
		l.t = float(l.t) + delta
	while not lines.is_empty() and float(lines[0].t) > 14.0:
		lines.pop_front()
	var rd: Dictionary = sim.radio
	var target_s := float(rd.get("strength", 0.0))
	var target_st := clampf(float(rd.get("static", 0.0)) / 1.5, 0.0, 1.0)
	if not rd.get("on", false):
		target_s = 0.0
		target_st = 0.0
	strength_needle = lerpf(strength_needle, target_s + randf_range(-0.02, 0.02) * target_st, clampf(delta * 6.0, 0.0, 1.0))
	static_needle = lerpf(static_needle, target_st + randf_range(-0.06, 0.06) * target_st, clampf(delta * 9.0, 0.0, 1.0))
	batt_needle = lerpf(batt_needle, sim.battery / 100.0, clampf(delta * 3.0, 0.0, 1.0))
	scope_phase += delta * 9.0
	_update_frost()
	queue_redraw()


func _update_frost() -> void:
	var fx := float(settings.get("frost_fx", 1.0))
	var cold := sim.stiffness()
	var outside := sim.inside != "station"
	var ambient_bite := 0.0
	if outside:
		ambient_bite = [0.05, 0.18, 0.4][sim.phase]
	frost_mat.set_shader_parameter("frost", clampf(cold * 0.85 + ambient_bite, 0.0, 1.0) * fx)
	var white := 0.0
	if outside and sim.phase == R.PHASE_NIGHT and sim.inside == "":
		white = 0.28
	frost_mat.set_shader_parameter("whiteout", white * fx)
	frost_mat.set_shader_parameter("halluc", sim.hallucination)
	frost_mat.set_shader_parameter("flash", flash)
	var vig := 0.0
	if sim.sleeping:
		vig = 0.85
	elif sim.crouch and sim.still_time > 0.6:
		vig = 0.35
	frost_mat.set_shader_parameter("vignette", vig)


# ======================================================================== drawing

func _draw() -> void:
	if sim == null or cinematic:
		return
	var vs := size
	var s := clampf(minf(vs.x / 1280.0, vs.y / 720.0), 0.6, 1.6)
	_draw_crosshair(vs)
	_draw_messages(s)
	_draw_banner(vs, s)
	_draw_prompt(vs, s)
	_draw_station_strip(vs, s)
	var radio_size := Vector2(430, 196) * s
	var rpos := Vector2(vs.x - radio_size.x - 18 * s, vs.y - radio_size.y - 16 * s)
	if touch_mode:
		rpos = Vector2(vs.x * 0.5 - radio_size.x * 0.5, vs.y - radio_size.y - 8 * s)
	radio_rect = Rect2(rpos, radio_size)
	_draw_radio(radio_rect, s)
	var wr := 66.0 * s
	watch_center = Vector2(18 * s + wr + 6 * s, vs.y - wr * 1.5 - 16 * s)
	if touch_mode:
		# left of the centred radio, clear of the MOVE hint and the right-hand button cluster
		wr = 54.0 * s
		watch_center = Vector2(rpos.x - wr - 22 * s, vs.y - wr * 1.5 - 14 * s)
		watch_center.x = maxf(watch_center.x, 250.0 * s + wr)
	if not hide_watch:
		_draw_watch(watch_center, wr, s)
	if _hints_on():
		var t := "WASD move  Shift sprint  C crouch  E interact (hold)  H heater  F torch  Q flare  R ping  Wheel/[ ] tune  V crank  M map  Tab satchel"
		_text(Vector2(vs.x * 0.5, 22 * s), t, 13 * s, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER)


func _hints_on() -> bool:
	return hints and not touch_mode and sim.day == 1 and sim.phase == R.PHASE_CALM and sim.mode == "guided"


func _text(p: Vector2, t: String, sz: float, c: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	var fs := int(maxf(8.0, sz))
	var x := p.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(x, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, w, fs, c)


func _shadow_text(p: Vector2, t: String, sz: float, c: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_text(p + Vector2(1.5, 1.5), t, sz, Color(0, 0, 0, c.a * 0.8), align)
	_text(p, t, sz, c, align)


func _draw_crosshair(vs: Vector2) -> void:
	var c := vs * 0.5
	var col := Color(1, 1, 1, 0.55)
	if not sim.target.is_empty():
		col = AMBER if sim.target.ok else Color(0.8, 0.8, 0.8, 0.7)
	draw_circle(c, 2.2, col)
	if sim.hold > 0.0:
		draw_arc(c, 15.0, -PI * 0.5, -PI * 0.5 + TAU * sim.hold, 40, AMBER, 3.0, true)
		draw_arc(c, 15.0, 0, TAU, 40, Color(1, 1, 1, 0.15), 1.0, true)


func _draw_prompt(vs: Vector2, s: float) -> void:
	if sim.target.is_empty() or sim.sleeping:
		return
	var t: Dictionary = sim.target
	var key := "TAP USE" if touch_mode else "E"
	var verb := "" if float(t.dur) <= 0.0 else " (hold)"
	var label := String(t.label)
	var line := ("[%s]%s  %s" % [key, verb, label]) if t.ok else label
	_shadow_text(Vector2(vs.x * 0.5, vs.y * 0.5 + 52 * s), line, 18 * s, AMBER if t.ok else Color(0.85, 0.85, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_messages(s: float) -> void:
	var y := (48.0 if _hints_on() else 30.0) * s
	for l in lines:
		var a := clampf(1.0 - (float(l.t) - 9.0) / 5.0, 0.0, 1.0)
		var t := String(l.text)
		var shown := t.substr(0, int(float(l.t) * 90.0))
		var w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * s)).x
		draw_rect(Rect2(14 * s, y - 15 * s, w + 16 * s, 21 * s), Color(0.02, 0.03, 0.05, 0.55 * a))
		_text(Vector2(22 * s, y), shown, 14 * s, Color(PAPER.r, PAPER.g, PAPER.b, a))
		y += 24.0 * s


func _draw_banner(vs: Vector2, s: float) -> void:
	if banner_t <= 0.0:
		return
	var a := clampf(banner_t, 0.0, 1.0)
	var col := Color(0.85, 0.92, 1.0, a)
	if banner.begins_with("BLIZZARD") or banner.begins_with("NIGHT"):
		col = Color(1.0, 0.45, 0.3, a)
	_shadow_text(Vector2(vs.x * 0.5, vs.y * 0.3), banner, 34 * s, col, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_station_strip(vs: Vector2, s: float) -> void:
	var parts: Array = []
	if sim.decode_slot >= 0:
		parts.append("DECODING TAPE %d  %d%%" % [sim.decode_slot + 1, int(sim.decode_progress * 100.0)])
	if sim.transmitting:
		parts.append("TRANSMITTING CIPHER  %d%%" % int(sim.transmit_progress * 100.0))
	if sim.sleeping:
		parts.append("SLEEPING - the station keeps watch (any key to wake)")
	if sim.inside == "station" and not sim.sleeping:
		var g: String = ["OFF", "LOW", "HIGH"][sim.gen_mode]
		parts.append("INSIDE %+.0f°C   GEN %s   TANK %.0f L" % [sim.interior, g, sim.diesel])
		for i in sim.window_state.size():
			var ws: Dictionary = sim.window_state[i]
			if ws.breached:
				parts.append("%s WINDOW BREACHED" % ["WEST", "NORTH", "EAST"][i])
			elif float(ws.integrity) < sim.window_max() * 0.5:
				parts.append("%s WINDOW %d%%" % [["WEST", "NORTH", "EAST"][i], int(100.0 * float(ws.integrity) / sim.window_max())])
	if parts.is_empty():
		return
	var y := vs.y * 0.5 - 90 * s
	for p in parts:
		var c := Color(0.75, 1.0, 0.8, 0.9)
		if String(p).contains("BREACH") or String(p).contains("WINDOW"):
			c = Color(1.0, 0.5, 0.4, 0.95)
		_shadow_text(Vector2(vs.x * 0.5, y), p, 15 * s, c, HORIZONTAL_ALIGNMENT_CENTER)
		y += 20 * s


# ------------------------------------------------------------------------ watch

func _draw_watch(c: Vector2, r: float, s: float) -> void:
	# strap (long enough to carry the digital window below the face)
	draw_rect(Rect2(c.x - r * 0.55, c.y - r * 1.35, r * 1.1, r * 2.85), Color(0.16, 0.12, 0.09))
	draw_rect(Rect2(c.x - r * 0.55, c.y - r * 1.35, r * 1.1, r * 2.85), Color(0.05, 0.04, 0.03), false, 1.5)
	draw_circle(c, r * 1.06, Color(0.25, 0.27, 0.3))
	draw_circle(c, r, Color(0.07, 0.08, 0.1))
	# bezel: time left in this phase
	var frac := sim.phase_time / float(sim.phase_len[sim.phase])
	var phase_col: Color = [Color(0.5, 0.75, 1.0), Color(1.0, 0.6, 0.25), Color(1.0, 0.25, 0.2)][sim.phase]
	draw_arc(c, r * 0.96, -PI * 0.5 + TAU * frac, -PI * 0.5 + TAU, 48, Color(phase_col.r, phase_col.g, phase_col.b, 0.7), 3.0 * s, true)
	for i in 12:
		var a := i * TAU / 12.0 - PI * 0.5
		var r0 := r * (0.78 if i % 3 == 0 else 0.84)
		draw_line(c + Vector2(cos(a), sin(a)) * r0, c + Vector2(cos(a), sin(a)) * r * 0.9, Color(0.85, 0.88, 0.8), 2.0 * s)
	var mins := sim.clock_minutes()
	var ha := fmod(mins / 60.0, 12.0) / 12.0 * TAU - PI * 0.5
	var ma := fmod(mins, 60.0) / 60.0 * TAU - PI * 0.5
	# LCD window on the strap, below the face, so the hands never cover it
	var lcd := Rect2(c.x - r * 0.52, c.y + r * 1.1, r * 1.04, r * 0.32)
	draw_rect(lcd, Color(0.55, 0.62, 0.48))
	draw_rect(lcd, Color(0.1, 0.1, 0.1), false, 1.5)
	var hh := int(mins / 60.0)
	var mm := int(fmod(mins, 60.0))
	_text(Vector2(c.x, lcd.position.y + lcd.size.y * 0.8), "D%d %02d:%02d" % [sim.day, hh, mm], r * 0.21, Color(0.1, 0.12, 0.1), HORIZONTAL_ALIGNMENT_CENTER)
	# core temperature sub-dial (needle only - the number lives in the kit list in guided mode)
	var tc := c + Vector2(0, r * 0.42)
	var tr := r * 0.22
	draw_arc(tc, tr, PI * 0.8, PI * 2.2, 20, Color(0.4, 0.45, 0.5), 2.0 * s)
	var tf := clampf((sim.core - 30.0) / 7.5, 0.0, 1.0)
	var ta := lerpf(PI * 0.8, PI * 2.2, tf)
	var tcol := Color(0.4, 0.8, 1.0) if sim.core > 35.0 else (Color(1.0, 0.7, 0.2) if sim.core > 33.0 else Color(1.0, 0.25, 0.2))
	draw_line(tc, tc + Vector2(cos(ta), sin(ta)) * tr * 0.95, tcol, 2.0 * s)
	draw_circle(tc, 1.8 * s, tcol)
	# hands
	draw_line(c, c + Vector2(cos(ha), sin(ha)) * r * 0.5, Color(0.95, 0.95, 0.9), 3.5 * s)
	draw_line(c, c + Vector2(cos(ma), sin(ma)) * r * 0.75, Color(0.95, 0.95, 0.9), 2.2 * s)
	draw_circle(c, 3.0 * s, AMBER)
	_draw_kit(c, r, s, tcol)


func _draw_kit(c: Vector2, r: float, s: float, tcol: Color) -> void:
# side kit: flares, kerosene, heater glow
	var kit: Array = []
	if sim.mode == "guided":
		kit.append(["CORE %.1f°C" % sim.core, tcol])
	kit.append(["FLARES %d" % sim.flares, PAPER if sim.flares > 0 else Color(1.0, 0.4, 0.3)])
	kit.append(["KERO %.1f" % sim.kerosene, PAPER if sim.kerosene > 0.0 else Color(1.0, 0.4, 0.3)])
	kit.append(["STAMINA %d" % int(sim.stamina), PAPER])
	if sim.heater_on:
		kit.append(["HEATER ON", AMBER])
	if sim.flare_cooldown > 0.0:
		kit.append(["reloading", Color(1, 1, 1, 0.6)])
	var kx := c.x + r * 1.2
	var ky := c.y - r * 0.6
	if touch_mode:
		# stack above the strap instead of beside it
		kx = c.x - r * 0.55
		ky = c.y - r * 1.45 - (kit.size() - 1) * 18 * s
	for i in kit.size():
		var k: Array = kit[i]
		_shadow_text(Vector2(kx, ky + i * 18 * s), String(k[0]), 13 * s, k[1])


# ------------------------------------------------------------------------ radio

func _draw_radio(rect: Rect2, s: float) -> void:
	var rd: Dictionary = sim.radio
	var on: bool = rd.get("on", false)
	var expert := sim.mode == "expert"
	# body
	draw_rect(rect.grow(4 * s), Color(0.05, 0.06, 0.07))
	draw_rect(rect, Color(0.2, 0.23, 0.2))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 6 * s)), Color(0.28, 0.32, 0.28))
	for p in [rect.position + Vector2(8, 8) * s, rect.position + Vector2(rect.size.x - 8 * s, 8 * s),
			rect.position + Vector2(8 * s, rect.size.y - 8 * s), rect.end - Vector2(8, 8) * s]:
		draw_circle(p, 3 * s, Color(0.45, 0.47, 0.45))
	var pad := 14 * s
	# VFD
	var vfd := Rect2(rect.position + Vector2(pad, pad + 4 * s), Vector2(rect.size.x * 0.56, 52 * s))
	draw_rect(vfd, Color(0.01, 0.03, 0.02))
	var flick := on and float(rd.get("dead", 0.0)) > 0.6 and fmod(time_s * 17.0, 1.0) < 0.4
	var vcol := VFD if on else VFD_DIM
	if flick:
		vcol = Color(0.9, 0.3, 0.9)
	var ftxt := "%05.2f" % sim.freq if on else "--.--"
	_text(vfd.position + Vector2(10 * s, 32 * s), ftxt, 28 * s, vcol)
	_text(vfd.position + Vector2(118 * s, 32 * s), "MHz", 13 * s, vcol)
	var name_line := ""
	if on:
		var cl := float(rd.get("clarity", 0.0))
		if flick:
			name_line = "##% DEAD AIR %##"
		elif cl > 0.55 and float(rd.get("range", 0.0)) > 0.0:
			if expert:
				name_line = "CARRIER  " + _pattern_glyph(int(rd.get("pattern", 0)))
			else:
				name_line = String(rd.get("name", ""))
				if rd.get("skip", false):
					name_line = name_line.substr(0, maxi(0, name_line.length() - 3)) + "..."
		elif cl > 0.0:
			name_line = "~ ~ ~"
		else:
			name_line = "NO CARRIER"
	_text(vfd.position + Vector2(10 * s, 47 * s), name_line, 11 * s, vcol, HORIZONTAL_ALIGNMENT_LEFT, vfd.size.x - 14 * s)
	# lamps
	var lx := vfd.end.x + 12 * s
	var ly := vfd.position.y + 6 * s
	_lamp(Vector2(lx, ly), "LOCK", rd.get("lock", false) and not expert, Color(0.3, 1.0, 0.4), s)
	_lamp(Vector2(lx, ly + 18 * s), "BATT", sim.battery < 20.0 and fmod(time_s, 1.0) < 0.5, Color(1.0, 0.3, 0.2), s)
	_lamp(Vector2(lx, ly + 36 * s), "PING", sim.ping_timer > 0.0, AMBER, s)
	var sus: bool = rd.get("suspect", false)
	_lamp(Vector2(lx + 70 * s, ly), "MOD", sus, Color(1.0, 0.25, 0.2), s)
	_lamp(Vector2(lx + 70 * s, ly + 18 * s), "WRAITH", float(rd.get("stalker", 0.0)) > 0.15 and on, Color(0.55, 0.85, 1.0), s)
	if not expert and on:
		var dir := int(rd.get("dir", 0))
		var ac := Color(1.0, 0.62, 0.2) if dir != 0 else Color(0.3, 0.25, 0.15)
		var ay := ly + 40 * s
		var ax := lx + 92 * s
		draw_colored_polygon(PackedVector2Array([Vector2(ax - 22 * s, ay), Vector2(ax - 12 * s, ay - 7 * s), Vector2(ax - 12 * s, ay + 7 * s)]),
			ac if dir > 0 else Color(0.3, 0.25, 0.15))
		draw_colored_polygon(PackedVector2Array([Vector2(ax + 22 * s, ay), Vector2(ax + 12 * s, ay - 7 * s), Vector2(ax + 12 * s, ay + 7 * s)]),
			ac if dir < 0 else Color(0.3, 0.25, 0.15))
	# needle meters
	var my := vfd.end.y + 16 * s
	var mw := 92 * s
	_meter(Rect2(rect.position.x + pad, my, mw, 58 * s), "SIGNAL", strength_needle, Color(0.95, 0.92, 0.8), s)
	_meter(Rect2(rect.position.x + pad + mw + 8 * s, my, mw, 58 * s), "STATIC", static_needle, Color(0.95, 0.92, 0.8), s)
	_meter(Rect2(rect.position.x + pad + (mw + 8 * s) * 2, my, mw * 0.8, 58 * s), "BATT", batt_needle, Color(0.95, 0.92, 0.8), s)
	# oscilloscope
	var sc := Rect2(rect.position.x + pad + (mw + 8 * s) * 2 + mw * 0.8 + 8 * s, my, rect.end.x - pad - (rect.position.x + pad + (mw + 8 * s) * 2 + mw * 0.8 + 8 * s), 58 * s)
	_scope(sc, rd, on, s)
	# band dial
	var by := my + 66 * s
	var band := Rect2(rect.position.x + pad, by, rect.size.x - pad * 2, 30 * s)
	draw_rect(band, Color(0.85, 0.8, 0.62))
	band = band.grow_individual(-10 * s, 0, -10 * s, 0)
	for mhz in range(2, 13):
		var x := band.position.x + (mhz - R.BAND_MIN) / (R.BAND_MAX - R.BAND_MIN) * band.size.x
		draw_line(Vector2(x, band.position.y), Vector2(x, band.position.y + 10 * s), Color(0.15, 0.12, 0.1), 1.5 * s)
		_text(Vector2(x, band.end.y - 4 * s), str(mhz), 10 * s, Color(0.15, 0.12, 0.1), HORIZONTAL_ALIGNMENT_CENTER)
	for k in 50:
		var x := band.position.x + k / 50.0 * band.size.x
		draw_line(Vector2(x, band.position.y), Vector2(x, band.position.y + 4 * s), Color(0.2, 0.17, 0.12, 0.6), 1.0)
	# home mark + logged bearings marks (guided)
	_band_mark(band, 2.5, Color(0.8, 0.35, 0.1), s)
	if not expert:
		for sg in sim.signals:
			if sim.discovered.has(sg.id) and sg.active:
				_band_mark(band, float(sg.freq), Color(0.15, 0.45, 0.2), s)
	var nx := band.position.x + (sim.freq - R.BAND_MIN) / (R.BAND_MAX - R.BAND_MIN) * band.size.x
	draw_line(Vector2(nx, band.position.y - 3 * s), Vector2(nx, band.end.y + 3 * s), Color(0.85, 0.1, 0.05), 2.5 * s)
	if not on:
		draw_rect(rect, Color(0, 0, 0, 0.35))
		_text(rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5), "RADIO OFF  [T]", 16 * s, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER)


func _band_mark(band: Rect2, mhz: float, c: Color, s: float) -> void:
	var x := band.position.x + (mhz - R.BAND_MIN) / (R.BAND_MAX - R.BAND_MIN) * band.size.x
	draw_colored_polygon(PackedVector2Array([Vector2(x, band.position.y + 12 * s), Vector2(x - 4 * s, band.position.y + 5 * s),
		Vector2(x + 4 * s, band.position.y + 5 * s)]), c)


func _pattern_glyph(p: int) -> String:
	var g := ""
	var n := p % 4 + 2
	for i in n:
		g += "-" if (p >> i) & 1 else "."
	return g


func _lamp(p: Vector2, label: String, lit: bool, c: Color, s: float) -> void:
	draw_circle(p + Vector2(5 * s, -4 * s), 5 * s, c if lit else Color(c.r * 0.2, c.g * 0.2, c.b * 0.2))
	if lit:
		draw_circle(p + Vector2(5 * s, -4 * s), 9 * s, Color(c.r, c.g, c.b, 0.18))
	_text(p + Vector2(14 * s, 0), label, 10 * s, Color(0.85, 0.85, 0.8))


func _meter(r: Rect2, label: String, v: float, face: Color, s: float) -> void:
	draw_rect(r, Color(0.08, 0.08, 0.08))
	var inner := r.grow(-3 * s)
	draw_rect(inner, face)
	var pivot := Vector2(inner.get_center().x, inner.end.y - 6 * s)
	var rad := inner.size.y * 0.78
	draw_arc(pivot, rad, PI * 1.2, PI * 1.8, 16, Color(0.2, 0.18, 0.15), 1.5 * s)
	draw_arc(pivot, rad, PI * 1.68, PI * 1.8, 6, Color(0.75, 0.15, 0.1), 3.0 * s)
	for k in 6:
		var a := lerpf(PI * 1.2, PI * 1.8, k / 5.0)
		draw_line(pivot + Vector2(cos(a), sin(a)) * rad * 0.86, pivot + Vector2(cos(a), sin(a)) * rad, Color(0.2, 0.18, 0.15), 1.2 * s)
	var na := lerpf(PI * 1.2, PI * 1.8, clampf(v, 0.0, 1.0))
	draw_line(pivot, pivot + Vector2(cos(na), sin(na)) * rad * 1.02, Color(0.1, 0.08, 0.06), 1.8 * s)
	draw_circle(pivot, 2.5 * s, Color(0.1, 0.1, 0.1))
	_text(Vector2(inner.get_center().x, inner.end.y - 1 * s), label, 9 * s, Color(0.25, 0.22, 0.18), HORIZONTAL_ALIGNMENT_CENTER)


func _scope(r: Rect2, rd: Dictionary, on: bool, s: float) -> void:
	draw_rect(r, Color(0.08, 0.08, 0.08))
	var inner := r.grow(-3 * s)
	draw_rect(inner, Color(0.02, 0.07, 0.04))
	for k in 4:
		var x := inner.position.x + inner.size.x * (k + 1) / 5.0
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(0.1, 0.25, 0.15), 1.0)
	draw_line(Vector2(inner.position.x, inner.get_center().y), Vector2(inner.end.x, inner.get_center().y), Color(0.1, 0.25, 0.15), 1.0)
	if not on:
		return
	var pts := PackedVector2Array()
	var n := 64
	var cl := float(rd.get("clarity", 0.0)) * float(rd.get("range", 0.0))
	var st := clampf(float(rd.get("static", 0.0)), 0.0, 1.5)
	var pat := int(rd.get("pattern", 0))
	var gate := 1.0
	if cl > 0.0:
		gate = 1.0 if _beep_on(pat, time_s) else 0.15
	if rd.get("skip", false):
		gate = 0.0
	var dead := float(rd.get("dead", 0.0))
	for i in n:
		var t := float(i) / (n - 1)
		var y := sin(t * TAU * (3.0 + pat * 0.5) + scope_phase) * cl * gate
		y += randf_range(-1.0, 1.0) * st * 0.35
		if dead > 0.3:
			y += sin(t * 40.0 + scope_phase * 3.0) * dead * 0.6
		pts.append(Vector2(inner.position.x + t * inner.size.x, inner.get_center().y - y * inner.size.y * 0.42))
	draw_polyline(pts, Color(0.35, 1.0, 0.55, 0.9), 1.5 * s, true)


static func _beep_on(pattern: int, t: float) -> bool:
	# Each beacon keys its carrier in a repeating pattern of short and long marks.
	var marks := pattern % 4 + 2
	var cycle := 0.0
	var seq: Array = []
	for i in marks:
		var long := ((pattern >> i) & 1) == 1
		seq.append(0.36 if long else 0.12)
		cycle += (0.36 if long else 0.12) + 0.12
	cycle += 0.6
	var x := fmod(t, cycle)
	for d in seq:
		if x < float(d):
			return true
		x -= float(d) + 0.12
		if x < 0.0:
			return false
	return false
