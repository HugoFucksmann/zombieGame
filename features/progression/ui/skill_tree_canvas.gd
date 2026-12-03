class_name SkillTreeCanvas
extends Control

## Lienzo interactivo con pan/zoom del árbol radial compartido (174 nodos estilo PoE por clusters):
## - Caminos Comunes finos y nodos chicos de tránsito entre clusters.
## - Clusters Especiales (3 pequeños en aro + 1 Notable en borde) coloreados por tema (Daño/Defensa/Movilidad/Utilidad).
## - Keystones grandes con borde naranja intenso.
## - Rueda del ratón: zoom centrado en el cursor; arrastrar: paneo; clic: elegir nodo.

signal node_selected(skill_id: StringName)

const ZOOM_MIN: float = 0.13
const ZOOM_MAX: float = 1.85
const ZOOM_STEP: float = 1.18
const DRAG_THRESHOLD: float = 5.0

var prog: CharacterProgressionLogic
var selected_skill_id: StringName = &""
var hovered_skill_id: StringName = &""

var zoom: float = 0.30
var pan_offset: Vector2 = Vector2.ZERO

var _screen_centers: Dictionary = {} # skill_id -> Vector2 (coordenadas en pantalla)
var _last_char_id: StringName = &""
var _needs_initial_fit: bool = true

var _is_panning_drag: bool = false
var _left_pressed: bool = false
var _left_dragged: bool = false
var _left_press_pos: Vector2 = Vector2.ZERO
var _last_mouse_pos: Vector2 = Vector2.ZERO

var _bg_tex: Texture2D
var _tex_normal: Texture2D
var _tex_notable: Texture2D
var _tex_keystone: Texture2D

var _controls_bar: HBoxContainer


func _init() -> void:
	custom_minimum_size = Vector2(380, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_bg_tex = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SKILL_TREE_BG)
	_tex_normal = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NORMAL)
	_tex_notable = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NOTABLE)
	_tex_keystone = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_KEYSTONE)
	_build_overlay_controls()


