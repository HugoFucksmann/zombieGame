class_name SkillTreeRenderer
extends RefCounted

## Renderizador puro 2D del lienzo del árbol compartido 360° estilo astrolabio táctico:
## - Fondo oscuro pizarra con título watermark sutil y guías concéntricas/radiales tenues.
## - Títulos de rama flotantes con regla decorativa.
## - Conexiones limpias en dos pasadas (bloqueadas debajo, activas/comprables encima).
## - Medallones circulares con ícono vectorial interno y aro luminoso de selección.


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
	_draw_cluster_arcs(canvas, camera, cache)
	_draw_connections(canvas, camera, cache)
	_draw_nodes(canvas, camera, cache, selected_skill_id, hovered_skill_id, font)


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

	if font != null:
		var wm_size: int = clampi(int(roundf(vp_size.x * 0.068)), 34, 88)
		var wm_y: float = vp_size.y * 0.24
		canvas.draw_string(
			font,
			Vector2(0.0, wm_y),
			"ÁRBOL DE HABILIDADES",
			HORIZONTAL_ALIGNMENT_CENTER,
			vp_size.x,
			wm_size,
			SkillTreePalette.WATERMARK_COLOR
		)

	var cfg: SkillTreeLayoutConfig = cache.layout_config if cache.layout_config != null else SkillTreeLayoutConfig.get_default()
	var origin: Vector2 = camera.world_to_screen(Vector2.ZERO, vp_size)
	var ring_radii: Array[float] = cfg.ring_radii
	var hex_radii: Array[float] = cfg.hex_ring_radii

	for r_world: float in ring_radii:
		var r_px: float = r_world * camera.zoom
		var is_hex_r: bool = false
		for hr: float in hex_radii:
			if is_equal_approx(r_world, hr):
				is_hex_r = true
				break
		var ring_col: Color = SkillTreePalette.GUIDE_HEX_RING_COLOR if is_hex_r else SkillTreePalette.GUIDE_OUTER_RING_COLOR
		canvas.draw_arc(origin, r_px, 0.0, TAU, 96, ring_col, 1.0, true)

	var total_spokes: int = maxi(1, cfg.arm_count) * 2
	var spoke_step_deg: float = 360.0 / float(total_spokes)
	var minor_spoke_end_r: float = cfg.get_outer_hex_radius()
	for spoke_idx: int in total_spokes:
		var ang: float = deg_to_rad(cfg.arm_start_deg + float(spoke_idx) * spoke_step_deg)
		var dir := Vector2(cos(ang), sin(ang))
		var is_major_spoke: bool = (spoke_idx % 2 == 0)
		var end_r: float = cfg.arm_radius if is_major_spoke else minor_spoke_end_r
		var p_start: Vector2 = camera.world_to_screen(dir * 90.0, vp_size)
		var p_end: Vector2 = camera.world_to_screen(dir * end_r, vp_size)
		var line_c: Color = SkillTreePalette.GUIDE_ARM_COLOR if is_major_spoke else Color(SkillTreePalette.GUIDE_ARM_COLOR.r, SkillTreePalette.GUIDE_ARM_COLOR.g, SkillTreePalette.GUIDE_ARM_COLOR.b, 0.045)
		canvas.draw_line(p_start, p_end, line_c, 1.0, true)

	if camera.zoom >= cfg.min_label_zoom and font != null:
		var fsize: int = clampi(int(roundf(16.0 * clampf(camera.zoom * 1.45, 0.55, 1.15))), 10, 16)
		for spec: Dictionary in cache.section_labels:
			var sp: Vector2 = camera.world_to_screen(spec["pos"] as Vector2, vp_size)
			var txt: String = str(spec["text"]).to_upper()
			var box_w: float = 190.0
			canvas.draw_string(
				font,
				sp + Vector2(-box_w * 0.5, 4.0),
				txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				box_w,
				fsize,
				SkillTreePalette.SECTION_LABEL_COLOR
			)
			var rule_half: float = clampf(float(txt.length()) * 3.4, 24.0, 74.0)
			var rule_y: float = sp.y + 9.0
			canvas.draw_line(
				Vector2(sp.x - rule_half, rule_y),
				Vector2(sp.x + rule_half, rule_y),
				SkillTreePalette.SECTION_SUB_LINE_COLOR,
				1.0,
				true
			)
			canvas.draw_circle(Vector2(sp.x, rule_y), 1.8, SkillTreePalette.GUIDE_ACCENT_COLOR)


