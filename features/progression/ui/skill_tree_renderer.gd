class_name SkillTreeRenderer
extends RefCounted

## Renderizador puro 2D del lienzo del árbol compartido.
## Dibuja fondo, guías radiales, aros de cluster, conexiones, nodos y leyenda
## leyendo exclusivamente de `SkillTreeCamera`, `SkillTreeRenderCache` y `SkillTreePalette`.


static func draw(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	selected_skill_id: StringName,
	hovered_skill_id: StringName,
	font: Font
) -> void:
	if canvas == null or camera == null or cache == null:
		return
	_draw_backdrop_and_guides(canvas, camera, cache, font)
	_draw_clusters(canvas, camera, cache, font)
	_draw_connections(canvas, camera, cache)
	_draw_nodes(canvas, camera, cache, selected_skill_id, hovered_skill_id, font)
	_draw_hud_legend(canvas, camera, font)


static func _draw_backdrop_and_guides(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	font: Font
) -> void:
	var vp_size: Vector2 = canvas.size
	var bg_tex: GradientTexture2D = DarkThemeFactory.get_screen_backdrop_texture(
		SkillTreePalette.BG_TOP_COLOR,
		SkillTreePalette.BG_EDGE_COLOR
	)
	canvas.draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, vp_size), false)

	var cfg: SkillTreeLayoutConfig = cache.layout_config
	var origin: Vector2 = camera.world_to_screen(Vector2.ZERO, vp_size)
	var ring_radii: Array[float] = cfg.ring_radii if cfg != null else ([150.0, 810.0, 1230.0, 1670.0] as Array[float])
	var hex_radii: Array[float] = cfg.hex_ring_radii if cfg != null else ([150.0, 810.0] as Array[float])

	for r_world: float in ring_radii:
		var r_px: float = r_world * camera.zoom
		var is_hex_r: bool = false
		for hr: float in hex_radii:
			if is_equal_approx(r_world, hr):
				is_hex_r = true
				break
		var ring_col: Color = SkillTreePalette.GUIDE_HEX_RING_COLOR if is_hex_r else SkillTreePalette.GUIDE_OUTER_RING_COLOR
		canvas.draw_arc(origin, r_px, 0.0, TAU, 72, ring_col, 1.1, true)

	var arm_count: int = cfg.arm_count if cfg != null else 6
	var arm_start_deg: float = cfg.arm_start_deg if cfg != null else -90.0
	var arm_radius: float = cfg.arm_radius if cfg != null else 1690.0
	var arm_step_deg: float = 360.0 / float(maxi(1, arm_count))
	for arm_idx: int in arm_count:
		var ang: float = deg_to_rad(arm_start_deg + float(arm_idx) * arm_step_deg)
		var p_end: Vector2 = camera.world_to_screen(Vector2(cos(ang), sin(ang)) * arm_radius, vp_size)
		canvas.draw_line(origin, p_end, SkillTreePalette.GUIDE_ARM_COLOR, 1.0, true)

	var min_lbl_zoom: float = cfg.min_label_zoom if cfg != null else 0.15
	if camera.zoom >= min_lbl_zoom and font != null:
		var fsize: int = clampi(int(roundf(14.0 * camera.zoom)), 9, 14)
		for spec: Dictionary in cache.section_labels:
			var sp: Vector2 = camera.world_to_screen(spec["pos"] as Vector2, vp_size)
			var txt: String = str(spec["text"])
			canvas.draw_string(
				font,
				sp + Vector2(-78.0, 4.0),
				txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				156.0,
				fsize,
				SkillTreePalette.SECTION_LABEL_COLOR
			)

	canvas.draw_rect(Rect2(Vector2.ZERO, vp_size), SkillTreePalette.CANVAS_BORDER_COLOR, false, 1.5)


