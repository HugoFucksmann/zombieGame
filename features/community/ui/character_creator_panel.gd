class_name CharacterCreatorPanel
extends Control

## Pantalla PC unificada de selección de superviviente y tirada de atributos según `ProgressionConfigData`:
## - Todos los supervivientes disponibles parados en el claro nocturno; el seleccionado avanza al frente.
## - Nombre, aspecto, tirada de dados configurable y equipo inicial en una sola vista editorial sin cajas web.

signal character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary)
signal back_requested()

var _config: ProgressionConfigData
var _selected_skin_idx: int = 0
var _rolled_stats: Dictionary = {}

var _diorama: CampfireDiorama3D
var _left_margin: MarginContainer

var _name_input: LineEdit
var _skin_buttons: Array[Button] = []
var _skin_selected_label: Label

var _ranged_preview_icon: TextureRect
var _melee_preview_icon: TextureRect
var _stats_box: VBoxContainer
var _total_label: Label
var _roll_count: int = 0
var _roll_count_label: Label
var _confirm_btn: UiHorrorMenuButton
var _back_btn: UiHorrorMenuButton


func setup() -> void:
	_get_config()
	_build_ui()
	_reroll_stats()
	_refresh_skin_info()
	visibility_changed.connect(_on_visibility_changed)


func _get_config() -> ProgressionConfigData:
	if _config == null:
		_config = GameDataCatalog.load_progression_config()
	return _config


func get_content_panel() -> Control:
	return _left_margin


