class_name OptionsMenuPanel
extends Control

## Pantalla PC minimalista a pantalla completa de opciones (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`).
## Barra horizontal superior `[Q/E]`, lista plana con acento carmesí e inspector contextual derecho.
## Aislada en `features/menus/`: solo depende de `res://core/` y `OptionsFormBuilder`.

signal close_requested()
signal settings_applied(settings: Dictionary)
signal defaults_restored()

enum TabIndex {
	VIDEO = 0,
	AUDIO = 1,
	GAMEPLAY = 2,
	CONTROLES = 3,
}

const TAB_TITLES: Array[String] = [
	"VIDEO",
	"AUDIO",
	"JUGABILIDAD",
	"CONTROLES",
]

const TAB_DESCRIPTIONS: Array[String] = [
	"Configura el modo de pantalla, resolución, gamma y parámetros de rendimiento gráfico.",
	"Ajusta los canales de sonido independientes y el comportamiento del audio en segundo plano.",
	"Personaliza la sensibilidad de cámara, el apuntado táctico y las ayudas del HUD.",
	"Consulta las teclas y acciones asignadas para moverte, combatir y dirigir al escuadrón.",
]

var _active_tab: int = TabIndex.VIDEO
var _committed: Dictionary = GameSettings.DEFAULT_SETTINGS.duplicate(true)
var _draft: Dictionary = GameSettings.DEFAULT_SETTINGS.duplicate(true)
var _sync_callbacks: Array[Callable] = []

var _form_builder: OptionsFormBuilder
var _tab_strip: UiTabStrip
var _tab_pages: Array[Control] = []
var _inspector_title_label: Label
var _inspector_desc_label: Label
var _status_label: Label
var _status_timer: float = 0.0
var _restore_btn: Button
var _apply_btn: Button
var _back_btn: Button


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_select_tab(TabIndex.VIDEO)
	_sync_controls_from_draft()


func _process(delta: float) -> void:
	if _status_timer <= 0.0:
		return
	_status_timer -= delta
	if _status_timer <= 0.0:
		if has_unsaved_changes():
			_show_status("CAMBIOS SIN APLICAR", UiPalette.STATUS_WARN, 0.0)
		else:
			_clear_status()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		close_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if _tab_strip != null:
		var next_tab: int = _tab_strip.resolve_qe_step(event, _active_tab, get_viewport())
		if next_tab >= 0:
			_select_tab(next_tab)
			focus_default()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and ek.keycode == KEY_R:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if not (focus_owner is LineEdit):
				_on_restore_defaults_pressed()
				get_viewport().set_input_as_handled()


func open_options() -> void:
	_revert_draft_in_place()
	_clear_status()
	_sync_controls_from_draft()
	visible = true
	UiChrome.animate_panel_enter(self, null, 0.14)
	focus_default()


func focus_default() -> void:
	if not is_inside_tree() or not visible:
		return
	var first_ctrl: Control = _form_builder.get_tab_first_focus(_active_tab) if _form_builder != null else null
	if first_ctrl != null:
		first_ctrl.call_deferred("grab_focus")
	elif _apply_btn != null:
		_apply_btn.call_deferred("grab_focus")


func has_unsaved_changes() -> bool:
	for k: String in GameSettings.DEFAULT_SETTINGS.keys():
		if k == "language":
			continue
		var d_val: Variant = _draft.get(k, GameSettings.DEFAULT_SETTINGS[k])
		var c_val: Variant = _committed.get(k, GameSettings.DEFAULT_SETTINGS[k])
		if (d_val is float or d_val is int) and (c_val is float or c_val is int):
			if not is_equal_approx(float(d_val), float(c_val)):
				return true
		elif d_val != c_val:
			return true
	return false


func discard_and_close() -> void:
	_revert_draft_in_place()
	_sync_controls_from_draft()
	_clear_status()
	visible = false


func close_immediately() -> void:
	_clear_status()
	visible = false


func set_settings(values: Dictionary) -> void:
	for k: String in GameSettings.DEFAULT_SETTINGS.keys():
		if values.has(k):
			_committed[k] = values[k]
			_draft[k] = values[k]
	_sync_controls_from_draft()
	_clear_status()


func _revert_draft_in_place() -> void:
	_draft.clear()
	_draft.merge(_committed.duplicate(true), true)


