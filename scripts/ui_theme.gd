class_name UiTheme
extends RefCounted
## 4반의눈대전 크리스마스 테마: 색상과 공통 스타일 팩토리

const NIGHT: Color = Color(0.04, 0.12, 0.20, 1.0)
const PINE: Color = Color(0.07, 0.33, 0.21, 1.0)
const PINE_DEEP: Color = Color(0.03, 0.20, 0.13, 1.0)
const CANDY: Color = Color(0.85, 0.17, 0.21, 1.0)
const CANDY_HOVER: Color = Color(0.96, 0.30, 0.32, 1.0)
const GOLD: Color = Color(1.0, 0.82, 0.33, 1.0)
const SNOW: Color = Color(0.97, 0.99, 1.0, 1.0)


static func _round(s: StyleBoxFlat, r: int) -> void:
	s.corner_radius_top_left = r
	s.corner_radius_top_right = r
	s.corner_radius_bottom_left = r
	s.corner_radius_bottom_right = r


static func _border(s: StyleBoxFlat, w: int, c: Color) -> void:
	s.border_width_left = w
	s.border_width_top = w
	s.border_width_right = w
	s.border_width_bottom = w
	s.border_color = c


static func panel(bg: Color, radius: int = 16, pad_x: int = 14, pad_y: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	_round(s, radius)
	_border(s, 2, Color(GOLD.r, GOLD.g, GOLD.b, 0.55))
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.3)
	s.shadow_size = 6
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func apply_button(btn: Button, primary: bool) -> void:
	var base: Color = CANDY if primary else PINE
	var hover: Color = CANDY_HOVER if primary else Color(0.1, 0.42, 0.27, 1.0)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(base.r, base.g, base.b, 0.92)
	_round(n, 14)
	_border(n, 2, Color(GOLD.r, GOLD.g, GOLD.b, 0.85 if primary else 0.55))
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	n.shadow_size = 8
	n.content_margin_left = 16
	n.content_margin_right = 16
	n.content_margin_top = 8
	n.content_margin_bottom = 8

	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(hover.r, hover.g, hover.b, 0.98)
	h.border_color = GOLD

	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color(base.r * 0.8, base.g * 0.8, base.b * 0.8, 1.0)

	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(0.2, 0.25, 0.3, 0.35)
	d.border_color = Color(0.6, 0.7, 0.8, 0.2)

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_stylebox_override("focus", h)
	btn.add_theme_color_override("font_color", SNOW)
	btn.add_theme_color_override("font_hover_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.75, 0.85, 0.55))


static func apply_input(le: LineEdit) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(PINE_DEEP.r, PINE_DEEP.g, PINE_DEEP.b, 0.7)
	_round(n, 12)
	_border(n, 2, Color(GOLD.r, GOLD.g, GOLD.b, 0.4))
	n.content_margin_left = 14
	n.content_margin_right = 14
	n.content_margin_top = 6
	n.content_margin_bottom = 6

	var f := n.duplicate() as StyleBoxFlat
	f.bg_color = Color(PINE.r, PINE.g, PINE.b, 0.8)
	f.border_color = GOLD

	le.add_theme_stylebox_override("normal", n)
	le.add_theme_stylebox_override("focus", f)
	le.add_theme_color_override("font_color", SNOW)
	le.add_theme_color_override("font_placeholder_color", Color(0.8, 0.9, 0.85, 0.6))
	le.add_theme_font_size_override("font_size", 15)


static func stripe(c: Color, h: int = 8) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, h)
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
