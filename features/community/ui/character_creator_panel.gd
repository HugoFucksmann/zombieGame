class_name CharacterCreatorPanel
extends Control

## Pantalla horror AA de creación del personaje principal:
## - Diorama 3D nocturno de fogata a la derecha mostrando en vivo la clase, armadura y arma seleccionada.
## - Panel izquierdo ahumado con selector de clase compacto, tirada 4d6 y acciones directas.

signal character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary)
signal back_requested()

const CLASS_TINTS: Dictionary = {
	&"soldier": Color(0.24, 0.36, 0.52, 1.0),
	&"breacher": Color(0.55, 0.32, 0.24, 1.0),
	&"sniper": Color(0.38, 0.34, 0.52, 1.0),
	&"medic": Color(0.24, 0.48, 0.44, 1.0),
	&"mechanic": Color(0.48, 0.38, 0.24, 1.0),
	&"hunter": Color(0.28, 0.45, 0.28, 1.0),
	&"raider": Color(0.52, 0.44, 0.22, 1.0),
	&"gunslinger": Color(0.24, 0.44, 0.48, 1.0),
}

var _classes: Array[CharacterClassData] = []
var _item_templates: Dictionary = {}
var _selected_class_idx: int = 0
var _rolled_stats: Dictionary = {}

var _diorama: CampfireDiorama3D
var _name_input: LineEdit
var _class_buttons: Array[Button] = []
var _class_badge: Label
var _ranged_preview_icon: TextureRect
var _melee_preview_icon: TextureRect
var _class_desc: Label
var _stats_box: VBoxContainer
var _total_label: Label
var _roll_count: int = 0
var _roll_count_label: Label


func setup(classes: Array[CharacterClassData]) -> void:
	_classes = classes
	_item_templates = GameDataCatalog.load_all_item_templates()
	_build_ui()
	_reroll_stats()
	_refresh_class_info()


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

	_class_badge = Label.new()
	_class_badge.text = "[ASALTO]"
	_class_badge.add_theme_font_size_override("font_size", 12)
	_class_badge.modulate = UiPalette.HORROR_EMBER
	header.add_child(_class_badge)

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

	# Grilla compacta de clases (2 columnas)
	var class_grid := GridContainer.new()
	class_grid.columns = 2
	class_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	class_grid.add_theme_constant_override("h_separation", 6)
	class_grid.add_theme_constant_override("v_separation", 6)
	root_v.add_child(class_grid)

	_class_buttons.clear()
	for i: int in _classes.size():
		var cls: CharacterClassData = _classes[i]
		var c_idx: int = i
		var btn := Button.new()
		btn.text = "%s · %s" % [cls.display_name.to_upper(), cls.specialty_label]
		btn.icon = DarkThemeFactory.get_portrait_texture(cls.class_id)
		btn.expand_icon = true
		btn.clip_text = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 36.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void:
			_selected_class_idx = c_idx
			_refresh_class_info()
		)
		class_grid.add_child(btn)
		_class_buttons.append(btn)

	# Breve nota de clase
	_class_desc = Label.new()
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.add_theme_font_size_override("font_size", 11)
	_class_desc.modulate = UiPalette.TEXT_SECONDARY
	root_v.add_child(_class_desc)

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


func _refresh_class_info() -> void:
	if _classes.is_empty():
		return
	for i: int in _class_buttons.size():
		DarkThemeFactory.style_tactical_button(_class_buttons[i], i == _selected_class_idx)

	var cls: CharacterClassData = _classes[_selected_class_idx]
	_class_badge.text = "[%s]" % cls.specialty_label.to_upper()
	_ranged_preview_icon.texture = DarkThemeFactory.get_weapon_icon(cls.preferred_weapon_id)
	_ranged_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(cls.preferred_weapon_id)
	_melee_preview_icon.texture = DarkThemeFactory.get_weapon_icon(cls.starting_melee_id)
	_melee_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(cls.starting_melee_id)
	_class_desc.text = cls.description

	if _diorama != null:
		var armor_map: Dictionary = {}
		for eq_id: StringName in cls.starting_equipment_ids:
			var eq := _item_templates.get(eq_id, null) as EquipmentData
			if eq != null:
				armor_map[int(eq.slot)] = eq_id
		var tint_col: Color = CLASS_TINTS.get(cls.class_id, Color(0.24, 0.36, 0.52, 1.0)) as Color
		_diorama.show_single_preview(tint_col, armor_map, cls.preferred_weapon_id, cls.starting_melee_id)


func _on_confirm_pressed() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	var final_name: String = _name_input.text.strip_edges()
	if final_name.is_empty():
		final_name = "Superviviente"
	character_confirmed.emit(final_name, cls.class_id, _rolled_stats.duplicate())
