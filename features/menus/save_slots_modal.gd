class_name SaveSlotsModal
extends Control

## Selector modal de ranuras de guardado y carga (Autoguardado, Rápido, Ranuras 1-3).
## Estética PC dark horror consistente con ConfirmDialogModal / OptionsMenuPanel.
## Aislado en `features/menus/`: solo depende de `res://core/`.

signal slot_load_requested(slot_name: String)
signal slot_save_requested(slot_name: String, slot_exists: bool)
signal slot_delete_requested(slot_name: String)
signal close_requested()

enum Mode {
	LOAD = 0,
	SAVE = 1,
}

var _mode: int = Mode.LOAD
var _slots_data: Array[Dictionary] = []

var _card: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _error_label: Label
var _rows_box: VBoxContainer
var _back_btn: UiHorrorMenuButton
var _focus_targets: Array[Control] = []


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
		_on_close_pressed()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.006, 0.008, 0.012, 0.80)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_menu_fog_layer(0.95, UiPalette.FOG_MIST_TINT, 0.78, 0.04, 0.48))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(740.0, 0.0)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.020, 0.024, 0.031, 0.96)
	card_sb.set_border_width_all(1)
	card_sb.border_color = Color(1.0, 1.0, 1.0, 0.10)
	card_sb.set_corner_radius_all(2)
	card_sb.content_margin_left = 0.0
	card_sb.content_margin_right = 0.0
	card_sb.content_margin_top = 0.0
	card_sb.content_margin_bottom = 0.0
	card_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	card_sb.shadow_size = 28
	_card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(_card)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 0)
	_card.add_child(outer_v)

	var top_bar := ColorRect.new()
	top_bar.color = UiPalette.ACCENT_CRIMSON
	top_bar.custom_minimum_size = Vector2(0.0, 2.0)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(top_bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 20)
	outer_v.add_child(margin)

	var body_v := VBoxContainer.new()
	body_v.add_theme_constant_override("separation", 14)
	margin.add_child(body_v)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	body_v.add_child(hdr_row)

	var v_bar := ColorRect.new()
	v_bar.color = UiPalette.ACCENT_CRIMSON
	v_bar.custom_minimum_size = Vector2(3.0, 36.0)
	v_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_row.add_child(v_bar)

	var hdr_col := VBoxContainer.new()
	hdr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_col.add_theme_constant_override("separation", 2)
	hdr_row.add_child(hdr_col)

	_title_label = Label.new()
	_title_label.text = "CARGAR PARTIDA"
	UiFonts.apply_display(_title_label, 24)
	_title_label.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(_title_label, 2)
	hdr_col.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = "SELECCIONÁ UNA RANURA"
	UiFonts.apply_header(_subtitle_label, 11)
	_subtitle_label.modulate = UiPalette.TEXT_SECONDARY
	hdr_col.add_child(_subtitle_label)

	var close_x: Button = UiChrome.make_close_button("Cerrar [ESC]", Vector2(28.0, 28.0))
	close_x.pressed.connect(_on_close_pressed)
	hdr_row.add_child(close_x)

	body_v.add_child(UiChrome.make_divider_rule(0.14, Color.WHITE))

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 8)
	body_v.add_child(_rows_box)

	_error_label = Label.new()
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_override("font", UiFonts.get_body_font())
	_error_label.add_theme_font_size_override("font_size", 12)
	_error_label.modulate = UiPalette.STATUS_DANGER
	_error_label.visible = false
	body_v.add_child(_error_label)

	body_v.add_child(UiChrome.make_divider_rule(0.12, Color.WHITE))

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 16)
	body_v.add_child(footer_row)

	var hints: HBoxContainer = UiChrome.make_left_footer_bar([
		{"key": "↑/↓", "label": "Navegar"},
		{"key": "ESC", "label": "Volver"},
	])
	hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(hints)

	_back_btn = UiHorrorMenuButton.new("VOLVER", &"action_back", false, "ESC", 38.0)
	_back_btn.custom_minimum_size = Vector2(180.0, 38.0)
	_back_btn.pressed.connect(_on_close_pressed)
	footer_row.add_child(_back_btn)


