class_name MainMenuPanel
extends Control

## Pantalla inicial PC minimalista (`CONTINUAR`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
## Escena 3D nocturna en vivo con niebla densa y columna izquierda ahumada sin cajas pesadas.
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal continue_requested()
signal load_game_requested()
signal new_game_requested()
signal options_requested()
signal quit_requested()

var _continue_btn: UiHorrorMenuButton
var _load_btn: UiHorrorMenuButton
var _new_game_btn: UiHorrorMenuButton
var _options_btn: UiHorrorMenuButton
var _quit_btn: UiHorrorMenuButton
var _left_margin: MarginContainer
var _save_chip: HBoxContainer
var _save_dot: ColorRect
var _save_info_label: Label
var _save_error_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _ready() -> void:
	_rewire_focus()
	_focus_default_button()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		modulate.a = 1.0
		if _left_margin != null:
			UiChrome.animate_panel_enter(_left_margin, null, 0.18)
		_rewire_focus()
		_focus_default_button()


func _rewire_focus() -> void:
	UiChrome.wire_vertical_focus([_continue_btn, _load_btn, _new_game_btn, _options_btn, _quit_btn])


func focus_default() -> void:
	_focus_default_button()


func _focus_default_button() -> void:
	if not is_inside_tree() or not visible:
		return
	if _continue_btn != null and _continue_btn.visible and not _continue_btn.disabled:
		_continue_btn.call_deferred("grab_focus")
	elif _load_btn != null and _load_btn.visible and not _load_btn.disabled:
		_load_btn.call_deferred("grab_focus")
	elif _new_game_btn != null:
		_new_game_btn.call_deferred("grab_focus")


func _build_ui() -> void:
	# Escena 3D nocturna en vivo con niebla baja intensificada y brasa distante
	var backdrop_3d := MenuBackdrop3D.new()
	add_child(backdrop_3d)

	# Grano fílmico sutil y viñeta unificadora sobre la escena 3D
	var film_overlay := ColorRect.new()
	film_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	film_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film_overlay.material = UiShaders.make_horror_atmosphere_material(
		0.48,
		Color(0.10, 0.13, 0.17, 0.05),
		0.022,
		0.0
	)
	add_child(film_overlay)

	# Gradiente ahumado suave hacia la escena 3D de la derecha
	var smoky_left: ColorRect = UiChrome.make_smoky_panel_layer(
		Color(0.018, 0.021, 0.028, 0.86),
		0.28,
		0.92,
		0.14
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.44
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# Columna izquierda de navegación
	_left_margin = MarginContainer.new()
	_left_margin.anchor_left = 0.0
	_left_margin.anchor_top = 0.0
	_left_margin.anchor_right = 0.40
	_left_margin.anchor_bottom = 1.0
	_left_margin.add_theme_constant_override("margin_left", 72)
	_left_margin.add_theme_constant_override("margin_top", 64)
	_left_margin.add_theme_constant_override("margin_right", 24)
	_left_margin.add_theme_constant_override("margin_bottom", 36)
	_left_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 18)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_margin.add_child(root_v)

	# 1. Marca del juego con barra vertical carmesí
	root_v.add_child(
		UiChrome.make_menu_header("DEADLINE SANCTUARY", "SUPERVIVENCIA  ·  PERMADEATH", UiPalette.ACCENT_CRIMSON, 40)
	)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_spacer)

	# 2. Pila limpia de acciones principales
	var nav_v := VBoxContainer.new()
	nav_v.custom_minimum_size = Vector2(320.0, 0.0)
	nav_v.add_theme_constant_override("separation", 4)
	root_v.add_child(nav_v)

	_continue_btn = UiHorrorMenuButton.new("CONTINUAR", &"action_continue", true, "", 48.0)
	_continue_btn.visible = false
	_continue_btn.pressed.connect(func() -> void: continue_requested.emit())
	nav_v.add_child(_continue_btn)

	_save_chip = HBoxContainer.new()
	_save_chip.add_theme_constant_override("separation", 8)
	_save_chip.visible = false
	_save_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_v.add_child(_save_chip)

	var chip_pad := Control.new()
	chip_pad.custom_minimum_size = Vector2(14.0, 1.0)
	chip_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(chip_pad)

	_save_dot = ColorRect.new()
	_save_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_save_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_dot.color = UiPalette.STATUS_OK
	_save_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(_save_dot)

	_save_info_label = Label.new()
	_save_info_label.add_theme_font_override("font", UiFonts.get_body_font())
	_save_info_label.add_theme_font_size_override("font_size", 11)
	_save_info_label.modulate = UiPalette.TEXT_SECONDARY
	_save_chip.add_child(_save_info_label)

	_save_error_label = Label.new()
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_override("font", UiFonts.get_body_font())
	_save_error_label.add_theme_font_size_override("font_size", 11)
	_save_error_label.modulate = UiPalette.STATUS_DANGER
	_save_error_label.visible = false
	nav_v.add_child(_save_error_label)

	_load_btn = UiHorrorMenuButton.new("CARGAR PARTIDA", &"action_load", false, "", 44.0)
	_load_btn.visible = false
	_load_btn.pressed.connect(func() -> void: load_game_requested.emit())
	nav_v.add_child(_load_btn)

	_new_game_btn = UiHorrorMenuButton.new("NUEVA PARTIDA", &"action_new_game", true, "", 48.0)
	_new_game_btn.pressed.connect(func() -> void: new_game_requested.emit())
	nav_v.add_child(_new_game_btn)

	_options_btn = UiHorrorMenuButton.new("OPCIONES", &"action_options", false, "", 44.0)
	_options_btn.pressed.connect(func() -> void: options_requested.emit())
	nav_v.add_child(_options_btn)

	nav_v.add_child(UiChrome.make_divider_rule(0.18, Color.WHITE))

	_quit_btn = UiHorrorMenuButton.new("SALIR", &"action_quit", false, "", 44.0)
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	nav_v.add_child(_quit_btn)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 0.55
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bottom_spacer)

	# 3. Pie mínimo alineado a la izquierda + marca de compilación en esquina inferior derecha
	root_v.add_child(UiChrome.make_left_footer_bar([
		{"key": "↑/↓", "label": "Navegar"},
		{"key": "Enter / Clic", "label": "Seleccionar"},
	]))

	var ver_lbl := Label.new()
	ver_lbl.text = "DEADLINE SANCTUARY  ·  PC BUILD 4.7"
	ver_lbl.anchor_left = 0.65
	ver_lbl.anchor_top = 1.0
	ver_lbl.anchor_right = 1.0
	ver_lbl.anchor_bottom = 1.0
	ver_lbl.offset_top = -42.0
	ver_lbl.offset_right = -44.0
	ver_lbl.offset_bottom = -20.0
	ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	UiFonts.apply_numeric(ver_lbl, 11)
	ver_lbl.modulate = Color(UiPalette.TEXT_MUTED.r, UiPalette.TEXT_MUTED.g, UiPalette.TEXT_MUTED.b, 0.72)
	ver_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ver_lbl)


