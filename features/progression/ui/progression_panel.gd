class_name ProgressionPanel
extends VBoxContainer

## Panel de progresión estilo Path of Exile / Diablo 2:
## - Modo Habilidades: grafo interactivo con sockets metálicos PNG (Normal, Notable, Keystone) + inspector inferior.
## - Modo Atributos: 6 stats base (+5% compartido) con barras estilizadas y resumen efectivo/planos.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()

enum ViewMode {
	ALL = 0,
	SKILL_TREE = 1,
	ATTRIBUTES = 2,
}


class SkillTreeCanvas extends Control:
	signal node_selected(skill_id: StringName)

	var prog: CharacterProgressionLogic
	var selected_skill_id: StringName = &""
	var hovered_skill_id: StringName = &""
	var _node_centers: Dictionary = {} # skill_id -> Vector2
	var _bg_tex: Texture2D
	var _tex_normal: Texture2D
	var _tex_notable: Texture2D
	var _tex_keystone: Texture2D

	func _init() -> void:
		custom_minimum_size = Vector2(380, 280)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_bg_tex = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SKILL_TREE_BG)
		_tex_normal = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NORMAL)
		_tex_notable = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NOTABLE)
		_tex_keystone = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_KEYSTONE)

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
		var w: float = maxf(340.0, size.x)
		var h: float = maxf(250.0, size.y)
		var pad_x: float = 56.0
		var pad_top: float = 52.0
		var pad_bottom: float = 40.0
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
			if center.distance_to(pos) <= 26.0:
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
			draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(0.68, 0.70, 0.74, 0.96))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.062, 0.072, 0.96), true)

		# Velo oscuro y carriles de las 3 ramas
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.032, 0.42), true)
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
				draw_rect(Rect2(Vector2(lx + 8.0, 5.0), Vector2(w_third - 16.0, 20.0)), Color(0.04, 0.045, 0.055, 0.80), true)
				var header_txt: String = "%s (%d/%d)" % [bname, int(st["cur"]), int(st["max"])]
				draw_string(
					font,
					Vector2(lx + 8.0, 19.0),
					header_txt,
					HORIZONTAL_ALIGNMENT_CENTER,
					w_third - 16.0,
					10,
					Color(0.90, 0.78, 0.46, 0.96)
				)

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.36, 0.31, 0.22, 0.90), false, 1.5)

		# 1. Líneas de conexión de doble capa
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
				var line_col := Color(0.30, 0.32, 0.36, 0.82)
				var line_w: float = 2.0
				if my_rank > 0 and req_rank > 0:
					line_col = Color(0.38, 0.88, 0.52, 0.96)
					line_w = 3.2
				elif req_rank > 0:
					line_col = Color(0.92, 0.72, 0.26, 0.92)
					line_w = 2.6
				draw_line(p_from, p_to, Color(0.02, 0.02, 0.025, 0.90), line_w + 3.2, true)
				draw_line(p_from, p_to, line_col, line_w, true)

		# 2. Nodos con sockets metálicos PNG (Normal, Notable, Keystone)
		for node: SkillNodeData in prog.class_data.skill_nodes:
			if node == null or not _node_centers.has(node.skill_id):
				continue
			var c: Vector2 = _node_centers[node.skill_id]
			var rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
			var can_up: bool = prog.can_invest_skill(node.skill_id)
			var is_max: bool = rank >= node.max_rank

			var tex: Texture2D = _tex_normal
			var draw_size: float = 36.0
			if node.node_type == SkillNodeData.NodeType.NOTABLE:
				tex = _tex_notable
				draw_size = 44.0
			elif node.node_type == SkillNodeData.NodeType.KEYSTONE:
				tex = _tex_keystone
				draw_size = 54.0

			var radius: float = draw_size * 0.5
			var tex_tint := Color(0.55, 0.57, 0.62, 0.92)
			var halo_col := Color(0, 0, 0, 0)
			if is_max:
				tex_tint = Color(0.75, 1.05, 0.80, 1.0)
				halo_col = Color(0.32, 0.90, 0.48, 0.28)
			elif rank > 0:
				tex_tint = Color(1.05, 0.96, 0.68, 1.0)
				halo_col = Color(0.88, 0.74, 0.26, 0.24)
			elif can_up:
				tex_tint = Color(1.02, 0.88, 0.58, 1.0)
				halo_col = Color(0.96, 0.74, 0.22, 0.24)

			if halo_col.a > 0.0:
				draw_circle(c, radius + 4.0, halo_col)

			if tex != null:
				var rect := Rect2(c - Vector2(radius, radius), Vector2(draw_size, draw_size))
				draw_texture_rect(tex, rect, false, tex_tint)
			else:
				draw_circle(c, radius - 3.0, Color(0.14, 0.16, 0.20, 0.96))
				draw_arc(c, radius - 3.0, 0.0, TAU, 24, tex_tint, 2.0, true)

			if node.skill_id == hovered_skill_id and node.skill_id != selected_skill_id:
				draw_arc(c, radius + 2.5, 0.0, TAU, 28, Color(0.95, 0.88, 0.65, 0.72), 1.8, true)

			if node.skill_id == selected_skill_id:
				draw_arc(c, radius + 3.0, 0.0, TAU, 32, Color(0.99, 0.95, 0.80, 0.98), 2.2, true)

			# Badge compacto de rango debajo/sobre el centro inferior del socket
			var badge: String = "%d/%d" % [rank, node.max_rank]
			draw_rect(Rect2(c + Vector2(-13, -7), Vector2(26, 14)), Color(0.03, 0.035, 0.045, 0.78), true)
			var badge_col := Color(0.98, 0.97, 0.92, 1.0)
			if is_max:
				badge_col = Color(0.56, 0.96, 0.64, 1.0)
			elif can_up:
				badge_col = Color(0.98, 0.84, 0.42, 1.0)
			draw_string(font, c + Vector2(-12, 4), badge, HORIZONTAL_ALIGNMENT_CENTER, 24, 10, badge_col)

			var show_caption: bool = (
				node.node_type != SkillNodeData.NodeType.NORMAL
				or node.skill_id == selected_skill_id
				or node.skill_id == hovered_skill_id
			)
			if show_caption:
				var cap_w: float = 112.0
				var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 4.0, size.x - cap_w - 4.0), c.y + radius + 2.0)
				draw_rect(Rect2(cap_pos, Vector2(cap_w, 14.0)), Color(0.03, 0.035, 0.045, 0.86), true)
				var cap_col: Color = Color(0.96, 0.84, 0.48, 0.98) if node.node_type == SkillNodeData.NodeType.KEYSTONE else Color(0.90, 0.90, 0.86, 0.96)
				draw_string(font, cap_pos + Vector2(2.0, 11.0), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 4.0, 9, cap_col)


