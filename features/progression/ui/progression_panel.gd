class_name ProgressionPanel
extends VBoxContainer

## Panel de progresión estilo Path of Exile / Diablo 2:
## - Izquierda: grafo interactivo de nodos conectados por líneas con más nodos/ramas que puntos.
## - Derecha: 6 stats base (+5% compartido) y resumen de rol, armas permitidas y planos de Mecánico.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()


class SkillTreeCanvas extends Control:
	signal node_selected(skill_id: StringName)

	var prog: CharacterProgressionLogic
	var selected_skill_id: StringName = &""
	var _node_centers: Dictionary = {} # skill_id -> Vector2

	func _init() -> void:
		custom_minimum_size = Vector2(360, 290)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_data(p_prog: CharacterProgressionLogic, p_selected: StringName) -> void:
		prog = p_prog
		selected_skill_id = p_selected
		_recompute_positions()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_recompute_positions()

	func _recompute_positions() -> void:
		_node_centers.clear()
		if prog == null:
			return
		var w: float = maxf(320.0, size.x)
		var h: float = maxf(260.0, size.y)
		var pad_x: float = 36.0
		var pad_y: float = 34.0
		var col_step: float = (w - pad_x * 2.0) / 4.0
		var row_step: float = (h - pad_y * 2.0) / 3.0

		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null:
				continue
			var cx: float = pad_x + float(clampi(node.grid_pos.x, 0, 4)) * col_step
			var cy: float = pad_y + float(clampi(node.grid_pos.y, 0, 3)) * row_step
			_node_centers[node.skill_id] = Vector2(cx, cy)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and prog != null:
				var click_pos: Vector2 = mb.position
				for sid: StringName in _node_centers.keys():
					var center: Vector2 = _node_centers[sid]
					if center.distance_to(click_pos) <= 22.0:
						selected_skill_id = sid
						node_selected.emit(sid)
						queue_redraw()
						return

	func _draw() -> void:
		if prog == null:
			return
		_recompute_positions()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.062, 0.072, 0.96), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.22, 0.25, 0.28, 0.9), false, 1.0)

		# Carriles sutiles para las 3 ramas del árbol
		var w_third: float = size.x / 3.0
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(w_third, size.y)), Color(0.14, 0.10, 0.08, 0.14), true)
		draw_rect(Rect2(Vector2(w_third, 0.0), Vector2(w_third, size.y)), Color(0.10, 0.14, 0.12, 0.14), true)
		draw_rect(Rect2(Vector2(w_third * 2.0, 0.0), Vector2(w_third, size.y)), Color(0.10, 0.12, 0.16, 0.14), true)

		# 1. Líneas de conexión entre prerequisitos
		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null or not _node_centers.has(node.skill_id):
				continue
			var p_to: Vector2 = _node_centers[node.skill_id]
			var my_rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
			for req_id: StringName in node.prerequisite_ids:
				if not _node_centers.has(req_id):
					continue
				var p_from: Vector2 = _node_centers[req_id]
				var req_rank: int = int(prog.skill_ranks.get(req_id, 0))
				var line_col := Color(0.28, 0.30, 0.34, 0.9)
				var line_w: float = 2.0
				if my_rank > 0 and req_rank > 0:
					line_col = Color(0.32, 0.85, 0.48, 0.95)
					line_w = 3.2
				elif req_rank > 0:
					line_col = Color(0.92, 0.72, 0.25, 0.9)
					line_w = 2.5
				draw_line(p_from, p_to, line_col, line_w, true)

		# 2. Nodos según tipo (Normal, Notable, Keystone)
		var font: Font = ThemeDB.fallback_font
		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null or not _node_centers.has(node.skill_id):
				continue
			var c: Vector2 = _node_centers[node.skill_id]
			var rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
			var can_up: bool = prog.can_invest_skill(node.skill_id)
			var is_max: bool = rank >= node.max_rank

			var radius: float = 13.0
			if node.node_type == SkillNodeData.NodeType.NOTABLE:
				radius = 16.5
			elif node.node_type == SkillNodeData.NodeType.KEYSTONE:
				radius = 20.0

			var fill := Color(0.18, 0.20, 0.24, 1.0)
			var border := Color(0.40, 0.44, 0.50, 1.0)
			if is_max:
				fill = Color(0.18, 0.52, 0.30, 1.0)
				border = Color(0.45, 0.95, 0.55, 1.0)
			elif rank > 0:
				fill = Color(0.20, 0.42, 0.28, 1.0)
				border = Color(0.85, 0.80, 0.32, 1.0)
			elif can_up:
				fill = Color(0.28, 0.24, 0.14, 1.0)
				border = Color(0.96, 0.78, 0.26, 1.0)

			if node.node_type == SkillNodeData.NodeType.KEYSTONE:
				var pts := PackedVector2Array([
					c + Vector2(0, -radius),
					c + Vector2(radius, 0),
					c + Vector2(0, radius),
					c + Vector2(-radius, 0),
				])
				draw_colored_polygon(pts, fill)
				var outline := pts.duplicate()
				outline.append(pts[0])
				draw_polyline(outline, border, 2.5, true)
			else:
				draw_circle(c, radius, fill)
				draw_arc(c, radius, 0.0, TAU, 24, border, 2.4, true)

			if node.skill_id == selected_skill_id:
				draw_arc(c, radius + 4.0, 0.0, TAU, 24, Color.WHITE, 1.8, true)

			var badge: String = "%d/%d" % [rank, node.max_rank]
			draw_string(font, c + Vector2(-11, 5), badge, HORIZONTAL_ALIGNMENT_CENTER, 24, 11, Color.WHITE)


