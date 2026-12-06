class_name ConfirmDialogModal
extends Control

## Banda cinematográfica horizontal de confirmación para acciones críticas o destructivas.
## Estética PC dark horror: banda obsidiana a ancho completo con filetes carmesí y botones editoriales.
## Aislado en `features/menus/`: solo depende de `res://core/`.

signal confirmed(action_id: StringName)
signal cancelled(action_id: StringName)

var _action_id: StringName = &""
var _band: PanelContainer
var _top_accent_bar: ColorRect
var _bottom_accent_bar: ColorRect
var _header_bar: ColorRect
var _danger_icon: TextureRect
var _title_label: Label
var _message_label: Label
var _confirm_btn: UiHorrorMenuButton
var _cancel_btn: UiHorrorMenuButton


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
	veil.color = Color(0.006, 0.008, 0.012, 0.78)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_menu_fog_layer(0.95, UiPalette.FOG_MIST_TINT, 0.80, 0.08, 0.56))

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_band = PanelContainer.new()
	_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var band_sb := StyleBoxFlat.new()
	band_sb.bg_color = Color(0.020, 0.023, 0.030, 0.94)
	band_sb.set_border_width_all(0)
	band_sb.set_corner_radius_all(0)
	band_sb.content_margin_left = 0.0
	band_sb.content_margin_right = 0.0
	band_sb.content_margin_top = 0.0
	band_sb.content_margin_bottom = 0.0
	band_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	band_sb.shadow_size = 24
	_band.add_theme_stylebox_override("panel", band_sb)
	center.add_child(_band)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 0)
	_band.add_child(outer_v)

	_top_accent_bar = ColorRect.new()
	_top_accent_bar.color = UiPalette.ACCENT_CRIMSON
	_top_accent_bar.custom_minimum_size = Vector2(0.0, 2.0)
	_top_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(_top_accent_bar)

	var h_center := CenterContainer.new()
	h_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_v.add_child(h_center)

	var body_pad := MarginContainer.new()
	body_pad.custom_minimum_size = Vector2(520.0, 0.0)
	body_pad.add_theme_constant_override("margin_left", 24)
	body_pad.add_theme_constant_override("margin_top", 28)
	body_pad.add_theme_constant_override("margin_right", 24)
	body_pad.add_theme_constant_override("margin_bottom", 26)
	h_center.add_child(body_pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	body_pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	_header_bar = ColorRect.new()
	_header_bar.color = UiPalette.ACCENT_CRIMSON
	_header_bar.custom_minimum_size = Vector2(3.0, 24.0)
	_header_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_header_bar)

	_danger_icon = TextureRect.new()
	_danger_icon.texture = UiIcons.get_icon(&"skull_danger", 40)
	_danger_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_danger_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_danger_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_danger_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_danger_icon.modulate = UiPalette.ACCENT_CRIMSON
	_danger_icon.visible = false
	hdr.add_child(_danger_icon)

	_title_label = Label.new()
	_title_label.text = "CONFIRMAR"
	UiFonts.apply_display(_title_label, 22)
	_title_label.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(_title_label, 2)
	hdr.add_child(_title_label)

	_message_label = Label.new()
	_message_label.text = "¿Deseas continuar?"
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.custom_minimum_size = Vector2(460.0, 0.0)
	_message_label.add_theme_font_override("font", UiFonts.get_body_font())
	_message_label.add_theme_font_size_override("font_size", 14)
	_message_label.modulate = UiPalette.TEXT_SECONDARY
	vbox.add_child(_message_label)

	vbox.add_child(UiChrome.make_divider_rule(0.14, Color.WHITE))

	var actions_v := VBoxContainer.new()
	actions_v.add_theme_constant_override("separation", 4)
	vbox.add_child(actions_v)

	_confirm_btn = UiHorrorMenuButton.new("CONFIRMAR", &"", true, "ENTER", 42.0)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	actions_v.add_child(_confirm_btn)

	_cancel_btn = UiHorrorMenuButton.new("CANCELAR", &"", false, "ESC", 40.0)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	actions_v.add_child(_cancel_btn)

	_bottom_accent_bar = ColorRect.new()
	_bottom_accent_bar.color = Color(1.0, 1.0, 1.0, 0.14)
	_bottom_accent_bar.custom_minimum_size = Vector2(0.0, 1.0)
	_bottom_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(_bottom_accent_bar)

	UiChrome.wire_vertical_focus([_confirm_btn, _cancel_btn])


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
	_title_label.modulate = Color(0.98, 0.84, 0.82, 1.0) if is_danger else UiPalette.TEXT_TITLE
	_message_label.text = message_text

	_confirm_btn.set_label_text(confirm_text.to_upper())
	_confirm_btn.set_primary(true)
	var clean_cancel: String = cancel_text.replace("[ESC]", "").replace("[Esc]", "").strip_edges()
	_cancel_btn.set_label_text(clean_cancel.to_upper() if not clean_cancel.is_empty() else "CANCELAR")
	_cancel_btn.set_primary(false)

	var accent_col: Color = UiPalette.ACCENT_CRIMSON if is_danger else Color(0.55, 0.60, 0.68, 0.85)
	_top_accent_bar.color = accent_col
	_header_bar.color = accent_col
	_bottom_accent_bar.color = Color(accent_col.r, accent_col.g, accent_col.b, 0.35)

	visible = true
	UiChrome.animate_panel_enter(self, _band, 0.14)
	UiChrome.wire_vertical_focus([_confirm_btn, _cancel_btn])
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