var _header_label: Label
var _xp_bar: ProgressBar
var _points_label: Label
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _tree_canvas: SkillTreeCanvas
var _node_detail_label: Label
var _invest_skill_btn: Button
var _stats_box: VBoxContainer
var _role_summary_label: Label

var _current_char_id: StringName = &""
var _selected_skill_id: StringName = &""
var _last_prog: CharacterProgressionLogic
var _view_mode: int = ViewMode.SKILL_TREE


func _ready() -> void:
	_build_layout()
	set_view_mode(_view_mode)


func _build_layout() -> void:
	add_theme_constant_override("separation", 8)

	var top_bar_panel := PanelContainer.new()
	top_bar_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10))
	add_child(top_bar_panel)

	var top_v := VBoxContainer.new()
	top_v.add_theme_constant_override("separation", 6)
	top_bar_panel.add_child(top_v)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_v.add_child(top_row)

	_header_label = Label.new()
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 15)
	_header_label.modulate = Color(0.95, 0.88, 0.70, 1.0)
	_header_label.text = "Superviviente"
	top_row.add_child(_header_label)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 12)
	_points_label.modulate = Color(0.86, 0.88, 0.82, 1.0)
	_points_label.text = "Pts. Árbol: 0 · Pts. Stats: 0"
	top_row.add_child(_points_label)

	var xp_btn := Button.new()
	xp_btn.text = "+50 XP"
	xp_btn.tooltip_text = "Otorgar 50 XP de prueba al personaje activo"
	DarkThemeFactory.style_tactical_button(xp_btn, false)
	xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
	top_row.add_child(xp_btn)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 10)
	_xp_bar.show_percentage = false
	DarkThemeFactory.style_progress_bar(_xp_bar, Color(0.78, 0.60, 0.22, 0.96))
	top_v.add_child(_xp_bar)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)

	# Subvista 1: Árbol de Habilidades + Inspector inferior
	_left_panel = PanelContainer.new()
	_left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10))
	columns.add_child(_left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	_left_panel.add_child(left_vbox)

	_tree_canvas = SkillTreeCanvas.new()
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.node_selected.connect(_on_node_selected)
	left_vbox.add_child(_tree_canvas)

	var detail_card := PanelContainer.new()
	detail_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, Color(0.84, 0.85, 0.88, 0.98)))
	left_vbox.add_child(detail_card)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 12)
	detail_card.add_child(detail_row)

	_node_detail_label = Label.new()
	_node_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_detail_label.custom_minimum_size = Vector2(0, 52)
	_node_detail_label.add_theme_font_size_override("font_size", 12)
	detail_row.add_child(_node_detail_label)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "Invertir (+1 fijo)"
	_invest_skill_btn.custom_minimum_size = Vector2(146, 44)
	DarkThemeFactory.style_tactical_button(_invest_skill_btn, true)
	_invest_skill_btn.pressed.connect(func() -> void:
		if _current_char_id != &"" and _selected_skill_id != &"":
			skill_invest_requested.emit(_current_char_id, _selected_skill_id)
	)
	detail_row.add_child(_invest_skill_btn)

	# Subvista 2: Atributos Base + Estadísticas Efectivas
	_right_panel = PanelContainer.new()
	_right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))
	columns.add_child(_right_panel)

	var attr_cols := HBoxContainer.new()
	attr_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	attr_cols.add_theme_constant_override("separation", 16)
	_right_panel.add_child(attr_cols)

	var stats_col := VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.add_theme_constant_override("separation", 8)
	attr_cols.add_child(stats_col)

	var stat_title := Label.new()
	stat_title.text = "ATRIBUTOS DEL PERSONAJE (+5% o +4% DR)"
	stat_title.add_theme_font_size_override("font_size", 13)
	stat_title.modulate = Color(0.90, 0.78, 0.46, 1.0)
	stats_col.add_child(stat_title)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 10)
	stats_col.add_child(_stats_box)

	var role_box := PanelContainer.new()
	role_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12, Color(0.84, 0.88, 0.86, 0.98)))
	attr_cols.add_child(role_box)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.add_theme_font_size_override("font_size", 12)
	_role_summary_label.modulate = Color(0.86, 0.90, 0.84, 1.0)
	role_box.add_child(_role_summary_label)


