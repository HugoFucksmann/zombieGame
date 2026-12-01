class_name CharacterCreatorPanel
extends PanelContainer

## Pantalla inicial de creación del personaje principal:
## - Fondo atmosférico a pantalla completa + tarjeta táctica oscura.
## - Elección entre las 8 clases (6 de armas + Médico + Mecánico).
## - Tirada aleatoria de los 6 stats básicos estilo Baldur's Gate con barras de calidad y reroll ilimitado.

signal character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary)

const STAT_KEYS: Array[StringName] = [
	StatDefinitionData.STAT_MAX_HP,
	StatDefinitionData.STAT_MAX_STAMINA,
	StatDefinitionData.STAT_STAMINA_REGEN,
	StatDefinitionData.STAT_MOVE_SPEED,
	StatDefinitionData.STAT_MELEE_POWER,
	StatDefinitionData.STAT_WEAPON_HANDLING,
]

const STAT_LABELS: Dictionary = {
	&"max_hp": "Vida",
	&"max_stamina": "Stamina",
	&"stamina_regen": "Recuperación",
	&"move_speed": "Velocidad",
	&"melee_power": "Fuerza (Melee)",
	&"weapon_handling": "Manejo de Armas",
}

var _classes: Array[CharacterClassData] = []
var _selected_class_idx: int = 0
var _rolled_stats: Dictionary = {}

var _name_input: LineEdit
var _class_list: ItemList
var _class_badge: Label
var _class_desc: Label
var _stats_box: VBoxContainer
var _total_label: Label


func setup(classes: Array[CharacterClassData]) -> void:
	_classes = classes
	_build_ui()
	_reroll_stats()
	_refresh_class_info()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_textured_style(DarkThemeFactory.TEX_CREATOR_BG, Color(0.76, 0.76, 0.80, 1.0), 0)
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(920, 580)
	card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.86, Color(0.56, 0.45, 0.27, 0.95), 22)
	)
	center.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	card.add_child(root_vbox)

	# Cabecera con emblema y título
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SURVIVAL_CREST)
	crest.custom_minimum_size = Vector2(54, 54)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(crest)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = "ZOMBIE GAME  //  SUPERVIVIENTE INICIAL"
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.95, 0.80, 0.44, 1.0)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Define tu identidad, especialización de combate y tirada Baldur's Gate antes de salir a la zona."
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.modulate = Color(0.70, 0.72, 0.72, 1.0)
	title_box.add_child(subtitle)

	var sep_top := HSeparator.new()
	root_vbox.add_child(sep_top)

	# Fila de nombre + resumen rápido
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Nombre del superviviente:"
	name_lbl.modulate = Color(0.86, 0.84, 0.78, 1.0)
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.custom_minimum_size = Vector2(260, 34)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_input)

	_class_badge = Label.new()
	_class_badge.text = "ESPECIALIDAD"
	_class_badge.modulate = Color(0.92, 0.78, 0.42, 1.0)
	name_row.add_child(_class_badge)

	# Cuerpo en 2 columnas
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root_vbox.add_child(cols)

	# Columna izquierda: 8 clases
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.05
	left_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.68, Color(0.28, 0.30, 0.33, 0.90), 12)
	)
	cols.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_v)

	var cls_lbl := Label.new()
	cls_lbl.text = "CLASE Y ARMAMENTO PERMITIDO (8)"
	cls_lbl.add_theme_font_size_override("font_size", 13)
	cls_lbl.modulate = Color(0.88, 0.76, 0.48, 1.0)
	left_v.add_child(cls_lbl)

	_class_list = ItemList.new()
	_class_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for cls: CharacterClassData in _classes:
		_class_list.add_item("%s  ·  %s" % [cls.display_name, cls.specialty_label])
	if not _classes.is_empty():
		_class_list.select(0)
	_class_list.item_selected.connect(func(idx: int) -> void:
		_selected_class_idx = idx
		_refresh_class_info()
	)
	left_v.add_child(_class_list)

	var desc_box := PanelContainer.new()
	desc_box.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.82, Color(0.32, 0.30, 0.24, 0.85), 10)
	)
	left_v.add_child(desc_box)

	_class_desc = Label.new()
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(0, 62)
	_class_desc.add_theme_font_size_override("font_size", 13)
	desc_box.add_child(_class_desc)

	# Columna derecha: stats tirados + barras de calidad + reroll ilimitado
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.68, Color(0.28, 0.30, 0.33, 0.90), 12)
	)
	cols.add_child(right_panel)

	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 10)
	right_panel.add_child(right_v)

	var st_lbl := Label.new()
	st_lbl.text = "ATRIBUTOS INICIALES (4d6 descarta menor)"
	st_lbl.add_theme_font_size_override("font_size", 13)
	st_lbl.modulate = Color(0.88, 0.76, 0.48, 1.0)
	right_v.add_child(st_lbl)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 8)
	right_v.add_child(_stats_box)

	var roll_footer := HBoxContainer.new()
	roll_footer.add_theme_constant_override("separation", 10)
	right_v.add_child(roll_footer)

	_total_label = Label.new()
	_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total_label.add_theme_font_size_override("font_size", 15)
	roll_footer.add_child(_total_label)

	var reroll_btn := Button.new()
	reroll_btn.text = "Volver a tirar dados"
	reroll_btn.custom_minimum_size = Vector2(180, 36)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_footer.add_child(reroll_btn)

	# Pie: botón principal
	var confirm_btn := Button.new()
	confirm_btn.text = "ENTRAR A LA ZONA CON ESTE SUPERVIVIENTE"
	confirm_btn.custom_minimum_size = Vector2(0, 44)
	confirm_btn.add_theme_font_size_override("font_size", 15)
	DarkThemeFactory.style_accent_button(confirm_btn, Color(0.26, 0.19, 0.09, 0.96), Color(0.88, 0.68, 0.30, 1.0))
	confirm_btn.pressed.connect(_on_confirm_pressed)
	root_vbox.add_child(confirm_btn)


