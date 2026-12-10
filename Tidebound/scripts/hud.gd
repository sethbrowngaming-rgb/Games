class_name Hud
extends Control
## Heads-up display, drawn procedurally: status bars, tide-clock dial, sonar scope, chart/minimap, prompts,
## toasts, vault-lock overlay, flood warning, rain, damage vignette. Has no input handling of its own.

const PHASE_COL := [Color(0.98, 0.86, 0.42), Color(0.50, 0.82, 0.96), Color(0.52, 0.96, 0.72), Color(1.0, 0.42, 0.36)]
const KIND_COL := {
	"info": Color(0.92, 0.95, 1.0), "hint": Color(0.75, 0.92, 1.0), "good": Color(0.6, 1.0, 0.7),
	"warn": Color(1.0, 0.85, 0.4), "danger": Color(1.0, 0.45, 0.4),
}
const PANEL := Color(0.04, 0.07, 0.10, 0.62)
const PANEL_EDGE := Color(0.86, 0.66, 0.30, 0.55)
const MAP_W := 210.0
const MAP_H := 147.0

var sim: Sim
var touch := false          # touch layout: bigger text, no key hints
var us := 1.0               # ui scale
var anim := 0.0
var toasts: Array[Dictionary] = []
var banner_text := ""
var banner_sub := ""
var banner_col := Color.WHITE
var banner_t := 0.0
var big_map := false
var show_help := true
var help_t := 0.0
var map_rect_override := Rect2()

var font: Font
var minimap: ColorRect
var mm_mat: ShaderMaterial
var chart_tex: ImageTexture
var _chart_timer := 0.0
var _hull_prev := 100.0
var _dmg := 0.0
var _scope_amp := 0.0


func bind(s: Sim, height_tex: ImageTexture) -> void:
	sim = s
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if minimap == null:
		minimap = ColorRect.new()
		minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		minimap.color = Color.BLACK
		minimap.show_behind_parent = true
		add_child(minimap)
		mm_mat = ShaderMaterial.new()
		mm_mat.shader = load("res://shaders/minimap.gdshader") as Shader
		minimap.material = mm_mat
	mm_mat.set_shader_parameter("height_tex", height_tex)
	mm_mat.set_shader_parameter("world_size", Vector2(Rules.WORLD_W, Rules.WORLD_H))
	mm_mat.set_shader_parameter("grid_size", Vector2(s.terrain.cols, s.terrain.rows))
	mm_mat.set_shader_parameter("h_min", Terrain.HMIN)
	mm_mat.set_shader_parameter("h_max", Terrain.HMAX)
	mm_mat.set_shader_parameter("ramp", Rules.RAMP)
	var img := Image.create_from_data(Sim.CHART_COLS, Sim.CHART_ROWS, false, Image.FORMAT_R8, s.chart)
	chart_tex = ImageTexture.create_from_image(img)
	mm_mat.set_shader_parameter("chart_tex", chart_tex)
	toasts.clear()
	banner_t = 0.0
	help_t = 0.0
	_hull_prev = s.hull
	_dmg = 0.0
	_refresh_chart()


func set_touch(on: bool) -> void:
	touch = on
	us = 1.18 if on else 1.0


func push_toast(text: String, kind: String = "info") -> void:
	for tt in toasts:
		if tt.text == text and float(tt.age) < 2.0:
			tt.age = 0.0
			return
	var life := 6.5 if kind == "hint" else 5.0
	toasts.append({"text": text, "kind": kind, "age": 0.0, "life": life})
	while toasts.size() > 4:
		toasts.pop_front()


func show_banner(text: String, sub: String, col: Color) -> void:
	banner_text = text
	banner_sub = sub
	banner_col = col
	banner_t = 3.2


static func strike_flash(s: Sim) -> float:
	var f := 0.0
	for st in s.strikes:
		var t := float(st.t)
		if t >= 0.9 and t < 1.3:
			f = maxf(f, 1.0 - (t - 0.9) / 0.4)
	return f


