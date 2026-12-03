class_name MainMenuPanel
extends PanelContainer

## Pantalla inicial del juego (`CONTINUAR`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal continue_requested()
signal new_game_requested()
signal options_requested()
signal quit_requested()


class _VignetteOverlay extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.014, 0.018, 0.024, 0.30), true)
		var bar_h: float = size.y * 0.11
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, bar_h)), Color(0.008, 0.010, 0.014, 0.42), true)
		draw_rect(Rect2(Vector2(0.0, size.y - bar_h), Vector2(size.x, bar_h)), Color(0.008, 0.010, 0.014, 0.48), true)


var _continue_btn: Button
var _new_game_btn: Button
var _save_status_badge: Label
var _save_summary_label: Label
var _save_error_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	add_theme_stylebox_override("panel", DarkThemeFactory.make_screen_backdrop_style())
	add_child(DarkThemeFactory.create_grain_overlay())

	var vignette := _VignetteOverlay.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 96)
	outer_margin.add_theme_constant_override("margin_top", 64)
	outer_margin.add_theme_constant_override("margin_right", 96)
	outer_margin.add_theme_constant_override("margin_bottom", 42)
	add_child(outer_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 20)
	outer_margin.add_child(root_v)

	# 1. Cabecera / Marca del juego
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.TEXT_TITLE
	accent_bar.custom_minimum_size = Vector2(3, 56)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(accent_bar)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 4)
	header.add_child(title_v)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY"
	title.add_theme_font_size_override("font_size", 36)
	title.modulate = UiPalette.TEXT_TITLE
	title_v.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SUPERVIVENCIA TÁCTICA  ·  COMUNIDAD  ·  MUNDO ABIERTO"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.modulate = UiPalette.TEXT_SECONDARY
	title_v.add_child(subtitle)

	var top_rule := ColorRect.new()
	top_rule.color = UiPalette.SECTION_LINE
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_rule)

	# 2. Cuerpo principal: columna de navegación a la izquierda + dossier de campaña a la derecha
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 48)
	root_v.add_child(body)

	var nav_col := VBoxContainer.new()
	nav_col.custom_minimum_size = Vector2(360, 0)
	nav_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_col.add_theme_constant_override("separation", 12)
	body.add_child(nav_col)

	nav_col.add_child(UiChrome.make_section_header("DESPLIEGUE", "PC", 12))

	_continue_btn = Button.new()
	_continue_btn.text = "CONTINUAR"
	_continue_btn.custom_minimum_size = Vector2(0, 48)
	_continue_btn.add_theme_font_size_override("font_size", 15)
	_continue_btn.visible = false
	DarkThemeFactory.style_tactical_button(_continue_btn, true)
	_continue_btn.pressed.connect(func() -> void: continue_requested.emit())
	nav_col.add_child(_continue_btn)

	_new_game_btn = Button.new()
	_new_game_btn.text = "NUEVA PARTIDA"
	_new_game_btn.custom_minimum_size = Vector2(0, 46)
	_new_game_btn.add_theme_font_size_override("font_size", 15)
	DarkThemeFactory.style_tactical_button(_new_game_btn, true)
	_new_game_btn.pressed.connect(func() -> void: new_game_requested.emit())
	nav_col.add_child(_new_game_btn)

	var options_btn := Button.new()
	options_btn.text = "OPCIONES"
	options_btn.custom_minimum_size = Vector2(0, 42)
	options_btn.add_theme_font_size_override("font_size", 14)
	DarkThemeFactory.style_tactical_button(options_btn, false)
	options_btn.pressed.connect(func() -> void: options_requested.emit())
	nav_col.add_child(options_btn)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	mid_rule.custom_minimum_size = Vector2(0, 1)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_col.add_child(mid_rule)

	var quit_btn := Button.new()
	quit_btn.text = "SALIR"
	quit_btn.custom_minimum_size = Vector2(0, 40)
	quit_btn.add_theme_font_size_override("font_size", 14)
	DarkThemeFactory.style_tactical_button(quit_btn, false)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	nav_col.add_child(quit_btn)

	# Panel derecho: resumen de campaña guardada / briefing
	var info_wrap := VBoxContainer.new()
	info_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_wrap.add_theme_constant_override("separation", 12)
	body.add_child(info_wrap)

	var dossier := PanelContainer.new()
	dossier.custom_minimum_size = Vector2(440, 220)
	dossier.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.66, UiPalette.BORDER_SUB, 22))
	info_wrap.add_child(dossier)

	var d_vbox := VBoxContainer.new()
	d_vbox.add_theme_constant_override("separation", 12)
	dossier.add_child(d_vbox)

	var hdr := UiChrome.make_section_header("REGISTRO DE EXPEDICIÓN", "SIN PARTIDA", 12)
	_save_status_badge = hdr.get_child(2) as Label
	d_vbox.add_child(hdr)

	_save_summary_label = Label.new()
	_save_summary_label.text = "Ninguna comunidad activa en disco.\nInicia una nueva partida para reclutar tu superviviente inicial y asegurar tu base."
	_save_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_summary_label.add_theme_font_size_override("font_size", 14)
	_save_summary_label.modulate = UiPalette.TEXT_PRIMARY
	d_vbox.add_child(_save_summary_label)

	_save_error_label = Label.new()
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_size_override("font_size", 13)
	_save_error_label.modulate = UiPalette.STATUS_DANGER
	_save_error_label.visible = false
	d_vbox.add_child(_save_error_label)

	dossier.add_child(UiChrome.CornerReticleFrame.new(12.0, UiPalette.BRACKET_ACCENT))

	# 3. Pie de pantalla
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 16)
	root_v.add_child(footer_row)

	var build_lbl := Label.new()
	build_lbl.text = "GODOT 4.7  ·  PC"
	build_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_lbl.add_theme_font_size_override("font_size", 11)
	build_lbl.modulate = UiPalette.TEXT_MUTED
	footer_row.add_child(build_lbl)

	footer_row.add_child(UiChrome.make_footer_bar([
		{"key": "Clic", "label": "Seleccionar"},
	]))


