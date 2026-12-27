extends Control
## Draws the ledger and the sector map. Each one lives in a SubViewport and is shown on a mesh on the desk.

const TOWER_COL := [Color("3f78b5"), Color("d2902c"), Color("4b8f52"), Color("b8483c"), Color("6b5a75")]
const INK := Color("2a2430")
var kind := "ledger"
var sim = null
var font: Font
var bold: FontVariation
var hand: FontVariation

func _init() -> void:
	font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.9
	hand = FontVariation.new()
	hand.base_font = font
	hand.variation_transform = Transform2D(Vector2(1, 0.0), Vector2(0.28, 1), Vector2.ZERO)

func txt(p: Vector2, s: String, sz: int, c := INK, f: Font = null, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(f if f else font, p, s, al, w, sz, c)

func _draw() -> void:
	if sim == null:
		return
	if kind == "ledger":
		_ledger()
	else:
		_map()

func _ledger() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("e9d9b4"))
	for i in 26:
		draw_line(Vector2(30, 132 + i * 43), Vector2(size.x - 30, 132 + i * 43), Color(0.35, 0.45, 0.6, 0.35), 2)
	draw_line(Vector2(88, 0), Vector2(88, size.y), Color(0.8, 0.25, 0.2, 0.5), 2)
	txt(Vector2(100, 62), "STATION LEDGER", 44, INK, bold)
	txt(Vector2(100, 104), "Signed out for the night. If they're not in here, they're not ours.", 23, Color("6a5a55"), hand)
	txt(Vector2(size.x - 210, 62), "NIGHT %d" % sim.night, 38, Color("9a3528"), bold)
	var y := 164.0
	for e in sim.world.data.ledger:
		var s: String = sim.status_of(e.key)
		var col := INK
		if s.begins_with("HOME"): col = Color("2f7a3f")
		elif s != "OUT": col = Color("b02a22")
		txt(Vector2(100, y), e.name, 30, INK, bold)
		txt(Vector2(410, y), e.what, 27, Color("4a4048"))
		txt(Vector2(690, y), s, 28 if s.length() < 12 else 22, col, bold)
		if s.begins_with("MISSING") or s.begins_with("LOST"):
			draw_line(Vector2(98, y - 10), Vector2(385, y - 8), Color(0.7, 0.15, 0.12, 0.6), 3)
		y += 43.0
	y += 14
	txt(Vector2(100, y + 22), "What the living do:", 28, Color("3b4f86"), hand)
	for l in ["breathe (steady pulse on the scope)", "bring their weather with them (check radar)", "never say it twice the same way", "leave the compass alone, mostly", "never ask for THIS station"]:
		y += 36
		txt(Vector2(118, y + 22), "- " + l, 25, Color("3b4f86"), hand)
	var f: float = sim.world.data.logs[sim.night - 1].freq
	draw_set_transform(Vector2(size.x - 262, size.y - 178), -0.06)
	draw_rect(Rect2(0, 0, 226, 138), Color("f2e27a"))
	txt(Vector2(14, 40), "taped under desk:", 23, Color("5a4a2a"), hand)
	txt(Vector2(14, 84), "%.1f" % f, 44, Color("8a2f22"), bold)
	txt(Vector2(14, 120), "between calls. H.M.", 22, Color("5a4a2a"), hand)
	draw_set_transform(Vector2.ZERO)

func cell_rect(s: String) -> Rect2:
	var cw := (size.x - 90) / 4.0
	var ch := (size.y - 190) / 3.0
	return Rect2(60 + (s.unicode_at(0) - 65) * cw, 96 + (s.unicode_at(1) - 49) * ch, cw, ch)

func _map() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("e4dcc0"))
	var reg: Dictionary = sim.world.data.regions
	for s in reg:
		var c: Color = TOWER_COL[int(reg[s])]
		draw_rect(cell_rect(s), Color("6fa6ea") if int(reg[s]) == 0 else Color(c, 0.62))
		txt(cell_rect(s).position + Vector2(cell_rect(s).size.x - 40, 44), str(int(reg[s]) + 1), 42, Color(c.darkened(0.35), 0.85), bold)
	for k in 9:                                 # contour lines
		var pts := PackedVector2Array()
		for i in 61:
			var x := 60.0 + (size.x - 90) * i / 60.0
			pts.append(Vector2(x, clampf(150 + k * 72 + sin(i * 0.21 + k * 1.3) * 34 + sin(i * 0.47 + k) * 15, 98, size.y - 96)))
		draw_polyline(pts, Color(0.35, 0.3, 0.25, 0.28), 2, true)
	for s in reg:
		var r := cell_rect(s)
		draw_rect(r, Color(INK, 0.55), false, 2)
		txt(r.position + Vector2(9, 30), s, 25, Color(INK, 0.55), bold)
	txt(Vector2(60, 66), "SECTOR MAP", 46, INK, bold)
	txt(Vector2(392, 64), "trail markers and the tower that can reach them", 25, Color("5a5048"), hand)
	var n := {}
	for m in sim.world.data.markers:
		var s: String = sim.world.data.markers[m]
		var r := cell_rect(s)
		var h := hash(m)
		var p := r.position + Vector2(r.size.x * (0.30 + 0.32 * ((h >> 4) % 100) / 100.0), r.size.y * (0.42 + 0.26 * ((h >> 12) % 100) / 100.0))
		n[m] = p
		draw_circle(p, 9, INK)
		draw_circle(p, 5, Color("f5edd8"))
		var w := bold.get_string_size(m, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_rect(Rect2(p + Vector2(13, -26), Vector2(w + 12, 44)), Color("f5edd8"))
		draw_rect(Rect2(p + Vector2(13, -26), Vector2(w + 12, 44)), INK, false, 2)
		txt(p + Vector2(19, 10), m, 40, INK, bold)
	var st := cell_rect("C2").position + Vector2(0, 6)
	draw_circle(st, 25, Color("f5edd8"))
	draw_arc(st, 25, 0, TAU, 30, INK, 3, true)
	draw_colored_polygon(PackedVector2Array([st + Vector2(-12, 14), st + Vector2(0, -19), st + Vector2(12, 14)]), Color("9a3528"))
	txt(st + Vector2(-26, 52), "STN 9", 22, Color("9a3528"), bold)
	var x := 60.0
	for k in 4:
		draw_rect(Rect2(x, size.y - 74, 42, 42), TOWER_COL[k])
		draw_rect(Rect2(x, size.y - 74, 42, 42), INK, false, 2)
		txt(Vector2(x + 13, size.y - 42), str(k + 1), 30, Color.WHITE, bold)
		txt(Vector2(x + 52, size.y - 43), sim.world.data.towers[k], 27, INK, bold)
		x += (size.x - 90) / 4.0