var _header_label: Label
var _xp_bar: ProgressBar
var _points_label: Label
var _tree_canvas: SkillTreeCanvas
var _node_detail_label: Label
var _invest_skill_btn: Button
var _stats_box: VBoxContainer
var _role_summary_label: Label

var _current_char_id: StringName = &""
var _selected_skill_id: StringName = &""
var _last_prog: CharacterProgressionLogic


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
	_xp_bar.custom_minimum_size = Vector2(0, 12)
	_xp_bar.show_percentage = false
	DarkThemeFactory.style_progress_bar(_xp_bar, Color(0.68, 0.54, 0.22, 0.95))
	add_child(_xp_bar)

	_points_label = Label.new()
	_points_label.text = "Puntos Habilidad: 0 | Puntos Stat: 0"
	add_child(_points_label)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	add_child(columns)

	# Columna izquierda: Árbol gráfico estilo PoE + inspector del nodo elegido
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.35
	columns.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vbox)

	var skill_title := Label.new()
	skill_title.text = "Árbol de Clase (Fijo - clic para ver, elegir camino)"
	left_vbox.add_child(skill_title)

	_tree_canvas = SkillTreeCanvas.new()
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.node_selected.connect(_on_node_selected)
	left_vbox.add_child(_tree_canvas)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 8)
	left_vbox.add_child(detail_row)

	_node_detail_label = Label.new()
	_node_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_detail_label.custom_minimum_size = Vector2(0, 56)
	detail_row.add_child(_node_detail_label)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "Invertir (+1 fijo)"
	_invest_skill_btn.custom_minimum_size = Vector2(125, 44)
	_invest_skill_btn.pressed.connect(func() -> void:
		if _current_char_id != &"" and _selected_skill_id != &"":
			skill_invest_requested.emit(_current_char_id, _selected_skill_id)
	)
	detail_row.add_child(_invest_skill_btn)

	# Columna derecha: Stats compartidos + Rol y Planos
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 6)
	right_panel.add_child(right_vbox)

	var stat_title := Label.new()
	stat_title.text = "Stats Base (Comunes)"
	right_vbox.add_child(stat_title)

	_stats_box = VBoxContainer.new()
	right_vbox.add_child(_stats_box)

	var sep := HSeparator.new()
	right_vbox.add_child(sep)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.modulate = Color(0.84, 0.90, 0.82, 1.0)
	right_vbox.add_child(_role_summary_label)