func _build_overlay_controls() -> void:
	_controls_bar = HBoxContainer.new()
	_controls_bar.add_theme_constant_override("separation", 4)
	_controls_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_controls_bar.offset_left = -224.0
	_controls_bar.offset_top = 8.0
	_controls_bar.offset_right = -8.0
	_controls_bar.offset_bottom = 34.0
	_controls_bar.alignment = BoxContainer.ALIGNMENT_END
	_controls_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_bar)

	var btn_zoom_out := _make_overlay_btn("-", "Alejar árbol")
	btn_zoom_out.pressed.connect(func() -> void: _zoom_at(size * 0.5, 1.0 / ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_out)

	var btn_zoom_in := _make_overlay_btn("+", "Acercar árbol")
	btn_zoom_in.pressed.connect(func() -> void: _zoom_at(size * 0.5, ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_in)

	var btn_fit := _make_overlay_btn("Todo", "Ver el árbol completo")
	btn_fit.custom_minimum_size = Vector2(52, 24)
	btn_fit.pressed.connect(fit_tree)
	_controls_bar.add_child(btn_fit)

	var btn_start := _make_overlay_btn("Inicio", "Centrar en el inicio de tu clase")
	btn_start.custom_minimum_size = Vector2(58, 24)
	btn_start.pressed.connect(center_on_start)
	_controls_bar.add_child(btn_start)


func _make_overlay_btn(text_val: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(28, 24)
	btn.add_theme_font_size_override("font_size", 11)
	DarkThemeFactory.style_tactical_button(btn, false)
	return btn


func set_data(p_prog: CharacterProgressionLogic, p_selected: StringName) -> void:
	var char_changed: bool = (p_prog != null and p_prog.char_id != _last_char_id)
	prog = p_prog
	selected_skill_id = p_selected
	if prog != null:
		_last_char_id = prog.char_id
	if char_changed or _needs_initial_fit:
		_needs_initial_fit = false
		center_on_start()
	else:
		_recompute_screen_positions()
		queue_redraw()


func fit_tree() -> void:
	if prog == null:
		return
	var nodes: Array[SkillNodeData] = prog.get_all_skill_nodes()
	if nodes.is_empty():
		zoom = 0.52
		pan_offset = Vector2.ZERO
		_recompute_screen_positions()
		queue_redraw()
		return

	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for node: SkillNodeData in nodes:
		if node == null:
			continue
		min_p.x = minf(min_p.x, node.graph_pos.x)
		min_p.y = minf(min_p.y, node.graph_pos.y)
		max_p.x = maxf(max_p.x, node.graph_pos.x)
		max_p.y = maxf(max_p.y, node.graph_pos.y)

	var world_span := Vector2(maxf(200.0, max_p.x - min_p.x), maxf(200.0, max_p.y - min_p.y))
	var view_w: float = maxf(320.0, size.x) - 110.0
	var view_h: float = maxf(260.0, size.y) - 100.0
	var fit_z: float = minf(view_w / world_span.x, view_h / world_span.y)
	zoom = clampf(fit_z, ZOOM_MIN, 1.0)
	var world_center: Vector2 = (min_p + max_p) * 0.5
	pan_offset = -world_center * zoom
	_recompute_screen_positions()
	queue_redraw()


func center_on_start() -> void:
	if prog == null:
		return
	var start_id: StringName = prog.get_starting_skill_id()
	var start_node: SkillNodeData = prog.find_skill_node(start_id)
	if start_node == null:
		fit_tree()
		return
	var view_h: float = maxf(260.0, size.y)
	zoom = clampf(view_h / 1480.0, 0.24, 0.68)
	var focus_world: Vector2 = start_node.graph_pos * 0.72
	pan_offset = -focus_world * zoom
	_recompute_screen_positions()
	queue_redraw()


func _world_to_screen(world_pos: Vector2) -> Vector2:
	return size * 0.5 + pan_offset + world_pos * zoom


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return (screen_pos - size * 0.5 - pan_offset) / maxf(0.05, zoom)


func _zoom_at(cursor_screen: Vector2, factor: float) -> void:
	var new_zoom: float = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(new_zoom, zoom):
		return
	var world_under_cursor: Vector2 = _screen_to_world(cursor_screen)
	zoom = new_zoom
	pan_offset = cursor_screen - size * 0.5 - world_under_cursor * zoom
	_recompute_screen_positions()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if _needs_initial_fit and prog != null and size.x > 50.0 and size.y > 50.0:
			_needs_initial_fit = false
			center_on_start()
		else:
			_recompute_screen_positions()
			queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_left_pressed = false
		_left_dragged = false
		_is_panning_drag = false
		if hovered_skill_id != &"":
			hovered_skill_id = &""
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			queue_redraw()


func _recompute_screen_positions() -> void:
	_screen_centers.clear()
	if prog == null:
		return
	for node: SkillNodeData in prog.get_all_skill_nodes():
		if node == null:
			continue
		_screen_centers[node.skill_id] = _world_to_screen(node.graph_pos)


func _get_node_world_radius(node: SkillNodeData) -> float:
	match node.node_type:
		SkillNodeData.NodeType.CENTER:
			return 27.0
		SkillNodeData.NodeType.KEYSTONE:
			return 32.0
		SkillNodeData.NodeType.START:
			return 24.0
		SkillNodeData.NodeType.NOTABLE:
			return 22.5 if node.cluster_id != &"" else 19.5
		_:
			return 14.5 if node.cluster_id != &"" else 12.5


func _find_node_at(screen_pos: Vector2) -> StringName:
	if prog == null:
		return &""
	var best_id: StringName = &""
	var best_dist: float = INF
	for node: SkillNodeData in prog.get_all_skill_nodes():
		if node == null or not _screen_centers.has(node.skill_id):
			continue
		var c: Vector2 = _screen_centers[node.skill_id]
		var hit_r: float = maxf(12.0, _get_node_world_radius(node) * zoom + 5.0)
		var d: float = c.distance_to(screen_pos)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_id = node.skill_id
	return best_id


func _gui_input(event: InputEvent) -> void:
	if prog == null:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, ZOOM_STEP)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
			accept_event()
			return

		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_panning_drag = mb.pressed
			_last_mouse_pos = mb.position
			mouse_default_cursor_shape = Control.CURSOR_DRAG if _is_panning_drag else Control.CURSOR_ARROW
			accept_event()
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_pressed = true
				_left_dragged = false
				_left_press_pos = mb.position
				_last_mouse_pos = mb.position
			else:
				var was_dragged: bool = _left_dragged
				_left_pressed = false
				_left_dragged = false
				if not was_dragged:
					var hit: StringName = _find_node_at(mb.position)
					if hit != &"":
						selected_skill_id = hit
						node_selected.emit(hit)
						queue_redraw()
				var hover_after: StringName = _find_node_at(mb.position)
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover_after != &"" else Control.CURSOR_ARROW
			accept_event()
			return

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_panning_drag:
			pan_offset += mm.position - _last_mouse_pos
			_last_mouse_pos = mm.position
			_recompute_screen_positions()
			queue_redraw()
			accept_event()
			return

		if _left_pressed:
			if not _left_dragged and mm.position.distance_to(_left_press_pos) > DRAG_THRESHOLD:
				_left_dragged = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			if _left_dragged:
				pan_offset += mm.position - _last_mouse_pos
				_last_mouse_pos = mm.position
				_recompute_screen_positions()
				queue_redraw()
				accept_event()
				return

		_last_mouse_pos = mm.position
		var hit: StringName = _find_node_at(mm.position)
		if hit != hovered_skill_id:
			hovered_skill_id = hit
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != &"" else Control.CURSOR_ARROW
			queue_redraw()


func _draw() -> void:
	if prog == null:
		return
	_recompute_screen_positions()
	var font: Font = ThemeDB.fallback_font
	_draw_backdrop_and_guides(font)
	_draw_clusters(font)
	_draw_connections()
	_draw_nodes(font)
	_draw_hud_legend(font)


func _draw_backdrop_and_guides(font: Font) -> void:
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(0.62, 0.65, 0.70, 0.96))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.056, 0.068, 0.98), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.024, 0.032, 0.56), true)

	var origin: Vector2 = _world_to_screen(Vector2.ZERO)
	for r_world: float in [150.0, 810.0, 1230.0, 1670.0]:
		var r_px: float = r_world * zoom
		var is_hex_r: bool = is_equal_approx(r_world, 150.0) or is_equal_approx(r_world, 810.0)
		var ring_col: Color = Color(0.72, 0.58, 0.30, 0.18) if is_hex_r else Color(0.32, 0.36, 0.42, 0.10)
		draw_arc(origin, r_px, 0.0, TAU, 72, ring_col, 1.1, true)

	for arm_idx: int in 6:
		var ang: float = deg_to_rad(-90.0 + float(arm_idx) * 60.0)
		var p_end: Vector2 = _world_to_screen(Vector2(cos(ang), sin(ang)) * 1690.0)
		draw_line(origin, p_end, Color(0.36, 0.33, 0.26, 0.12), 1.0, true)

	if zoom >= 0.15:
		var lbl_specs: Array[Dictionary] = [
			{"pos": Vector2(0.0, -1755.0), "text": "SOLDADO (RIFLES)"},
			{"pos": Vector2(1520.0, -878.0), "text": "FRANCOTIRADOR"},
			{"pos": Vector2(1520.0, 878.0), "text": "CAZADOR (ARCOS)"},
			{"pos": Vector2(0.0, 1758.0), "text": "ASALTANTE (SUBFUSIL)"},
			{"pos": Vector2(-1520.0, 878.0), "text": "BREACHER (ESCOPETAS)"},
			{"pos": Vector2(-1520.0, -878.0), "text": "PISTOLERO"},
			{"pos": Vector2(96.0, -383.0), "text": "DISTANCIA"},
			{"pos": Vector2(383.0, -96.0), "text": "MOVILIDAD"},
			{"pos": Vector2(288.0, 272.0), "text": "MÉDICO"},
			{"pos": Vector2(-96.0, 383.0), "text": "MELEE"},
			{"pos": Vector2(-383.0, 96.0), "text": "RESISTENCIA"},
			{"pos": Vector2(-288.0, -272.0), "text": "MECÁNICO"},
		]
		var fsize: int = clampi(int(roundf(14.0 * zoom)), 9, 14)
		for spec: Dictionary in lbl_specs:
			var sp: Vector2 = _world_to_screen(spec["pos"] as Vector2)
			var txt: String = str(spec["text"])
			draw_string(
				font,
				sp + Vector2(-78.0, 4.0),
				txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				156.0,
				fsize,
				Color(0.84, 0.76, 0.54, 0.68)
			)

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.36, 0.31, 0.22, 0.90), false, 1.5)


