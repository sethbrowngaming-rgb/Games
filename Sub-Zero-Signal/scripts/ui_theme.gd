extends RefCounted
## Shared look for panels and menus: slate metal, amber bakelite trim, green-tube text.

const AMBER := Color(1.0, 0.68, 0.26)
const SLATE := Color(0.09, 0.11, 0.14, 0.96)
const TUBE := Color(0.45, 1.0, 0.7)


static func box(bg: Color, border: Color, bw: int = 2, radius: int = 4, margin: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.7
	sb.content_margin_bottom = margin * 0.7
	return sb


static func make_theme(scale: float = 1.0) -> Theme:
	var t := Theme.new()
	t.default_font_size = int(17 * scale)
	t.set_stylebox("panel", "PanelContainer", box(SLATE, Color(0.35, 0.38, 0.4), 2, 6, int(18 * scale)))
	t.set_stylebox("panel", "Panel", box(SLATE, Color(0.35, 0.38, 0.4), 2, 6))
	t.set_stylebox("normal", "Button", box(Color(0.17, 0.19, 0.21), Color(0.38, 0.36, 0.3), 2, 4, int(12 * scale)))
	t.set_stylebox("hover", "Button", box(Color(0.24, 0.22, 0.17), AMBER, 2, 4, int(12 * scale)))
	t.set_stylebox("pressed", "Button", box(Color(0.35, 0.24, 0.1), AMBER, 2, 4, int(12 * scale)))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color(1.0, 0.8, 0.4, 0.8), 2, 4, int(12 * scale)))
	t.set_stylebox("disabled", "Button", box(Color(0.12, 0.13, 0.14), Color(0.22, 0.22, 0.22), 2, 4, int(12 * scale)))
	t.set_color("font_color", "Button", Color(0.92, 0.9, 0.84))
	t.set_color("font_hover_color", "Button", AMBER)
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.85, 0.6))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.45))
	t.set_color("font_color", "Label", Color(0.9, 0.9, 0.86))
	t.set_color("font_color", "CheckBox", Color(0.9, 0.9, 0.86))
	t.set_color("font_color", "OptionButton", Color(0.92, 0.9, 0.84))
	t.set_stylebox("normal", "OptionButton", box(Color(0.17, 0.19, 0.21), Color(0.38, 0.36, 0.3), 2, 4, int(12 * scale)))
	t.set_stylebox("hover", "OptionButton", box(Color(0.24, 0.22, 0.17), AMBER, 2, 4, int(12 * scale)))
	t.set_stylebox("pressed", "OptionButton", box(Color(0.35, 0.24, 0.1), AMBER, 2, 4, int(12 * scale)))
	t.set_stylebox("slider", "HSlider", box(Color(0.05, 0.05, 0.06), Color(0.3, 0.3, 0.3), 1, 3, 4))
	t.set_stylebox("grabber_area", "HSlider", box(Color(0.6, 0.42, 0.15), Color(0.6, 0.42, 0.15), 1, 3, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(AMBER, AMBER, 1, 3, 4))
	t.set_stylebox("background", "ProgressBar", box(Color(0.04, 0.05, 0.05), Color(0.25, 0.27, 0.27), 1, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(Color(0.3, 0.85, 0.5), Color(0.3, 0.85, 0.5), 0, 2, 0))
	t.set_color("font_color", "ProgressBar", Color(0.05, 0.05, 0.05))
	t.set_stylebox("panel", "TabContainer", box(SLATE, Color(0.35, 0.38, 0.4)))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("default_color", "RichTextLabel", Color(0.9, 0.9, 0.86))
	t.set_constant("separation", "VBoxContainer", int(8 * scale))
	t.set_constant("separation", "HBoxContainer", int(8 * scale))
	return t


static func label(text: String, size: int = 0, color: Color = Color(0.9, 0.9, 0.86)) -> Label:
	var l := Label.new()
	l.text = text
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, cb: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(cb)
	return b
