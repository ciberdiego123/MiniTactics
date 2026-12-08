extends RefCounted
## Shared look for the game and the menus: colours, panels, buttons and fonts.

const Characters = preload("res://draw/characters.gd")

const UI_BG := Color(0.09, 0.1, 0.14, 0.9)
const UI_BORDER := Color(0.56, 0.46, 0.27)
const UI_GOLD := Color(0.86, 0.7, 0.4)
const HERO_COL := Color(0.55, 0.75, 1.0)
const ENEMY_COL := Color(1.0, 0.5, 0.45)
const TEXT := Color(0.92, 0.92, 0.96)
const MUTED := Color(0.62, 0.64, 0.72)

static var _bold: FontVariation


static func bold() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold


static func team_color(team: int) -> Color:
	return HERO_COL if team == 0 else ENEMY_COL


static func panel_style(bg := UI_BG, border := UI_BORDER, bw := 2, radius := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func selected_style() -> StyleBoxFlat:
	var sb := button_style()
	sb.bg_color = Color(0.32, 0.27, 0.15)
	sb.border_color = Color(1, 0.85, 0.45)
	sb.set_border_width_all(3)
	return sb


static func button_style() -> StyleBoxFlat:
	var sb := panel_style(Color(0.16, 0.17, 0.23), Color(0.35, 0.37, 0.45), 2, 8)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.shadow_size = 3
	return sb


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 15
	th.set_stylebox("panel", "PanelContainer", panel_style())
	th.set_stylebox("panel", "TooltipPanel", panel_style(Color(0.07, 0.08, 0.11, 0.96), UI_GOLD.darkened(0.2), 1, 6))
	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_font_size("font_size", "TooltipLabel", 14)
	th.set_color("font_color", "Label", TEXT)
	th.set_color("default_color", "RichTextLabel", Color(0.8, 0.82, 0.88))
	th.set_font_size("normal_font_size", "RichTextLabel", 13)
	th.set_font_size("bold_font_size", "RichTextLabel", 13)
	th.set_font("bold_font", "RichTextLabel", bold())
	var normal := button_style()
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.22, 0.23, 0.31)
	hover.border_color = UI_GOLD
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.12, 0.13, 0.18)
	pressed.border_color = UI_GOLD
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color(0.11, 0.11, 0.14, 0.85)
	disabled.border_color = Color(0.22, 0.22, 0.27)
	disabled.shadow_size = 0
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color(1, 0.92, 0.7))
	th.set_color("font_pressed_color", "Button", Color(1, 0.92, 0.7))
	th.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.5))
	return th


static func label(text: String, size := 15, col := TEXT, is_bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if is_bold:
		l.add_theme_font_override("font", bold())
	return l


static func button(text: String, on_press: Callable, min_w := 120.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 40)
	b.pressed.connect(on_press)
	return b


## Head-and-shoulders portrait of a unit kind, in a framed box.
static func portrait(kind: String, col: Color, sz: float, border: Color, bg := Color(0.13, 0.14, 0.19)) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.clip_contents = true
	c.draw.connect(draw_portrait.bind(c, kind, col, sz, border, bg))
	return c


static func draw_portrait(ci: Control, kind: String, col: Color, sz: float, border: Color, bg: Color, t := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(8)
	ci.draw_style_box(sb, Rect2(Vector2.ZERO, Vector2(sz, sz)))
	var inf := Characters.info(kind)
	var k: float = sz / 50.0 * inf["scale"]
	var face: float = inf["face"] * k
	ci.draw_set_transform(Vector2(sz * 0.5, sz * 0.55 + face), 0.0, Vector2(k, k))
	Characters.draw(ci, kind, col, t)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var fr := StyleBoxFlat.new()
	fr.draw_center = false
	fr.border_color = border
	fr.set_border_width_all(2 if border.a > 0 else 0)
	fr.set_corner_radius_all(8)
	ci.draw_style_box(fr, Rect2(Vector2.ZERO, Vector2(sz, sz)))
