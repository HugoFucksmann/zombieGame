class_name ProgressionPanel
extends VBoxContainer

## Panel reutilizable de progresión del personaje seleccionado:
## - Izquierda: Árbol de habilidades exclusivo de la clase (estilo Diablo 2, fijo).
## - Derecha: Puntos de stats compartidos (+5% por punto) sobre la tirada base Baldur's Gate.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()

var _header_label: Label
var _xp_bar: ProgressBar
var _points_label: Label
var _skills_box: VBoxContainer
var _stats_box: VBoxContainer

var _current_char_id: StringName = &""


func _ready() -> void:
	_build_layout()


func _build_layout() -> void:
	var top_row := HBoxContainer.new()
	add_child(top_row)

	_header_label = Label.new()
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.text = "Personaje"
	top_row.add_child(_header_label)

	var xp_btn := Button.new()
	xp_btn.text = "+50 XP (solo activo)"
	xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
	top_row.add_child(xp_btn)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 14)
	add_child(_xp_bar)

	_points_label = Label.new()
	_points_label.text = "Puntos Habilidad: 0 | Puntos Stat: 0"
	add_child(_points_label)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	add_child(columns)

	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_panel.add_child(left_vbox)
	var skill_title := Label.new()
	skill_title.text = "Árbol de Clase (Fijo - estilo Diablo 2)"
	left_vbox.add_child(skill_title)
	_skills_box = VBoxContainer.new()
	left_vbox.add_child(_skills_box)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_panel.add_child(right_vbox)
	var stat_title := Label.new()
	stat_title.text = "Stats Base (Comunes a todas las clases)"
	right_vbox.add_child(stat_title)
	_stats_box = VBoxContainer.new()
	right_vbox.add_child(_stats_box)


func refresh(prog: CharacterProgressionLogic, char_name: String, is_active: bool) -> void:
	if prog == null:
		return
	_current_char_id = prog.char_id
	var active_tag: String = " [ACTIVO - GANA XP]" if is_active else " [EN BASE / ACOMPAÑANTE]"
	_header_label.text = "%s — %s (%s) | Nivel %d%s" % [
		char_name,
		prog.class_data.display_name,
		prog.class_data.specialty_label,
		prog.level,
		active_tag,
	]
	_xp_bar.max_value = prog.xp_to_next
	_xp_bar.value = prog.xp
	_points_label.text = "XP: %d/%d  |  Pts. Habilidad (fijos): %d  |  Pts. Stats (+5%%): %d" % [
		prog.xp,
		prog.xp_to_next,
		prog.available_skill_points,
		prog.available_stat_points,
	]

	_rebuild_skills(prog)
	_rebuild_stats(prog)


func _rebuild_skills(prog: CharacterProgressionLogic) -> void:
	for c: Node in _skills_box.get_children():
		c.queue_free()

	for node: SkillNodeData in prog.class_data.skill_nodes:
		if node == null:
			continue
		var rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
		var row := HBoxContainer.new()
		_skills_box.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.text = "[T%d] %s (%d/%d)\n%s" % [node.tier, node.display_name, rank, node.max_rank, node.description]
		row.add_child(info)

		var btn := Button.new()
		btn.text = "MAX" if rank >= node.max_rank else "Subir (+1 fijo)"
		btn.disabled = not prog.can_invest_skill(node.skill_id)
		var sid: StringName = node.skill_id
		btn.pressed.connect(func() -> void: skill_invest_requested.emit(_current_char_id, sid))
		row.add_child(btn)


func _rebuild_stats(prog: CharacterProgressionLogic) -> void:
	for c: Node in _stats_box.get_children():
		c.queue_free()

	for stat_id: StringName in StatRollerLogic.STAT_ORDER:
		var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
		var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
		var pct: int = lvl * 5

		var row := HBoxContainer.new()
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s: Base %d  (+%d%%)" % [StatRollerLogic.get_stat_label(stat_id), base_roll, pct]
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "+5%"
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(_current_char_id, st_id))
		row.add_child(btn)