func _exit_tree() -> void:
	if _form_builder != null:
		_form_builder.release()
		_form_builder = null
	_sync_callbacks.clear()


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.012, 0.015, 0.020, 0.64)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_menu_fog_layer(1.15, UiPalette.FOG_MIST_TINT, 0.72, 0.0, 0.46))

	var root_margin := MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 64)
	root_margin.add_theme_constant_override("margin_top", 42)
	root_margin.add_theme_constant_override("margin_right", 64)
	root_margin.add_theme_constant_override("margin_bottom", 34)
	root_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 18)
	root_v.mouse_filter = Control.MOUSE_FILTER_PASS
	root_margin.add_child(root_v)

	# 1. Cabecera editorial superior
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 16)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(header_row)

	var menu_hdr: HBoxContainer = UiChrome.make_menu_header("OPCIONES", "", UiPalette.ACCENT_CRIMSON, 32)
	menu_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(menu_hdr)

	_status_label = Label.new()
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiFonts.apply_header(_status_label, 12)
	_status_label.modulate = UiPalette.STATUS_OK
	_status_label.visible = false
	header_row.add_child(_status_label)

	# 2. Barra horizontal de pestañas [Q] ... [E]
	_tab_strip = UiTabStrip.new(TAB_TITLES, true)
	_tab_strip.tab_selected.connect(func(idx: int) -> void:
		_select_tab(idx)
		focus_default()
	)
	root_v.add_child(_tab_strip)

	# 3. Cuerpo dividido: lista izquierda (~60%) + inspector derecho (~40%)
	var body_h := HBoxContainer.new()
	body_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 12)
	root_v.add_child(body_h)

	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 1.48
	body_h.add_child(stage)

	_form_builder = OptionsFormBuilder.new(
		_draft,
		_sync_callbacks,
		Callable(self, "_on_draft_modified"),
		Callable(self, "_on_option_focused")
	)
	_tab_pages.append(_form_builder.build_video_tab(stage))
	_tab_pages.append(_form_builder.build_audio_tab(stage))
	_tab_pages.append(_form_builder.build_gameplay_tab(stage))
	_tab_pages.append(_form_builder.build_controls_tab(stage))

	var inspector_margin := MarginContainer.new()
	inspector_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector_margin.size_flags_stretch_ratio = 0.92
	inspector_margin.add_theme_constant_override("margin_left", 28)
	inspector_margin.add_theme_constant_override("margin_top", 12)
	inspector_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_h.add_child(inspector_margin)

	var inspector_split := HBoxContainer.new()
	inspector_split.add_theme_constant_override("separation", 24)
	inspector_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector_margin.add_child(inspector_split)

	var inspector_divider := ColorRect.new()
	inspector_divider.color = UiPalette.ROW_DIVIDER
	inspector_divider.custom_minimum_size = Vector2(1.0, 0.0)
	inspector_divider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector_split.add_child(inspector_divider)

	var inspector_v := VBoxContainer.new()
	inspector_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_v.add_theme_constant_override("separation", 10)
	inspector_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector_split.add_child(inspector_v)

	var inspector_kicker := Label.new()
	inspector_kicker.text = "ESPECIFICACIÓN"
	UiFonts.apply_header(inspector_kicker, 10)
	inspector_kicker.modulate = UiPalette.TEXT_MUTED
	inspector_v.add_child(inspector_kicker)

	_inspector_title_label = Label.new()
	UiFonts.apply_display(_inspector_title_label, 18)
	_inspector_title_label.modulate = UiPalette.TEXT_TITLE
	inspector_v.add_child(_inspector_title_label)

	var accent_rule := ColorRect.new()
	accent_rule.color = Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.85)
	accent_rule.custom_minimum_size = Vector2(56.0, 2.0)
	accent_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector_v.add_child(accent_rule)

	_inspector_desc_label = Label.new()
	_inspector_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_desc_label.custom_minimum_size = Vector2(260.0, 0.0)
	_inspector_desc_label.add_theme_font_override("font", UiFonts.get_body_font())
	_inspector_desc_label.add_theme_font_size_override("font_size", 13)
	_inspector_desc_label.modulate = UiPalette.TEXT_SECONDARY
	inspector_v.add_child(_inspector_desc_label)

	# 4. Pie estilo PC: [Esc] VOLVER, [R] RESTAURAR a la izquierda + APLICAR a la derecha
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 18)
	root_v.add_child(footer_row)

	_back_btn = _make_footer_key_button("Esc", "VOLVER")
	_back_btn.pressed.connect(func() -> void: close_requested.emit())
	footer_row.add_child(_back_btn)

	_restore_btn = _make_footer_key_button("R", "RESTAURAR")
	_restore_btn.tooltip_text = "Restaurar valores por defecto [R]"
	_restore_btn.pressed.connect(_on_restore_defaults_pressed)
	footer_row.add_child(_restore_btn)

	var footer_spacer := Control.new()
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_row.add_child(footer_spacer)

	_apply_btn = Button.new()
	_apply_btn.text = "APLICAR"
	_apply_btn.custom_minimum_size = Vector2(138.0, 34.0)
	_apply_btn.focus_mode = Control.FOCUS_ALL
	_apply_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_apply_button(_apply_btn)
	_apply_btn.pressed.connect(_on_apply_pressed)
	footer_row.add_child(_apply_btn)

	_back_btn.focus_neighbor_right = _back_btn.get_path_to(_restore_btn)
	_restore_btn.focus_neighbor_left = _restore_btn.get_path_to(_back_btn)
	_restore_btn.focus_neighbor_right = _restore_btn.get_path_to(_apply_btn)
	_apply_btn.focus_neighbor_left = _apply_btn.get_path_to(_restore_btn)


