class_name DarkThemeFactory
extends RefCounted

## Fábrica de tema UI oscuro y realista con soporte de texturas y placas tácticas.

const TEX_CREATOR_BG: String = "res://assets/textures/ui/creator_menu_bg.jpg"
const TEX_COMMUNITY_BG: String = "res://assets/textures/ui/community_panel_bg.jpg"
const TEX_SKILL_TREE_BG: String = "res://assets/textures/ui/skill_tree_bg.jpg"
const TEX_HUD_PLATE_BG: String = "res://assets/textures/ui/hud_plate_bg.jpg"
const TEX_SURVIVAL_CREST: String = "res://assets/textures/ui/survival_crest.jpg"
const TEX_ASPHALT_GROUND: String = "res://assets/textures/env/asphalt_ground_tile.jpg"

static var _cached_theme: Theme
static var _tex_cache: Dictionary = {} # String -> Texture2D


static func load_texture(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D

	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[res_path] = tex
	return tex


static func create_backdrop_rect(
	res_path: String,
	tint: Color = Color(0.85, 0.85, 0.85, 1.0),
	stretch: TextureRect.StretchMode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load_texture(res_path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = stretch
	tr.modulate = tint
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func get_survival_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.055, 0.062, 0.072, 0.86)
	panel_sb.border_color = Color(0.32, 0.29, 0.24, 0.95)
	panel_sb.set_border_width_all(1)
	panel_sb.set_corner_radius_all(3)
	panel_sb.content_margin_left = 10
	panel_sb.content_margin_top = 8
	panel_sb.content_margin_right = 10
	panel_sb.content_margin_bottom = 8
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.11, 0.125, 0.145, 0.94)
	btn_normal.border_color = Color(0.34, 0.32, 0.28, 0.95)
	btn_normal.set_border_width_all(1)
	btn_normal.set_corner_radius_all(2)
	btn_normal.content_margin_left = 10
	btn_normal.content_margin_top = 6
	btn_normal.content_margin_right = 10
	btn_normal.content_margin_bottom = 6
	t.set_stylebox("normal", "Button", btn_normal)

	var btn_hover := btn_normal.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.18, 0.20, 0.22, 0.98)
	btn_hover.border_color = Color(0.78, 0.60, 0.30, 0.98)
	t.set_stylebox("hover", "Button", btn_hover)

	var btn_pressed := btn_normal.duplicate() as StyleBoxFlat
	btn_pressed.bg_color = Color(0.24, 0.20, 0.14, 1.0)
	btn_pressed.border_color = Color(0.92, 0.72, 0.34, 1.0)
	t.set_stylebox("pressed", "Button", btn_pressed)

	var btn_disabled := btn_normal.duplicate() as StyleBoxFlat
	btn_disabled.bg_color = Color(0.075, 0.08, 0.09, 0.62)
	btn_disabled.border_color = Color(0.18, 0.19, 0.20, 0.60)
	t.set_stylebox("disabled", "Button", btn_disabled)

	t.set_color("font_color", "Button", Color(0.90, 0.89, 0.85, 1.0))
	t.set_color("font_hover_color", "Button", Color(0.99, 0.94, 0.80, 1.0))
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.44, 0.45, 0.78))
	t.set_color("font_color", "Label", Color(0.88, 0.88, 0.85, 1.0))

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.035, 0.04, 0.048, 0.96)
	pb_bg.border_color = Color(0.26, 0.25, 0.22, 0.92)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(2)
	t.set_stylebox("background", "ProgressBar", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.56, 0.68, 0.42, 0.96)
	pb_fill.set_corner_radius_all(2)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var list_sb := StyleBoxFlat.new()
	list_sb.bg_color = Color(0.045, 0.052, 0.062, 0.92)
	list_sb.border_color = Color(0.28, 0.27, 0.24, 0.92)
	list_sb.set_border_width_all(1)
	list_sb.set_corner_radius_all(2)
	t.set_stylebox("panel", "ItemList", list_sb)
	t.set_color("font_color", "ItemList", Color(0.84, 0.85, 0.82, 1.0))
	t.set_color("font_selected_color", "ItemList", Color(0.98, 0.88, 0.58, 1.0))

	var le_sb := StyleBoxFlat.new()
	le_sb.bg_color = Color(0.045, 0.052, 0.062, 0.96)
	le_sb.border_color = Color(0.36, 0.33, 0.28, 0.95)
	le_sb.set_border_width_all(1)
	le_sb.set_corner_radius_all(2)
	le_sb.content_margin_left = 8
	le_sb.content_margin_right = 8
	t.set_stylebox("normal", "LineEdit", le_sb)
	t.set_color("font_color", "LineEdit", Color(0.94, 0.93, 0.88, 1.0))

	_cached_theme = t
	return t


static func make_dark_glass_style(bg_alpha: float = 0.78, border_col: Color = Color(0.36, 0.32, 0.25, 0.92), margins: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.046, 0.054, bg_alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = margins
	sb.content_margin_top = maxi(8, margins - 2)
	sb.content_margin_right = margins
	sb.content_margin_bottom = maxi(8, margins - 2)
	return sb


static func make_textured_style(
	res_path: String,
	tint: Color = Color(0.55, 0.55, 0.55, 0.96),
	margins: int = 12,
	fallback_border: Color = Color(0.36, 0.32, 0.25, 0.92)
) -> StyleBox:
	var tex: Texture2D = load_texture(res_path)
	if tex == null:
		return make_dark_glass_style(0.92, fallback_border, margins)
	var sbt := StyleBoxTexture.new()
	sbt.texture = tex
	sbt.modulate_color = tint
	sbt.content_margin_left = margins
	sbt.content_margin_top = margins
	sbt.content_margin_right = margins
	sbt.content_margin_bottom = margins
	return sbt


static func style_accent_button(
	btn: Button,
	base_bg: Color = Color(0.24, 0.18, 0.09, 0.96),
	border_col: Color = Color(0.84, 0.65, 0.28, 0.98)
) -> void:
	if btn == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = base_bg
	normal.border_color = border_col
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 12
	normal.content_margin_top = 7
	normal.content_margin_right = 12
	normal.content_margin_bottom = 7

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(minf(1.0, base_bg.r + 0.08), minf(1.0, base_bg.g + 0.07), minf(1.0, base_bg.b + 0.05), 1.0)
	hover.border_color = Color(minf(1.0, border_col.r + 0.12), minf(1.0, border_col.g + 0.12), minf(1.0, border_col.b + 0.10), 1.0)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(maxf(0.02, base_bg.r - 0.04), maxf(0.02, base_bg.g - 0.04), maxf(0.02, base_bg.b - 0.02), 1.0)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.075, 0.08, 0.09, 0.62)
	disabled.border_color = Color(0.20, 0.21, 0.22, 0.60)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88, 1.0))


static func style_progress_bar(bar: ProgressBar, fill_color: Color, bg_color: Color = Color(0.035, 0.04, 0.048, 0.96)) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.border_color = Color(0.28, 0.26, 0.23, 0.92)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