static func _draw_clusters(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	font: Font
) -> void:
	var vp_size: Vector2 = canvas.size
	var zoom: float = camera.zoom
	var count: int = mini(cache.clusters.size(), cache.cluster_draw_states.size())
	for i: int in count:
		var cl: Dictionary = cache.clusters[i]
		var st: Dictionary = cache.cluster_draw_states[i]
		var center_world: Vector2 = cl["center"] as Vector2
		var radius_world: float = float(cl["radius"])
		var t_col: Color = cl["theme_color"] as Color

		var owned_cnt: int = int(st["owned_cnt"])
		var fill_a: float = float(st["fill_a"])
		var ring_a: float = float(st["ring_a"])
		var ring_w: float = maxf(1.4, (2.4 if owned_cnt > 0 else 1.8) * zoom)

		var c_px: Vector2 = camera.world_to_screen(center_world, vp_size)
		var r_px: float = radius_world * zoom

		canvas.draw_circle(c_px, r_px, Color(t_col.r, t_col.g, t_col.b, fill_a))
		canvas.draw_arc(c_px, r_px * 0.54, 0.0, TAU, 36, Color(t_col.r, t_col.g, t_col.b, ring_a * 0.42), maxf(1.0, 1.2 * zoom), true)
		canvas.draw_arc(c_px, r_px, 0.0, TAU, 48, Color(t_col.r, t_col.g, t_col.b, ring_a), ring_w, true)

		if zoom >= 0.24 and font != null:
			var tag: String = str(cl["theme_tag"])
			var tf_size: int = clampi(int(roundf(10.0 * zoom)), 8, 12)
			var tag_col := Color(t_col.r, t_col.g, t_col.b, float(st["tag_a"]))
			canvas.draw_string(font, c_px + Vector2(-34.0, 4.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 68.0, tf_size, tag_col)


static func _draw_connections(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var vp_size: Vector2 = canvas.size
	var zoom: float = camera.zoom
	var screen_centers: Dictionary = cache.screen_centers
	var count: int = mini(cache.edges.size(), cache.edge_draw_states.size())

	for i: int in count:
		var edge: Dictionary = cache.edges[i]
		var id_a: StringName = edge["id_a"] as StringName
		var id_b: StringName = edge["id_b"] as StringName
		if not screen_centers.has(id_a) or not screen_centers.has(id_b):
			continue

		var p_a: Vector2 = screen_centers[id_a] as Vector2
		var p_b: Vector2 = screen_centers[id_b] as Vector2
		var est: Dictionary = cache.edge_draw_states[i]
		var line_col: Color = est["color"] as Color
		var tier: int = int(est["tier"])
		var is_common_travel: bool = bool(edge["is_common_travel"])

		var line_w: float
		match tier:
			4:
				line_w = maxf(2.0, (3.0 if is_common_travel else 3.6) * zoom)
			3:
				line_w = maxf(1.7, (2.4 if is_common_travel else 2.8) * zoom)
			1:
				line_w = maxf(1.6, 2.4 * zoom)
			2:
				line_w = maxf(1.8, 2.6 * zoom)
			_:
				line_w = maxf(1.1, 1.6 * zoom) if is_common_travel else maxf(1.4, 2.2 * zoom)

		if bool(edge["same_cluster_ring"]):
			var c_px: Vector2 = camera.world_to_screen(edge["cluster_center"] as Vector2, vp_size)
			var r_px: float = float(edge["cluster_radius"]) * zoom
			var a1: float = (p_a - c_px).angle()
			var a2: float = a1 + wrapf((p_b - c_px).angle() - a1, -PI, PI)
			canvas.draw_arc(c_px, r_px, a1, a2, 16, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.2, true)
			canvas.draw_arc(c_px, r_px, a1, a2, 16, line_col, line_w, true)
		else:
			canvas.draw_line(p_a, p_b, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.0, true)
			canvas.draw_line(p_a, p_b, line_col, line_w, true)


static func _draw_nodes(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	selected_skill_id: StringName,
	hovered_skill_id: StringName,
	font: Font
) -> void:
	var zoom: float = camera.zoom
	var vp_size: Vector2 = canvas.size

	for node: SkillNodeData in cache.nodes:
		if node == null or not cache.screen_centers.has(node.skill_id):
			continue
		var sid: StringName = node.skill_id
		var c: Vector2 = cache.screen_centers[sid] as Vector2
		var nds: Dictionary = cache.node_draw_states.get(sid, {}) as Dictionary
		if nds.is_empty():
			continue

		var owned: bool = bool(nds["owned"])
		var is_own_start: bool = bool(nds["is_own_start"])
		var is_other_start: bool = bool(nds["is_other_start"])
		var can_buy: bool = bool(nds["can_buy"])
		var pending_warn: bool = bool(nds["pending_warn"])
		var pending_blocked: bool = bool(nds["pending_blocked"])
		var is_keystone: bool = bool(nds["is_keystone"])

		var min_px: float = 7.5 if is_keystone else 4.6
		var max_px: float = 58.0 if is_keystone else 44.0
		var world_r: float = float(cache.node_radii.get(sid, 12.5))
		var radius: float = clampf(world_r * zoom, min_px, max_px)

		var tex_tint: Color = nds["tex_tint"] as Color
		var halo_col: Color = nds["halo_col"] as Color

		if halo_col.a > 0.0:
			var halo_pad: float = clampf(4.2 * zoom * 2.0, 2.0, 7.5)
			canvas.draw_circle(c, radius + halo_pad * 1.45, Color(halo_col.r, halo_col.g, halo_col.b, halo_col.a * 0.42))
			canvas.draw_circle(c, radius + halo_pad * 0.72, halo_col)

		if is_keystone:
			var ks_outer: Color = SkillTreePalette.RING_KEYSTONE_OUTER if not pending_blocked else SkillTreePalette.RING_KEYSTONE_BLOCKED
			var ks_inner: Color = SkillTreePalette.RING_KEYSTONE_INNER_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_KEYSTONE_INNER_IDLE
			canvas.draw_arc(c, radius + 3.2, 0.0, TAU, 24, ks_outer, maxf(2.2, 3.0 * zoom), true)
			canvas.draw_arc(c, radius + 0.8, 0.0, TAU, 24, ks_inner, maxf(1.2, 1.6 * zoom), true)
		elif node.node_type == SkillNodeData.NodeType.CENTER:
			canvas.draw_arc(c, radius + 3.0, 0.0, TAU, 8, SkillTreePalette.RING_CENTER_COLOR, 2.0, true)
		elif node.node_type == SkillNodeData.NodeType.START:
			var start_ring_col: Color = SkillTreePalette.RING_OWN_START_COLOR if is_own_start else SkillTreePalette.RING_OTHER_START_COLOR
			canvas.draw_arc(c, radius + 2.5, 0.0, TAU, 6, start_ring_col, 2.0, true)
		elif bool(nds["has_cluster_theme"]):
			var tc: Color = nds["cluster_theme_col"] as Color
			var ring_w: float = maxf(1.5, 2.3 * zoom) if node.node_type == SkillNodeData.NodeType.NOTABLE else maxf(1.1, 1.5 * zoom)
			var ring_a: float = 0.92 if (owned or can_buy or node.node_type == SkillNodeData.NodeType.NOTABLE) else 0.70
			canvas.draw_arc(c, radius + 1.4, 0.0, TAU, 20, Color(tc.r, tc.g, tc.b, ring_a), ring_w, true)

		_draw_vector_node_shape(canvas, c, radius, node.node_type, owned, can_buy, tex_tint, zoom)

		if sid == hovered_skill_id and sid != selected_skill_id:
			canvas.draw_arc(c, radius + 4.4, 0.0, TAU, 28, SkillTreePalette.RING_HOVER_COLOR, 1.8, true)

		if sid == selected_skill_id:
			canvas.draw_arc(c, radius + 5.6, 0.0, TAU, 32, SkillTreePalette.RING_SELECTED_COLOR, 2.4, true)

		if pending_blocked:
			var r_in: float = radius * 0.42
			canvas.draw_line(c + Vector2(-r_in, -r_in), c + Vector2(r_in, r_in), SkillTreePalette.CROSS_BLOCKED_COLOR, 2.2, true)
			canvas.draw_line(c + Vector2(r_in, -r_in), c + Vector2(-r_in, r_in), SkillTreePalette.CROSS_BLOCKED_COLOR, 2.2, true)
		elif pending_warn and not owned:
			var badge_c: Vector2 = c + Vector2(radius * 0.72, -radius * 0.72)
			canvas.draw_circle(badge_c, maxf(5.5, 7.0 * zoom), SkillTreePalette.BADGE_WARN_BG)
			if font != null:
				canvas.draw_string(font, badge_c + Vector2(-4.0, 4.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 8.0, 10, SkillTreePalette.BADGE_WARN_TEXT)

		if (is_own_start or is_other_start) and zoom >= 0.34 and font != null:
			var tag: String = "INICIO" if is_own_start else "OTRA"
			var tag_col: Color = Color(0.56, 0.98, 0.64, 0.98) if is_own_start else Color(0.64, 0.80, 0.98, 0.90)
			canvas.draw_rect(Rect2(c + Vector2(-20, -7), Vector2(40, 13)), SkillTreePalette.TAG_BG_COLOR, true)
			canvas.draw_string(font, c + Vector2(-19, 3), tag, HORIZONTAL_ALIGNMENT_CENTER, 38, 9, tag_col)

		var is_major: bool = (
			is_keystone
			or node.node_type == SkillNodeData.NodeType.CENTER
			or node.node_type == SkillNodeData.NodeType.START
		)
		var is_focus: bool = (sid == selected_skill_id or sid == hovered_skill_id)
		if font != null and (is_focus or (is_major and zoom >= 0.48) or (node.node_type == SkillNodeData.NodeType.NOTABLE and zoom >= 0.68)):
			var cap_w: float = 142.0
			var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 4.0, vp_size.x - cap_w - 4.0), c.y + radius + 5.0)
			canvas.draw_rect(Rect2(cap_pos, Vector2(cap_w, 15.0)), SkillTreePalette.CAPTION_BG_COLOR, true)
			canvas.draw_string(font, cap_pos + Vector2(2.0, 11.5), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 4.0, 9, nds["cap_col"] as Color)


static func _draw_hud_legend(canvas: Control, camera: SkillTreeCamera, font: Font) -> void:
	if font == null:
		return
	var box_w: float = 342.0
	var box_h: float = 48.0
	var box_pos := Vector2(8.0, canvas.size.y - box_h - 8.0)
	canvas.draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), SkillTreePalette.TAG_BG_COLOR, true)
	canvas.draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), SkillTreePalette.LEGEND_BORDER_COLOR, false, 1.0)

	var x_cur: float = box_pos.x + 10.0
	var y_r1: float = box_pos.y + 11.0
	for it: Dictionary in SkillTreePalette.STATE_LEGEND_ITEMS:
		canvas.draw_circle(Vector2(x_cur + 4.0, y_r1), 3.8, it["col"] as Color)
		canvas.draw_string(font, Vector2(x_cur + 10.0, y_r1 + 3.5), str(it["txt"]), HORIZONTAL_ALIGNMENT_LEFT, 60.0, 9, Color(0.88, 0.88, 0.84, 0.95))
		x_cur += 66.0

	x_cur = box_pos.x + 10.0
	var y_r2: float = box_pos.y + 26.0
	canvas.draw_string(font, Vector2(x_cur, y_r2 + 3.0), "Clusters:", HORIZONTAL_ALIGNMENT_LEFT, 54.0, 9, Color(0.74, 0.74, 0.72, 0.90))
	x_cur += 54.0
	for t_val: int in SkillTreePalette.THEME_LEGEND_ORDER:
		var theme: SkillNodeData.ClusterTheme = t_val as SkillNodeData.ClusterTheme
		var tc: Color = SkillTreePalette.get_cluster_theme_color(theme)
		var txt: String = SkillTreePalette.get_cluster_theme_label(theme)
		canvas.draw_circle(Vector2(x_cur + 4.0, y_r2), 3.8, tc)
		canvas.draw_string(font, Vector2(x_cur + 10.0, y_r2 + 3.5), txt, HORIZONTAL_ALIGNMENT_LEFT, 60.0, 9, Color(0.88, 0.88, 0.84, 0.94))
		x_cur += 68.0

	canvas.draw_string(
		font,
		Vector2(box_pos.x + 10.0, box_pos.y + 42.0),
		"Rueda: Zoom (%.0f%%) · Arrastrar: Mover · Clic: Elegir" % [camera.zoom * 100.0],
		HORIZONTAL_ALIGNMENT_LEFT,
		box_w - 18.0,
		9,
		Color(0.70, 0.72, 0.76, 0.90)
	)


