class_name CharacterCreatorPanel
extends Control

## Pantalla horror AA de creación del personaje principal:
## - Diorama 3D nocturno de fogata mostrando en vivo el aspecto elegido y el kit inicial común.
## - Panel izquierdo ahumado con selector opcional de aspecto, tirada 4d6 y acciones directas.

signal character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary)
signal back_requested()

var _selected_skin_idx: int = 0
var _rolled_stats: Dictionary = {}

var _diorama: CampfireDiorama3D
var _name_input: LineEdit
var _skin_buttons: Array[Button] = []
var _ranged_preview_icon: TextureRect
var _melee_preview_icon: TextureRect
var _kit_summary_label: Label
var _stats_box: VBoxContainer
var _total_label: Label
var _roll_count: int = 0
var _roll_count_label: Label


func setup() -> void:
	_build_ui()
	_reroll_stats()
	_refresh_skin_info()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Diorama 3D nocturno a pantalla completa
	_diorama = CampfireDiorama3D.new()
	add_child(_diorama)

	# 2. Capa atmosférica horror + panel izquierdo ahumado
	add_child(UiChrome.make_horror_atmosphere_layer(0.52, 0.0))

	var smoky_left := UiChrome.make_smoky_panel_layer(
		Color(0.032, 0.044, 0.056, 0.94),
		0.56,
		0.98,
		0.15
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.62
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# 3. Columna de creación a la izquierda
	var left_margin := MarginContainer.new()
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 0.52
	left_margin.anchor_bottom = 1.0
	left_margin.add_theme_constant_override("margin_left", 44)
	left_margin.add_theme_constant_override("margin_top", 28)
	left_margin.add_theme_constant_override("margin_right", 20)
	left_margin.add_theme_constant_override("margin_bottom", 24)
	add_child(left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	left_margin.add_child(root_v)

	# Cabecera mínima
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.HORROR_EMBER
	accent_bar.custom_minimum_size = Vector2(3.0, 34.0)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent_bar)

	var title := Label.new()
	title.text = "NUEVO SUPERVIVIENTE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	header.add_child(title)

	# Nombre + armas iniciales compactas
	var identity_row := HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 8)
	root_v.add_child(identity_row)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.placeholder_text = "Nombre del superviviente..."
	_name_input.custom_minimum_size = Vector2(0.0, 36.0)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_confirm_pressed())
	identity_row.add_child(_name_input)

	var ranged_slot := PanelContainer.new()
	ranged_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.45, 0.42, 4))
	identity_row.add_child(ranged_slot)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(34.0, 28.0)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ranged_slot.add_child(_ranged_preview_icon)

	var melee_slot := PanelContainer.new()
	melee_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.45, 0.42, 4))
	identity_row.add_child(melee_slot)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(28.0, 28.0)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	melee_slot.add_child(_melee_preview_icon)

	# Selector opcional de aspecto cosmético (reutiliza los 6 retratos y tintes)
	var skin_hdr := HBoxContainer.new()
	skin_hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(skin_hdr)

	var skin_title := Label.new()
	skin_title.text = "ASPECTO (OPCIONAL)"
	skin_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_title.add_theme_font_size_override("font_size", 11)
	skin_title.modulate = UiPalette.TEXT_SECTION
	skin_hdr.add_child(skin_title)

	var rand_skin_btn := UiChrome.make_icon_button(&"action_reset", "Elegir aspecto al azar", Vector2(28.0, 26.0), false)
	rand_skin_btn.pressed.connect(_pick_random_skin)
	skin_hdr.add_child(rand_skin_btn)

	var skin_grid := GridContainer.new()
	skin_grid.columns = 3
	skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_grid.add_theme_constant_override("h_separation", 6)
	skin_grid.add_theme_constant_override("v_separation", 6)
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
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void:
			_selected_skin_idx = s_idx
			_refresh_skin_info()
		)
		skin_grid.add_child(btn)
		_skin_buttons.append(btn)

	_kit_summary_label = Label.new()
	_kit_summary_label.text = "Kit inicial común: Pistola 9mm · Cuchillo · 45 balas · 2 vendas · 1 analgésico"
	_kit_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kit_summary_label.add_theme_font_size_override("font_size", 11)
	_kit_summary_label.modulate = UiPalette.TEXT_SECONDARY
	root_v.add_child(_kit_summary_label)

	# Tarjeta compacta de atributos 4d6
	var stats_card := PanelContainer.new()
	stats_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 12)
	)
	root_v.add_child(stats_card)

	var stats_v := VBoxContainer.new()
	stats_v.add_theme_constant_override("separation", 8)
	stats_card.add_child(stats_v)

	var roll_hdr := HBoxContainer.new()
	roll_hdr.add_theme_constant_override("separation", 8)
	stats_v.add_child(roll_hdr)

	var roll_title := Label.new()
	roll_title.text = "ATRIBUTOS 4d6"
	roll_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_title.add_theme_font_size_override("font_size", 12)
	roll_title.modulate = UiPalette.TEXT_SECTION
	roll_hdr.add_child(roll_title)

	_roll_count_label = Label.new()
	_roll_count_label.text = "#1"
	_roll_count_label.add_theme_font_size_override("font_size", 11)
	_roll_count_label.modulate = UiPalette.TEXT_MUTED
	roll_hdr.add_child(_roll_count_label)

	_total_label = Label.new()
	_total_label.add_theme_font_size_override("font_size", 12)
	roll_hdr.add_child(_total_label)

	var reroll_btn := UiChrome.make_icon_button(&"action_reset", "Volver a tirar dados 4d6", Vector2(30.0, 28.0), false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_hdr.add_child(reroll_btn)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 8)
	stats_v.add_child(_stats_box)

	# Botonera inferior
	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 10)
	root_v.add_child(cta_row)

	var back_btn := UiChrome.HorrorMenuButton.new("VOLVER", &"action_back", false, "ESC", 44.0)
	back_btn.custom_minimum_size = Vector2(160.0, 44.0)
	back_btn.pressed.connect(func() -> void: back_requested.emit())
	cta_row.add_child(back_btn)

	var confirm_btn := UiChrome.HorrorMenuButton.new("ENTRAR A LA ZONA", &"action_continue", true, "ENTER", 46.0)
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cta_row.add_child(confirm_btn)


