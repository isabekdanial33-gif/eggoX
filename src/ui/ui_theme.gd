class_name UITheme
## One look for every screen: IBM Plex Sans (OFL), dark translucent panels and a thin olive line,
## the colour of the stairwell paint.

const FONT := preload("res://assets/fonts/IBMPlexSans-Variable.ttf")
const MONO := preload("res://assets/fonts/IBMPlexMono-Regular.ttf")
const BG := Color(0.03, 0.032, 0.028, 0.94)
const BG2 := Color(0.075, 0.08, 0.066, 0.92)
const SLOT := Color(0.09, 0.095, 0.08, 0.9)
const LINE := Color(0.42, 0.47, 0.27)
const TEXT := Color(0.9, 0.9, 0.86)
const DIM := Color(0.55, 0.57, 0.51)
const WARN := Color(0.86, 0.43, 0.33)
const GOOD := Color(0.62, 0.74, 0.45)

static var _theme: Theme
static var _fonts: Dictionary = {}

static func font(weight := 400) -> Font:
	if not _fonts.has(weight):
		var fv := FontVariation.new()
		fv.base_font = FONT
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = {ts.name_to_tag("wght"): weight}
		_fonts[weight] = fv
	return _fonts[weight]

static func box(bg: Color, border := Color(0, 0, 0, 0), bw := 0, margin := 12.0, radius := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_content_margin_all(margin)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb

static func get_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(420)
	t.default_font_size = 17
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(BG, Color(LINE, 0.45), 1, 22))
	t.set_stylebox("panel", "Panel", box(BG2, Color(LINE, 0.25), 1, 8))
	# buttons: text on a faint plate, olive when hovered
	var bn := box(Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.07), 1, 10)
	bn.content_margin_left = 16; bn.content_margin_right = 16
	var bh := box(Color(LINE, 0.28), Color(LINE, 0.95), 1, 10)
	bh.content_margin_left = 16; bh.content_margin_right = 16
	var bp := box(Color(LINE, 0.45), Color(LINE, 1.0), 1, 10)
	bp.content_margin_left = 16; bp.content_margin_right = 16
	var bd := box(Color(1, 1, 1, 0.015), Color(1, 1, 1, 0.03), 1, 10)
	bd.content_margin_left = 16; bd.content_margin_right = 16
	for cls in ["Button", "OptionButton", "CheckBox"]:
		t.set_stylebox("normal", cls, bn if cls != "CheckBox" else box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6))
		t.set_stylebox("hover", cls, bh)
		t.set_stylebox("pressed", cls, bp)
		t.set_stylebox("hover_pressed", cls, bp)
		t.set_stylebox("disabled", cls, bd)
		t.set_stylebox("focus", cls, box(Color(0, 0, 0, 0), Color(LINE, 0.6), 1, 10))
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color(1, 1, 0.96))
		t.set_color("font_pressed_color", cls, Color(1, 1, 0.96))
		t.set_color("font_disabled_color", cls, Color(DIM, 0.6))
	t.set_stylebox("panel", "PopupMenu", box(BG, Color(LINE, 0.5), 1, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(LINE, 0.35), Color(0, 0, 0, 0), 0, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1, 1, 0.96))
	# sliders: a hairline with an olive fill
	var sl := box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 0, 1)
	sl.content_margin_top = 2; sl.content_margin_bottom = 2
	var sf := box(LINE, Color(0, 0, 0, 0), 0, 0, 1)
	sf.content_margin_top = 2; sf.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", sf)
	t.set_stylebox("grabber_area_highlight", "HSlider", sf)
	var g := GradientTexture2D.new()
	g.width = 14; g.height = 14
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5); g.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, TEXT); gr.set_color(1, Color(TEXT, 0.0))
	gr.set_offset(0, 0.55); gr.set_offset(1, 0.62)
	g.gradient = gr
	t.set_icon("grabber", "HSlider", g)
	t.set_icon("grabber_highlight", "HSlider", g)
	t.set_stylebox("panel", "TooltipPanel", box(BG, Color(LINE, 0.6), 1, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	var sc := box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 0, 3)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox("grabber", "VScrollBar", sc)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(LINE, 0.6), Color(0, 0, 0, 0), 0, 0, 3))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(LINE, Color(0, 0, 0, 0), 0, 0, 3))
	_theme = t
	return t

static func label(text: String, size := 17, col := TEXT, weight := 420) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if weight != 420:
		l.add_theme_font_override("font", font(weight))
	return l
