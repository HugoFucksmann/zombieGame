class_name ConfirmDialogModal
extends Control

## Modal PC minimalista de confirmación para acciones críticas o destructivas.
## Aislado en `features/menus/`: solo depende de `res://core/`.

signal confirmed(action_id: StringName)
signal cancelled(action_id: StringName)

var _action_id: StringName = &""
var _danger_icon: TextureRect
var _title_label: Label
var _message_label: Label
var _confirm_btn: Button
var _cancel_btn: Button
var _card: PanelContainer
var _top_accent_bar: ColorRect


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
	veil.color = Color(0.008, 0.011, 0.016, 0.72)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_menu_fog_layer(0.90, UiPalette.FOG_MIST_TINT, 0.76, 0.0, 0.58))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(416.0, 0.0)
	var card_sb: StyleBoxFlat = DarkThemeFactory.make_flat_style(
		Color(0.052, 0.058, 0.068, 0.95),
		UiPalette.BORDER_SUB,
		0,
		1,
		1,
		10
	)
	_card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(_card)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 0)
	_card.add_child(outer_v)

	_top_accent_bar = ColorRect.new()
	_top_accent_bar.color = UiPalette.ACCENT_CRIMSON
	_top_accent_bar.custom_minimum_size = Vector2(0.0, 2.0)
	_top_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(_top_accent_bar)

	var body_pad := MarginContainer.new()
	body_pad.add_theme_constant_override("margin_left", 24)
	body_pad.add_theme_constant_override("margin_top", 20)
	body_pad.add_theme_constant_override("margin_right", 24)
	body_pad.add_theme_constant_override("margin_bottom", 20)
	outer_v.add_child(body_pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	body_pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	_danger_icon = TextureRect.new()
	_danger_icon.texture = UiIcons.get_icon(&"skull_danger", 36)
	_danger_icon.custom_minimum_size = Vector2(18.0, 18.0)
	_danger_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_danger_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_danger_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_danger_icon.modulate = UiPalette.ACCENT_CRIMSON
	_danger_icon.visible = false
	hdr.add_child(_danger_icon)

	_title_label = Label.new()
	_title_label.text = "CONFIRMAR"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.modulate = UiPalette.TEXT_TITLE
	hdr.add_child(_title_label)

	vbox.add_child(UiChrome.make_divider_rule(0.16, Color.WHITE))

	_message_label = Label.new()
	_message_label.text = "¿Deseas continuar?"
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.custom_minimum_size = Vector2(340.0, 0.0)
	_message_label.add_theme_font_size_override("font_size", 13)
	_message_label.modulate = UiPalette.TEXT_PRIMARY
	vbox.add_child(_message_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.text = "CANCELAR [ESC]"
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	DarkThemeFactory.style_tactical_button(_cancel_btn, false)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	btn_row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.text = "CONFIRMAR"
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.custom_minimum_size = Vector2(0.0, 36.0)
	_confirm_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	DarkThemeFactory.style_tactical_button(_confirm_btn, true)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	btn_row.add_child(_confirm_btn)

	_cancel_btn.focus_neighbor_right = _cancel_btn.get_path_to(_confirm_btn)
	_cancel_btn.focus_neighbor_left = _cancel_btn.get_path_to(_confirm_btn)
	_confirm_btn.focus_neighbor_left = _confirm_btn.get_path_to(_cancel_btn)
	_confirm_btn.focus_neighbor_right = _confirm_btn.get_path_to(_cancel_btn)


func open_confirm(
	p_action_id: StringName,
	title_text: String,
	message_text: String,
	confirm_text: String = "CONFIRMAR",
	cancel_text: String = "CANCELAR [ESC]",
	is_danger: bool = false
) -> void:
	_action_id = p_action_id
	if _danger_icon != null:
		_danger_icon.visible = is_danger
	_title_label.text = title_text.to_upper()
	_title_label.modulate = UiPalette.STATUS_DANGER if is_danger else UiPalette.TEXT_TITLE
	_message_label.text = message_text
	_confirm_btn.text = confirm_text
	_cancel_btn.text = cancel_text
	DarkThemeFactory.style_tactical_button(_confirm_btn, true)
	if is_danger:
		_top_accent_bar.color = UiPalette.ACCENT_CRIMSON
		var danger_sb: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "normal")
		danger_sb.border_color = Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.85)
		danger_sb.border_width_left = 3
		danger_sb.border_width_top = 1
		var danger_hov: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "hover")
		danger_hov.border_color = UiPalette.ACCENT_CRIMSON
		danger_hov.border_width_left = 3
		danger_hov.border_width_top = 1
		_confirm_btn.add_theme_stylebox_override("normal", danger_sb)
		_confirm_btn.add_theme_stylebox_override("hover", danger_hov)
		_confirm_btn.add_theme_stylebox_override("focus", danger_hov)
		_confirm_btn.add_theme_color_override("font_color", Color(0.98, 0.78, 0.76, 1.0))
		_confirm_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.88, 1.0))
	else:
		_top_accent_bar.color = UiPalette.BORDER_FOCUS
	visible = true
	UiChrome.animate_panel_enter(self, _card, 0.12)
	_cancel_btn.call_deferred("grab_focus")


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
