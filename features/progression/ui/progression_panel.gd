class_name ProgressionPanel
extends VBoxContainer

## Panel de progresión estilo Path of Exile / Diablo 2:
## - Izquierda: grafo interactivo sobre pizarra de obsidiana y bronce grabado con 3 ramas y halos.
## - Derecha: 6 stats base (+5% compartido) y resumen de rol, armas permitidas y planos de Mecánico.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()


class SkillTreeCanvas extends Control:
	signal node_selected(skill_id: StringName)

	var prog: CharacterProgressionLogic
	var selected_skill_id: StringName = &""
	var hovered_skill_id: StringName = &""
	var _node_centers: Dictionary = {} # skill_id -> Vector2
	var _bg_tex: Texture2D

	func _init() -> void:
		custom_minimum_size = Vector2(360, 290)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_bg_tex = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SKILL_TREE_BG)

	func set_data(p_prog: CharacterProgressionLogic, p_selected: StringName) -> void:
		prog = p_prog
		selected_skill_id = p_selected
		_recompute_positions()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_recompute_positions()
		elif what == NOTIFICATION_MOUSE_EXIT:
			if hovered_skill_id != &"":
				hovered_skill_id = &""
				mouse_default_cursor_shape = Control.CURSOR_ARROW
				queue_redraw()

	func _recompute_positions() -> void:
		_node_centers.clear()
		if prog == null:
			return
		var w: float = maxf(320.0, size.x)
		var h: float = maxf(260.0, size.y)
		var pad_x: float = 42.0
		var pad_top: float = 48.0
		var pad_bottom: float = 36.0
		var col_step: float = (w - pad_x * 2.0) / 4.0
		var row_step: float = (h - pad_top - pad_bottom) / 3.0

		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null:
				continue
			var cx: float = pad_x + float(clampi(node.grid_pos.x, 0, 4)) * col_step
			var cy: float = pad_top + float(clampi(node.grid_pos.y, 0, 3)) * row_step
			_node_centers[node.skill_id] = Vector2(cx, cy)

	func _find_node_at(pos: Vector2) -> StringName:
		for sid: StringName in _node_centers.keys():
			var center: Vector2 = _node_centers[sid]
			if center.distance_to(pos) <= 23.0:
				return sid
		return &""

	func _gui_input(event: InputEvent) -> void:
		if prog == null:
			return
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var hit: StringName = _find_node_at(mm.position)
			if hit != hovered_skill_id:
				hovered_skill_id = hit
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != &"" else Control.CURSOR_ARROW
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var hit: StringName = _find_node_at(mb.position)
				if hit != &"":
					selected_skill_id = hit
					node_selected.emit(hit)
					queue_redraw()

	func _resolve_lane_stats() -> Array[Dictionary]:
		var lanes: Array[Dictionary] = [
			{"name": "", "cur": 0, "max": 0},
			{"name": "", "cur": 0, "max": 0},
			{"name": "", "cur": 0, "max": 0},
		]
		if prog == null:
			return lanes
		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null:
				continue
			var lane_idx: int = 1
			if node.grid_pos.x <= 1:
				lane_idx = 0
			elif node.grid_pos.x >= 3:
				lane_idx = 2
			var st: Dictionary = lanes[lane_idx]
			if str(st["name"]).is_empty() and not node.branch_name.is_empty():
				st["name"] = node.branch_name.to_upper()
			st["cur"] = int(st["cur"]) + int(prog.skill_ranks.get(node.skill_id, 0))
			st["max"] = int(st["max"]) + node.max_rank
		return lanes

	func _draw() -> void:
		if prog == null:
			return
		_recompute_positions()

		if _bg_tex != null:
			draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(0.76, 0.76, 0.80, 0.96))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.062, 0.072, 0.96), true)

		# Velo oscuro y carriles de las 3 ramas
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.03, 0.36), true)
		var w_third: float = size.x / 3.0
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(w_third, size.y)), Color(0.22, 0.14, 0.09, 0.12), true)
		draw_rect(Rect2(Vector2(w_third, 0.0), Vector2(w_third, size.y)), Color(0.11, 0.17, 0.14, 0.12), true)
		draw_rect(Rect2(Vector2(w_third * 2.0, 0.0), Vector2(w_third, size.y)), Color(0.11, 0.14, 0.20, 0.12), true)
		draw_line(Vector2(w_third, 24.0), Vector2(w_third, size.y - 8.0), Color(0.32, 0.28, 0.22, 0.35), 1.0)
		draw_line(Vector2(w_third * 2.0, 24.0), Vector2(w_third * 2.0, size.y - 8.0), Color(0.32, 0.28, 0.22, 0.35), 1.0)

		var font: Font = ThemeDB.fallback_font
		var lane_stats: Array[Dictionary] = _resolve_lane_stats()
		for li: int in 3:
			var st: Dictionary = lane_stats[li]
			var bname: String = str(st["name"])
			if not bname.is_empty():
				var lx: float = float(li) * w_third
				draw_rect(Rect2(Vector2(lx + 6.0, 4.0), Vector2(w_third - 12.0, 19.0)), Color(0.04, 0.045, 0.055, 0.78), true)
				var header_txt: String = "%s (%d/%d)" % [bname, int(st["cur"]), int(st["max"])]
				draw_string(
					font,
					Vector2(lx + 6.0, 17.5),
					header_txt,
					HORIZONTAL_ALIGNMENT_CENTER,
					w_third - 12.0,
					10,
					Color(0.88, 0.76, 0.46, 0.96)
				)

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.36, 0.31, 0.22, 0.92), false, 1.5)

		# 1. Líneas de conexión de doble capa (sombra + brillo)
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
				var line_col := Color(0.32, 0.34, 0.38, 0.85)
				var line_w: float = 2.0
				if my_rank > 0 and req_rank > 0:
					line_col = Color(0.38, 0.88, 0.52, 0.96)
					line_w = 3.2
				elif req_rank > 0:
					line_col = Color(0.92, 0.72, 0.26, 0.92)
					line_w = 2.5
				draw_line(p_from, p_to, Color(0.02, 0.02, 0.025, 0.88), line_w + 3.0, true)
				draw_line(p_from, p_to, line_col, line_w, true)

		# 2. Nodos según tipo (Normal, Notable, Keystone)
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
				radius = 20.5

			var fill := Color(0.14, 0.16, 0.20, 0.96)
			var border := Color(0.42, 0.44, 0.48, 1.0)
			if is_max:
				fill = Color(0.15, 0.44, 0.26, 0.98)
				border = Color(0.46, 0.95, 0.56, 1.0)
				draw_circle(c, radius + 5.0, Color(0.32, 0.88, 0.46, 0.18))
			elif rank > 0:
				fill = Color(0.18, 0.36, 0.24, 0.98)
				border = Color(0.86, 0.78, 0.34, 1.0)
				draw_circle(c, radius + 4.0, Color(0.84, 0.72, 0.26, 0.16))
			elif can_up:
				fill = Color(0.28, 0.22, 0.12, 0.98)
				border = Color(0.96, 0.76, 0.28, 1.0)
				draw_circle(c, radius + 4.0, Color(0.96, 0.74, 0.22, 0.18))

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
				draw_polyline(outline, border, 2.6, true)
			else:
				draw_circle(c, radius, fill)
				draw_arc(c, radius, 0.0, TAU, 26, border, 2.4, true)
				if node.node_type == SkillNodeData.NodeType.NOTABLE:
					draw_arc(c, radius - 3.2, 0.0, TAU, 24, Color(border.r, border.g, border.b, 0.45), 1.2, true)

			if node.skill_id == hovered_skill_id and node.skill_id != selected_skill_id:
				draw_arc(c, radius + 4.0, 0.0, TAU, 24, Color(0.95, 0.88, 0.65, 0.65), 1.6, true)

			if node.skill_id == selected_skill_id:
				draw_arc(c, radius + 4.5, 0.0, TAU, 28, Color(0.99, 0.95, 0.80, 0.95), 2.0, true)

			var badge: String = "%d/%d" % [rank, node.max_rank]
			draw_string(font, c + Vector2(-12, 4), badge, HORIZONTAL_ALIGNMENT_CENTER, 24, 11, Color(0.98, 0.97, 0.92, 1.0))

			# Nombre legible debajo de Notables, Keystones, seleccionado o hovered
			var show_caption: bool = (
				node.node_type != SkillNodeData.NodeType.NORMAL
				or node.skill_id == selected_skill_id
				or node.skill_id == hovered_skill_id
			)
			if show_caption:
				var cap_w: float = 104.0
				var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 4.0, size.x - cap_w - 4.0), c.y + radius + 3.0)
				draw_rect(Rect2(cap_pos, Vector2(cap_w, 14.0)), Color(0.03, 0.035, 0.045, 0.82), true)
				var cap_col: Color = Color(0.94, 0.84, 0.50, 0.96) if node.node_type == SkillNodeData.NodeType.KEYSTONE else Color(0.88, 0.88, 0.84, 0.95)
				draw_string(font, cap_pos + Vector2(2.0, 11.0), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 4.0, 9, cap_col)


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
	add_theme_constant_override("separation", 7)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	add_child(top_row)

	_header_label = Label.new()
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 15)
	_header_label.modulate = Color(0.95, 0.88, 0.70, 1.0)
	_header_label.text = "Personaje"
	top_row.add_child(_header_label)

	var xp_btn := Button.new()
	xp_btn.text = "+50 XP (solo activo)"
	xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
	top_row.add_child(xp_btn)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 12)
	_xp_bar.show_percentage = false
	DarkThemeFactory.style_progress_bar(_xp_bar, Color(0.76, 0.58, 0.22, 0.96))
	add_child(_xp_bar)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 13)
	_points_label.modulate = Color(0.86, 0.88, 0.82, 1.0)
	_points_label.text = "Puntos Habilidad: 0 | Puntos Stat: 0"
	add_child(_points_label)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)

	# Columna izquierda: Árbol gráfico estilo PoE + inspector del nodo elegido
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.42
	left_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.78, Color(0.32, 0.30, 0.25, 0.92), 10)
	)
	columns.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	var skill_title := Label.new()
	skill_title.text = "ÁRBOL DE CLASE (FIJO — Clic en nodo para inspeccionar camino)"
	skill_title.add_theme_font_size_override("font_size", 12)
	skill_title.modulate = Color(0.88, 0.76, 0.48, 1.0)
	left_vbox.add_child(skill_title)

	_tree_canvas = SkillTreeCanvas.new()
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.node_selected.connect(_on_node_selected)
	left_vbox.add_child(_tree_canvas)

	var detail_card := PanelContainer.new()
	detail_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.88, Color(0.45, 0.38, 0.24, 0.95), 10)
	)
	left_vbox.add_child(detail_card)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 10)
	detail_card.add_child(detail_row)

	_node_detail_label = Label.new()
	_node_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_detail_label.custom_minimum_size = Vector2(0, 58)
	_node_detail_label.add_theme_font_size_override("font_size", 12)
	detail_row.add_child(_node_detail_label)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "Invertir (+1 fijo)"
	_invest_skill_btn.custom_minimum_size = Vector2(132, 46)
	DarkThemeFactory.style_accent_button(_invest_skill_btn, Color(0.24, 0.18, 0.09, 0.96), Color(0.88, 0.68, 0.28, 0.98))
	_invest_skill_btn.pressed.connect(func() -> void:
		if _current_char_id != &"" and _selected_skill_id != &"":
			skill_invest_requested.emit(_current_char_id, _selected_skill_id)
	)
	detail_row.add_child(_invest_skill_btn)

	# Columna derecha: Stats compartidos + Rol y Planos
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.80, Color(0.30, 0.32, 0.34, 0.92), 10)
	)
	columns.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_vbox)

	var stat_title := Label.new()
	stat_title.text = "ATRIBUTOS BASE (+5% por punto)"
	stat_title.add_theme_font_size_override("font_size", 12)
	stat_title.modulate = Color(0.88, 0.76, 0.48, 1.0)
	right_vbox.add_child(stat_title)

	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 5)
	right_vbox.add_child(_stats_box)

	var sep := HSeparator.new()
	right_vbox.add_child(sep)

	var role_box := PanelContainer.new()
	role_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_box.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.86, Color(0.28, 0.36, 0.30, 0.90), 10)
	)
	right_vbox.add_child(role_box)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.add_theme_font_size_override("font_size", 12)
	_role_summary_label.modulate = Color(0.84, 0.90, 0.82, 1.0)
	role_box.add_child(_role_summary_label)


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
	_points_label.text = "XP: %d/%d   |   Pts. Árbol (fijos): %d   |   Pts. Stats (+5%%): %d" % [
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
		bp_txt = " | Planos: %s" % GameDataCatalog.format_blueprint_list(node.unlocked_blueprints)
	_node_detail_label.text = "[%s · %s] %s (%d/%d)%s\n%s" % [
		node.branch_name,
		t_name,
		node.display_name,
		rank,
		node.max_rank,
		bp_txt,
		node.description,
	]
	_invest_skill_btn.text = "MÁXIMO" if rank >= node.max_rank else "Invertir (+1 fijo)"
	_invest_skill_btn.disabled = not _last_prog.can_invest_skill(node.skill_id)


func _rebuild_stats(prog: CharacterProgressionLogic) -> void:
	for c: Node in _stats_box.get_children():
		c.queue_free()

	for stat_id: StringName in StatDefinitionData.STAT_ORDER:
		var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
		var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
		var pct: int = lvl * 5

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.text = "%s: %d (+%d%%)" % [StatDefinitionData.get_stat_label(stat_id), base_roll, pct]
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "+5%"
		btn.custom_minimum_size = Vector2(46, 0)
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(_current_char_id, st_id))
		row.add_child(btn)


