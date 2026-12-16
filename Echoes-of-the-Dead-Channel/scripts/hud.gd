class_name Hud
extends Control
## The only screen-space UI during a run: a dot, the context prompt, short messages and
## reel subtitles. Everything else is on the rig.

var sim: Sim
var msg := ""
var msg_t := 0.0
var sub_title := ""
var sub_text := ""
var sub_t := 0.0
var cinematic := false
var touch := false
var caption := ""
var caption_sub := ""
var caption_a := 0.0
var font: Font = ThemeDB.fallback_font

func _ready() -> void:
	set_anchors_and_offsets_preset.call_deferred(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func say(text: String, secs := 3.5) -> void:
	msg = text
	msg_t = secs

func subtitle(title: String, text: String, secs: float) -> void:
	sub_title = title
	sub_text = text
	sub_t = secs

func clear() -> void:
	msg_t = 0.0
	sub_t = 0.0

func update(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	sub_t = maxf(0.0, sub_t - delta)
	queue_redraw()

func _center(y: float, text: String, fs: int, col: Color) -> void:
	draw_string(font, Vector2(2, y + 2), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(0, 0, 0, col.a * 0.85))
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, col)

func _draw() -> void:
	if caption != "" and caption_a > 0.0:
		_center(size.y * 0.5, caption, 68, Color(0.55, 1.0, 0.7, caption_a))
		if caption_sub != "":
			_center(size.y * 0.5 + 54, caption_sub, 28, Color(1.0, 0.7, 0.3, caption_a))
	if sim == null or cinematic:
		return
	var c := size * 0.5
	draw_circle(c, 2.5, Color(0.8, 1.0, 0.85, 0.7))
	if sim.prompt != "" and sim.outcome == "":
		var y := size.y * (0.64 if touch else 0.86)
		var key := "" if touch else "[E]  "
		if sim.prompt.begins_with("MAG") or sim.prompt.begins_with("TRANSMITTER") or sim.prompt.begins_with("FUSE") or sim.prompt.begins_with("SUB") or sim.prompt.begins_with("CARRIER"):
			key = ""
		_center(y, key + sim.prompt, 26, Color(1.0, 0.78, 0.4))
		if sim.work > 0.0:
			var w := 260.0
			draw_rect(Rect2(c.x - w / 2, y + 16, w, 10), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(c.x - w / 2, y + 16, w * sim.work, 10), Color(0.4, 1.0, 0.6))
	if msg_t > 0.0:
		_center(56, msg, 26, Color(0.6, 1.0, 0.72, minf(1.0, msg_t * 2.0)))
	if sub_t > 0.0:
		var a := minf(1.0, sub_t * 2.0)
		var width := minf(size.x * 0.56, 760.0)
		var fs := 21
		var lines := font.get_multiline_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, width, fs)
		var top := 92.0
		var left := 28.0
		draw_rect(Rect2(left - 12, top - 34, width + 24, lines.y + 52), Color(0, 0.03, 0.015, 0.72 * a))
		draw_string(font, Vector2(left, top - 8), sub_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.68, 0.25, a))
		draw_multiline_string(font, Vector2(left, top + 24), sub_text, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, Color(0.75, 1.0, 0.82, a))
