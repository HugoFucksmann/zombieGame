class_name OptionsMenuPanel
extends Control

## Modal horror AA de opciones con rail vertical icónico (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`).
## Edición local en borrador, navegación rápida con `[Q/E]` y cierre con `[ESC]`.
## Delega la construcción de pestañas y filas a `OptionsFormBuilder`.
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

const TAB_ICONS: Array[StringName] = [
	&"tab_video",
	&"tab_audio",
	&"tab_gameplay",
	&"tab_controls",
]

var _active_tab: int = TabIndex.VIDEO
var _committed: Dictionary = GameSettings.DEFAULT_SETTINGS.duplicate(true)
var _draft: Dictionary = GameSettings.DEFAULT_SETTINGS.duplicate(true)
var _sync_callbacks: Array[Callable] = []

var _frame: PanelContainer
var _rail_panel: UiIconRailPanel
var _tab_pages: Array[Control] = []
var _section_title_label: Label
var _section_icon: TextureRect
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
			_show_status("Cambios sin aplicar", UiPalette.STATUS_WARN, 0.0)
		else:
			_clear_status()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		close_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if _rail_panel != null:
		var next_tab: int = _rail_panel.resolve_qe_step(event, _active_tab, get_viewport())
		if next_tab >= 0:
			_select_tab(next_tab)
			get_viewport().set_input_as_handled()


func open_options() -> void:
	_revert_draft_in_place()
	_clear_status()
	_sync_controls_from_draft()
	visible = true
	UiChrome.animate_panel_enter(self, _frame, 0.15)
	focus_default()


func focus_default() -> void:
	if is_inside_tree() and visible and _back_btn != null:
		_back_btn.call_deferred("grab_focus")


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


func get_current_settings() -> Dictionary:
	return _draft.duplicate(true)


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


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.010, 0.014, 0.020, 0.72)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_horror_atmosphere_layer(0.62, 0.0))

	_frame = PanelContainer.new()
	_frame.anchor_left = 0.14
	_frame.anchor_top = 0.10
	_frame.anchor_right = 0.86
	_frame.anchor_bottom = 0.90
	_frame.offset_left = 0
	_frame.offset_top = 0
	_frame.offset_right = 0
	_frame.offset_bottom = 0
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.88, UiPalette.BORDER_MAIN, 0)
	)
	add_child(_frame)

	var main_h := HBoxContainer.new()
	main_h.add_theme_constant_override("separation", 0)
	_frame.add_child(main_h)

	# 1. Rail vertical izquierdo icónico
	var rail_specs: Array[Dictionary] = []
	for t_idx: int in TAB_TITLES.size():
		rail_specs.append({"icon": TAB_ICONS[t_idx], "tooltip": TAB_TITLES[t_idx]})
	_rail_panel = UiIconRailPanel.new(rail_specs, 68.0, 50.0, true)
	_rail_panel.tab_selected.connect(_select_tab)
	main_h.add_child(_rail_panel)

	# 2. Área principal de ajustes
	var content_margin := MarginContainer.new()
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_theme_constant_override("margin_left", 22)
	content_margin.add_theme_constant_override("margin_top", 18)
	content_margin.add_theme_constant_override("margin_right", 22)
	content_margin.add_theme_constant_override("margin_bottom", 18)
	main_h.add_child(content_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	content_margin.add_child(root_v)

	# Cabecera compacta
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(top_bar)

	_section_icon = TextureRect.new()
	_section_icon.custom_minimum_size = Vector2(22.0, 22.0)
	_section_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_section_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_section_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_section_icon.modulate = UiPalette.HORROR_EMBER
	top_bar.add_child(_section_icon)

	_section_title_label = Label.new()
	_section_title_label.text = "VIDEO"
	_section_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section_title_label.add_theme_font_size_override("font_size", 20)
	_section_title_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_section_title_label)

	var close_btn: Button = UiChrome.make_close_button("Cerrar [ESC]", Vector2(32.0, 30.0))
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	root_v.add_child(UiChrome.make_divider_rule(0.35))

	# Páginas de pestañas (construidas por OptionsFormBuilder)
	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(stage)

	var form_builder := OptionsFormBuilder.new(_draft, _sync_callbacks, Callable(self, "_on_draft_modified"))
	_tab_pages.append(form_builder.build_video_tab(stage))
	_tab_pages.append(form_builder.build_audio_tab(stage))
	_tab_pages.append(form_builder.build_gameplay_tab(stage))
	_tab_pages.append(form_builder.build_controls_tab(stage))

	root_v.add_child(UiChrome.make_divider_rule(0.35))

	# Barra inferior con íconos y botones compactos
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 10)
	root_v.add_child(footer_row)

	_restore_btn = _make_action_button("POR DEFECTO", &"action_reset", false, 148.0)
	_restore_btn.tooltip_text = "Restaurar valores por defecto"
	_restore_btn.pressed.connect(_on_restore_defaults_pressed)
	footer_row.add_child(_restore_btn)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = UiPalette.STATUS_OK
	_status_label.visible = false
	footer_row.add_child(_status_label)

	var hints := UiChrome.make_footer_bar([
		{"key": "Q/E", "label": "Sección"},
		{"key": "ESC", "label": "Volver"},
	])
	hints.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer_row.add_child(hints)

	_apply_btn = _make_action_button("APLICAR", &"action_apply", true, 126.0)
	_apply_btn.pressed.connect(_on_apply_pressed)
	footer_row.add_child(_apply_btn)

	_back_btn = _make_action_button("CERRAR", &"action_back", false, 114.0)
	_back_btn.pressed.connect(func() -> void: close_requested.emit())
	footer_row.add_child(_back_btn)

	_restore_btn.focus_neighbor_right = _restore_btn.get_path_to(_apply_btn)
	_apply_btn.focus_neighbor_left = _apply_btn.get_path_to(_restore_btn)
	_apply_btn.focus_neighbor_right = _apply_btn.get_path_to(_back_btn)
	_back_btn.focus_neighbor_left = _back_btn.get_path_to(_apply_btn)

	_frame.add_child(UiCornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT))


