class_name UiFonts
extends RefCounted

## Sistema centralizado de tipografía PC para HUD, cabeceras y menús.
## Usa `SystemFont` con familias condensadas/tácticas de PC + `FontVariation` para tracking
## y pesos diferenciados, evitando la fuente genérica por defecto de Godot.

const DISPLAY_FAMILIES: Array[String] = [
	"Bahnschrift",
	"Barlow Condensed",
	"Rajdhani",
	"DIN Condensed",
	"Oswald",
	"Roboto Condensed",
	"Liberation Sans Narrow",
	"Arial Narrow",
	"DejaVu Sans Condensed",
	"Segoe UI",
	"Inter",
	"Noto Sans",
	"DejaVu Sans",
]

const BODY_FAMILIES: Array[String] = [
	"Bahnschrift",
	"Segoe UI",
	"Inter",
	"Roboto",
	"Noto Sans",
	"Liberation Sans",
	"DejaVu Sans",
]

static var _display_font: Font
static var _header_font: Font
static var _body_font: Font
static var _numeric_font: Font


static func get_display_font() -> Font:
	if _display_font != null:
		return _display_font
	var sys := _make_system_font(DISPLAY_FAMILIES, 700, 82)
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 2
	fv.spacing_space = 2
	_display_font = fv
	return _display_font


static func get_header_font() -> Font:
	if _header_font != null:
		return _header_font
	var sys := _make_system_font(DISPLAY_FAMILIES, 600, 88)
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 1
	fv.spacing_space = 1
	_header_font = fv
	return _header_font


static func get_body_font() -> Font:
	if _body_font != null:
		return _body_font
	var sys := _make_system_font(BODY_FAMILIES, 450, 96)
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 0
	_body_font = fv
	return _body_font


static func get_numeric_font() -> Font:
	if _numeric_font != null:
		return _numeric_font
	var sys := _make_system_font(DISPLAY_FAMILIES, 700, 90)
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 1
	_numeric_font = fv
	return _numeric_font


static func apply_display(ctrl: Control, size_px: int = -1) -> void:
	if ctrl == null:
		return
	ctrl.add_theme_font_override("font", get_display_font())
	if size_px > 0:
		ctrl.add_theme_font_size_override("font_size", size_px)


static func apply_header(ctrl: Control, size_px: int = -1) -> void:
	if ctrl == null:
		return
	ctrl.add_theme_font_override("font", get_header_font())
	if size_px > 0:
		ctrl.add_theme_font_size_override("font_size", size_px)


static func apply_numeric(ctrl: Control, size_px: int = -1) -> void:
	if ctrl == null:
		return
	ctrl.add_theme_font_override("font", get_numeric_font())
	if size_px > 0:
		ctrl.add_theme_font_size_override("font_size", size_px)


static func _make_system_font(families: Array[String], weight: int, stretch: int) -> SystemFont:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(families)
	sf.font_weight = weight
	sf.font_stretch = stretch
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sf.hinting = TextServer.HINTING_LIGHT
	return sf
