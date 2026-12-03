class_name ConfirmDialogModal
extends Control

## Modal compacto y reutilizable de confirmación para acciones críticas o destructivas.
## Aislado en `features/menus/`: solo depende de `res://core/`.

signal confirmed(action_id: StringName)
signal cancelled(action_id: StringName)

var _action_id: StringName = &""
var _title_label: Label
var _message_label: Label
var _confirm_btn: Button
var _cancel_btn: Button
var _reticle_frame: UiChrome.CornerReticleFrame


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		_on_cancel_pressed()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.010, 0.012, 0.018, 0.74)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	card.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = "CONFIRMAR ACCIÓN"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.modulate = UiPalette.TEXT_TITLE
	vbox.add_child(_title_label)

	var rule := ColorRect.new()
	rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)

	_message_label = Label.new()
	_message_label.text = "¿Deseas continuar?"
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.custom_minimum_size = Vector2(360, 0)
	_message_label.add_theme_font_size_override("font_size", 13)
	_message_label.modulate = UiPalette.TEXT_PRIMARY
	vbox.add_child(_message_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.text = "CANCELAR [ESC]"
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_btn.custom_minimum_size = Vector2(0, 40)
	DarkThemeFactory.style_tactical_button(_cancel_btn, false)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	btn_row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.text = "CONFIRMAR"
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.custom_minimum_size = Vector2(0, 40)
	DarkThemeFactory.style_tactical_button(_confirm_btn, true)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	btn_row.add_child(_confirm_btn)

	_reticle_frame = UiChrome.CornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT)
	card.add_child(_reticle_frame)


func open_confirm(
	p_action_id: StringName,
	title_text: String,
	message_text: String,
	confirm_text: String = "CONFIRMAR",
	cancel_text: String = "CANCELAR [ESC]",
	is_danger: bool = false
) -> void:
	_action_id = p_action_id
	_title_label.text = title_text.to_upper()
	_title_label.modulate = UiPalette.STATUS_DANGER if is_danger else UiPalette.TEXT_TITLE
	_message_label.text = message_text
	_confirm_btn.text = confirm_text
	_cancel_btn.text = cancel_text
	DarkThemeFactory.style_tactical_button(_confirm_btn, true)
	if is_danger:
		_confirm_btn.add_theme_color_override("font_color", Color(0.98, 0.72, 0.70, 1.0))
		_confirm_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.84, 1.0))
		_reticle_frame.bracket_color = Color(0.86, 0.32, 0.30, 0.68)
	else:
		_reticle_frame.bracket_color = UiPalette.BRACKET_ACCENT
	_reticle_frame.queue_redraw()
	visible = true
	_cancel_btn.grab_focus()


func close_silent() -> void:
	visible = false
	_action_id = &""


func _on_confirm_pressed() -> void:
	var id: StringName = _action_id
	visible = false
	_action_id = &""
	confirmed.emit(id)


func _on_cancel_pressed() -> void:
	var id: StringName = _action_id
	visible = false
	_action_id = &""
	cancelled.emit(id)
