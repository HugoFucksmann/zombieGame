class_name GameOverPanel
extends Control

## Pantalla modal horror AA de fin de partida cuando toda la comunidad muere permanentemente.
## Ofrece cargar el último guardado válido o volver al menú principal junto al resumen de la partida.
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal load_save_requested()
signal main_menu_requested()

var _card: PanelContainer
var _load_error_label: Label
var _load_last_btn: UiHorrorMenuButton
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
		UiChrome.animate_panel_enter(self, _card, 0.22)
		_rewire_focus()
		_focus_primary_action()


func _rewire_focus() -> void:
	UiChrome.wire_vertical_focus([_load_last_btn, _main_menu_btn])


func _focus_primary_action() -> void:
	if not is_inside_tree() or not visible:
		return
	if _load_last_btn != null and _load_last_btn.visible and not _load_last_btn.disabled:
		_load_last_btn.call_deferred("grab_focus")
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

	# Viñeta carmesí intensa + niebla + grano
	add_child(UiChrome.make_horror_atmosphere_layer(0.76, 0.88))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(430.0, 0.0)
	_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.86, Color(0.68, 0.20, 0.18, 0.72), 26)
	)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_card.add_child(vbox)

	var skull := TextureRect.new()
	skull.texture = UiIcons.get_icon(&"skull_danger", 64)
	skull.custom_minimum_size = Vector2(52.0, 52.0)
	skull.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skull.modulate = UiPalette.HORROR_BLOOD
	vbox.add_child(skull)

	var title := Label.new()
	title.text = "COMUNIDAD EXTINTA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = UiPalette.STATUS_DANGER
	DarkThemeFactory.apply_text_outline(title, 2)
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "No quedan supervivientes con vida."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.modulate = UiPalette.TEXT_SECONDARY
	vbox.add_child(sub)

	vbox.add_child(UiChrome.make_divider_rule(0.45, Color(0.76, 0.22, 0.20, 1.0)))

	var summary_panel := PanelContainer.new()
	summary_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_recessed_panel_style(12)
	)
	vbox.add_child(summary_panel)

	var summary_grid := GridContainer.new()
	summary_grid.columns = 2
	summary_grid.add_theme_constant_override("h_separation", 16)
	summary_grid.add_theme_constant_override("v_separation", 8)
	summary_panel.add_child(summary_grid)

	_days_val_lbl = _add_stat_cell(summary_grid, "DÍAS SOBREVIVIDOS", "Día 1")
	_time_val_lbl = _add_stat_cell(summary_grid, "TIEMPO EN CAMPO", "00:00")
	_kills_val_lbl = _add_stat_cell(summary_grid, "INFECTADOS ABATIDOS", "0")
	_lost_val_lbl = _add_stat_cell(summary_grid, "SUPERVIVIENTES CAÍDOS", "0")

	_load_error_label = Label.new()
	_load_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_load_error_label.add_theme_font_size_override("font_size", 11)
	_load_error_label.modulate = UiPalette.STATUS_DANGER
	_load_error_label.visible = false
	vbox.add_child(_load_error_label)

	_load_last_btn = UiHorrorMenuButton.new("CARGAR ÚLTIMO GUARDADO", &"action_load", true, "F9", 46.0)
	_load_last_btn.visible = false
	_load_last_btn.pressed.connect(func() -> void: load_save_requested.emit())
	vbox.add_child(_load_last_btn)

	_main_menu_btn = UiHorrorMenuButton.new("VOLVER AL MENÚ PRINCIPAL", &"action_home", true, "", 46.0)
	_main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	vbox.add_child(_main_menu_btn)

	var footer := UiChrome.make_footer_bar([
		{"key": "↑/↓", "label": "Navegar"},
		{"key": "Enter / Clic", "label": "Confirmar"},
	])
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(footer)

	_card.add_child(UiCornerReticleFrame.new(12.0, Color(0.86, 0.32, 0.30, 0.68)))


func _add_stat_cell(grid: GridContainer, label_txt: String, default_val: String) -> Label:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 2)
	grid.add_child(cell)

	var cap := Label.new()
	cap.text = label_txt
	cap.add_theme_font_size_override("font_size", 10)
	cap.modulate = UiPalette.TEXT_MUTED
	cell.add_child(cap)

	var val := Label.new()
	val.text = default_val
	val.add_theme_font_size_override("font_size", 14)
	val.modulate = UiPalette.TEXT_TITLE
	cell.add_child(val)
	return val


func set_run_summary(days: int, playtime_sec: float, zombies_killed: int, survivors_lost: int) -> void:
	if _days_val_lbl != null:
		_days_val_lbl.text = "Día %d" % maxi(1, days)
	if _time_val_lbl != null:
		_time_val_lbl.text = UiChrome.format_duration(playtime_sec)
	if _kills_val_lbl != null:
		_kills_val_lbl.text = str(maxi(0, zombies_killed))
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


func set_load_available(available: bool) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = available
		_load_last_btn.disabled = false
		_load_last_btn.set_label_text("CARGAR ÚLTIMO GUARDADO")
		_load_last_btn.set_primary(available)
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
	if _main_menu_btn != null:
		_main_menu_btn.set_primary(true)
	show_load_error(error_text)
	_rewire_focus()
	_focus_primary_action()
