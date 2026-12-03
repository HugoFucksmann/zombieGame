class_name SandboxGameOverPanel
extends PanelContainer

## Pantalla modal de fin de partida cuando toda la comunidad muere permanentemente.

signal load_save_requested()
signal retry_requested()

var _load_error_label: Label
var _load_last_btn: Button


func _init() -> void:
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
	go_card.custom_minimum_size = Vector2(520, 300)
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

	var go_lbl := Label.new()
	go_lbl.text = "Todos los supervivientes han caído.\nLa muerte permanente ha cerrado esta expedición."
	go_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_lbl.modulate = UiPalette.TEXT_PRIMARY
	go_vbox.add_child(go_lbl)

	_load_error_label = Label.new()
	_load_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_load_error_label.add_theme_font_size_override("font_size", 12)
	_load_error_label.modulate = UiPalette.STATUS_DANGER
	_load_error_label.visible = false
	go_vbox.add_child(_load_error_label)

	_load_last_btn = Button.new()
	_load_last_btn.text = "CARGAR ÚLTIMO GUARDADO [F9]"
	_load_last_btn.custom_minimum_size = Vector2(0, 44)
	_load_last_btn.visible = false
	DarkThemeFactory.style_tactical_button(_load_last_btn, false)
	_load_last_btn.pressed.connect(func() -> void: load_save_requested.emit())
	go_vbox.add_child(_load_last_btn)

	var retry_btn := Button.new()
	retry_btn.text = "REINICIAR PARTIDA"
	retry_btn.custom_minimum_size = Vector2(0, 44)
	DarkThemeFactory.style_tactical_button(retry_btn, true)
	retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	go_vbox.add_child(retry_btn)

	go_vbox.add_child(UiChrome.make_footer_bar([
		{"key": "F9", "label": "Carga rápida"},
	]))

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
		_load_last_btn.text = "CARGAR ÚLTIMO GUARDADO [F9]"
	if available:
		clear_load_error()


func set_load_incompatible(error_text: String) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = true
		_load_last_btn.disabled = true
		_load_last_btn.text = "GUARDADO INCOMPATIBLE"
	show_load_error(error_text)