func _draw_clusters(font: Font) -> void:
	var tree: SkillTreeData = prog.skill_tree
	if tree == null:
		return
	for summary: Dictionary in tree.get_cluster_summaries():
		var center_world: Vector2 = summary["center"] as Vector2
		var radius_world: float = float(summary["radius"])
		if radius_world <= 1.0:
			continue
		var theme: SkillNodeData.ClusterTheme = int(summary["theme"]) as SkillNodeData.ClusterTheme
		var t_col: Color = SkillNodeData.get_cluster_theme_color(theme)
		var c_nodes: Array[SkillNodeData] = summary["nodes"] as Array[SkillNodeData]

		var owned_cnt: int = 0
		var has_buyable: bool = false
		for cn: SkillNodeData in c_nodes:
			if int(prog.skill_ranks.get(cn.skill_id, 0)) > 0:
				owned_cnt += 1
			elif bool(prog.get_skill_status(cn.skill_id).get("can_buy", false)):
				has_buyable = true

		var c_px: Vector2 = _world_to_screen(center_world)
		var r_px: float = radius_world * zoom
		var fill_a: float = 0.14 if owned_cnt > 0 else (0.10 if has_buyable else 0.065)
		var ring_a: float = 0.74 if owned_cnt > 0 else (0.56 if has_buyable else 0.36)
		var ring_w: float = maxf(1.4, (2.4 if owned_cnt > 0 else 1.8) * zoom)

		draw_circle(c_px, r_px, Color(t_col.r, t_col.g, t_col.b, fill_a))
		draw_arc(c_px, r_px * 0.54, 0.0, TAU, 36, Color(t_col.r, t_col.g, t_col.b, ring_a * 0.42), maxf(1.0, 1.2 * zoom), true)
		draw_arc(c_px, r_px, 0.0, TAU, 48, Color(t_col.r, t_col.g, t_col.b, ring_a), ring_w, true)

		if zoom >= 0.24:
			var tag: String = SkillNodeData.get_cluster_theme_label(theme).to_upper()
			var tf_size: int = clampi(int(roundf(10.0 * zoom)), 8, 12)
			var tag_col := Color(t_col.r, t_col.g, t_col.b, 0.88 if owned_cnt > 0 else 0.62)
			draw_string(font, c_px + Vector2(-34.0, 4.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 68.0, tf_size, tag_col)


func _draw_connections() -> void:
	var tree: SkillTreeData = prog.skill_tree
	if tree == null:
		return
	var drawn_edges: Dictionary = {}
	for node_a: SkillNodeData in prog.get_all_skill_nodes():
		if node_a == null or not _screen_centers.has(node_a.skill_id):
			continue
		var id_a: StringName = node_a.skill_id
		var p_a: Vector2 = _screen_centers[id_a]
		var own_a: bool = int(prog.skill_ranks.get(id_a, 0)) > 0
		var st_a: Dictionary = prog.get_skill_status(id_a)

		for id_b: StringName in tree.get_neighbors(id_a):
			if not _screen_centers.has(id_b):
				continue
			var key: String = "%s|%s" % [String(id_a), String(id_b)] if String(id_a) < String(id_b) else "%s|%s" % [String(id_b), String(id_a)]
			if drawn_edges.has(key):
				continue
			drawn_edges[key] = true

			var node_b: SkillNodeData = tree.find_node(id_b)
			if node_b == null:
				continue
			var p_b: Vector2 = _screen_centers[id_b]
			var own_b: bool = int(prog.skill_ranks.get(id_b, 0)) > 0
			var st_b: Dictionary = prog.get_skill_status(id_b)

			var same_cluster_ring: bool = (
				node_a.cluster_id != &""
				and node_a.cluster_id == node_b.cluster_id
				and node_a.cluster_radius > 1.0
				and node_a.node_type != SkillNodeData.NodeType.KEYSTONE
				and node_b.node_type != SkillNodeData.NodeType.KEYSTONE
			)
			var is_common_travel: bool = (
				node_a.node_scope == SkillNodeData.NodeScope.COMMON
				and node_b.node_scope == SkillNodeData.NodeScope.COMMON
			)
			var touches_keystone: bool = (
				node_a.node_type == SkillNodeData.NodeType.KEYSTONE
				or node_b.node_type == SkillNodeData.NodeType.KEYSTONE
			)
			var touches_blocked: bool = bool(st_a.get("pending_blocked", false)) or bool(st_b.get("pending_blocked", false))

			var line_col := Color(0.34, 0.38, 0.46, 0.72)
			var line_w: float = maxf(1.1, 1.6 * zoom) if is_common_travel else maxf(1.4, 2.2 * zoom)

			if same_cluster_ring:
				var theme_col: Color = SkillNodeData.get_cluster_theme_color(node_a.cluster_theme)
				line_col = theme_col.lerp(Color(0.32, 0.36, 0.44, 1.0), 0.35)
				line_col.a = 0.80

			if own_a and own_b:
				line_col = Color(0.38, 0.88, 0.52, 0.96)
				line_w = maxf(2.0, (3.0 if is_common_travel else 3.6) * zoom)
			elif (own_a and bool(st_b.get("can_buy", false))) or (own_b and bool(st_a.get("can_buy", false))):
				line_col = Color(0.95, 0.74, 0.24, 0.94)
				line_w = maxf(1.7, (2.4 if is_common_travel else 2.8) * zoom)
			elif touches_blocked:
				line_col = Color(0.76, 0.32, 0.28, 0.90) if (own_a or own_b) else Color(0.60, 0.28, 0.28, 0.84)
				line_w = maxf(1.6, 2.4 * zoom)
			elif touches_keystone and not is_common_travel:
				line_col = Color(0.82, 0.48, 0.20, 0.78)
				line_w = maxf(1.8, 2.6 * zoom)

			if same_cluster_ring:
				var c_px: Vector2 = _world_to_screen(node_a.cluster_center)
				var r_px: float = node_a.cluster_radius * zoom
				var a1: float = (p_a - c_px).angle()
				var a2: float = a1 + wrapf((p_b - c_px).angle() - a1, -PI, PI)
				draw_arc(c_px, r_px, a1, a2, 16, Color(0.02, 0.024, 0.03, 0.90), line_w + 2.2, true)
				draw_arc(c_px, r_px, a1, a2, 16, line_col, line_w, true)
			else:
				draw_line(p_a, p_b, Color(0.02, 0.024, 0.03, 0.90), line_w + 2.0, true)
				draw_line(p_a, p_b, line_col, line_w, true)


func _draw_nodes(font: Font) -> void:
	for node: SkillNodeData in prog.get_all_skill_nodes():
		if node == null or not _screen_centers.has(node.skill_id):
			continue
		var c: Vector2 = _screen_centers[node.skill_id]
		var st: Dictionary = prog.get_skill_status(node.skill_id)
		var owned: bool = bool(st.get("owned", false))
		var is_own_start: bool = bool(st.get("is_own_start", false))
		var is_other_start: bool = bool(st.get("is_other_start", false))
		var can_buy: bool = bool(st.get("can_buy", false))
		var pending_warn: bool = bool(st.get("pending_warn", false))
		var pending_blocked: bool = bool(st.get("pending_blocked", false))

		var is_keystone: bool = (node.node_type == SkillNodeData.NodeType.KEYSTONE)
		var min_px: float = 7.5 if is_keystone else 4.6
		var max_px: float = 58.0 if is_keystone else 44.0
		var radius: float = clampf(_get_node_world_radius(node) * zoom, min_px, max_px)
		var draw_size: float = radius * 2.0

		var tex: Texture2D = _tex_normal
		if node.node_type == SkillNodeData.NodeType.NOTABLE or node.node_type == SkillNodeData.NodeType.START:
			tex = _tex_notable
		elif is_keystone or node.node_type == SkillNodeData.NodeType.CENTER:
			tex = _tex_keystone

		var tex_tint := Color(0.46, 0.49, 0.54, 0.90)
		var halo_col := Color(0, 0, 0, 0)
		if is_own_start or owned:
			tex_tint = Color(0.76, 1.06, 0.80, 1.0)
			halo_col = Color(0.32, 0.90, 0.48, 0.30)
		elif pending_blocked:
			tex_tint = Color(0.68, 0.34, 0.34, 0.86)
			halo_col = Color(0.68, 0.22, 0.22, 0.16)
		elif can_buy and pending_warn:
			tex_tint = Color(1.04, 0.78, 0.42, 1.0)
			halo_col = Color(0.95, 0.58, 0.18, 0.28)
		elif can_buy:
			tex_tint = Color(1.05, 0.90, 0.56, 1.0)
			halo_col = Color(0.96, 0.76, 0.22, 0.28)
		elif is_other_start:
			tex_tint = Color(0.46, 0.60, 0.78, 0.88)
		elif is_keystone:
			tex_tint = Color(0.64, 0.52, 0.40, 0.94)

		if halo_col.a > 0.0:
			var halo_pad: float = clampf(4.0 * zoom * 2.0, 1.8, 6.0)
			draw_circle(c, radius + halo_pad, halo_col)

		if is_keystone:
			var ks_outer: Color = Color(0.98, 0.54, 0.14, 0.98) if not pending_blocked else Color(0.84, 0.38, 0.20, 0.86)
			var ks_inner: Color = Color(1.0, 0.76, 0.32, 0.94) if (owned or can_buy) else Color(0.88, 0.48, 0.16, 0.78)
			draw_arc(c, radius + 3.0, 0.0, TAU, 24, ks_outer, maxf(2.2, 3.0 * zoom), true)
			draw_arc(c, radius + 0.8, 0.0, TAU, 24, ks_inner, maxf(1.2, 1.6 * zoom), true)
		elif node.node_type == SkillNodeData.NodeType.CENTER:
			draw_arc(c, radius + 3.0, 0.0, TAU, 8, Color(0.96, 0.82, 0.40, 0.85), 2.0, true)
		elif node.node_type == SkillNodeData.NodeType.START:
			var start_ring_col: Color = Color(0.42, 0.95, 0.58, 0.95) if is_own_start else Color(0.45, 0.66, 0.90, 0.70)
			draw_arc(c, radius + 2.5, 0.0, TAU, 6, start_ring_col, 2.0, true)
		elif node.cluster_id != &"" and node.cluster_theme != SkillNodeData.ClusterTheme.NONE:
			var tc: Color = SkillNodeData.get_cluster_theme_color(node.cluster_theme)
			var ring_w: float = maxf(1.5, 2.3 * zoom) if node.node_type == SkillNodeData.NodeType.NOTABLE else maxf(1.1, 1.5 * zoom)
			var ring_a: float = 0.92 if (owned or can_buy or node.node_type == SkillNodeData.NodeType.NOTABLE) else 0.70
			draw_arc(c, radius + 1.4, 0.0, TAU, 20, Color(tc.r, tc.g, tc.b, ring_a), ring_w, true)

		if tex != null:
			var rect := Rect2(c - Vector2(radius, radius), Vector2(draw_size, draw_size))
			draw_texture_rect(tex, rect, false, tex_tint)
		else:
			draw_circle(c, radius - 2.0, Color(0.12, 0.14, 0.18, 0.96))
			draw_arc(c, radius - 2.0, 0.0, TAU, 24, tex_tint, 2.0, true)

		if node.skill_id == hovered_skill_id and node.skill_id != selected_skill_id:
			draw_arc(c, radius + 4.2, 0.0, TAU, 28, Color(0.96, 0.90, 0.68, 0.78), 1.8, true)

		if node.skill_id == selected_skill_id:
			draw_arc(c, radius + 5.2, 0.0, TAU, 32, Color(1.0, 0.96, 0.80, 0.98), 2.4, true)

		if pending_blocked:
			var r_in: float = radius * 0.42
			draw_line(c + Vector2(-r_in, -r_in), c + Vector2(r_in, r_in), Color(0.92, 0.34, 0.32, 0.92), 2.2, true)
			draw_line(c + Vector2(r_in, -r_in), c + Vector2(-r_in, r_in), Color(0.92, 0.34, 0.32, 0.92), 2.2, true)
		elif pending_warn and not owned:
			var badge_c: Vector2 = c + Vector2(radius * 0.72, -radius * 0.72)
			draw_circle(badge_c, maxf(5.5, 7.0 * zoom), Color(0.92, 0.56, 0.16, 0.96))
			draw_string(font, badge_c + Vector2(-4.0, 4.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 8.0, 10, Color(0.08, 0.05, 0.02, 1.0))

		if is_own_start or is_other_start:
			var tag: String = "INICIO" if is_own_start else "OTRA"
			var tag_col: Color = Color(0.56, 0.98, 0.64, 0.98) if is_own_start else Color(0.64, 0.80, 0.98, 0.90)
			if zoom >= 0.34:
				draw_rect(Rect2(c + Vector2(-20, -7), Vector2(40, 13)), Color(0.03, 0.035, 0.045, 0.84), true)
				draw_string(font, c + Vector2(-19, 3), tag, HORIZONTAL_ALIGNMENT_CENTER, 38, 9, tag_col)

		var is_major: bool = (
			is_keystone
			or node.node_type == SkillNodeData.NodeType.CENTER
			or node.node_type == SkillNodeData.NodeType.START
		)
		var is_focus: bool = (node.skill_id == selected_skill_id or node.skill_id == hovered_skill_id)
		if is_focus or (is_major and zoom >= 0.48) or (node.node_type == SkillNodeData.NodeType.NOTABLE and zoom >= 0.68):
			var cap_w: float = 142.0
			var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 4.0, size.x - cap_w - 4.0), c.y + radius + 5.0)
			draw_rect(Rect2(cap_pos, Vector2(cap_w, 15.0)), Color(0.03, 0.035, 0.045, 0.90), true)
			var cap_col := Color(0.90, 0.90, 0.86, 0.96)
			if is_keystone:
				cap_col = Color(1.0, 0.72, 0.34, 0.98) if not pending_blocked else Color(0.94, 0.56, 0.48, 0.98)
			elif node.node_type == SkillNodeData.NodeType.CENTER:
				cap_col = Color(0.98, 0.86, 0.46, 0.98)
			elif pending_blocked:
				cap_col = Color(0.92, 0.54, 0.52, 0.98)
			draw_string(font, cap_pos + Vector2(2.0, 11.5), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 4.0, 9, cap_col)