func _refresh_chart() -> void:
	if sim == null or chart_tex == null:
		return
	var img := Image.create_from_data(Sim.CHART_COLS, Sim.CHART_ROWS, false, Image.FORMAT_R8, sim.chart)
	chart_tex.update(img)


func _process(dt: float) -> void:
	if sim == null:
		return
	anim += dt
	help_t += dt
	banner_t = maxf(0.0, banner_t - dt)
	for tt in toasts:
		tt.age = float(tt.age) + dt
	toasts = toasts.filter(func(x): return float(x.age) < float(x.life))
	_chart_timer -= dt
	if _chart_timer <= 0.0:
		_chart_timer = 0.4
		_refresh_chart()
	if sim.hull < _hull_prev - 0.4:
		_dmg = minf(1.0, _dmg + 0.35 + (_hull_prev - sim.hull) * 0.03)
	_hull_prev = sim.hull
	_dmg = maxf(0.0, _dmg - dt * 1.4)
	_scope_amp = lerpf(_scope_amp, 1.0 if sim.ping_t < 1.2 else 0.25, minf(1.0, dt * 6.0))
	# the map node is positioned from the draw rect
	var r := _map_rect()
	minimap.position = r.position
	minimap.size = r.size
	minimap.visible = true
	TerrainView.push_tide(mm_mat, sim)
	mm_mat.set_shader_parameter("reveal_all", 0.0)
	queue_redraw()


func _map_rect() -> Rect2:
	if map_rect_override.size.x > 0.0:
		return map_rect_override
	if big_map:
		var top := 120.0 + 17.0 * us          # clear of the phase panel and objective strip
		var aspect := Rules.WORLD_H / Rules.WORLD_W
		var w := minf(minf(size.x - 120.0, 780.0), (size.y - top - 80.0) / aspect)
		var h := w * aspect
		return Rect2((size.x - w) * 0.5, top, w, h)
	var w2 := MAP_W * us
	var h2 := MAP_H * us
	return Rect2(size.x - w2 - 12.0, 12.0, w2, h2)


# ------------------------------------------------------------------------------------------------
#  drawing helpers
# ------------------------------------------------------------------------------------------------

