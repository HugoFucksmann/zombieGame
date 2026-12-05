class_name CombatHudFactory
extends RefCounted

## Fábrica compartida de widgets minimalistas del HUD de combate:
## evita duplicar la configuración de iconos vectoriales y etiquetas con contorno.


static func make_icon_rect(
	min_size: Vector2,
	tex: Texture2D = null,
	tint: Color = Color.WHITE,
	center_vertical: bool = true
) -> TextureRect:
	var icon := TextureRect.new()
	if tex != null:
		icon.texture = tex
	icon.custom_minimum_size = min_size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if center_vertical:
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = tint
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


static func make_outlined_label(
	text_val: String,
	font_sz: int,
	col: Color,
	outline_sz: int,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	DarkThemeFactory.apply_text_outline(lbl, outline_sz)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl
