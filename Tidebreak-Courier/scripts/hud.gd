extends Control
## Diegetic-leaning HUD: barometer compass, trim dial, momentum gauge, heel meter, contract cards.
## Everything is drawn in code so the same HUD works on PC and mobile.

const Rules = preload("res://scripts/rules.gd")

const INK := Color(0.05, 0.09, 0.13, 0.80)
const INK_SOLID := Color(0.05, 0.09, 0.13, 0.96)
const BRASS := Color(0.90, 0.72, 0.30)
const PARCH := Color(0.97, 0.92, 0.80)
const DIM := Color(0.74, 0.74, 0.70)
const GOOD := Color(0.48, 0.88, 0.52)
const WARN := Color(1.0, 0.78, 0.30)
const BAD := Color(1.0, 0.40, 0.32)
const SEA := Color(0.30, 0.78, 0.86)

var sim = null
var toasts: Array = []
var anchors: Dictionary = {}      # named screen rects (for the film director's call-outs)
var touch_ui: bool = false
var visible_hud: bool = true
var flash_red: float = 0.0
var flash_white: float = 0.0
var held: Dictionary = {}          # button id -> bool (set by main for touch highlights)
var buttons: Array = []            # touch buttons: {id, rect, label}
var bg_t: float = 0.0
var show_tip: String = ""
var tip_t: float = 0.0
var prompt_override: String = ""

var _sb_cache: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5

func u() -> float:
	return clampf(size.y / 1080.0, 0.55, 1.6)

func toast(text: String, kind: String = "info") -> void:
	var col: Color = PARCH
	match kind:
		"warn", "squall", "leak", "shift":
			col = WARN
		"fail", "capsize", "slam":
			col = BAD
		"chain", "season", "dock", "upgrade", "repair", "salvage":
			col = GOOD
	for tt in toasts:
		if String(tt["text"]) == text:
			tt["t"] = 0.0
			return
	toasts.append({"text": text, "t": 0.0, "col": col})
	while toasts.size() > 3:
		toasts.pop_front()

func _process(dt: float) -> void:
	bg_t += dt
	flash_red = maxf(0.0, flash_red - dt * 1.5)
	flash_white = maxf(0.0, flash_white - dt * 3.0)
	for t in toasts:
		t["t"] = float(t["t"]) + dt
	while toasts.size() > 0 and float(toasts[0]["t"]) > 5.0:
		toasts.pop_front()
	if tip_t > 0.0:
		tip_t -= dt
	queue_redraw()

# ------------------------------------------------------------------ helpers

func _font() -> Font:
	return ThemeDB.fallback_font

func _txt(p: Vector2, s: String, sz: float, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, _width: float = -1.0) -> void:
	# Non-left alignment is anchor-relative: p is the centre / right edge of the text.
	var fs: int = int(round(sz * u()))
	var pp: Vector2 = p
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var tw: float = _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		pp.x -= tw * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	draw_string(_font(), pp + Vector2(1.5, 1.5) * u(), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color(0.0, 0.0, 0.0, 0.55 * col.a))
	draw_string(_font(), pp, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)

func _panel(r: Rect2, col: Color = INK, radius: float = 10.0, border: Color = Color(0, 0, 0, 0), bw: float = 0.0) -> void:
	var key: String = "%s|%s|%s|%s" % [str(col), str(radius), str(border), str(bw)]
	var sb: StyleBoxFlat
	if _sb_cache.has(key):
		sb = _sb_cache[key]
	else:
		sb = StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(radius))
		sb.border_color = border
		sb.set_border_width_all(int(bw))
		sb.anti_aliasing = true
		_sb_cache[key] = sb
	draw_style_box(sb, r)

func _bar(r: Rect2, frac: float, col: Color, back: Color = Color(0.0, 0.0, 0.0, 0.5)) -> void:
	_panel(r, back, 4.0 * u())
	var fw: float = r.size.x * clampf(frac, 0.0, 1.0)
	if fw > 1.0:
		_panel(Rect2(r.position, Vector2(fw, r.size.y)), col, 4.0 * u())