func _txt(p: Vector2, s: String, fs: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var size_i := int(round(float(fs) * us))
	draw_string(font, p + Vector2(1.2, 1.2), s, align, width, size_i, Color(0, 0, 0, 0.75))
	draw_string(font, p, s, align, width, size_i, col)


func _ctext(cx: float, y: float, s: String, fs: int, col: Color) -> void:
	_txt(Vector2(cx - 600.0, y), s, fs, col, HORIZONTAL_ALIGNMENT_CENTER, 1200.0)


func _panel(r: Rect2, edge := PANEL_EDGE) -> void:
	draw_rect(r, PANEL)
	draw_rect(r, edge, false, 1.5)
	# brass corner rivets
	for c in [r.position, r.position + Vector2(r.size.x, 0), r.position + Vector2(0, r.size.y), r.position + r.size]:
		draw_circle(c, 2.4, Color(0.86, 0.66, 0.30, 0.9))


func _bar(p: Vector2, w: float, h: float, frac: float, col: Color, label: String, value: String) -> void:
	frac = clampf(frac, 0.0, 1.0)
	draw_rect(Rect2(p, Vector2(w, h)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(p, Vector2(w * frac, h)), col)
	draw_rect(Rect2(p, Vector2(w, h)), Color(1, 1, 1, 0.25), false, 1.0)
	_txt(p + Vector2(6, h - 3.5 * us), label, 12, Color(1, 1, 1, 0.95))
	_txt(p + Vector2(6, h - 3.5 * us), value, 12, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_RIGHT, w - 12.0)


# ------------------------------------------------------------------------------------------------
#  main draw
# ------------------------------------------------------------------------------------------------

func _draw() -> void:
	if sim == null:
		return
	_draw_rain()
	_draw_vignette()
	_draw_status()
	_draw_banner_panel()
	_draw_map_panel()
	_draw_modes()
	_draw_prompt()
	_draw_lock()
	_draw_wave_warning()
	_draw_toasts()
	_draw_help()
	_draw_big_banner()


func _draw_rain() -> void:
	var inten := 0.0
	if sim.phase == Rules.Phase.HIGH:
		inten = 1.0
	elif sim.phase == Rules.Phase.EBB:
		inten = clampf(1.0 - Rules.phase_progress(sim.cycle_len, sim.t) * 6.0, 0.0, 1.0)
	if inten <= 0.02:
		return
	var n := int(70.0 * inten)
	for i in range(n):
		var x := fposmod(float(i) * 97.31 + anim * 55.0, size.x + 40.0) - 20.0
		var y := fposmod(float(i) * 53.77 + anim * 820.0 + float(i % 5) * 91.0, size.y + 40.0) - 20.0
		draw_line(Vector2(x, y), Vector2(x - 7.0, y + 17.0), Color(0.78, 0.88, 1.0, 0.22 * inten), 1.5)


func _draw_vignette() -> void:
	var low := 0.0
	if sim.hull < 30.0:
		low = (30.0 - sim.hull) / 30.0 * (0.5 + 0.5 * sin(anim * 6.0)) * 0.6
	var a := maxf(_dmg * 0.6, low)
	if sim.oxygen < 20.0:
		a = maxf(a, (20.0 - sim.oxygen) / 20.0 * 0.45)
	if a <= 0.01:
		return
	var steps := 8
	for i in range(steps):
		var k := float(i) / float(steps)
		var th := 6.0 + k * 46.0
		var col := Color(0.9, 0.08, 0.05, a * (1.0 - k) * 0.5)
		draw_rect(Rect2(0, 0, size.x, th), col)
		draw_rect(Rect2(0, size.y - th, size.x, th), col)
		draw_rect(Rect2(0, 0, th, size.y), col)
		draw_rect(Rect2(size.x - th, 0, th, size.y), col)


func _draw_status() -> void:
	var x := 12.0
	var y := 12.0
	var w := 214.0 * us
	var bh := 19.0 * us
	var gap := 4.0 * us
	var panel_h := (bh + gap) * 4.0 + 64.0 * us + 52.0 * us
	_panel(Rect2(x - 4, y - 4, w + 8, panel_h))
	var hull_col := Color(0.88, 0.32, 0.28) if sim.hull > 30.0 else Color(1.0, 0.15, 0.1)
	_bar(Vector2(x, y), w, bh, sim.hull / 100.0, hull_col, "HULL", "%d" % int(sim.hull))
	y += bh + gap
	_bar(Vector2(x, y), w, bh, sim.battery / 100.0, Color(0.95, 0.78, 0.25), "BATTERY", "%d" % int(sim.battery))
	y += bh + gap
	_bar(Vector2(x, y), w, bh, sim.oxygen / 100.0, Color(0.35, 0.8, 0.95), "OXYGEN", "%d" % int(sim.oxygen))
	y += bh + gap
	var wgt := sim.cargo_weight()
	var cap := sim.cargo_cap()
	_bar(Vector2(x, y), w, bh, float(wgt) / float(cap), Color(0.72, 0.52, 0.28), "CARGO", "%d/%d" % [wgt, cap])
	y += bh + gap + 13.0 * us
	_txt(Vector2(x, y), "Hold: %d scrap  %d ore  %d tab  %d lens" % [int(sim.cargo.scrap), int(sim.cargo.ore), int(sim.cargo.tablet), int(sim.cargo.lens)], 12, Color(0.9, 0.92, 0.95))
	y += 16.0 * us
	_txt(Vector2(x, y), "Pier stash: %d scrap  %d shards" % [sim.stash_scrap, sim.shards], 12, Color(0.98, 0.86, 0.5))
	y += 16.0 * us
	_txt(Vector2(x, y), "Rank %s   Buoys x%d" % [Rules.RANK_NAMES[sim.rank()], sim.buoy_stock], 12, Color(0.8, 0.9, 1.0))
	y += 8.0 * us
	_draw_scope(Vector2(x, y), w, 34.0 * us)
	# depth / pressure line
	var d := sim.depth_here()
	var rating := sim.pressure_rating()
	var dy := y + 34.0 * us + 14.0 * us
	var dcol := Color(0.8, 0.95, 1.0)
	var txt := "%s   depth %.1f m" % [Rules.MODE_NAMES[sim.mode], maxf(0.0, d)]
	if sim.mode == Rules.Mode.POD and d > 0.5:
		txt += "   pressure %d/%d" % [int(d), int(rating)]
		if d > rating:
			dcol = Color(1.0, 0.45, 0.4)
	_txt(Vector2(x, dy), txt, 12, dcol)


func _draw_scope(p: Vector2, w: float, h: float) -> void:
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.0, 0.07, 0.05, 0.8))
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.3, 0.9, 0.7, 0.5), false, 1.0)
	var cycles: float = [2.0, 5.0, 12.0][sim.freq_idx]
	var col: Color = [Color(0.45, 0.8, 1.0), Color(0.3, 0.95, 0.85), Color(1.0, 0.75, 0.35)][sim.freq_idx]
	var pts := PackedVector2Array()
	var steps := 60
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var env := sin(u * PI)
		var yy := sin(u * TAU * cycles - anim * 6.0) * h * 0.36 * _scope_amp * env
		pts.append(p + Vector2(u * w, h * 0.5 + yy))
	draw_polyline(pts, col, 1.6)
	_txt(p + Vector2(6, 12.0 * us), "SONAR %s %dHz" % [Rules.FREQ_NAMES[sim.freq_idx], int(Rules.FREQ_HZ[sim.freq_idx])], 11, col)
	if sim.ping_cd > 0.0:
		draw_rect(Rect2(p.x, p.y + h - 3, w * clampf(sim.ping_cd / 0.7, 0.0, 1.0), 3), Color(1, 1, 1, 0.5))


