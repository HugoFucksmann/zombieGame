class_name DarkThemeFactory
extends RefCounted

## Fábrica de tema UI oscuro y realista (estilo supervivencia post-apocalíptica).

static var _cached_theme: Theme


static func get_survival_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.075, 0.085, 0.098, 0.90)
	panel_sb.border_color = Color(0.24, 0.27, 0.30, 0.95)
	panel_sb.set_border_width_all(1)
	panel_sb.set_corner_radius_all(4)
	panel_sb.content_margin_left = 10
	panel_sb.content_margin_top = 8
	panel_sb.content_margin_right = 10
	panel_sb.content_margin_bottom = 8
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.14, 0.16, 0.18, 0.95)
	btn_normal.border_color = Color(0.32, 0.35, 0.38, 0.95)
	btn_normal.set_border_width_all(1)
	btn_normal.set_corner_radius_all(3)
	btn_normal.content_margin_left = 10
	btn_normal.content_margin_top = 6
	btn_normal.content_margin_right = 10
	btn_normal.content_margin_bottom = 6
	t.set_stylebox("normal", "Button", btn_normal)

	var btn_hover := btn_normal.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.21, 0.24, 0.27, 0.98)
	btn_hover.border_color = Color(0.72, 0.56, 0.30, 0.98)
	t.set_stylebox("hover", "Button", btn_hover)

	var btn_pressed := btn_normal.duplicate() as StyleBoxFlat
	btn_pressed.bg_color = Color(0.26, 0.22, 0.16, 1.0)
	btn_pressed.border_color = Color(0.86, 0.66, 0.32, 1.0)
	t.set_stylebox("pressed", "Button", btn_pressed)

	var btn_disabled := btn_normal.duplicate() as StyleBoxFlat
	btn_disabled.bg_color = Color(0.09, 0.10, 0.11, 0.65)
	btn_disabled.border_color = Color(0.18, 0.19, 0.21, 0.65)
	t.set_stylebox("disabled", "Button", btn_disabled)

	t.set_color("font_color", "Button", Color(0.88, 0.88, 0.85, 1.0))
	t.set_color("font_hover_color", "Button", Color(0.98, 0.94, 0.82, 1.0))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.47, 0.48, 0.8))
	t.set_color("font_color", "Label", Color(0.86, 0.87, 0.85, 1.0))

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.05, 0.055, 0.065, 0.95)
	pb_bg.border_color = Color(0.22, 0.24, 0.27, 0.9)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(2)
	t.set_stylebox("background", "ProgressBar", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.56, 0.68, 0.42, 0.95)
	pb_fill.set_corner_radius_all(2)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var list_sb := StyleBoxFlat.new()
	list_sb.bg_color = Color(0.06, 0.068, 0.078, 0.95)
	list_sb.border_color = Color(0.24, 0.26, 0.30, 0.9)
	list_sb.set_border_width_all(1)
	list_sb.set_corner_radius_all(3)
	t.set_stylebox("panel", "ItemList", list_sb)
	t.set_color("font_color", "ItemList", Color(0.84, 0.85, 0.82, 1.0))
	t.set_color("font_selected_color", "ItemList", Color(0.98, 0.90, 0.68, 1.0))

	var le_sb := StyleBoxFlat.new()
	le_sb.bg_color = Color(0.06, 0.068, 0.078, 0.96)
	le_sb.border_color = Color(0.30, 0.34, 0.38, 0.95)
	le_sb.set_border_width_all(1)
	le_sb.set_corner_radius_all(3)
	le_sb.content_margin_left = 8
	le_sb.content_margin_right = 8
	t.set_stylebox("normal", "LineEdit", le_sb)
	t.set_color("font_color", "LineEdit", Color(0.92, 0.92, 0.88, 1.0))

	_cached_theme = t
	return t


static func style_progress_bar(bar: ProgressBar, fill_color: Color, bg_color: Color = Color(0.05, 0.055, 0.065, 0.95)) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.border_color = Color(0.22, 0.24, 0.27, 0.9)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