func _reroll_stats() -> void:
	_rolled_stats.clear()
	var total: int = 0
	for k: StringName in STAT_KEYS:
		var dice: Array[int] = [randi_range(1, 6), randi_range(1, 6), randi_range(1, 6), randi_range(1, 6)]
		dice.sort()
		var val: int = dice[1] + dice[2] + dice[3]
		_rolled_stats[k] = val
		total += val

	for c: Node in _stats_box.get_children():
		c.queue_free()

	for k: StringName in STAT_KEYS:
		var val: int = int(_rolled_stats[k])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.text = str(STAT_LABELS[k])
		lbl.custom_minimum_size = Vector2(145, 0)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.min_value = 3.0
		bar.max_value = 18.0
		bar.value = float(val)
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 14)

		var bar_col := Color(0.46, 0.56, 0.36, 0.96)
		var num_col := Color(0.88, 0.88, 0.85, 1.0)
		if val >= 15:
			bar_col = Color(0.84, 0.65, 0.24, 0.98)
			num_col = Color(0.98, 0.86, 0.45, 1.0)
		elif val <= 9:
			bar_col = Color(0.62, 0.24, 0.22, 0.94)
			num_col = Color(0.90, 0.55, 0.52, 1.0)
		DarkThemeFactory.style_progress_bar(bar, bar_col)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(32, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.modulate = num_col
		row.add_child(num)

	var tier_tag: String = "Superviviente"
	var tier_col := Color(0.84, 0.85, 0.82, 1.0)
	if total >= 82:
		tier_tag = "Élite"
		tier_col = Color(0.98, 0.84, 0.40, 1.0)
	elif total >= 74:
		tier_tag = "Veterano"
		tier_col = Color(0.62, 0.88, 0.56, 1.0)
	_total_label.text = "Total tirada: %d (%s)" % [total, tier_tag]
	_total_label.modulate = tier_col


func _refresh_class_info() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	_class_badge.text = "[%s]" % cls.specialty_label.to_upper()
	var weapon_tags: Array[String] = []
	for wid: StringName in cls.allowed_ranged_ids:
		weapon_tags.append(String(wid))
	_class_desc.text = "%s\nArmas permitidas: %s  |  Melee inicial: %s  |  Botiquines: %d" % [
		cls.description,
		", ".join(weapon_tags),
		String(cls.starting_melee_id),
		cls.starting_medkits,
	]


func _on_confirm_pressed() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	var final_name: String = _name_input.text.strip_edges()
	if final_name.is_empty():
		final_name = "Superviviente"
	character_confirmed.emit(final_name, cls.class_id, _rolled_stats.duplicate())