func _make_action_button(
	label_txt: String,
	icon_id: StringName,
	is_accent: bool,
	min_w: float
) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.icon = UiIcons.get_icon(icon_id, 24)
	btn.expand_icon = false
	btn.custom_minimum_size = Vector2(min_w, 36.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	DarkThemeFactory.style_tactical_button(btn, is_accent)
	btn.add_theme_color_override("icon_normal_color", UiPalette.ICON_ACTIVE if is_accent else UiPalette.ICON_IDLE)
	btn.add_theme_color_override("icon_hover_color", UiPalette.ICON_ACTIVE)
	return btn


func _select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, maxi(0, _tab_pages.size() - 1))
	for i: int in _tab_pages.size():
		_tab_pages[i].visible = (i == _active_tab)
	if _rail_panel != null:
		_rail_panel.set_active_index(_active_tab)
	if _section_title_label != null and _active_tab >= 0 and _active_tab < TAB_TITLES.size():
		_section_title_label.text = TAB_TITLES[_active_tab]
	if _section_icon != null and _active_tab >= 0 and _active_tab < TAB_ICONS.size():
		_section_icon.texture = UiIcons.get_icon(TAB_ICONS[_active_tab], 40)


func _sync_controls_from_draft() -> void:
	for cb: Callable in _sync_callbacks:
		if cb.is_valid():
			cb.call()


func _on_draft_modified() -> void:
	if has_unsaved_changes():
		_show_status("Cambios sin aplicar", UiPalette.STATUS_WARN, 0.0)
	else:
		_clear_status()


func _on_apply_pressed() -> void:
	_committed = _draft.duplicate(true)
	_show_status("Ajustes aplicados", UiPalette.STATUS_OK, 2.5)
	settings_applied.emit(_draft.duplicate(true))


func _on_restore_defaults_pressed() -> void:
	# Mutar in-place preserva la referencia compartida con OptionsFormBuilder.
	_draft.clear()
	_draft.merge(GameSettings.DEFAULT_SETTINGS.duplicate(true), true)
	_committed = _draft.duplicate(true)
	_sync_controls_from_draft()
	_show_status("Valores restaurados", UiPalette.STATUS_OK, 2.5)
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
