class_name GameOverPanel
extends Control

## Pantalla PC dark horror de fin de partida cuando toda la comunidad muere permanentemente.
## Layout editorial asimétrico con telemetría post-mortem sin cajas, niebla carmesí y acciones directas.
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal load_save_requested()
signal load_slots_requested()
signal main_menu_requested()

var _content_box: VBoxContainer
var _load_error_label: Label
var _load_last_btn: UiHorrorMenuButton
var _load_slots_btn: UiHorrorMenuButton
var _main_menu_btn: UiHorrorMenuButton
var _days_val_lbl: Label
var _time_val_lbl: Label
var _kills_val_lbl: Label
var _lost_val_lbl: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		UiChrome.animate_panel_enter(self, _content_box, 0.24)
		_rewire_focus()
		_focus_primary_action()


func _rewire_focus() -> void:
	UiChrome.wire_vertical_focus([_load_last_btn, _load_slots_btn, _main_menu_btn])


func focus_default() -> void:
	_focus_primary_action()


func _focus_primary_action() -> void:
	if not is_inside_tree() or not visible:
		return
	if _load_last_btn != null and _load_last_btn.visible and not _load_last_btn.disabled:
		_load_last_btn.call_deferred("grab_focus")
	elif _load_slots_btn != null and _load_slots_btn.visible and not _load_slots_btn.disabled:
		_load_slots_btn.call_deferred("grab_focus")
	elif _main_menu_btn != null:
		_main_menu_btn.call_deferred("grab_focus")


func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_screen_backdrop_style(UiPalette.BG_CRIMSON_TOP, UiPalette.BG_CRIMSON_EDGE)
	)
	add_child(bg)

	# Niebla densa con tinte carmesí y viñeta profunda
	add_child(UiChrome.make_menu_fog_layer(1.25, UiPalette.FOG_MIST_TINT, 0.88, 0.86, 0.70))

	# Gradiente ahumado lateral izquierdo para anclar la lectura
	var smoky_left: ColorRect = UiChrome.make_smoky_panel_layer(
		Color(0.018, 0.012, 0.014, 0.82),
		0.38,
		0.94,
		0.12
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.62
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.56
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 84)
	margin.add_theme_constant_override("margin_top", 68)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_bottom", 40)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 20)
	_content_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_content_box)

	# Cabecera dramática de extinción
	_content_box.add_child(
		UiChrome.make_menu_header("COMUNIDAD EXTINTA", "NO QUEDAN SUPERVIVIENTES CON VIDA", UiPalette.ACCENT_CRIMSON, 42)
	)

	var top_sp := Control.new()
	top_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_sp.size_flags_stretch_ratio = 0.30
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_box.add_child(top_sp)

	# Subtítulo de sección de telemetría sin cajas
	_content_box.add_child(UiChrome.make_section_header("REGISTRO DE BAJAS", "PERMADEATH", 11))

	# Tira de estadísticas abierta con divisores finos (sin PanelContainer web)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 24)
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_box.add_child(stats_row)

	_days_val_lbl = _add_stat_cell(stats_row, "DÍAS", "Día 1")
	_add_vertical_hairline(stats_row)
	_time_val_lbl = _add_stat_cell(stats_row, "TIEMPO EN CAMPO", "00:00")
	_add_vertical_hairline(stats_row)
	_kills_val_lbl = _add_stat_cell(stats_row, "INFECTADOS ABATIDOS", "0")
	_add_vertical_hairline(stats_row)
	_lost_val_lbl = _add_stat_cell(stats_row, "CAÍDOS", "0")

	_content_box.add_child(UiChrome.make_divider_rule(0.22, UiPalette.ACCENT_CRIMSON))

	_load_error_label = Label.new()
	_load_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_load_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_load_error_label.add_theme_font_override("font", UiFonts.get_body_font())
	_load_error_label.add_theme_font_size_override("font_size", 12)
	_load_error_label.modulate = UiPalette.STATUS_DANGER
	_load_error_label.visible = false
	_content_box.add_child(_load_error_label)

	var actions_v := VBoxContainer.new()
	actions_v.custom_minimum_size = Vector2(360.0, 0.0)
	actions_v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	actions_v.add_theme_constant_override("separation", 4)
	_content_box.add_child(actions_v)

	_load_last_btn = UiHorrorMenuButton.new("CARGAR ÚLTIMO GUARDADO", &"action_load", true, "F9", 48.0)
	_load_last_btn.visible = false
	_load_last_btn.pressed.connect(func() -> void: load_save_requested.emit())
	actions_v.add_child(_load_last_btn)

	_load_slots_btn = UiHorrorMenuButton.new("CARGAR OTRA PARTIDA...", &"action_load", false, "", 42.0)
	_load_slots_btn.visible = false
	_load_slots_btn.pressed.connect(func() -> void: load_slots_requested.emit())
	actions_v.add_child(_load_slots_btn)

	_main_menu_btn = UiHorrorMenuButton.new("VOLVER AL MENÚ PRINCIPAL", &"action_home", true, "", 48.0)
	_main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	actions_v.add_child(_main_menu_btn)

	var bot_sp := Control.new()
	bot_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_box.add_child(bot_sp)

	_content_box.add_child(UiChrome.make_left_footer_bar([
		{"key": "↑/↓", "label": "Navegar"},
		{"key": "Enter / Clic", "label": "Confirmar"},
	]))