func _draw_banner_panel() -> void:
	var cx := size.x * 0.5
	var w := 470.0 * us
	var h := 74.0 * us
	var r := Rect2(cx - w * 0.5 - 30.0 * us, 10.0, w, h)
	# keep clear of the status column / map on narrow windows
	_panel(r)
	var pc: Color = PHASE_COL[sim.phase]
	# tide clock dial
	var c := r.position + Vector2(38.0 * us, h * 0.5)
	var rad := 27.0 * us
	draw_circle(c, rad + 4.0, Color(0.1, 0.07, 0.04, 0.9))
	for p in range(4):
		var a0 := -PI * 0.5 + TAU * Rules.phase_start(sim.cycle_len, p) / sim.cycle_len
		var a1 := a0 + TAU * Rules.phase_len(sim.cycle_len, p) / sim.cycle_len
		var col: Color = PHASE_COL[p]
		draw_arc(c, rad, a0 + 0.02, a1 - 0.02, 20, Color(col.r, col.g, col.b, 0.95 if p == sim.phase else 0.45), 6.0 * us)
	var na := -PI * 0.5 + TAU * sim.t / sim.cycle_len
	draw_line(c, c + Vector2.from_angle(na) * (rad - 4.0), Color(1, 1, 1), 2.5)
	draw_circle(c, 3.5, Color(0.86, 0.66, 0.3))
	var tx := r.position.x + 78.0 * us
	_txt(Vector2(tx, r.position.y + 26.0 * us), sim.phase_name(), 20, pc)
	var next_p := (sim.phase + 1) % 4
	_txt(Vector2(tx, r.position.y + 44.0 * us), "%s in %s    cycle %d" % [Rules.PHASE_SHORT[next_p], Rules.fmt_time(Rules.phase_remaining(sim.cycle_len, sim.t)), sim.cycle_no], 13, Color(0.9, 0.93, 1.0))
	_txt(Vector2(tx, r.position.y + 62.0 * us), Rules.PHASE_HINT[sim.phase], 11, Color(0.75, 0.82, 0.9, 0.9))
	# objective strip
	var orr := Rect2(r.position.x, r.end.y + 6.0, w, 24.0 * us)
	draw_rect(orr, Color(0.04, 0.07, 0.10, 0.5))
	_txt(Vector2(orr.position.x + 10, orr.position.y + 17.0 * us), "OBJECTIVE  " + sim.current_objective(), 13, Color(1.0, 0.93, 0.7))


