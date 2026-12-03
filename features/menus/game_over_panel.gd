class_name GameOverPanel
extends PanelContainer

## Pantalla modal de fin de partida cuando toda la comunidad muere permanentemente.

signal load_save_requested()
signal retry_requested()
signal main_menu_requested()

var _load_error_label: Label
var _load_last_btn: Button


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_screen_backdrop_style(UiPalette.BG_CRIMSON_TOP, UiPalette.BG_CRIMSON_EDGE)
	)
	add_child(DarkThemeFactory.create_grain_overlay())

	var go_center := CenterContainer.new()
	go_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(go_center)

	var go_card := PanelContainer.new()
	go_card.custom_minimum_size = Vector2(440, 240)
	go_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(26))
	go_center.add_child(go_card)

	var go_vbox := VBoxContainer.new()
	go_vbox.add_theme_constant_override("separation", 14)
	go_card.add_child(go_vbox)

	var go_skull := TextureRect.new()
	go_skull.texture = DarkThemeFactory.get_item_icon(&"skull")
	go_skull.custom_minimum_size = Vector2(48, 48)
	go_skull.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	go_skull.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	go_skull.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go_vbox.add_child(go_skull)

	var go_title := Label.new()
	go_title.text = "COMUNIDAD EXTINTA"
	go_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_title.add_theme_font_size_override("font_size", 24)
	go_title.modulate = UiPalette.STATUS_DANGER
	go_vbox.add_child(go_title)

	_load_error_label = Label.new()
	_load_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_load_error_label.add_theme_font_size_override("font_size", 12)
	_load_error_label.modulate = UiPalette.STATUS_DANGER
	_load_error_label.visible = false
	go_vbox.add_child(_load_error_label)

	_load_last_btn = Button.new()
	_load_last_btn.text = "CARGAR [F9]"
	_load_last_btn.custom_minimum_size = Vector2(0, 44)
	_load_last_btn.visible = false
	DarkThemeFactory.style_tactical_button(_load_last_btn, false)
	_load_last_btn.pressed.connect(func() -> void: load_save_requested.emit())
	go_vbox.add_child(_load_last_btn)

	var retry_btn := Button.new()
	retry_btn.text = "REINICIAR"
	retry_btn.custom_minimum_size = Vector2(0, 44)
	DarkThemeFactory.style_tactical_button(retry_btn, true)
	retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	go_vbox.add_child(retry_btn)

	var main_menu_btn := Button.new()
	main_menu_btn.text = "MENÚ PRINCIPAL"
	main_menu_btn.custom_minimum_size = Vector2(0, 40)
	DarkThemeFactory.style_tactical_button(main_menu_btn, false)
	main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	go_vbox.add_child(main_menu_btn)

	go_card.add_child(UiChrome.CornerReticleFrame.new(12.0, Color(0.86, 0.32, 0.30, 0.65)))


func show_load_error(message: String) -> void:
	if _load_error_label == null:
		return
	var clean: String = message.strip_edges()
	_load_error_label.text = clean
	_load_error_label.visible = not clean.is_empty()


func clear_load_error() -> void:
	show_load_error("")


func set_load_available(available: bool) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = available
		_load_last_btn.disabled = false
		_load_last_btn.text = "CARGAR [F9]"
	if available:
		clear_load_error()


func set_load_incompatible(error_text: String) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = true
		_load_last_btn.disabled = true
		_load_last_btn.text = "INCOMPATIBLE"
	show_load_error(error_text)
