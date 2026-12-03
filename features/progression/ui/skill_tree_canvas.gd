class_name SkillTreeCanvas
extends Control

## Lienzo interactivo del árbol de habilidades por clase:
## dibuja carriles de ramas, conexiones de doble capa y sockets metálicos (Normal, Notable, Keystone),
## y gestiona hover + selección de nodos por ratón.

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

	var font: Font = ThemeDB.fallback_font
	_draw_backdrop_and_lanes(font)
	_draw_connections()
	_draw_nodes(font)


func _draw_backdrop_and_lanes(font: Font) -> void:
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(0.68, 0.70, 0.74, 0.96))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.062, 0.072, 0.96), true)

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.032, 0.42), true)
	var w_third: float = size.x / 3.0
	draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(w_third, size.y)), Color(0.22, 0.14, 0.09, 0.12), true)
	draw_rect(Rect2(Vector2(w_third, 0.0), Vector2(w_third, size.y)), Color(0.11, 0.17, 0.14, 0.12), true)
	draw_rect(Rect2(Vector2(w_third * 2.0, 0.0), Vector2(w_third, size.y)), Color(0.11, 0.14, 0.20, 0.12), true)
	draw_line(Vector2(w_third, 24.0), Vector2(w_third, size.y - 8.0), Color(0.32, 0.28, 0.22, 0.35), 1.0)
	draw_line(Vector2(w_third * 2.0, 24.0), Vector2(w_third * 2.0, size.y - 8.0), Color(0.32, 0.28, 0.22, 0.35), 1.0)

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


func _draw_connections() -> void:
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


func _draw_nodes(font: Font) -> void:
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