func open_slots(mode: int, slots_data: Array[Dictionary], error_msg: String = "") -> void:
	_mode = mode
	_slots_data = slots_data.duplicate(true)

	if _mode == Mode.SAVE:
		_title_label.text = "GUARDAR PARTIDA"
		_subtitle_label.text = "ELEGÍ UNA RANURA MANUAL O GUARDADO RÁPIDO"
	else:
		_title_label.text = "CARGAR PARTIDA"
		_subtitle_label.text = "ELEGÍ UNA RANURA PARA REANUDAR"

	if error_msg.strip_edges().is_empty():
		clear_error()
	else:
		show_error(error_msg)

	_rebuild_rows()
	visible = true
	UiChrome.animate_panel_enter(self, _card, 0.14)
	focus_default()


func refresh_slots(slots_data: Array[Dictionary]) -> void:
	_slots_data = slots_data.duplicate(true)
	_rebuild_rows()
	if visible:
		focus_default()


func get_mode() -> int:
	return _mode


func show_error(message: String) -> void:
	if _error_label == null:
		return
	var clean: String = message.strip_edges()
	_error_label.text = clean
	_error_label.visible = not clean.is_empty()


func clear_error() -> void:
	show_error("")


func close_silent() -> void:
	visible = false
	clear_error()


func focus_default() -> void:
	if not is_inside_tree() or not visible:
		return
	for ctrl: Control in _focus_targets:
		if ctrl != null and ctrl.visible and ctrl is BaseButton and not (ctrl as BaseButton).disabled:
			ctrl.call_deferred("grab_focus")
			return
	if _back_btn != null:
		_back_btn.call_deferred("grab_focus")


func _rebuild_rows() -> void:
	for ch: Node in _rows_box.get_children():
		_rows_box.remove_child(ch)
		ch.queue_free()
	_focus_targets.clear()

	for slot_info: Dictionary in _slots_data:
		_add_slot_row(slot_info)

	var nav_list: Array[Control] = _focus_targets.duplicate()
	nav_list.append(_back_btn)
	UiChrome.wire_vertical_focus(nav_list)


