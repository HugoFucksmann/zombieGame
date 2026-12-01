class_name CharacterCreatorPanel
extends PanelContainer

## Pantalla inicial de creación del personaje principal:
## - Elección entre las 8 clases (6 de armas + Médico + Mecánico).
## - Tirada aleatoria de los 6 stats básicos estilo Baldur's Gate con reroll ilimitado.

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
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(740, 500)
	offset_left = -370
	offset_top = -250
	offset_right = 370
	offset_bottom = 250

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	var title := Label.new()
	title.text = "CREAR SUPERVIVIENTE INICIAL (Tirada estilo Baldur's Gate)"
	title.modulate = Color(0.92, 0.80, 0.48, 1.0)
	root_vbox.add_child(title)

	var name_row := HBoxContainer.new()
	root_vbox.add_child(name_row)
	var name_lbl := Label.new()
	name_lbl.text = "Nombre:"
	name_row.add_child(name_lbl)
	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_input)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root_vbox.add_child(cols)

	# Columna izquierda: 8 clases
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left_v)

	var cls_lbl := Label.new()
	cls_lbl.text = "Clase:"
	left_v.add_child(cls_lbl)

	_class_list = ItemList.new()
	_class_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for cls: CharacterClassData in _classes:
		_class_list.add_item("%s (%s)" % [cls.display_name, cls.specialty_label])
	if not _classes.is_empty():
		_class_list.select(0)
	_class_list.item_selected.connect(func(idx: int) -> void:
		_selected_class_idx = idx
		_refresh_class_info()
	)
	left_v.add_child(_class_list)

	_class_desc = Label.new()
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(0, 48)
	left_v.add_child(_class_desc)

	# Columna derecha: stats tirados + reroll ilimitado
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right_v)

	var st_lbl := Label.new()
	st_lbl.text = "Atributos tirados (4d6 descarta menor):"
	right_v.add_child(st_lbl)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(_stats_box)

	_total_label = Label.new()
	right_v.add_child(_total_label)

	var reroll_btn := Button.new()
	reroll_btn.text = "Volver a tirar dados (Ilimitado)"
	reroll_btn.pressed.connect(_reroll_stats)
	right_v.add_child(reroll_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "Comenzar con este personaje"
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
		var row := Label.new()
		row.text = "  %s:  %d" % [str(STAT_LABELS[k]), int(_rolled_stats[k])]
		_stats_box.add_child(row)

	_total_label.text = "Total de tirada: %d" % total


func _refresh_class_info() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	_class_desc.text = cls.description


func _on_confirm_pressed() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	var final_name: String = _name_input.text.strip_edges()
	if final_name.is_empty():
		final_name = "Superviviente"
	character_confirmed.emit(final_name, cls.class_id, _rolled_stats.duplicate())
