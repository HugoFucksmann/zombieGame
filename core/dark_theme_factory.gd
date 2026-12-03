class_name DarkThemeFactory
extends RefCounted

## Fábrica de tema UI oscuro nativo (StyleBoxFlat + texturas procedurales Godot)
## y cargador cacheado de retratos, íconos, miniaturas y texturas de entorno 3D.

# Texturas 3D de entorno / arena (sin imágenes 2D de UI)
const TEX_ASPHALT_GROUND: String = "res://assets/textures/env/asphalt_ground_tile.jpg"
const TEX_ENV_RUST_METAL: String = "res://assets/textures/env/hud_plate_bg.jpg"
const TEX_ENV_CRATE_WOOD: String = "res://assets/textures/env/community_panel_bg.jpg"

const TEX_UI_INVENTORY_BACKDROP: String = "res://assets/textures/ui/inventory_backdrop.jpg"

const DIR_PORTRAITS: String = "res://assets/textures/ui/portraits/"
const DIR_ICONS: String = "res://assets/textures/ui/icons/"
const DIR_ITEM_ICONS: String = "res://assets/textures/ui/icons/items/"
const DIR_WEAPON_ICONS: String = "res://assets/textures/ui/icons/weapons/"

static var _cached_theme: Theme
static var _tex_cache: Dictionary = {} # String -> Texture2D
static var _backdrop_cache: Dictionary = {} # String -> GradientTexture2D
static var _grain_tex: NoiseTexture2D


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


static func get_screen_backdrop_texture(
	center_col: Color = UiPalette.BG_SPOTLIGHT,
	edge_col: Color = UiPalette.BG_OBSIDIAN
) -> GradientTexture2D:
	var key: String = "%s|%s" % [center_col.to_html(true), edge_col.to_html(true)]
	if _backdrop_cache.has(key):
		return _backdrop_cache[key] as GradientTexture2D

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var mid_col: Color = center_col.lerp(edge_col, 0.55)
	grad.colors = PackedColorArray([center_col, mid_col, edge_col])

	var tex := GradientTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.14)
	tex.fill_to = Vector2(0.5, 0.96)
	tex.gradient = grad
	_backdrop_cache[key] = tex
	return tex


static func get_grain_overlay_texture() -> NoiseTexture2D:
	if _grain_tex != null:
		return _grain_tex
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.seed = 42
	noise.frequency = 0.42
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.045),
		Color(0.5, 0.5, 0.5, 0.0),
		Color(1.0, 1.0, 1.0, 0.032),
	])

	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	_grain_tex = tex
	return tex


static func make_screen_backdrop_style(
	center_col: Color = UiPalette.BG_SPOTLIGHT,
	edge_col: Color = UiPalette.BG_OBSIDIAN
) -> StyleBoxTexture:
	var sbt := StyleBoxTexture.new()
	sbt.texture = get_screen_backdrop_texture(center_col, edge_col)
	return sbt


static func make_inventory_backdrop_style() -> StyleBoxTexture:
	var tex: Texture2D = load_texture(TEX_UI_INVENTORY_BACKDROP)
	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.modulate_color = Color(0.96, 0.97, 0.99, 1.0)
		return sbt
	return make_screen_backdrop_style()


static func create_grain_overlay() -> TextureRect:
	var grain := TextureRect.new()
	grain.texture = get_grain_overlay_texture()
	grain.stretch_mode = TextureRect.STRETCH_TILE
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return grain