func _add_slot_row(info: Dictionary) -> void:
	var slot_name: String = str(info.get("slot_name", ""))
	var display_name: String = str(info.get("display_name", slot_name.to_upper()))
	var is_autosave: bool = bool(info.get("is_autosave", false))
	var exists: bool = bool(info.get("exists", false))
	var ok: bool = bool(info.get("ok", false))
	var err_txt: String = str(info.get("error", ""))
	var from_backup: bool = bool(info.get("from_backup", false))
	var playtime_sec: float = float(info.get("playtime_sec", 0.0))
	var iso_txt: String = _format_iso_timestamp(str(info.get("saved_at_iso", "")))
	var summary: Dictionary = info.get("summary", {}) as Dictionary

	var row_panel := PanelContainer.new()
	var bg_col: Color = Color(0.036, 0.042, 0.052, 0.88) if ok else Color(0.028, 0.032, 0.040, 0.65)
	var brd_col: Color = Color(1.0, 1.0, 1.0, 0.12) if ok else Color(1.0, 1.0, 1.0, 0.06)
	if exists and not ok:
		brd_col = Color(UiPalette.STATUS_DANGER.r, UiPalette.STATUS_DANGER.g, UiPalette.STATUS_DANGER.b, 0.45)
	row_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_flat_style(bg_col, brd_col, 12, 2, 1))
	_rows_box.add_child(row_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	row_panel.add_child(hbox)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(3.0, 42.0)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if exists and not ok:
		accent.color = UiPalette.STATUS_DANGER
	elif ok and is_autosave:
		accent.color = UiPalette.STATUS_WARN
	elif ok:
		accent.color = UiPalette.ACCENT_CRIMSON
	else:
		accent.color = Color(1.0, 1.0, 1.0, 0.14)
	hbox.add_child(accent)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 3)
	hbox.add_child(text_col)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 8)
	text_col.add_child(top_line)

	var name_lbl := Label.new()
	name_lbl.text = display_name
	UiFonts.apply_header(name_lbl, 14)
	name_lbl.modulate = UiPalette.TEXT_TITLE if ok else UiPalette.TEXT_SECONDARY
	top_line.add_child(name_lbl)

	if slot_name == "quicksave":
		top_line.add_child(UiChrome.make_keycap_badge("F5 / F9", 9))
	if from_backup:
		top_line.add_child(UiChrome.make_keycap_badge("RESPALDO", 9))

	var time_lbl := Label.new()
	time_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiFonts.apply_numeric(time_lbl, 11)
	time_lbl.modulate = UiPalette.TEXT_MUTED
	time_lbl.text = iso_txt if ok and not iso_txt.is_empty() else ""
	top_line.add_child(time_lbl)

	var detail_lbl := Label.new()
	detail_lbl.clip_text = true
	detail_lbl.add_theme_font_override("font", UiFonts.get_body_font())
	detail_lbl.add_theme_font_size_override("font_size", 12)
	if ok:
		detail_lbl.text = _format_summary_line(summary, playtime_sec)
		detail_lbl.modulate = UiPalette.TEXT_SECONDARY
	elif exists:
		detail_lbl.text = err_txt if not err_txt.is_empty() else "Guardado incompatible o dañado."
		detail_lbl.modulate = UiPalette.STATUS_DANGER
	else:
		detail_lbl.text = "Ranura vacía"
		detail_lbl.modulate = UiPalette.TEXT_MUTED
	text_col.add_child(detail_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	btn_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(btn_row)

	var action_btn := Button.new()
	action_btn.custom_minimum_size = Vector2(126.0, 34.0)
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _mode == Mode.SAVE:
		if is_autosave:
			action_btn.text = "AUTOMÁTICA"
			action_btn.disabled = true
			DarkThemeFactory.style_tactical_button(action_btn, false)
		else:
			action_btn.text = "SOBRESCRIBIR" if exists else "GUARDAR"
			action_btn.disabled = false
			DarkThemeFactory.style_tactical_button(action_btn, true)
			action_btn.pressed.connect(func() -> void:
				clear_error()
				slot_save_requested.emit(slot_name, exists)
			)
	else:
		action_btn.text = "CARGAR"
		action_btn.disabled = not ok
		DarkThemeFactory.style_tactical_button(action_btn, ok)
		if ok:
			action_btn.pressed.connect(func() -> void:
				clear_error()
				slot_load_requested.emit(slot_name)
			)
	btn_row.add_child(action_btn)
	_focus_targets.append(action_btn)

	var delete_btn := Button.new()
	delete_btn.text = "BORRAR"
	delete_btn.custom_minimum_size = Vector2(82.0, 34.0)
	delete_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	delete_btn.disabled = not exists
	DarkThemeFactory.style_tactical_button(delete_btn, false)
	if exists:
		delete_btn.pressed.connect(func() -> void:
			clear_error()
			slot_delete_requested.emit(slot_name)
		)
	btn_row.add_child(delete_btn)


func _format_summary_line(summary: Dictionary, playtime_sec: float) -> String:
	var aname: String = str(summary.get("active_name", "Superviviente"))
	var lvl: int = maxi(1, int(summary.get("level", 1)))
	var alive: int = maxi(0, int(summary.get("alive_count", 0)))
	var day_num: int = maxi(1, int(summary.get("day", 1)))
	var dur_txt: String = UiChrome.format_duration(playtime_sec)
	return "%s · Nv.%d · %d sup. · Día %d · %s" % [aname, lvl, alive, day_num, dur_txt]


func _format_iso_timestamp(iso_raw: String) -> String:
	var clean: String = iso_raw.strip_edges()
	if clean.is_empty():
		return ""
	clean = clean.replace("T", " ")
	if clean.length() >= 16:
		return clean.substr(0, 16)
	return clean


func _on_close_pressed() -> void:
	close_silent()
	close_requested.emit()