func set_continue_available(available: bool, info_text: String = "") -> void:
	if _continue_btn != null:
		_continue_btn.visible = available
		_continue_btn.disabled = false
		_continue_btn.text = "CONTINUAR" if info_text.is_empty() else "CONTINUAR · %s" % info_text
		DarkThemeFactory.style_tactical_button(_continue_btn, true)
	if _new_game_btn != null:
		DarkThemeFactory.style_tactical_button(_new_game_btn, not available)
	if _save_status_badge != null:
		_save_status_badge.text = "GUARDADO LISTO" if available else "SIN PARTIDA"
		_save_status_badge.modulate = UiPalette.STATUS_OK if available else UiPalette.TEXT_MUTED
	if _save_summary_label != null:
		if available:
			var detail: String = info_text if not info_text.is_empty() else "Ranura rápida disponible"
			_save_summary_label.text = "Comunidad lista para reanudar:\n%s\n\nAdvertencia: la muerte de un superviviente es permanente." % detail
		else:
			_save_summary_label.text = "Ninguna comunidad activa en disco.\nInicia una nueva partida para reclutar tu superviviente inicial y asegurar tu base."
	if available:
		clear_save_error()


func set_continue_incompatible(error_text: String) -> void:
	if _continue_btn != null:
		_continue_btn.visible = true
		_continue_btn.disabled = true
		_continue_btn.text = "GUARDADO INCOMPATIBLE"
	if _new_game_btn != null:
		DarkThemeFactory.style_tactical_button(_new_game_btn, true)
	if _save_status_badge != null:
		_save_status_badge.text = "INCOMPATIBLE"
		_save_status_badge.modulate = UiPalette.STATUS_DANGER
	if _save_summary_label != null:
		_save_summary_label.text = "El archivo de guardado encontrado no es compatible con esta versión."
	show_save_error(error_text)


func show_save_error(message: String) -> void:
	if _save_error_label == null:
		return
	var clean: String = message.strip_edges()
	_save_error_label.text = clean
	_save_error_label.visible = not clean.is_empty()


func clear_save_error() -> void:
	show_save_error("")
