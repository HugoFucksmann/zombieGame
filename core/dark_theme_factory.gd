class_name DarkThemeFactory
extends RefCounted

## Fábrica de tema UI oscuro y realista con 9-slice profesional, retratos e iconografía.

# Fondos atmosféricos y texturas heredadas (también usadas en materiales 3D de prueba)
const TEX_CREATOR_BG: String = "res://assets/textures/ui/creator_menu_bg.jpg"
const TEX_COMMUNITY_BG: String = "res://assets/textures/ui/community_panel_bg.jpg"
const TEX_SKILL_TREE_BG: String = "res://assets/textures/ui/skill_tree_bg.jpg"
const TEX_HUD_PLATE_BG: String = "res://assets/textures/ui/hud_plate_bg.jpg"
const TEX_SURVIVAL_CREST: String = "res://assets/textures/ui/survival_crest.jpg"
const TEX_ASPHALT_GROUND: String = "res://assets/textures/env/asphalt_ground_tile.jpg"

# Sistema UI 2D profesional (9-slice PNGs + alfa limpio)
const TEX_UI_FRAME_MAIN: String = "res://assets/textures/ui/ui_frame_main.png"
const TEX_UI_PANEL_SUB: String = "res://assets/textures/ui/ui_panel_sub.png"
const TEX_UI_BTN_TACTICAL: String = "res://assets/textures/ui/ui_btn_tactical.png"
const TEX_UI_BTN_ACCENT: String = "res://assets/textures/ui/ui_btn_accent.png"
const TEX_UI_SLOT_FRAME: String = "res://assets/textures/ui/ui_slot_frame.png"
const TEX_UI_BAR_FRAME: String = "res://assets/textures/ui/ui_bar_frame.png"
const TEX_UI_CREST_SANCTUARY: String = "res://assets/textures/ui/ui_crest_sanctuary.png"

const TEX_HUD_PORTRAIT_RING: String = "res://assets/textures/ui/ui_hud_portrait_ring.png"
const TEX_HUD_HP_RING: String = "res://assets/textures/ui/ui_hud_hp_ring.png"

const TEX_NODE_NORMAL: String = "res://assets/textures/ui/nodes/node_normal.png"
const TEX_NODE_NOTABLE: String = "res://assets/textures/ui/nodes/node_notable.png"
const TEX_NODE_KEYSTONE: String = "res://assets/textures/ui/nodes/node_keystone.png"

const DIR_PORTRAITS: String = "res://assets/textures/ui/portraits/"
const DIR_ICONS: String = "res://assets/textures/ui/icons/"
const DIR_ITEM_ICONS: String = "res://assets/textures/ui/icons/items/"
const DIR_WEAPON_ICONS: String = "res://assets/textures/ui/icons/weapons/"

static var _cached_theme: Theme
static var _tex_cache: Dictionary = {} # String -> Texture2D