static func _draw_vector_node_shape(
	canvas: Control,
	center: Vector2,
	radius: float,
	node_type: SkillNodeData.NodeType,
	owned: bool,
	can_buy: bool,
	rim_col: Color,
	zoom: float
) -> void:
	var core_r: float = maxf(3.0, radius - 1.5)
	var fill_mix: float = 0.24 if owned else (0.12 if can_buy else 0.04)
	var core_fill: Color = SkillTreePalette.NODE_BASE_FILL.lerp(rim_col, fill_mix)
	var stroke_w: float = clampf(1.8 * zoom, 1.4, 2.6)

	match node_type:
		SkillNodeData.NodeType.KEYSTONE:
			_draw_polygon_outline(canvas, center, core_r, 6, 0.0, core_fill, rim_col, stroke_w)
			_draw_polygon_outline(canvas, center, core_r * 0.56, 4, 0.0, core_fill.lerp(rim_col, 0.20), Color(rim_col.r, rim_col.g, rim_col.b, 0.78), maxf(1.0, stroke_w * 0.75))
		SkillNodeData.NodeType.NOTABLE:
			_draw_polygon_outline(canvas, center, core_r, 8, PI / 8.0, core_fill, rim_col, stroke_w)
			if owned or can_buy:
				canvas.draw_arc(center, core_r * 0.46, 0.0, TAU, 16, Color(rim_col.r, rim_col.g, rim_col.b, 0.72), maxf(1.0, stroke_w * 0.65), true)
		SkillNodeData.NodeType.START:
			_draw_polygon_outline(canvas, center, core_r, 6, -PI * 0.5, core_fill, rim_col, stroke_w)
			canvas.draw_arc(center, core_r * 0.52, 0.0, TAU, 16, Color(rim_col.r, rim_col.g, rim_col.b, 0.65), 1.2, true)
		SkillNodeData.NodeType.CENTER:
			_draw_polygon_outline(canvas, center, core_r, 8, 0.0, core_fill, rim_col, stroke_w)
			canvas.draw_circle(center, maxf(2.2, core_r * 0.34), rim_col)
		_:
			canvas.draw_circle(center, core_r, core_fill)
			canvas.draw_arc(center, core_r, 0.0, TAU, 22, rim_col, stroke_w, true)
			if owned or can_buy:
				canvas.draw_circle(center, maxf(1.8, core_r * 0.34), rim_col)


static func _draw_polygon_outline(
	canvas: Control,
	center: Vector2,
	radius: float,
	sides: int,
	angle_offset: float,
	fill_col: Color,
	border_col: Color,
	border_w: float
) -> void:
	if sides < 3 or radius <= 0.5:
		return
	var pts := PackedVector2Array()
	pts.resize(sides + 1)
	for i: int in sides:
		var ang: float = angle_offset + (TAU * float(i)) / float(sides)
		pts[i] = center + Vector2(cos(ang), sin(ang)) * radius
	pts[sides] = pts[0]
	canvas.draw_colored_polygon(pts.slice(0, sides), fill_col)
	canvas.draw_polyline(pts, border_col, border_w, true)