func _draw_map_panel() -> void:
	var r := _map_rect()
	draw_rect(Rect2(r.position - Vector2(3, 3), r.size + Vector2(6, 6)), PANEL_EDGE, false, 3.0)
	var sx := r.size.x / Rules.WORLD_W
	var sy := r.size.y / Rules.WORLD_H
	for s in sim.spots:
		if not sim.is_spot_known(s) or (s.done and s.kind != Spot.Kind.VAULT and s.kind != Spot.Kind.LENS):
			continue
		if s.kind == Spot.Kind.ORE and not s.revealed:
			continue
		var p := r.position + Vector2(s.pos.x * sx, s.pos.y * sy)
		match s.kind:
			Spot.Kind.PIER:
				draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(1.0, 0.85, 0.4))
			Spot.Kind.RELAY:
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 4), p + Vector2(-5, 4)]), Color(1.0, 0.95, 0.6) if s.restored else Color(0.85, 0.3, 0.25))
			Spot.Kind.LENS:
				_diamond(p, 5.0, Color(0.45, 0.95, 1.0) if not s.done else Color(0.3, 0.3, 0.35))
			Spot.Kind.VAULT:
				_diamond(p, 4.5, Color(1.0, 0.72, 0.25) if not s.done else Color(0.4, 0.35, 0.25))
			Spot.Kind.WRECK:
				draw_rect(Rect2(p - Vector2(3, 2), Vector2(6, 4)), Color(0.75, 0.5, 0.3))
			Spot.Kind.STELE:
				draw_circle(p, 2.5, Color(0.4, 1.0, 0.9))
			Spot.Kind.ORE:
				draw_circle(p, 2.0, Color(1.0, 0.75, 0.25))
			_:
				draw_circle(p, 1.6, Color(0.8, 0.85, 0.9))
	for c in sim.creatures:
		if sim.is_creature_visible(c) and c.kind != Creature.Kind.ANEMONE:
			draw_circle(r.position + Vector2(c.pos.x * sx, c.pos.y * sy), 3.0, Color(1.0, 0.3, 0.25))
		elif c.kind == Creature.Kind.ANEMONE and sim.clock < c.seen_until:
			draw_circle(r.position + Vector2(c.pos.x * sx, c.pos.y * sy), 2.4, Color(1.0, 0.45, 0.5))
	for b in sim.buoys:
		draw_circle(r.position + Vector2((b.pos as Vector2).x * sx, (b.pos as Vector2).y * sy), 3.0, Color(1.0, 0.6, 0.2))
	if sim.has_waypoint:
		var wp := r.position + Vector2(sim.waypoint.x * sx, sim.waypoint.y * sy)
		draw_arc(wp, 4.0, 0.0, TAU, 12, Color(1, 1, 1), 1.5)
	var vp := r.position + Vector2(sim.pos.x * sx, sim.pos.y * sy)
	var dir := Vector2.from_angle(sim.angle)
	var perp := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([vp + dir * 7.0, vp - dir * 4.0 + perp * 4.0, vp - dir * 4.0 - perp * 4.0]), Color(1, 1, 1))
	draw_arc(vp, 8.0 + 2.0 * sin(anim * 4.0), 0.0, TAU, 16, Color(1, 1, 1, 0.4), 1.0)
	var label := "CHART %d%%" % int(sim.chart_pct() * 100.0)
	_txt(Vector2(r.position.x + 4, r.end.y + 15.0 * us), label + ("   [M] close   -   pier, wrecks and vaults you have found" if big_map else ("" if touch else "   [M] enlarge")), 11, Color(0.85, 0.92, 1.0))


func _diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)