func set_view_mode(mode: int) -> void:
	_view_mode = mode
	if _left_panel == null or _right_panel == null:
		return
	match _view_mode:
		ViewMode.SKILL_TREE:
			_left_panel.visible = true
			_right_panel.visible = false
		ViewMode.ATTRIBUTES:
			_left_panel.visible = false
			_right_panel.visible = true
		_:
			_left_panel.visible = true
			_right_panel.visible = true


func refresh(prog: CharacterProgressionLogic, char_name: String, is_active: bool) -> void:
	if prog == null:
		return
	_last_prog = prog
	_current_char_id = prog.char_id
	var active_tag: String = "ACTIVO" if is_active else "BASE / ACOMPAÑANTE"
	var cap_tag: String = " (MÁX)" if prog.level >= CharacterProgressionLogic.MAX_LEVEL else ""
	_header_label.text = "%s — %s (%s) · Nv.%d%s  [%s]" % [
		char_name,
		prog.class_data.display_name,
		prog.class_data.specialty_label,
		prog.level,
		cap_tag,
		active_tag,
	]
	_xp_bar.max_value = prog.xp_to_next
	_xp_bar.value = prog.xp
	_points_label.text = "XP %d/%d  ·  Árbol: %d  ·  Stats: %d" % [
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

	var eff: Dictionary = prog.compute_effective_stats()
	for stat_id: StringName in StatDefinitionData.STAT_ORDER:
		var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
		var is_dr: bool = (stat_id == StatDefinitionData.STAT_DAMAGE_REDUCTION)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8, Color(0.84, 0.85, 0.88, 0.94)))
		_stats_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(185, 0)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 12)
		row.add_child(bar)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(54, 28)
		DarkThemeFactory.style_tactical_button(btn, prog.can_invest_stat(stat_id))
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(_current_char_id, st_id))
		row.add_child(btn)

		if is_dr:
			var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
			lbl.text = "%s: %d%% (base 0%%)" % [StatDefinitionData.get_stat_label(stat_id), dr_pct]
			bar.min_value = 0.0
			bar.max_value = 70.0
			bar.value = float(dr_pct)
			DarkThemeFactory.style_progress_bar(bar, Color(0.38, 0.62, 0.82, 0.96))
			btn.text = "+4%"
		else:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var pct: int = lvl * 5
			lbl.text = "%s: %d (+%d%%)" % [StatDefinitionData.get_stat_label(stat_id), base_roll, pct]
			bar.min_value = 3.0
			bar.max_value = 26.0
			bar.value = float(base_roll + lvl)
			DarkThemeFactory.style_progress_bar(bar, Color(0.46, 0.68, 0.42, 0.96))
			btn.text = "+5%"


