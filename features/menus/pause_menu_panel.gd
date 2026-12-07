class_name PauseMenuPanel
extends Control

## Pantalla PC minimalista de pausa real (`MenuRouter.WindowKind.PAUSE_MODAL`).
## Niebla densa sobre el combate pausado, columna izquierda limpia y atajos directos.

signal resume_requested()
signal quick_save_requested()
signal quick_load_requested()
signal save_slots_requested()
signal load_slots_requested()
signal options_requested()
signal restart_requested()
signal main_menu_requested()
signal quit_requested()

var _resume_btn: UiHorrorMenuButton
var _save_btn: UiHorrorMenuButton
var _load_btn: UiHorrorMenuButton
var _save_slots_btn: UiHorrorMenuButton
var _load_slots_btn: UiHorrorMenuButton
var _options_btn: UiHorrorMenuButton
var _restart_btn: UiHorrorMenuButton
var _main_menu_btn: UiHorrorMenuButton
var _quit_btn: UiHorrorMenuButton
var _save_chip: HBoxContainer
var _save_dot: ColorRect
var _save_info_label: Label
var _status_label: Label
var _status_timer: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _process(delta: float) -> void:
	if _status_timer <= 0.0:
		return
	_status_timer -= delta
	if _status_timer <= 0.0 and _status_label != null:
		_status_label.visible = false


func focus_default() -> void:
	if is_inside_tree() and visible and _resume_btn != null:
		_resume_btn.call_deferred("grab_focus")


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree():
		UiChrome.animate_panel_enter(self, null, 0.14)
		_rewire_focus()
		focus_default()


func _rewire_focus() -> void:
	UiChrome.wire_vertical_focus([
		_resume_btn,
		_save_btn,
		_load_btn,
		_save_slots_btn,
		_load_slots_btn,
		_options_btn,
		_restart_btn,
		_main_menu_btn,
		_quit_btn,
	])


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.008, 0.011, 0.016, 0.54)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	add_child(UiChrome.make_menu_fog_layer(1.10, UiPalette.FOG_MIST_TINT, 0.78, 0.04, 0.46))

	var smoky_left: ColorRect = UiChrome.make_smoky_panel_layer(
		Color(0.018, 0.021, 0.028, 0.88),
		0.30,
		0.92,
		0.14
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.44
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.40
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 32)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_v)

	# Cabecera limpia estilo PC
	root_v.add_child(
		UiChrome.make_menu_header("PAUSA", "SIMULACIÓN DETENIDA", UiPalette.ACCENT_CRIMSON, 36)
	)

	var top_sp := Control.new()
	top_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_sp.size_flags_stretch_ratio = 0.30
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_sp)

	var nav_v := VBoxContainer.new()
	nav_v.custom_minimum_size = Vector2(320.0, 0.0)
	nav_v.add_theme_constant_override("separation", 3)
	root_v.add_child(nav_v)

	_resume_btn = UiHorrorMenuButton.new("REANUDAR", &"action_continue", true, "ESC", 46.0)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	nav_v.add_child(_resume_btn)

	_save_btn = UiHorrorMenuButton.new("GUARDADO RÁPIDO", &"action_save", false, "F5", 38.0)
	_save_btn.pressed.connect(func() -> void: quick_save_requested.emit())
	nav_v.add_child(_save_btn)

	_load_btn = UiHorrorMenuButton.new("CARGA RÁPIDA", &"action_load", false, "F9", 38.0)
	_load_btn.pressed.connect(func() -> void: quick_load_requested.emit())
	nav_v.add_child(_load_btn)

	_save_slots_btn = UiHorrorMenuButton.new("GUARDAR PARTIDA...", &"action_save", false, "", 38.0)
	_save_slots_btn.pressed.connect(func() -> void: save_slots_requested.emit())
	nav_v.add_child(_save_slots_btn)

	_load_slots_btn = UiHorrorMenuButton.new("CARGAR PARTIDA...", &"action_load", false, "", 38.0)
	_load_slots_btn.pressed.connect(func() -> void: load_slots_requested.emit())
	nav_v.add_child(_load_slots_btn)

	_save_chip = HBoxContainer.new()
	_save_chip.add_theme_constant_override("separation", 8)
	_save_chip.visible = false
	_save_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_v.add_child(_save_chip)

	var chip_pad := Control.new()
	chip_pad.custom_minimum_size = Vector2(14.0, 1.0)
	chip_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(chip_pad)

	_save_dot = ColorRect.new()
	_save_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_save_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_dot.color = UiPalette.STATUS_OK
	_save_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(_save_dot)

	_save_info_label = Label.new()
	_save_info_label.add_theme_font_override("font", UiFonts.get_body_font())
	_save_info_label.add_theme_font_size_override("font_size", 11)
	_save_info_label.modulate = UiPalette.TEXT_SECONDARY
	_save_chip.add_child(_save_info_label)

	_options_btn = UiHorrorMenuButton.new("OPCIONES", &"action_options", false, "", 38.0)
	_options_btn.pressed.connect(func() -> void: options_requested.emit())
	nav_v.add_child(_options_btn)

	nav_v.add_child(UiChrome.make_divider_rule(0.18, Color.WHITE))

	_restart_btn = UiHorrorMenuButton.new("REINICIAR", &"action_restart", false, "", 38.0)
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	nav_v.add_child(_restart_btn)

	_main_menu_btn = UiHorrorMenuButton.new("MENÚ PRINCIPAL", &"action_home", false, "", 38.0)
	_main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	nav_v.add_child(_main_menu_btn)

	_quit_btn = UiHorrorMenuButton.new("SALIR", &"action_quit", false, "", 38.0)
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	nav_v.add_child(_quit_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_override("font", UiFonts.get_header_font())
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.modulate = UiPalette.STATUS_OK
	_status_label.visible = false
	nav_v.add_child(_status_label)

	var bot_sp := Control.new()
	bot_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bot_sp)

	root_v.add_child(UiChrome.make_left_footer_bar([
		{"key": "↑/↓", "label": "Navegar"},
		{"key": "Enter", "label": "Elegir"},
		{"key": "ESC", "label": "Reanudar"},
	]))


func set_load_available(available: bool, note_text: String = "", summary_text: String = "", has_any_save: bool = false) -> void:
	if _load_btn != null:
		_load_btn.disabled = not available
	if _load_slots_btn != null:
		_load_slots_btn.disabled = not (available or has_any_save)
	if _save_chip != null and _save_info_label != null and _save_dot != null:
		var clean_sum: String = summary_text.strip_edges()
		_save_chip.visible = not clean_sum.is_empty()
		_save_dot.color = UiPalette.STATUS_OK if available else UiPalette.TEXT_MUTED
		_save_info_label.text = clean_sum
		_save_info_label.modulate = UiPalette.TEXT_SECONDARY if available else UiPalette.TEXT_MUTED
	if _status_label != null:
		var clean: String = note_text.strip_edges()
		_status_label.modulate = UiPalette.STATUS_OK
		_status_label.text = clean
		_status_label.visible = not clean.is_empty()
		_status_timer = 3.2 if not clean.is_empty() else 0.0
	_rewire_focus()


func show_load_error(error_text: String) -> void:
	if _status_label == null:
		return
	var clean: String = error_text.strip_edges()
	_status_label.modulate = UiPalette.STATUS_DANGER
	_status_label.text = clean
	_status_label.visible = not clean.is_empty()
	_status_timer = 4.0 if not clean.is_empty() else 0.0