func _draw_modes() -> void:
	var names := ["SKIFF", "LEGS", "POD"]
	var w := 98.0 * us
	var h := 26.0 * us
	var total := w * 3.0 + 12.0 * us
	var x0 := size.x * 0.5 - total * 0.5
	var y := size.y - h - 10.0
	if touch:
		y = size.y - h - 10.0
	for i in range(3):
		var r := Rect2(x0 + float(i) * (w + 6.0 * us), y, w, h)
		var active := sim.mode == i
		var ok := sim.can_enter(i, sim.pos)
		var bg := Color(0.04, 0.07, 0.10, 0.62)
		if active:
			bg = Color(0.55, 0.40, 0.16, 0.85)
		draw_rect(r, bg)
		draw_rect(r, PANEL_EDGE if (ok or active) else Color(0.4, 0.4, 0.4, 0.4), false, 1.5)
		var label: String = names[i] if touch else "[%d] %s" % [i + 1, names[i]]
		var col := Color(1, 1, 1) if (ok or active) else Color(0.55, 0.58, 0.62)
		_txt(Vector2(r.position.x, r.position.y + h - 8.0 * us), label, 13, col, HORIZONTAL_ALIGNMENT_CENTER, w)
	if sim.assist:
		_ctext(size.x * 0.5, y - 5.0, "GUIDED: modes switch automatically", 10, Color(0.6, 0.85, 0.7, 0.8))