static func _draw_cluster_arcs(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var vp_size: Vector2 = canvas.size
	var zoom: float = camera.zoom
	var sub_count: int = mini(cache.sub_rings.size(), cache.sub_ring_draw_states.size())
	for j: int in sub_count:
		var sr: Dictionary = cache.sub_rings[j]
		var sst: Dictionary = cache.sub_ring_draw_states[j]
		var sc_px: Vector2 = camera.world_to_screen(sr["center"] as Vector2, vp_size)
		var sr_px: float = float(sr["radius"]) * zoom
		canvas.draw_arc(sc_px, sr_px, 0.0, TAU, 36, sst["arc_col"] as Color, maxf(1.0, 1.1 * zoom), true)

	var count: int = mini(cache.clusters.size(), cache.cluster_draw_states.size())
	for i: int in count:
		var cl: Dictionary = cache.clusters[i]
		var st: Dictionary = cache.cluster_draw_states[i]
		var center_world: Vector2 = cl["center"] as Vector2
		var radius_world: float = float(cl["radius"])
		var arc_col: Color = st["arc_col"] as Color
		var c_px: Vector2 = camera.world_to_screen(center_world, vp_size)
		var r_px: float = radius_world * zoom
		var ring_w: float = maxf(1.0, 1.3 * zoom)
		canvas.draw_arc(c_px, r_px, 0.0, TAU, 42, arc_col, ring_w, true)


static func _draw_connections(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var vp_size: Vector2 = canvas.size
	var zoom: float = camera.zoom
	var screen_centers: Dictionary = cache.screen_centers
	var count: int = mini(cache.edges.size(), cache.edge_draw_states.size())

	# Dos pasadas: primero rutas inactivas/bloqueadas, encima rutas comprables/adquiridas
	for pass_idx: int in 2:
		for i: int in count:
			var est: Dictionary = cache.edge_draw_states[i]
			var tier: int = int(est["tier"])
			var is_active_pass: bool = (tier >= 3)
			if (pass_idx == 0 and is_active_pass) or (pass_idx == 1 and not is_active_pass):
				continue

			var edge: Dictionary = cache.edges[i]
			var id_a: StringName = edge["id_a"] as StringName
			var id_b: StringName = edge["id_b"] as StringName
			if not screen_centers.has(id_a) or not screen_centers.has(id_b):
				continue

			var p_a: Vector2 = screen_centers[id_a] as Vector2
			var p_b: Vector2 = screen_centers[id_b] as Vector2
			var line_col: Color = est["color"] as Color
			var is_common_travel: bool = bool(edge["is_common_travel"])

			var line_w: float
			match tier:
				4:
					line_w = clampf((3.8 if not is_common_travel else 3.4) * zoom * 1.45, 2.2, 4.6)
				3:
					line_w = clampf(3.0 * zoom * 1.4, 1.8, 3.6)
				1:
					line_w = clampf(2.0 * zoom * 1.3, 1.3, 2.6)
				2:
					line_w = clampf(2.4 * zoom * 1.35, 1.5, 3.0)
				_:
					line_w = clampf(2.1 * zoom * 1.3, 1.3, 2.7)

			var is_cluster_arc: bool = bool(edge["same_cluster_ring"])
			var is_concentric_arc: bool = (not is_cluster_arc) and bool(edge.get("same_concentric_ring", false))
			if is_cluster_arc or is_concentric_arc:
				var c_world: Vector2 = (edge["cluster_center"] as Vector2) if is_cluster_arc else Vector2.ZERO
				var r_world: float = float(edge["cluster_radius"]) if is_cluster_arc else float(edge["concentric_radius"])
				var c_px: Vector2 = camera.world_to_screen(c_world, vp_size)
				var r_px: float = r_world * zoom
				var segs: int = 18 if is_cluster_arc else 24
				var a1: float = (p_a - c_px).angle()
				var a2: float = a1 + wrapf((p_b - c_px).angle() - a1, -PI, PI)
				canvas.draw_arc(c_px, r_px, a1, a2, segs, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.4, true)
				canvas.draw_arc(c_px, r_px, a1, a2, segs, line_col, line_w, true)
			else:
				canvas.draw_line(p_a, p_b, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.4, true)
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
		var is_start_node: bool = bool(nds.get("is_start_node", false))
		var can_buy: bool = bool(nds["can_buy"])
		var pending_warn: bool = bool(nds["pending_warn"])
		var pending_blocked: bool = bool(nds["pending_blocked"])
		var is_keystone: bool = bool(nds["is_keystone"])
		var is_special: bool = bool(nds.get("is_special", false))
		var has_cluster: bool = bool(nds.get("has_cluster", false))

		var is_notable: bool = (node.node_type == SkillNodeData.NodeType.NOTABLE)
		var is_start: bool = (node.node_type == SkillNodeData.NodeType.START)
		var is_center: bool = (node.node_type == SkillNodeData.NodeType.CENTER)
		var min_px: float = 9.5 if (is_keystone or is_start or is_center) else (7.6 if is_notable else 5.2)
		var max_px: float = 46.0 if is_keystone else (38.0 if (is_notable or is_start or is_center) else 28.0)
		var world_r: float = float(cache.node_radii.get(sid, 15.0))
		var radius: float = clampf(world_r * zoom * 1.12, min_px, max_px)

		var fill_col: Color = nds["fill_col"] as Color
		var rim_col: Color = nds["rim_col"] as Color
		var icon_col: Color = nds["icon_col"] as Color
		var halo_col: Color = nds["halo_col"] as Color
		var icon_id: StringName = nds.get("icon_id", &"skill_star") as StringName

		if halo_col.a > 0.0:
			var halo_pad: float = clampf(radius * 0.36, 2.5, 9.0)
			canvas.draw_circle(c, radius + halo_pad, Color(halo_col.r, halo_col.g, halo_col.b, halo_col.a * 0.45))

		# Anillo de selección o hover estilo medallón con hueco oscuro
		if sid == selected_skill_id:
			canvas.draw_arc(c, radius + 3.2, 0.0, TAU, 36, SkillTreePalette.RING_GAP_BG, 2.6, true)
			canvas.draw_arc(c, radius + 5.2, 0.0, TAU, 36, SkillTreePalette.RING_SELECTED_COLOR, 2.2, true)
		elif sid == hovered_skill_id:
			canvas.draw_arc(c, radius + 3.8, 0.0, TAU, 32, SkillTreePalette.RING_HOVER_COLOR, 1.5, true)

		# Aro exterior arquitectónico para Keystones / Starts / Center / Especiales independientes
		if is_keystone:
			var ks_ring: Color = SkillTreePalette.RING_KEYSTONE_BLOCKED if pending_blocked else (SkillTreePalette.RING_KEYSTONE_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_KEYSTONE_OUTER)
			canvas.draw_arc(c, radius + 2.4, 0.0, TAU, 32, ks_ring, clampf(1.6 * zoom + 0.6, 1.2, 2.2), true)
		elif is_center:
			canvas.draw_arc(c, radius + 2.2, 0.0, TAU, 28, SkillTreePalette.RING_CENTER_COLOR, 1.4, true)
		elif is_start:
			var start_ring_col: Color = SkillTreePalette.RING_START_OWNED_COLOR if owned else (SkillTreePalette.RING_START_BUYABLE_COLOR if can_buy else SkillTreePalette.RING_START_IDLE_COLOR)
			canvas.draw_arc(c, radius + 2.2, 0.0, TAU, 28, start_ring_col, 1.5, true)
		elif is_special and not has_cluster:
			var sp_ring_col: Color = SkillTreePalette.RING_SPECIAL_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_SPECIAL_IDLE
			var sp_r: float = radius + 2.4
			canvas.draw_arc(c, sp_r, 0.0, TAU, 28, sp_ring_col, clampf(1.3 * zoom + 0.5, 1.1, 1.9), true)
			if radius >= 9.0:
				for tick_i: int in 4:
					var ta: float = float(tick_i) * PI * 0.5
					var td := Vector2(cos(ta), sin(ta))
					canvas.draw_line(c + td * (sp_r - 1.0), c + td * (sp_r + 3.2), sp_ring_col, 1.3, true)

		# Cuerpo circular medallón
		canvas.draw_circle(c, radius, fill_col)
		var stroke_w: float = clampf(1.8 * zoom + 0.5, 1.2, 2.4)
		canvas.draw_arc(c, radius, 0.0, TAU, 32, rim_col, stroke_w, true)

		if is_notable and radius >= 9.0:
			canvas.draw_arc(c, radius - maxf(2.2, stroke_w + 1.0), 0.0, TAU, 28, Color(rim_col.r, rim_col.g, rim_col.b, 0.35), 1.0, true)

		# Ícono vectorial centrado dentro del medallón
		if radius >= 7.2:
			var icon_tex: Texture2D = UiIcons.get_icon(icon_id, 48)
			if icon_tex != null:
				var icon_half: float = radius * 0.62
				var icon_rect := Rect2(c - Vector2(icon_half, icon_half), Vector2(icon_half * 2.0, icon_half * 2.0))
				canvas.draw_texture_rect(icon_tex, icon_rect, false, icon_col)

		if pending_warn and not owned and not pending_blocked:
			var badge_c: Vector2 = c + Vector2(radius * 0.72, -radius * 0.72)
			var badge_r: float = clampf(radius * 0.30, 3.4, 5.8)
			canvas.draw_circle(badge_c, badge_r + 1.2, SkillTreePalette.BADGE_WARN_RIM)
			canvas.draw_circle(badge_c, badge_r, SkillTreePalette.BADGE_WARN_BG)

		if is_start_node and (owned or can_buy) and zoom >= 0.30 and font != null:
			var tag: String = "INICIO" if owned else "ORIGEN"
			var tag_col: Color = Color(0.92, 0.94, 0.98, 0.92) if owned else SkillTreePalette.NODE_BUYABLE_RIM
			canvas.draw_string(font, Vector2(c.x - 42.0, c.y - radius - 8.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 9, tag_col)

		var is_focus: bool = (sid == selected_skill_id or sid == hovered_skill_id)
		var show_caption: bool = (
			is_focus
			or (is_keystone and zoom >= 0.52)
			or (is_notable and zoom >= 0.80)
		)
		if font != null and show_caption:
			var cap_w: float = 160.0
			var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 6.0, vp_size.x - cap_w - 6.0), c.y + radius + 8.0)
			canvas.draw_rect(Rect2(cap_pos, Vector2(cap_w, 16.0)), SkillTreePalette.CAPTION_BG_COLOR, true)
			canvas.draw_string(font, cap_pos + Vector2(3.0, 12.0), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 6.0, 10, nds["cap_col"] as Color)
