extends Control
## Film overlay: title cards, HUD call-outs, letterbox bars and fades, drawn on top of the real game.

const BRASS := Color(0.93, 0.75, 0.32)
const PARCH := Color(0.96, 0.93, 0.84)
const SEA := Color(0.36, 0.82, 0.88)

var now: float = 0.0
var bars: float = 0.0            # 0..1 letterbox amount
var black: float = 0.0           # 0..1 fade to black
var cards: Array = []            # {text, sub, t0, t1, style}
var callouts: Array = []         # {rect, label, t0, t1}
var hud_on: bool = false         # the gameplay HUD is showing (tags move out of its way)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func add_card(text: String, sub: String, t0: float, t1: float, style: String = "tag") -> void:
	cards.append({"text": text, "sub": sub, "t0": t0, "t1": t1, "style": style})

func add_callout(rect: Rect2, label: String, t0: float, t1: float) -> void:
	callouts.append({"rect": rect, "label": label, "t0": t0, "t1": t1})

func clear_all() -> void:
	cards.clear()
	callouts.clear()

func _a(t0: float, t1: float) -> float:
	return clampf(minf((now - t0) / 0.35, (t1 - now) / 0.45), 0.0, 1.0)

func _font() -> Font:
	return ThemeDB.fallback_font

func _centered(p: Vector2, s: String, fs: int, col: Color) -> void:
	var f: Font = _font()
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, p + Vector2(-w * 0.5 + fs * 0.05, fs * 0.05), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, Color(0.0, 0.0, 0.0, 0.6 * col.a))
	draw_string(f, p + Vector2(-w * 0.5, 0.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)

func _draw() -> void:
	var S: Vector2 = size
	var k: float = S.y / 1080.0
	for c in cards:
		var a: float = _a(float(c["t0"]), float(c["t1"]))
		if a <= 0.001:
			continue
		var style: String = String(c["style"])
		if style == "title":
			var rise: float = (1.0 - a) * 14.0 * k
			draw_rect(Rect2(Vector2.ZERO, S), Color(0.0, 0.04, 0.08, 0.38 * a))
			_centered(Vector2(S.x * 0.5, S.y * 0.46 + rise), String(c["text"]), int(150.0 * k), Color(PARCH.r, PARCH.g, PARCH.b, a))
			_centered(Vector2(S.x * 0.5, S.y * 0.46 + 78.0 * k + rise), String(c["sub"]), int(46.0 * k), Color(BRASS.r, BRASS.g, BRASS.b, a))
		elif style == "end":
			draw_rect(Rect2(Vector2.ZERO, S), Color(0.0, 0.03, 0.06, 0.62 * a))
			var parts: PackedStringArray = String(c["sub"]).split("|")
			_centered(Vector2(S.x * 0.5, S.y * 0.40), String(c["text"]), int(132.0 * k), Color(PARCH.r, PARCH.g, PARCH.b, a))
			var y: float = S.y * 0.40 + 86.0 * k
			var i: int = 0
			for p in parts:
				var col: Color = BRASS if i == 0 else SEA
				var fs: int = int((50.0 if i == 0 else 40.0) * k)
				_centered(Vector2(S.x * 0.5, y), p.strip_edges(), fs, Color(col.r, col.g, col.b, a))
				y += 62.0 * k
				i += 1
		else:
			# tag: big line in the lower-left over a soft gradient
			var x: float = 96.0 * k - (1.0 - a) * 40.0 * k
			var y2: float = S.y * (0.30 if hud_on else 0.80)
			var f: Font = _font()
			var fs2: int = int(84.0 * k)
			var tw: float = f.get_string_size(String(c["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
			draw_rect(Rect2(Vector2(x - 36.0 * k, y2 - 92.0 * k), Vector2(tw + 72.0 * k, 130.0 * k)), Color(0.0, 0.05, 0.1, 0.42 * a))
			draw_rect(Rect2(Vector2(x - 36.0 * k, y2 - 92.0 * k), Vector2(8.0 * k, 130.0 * k)), Color(BRASS.r, BRASS.g, BRASS.b, a))
			draw_string(f, Vector2(x + 3.0 * k, y2 + 3.0 * k), String(c["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs2, Color(0, 0, 0, 0.6 * a))
			draw_string(f, Vector2(x, y2), String(c["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs2, Color(PARCH.r, PARCH.g, PARCH.b, a))
			if String(c["sub"]) != "":
				draw_string(f, Vector2(x, y2 + 30.0 * k), String(c["sub"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(32.0 * k), Color(SEA.r, SEA.g, SEA.b, a))
	for co in callouts:
		var a2: float = _a(float(co["t0"]), float(co["t1"]))
		if a2 <= 0.001:
			continue
		var r: Rect2 = co["rect"]
		var pulse: float = 0.5 + 0.5 * sin(now * 6.0)
		var rr: Rect2 = r.grow((6.0 + 4.0 * pulse) * k)
		draw_rect(rr, Color(BRASS.r, BRASS.g, BRASS.b, 0.16 * a2), true)
		draw_rect(rr, Color(BRASS.r, BRASS.g, BRASS.b, (0.75 + 0.25 * pulse) * a2), false, 4.0 * k)
		var f2: Font = _font()
		var fs3: int = int(30.0 * k)
		var lw: float = f2.get_string_size(String(co["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
		var lx: float = clampf(rr.position.x + rr.size.x * 0.5 - lw * 0.5, 24.0 * k, S.x - lw - 24.0 * k)
		var above: bool = rr.position.y > S.y * 0.45
		var ly: float = rr.position.y - 18.0 * k if above else rr.end.y + 40.0 * k
		if rr.get_center().x > S.x * 0.72 and rr.get_center().y > S.y * 0.82:
			# bottom-right corner: put the label beside the box, not on the meters above it
			lx = rr.position.x - lw - 36.0 * k
			ly = rr.get_center().y + 10.0 * k
		draw_rect(Rect2(Vector2(lx - 14.0 * k, ly - 32.0 * k), Vector2(lw + 28.0 * k, 46.0 * k)), Color(0.0, 0.05, 0.1, 0.82 * a2))
		draw_string(f2, Vector2(lx, ly), String(co["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs3, Color(PARCH.r, PARCH.g, PARCH.b, a2))
	if bars > 0.001:
		var bh: float = S.y * 0.075 * bars
		draw_rect(Rect2(Vector2.ZERO, Vector2(S.x, bh)), Color.BLACK)
		draw_rect(Rect2(Vector2(0.0, S.y - bh), Vector2(S.x, bh)), Color.BLACK)
	if black > 0.001:
		draw_rect(Rect2(Vector2.ZERO, S), Color(0.0, 0.0, 0.0, black))