func _draw_prompt() -> void:
	var s := sim.focus_text
	if sim.docked and sim.dock_spot != null:
		if sim.dock_spot.kind == Spot.Kind.PIER:
			s = "Docked  -  [E] pier services,  move to cast off"
		else:
			s = "Anchored at the relay  -  move to cast off"
	if s == "" or not sim.lock.is_empty():
		return
	if touch:
		s = s.replace("[Hold E]", "Hold ACT:").replace("[E]", "ACT:").replace("[2]", "LEGS")
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * us)).x + 36.0
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y - 102.0 * us, w, 30.0 * us)
	_panel(r, Color(1.0, 0.9, 0.5, 0.7))
	_txt(Vector2(r.position.x, r.position.y + 21.0 * us), s, 15, Color(1.0, 0.96, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw_lock() -> void:
	if sim.lock.is_empty():
		return
	var lk := sim.lock
	var w := 460.0 * us
	var h := 132.0 * us
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y * 0.5 + 70.0, w, h)
	_panel(r, Color(1.0, 0.8, 0.35, 0.9))
	var sp: Spot = lk.spot
	_txt(Vector2(r.position.x, r.position.y + 22.0 * us), "HARMONIC CUTTER  -  %s" % sp.title, 15, Color(1.0, 0.92, 0.7), HORIZONTAL_ALIGNMENT_CENTER, w)
	var tr := Rect2(r.position.x + 24.0, r.position.y + 38.0 * us, w - 48.0, 24.0 * us)
	draw_rect(tr, Color(0, 0, 0, 0.6))
	var target := float(lk.get("target", 0.5))
	var width := 0.065 + (0.035 if sim.vault_cracks > 0 else 0.0)
	draw_rect(Rect2(tr.position.x + tr.size.x * (target - width), tr.position.y, tr.size.x * width * 2.0, tr.size.y), Color(0.3, 0.95, 0.5, 0.35))
	var cur := float(lk.get("pos", 0.5))
	var err := float(lk.get("err", 0.5))
	var ccol := Color(0.4, 1.0, 0.55) if err <= width else (Color(1.0, 0.8, 0.3) if err < 0.22 else Color(1.0, 0.35, 0.3))
	draw_rect(Rect2(tr.position.x + tr.size.x * cur - 3.0, tr.position.y - 4.0, 6.0, tr.size.y + 8.0), ccol)
	draw_rect(tr, Color(1, 1, 1, 0.3), false, 1.0)
	var by := tr.end.y + 12.0 * us
	_bar(Vector2(tr.position.x, by), tr.size.x, 15.0 * us, float(lk.get("prog", 0.0)), Color(0.35, 0.85, 0.5), "CUT", "")
	_bar(Vector2(tr.position.x, by + 21.0 * us), tr.size.x, 15.0 * us, float(lk.get("alarm", 0.0)), Color(0.95, 0.3, 0.25), "ALARM", "")
	var hint := "Drag the joystick left/right to tune" if touch else "A / D (or arrows) tune the tone  -  Esc abort"
	_txt(Vector2(r.position.x, r.end.y - 6.0), hint, 11, Color(0.8, 0.88, 0.95), HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw_wave_warning() -> void:
	if not sim.siren_on:
		return
	var eta := Rules.wave_eta(sim.cycle_len, sim.t, sim.pos.x)
	var pulse := 0.55 + 0.45 * sin(anim * 7.0)
	var w := 470.0 * us
	var r := Rect2(size.x * 0.5 - w * 0.5, 124.0 * us, w, 48.0 * us)
	draw_rect(r, Color(0.5, 0.05, 0.05, 0.55 + 0.25 * pulse))
	draw_rect(r, Color(1.0, 0.4, 0.3, 0.9), false, 2.0)
	var head := "FLOOD WAVE IN %ds" % int(ceil(eta)) if eta > 0.0 else "THE WAVE IS ON YOU"
	if sim.in_safe_zone():
		head += "  -  you are anchored"
	_txt(Vector2(r.position.x, r.position.y + 21.0 * us), head, 18, Color(1.0, 0.9, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
	var adv := "Reach the pier or the relay, or seal the hull" + ("" if touch else " [3]")
	if sim.assist:
		adv = "Guided: the pod seals itself - get clear of the shallows"
	_txt(Vector2(r.position.x, r.position.y + 40.0 * us), adv, 12, Color(1.0, 0.85, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw_toasts() -> void:
	var y := size.y * 0.5 - 92.0
	var i := 0
	for tt in toasts:
		var a := clampf(minf(float(tt.age) * 5.0, (float(tt.life) - float(tt.age)) * 2.0), 0.0, 1.0)
		var col: Color = KIND_COL.get(tt.kind, Color.WHITE)
		var s: String = tt.text
		var wd := minf(size.x - 40.0, font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * us)).x + 30.0)
		var r := Rect2(size.x * 0.5 - wd * 0.5, y + float(i) * 34.0 * us, wd, 28.0 * us)
		draw_rect(r, Color(0.03, 0.05, 0.08, 0.7 * a))
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(col.r, col.g, col.b, a))
		_txt(Vector2(r.position.x + 4, r.position.y + 20.0 * us), s, 15, Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER, wd - 4.0)
		i += 1


func _draw_help() -> void:
	if touch or big_map or not show_help or help_t > 75.0 or not sim.lock.is_empty():
		return
	var a := clampf((75.0 - help_t) / 8.0, 0.0, 1.0)
	var lines := [
		"WASD / arrows steer     Click: set waypoint     SPACE ping     F sonar frequency",
		"1 / 2 / 3 skiff - legs - pod     E dock / interact (hold E to dig)     B buoy     T torch",
		"Shift silent running     X blow ballast     M chart     Esc pause     H hide this",
	]
	var y := size.y - 156.0
	for ln in lines:
		_ctext(size.x * 0.5, y, ln, 12, Color(0.88, 0.94, 1.0, 0.85 * a))
		y += 16.0 * us


func _draw_big_banner() -> void:
	if banner_t <= 0.0:
		return
	var a := clampf(minf(banner_t * 2.0, (3.2 - banner_t) * 4.0), 0.0, 1.0)
	var c := Vector2(size.x * 0.5, size.y * 0.30)
	draw_rect(Rect2(0, c.y - 40.0 * us, size.x, 84.0 * us), Color(0.0, 0.0, 0.0, 0.35 * a))
	_ctext(c.x, c.y + 6.0, banner_text, 38, Color(banner_col.r, banner_col.g, banner_col.b, a))
	_ctext(c.x, c.y + 34.0 * us, banner_sub, 16, Color(1, 1, 1, 0.9 * a))