static func load_texture(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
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


static func get_portrait_texture(class_id: StringName) -> Texture2D:
	var cid: String = str(class_id).strip_edges().to_lower()
	if cid.is_empty():
		cid = "soldier"
	var tex: Texture2D = load_texture("%s%s.png" % [DIR_PORTRAITS, cid])
	if tex == null:
		tex = load_texture("%ssoldier.png" % DIR_PORTRAITS)
	return tex


static func get_weapon_icon(weapon_id: StringName) -> Texture2D:
	var wid: String = str(weapon_id).strip_edges().to_lower()
	if wid.is_empty():
		return null
	return load_texture("%s%s.png" % [DIR_WEAPON_ICONS, wid])


static func get_item_icon(icon_id: StringName) -> Texture2D:
	var iid: String = str(icon_id).strip_edges().to_lower()
	if iid.is_empty():
		return null
	var item_tex: Texture2D = load_texture("%s%s.png" % [DIR_ITEM_ICONS, iid])
	if item_tex != null:
		return item_tex
	return load_texture("%s%s.png" % [DIR_ICONS, iid])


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


static func make_nine_slice_style(
	res_path: String,
	patch_margin: int,
	content_margin: int = 12,
	tint: Color = Color.WHITE,
	fallback_border: Color = Color(0.36, 0.32, 0.25, 0.92)
) -> StyleBox:
	var tex: Texture2D = load_texture(res_path)
	if tex == null:
		return make_dark_glass_style(0.90, fallback_border, content_margin)
	var sbt := StyleBoxTexture.new()
	sbt.texture = tex
	sbt.modulate_color = tint
	sbt.texture_margin_left = float(patch_margin)
	sbt.texture_margin_top = float(patch_margin)
	sbt.texture_margin_right = float(patch_margin)
	sbt.texture_margin_bottom = float(patch_margin)
	sbt.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sbt.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sbt.content_margin_left = float(content_margin)
	sbt.content_margin_top = float(maxi(6, content_margin - 2))
	sbt.content_margin_right = float(content_margin)
	sbt.content_margin_bottom = float(maxi(6, content_margin - 2))
	return sbt


static func make_main_frame_style(content_margin: int = 20, tint: Color = Color(0.96, 0.96, 0.98, 0.98)) -> StyleBox:
	return make_nine_slice_style(TEX_UI_FRAME_MAIN, 32, content_margin, tint, Color(0.58, 0.46, 0.27, 0.96))


static func make_sub_panel_style(content_margin: int = 12, tint: Color = Color(0.92, 0.93, 0.95, 0.96)) -> StyleBox:
	return make_nine_slice_style(TEX_UI_PANEL_SUB, 18, content_margin, tint, Color(0.34, 0.34, 0.32, 0.92))


static func make_slot_style(content_margin: int = 6, tint: Color = Color.WHITE) -> StyleBox:
	return make_nine_slice_style(TEX_UI_SLOT_FRAME, 18, content_margin, tint, Color(0.38, 0.34, 0.26, 0.92))


static func make_button_style(is_accent: bool, state: String) -> StyleBox:
	var path: String = TEX_UI_BTN_ACCENT if is_accent else TEX_UI_BTN_TACTICAL
	var tint := Color(0.92, 0.92, 0.94, 0.96)
	match state:
		"hover":
			tint = Color(1.12, 1.08, 1.02, 1.0) if is_accent else Color(1.18, 1.14, 1.06, 1.0)
		"pressed":
			tint = Color(0.82, 0.78, 0.72, 1.0)
		"disabled":
			tint = Color(0.45, 0.45, 0.48, 0.58)
	var tex: Texture2D = load_texture(path)
	if tex == null:
		var fb := StyleBoxFlat.new()
		fb.bg_color = Color(0.24, 0.18, 0.09, 0.96) if is_accent else Color(0.11, 0.125, 0.145, 0.94)
		fb.border_color = Color(0.84, 0.65, 0.28, 0.98) if is_accent else Color(0.34, 0.32, 0.28, 0.95)
		fb.set_border_width_all(1)
		fb.set_corner_radius_all(3)
		fb.content_margin_left = 12
		fb.content_margin_top = 7
		fb.content_margin_right = 12
		fb.content_margin_bottom = 7
		return fb

	var sbt := StyleBoxTexture.new()
	sbt.texture = tex
	sbt.modulate_color = tint
	sbt.texture_margin_left = 14.0
	sbt.texture_margin_top = 12.0
	sbt.texture_margin_right = 14.0
	sbt.texture_margin_bottom = 12.0
	sbt.content_margin_left = 14.0
	sbt.content_margin_top = 7.0
	sbt.content_margin_right = 14.0
	sbt.content_margin_bottom = 7.0
	return sbt


static func get_survival_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()

	t.set_stylebox("panel", "PanelContainer", make_sub_panel_style(10))

	t.set_stylebox("normal", "Button", make_button_style(false, "normal"))
	t.set_stylebox("hover", "Button", make_button_style(false, "hover"))
	t.set_stylebox("pressed", "Button", make_button_style(false, "pressed"))
	t.set_stylebox("disabled", "Button", make_button_style(false, "disabled"))

	t.set_color("font_color", "Button", Color(0.90, 0.89, 0.85, 1.0))
	t.set_color("font_hover_color", "Button", Color(0.99, 0.94, 0.80, 1.0))
	t.set_color("font_pressed_color", "Button", Color(0.95, 0.86, 0.65, 1.0))
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.44, 0.45, 0.72))
	t.set_color("font_color", "Label", Color(0.88, 0.88, 0.85, 1.0))

	var pb_bg: StyleBox = _make_bar_bg_style()
	t.set_stylebox("background", "ProgressBar", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.56, 0.68, 0.42, 0.96)
	pb_fill.set_corner_radius_all(2)
	pb_fill.content_margin_left = 2
	pb_fill.content_margin_top = 2
	pb_fill.content_margin_right = 2
	pb_fill.content_margin_bottom = 2
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var list_sb: StyleBox = make_sub_panel_style(6, Color(0.78, 0.80, 0.84, 0.96))
	t.set_stylebox("panel", "ItemList", list_sb)
	t.set_color("font_color", "ItemList", Color(0.84, 0.85, 0.82, 1.0))
	t.set_color("font_selected_color", "ItemList", Color(0.98, 0.88, 0.58, 1.0))

	var le_sb: StyleBox = make_sub_panel_style(8, Color(0.75, 0.76, 0.80, 0.98))
	t.set_stylebox("normal", "LineEdit", le_sb)
	t.set_stylebox("focus", "LineEdit", make_sub_panel_style(8, Color(1.0, 0.96, 0.88, 1.0)))
	t.set_color("font_color", "LineEdit", Color(0.94, 0.93, 0.88, 1.0))

	_cached_theme = t
	return t