# dial angle: 0 = up, clockwise positive, in degrees
func _dial_pt(c: Vector2, r: float, deg: float) -> Vector2:
	var a: float = deg_to_rad(deg) - PI * 0.5
	return c + Vector2(cos(a), sin(a)) * r

func _dial_arc(c: Vector2, r: float, d0: float, d1: float, col: Color, w: float) -> void:
	var a0: float = deg_to_rad(d0) - PI * 0.5
	var a1: float = deg_to_rad(d1) - PI * 0.5
	draw_arc(c, r, a0, a1, maxi(8, int(absf(d1 - d0) / 4.0)), col, w, true)

func _icon_chip(r: Rect2, key: String, label: String, count: String, active: bool, ready: bool) -> void:
	var col: Color = INK
	var border: Color = BRASS if ready else Color(0.5, 0.5, 0.5, 0.6)
	if active:
		col = Color(0.20, 0.38, 0.30, 0.95)
		border = GOOD
	_panel(r, col, 10.0 * u(), border, 2.0 * u())
	_txt(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.50), label, 15.0, PARCH if ready else DIM, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_txt(r.position + Vector2(r.size.x * 0.5, r.size.y * 0.80), count, 13.0, BRASS if ready else DIM, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if not touch_ui:
		_txt(r.position + Vector2(6.0, 15.0) * u(), key, 11.0, DIM)

# ------------------------------------------------------------------ draw

func _draw() -> void:
	if sim == null or not visible_hud:
		return
	var S: Vector2 = size
	var k: float = u()
	if sim.mode == "voyage" or sim.mode == "failed":
		_draw_voyage(S, k)
	# vignettes
	if flash_red > 0.01:
		_vignette(S, Color(1.0, 0.1, 0.05, 0.45 * flash_red))
	if flash_white > 0.01:
		draw_rect(Rect2(Vector2.ZERO, S), Color(1.0, 1.0, 1.0, 0.25 * flash_white))
	_draw_toasts(S, k)

func _vignette(S: Vector2, col: Color) -> void:
	var steps: int = 8
	for i in range(steps):
		var f: float = float(i) / float(steps)
		var inset: float = f * 0.14 * S.y
		var a: float = col.a * (1.0 - f)
		draw_rect(Rect2(Vector2(inset, inset), S - Vector2(inset, inset) * 2.0), Color(col.r, col.g, col.b, a * 0.22), false, S.y * 0.02)

func _draw_toasts(S: Vector2, k: float) -> void:
	var y: float = 128.0 * k
	for i in range(toasts.size() - 1, -1, -1):
		var t: Dictionary = toasts[i]
		var age: float = float(t["t"])
		var a: float = clampf(minf(age / 0.2, (5.0 - age) / 0.8), 0.0, 1.0)
		var col: Color = t["col"]
		var w: float = 600.0 * k
		var r: Rect2 = Rect2(Vector2(S.x * 0.5 - w * 0.5, y), Vector2(w, 38.0 * k))
		_panel(r, Color(INK.r, INK.g, INK.b, 0.75 * a), 9.0 * k, Color(col.r, col.g, col.b, 0.7 * a), 1.5 * k)
		_txt(r.position + Vector2(w * 0.5, 26.0 * k), str(t["text"]), 20.0, Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER, w)
		y += 44.0 * k

func _draw_voyage(S: Vector2, k: float) -> void:
	var sm = sim
	# ---- contract cards (top-left)
	var cy: float = 18.0 * k
	for c in sm.contracts:
		var r: Rect2 = Rect2(Vector2(18.0 * k, cy), Vector2(372.0 * k, 78.0 * k))
		var info: Dictionary = Rules.CARGO[c["kind"]]
		_panel(r, INK, 10.0 * k, BRASS if bool(c["main"]) else Color(0.4, 0.5, 0.55, 0.7), 1.5 * k)
		var chip: Color = info["color"]
		_panel(Rect2(r.position + Vector2(8.0, 8.0) * k, Vector2(10.0, 62.0) * k), chip, 4.0 * k)
		var dest: Dictionary = sm.world["ports"][c["to"]]
		var dist: float = sm.pos.distance_to(dest["berth"])
		_txt(r.position + Vector2(28.0, 25.0) * k, "%dx %s" % [int(c["count"]), info["name"]], 19.0, PARCH)
		_txt(r.position + Vector2(364.0, 25.0) * k, "%d m" % int(dist), 18.0, BRASS, HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
		_txt(r.position + Vector2(28.0, 46.0) * k, "to %s" % dest["name"], 15.0, DIM)
		var left: float = float(c["t_left"])
		var win: float = float(c["window"])
		var tf: float = clampf(left / win, 0.0, 1.0)
		var tcol: Color = GOOD if tf > 0.4 else (WARN if tf > 0.15 else BAD)
		if left < 0.0:
			tcol = BAD
		_bar(Rect2(r.position + Vector2(28.0, 54.0) * k, Vector2(150.0, 9.0) * k), tf, tcol)
		var integ: float = sm.cargo_integrity(int(c["id"])) / 100.0
		_bar(Rect2(r.position + Vector2(196.0, 54.0) * k, Vector2(150.0, 9.0) * k), integ, GOOD if integ > 0.7 else (WARN if integ > 0.35 else BAD))
		_txt(r.position + Vector2(196.0, 46.0) * k, "cargo", 12.0, DIM)
		cy += 86.0 * k
	anchors["contracts"] = Rect2(Vector2(14.0, 14.0) * k, Vector2(384.0, maxf(cy - 22.0 * k, 90.0 * k) / k) * k)
	# ---- resources (top-right)
	var rr: Rect2 = Rect2(Vector2(S.x - 330.0 * k, 18.0 * k), Vector2(312.0 * k, 96.0 * k))
	_panel(rr, INK, 10.0 * k, Color(0.4, 0.5, 0.55, 0.7), 1.5 * k)
	anchors["resources"] = rr
	_txt(rr.position + Vector2(16.0, 30.0) * k, "%d" % sm.brass, 24.0, BRASS)
	_txt(rr.position + Vector2(86.0, 30.0) * k, "Shell-Brass", 14.0, DIM)
	_txt(rr.position + Vector2(206.0, 30.0) * k, "%d" % sm.scrap, 24.0, PARCH)
	_txt(rr.position + Vector2(240.0, 30.0) * k, "Scrap", 14.0, DIM)
	var S_: Dictionary = Rules.SEASONS[sm.season_idx]
	_txt(rr.position + Vector2(16.0, 58.0) * k, "%s  |  wind %.0f kn" % [S_["name"], sm.wind_here.length() * 1.94], 16.0, PARCH)
	_txt(rr.position + Vector2(16.0, 80.0) * k, "Beacons lit %d / 5" % sm.beacons_lit, 15.0, GOOD if sm.beacons_lit > 0 else DIM)
	_txt(rr.position + Vector2(296.0, 80.0) * k, "%d:%02d" % [int(sm.t) / 60, int(sm.t) % 60], 15.0, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	# ---- compass + barometer (bottom-left)
	_draw_compass(Vector2(120.0 * k + 18.0 * k, S.y - 150.0 * k), 96.0 * k, k)
	# ---- trim dial + momentum (bottom-center)
	_draw_trim(Vector2(S.x * 0.5, S.y - 40.0 * k), 156.0 * k, k)
	# ---- heel + vitals + equipment (bottom-right)
	_draw_vitals(S, k)
	# ---- prompts
	var py: float = S.y - 300.0 * k
	var hints: Array = []
	if prompt_override != "":
		hints.append(prompt_override)
	if sm.dock_hint != "":
		hints.append(sm.dock_hint)
	if sm.winch_hint != "":
		hints.append(sm.winch_hint)
	if sm.in_fog:
		hints.append("In the fog bank: fire a flare (F) to light the pier beacon.")
	for h in hints:
		var w: float = 620.0 * k
		var r2: Rect2 = Rect2(Vector2(S.x * 0.5 - w * 0.5, py), Vector2(w, 34.0 * k))
		_panel(r2, Color(INK.r, INK.g, INK.b, 0.7), 9.0 * k)
		_txt(r2.position + Vector2(w * 0.5, 24.0 * k), str(h), 18.0, PARCH, HORIZONTAL_ALIGNMENT_CENTER, w)
		py -= 40.0 * k
	if sm.winch_progress > 0.01:
		_bar(Rect2(Vector2(S.x * 0.5 - 140.0 * k, py), Vector2(280.0 * k, 12.0 * k)), sm.winch_progress, BRASS)
	if touch_ui:
		_draw_touch(S, k)

func _draw_compass(c: Vector2, R: float, k: float) -> void:
	var sm = sim
	anchors["compass"] = Rect2(c - Vector2(R + 10.0 * k, R + 26.0 * k), Vector2(R * 2.0 + 20.0 * k, R * 2.0 + 60.0 * k))
	anchors["baro"] = Rect2(c + Vector2(R * 1.62, R * 0.30) - Vector2(R * 0.62 + 8.0 * k, R * 0.62 + 8.0 * k), Vector2(R * 1.24 + 16.0 * k, R * 1.24 + 36.0 * k))
	draw_circle(c, R + 6.0 * k, Color(INK_SOLID.r, INK_SOLID.g, INK_SOLID.b, 0.82))
	draw_arc(c, R + 4.0 * k, 0.0, TAU, 56, BRASS, 3.0 * k, true)
	# no-go wedge (bow up)
	_dial_arc(c, R * 0.74, -Rules.NO_GO, Rules.NO_GO, Color(0.9, 0.25, 0.2, 0.42), R * 0.40)
	for i in range(12):
		var a: float = 30.0 * float(i)
		var long_tick: bool = i % 3 == 0
		draw_line(_dial_pt(c, R * (0.86 if long_tick else 0.92), a), _dial_pt(c, R, a), PARCH if long_tick else DIM, (2.0 if long_tick else 1.2) * k)
	# boat glyph
	var tri: PackedVector2Array = PackedVector2Array([c + Vector2(0.0, -16.0) * k, c + Vector2(9.0, 12.0) * k, c + Vector2(-9.0, 12.0) * k])
	draw_colored_polygon(tri, PARCH)
	# wind arrow: comes FROM this bearing, points at the boat
	var wd: float = sm.wind_here.angle() if sm.wind_here.length() > 0.1 else sm.wind_dir_now
	var from_rel: float = rad_to_deg(angle_difference(sm.hdg, wd + PI))
	var tail: Vector2 = _dial_pt(c, R * 0.98, from_rel)
	var head: Vector2 = _dial_pt(c, R * 0.46, from_rel)
	var perp: Vector2 = (head - tail).normalized().orthogonal()
	draw_line(tail, head, SEA, 4.0 * k, true)
	draw_colored_polygon(PackedVector2Array([head + (head - tail).normalized() * 10.0 * k, head + perp * 8.0 * k, head - perp * 8.0 * k]), SEA)
	# squall bearing
	if sm.mode == "voyage" and sm.squall_near < 520.0:
		var sb: float = rad_to_deg(sm.squall_bearing)
		var sp: Vector2 = _dial_pt(c, R * 0.70, sb)
		draw_circle(sp, 9.0 * k, Color(0.15, 0.18, 0.25, 0.95))
		draw_arc(sp, 9.0 * k, 0.0, TAU, 16, BAD if sm.squall_near < 160.0 else WARN, 2.0 * k, true)
	var hdg_deg: int = int(fposmod(rad_to_deg(sm.hdg) + 90.0, 360.0))
	_txt(c + Vector2(0.0, R + 26.0 * k), "HDG %03d" % hdg_deg, 15.0, PARCH, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_txt(c + Vector2(0.0, -R - 12.0 * k), "WIND", 13.0, SEA, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# barometer
	var bc: Vector2 = c + Vector2(R * 1.62, R * 0.30)
	var br: float = R * 0.62
	draw_circle(bc, br + 5.0 * k, Color(INK_SOLID.r, INK_SOLID.g, INK_SOLID.b, 0.82))
	draw_arc(bc, br + 3.0 * k, 0.0, TAU, 40, BRASS, 2.5 * k, true)
	_dial_arc(bc, br * 0.82, -120.0, -40.0, Color(BAD.r, BAD.g, BAD.b, 0.75), 7.0 * k)
	_dial_arc(bc, br * 0.82, -40.0, 20.0, Color(WARN.r, WARN.g, WARN.b, 0.75), 7.0 * k)
	_dial_arc(bc, br * 0.82, 20.0, 120.0, Color(GOOD.r, GOOD.g, GOOD.b, 0.75), 7.0 * k)
	var pf: float = clampf((sm.pressure - 972.0) / (1016.0 - 972.0), 0.0, 1.0)
	var pa: float = lerpf(-120.0, 120.0, pf)
	draw_line(bc, _dial_pt(bc, br * 0.78, pa), PARCH, 3.0 * k, true)
	draw_circle(bc, 4.0 * k, BRASS)
	_txt(bc + Vector2(0.0, br + 22.0 * k), "BAROMETER", 12.0, DIM, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var trend: String = "steady"
	var tcol: Color = DIM
	if sm.pressure_trend < -0.6:
		trend = "FALLING"
		tcol = BAD
	elif sm.pressure_trend > 0.6:
		trend = "rising"
		tcol = GOOD
	_txt(bc + Vector2(0.0, br * 0.55), trend, 12.0, tcol, HORIZONTAL_ALIGNMENT_CENTER, 0.0)

func _draw_trim(base: Vector2, R: float, k: float) -> void:
	var sm = sim
	var c: Vector2 = base + Vector2(0.0, 0.0)
	# momentum gauge above the dial
	var mw: float = 300.0 * k
	var mr: Rect2 = Rect2(Vector2(c.x - mw * 0.5, c.y - R - 46.0 * k), Vector2(mw, 14.0 * k))
	anchors["trim"] = Rect2(Vector2(c.x - R * 1.35, c.y - R - 70.0 * k), Vector2(R * 2.7, R + 90.0 * k))
	_bar(mr, sm.momentum, Color(0.35, 0.80, 0.90))
	_txt(mr.position + Vector2(0.0, -6.0 * k), "MOMENTUM  %.1f kn" % (sm.speed * 1.94), 14.0, PARCH)
	if sm.chain > 0:
		_txt(mr.position + Vector2(mw, -6.0 * k), "GUST x%d" % sm.chain, 15.0, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	# dial
	draw_circle(c, R * 0.40 + 2.0, Color(INK_SOLID.r, INK_SOLID.g, INK_SOLID.b, 0.86))
	_dial_arc(c, R * 0.92, -84.0, 84.0, Color(INK_SOLID.r, INK_SOLID.g, INK_SOLID.b, 0.80), 34.0 * k)
	_dial_arc(c, R * 1.09, -84.0, 84.0, BRASS, 2.5 * k)
	_dial_arc(c, R * 0.75, -84.0, 84.0, Color(BRASS.r, BRASS.g, BRASS.b, 0.6), 1.5 * k)
	for i in range(-8, 9):
		var a: float = 10.0 * float(i)
		var ln: float = 0.10 if i % 2 == 0 else 0.05
		draw_line(_dial_pt(c, R * (1.09 - ln), a), _dial_pt(c, R * 1.09, a), PARCH if i % 2 == 0 else DIM, 1.5 * k)
	# no-go and sweet-spot arcs on the wind-leeward side
	var opt: float = sm.opt * sm.side
	if sm.off_bow >= Rules.NO_GO:
		_dial_arc(c, R * 0.92, opt - 9.0, opt + 9.0, Color(GOOD.r, GOOD.g, GOOD.b, 0.85), 30.0 * k)
	else:
		_dial_arc(c, R * 0.92, -20.0, 20.0, Color(BAD.r, BAD.g, BAD.b, 0.6), 30.0 * k)
	var nc: Color = GOOD
	var state_txt: String = "DRAWING"
	match sm.sail_state:
		"luffing":
			nc = WARN
			state_txt = "LUFFING: trim in"
		"overtrimmed":
			nc = WARN
			state_txt = "OVER-TRIMMED: ease out"
		"irons":
			nc = BAD
			state_txt = "IN IRONS: bear away"
		"backwinded":
			nc = BAD
			state_txt = "BACKWINDED: switch sides"
		_:
			if sm.assist_on:
				state_txt = "AUTO-TRIM"
	var tip: Vector2 = _dial_pt(c, R * 1.02, sm.boom)
	draw_line(c, tip, nc, 5.0 * k, true)
	draw_circle(tip, 7.0 * k, nc)
	draw_circle(c, 8.0 * k, BRASS)
	_txt(c + Vector2(0.0, -R * 0.20), "TRIM", 15.0, DIM, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_txt(c + Vector2(0.0, -R * 0.52), state_txt, 17.0, nc, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_txt(c + Vector2(-R * 1.18, -4.0 * k), "PORT", 12.0, DIM, HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	_txt(c + Vector2(R * 1.18, -4.0 * k), "STBD", 12.0, DIM, HORIZONTAL_ALIGNMENT_LEFT, 0.0)

func _draw_vitals(S: Vector2, k: float) -> void:
	var sm = sim
	var rx: float = S.x - 22.0 * k
	# equipment chips (bottom row)
	var cs: float = 66.0 * k
	var gap: float = 8.0 * k
	var cx: float = rx - 4.0 * cs - 3.0 * gap
	var cyy: float = S.y - 16.0 * k - cs
	# bars sit directly above the chips
	var bw: float = 4.0 * cs + 3.0 * gap
	var bx: float = rx - bw
	var hy: float = cyy - 24.0 * k
	var by: float = hy - 38.0 * k
	_txt(Vector2(bx, by - 5.0 * k), "BILGE", 12.0, DIM)
	_bar(Rect2(Vector2(bx, by), Vector2(bw, 12.0 * k)), sm.water / 100.0, Color(0.30, 0.65, 0.95) if sm.water < 60.0 else BAD)
	_txt(Vector2(bx, hy - 5.0 * k), "HULL", 12.0, DIM)
	var hf: float = sm.hull / 100.0
	_bar(Rect2(Vector2(bx, hy), Vector2(bw, 12.0 * k)), hf, GOOD if hf > 0.6 else (WARN if hf > 0.3 else BAD))
	if sm.leaks > 0:
		_txt(Vector2(bx + bw, hy - 5.0 * k), "%d leak%s" % [sm.leaks, "" if sm.leaks == 1 else "s"], 13.0, BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	# heel meter above the bars
	var hr: float = 68.0 * k
	var hc: Vector2 = Vector2(rx - bw * 0.5, by - 34.0 * k - hr - 6.0 * k)
	anchors["heel"] = Rect2(hc - Vector2(hr + 12.0 * k, hr + 12.0 * k), Vector2(hr * 2.0 + 24.0 * k, hr * 2.0 + 24.0 * k))
	anchors["gear"] = Rect2(Vector2(bx - 8.0 * k, by - 22.0 * k), Vector2(bw + 16.0 * k, S.y - by + 14.0 * k))
	draw_circle(hc, hr + 6.0 * k, Color(INK_SOLID.r, INK_SOLID.g, INK_SOLID.b, 0.82))
	draw_arc(hc, hr + 4.0 * k, 0.0, TAU, 40, BRASS, 2.5 * k, true)
	_dial_arc(hc, hr * 0.84, -Rules.HEEL_WARN, Rules.HEEL_WARN, Color(GOOD.r, GOOD.g, GOOD.b, 0.5), 8.0 * k)
	_dial_arc(hc, hr * 0.84, Rules.HEEL_WARN, 70.0, Color(BAD.r, BAD.g, BAD.b, 0.8), 8.0 * k)
	_dial_arc(hc, hr * 0.84, -70.0, -Rules.HEEL_WARN, Color(BAD.r, BAD.g, BAD.b, 0.8), 8.0 * k)
	# hull glyph rotated by heel (starboard down = positive = clockwise)
	var hl: float = sm.heel
	var ang: float = deg_to_rad(hl)
	var pts: Array = [Vector2(-34.0, -6.0), Vector2(34.0, -6.0), Vector2(22.0, 16.0), Vector2(-22.0, 16.0)]
	var poly: PackedVector2Array = PackedVector2Array()
	for p in pts:
		poly.append(hc + (p as Vector2).rotated(ang) * k * 0.9)
	var hcol: Color = GOOD if absf(hl) < Rules.HEEL_WARN else (WARN if absf(hl) < Rules.HEEL_SHIFT + 6.0 else BAD)
	draw_colored_polygon(poly, hcol)
	var mast_top: Vector2 = hc + Vector2(0.0, -52.0 * k).rotated(ang)
	draw_line(hc + Vector2(0.0, -6.0 * k).rotated(ang), mast_top, PARCH, 3.0 * k, true)
	_txt(hc + Vector2(0.0, hr * 0.62), "HEEL %d°" % int(absf(hl)), 14.0, hcol, HORIZONTAL_ALIGNMENT_CENTER)
	var items: Array = [
		["pump", "Q", "PUMP", "hand" if not sm.has_up("electric_pump") else "auto", sm.pumping, true],
		["patch", "X", "PATCH", "x%d" % sm.patch_kits, sm.patching, sm.patch_kits > 0 and sm.leaks > 0],
		["flare", "F", "FLARE", "x%d" % sm.flares, sm.flare_t > 0.0, sm.flares > 0],
		["winch", "G", "WINCH", "grapple", sm.winching, true],
	]
	buttons = []
	for i in range(items.size()):
		var it: Array = items[i]
		var r: Rect2 = Rect2(Vector2(cx + float(i) * (cs + gap), cyy), Vector2(cs, cs))
		var key_txt: String = ["P", "X", "F", "G"][i]
		_icon_chip(r, key_txt, str(it[2]), str(it[3]), bool(it[4]) or bool(held.get(str(it[0]), false)), bool(it[5]))
		buttons.append({"id": it[0], "rect": r})

func _draw_touch(S: Vector2, k: float) -> void:
	var sm = sim
	# rudder wheel (left) and sail drag strip (right)
	var wc: Vector2 = Vector2(S.x * 0.19, S.y * 0.56)
	var wr: float = 74.0 * k
	draw_arc(wc, wr, 0.0, TAU, 40, Color(PARCH.r, PARCH.g, PARCH.b, 0.28), 5.0 * k, true)
	for i in range(6):
		var a: float = float(i) * TAU / 6.0 + sm.rudder * 1.6
		draw_line(wc, wc + Vector2(cos(a), sin(a)) * wr, Color(PARCH.r, PARCH.g, PARCH.b, 0.25), 3.0 * k)
	_txt(wc + Vector2(0.0, wr + 28.0 * k), "STEER: drag", 14.0, Color(PARCH.r, PARCH.g, PARCH.b, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var sc: Vector2 = Vector2(S.x * 0.81, S.y * 0.56)
	var sw: float = 170.0 * k
	draw_line(sc - Vector2(sw, 0.0), sc + Vector2(sw, 0.0), Color(PARCH.r, PARCH.g, PARCH.b, 0.28), 6.0 * k, true)
	draw_circle(sc + Vector2(sm.boom / Rules.MAX_BOOM * sw, 0.0), 16.0 * k, Color(BRASS.r, BRASS.g, BRASS.b, 0.7))
	_txt(sc + Vector2(0.0, 40.0 * k), "SAIL: drag left / right", 14.0, Color(PARCH.r, PARCH.g, PARCH.b, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0.0)

func button_at(p: Vector2) -> String:
	for b in buttons:
		if (b["rect"] as Rect2).has_point(p):
			return String(b["id"])
	return ""