func _refresh_role_summary(prog: CharacterProgressionLogic) -> void:
	var eff: Dictionary = prog.compute_effective_stats()
	var categories_txt: String = prog.class_data.format_allowed_categories()
	var melee_name: String = GameDataCatalog.get_weapon_display_name(StringName(str(eff.get("starting_melee_id", &"crowbar"))))
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
	var lines: Array[String] = [
		"ESTADÍSTICAS EFECTIVAS",
		"",
		"• Vida máx: %.0f  |  Stamina: %.0f (%.1f/s)" % [
			float(eff.get("max_hp", 100.0)),
			float(eff.get("max_stamina", 100.0)),
			float(eff.get("stamina_regen", 20.0)),
		],
		"• Reducción de daño: %d%% (máx. 70%%)" % dr_pct,
		"• Caminar: x%.2f  |  Correr: x%.2f  |  Ruido: x%.2f" % [
			float(eff.get("walk_speed_mult", 1.0)),
			float(eff.get("sprint_speed_mult", 1.0)),
			float(eff.get("noise_mult", 1.0)),
		],
		"• Cooldown esquive: %.2fs  |  Mochila: 8x%d filas" % [
			float(eff.get("dodge_cooldown", 2.4)),
			int(eff.get("carry_grid_rows", 4)),
		],
		"• Daño Melee: x%.2f  |  Vel. Melee: x%.2f" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
		],
		"• Daño Fuego: x%.2f (Pistola x%.2f)  |  Recarga: x%.2f" % [
			float(eff.get("ranged_damage_mult", 1.0)),
			float(eff.get("pistol_damage_mult", 1.0)),
			float(eff.get("reload_speed_mult", 1.0)),
		],
		"• Críticos Melee: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [dism_pct, kd_pct, ik_pct],
		"• Eficiencia curación: x%.2f" % float(eff.get("healing_efficiency_mult", 1.0)),
		"",
		"EQUIPO PERMITIDO",
		"• Categorías de armas: %s" % categories_txt,
		"• Arma melee base: %s (sin mods)" % melee_name,
	]
	_role_summary_label.text = "\n".join(lines)