func _draw_hud_legend(font: Font) -> void:
	var box_w: float = 342.0
	var box_h: float = 48.0
	var box_pos := Vector2(8.0, size.y - box_h - 8.0)
	draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), Color(0.03, 0.035, 0.045, 0.84), true)
	draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), Color(0.32, 0.28, 0.20, 0.75), false, 1.0)

	var state_items: Array[Dictionary] = [
		{"col": Color(0.38, 0.88, 0.52, 0.98), "txt": "Activo"},
		{"col": Color(0.96, 0.76, 0.24, 0.98), "txt": "Comprable"},
		{"col": Color(0.92, 0.56, 0.16, 0.98), "txt": "Pend.(!)"},
		{"col": Color(0.76, 0.30, 0.30, 0.95), "txt": "Bloq."},
		{"col": Color(0.98, 0.54, 0.14, 0.98), "txt": "Keystone"},
	]
	var x_cur: float = box_pos.x + 10.0
	var y_r1: float = box_pos.y + 11.0
	for it: Dictionary in state_items:
		draw_circle(Vector2(x_cur + 4.0, y_r1), 3.8, it["col"] as Color)
		draw_string(font, Vector2(x_cur + 10.0, y_r1 + 3.5), str(it["txt"]), HORIZONTAL_ALIGNMENT_LEFT, 60.0, 9, Color(0.88, 0.88, 0.84, 0.95))
		x_cur += 66.0

	var theme_items: Array[Dictionary] = [
		{"t": SkillNodeData.ClusterTheme.DAMAGE, "txt": "Daño"},
		{"t": SkillNodeData.ClusterTheme.DEFENSE, "txt": "Defensa"},
		{"t": SkillNodeData.ClusterTheme.MOBILITY, "txt": "Movilidad"},
		{"t": SkillNodeData.ClusterTheme.UTILITY, "txt": "Utilidad"},
	]
	x_cur = box_pos.x + 10.0
	var y_r2: float = box_pos.y + 26.0
	draw_string(font, Vector2(x_cur, y_r2 + 3.0), "Clusters:", HORIZONTAL_ALIGNMENT_LEFT, 54.0, 9, Color(0.74, 0.74, 0.72, 0.90))
	x_cur += 54.0
	for th: Dictionary in theme_items:
		var tc: Color = SkillNodeData.get_cluster_theme_color(int(th["t"]) as SkillNodeData.ClusterTheme)
		draw_circle(Vector2(x_cur + 4.0, y_r2), 3.8, tc)
		draw_string(font, Vector2(x_cur + 10.0, y_r2 + 3.5), str(th["txt"]), HORIZONTAL_ALIGNMENT_LEFT, 60.0, 9, Color(0.88, 0.88, 0.84, 0.94))
		x_cur += 68.0

	draw_string(
		font,
		Vector2(box_pos.x + 10.0, box_pos.y + 42.0),
		"Rueda: Zoom (%.0f%%) · Arrastrar: Mover · Clic: Elegir" % [zoom * 100.0],
		HORIZONTAL_ALIGNMENT_LEFT,
		box_w - 18.0,
		9,
		Color(0.70, 0.72, 0.76, 0.90)
	)