func set_continue_available(available: bool, info_text: String = "") -> void:
	if _continue_btn != null:
		_continue_btn.visible = available
		_continue_btn.disabled = false
		_continue_btn.set_label_text("CONTINUAR")
		_continue_btn.set_primary(true)
	if _new_game_btn != null:
		_new_game_btn.set_primary(not available)
	if _save_chip != null and _save_info_label != null and _save_dot != null:
		var clean_info: String = info_text.strip_edges()
		_save_chip.visible = available and not clean_info.is_empty()
		_save_dot.color = UiPalette.STATUS_OK
		_save_info_label.text = clean_info
		_save_info_label.modulate = UiPalette.TEXT_SECONDARY
	if available:
		clear_save_error()
	_rewire_focus()
	_focus_default_button()


func set_load_menu_available(available: bool) -> void:
	if _load_btn != null:
		_load_btn.visible = available
		_load_btn.disabled = not available
	_rewire_focus()
	_focus_default_button()


func set_continue_incompatible(error_text: String) -> void:
	if _continue_btn != null:
		_continue_btn.visible = true
		_continue_btn.disabled = true
		_continue_btn.set_label_text("GUARDADO INCOMPATIBLE")
	if _new_game_btn != null:
		_new_game_btn.set_primary(true)
	if _save_chip != null and _save_info_label != null and _save_dot != null:
		_save_chip.visible = true
		_save_dot.color = UiPalette.STATUS_DANGER
		_save_info_label.text = "Archivo incompatible"
		_save_info_label.modulate = UiPalette.STATUS_DANGER
	show_save_error(error_text)
	_rewire_focus()
	_focus_default_button()


func show_save_error(message: String) -> void:
	if _save_error_label == null:
		return
	var clean: String = message.strip_edges()
	_save_error_label.text = clean
	_save_error_label.visible = not clean.is_empty()


func clear_save_error() -> void:
	show_save_error("")