func refresh(prog: CharacterProgressionLogic, char_name: String, is_active: bool) -> void:
	if prog == null:
		return
	_last_prog = prog
	_current_char_id = prog.char_id
	var active_tag: String = " [ACTIVO - GANA XP]" if is_active else " [EN BASE / ACOMPAÑANTE]"
	var cap_tag: String = " (MÁX)" if prog.level >= CharacterProgressionLogic.MAX_LEVEL else ""
	_header_label.text = "%s — %s (%s) | Nv.%d%s%s" % [
		char_name,
		prog.class_data.display_name,
		prog.class_data.specialty_label,
		prog.level,
		cap_tag,
		active_tag,
	]
	_xp_bar.max_value = prog.xp_to_next
	_xp_bar.value = prog.xp
	_points_label.text = "XP: %d/%d  |  Pts. Árbol (fijos): %d  |  Pts. Stats (+5%%): %d" % [
		prog.xp,
		prog.xp_to_next,
		prog.available_skill_points,
		prog.available_stat_points,
	]

	if prog.find_skill_node(_selected_skill_id) == null and not prog.class_data.skill_nodes.is_empty():
		_selected_skill_id = prog.class_data.skill_nodes[0].skill_id

	_tree_canvas.set_data(prog, _selected_skill_id)
	_refresh_selected_node_detail()
	_rebuild_stats(prog)
	_refresh_role_summary(prog)


func _on_node_selected(skill_id: StringName) -> void:
	_selected_skill_id = skill_id
	_refresh_selected_node_detail()


func _refresh_selected_node_detail() -> void:
	if _last_prog == null:
		return
	var node: SkillNodeData = _last_prog.find_skill_node(_selected_skill_id)
	if node == null:
		_node_detail_label.text = "Seleccioná un nodo del árbol."
		_invest_skill_btn.disabled = true
		return
	var rank: int = int(_last_prog.skill_ranks.get(node.skill_id, 0))
	var t_name: String = "Normal"
	if node.node_type == SkillNodeData.NodeType.NOTABLE:
		t_name = "Notable"
	elif node.node_type == SkillNodeData.NodeType.KEYSTONE:
		t_name = "Keystone"
	var bp_txt: String = ""
	if not node.unlocked_blueprints.is_empty():
		bp_txt = " | Planos: %s" % ", ".join(node.unlocked_blueprints)
	_node_detail_label.text = "[%s · %s] %s (%d/%d)%s\n%s" % [
		node.branch_name,
		t_name,
		node.display_name,
		rank,
		node.max_rank,
		bp_txt,
		node.description,
	]
	_invest_skill_btn.text = "MAX" if rank >= node.max_rank else "Invertir (+1 fijo)"
	_invest_skill_btn.disabled = not _last_prog.can_invest_skill(node.skill_id)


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
		lbl.text = "%s: %d (+%d%%)" % [StatRollerLogic.get_stat_label(stat_id), base_roll, pct]
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "+5%"
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(_current_char_id, st_id))
		row.add_child(btn)


func _refresh_role_summary(prog: CharacterProgressionLogic) -> void:
	var eff: Dictionary = prog.compute_effective_stats()
	var allowed: Array = eff.get("allowed_ranged_ids", [])
	var lines: Array[String] = [
		"Armas de fuego: %s" % ", ".join(allowed),
		"Eficiencia curación: x%.2f | Vel. construcción: x%.2f" % [
			float(eff.get("healing_efficiency_mult", 1.0)),
			float(eff.get("build_speed_mult", 1.0)),
		],
	]
	if float(eff.get("base_heal_power", 0.0)) > 0.0:
		lines.append("Curación en Base (Médico): +%.0f HP" % float(eff["base_heal_power"]))
	var bps: Array = eff.get("unlocked_blueprints", [])
	if not bps.is_empty():
		lines.append("Planos Mecánico: %s" % ", ".join(bps))
	_role_summary_label.text = "\n".join(lines)