static func _make_bar_bg_style() -> StyleBox:
	var tex: Texture2D = load_texture(TEX_UI_BAR_FRAME)
	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.texture_margin_left = 10.0
		sbt.texture_margin_top = 4.0
		sbt.texture_margin_right = 10.0
		sbt.texture_margin_bottom = 4.0
		sbt.content_margin_left = 3.0
		sbt.content_margin_top = 3.0
		sbt.content_margin_right = 3.0
		sbt.content_margin_bottom = 3.0
		return sbt
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.035, 0.04, 0.048, 0.96)
	pb_bg.border_color = Color(0.26, 0.25, 0.22, 0.92)
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(2)
	return pb_bg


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


static func style_tactical_button(btn: Button, is_accent: bool = false) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", make_button_style(is_accent, "normal"))
	btn.add_theme_stylebox_override("hover", make_button_style(is_accent, "hover"))
	btn.add_theme_stylebox_override("pressed", make_button_style(is_accent, "pressed"))
	btn.add_theme_stylebox_override("disabled", make_button_style(is_accent, "disabled"))
	if is_accent:
		btn.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.88, 1.0))
	else:
		btn.add_theme_color_override("font_color", Color(0.86, 0.87, 0.84, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.98, 0.93, 0.78, 1.0))


static func style_accent_button(
	btn: Button,
	base_bg: Color = Color(0.24, 0.18, 0.09, 0.96),
	border_col: Color = Color(0.84, 0.65, 0.28, 0.98)
) -> void:
	if btn == null:
		return
	var tex: Texture2D = load_texture(TEX_UI_BTN_ACCENT)
	if tex != null and base_bg.r >= base_bg.g and base_bg.r >= base_bg.b:
		style_tactical_button(btn, true)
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


static func style_progress_bar(bar: ProgressBar, fill_color: Color, _bg_color: Color = Color(0.035, 0.04, 0.048, 0.96)) -> void:
	if bar == null:
		return
	var bg: StyleBox = _make_bar_bg_style()
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


static func apply_text_outline(lbl: Label, outline_size: int) -> void:
	## Contorno oscuro para legibilidad de texto superpuesto al mundo 3D (HUD).
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.92))
	lbl.add_theme_constant_override("outline_size", outline_size)