func _reroll_stats() -> void:
	_roll_count += 1
	if _roll_count_label != null:
		_roll_count_label.text = "#%d" % _roll_count
	_rolled_stats = StatDefinitionData.roll_all_4d6()
	var total: int = 0
	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		total += int(_rolled_stats[k])

	for c: Node in _stats_box.get_children():
		c.queue_free()

	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		var val: int = int(_rolled_stats[k])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.text = StatDefinitionData.get_stat_label(k)
		lbl.custom_minimum_size = Vector2(142.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar_col := Color(0.46, 0.58, 0.38, 0.96)
		var num_col := UiPalette.TEXT_TITLE
		if val >= 15:
			bar_col = UiPalette.HORROR_EMBER
			num_col = Color(0.98, 0.86, 0.45, 1.0)
		elif val <= 9:
			bar_col = UiPalette.STATUS_DANGER
			num_col = Color(0.90, 0.55, 0.52, 1.0)

		var bar := UiChrome.SegmentedStatBar.new(3.0, 18.0, float(val), bar_col, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 12.0)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(28.0, 0.0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.add_theme_font_size_override("font_size", 13)
		num.modulate = num_col
		row.add_child(num)

	var tier_tag: String = "Superviviente"
	var tier_col := UiPalette.TEXT_PRIMARY
	if total >= 82:
		tier_tag = "Élite"
		tier_col = Color(0.98, 0.84, 0.40, 1.0)
	elif total >= 74:
		tier_tag = "Veterano"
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
		DarkThemeFactory.style_tactical_button(_skin_buttons[i], i == _selected_skin_idx)

	var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]
	var skin_id: StringName = skin_entry["id"] as StringName
	var ranged_id: StringName = GameDataCatalog.STARTER_RANGED_ID
	var melee_id: StringName = GameDataCatalog.STARTER_MELEE_ID
	_ranged_preview_icon.texture = DarkThemeFactory.get_weapon_icon(ranged_id)
	_ranged_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(ranged_id)
	_melee_preview_icon.texture = DarkThemeFactory.get_weapon_icon(melee_id)
	_melee_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(melee_id)

	if _diorama != null:
		var tint_col: Color = GameDataCatalog.get_skin_tint(skin_id)
		_diorama.show_single_preview(tint_col, {}, ranged_id, melee_id)


func _on_confirm_pressed() -> void:
	var skin_id: StringName = GameDataCatalog.DEFAULT_SKIN_ID
	if _selected_skin_idx >= 0 and _selected_skin_idx < GameDataCatalog.SURVIVOR_SKINS.size():
		skin_id = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]["id"] as StringName
	var final_name: String = _name_input.text.strip_edges()
	if final_name.is_empty():
		final_name = "Superviviente"
	character_confirmed.emit(final_name, skin_id, _rolled_stats.duplicate())
