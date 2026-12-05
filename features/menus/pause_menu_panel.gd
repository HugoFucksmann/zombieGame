class_name PauseMenuPanel
extends Control

## Modal horror AA de pausa real (`MenuRouter.WindowKind.PAUSE_MODAL`).
## Columna izquierda ahumada sobre el combate pausado, con íconos y keycaps directos.

signal resume_requested()
signal quick_save_requested()
signal quick_load_requested()
signal options_requested()
signal restart_requested()
signal main_menu_requested()
signal quit_requested()

var _resume_btn: UiHorrorMenuButton
var _load_btn: UiHorrorMenuButton
var _status_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		if _resume_btn != null:
			_resume_btn.call_deferred("grab_focus")


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.010, 0.014, 0.020, 0.56)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_horror_atmosphere_layer(0.66, 0.0))

	# Panel izquierdo ahumado disuelto sobre el mundo en pausa
	var smoky_left: ColorRect = UiChrome.make_smoky_panel_layer(
		Color(0.032, 0.044, 0.056, 0.94),
		0.50,
		0.98,
		0.15
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.42
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.34
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 48)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_v)

	# Cabecera mínima
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(hdr)

	var accent := ColorRect.new()
	accent.color = UiPalette.HORROR_EMBER
	accent.custom_minimum_size = Vector2(3.0, 30.0)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(accent)

	var title := Label.new()
	title.text = "PAUSA"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	hdr.add_child(title)

	var top_sp := Control.new()
	top_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_sp.size_flags_stretch_ratio = 0.45
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_sp)

	var nav_v := VBoxContainer.new()
	nav_v.custom_minimum_size = Vector2(320.0, 0.0)
	nav_v.add_theme_constant_override("separation", 7)
	root_v.add_child(nav_v)

	_resume_btn = UiHorrorMenuButton.new("REANUDAR", &"action_continue", true, "ESC", 48.0)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	nav_v.add_child(_resume_btn)

	var save_btn := UiHorrorMenuButton.new("GUARDAR", &"action_save", false, "F5", 42.0)
	save_btn.pressed.connect(func() -> void: quick_save_requested.emit())
	nav_v.add_child(save_btn)

	_load_btn = UiHorrorMenuButton.new("CARGAR", &"action_load", false, "F9", 42.0)
	_load_btn.pressed.connect(func() -> void: quick_load_requested.emit())
	nav_v.add_child(_load_btn)

	var options_btn := UiHorrorMenuButton.new("OPCIONES", &"action_options", false, "", 42.0)
	options_btn.pressed.connect(func() -> void: options_requested.emit())
	nav_v.add_child(options_btn)

	nav_v.add_child(UiChrome.make_divider_rule(0.30))

	var restart_btn := UiHorrorMenuButton.new("REINICIAR", &"action_restart", false, "", 40.0)
	restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	nav_v.add_child(restart_btn)

	var main_menu_btn := UiHorrorMenuButton.new("MENÚ PRINCIPAL", &"action_home", false, "", 40.0)
	main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	nav_v.add_child(main_menu_btn)

	var quit_btn := UiHorrorMenuButton.new("SALIR", &"action_quit", false, "", 40.0)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	nav_v.add_child(quit_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.modulate = UiPalette.STATUS_OK
	_status_label.visible = false
	nav_v.add_child(_status_label)

	var bot_sp := Control.new()
	bot_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bot_sp)


func set_load_available(available: bool, note_text: String = "") -> void:
	if _load_btn != null:
		_load_btn.disabled = not available
	if _status_label != null:
		var clean: String = note_text.strip_edges()
		_status_label.modulate = UiPalette.STATUS_OK
		_status_label.text = clean
		_status_label.visible = not clean.is_empty()


func show_load_error(error_text: String) -> void:
	if _status_label == null:
		return
	var clean: String = error_text.strip_edges()
	_status_label.modulate = UiPalette.STATUS_DANGER
	_status_label.text = clean
	_status_label.visible = not clean.is_empty()