static func make_flat_style(
	bg_color: Color,
	border_color: Color,
	content_margin: int = 12,
	corner_radius: int = UiPalette.CORNER_RADIUS_PANEL,
	border_width: int = UiPalette.BORDER_THICKNESS,
	shadow_size: int = 0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(corner_radius)
	sb.content_margin_left = float(content_margin)
	sb.content_margin_top = float(maxi(4, content_margin - 2)) if content_margin > 4 else float(content_margin)
	sb.content_margin_right = float(content_margin)
	sb.content_margin_bottom = float(maxi(4, content_margin - 2)) if content_margin > 4 else float(content_margin)
	if shadow_size > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
		sb.shadow_size = shadow_size
		sb.shadow_offset = Vector2(0.0, 3.0)
	return sb


static func make_main_frame_style(content_margin: int = 20) -> StyleBoxFlat:
	return make_flat_style(
		UiPalette.PANEL_MAIN_BG,
		UiPalette.BORDER_MAIN,
		content_margin,
		UiPalette.CORNER_RADIUS_PANEL,
		UiPalette.BORDER_THICKNESS,
		16
	)


static func make_sub_panel_style(
	content_margin: int = 12,
	bg_color: Color = UiPalette.PANEL_SUB_BG,
	border_color: Color = UiPalette.BORDER_SUB
) -> StyleBoxFlat:
	return make_flat_style(
		bg_color,
		border_color,
		content_margin,
		UiPalette.CORNER_RADIUS_PANEL,
		UiPalette.BORDER_THICKNESS
	)


static func make_recessed_panel_style(content_margin: int = 10) -> StyleBoxFlat:
	return make_sub_panel_style(content_margin, UiPalette.PANEL_RECESSED_BG, UiPalette.BORDER_RECESSED)


static func make_alert_panel_style(content_margin: int = 10, danger: bool = true) -> StyleBoxFlat:
	var bg: Color = UiPalette.ALERT_DANGER_BG if danger else UiPalette.ALERT_WARN_BG
	var brd: Color = UiPalette.STATUS_DANGER if danger else UiPalette.STATUS_WARN
	return make_sub_panel_style(content_margin, bg, Color(brd.r, brd.g, brd.b, 0.72))


static func make_slot_style(content_margin: int = 6, active: bool = false) -> StyleBoxFlat:
	var bg: Color = UiPalette.SLOT_SELECTED_BG if active else UiPalette.SLOT_BG
	var brd: Color = UiPalette.BORDER_SELECTED if active else UiPalette.BORDER_SLOT
	return make_flat_style(bg, brd, content_margin, UiPalette.CORNER_RADIUS_SLOT, UiPalette.BORDER_THICKNESS)


static func make_dark_glass_style(
	bg_alpha: float = 0.82,
	border_col: Color = UiPalette.BORDER_SUB,
	margins: int = 12
) -> StyleBoxFlat:
	var bg := Color(UiPalette.PANEL_DARK_GLASS.r, UiPalette.PANEL_DARK_GLASS.g, UiPalette.PANEL_DARK_GLASS.b, bg_alpha)
	return make_flat_style(bg, border_col, margins, UiPalette.CORNER_RADIUS_PANEL, UiPalette.BORDER_THICKNESS)


static func make_button_style(is_accent: bool, state: String) -> StyleBoxFlat:
	var bg: Color = UiPalette.BTN_ACCENT_BG if is_accent else UiPalette.BTN_NORMAL_BG
	var brd: Color = UiPalette.BTN_ACCENT_BORDER if is_accent else UiPalette.BTN_NORMAL_BORDER
	match state:
		"hover":
			bg = UiPalette.BTN_ACCENT_HOVER_BG if is_accent else UiPalette.BTN_HOVER_BG
			brd = UiPalette.BTN_ACCENT_HOVER_BORDER if is_accent else UiPalette.BTN_HOVER_BORDER
		"pressed":
			bg = UiPalette.BTN_ACCENT_PRESSED_BG if is_accent else UiPalette.BTN_PRESSED_BG
			brd = UiPalette.BTN_ACCENT_HOVER_BORDER if is_accent else UiPalette.BTN_PRESSED_BORDER
		"disabled":
			bg = UiPalette.BTN_DISABLED_BG
			brd = UiPalette.BTN_DISABLED_BORDER

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = brd
	sb.set_border_width_all(UiPalette.BORDER_THICKNESS)
	if is_accent and state != "disabled":
		sb.border_width_top = 2
	sb.set_corner_radius_all(UiPalette.CORNER_RADIUS_BTN)
	sb.content_margin_left = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 6.0
	if state == "hover":
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


static func make_tab_style(is_active: bool, state: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if is_active:
		sb.bg_color = UiPalette.TAB_ACTIVE_BG
		sb.border_color = UiPalette.TAB_ACTIVE_TOP
		sb.border_width_top = 2
		sb.border_width_left = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	else:
		sb.bg_color = UiPalette.TAB_HOVER_BG if state == "hover" else UiPalette.TAB_INACTIVE_BG
		sb.border_color = UiPalette.BTN_HOVER_BORDER if state == "hover" else UiPalette.TAB_INACTIVE_BORDER
		sb.border_width_top = 0
		sb.border_width_left = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 1
	sb.set_corner_radius_all(UiPalette.CORNER_RADIUS_SLOT)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 6.0
	return sb


static func get_survival_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()

	t.set_stylebox("panel", "PanelContainer", make_sub_panel_style(10))

	t.set_stylebox("normal", "Button", make_button_style(false, "normal"))
	t.set_stylebox("hover", "Button", make_button_style(false, "hover"))
	t.set_stylebox("pressed", "Button", make_button_style(false, "pressed"))
	t.set_stylebox("disabled", "Button", make_button_style(false, "disabled"))
	t.set_stylebox("focus", "Button", make_button_style(false, "hover"))

	t.set_color("font_color", "Button", UiPalette.TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", UiPalette.TEXT_TITLE)
	t.set_color("font_pressed_color", "Button", UiPalette.TEXT_TITLE)
	t.set_color("font_disabled_color", "Button", UiPalette.TEXT_DISABLED)
	t.set_color("font_color", "Label", UiPalette.TEXT_PRIMARY)

	t.set_stylebox("background", "ProgressBar", _make_bar_bg_style(UiPalette.PANEL_RECESSED_BG))
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = UiPalette.STATUS_OK
	pb_fill.set_corner_radius_all(1)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var list_panel: StyleBoxFlat = make_recessed_panel_style(6)
	var list_sel := make_flat_style(UiPalette.PANEL_SELECTED_BG, UiPalette.BORDER_FOCUS, 6, 1, 1)
	var list_hov := make_flat_style(UiPalette.SLOT_HOVER_BG, UiPalette.BORDER_SUB, 6, 1, 1)
	t.set_stylebox("panel", "ItemList", list_panel)
	t.set_stylebox("selected", "ItemList", list_sel)
	t.set_stylebox("selected_focus", "ItemList", list_sel)
	t.set_stylebox("hovered", "ItemList", list_hov)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", UiPalette.TEXT_PRIMARY)
	t.set_color("font_hovered_color", "ItemList", UiPalette.TEXT_TITLE)
	t.set_color("font_selected_color", "ItemList", UiPalette.TEXT_TITLE)

	t.set_stylebox("normal", "LineEdit", make_flat_style(UiPalette.PANEL_RECESSED_BG, UiPalette.BORDER_SUB, 8, 2, 1))
	t.set_stylebox("focus", "LineEdit", make_flat_style(UiPalette.SLOT_BG, UiPalette.BORDER_FOCUS, 8, 2, 1))
	t.set_stylebox("read_only", "LineEdit", make_recessed_panel_style(8))
	t.set_color("font_color", "LineEdit", UiPalette.TEXT_TITLE)
	t.set_color("caret_color", "LineEdit", UiPalette.TEXT_TITLE)
	t.set_color("selection_color", "LineEdit", Color(0.32, 0.38, 0.46, 0.72))

	var h_sep := StyleBoxLine.new()
	h_sep.color = UiPalette.BORDER_SUB
	h_sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", h_sep)

	var v_sep := StyleBoxLine.new()
	v_sep.color = UiPalette.BORDER_SUB
	v_sep.thickness = 1
	v_sep.vertical = true
	t.set_stylebox("separator", "VSeparator", v_sep)

	var scroll_bg := make_flat_style(Color(0.055, 0.060, 0.068, 0.85), Color.TRANSPARENT, 2, 1, 0)
	var scroll_grabber := make_flat_style(Color(0.24, 0.26, 0.30, 0.90), Color.TRANSPARENT, 2, 1, 0)
	var scroll_grabber_hi := make_flat_style(Color(0.38, 0.42, 0.48, 0.95), Color.TRANSPARENT, 2, 1, 0)
	for sb_type: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, scroll_bg)
		t.set_stylebox("grabber", sb_type, scroll_grabber)
		t.set_stylebox("grabber_highlight", sb_type, scroll_grabber_hi)
		t.set_stylebox("grabber_pressed", sb_type, scroll_grabber_hi)

	_cached_theme = t
	return t


static func _make_bar_bg_style(bg_color: Color = UiPalette.PANEL_RECESSED_BG) -> StyleBoxFlat:
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = bg_color
	pb_bg.border_color = UiPalette.BORDER_SUB
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(1)
	pb_bg.content_margin_left = 1.0
	pb_bg.content_margin_top = 1.0
	pb_bg.content_margin_right = 1.0
	pb_bg.content_margin_bottom = 1.0
	return pb_bg


static func style_tactical_button(btn: Button, is_accent: bool = false) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", make_button_style(is_accent, "normal"))
	btn.add_theme_stylebox_override("hover", make_button_style(is_accent, "hover"))
	btn.add_theme_stylebox_override("pressed", make_button_style(is_accent, "pressed"))
	btn.add_theme_stylebox_override("disabled", make_button_style(is_accent, "disabled"))
	btn.add_theme_stylebox_override("focus", make_button_style(is_accent, "hover"))
	if is_accent:
		btn.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
		btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
	else:
		btn.add_theme_color_override("font_color", UiPalette.TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)


static func style_tab_button(btn: Button, is_active: bool) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", make_tab_style(is_active, "normal"))
	btn.add_theme_stylebox_override("hover", make_tab_style(is_active, "hover"))
	btn.add_theme_stylebox_override("pressed", make_tab_style(true, "pressed"))
	btn.add_theme_stylebox_override("focus", make_tab_style(is_active, "hover"))
	btn.add_theme_color_override("font_color", UiPalette.TEXT_TAB_ACTIVE if is_active else UiPalette.TEXT_TAB_INACTIVE)
	btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
	btn.add_theme_color_override("icon_normal_color", UiPalette.TEXT_TAB_ACTIVE if is_active else UiPalette.TEXT_TAB_INACTIVE)
	btn.add_theme_color_override("icon_hover_color", UiPalette.TEXT_TITLE)


static func style_progress_bar(
	bar: ProgressBar,
	fill_color: Color,
	bg_color: Color = UiPalette.PANEL_RECESSED_BG
) -> void:
	if bar == null:
		return
	var bg: StyleBoxFlat = _make_bar_bg_style(bg_color)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(1)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


static func apply_text_outline(lbl: Label, outline_size: int) -> void:
	## Contorno oscuro para legibilidad de texto superpuesto al mundo 3D (HUD).
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.92))
	lbl.add_theme_constant_override("outline_size", outline_size)