func _refresh_role_summary(prog: CharacterProgressionLogic) -> void:
	var eff: Dictionary = prog.compute_effective_stats()
	var allowed: Array = eff.get("allowed_ranged_ids", [])
	var ranged_names: String = GameDataCatalog.format_weapon_list(allowed)
	var melee_name: String = GameDataCatalog.get_weapon_display_name(StringName(str(eff.get("starting_melee_id", &"crowbar"))))
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var lines: Array[String] = [
		"ESTADÍSTICAS EFECTIVAS Y EQUIPO",
		"Vida máx: %.0f  |  Stamina: %.0f (%.1f/s)  |  Velocidad: x%.2f" % [
			float(eff.get("max_hp", 100.0)),
			float(eff.get("max_stamina", 100.0)),
			float(eff.get("stamina_regen", 20.0)),
			float(eff.get("move_speed_mult", 1.0)),
		],
		"Melee: x%.2f daño · x%.2f vel  |  Fuego: x%.2f (Pistola x%.2f)" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
			float(eff.get("ranged_damage_mult", 1.0)),
			float(eff.get("pistol_damage_mult", 1.0)),
		],
		"Recarga: x%.2f  |  Ruido: x%.2f  |  Extras: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [
			float(eff.get("reload_speed_mult", 1.0)),
			float(eff.get("noise_mult", 1.0)),
			dism_pct,
			kd_pct,
			ik_pct,
		],
		"Armas permitidas: %s  |  Melee base: %s" % [ranged_names, melee_name],
		"Eficiencia curación: x%.2f  |  Vel. construcción: x%.2f" % [
			float(eff.get("healing_efficiency_mult", 1.0)),
			float(eff.get("build_speed_mult", 1.0)),
		],
	]
	if float(eff.get("base_heal_power", 0.0)) > 0.0:
		lines.append("Curación en Base (Médico): +%.0f HP" % float(eff["base_heal_power"]))
	var bps: Array = eff.get("unlocked_blueprints", [])
	if not bps.is_empty():
		lines.append("Planos Mecánico: %s" % GameDataCatalog.format_blueprint_list(bps))
	_role_summary_label.text = "\n".join(lines)