func _on_visibility_changed() -> void:
	if visible:
		_refresh_skin_info()
		if _confirm_btn != null:
			_confirm_btn.call_deferred("grab_focus")


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		back_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_R:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if not (focus_owner is LineEdit):
				_reroll_stats()
				get_viewport().set_input_as_handled()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 0. Fondo sólido obsidiana para impedir que se filtre la escena del juego detrás
	var solid_bg := ColorRect.new()
	solid_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	solid_bg.color = Color(0.010, 0.012, 0.016, 1.0)
	solid_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(solid_bg)

	# 1. Diorama 3D nocturno con todos los supervivientes en escena
	_diorama = CampfireDiorama3D.new()
	add_child(_diorama)

	# 2. Atmósfera fílmica + niebla + gradiente ahumado izquierdo
	add_child(UiChrome.make_menu_fog_layer(0.72, UiPalette.FOG_MIST_TINT, 0.56, 0.0, 0.14))

	var smoky_left := UiChrome.make_smoky_panel_layer(
		Color(0.018, 0.021, 0.028, 0.92),
		0.46,
		0.94,
		0.14
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.54
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# 3. Columna izquierda unificada (identidad + selección + dados configurables)
	_left_margin = MarginContainer.new()
	_left_margin.anchor_left = 0.0
	_left_margin.anchor_top = 0.0
	_left_margin.anchor_right = 0.45
	_left_margin.anchor_bottom = 1.0
	_left_margin.add_theme_constant_override("margin_left", 60)
	_left_margin.add_theme_constant_override("margin_top", 36)
	_left_margin.add_theme_constant_override("margin_right", 20)
	_left_margin.add_theme_constant_override("margin_bottom", 28)
	_left_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_margin.add_child(root_v)

	# Cabecera editorial
	root_v.add_child(
		UiChrome.make_menu_header("NUEVO SUPERVIVIENTE", "SELECCIÓN DE LÍDER Y ATRIBUTOS", UiPalette.ACCENT_CRIMSON, 32)
	)
	root_v.add_child(UiChrome.make_divider_rule(0.16, Color.WHITE))

	# Bloque 1: Nombre
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	root_v.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "NOMBRE"
	name_lbl.custom_minimum_size = Vector2(72.0, 0.0)
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiFonts.apply_header(name_lbl, 11)
	name_lbl.modulate = UiPalette.TEXT_SECTION
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.placeholder_text = "Nombre del superviviente..."
	_name_input.custom_minimum_size = Vector2(0.0, 34.0)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiFonts.apply_header(_name_input, 14)
	_style_flat_line_edit(_name_input)
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_confirm_pressed())
	name_row.add_child(_name_input)

	# Bloque 2: Selección de superviviente (todos parados en escena)
	var skin_hdr := HBoxContainer.new()
	skin_hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(skin_hdr)

	var skin_title := Label.new()
	skin_title.text = "SUPERVIVIENTE"
	UiFonts.apply_header(skin_title, 11)
	skin_title.modulate = UiPalette.TEXT_SECTION
	skin_hdr.add_child(skin_title)

	var skin_line := ColorRect.new()
	skin_line.color = UiPalette.SECTION_LINE
	skin_line.custom_minimum_size = Vector2(18.0, 1.0)
	skin_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skin_hdr.add_child(skin_line)

	_skin_selected_label = Label.new()
	_skin_selected_label.text = ""
	UiFonts.apply_header(_skin_selected_label, 11)
	_skin_selected_label.modulate = UiPalette.TEXT_SECONDARY
	skin_hdr.add_child(_skin_selected_label)

	var rand_skin_btn := UiChrome.make_icon_button(&"action_reset", "Elegir superviviente al azar", Vector2(26.0, 24.0), false)
	rand_skin_btn.pressed.connect(_pick_random_skin)
	skin_hdr.add_child(rand_skin_btn)

	var skin_grid := GridContainer.new()
	skin_grid.columns = 3
	skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_grid.add_theme_constant_override("h_separation", 6)
	skin_grid.add_theme_constant_override("v_separation", 4)
	root_v.add_child(skin_grid)

	_skin_buttons.clear()
	for i: int in GameDataCatalog.SURVIVOR_SKINS.size():
		var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[i]
		var s_id: StringName = skin_entry["id"] as StringName
		var s_idx: int = i
		var btn := Button.new()
		btn.text = str(skin_entry["label"]).to_upper()
		btn.icon = DarkThemeFactory.get_portrait_texture(s_id)
		btn.expand_icon = true
		btn.clip_text = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 36.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UiFonts.apply_header(btn, 12)
		btn.pressed.connect(func() -> void:
			_selected_skin_idx = s_idx
			_refresh_skin_info()
		)
		skin_grid.add_child(btn)
		_skin_buttons.append(btn)

	# Bloque 3: Tirada de atributos en la misma pantalla
	var cfg: ProgressionConfigData = _get_config()
	var formula_label: String = cfg.get_roll_formula_label()
	var roll_hdr := HBoxContainer.new()
	roll_hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(roll_hdr)

	var roll_title := Label.new()
	roll_title.text = "ATRIBUTOS %s" % formula_label
	UiFonts.apply_header(roll_title, 11)
	roll_title.modulate = UiPalette.TEXT_SECTION
	roll_hdr.add_child(roll_title)

	var roll_line := ColorRect.new()
	roll_line.color = UiPalette.SECTION_LINE
	roll_line.custom_minimum_size = Vector2(18.0, 1.0)
	roll_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roll_hdr.add_child(roll_line)

	_roll_count_label = Label.new()
	_roll_count_label.text = "#1"
	UiFonts.apply_numeric(_roll_count_label, 11)
	_roll_count_label.modulate = UiPalette.TEXT_MUTED
	roll_hdr.add_child(_roll_count_label)

	_total_label = Label.new()
	UiFonts.apply_header(_total_label, 12)
	roll_hdr.add_child(_total_label)

	var reroll_btn := UiChrome.make_icon_button(&"action_reset", "Volver a tirar dados %s [R]" % formula_label, Vector2(26.0, 24.0), false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_hdr.add_child(reroll_btn)

	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 3)
	root_v.add_child(_stats_box)

	# Tira compacta de equipo inicial
	var gear_row := HBoxContainer.new()
	gear_row.add_theme_constant_override("separation", 8)
	root_v.add_child(gear_row)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(28.0, 20.0)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ranged_preview_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_row.add_child(_ranged_preview_icon)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_preview_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_row.add_child(_melee_preview_icon)

	var kit_lbl := Label.new()
	kit_lbl.text = "Pistola 9mm · Cuchillo · 45 balas · 2 vendas · 1 analgésico"
	kit_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kit_lbl.clip_text = true
	kit_lbl.add_theme_font_override("font", UiFonts.get_body_font())
	kit_lbl.add_theme_font_size_override("font_size", 11)
	kit_lbl.modulate = UiPalette.TEXT_SECONDARY
	gear_row.add_child(kit_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(spacer)

	# Acciones principales
	var actions_v := VBoxContainer.new()
	actions_v.add_theme_constant_override("separation", 4)
	root_v.add_child(actions_v)

	_confirm_btn = UiHorrorMenuButton.new("ENTRAR A LA ZONA", &"action_continue", true, "ENTER", 46.0)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	actions_v.add_child(_confirm_btn)

	_back_btn = UiHorrorMenuButton.new("VOLVER", &"action_back", false, "ESC", 40.0)
	_back_btn.pressed.connect(func() -> void: back_requested.emit())
	actions_v.add_child(_back_btn)

	UiChrome.wire_vertical_focus([_confirm_btn, _back_btn])

	root_v.add_child(UiChrome.make_left_footer_bar([
		{"key": "R", "label": "Tirar dados"},
		{"key": "Enter", "label": "Entrar"},
		{"key": "ESC", "label": "Volver"},
	]))


func _style_flat_line_edit(le: LineEdit) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = UiPalette.ROW_IDLE_BG
	norm.border_color = Color(1.0, 1.0, 1.0, 0.14)
	norm.border_width_left = 2
	norm.border_width_bottom = 1
	norm.set_corner_radius_all(0)
	norm.content_margin_left = 12.0
	norm.content_margin_right = 12.0
	norm.content_margin_top = 4.0
	norm.content_margin_bottom = 4.0
	var foc := norm.duplicate() as StyleBoxFlat
	foc.bg_color = UiPalette.ROW_HOT_BG
	foc.border_color = UiPalette.ACCENT_CRIMSON
	foc.border_width_left = 3
	le.add_theme_stylebox_override("normal", norm)
	le.add_theme_stylebox_override("focus", foc)


func _make_flat_row_style(accent_left: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiPalette.ROW_IDLE_BG
	sb.border_color = UiPalette.ACCENT_CRIMSON if accent_left else Color(1.0, 1.0, 1.0, 0.08)
	sb.border_width_left = 3 if accent_left else 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 5.0
	return sb


func _style_skin_row_button(btn: Button, is_selected: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.145, 0.045, 0.052, 0.88) if is_selected else UiPalette.ROW_IDLE_BG
	norm.border_color = UiPalette.ACCENT_CRIMSON if is_selected else Color(1.0, 1.0, 1.0, 0.07)
	norm.border_width_left = 3 if is_selected else 0
	norm.border_width_bottom = 1
	norm.set_corner_radius_all(0)
	norm.content_margin_left = 8.0
	norm.content_margin_top = 3.0
	norm.content_margin_right = 6.0
	norm.content_margin_bottom = 3.0
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = UiPalette.ROW_HOT_BG
	hov.border_color = UiPalette.ACCENT_CRIMSON if is_selected else Color(1.0, 1.0, 1.0, 0.24)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", UiPalette.TEXT_TITLE if is_selected else UiPalette.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)


func _reroll_stats() -> void:
	var cfg: ProgressionConfigData = _get_config()
	_roll_count += 1
	if _roll_count_label != null:
		_roll_count_label.text = "#%d" % _roll_count
	_rolled_stats = StatUpgradeLogic.roll_all_stats(null, cfg)
	var total: int = 0
	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		total += int(_rolled_stats[k])

	for c: Node in _stats_box.get_children():
		c.queue_free()

	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		var val: int = int(_rolled_stats[k])
		var is_high: bool = val >= cfg.stat_roll_high_threshold
		var is_low: bool = val <= cfg.stat_roll_low_threshold
		var row_wrap := PanelContainer.new()
		row_wrap.add_theme_stylebox_override("panel", _make_flat_row_style(is_high))
		_stats_box.add_child(row_wrap)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_wrap.add_child(row)

		var lbl := Label.new()
		lbl.text = StatDefinitionData.get_stat_label(k)
		lbl.custom_minimum_size = Vector2(138.0, 0.0)
		lbl.add_theme_font_override("font", UiFonts.get_body_font())
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar_col := Color(0.52, 0.58, 0.64, 0.92)
		var num_col := UiPalette.TEXT_TITLE
		if is_high:
			bar_col = UiPalette.ACCENT_CRIMSON
			num_col = UiPalette.TEXT_TITLE
		elif is_low:
			bar_col = Color(0.56, 0.30, 0.30, 0.88)
			num_col = Color(0.86, 0.54, 0.52, 1.0)

		var bar := UiSegmentedStatBar.new(float(cfg.stat_roll_min), float(cfg.stat_roll_max), float(val), bar_col, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 8.0)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(28.0, 0.0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UiFonts.apply_numeric(num, 13)
		num.modulate = num_col
		row.add_child(num)

	var tier_tag: String = cfg.get_roll_tier_id(total)
	var tier_col := UiPalette.TEXT_PRIMARY
	if total >= cfg.stat_roll_tier_elite_total:
		tier_col = UiPalette.ACCENT_CRIMSON
	elif total >= cfg.stat_roll_tier_veteran_total:
		tier_col = UiPalette.STATUS_OK
	_total_label.text = "%d · %s" % [total, tier_tag]
	_total_label.modulate = tier_col


func _pick_random_skin() -> void:
	if GameDataCatalog.SURVIVOR_SKINS.is_empty():
		return
	var next_idx: int = randi() % GameDataCatalog.SURVIVOR_SKINS.size()
	if GameDataCatalog.SURVIVOR_SKINS.size() > 1 and next_idx == _selected_skin_idx:
		next_idx = (next_idx + 1) % GameDataCatalog.SURVIVOR_SKINS.size()
	_selected_skin_idx = next_idx
	_refresh_skin_info()


func _refresh_skin_info() -> void:
	if GameDataCatalog.SURVIVOR_SKINS.is_empty():
		return
	for i: int in _skin_buttons.size():
		_style_skin_row_button(_skin_buttons[i], i == _selected_skin_idx)

	var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]
	var skin_id: StringName = skin_entry["id"] as StringName
	if _skin_selected_label != null:
		_skin_selected_label.text = str(skin_entry["label"]).to_upper()

	var ranged_id: StringName = GameDataCatalog.STARTER_RANGED_ID
	var melee_id: StringName = GameDataCatalog.STARTER_MELEE_ID
	if _ranged_preview_icon != null:
		_ranged_preview_icon.texture = DarkThemeFactory.get_weapon_icon(ranged_id)
		_ranged_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(ranged_id)
	if _melee_preview_icon != null:
		_melee_preview_icon.texture = DarkThemeFactory.get_weapon_icon(melee_id)
		_melee_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(melee_id)

	if _diorama != null:
		_diorama.sync_creation_lineup(GameDataCatalog.SURVIVOR_SKINS, skin_id, ranged_id, melee_id)


func _get_sanitized_name() -> String:
	if _name_input == null:
		return "Superviviente"
	var final_name: String = _name_input.text.strip_edges()
	return final_name if not final_name.is_empty() else "Superviviente"


func _on_confirm_pressed() -> void:
	var skin_id: StringName = GameDataCatalog.DEFAULT_SKIN_ID
	if _selected_skin_idx >= 0 and _selected_skin_idx < GameDataCatalog.SURVIVOR_SKINS.size():
		skin_id = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]["id"] as StringName
	character_confirmed.emit(_get_sanitized_name(), skin_id, _rolled_stats.duplicate())