func _make_footer_key_button(key_txt: String, label_txt: String) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(0.0, 32.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var empty := StyleBoxEmpty.new()
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(1.0, 1.0, 1.0, 0.06)
	hover_sb.set_corner_radius_all(2)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	row.add_child(UiChrome.make_keycap_badge(key_txt, 10))

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiFonts.apply_header(lbl, 12)
	lbl.modulate = UiPalette.TEXT_PRIMARY
	row.add_child(lbl)

	var min_w: float = maxf(108.0, float(key_txt.length() * 9 + label_txt.length() * 9 + 42))
	btn.custom_minimum_size = Vector2(min_w, 32.0)
	return btn


func _style_apply_button(btn: Button) -> void:
	DarkThemeFactory.style_tactical_button(btn, true)
	UiFonts.apply_header(btn, 13)
	var normal_sb: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "normal")
	normal_sb.bg_color = Color(0.11, 0.035, 0.040, 0.88)
	normal_sb.border_color = Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.82)
	normal_sb.border_width_left = 3
	normal_sb.border_width_top = 1
	normal_sb.border_width_right = 1
	normal_sb.border_width_bottom = 1
	normal_sb.set_corner_radius_all(0)
	var hover_sb: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "hover")
	hover_sb.bg_color = Color(0.18, 0.05, 0.058, 0.96)
	hover_sb.border_color = UiPalette.ACCENT_CRIMSON
	hover_sb.border_width_left = 3
	hover_sb.border_width_top = 1
	hover_sb.border_width_right = 1
	hover_sb.border_width_bottom = 1
	hover_sb.set_corner_radius_all(0)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("focus", hover_sb)


func _select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, maxi(0, _tab_pages.size() - 1))
	for i: int in _tab_pages.size():
		_tab_pages[i].visible = (i == _active_tab)
	if _tab_strip != null:
		_tab_strip.set_active_index(_active_tab)
	if _active_tab >= 0 and _active_tab < TAB_TITLES.size():
		var desc: String = TAB_DESCRIPTIONS[_active_tab] if _active_tab < TAB_DESCRIPTIONS.size() else ""
		_on_option_focused(TAB_TITLES[_active_tab], desc)


func _on_option_focused(title_txt: String, desc_txt: String) -> void:
	if _inspector_title_label != null:
		_inspector_title_label.text = title_txt.to_upper()
	if _inspector_desc_label != null:
		_inspector_desc_label.text = desc_txt


func _sync_controls_from_draft() -> void:
	for cb: Callable in _sync_callbacks:
		if cb.is_valid():
			cb.call()


func _on_draft_modified() -> void:
	if has_unsaved_changes():
		_show_status("CAMBIOS SIN APLICAR", UiPalette.STATUS_WARN, 0.0)
	else:
		_clear_status()


func _on_apply_pressed() -> void:
	_committed = _draft.duplicate(true)
	_show_status("AJUSTES APLICADOS", UiPalette.STATUS_OK, 2.5)
	settings_applied.emit(_draft.duplicate(true))


func _on_restore_defaults_pressed() -> void:
	# Mutar in-place preserva la referencia compartida con OptionsFormBuilder.
	_draft.clear()
	_draft.merge(GameSettings.DEFAULT_SETTINGS.duplicate(true), true)
	_committed = _draft.duplicate(true)
	_sync_controls_from_draft()
	_show_status("VALORES RESTAURADOS", UiPalette.STATUS_OK, 2.5)
	defaults_restored.emit()


func _show_status(msg: String, col: Color = UiPalette.STATUS_OK, auto_clear_sec: float = 0.0) -> void:
	if _status_label == null:
		return
	_status_label.modulate = col
	_status_label.text = msg
	_status_label.visible = not msg.is_empty()
	_status_timer = auto_clear_sec


func _clear_status() -> void:
	_status_timer = 0.0
	if _status_label != null:
		_status_label.visible = false