func _add_vertical_hairline(parent: HBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.10)
	line.custom_minimum_size = Vector2(1.0, 36.0)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


func _add_stat_cell(parent: HBoxContainer, label_txt: String, default_val: String) -> Label:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 4)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cell)

	var cap := Label.new()
	cap.text = label_txt
	UiFonts.apply_header(cap, 10)
	cap.modulate = UiPalette.TEXT_MUTED
	cell.add_child(cap)

	var val := Label.new()
	val.text = default_val
	UiFonts.apply_numeric(val, 26)
	val.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(val, 2)
	cell.add_child(val)
	return val


func set_run_summary(days: int, playtime_sec: float, mutants_killed: int, survivors_lost: int) -> void:
	if _days_val_lbl != null:
		_days_val_lbl.text = "Día %d" % maxi(1, days)
	if _time_val_lbl != null:
		_time_val_lbl.text = UiChrome.format_duration(playtime_sec)
	if _kills_val_lbl != null:
		_kills_val_lbl.text = str(maxi(0, mutants_killed))
	if _lost_val_lbl != null:
		_lost_val_lbl.text = str(maxi(0, survivors_lost))


func show_load_error(message: String) -> void:
	if _load_error_label == null:
		return
	var clean: String = message.strip_edges()
	_load_error_label.text = clean
	_load_error_label.visible = not clean.is_empty()


func clear_load_error() -> void:
	show_load_error("")


func set_load_available(available: bool, slot_label: String = "", has_multiple_saves: bool = false) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = available
		_load_last_btn.disabled = false
		var suffix: String = " (%s)" % slot_label if not slot_label.strip_edges().is_empty() else ""
		_load_last_btn.set_label_text("CARGAR ÚLTIMO GUARDADO" + suffix)
		_load_last_btn.set_primary(available)
	if _load_slots_btn != null:
		_load_slots_btn.visible = available and has_multiple_saves
		_load_slots_btn.disabled = not (available and has_multiple_saves)
	if _main_menu_btn != null:
		_main_menu_btn.set_primary(not available)
	if available:
		clear_load_error()
	_rewire_focus()
	_focus_primary_action()


func set_load_incompatible(error_text: String) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = true
		_load_last_btn.disabled = true
		_load_last_btn.set_label_text("GUARDADO INCOMPATIBLE")
		_load_last_btn.set_primary(false)
	if _load_slots_btn != null:
		_load_slots_btn.visible = false
	if _main_menu_btn != null:
		_main_menu_btn.set_primary(true)
	show_load_error(error_text)
	_rewire_focus()
	_focus_primary_action()
