class_name PauseMenuPanel
extends Control

## Modal compacto de pausa real (`MenuRouter.WindowKind.PAUSE_MODAL`).
## Texto mínimo: acciones tácticas directas con keycaps.

signal resume_requested()
signal quick_save_requested()
signal quick_load_requested()
signal options_requested()
signal restart_requested()
signal main_menu_requested()
signal quit_requested()

var _load_btn: Button
var _status_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.015, 0.018, 0.024, 0.62)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(340, 0)
	card.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = UiPalette.TEXT_TITLE
	vbox.add_child(title)

	var rule := ColorRect.new()
	rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)

	var resume_btn := Button.new()
	resume_btn.text = "REANUDAR [ESC]"
	resume_btn.custom_minimum_size = Vector2(0, 42)
	DarkThemeFactory.style_tactical_button(resume_btn, true)
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vbox.add_child(resume_btn)

	var save_btn := Button.new()
	save_btn.text = "GUARDAR [F5]"
	save_btn.custom_minimum_size = Vector2(0, 38)
	DarkThemeFactory.style_tactical_button(save_btn, false)
	save_btn.pressed.connect(func() -> void: quick_save_requested.emit())
	vbox.add_child(save_btn)

	_load_btn = Button.new()
	_load_btn.text = "CARGAR [F9]"
	_load_btn.custom_minimum_size = Vector2(0, 38)
	DarkThemeFactory.style_tactical_button(_load_btn, false)
	_load_btn.pressed.connect(func() -> void: quick_load_requested.emit())
	vbox.add_child(_load_btn)

	var options_btn := Button.new()
	options_btn.text = "OPCIONES"
	options_btn.custom_minimum_size = Vector2(0, 38)
	DarkThemeFactory.style_tactical_button(options_btn, false)
	options_btn.pressed.connect(func() -> void: options_requested.emit())
	vbox.add_child(options_btn)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	mid_rule.custom_minimum_size = Vector2(0, 1)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(mid_rule)

	var restart_btn := Button.new()
	restart_btn.text = "REINICIAR"
	restart_btn.custom_minimum_size = Vector2(0, 36)
	DarkThemeFactory.style_tactical_button(restart_btn, false)
	restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	vbox.add_child(restart_btn)

	var main_menu_btn := Button.new()
	main_menu_btn.text = "MENÚ PRINCIPAL"
	main_menu_btn.custom_minimum_size = Vector2(0, 36)
	DarkThemeFactory.style_tactical_button(main_menu_btn, false)
	main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	vbox.add_child(main_menu_btn)

	var quit_btn := Button.new()
	quit_btn.text = "SALIR"
	quit_btn.custom_minimum_size = Vector2(0, 36)
	DarkThemeFactory.style_tactical_button(quit_btn, false)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	vbox.add_child(quit_btn)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.modulate = UiPalette.TEXT_SECONDARY
	_status_label.visible = false
	vbox.add_child(_status_label)

	card.add_child(UiChrome.CornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT))


func set_load_available(available: bool, note_text: String = "") -> void:
	if _load_btn != null:
		_load_btn.disabled = not available
	if _status_label != null:
		var clean: String = note_text.strip_edges()
		_status_label.text = clean
		_status_label.visible = not clean.is_empty()
