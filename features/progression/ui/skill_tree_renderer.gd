class_name SkillTreeRenderer
extends RefCounted

## Renderizador 2D nativo optimizado para el árbol 360° (estética Dark Horror profesional):
## - Cero imágenes/texturas rasterizadas: primitivas CanvasItem y símbolos vectoriales nativos.
## - Medallones con profundidad (socket, bisel interno, brillo especular superior y relieve en íconos).
## - Líneas activas en blanco marfil nítido y rutas alcanzables en acero discreto.
## - Etiqueta flotante exclusivamente al pasar el cursor (hover), nunca fija al seleccionar.


static func draw(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	selected_skill_id: StringName,
	hovered_skill_id: StringName,
	font: Font,
	unlock_fx: Array[Dictionary] = []
) -> void:
	draw_base(canvas, camera, cache, font)
	draw_overlay(canvas, camera, cache, selected_skill_id, hovered_skill_id, font, unlock_fx)


static func draw_base(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	font: Font
) -> void:
	if canvas == null or camera == null or cache == null:
		return
	_draw_backdrop_and_guides(canvas, camera, cache, font)
	_draw_cluster_arcs(canvas, camera, cache)
	_draw_connections(canvas, camera, cache)
	_draw_nodes_base(canvas, camera, cache)


static func draw_overlay(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	selected_skill_id: StringName,
	hovered_skill_id: StringName,
	font: Font,
	unlock_fx: Array[Dictionary] = []
) -> void:
	if canvas == null or camera == null or cache == null:
		return
	_draw_unlock_edge_surges(canvas, camera, cache, unlock_fx)
	_draw_focus_rings_and_caption(canvas, camera, cache, selected_skill_id, hovered_skill_id, font)
	_draw_unlock_node_pulses(canvas, camera, cache, unlock_fx)


static func _compute_node_screen_radius(node: SkillNodeData, nds: Dictionary, cache: SkillTreeRenderCache, sid: StringName, zoom: float) -> float:
	var is_keystone: bool = bool(nds.get("is_keystone", false))
	var is_special: bool = bool(nds.get("is_special", false))
	var has_cluster: bool = bool(nds.get("has_cluster", false))
	var is_notable: bool = (node.node_type == SkillNodeData.NodeType.NOTABLE)
	var is_start: bool = (node.node_type == SkillNodeData.NodeType.START)
	var is_center: bool = (node.node_type == SkillNodeData.NodeType.CENTER)
	var min_px: float = 9.5 if (is_keystone or is_start or is_center) else (8.0 if (is_notable or (is_special and not has_cluster)) else 5.2)
	var max_px: float = 48.0 if is_keystone else (40.0 if (is_notable or is_start or is_center) else 29.0)
	var world_r: float = float(cache.node_radii.get(sid, 15.0))
	return clampf(world_r * zoom * 1.12, min_px, max_px)


static func _draw_backdrop_and_guides(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	font: Font
) -> void:
	var vp_size: Vector2 = canvas.size
	var vp_w: float = vp_size.x
	var vp_h: float = vp_size.y
	var zoom: float = camera.zoom
	canvas.draw_rect(Rect2(Vector2.ZERO, vp_size), SkillTreePalette.BG_OBSIDIAN, true)

	var cfg: SkillTreeLayoutConfig = cache.layout_config if cache.layout_config != null else SkillTreeLayoutConfig.get_default()
	var origin: Vector2 = camera.world_to_screen(Vector2.ZERO, vp_size)

	# Fondo gris pizarra con foco radial suave (sin texturas)
	var max_span: float = maxf(vp_w, vp_h)
	var spot_r: float = clampf(1750.0 * zoom, max_span * 0.50, max_span * 1.15)
	var spot_col: Color = SkillTreePalette.BG_SPOTLIGHT
	for step_i: int in 6:
		var frac: float = 1.0 - float(step_i) * 0.14
		var layer_a: float = 0.14 + float(step_i) * 0.055
		canvas.draw_circle(origin, spot_r * frac, Color(spot_col.r, spot_col.g, spot_col.b, layer_a))
	canvas.draw_circle(origin, spot_r * 0.45, SkillTreePalette.BG_CRIMSON_GLOW)

	# Grabado ritual precalculado: círculos/zócalos con viewport culling
	for bc: Dictionary in cache.bg_circles:
		if zoom < float(bc["min_zoom"]):
			continue
		var c_px: Vector2 = origin + (bc["center"] as Vector2) * zoom
		var r_px: float = float(bc["radius"]) * zoom
		if c_px.x + r_px < -12.0 or c_px.x - r_px > vp_w + 12.0 or c_px.y + r_px < -12.0 or c_px.y - r_px > vp_h + 12.0:
			continue
		var is_major: bool = bool(bc["is_major"])
		var segs: int = clampi(int(r_px * 0.28), 16, 84)
		var col: Color = SkillTreePalette.BG_INK_MAJOR if is_major else SkillTreePalette.BG_INK_FINE
		canvas.draw_arc(c_px, r_px, 0.0, TAU, segs, col, 1.3 if is_major else 1.0)
		if is_major and zoom >= 0.28 and r_px >= 14.0:
			canvas.draw_arc(c_px, r_px + 1.0, 0.0, TAU, segs, SkillTreePalette.BG_ETCH_LIGHT, 1.0)

	# Trazos rectos, estrellas, hexagramas, runas y muescas de zócalo en 1-2 llamadas GPU
	if not cache.bg_major_segments.is_empty() or not cache.bg_fine_segments.is_empty():
		canvas.draw_set_transform(origin, 0.0, Vector2(zoom, zoom))
		if not cache.bg_major_segments.is_empty():
			canvas.draw_multiline(cache.bg_major_segments, SkillTreePalette.BG_INK_MAJOR, 1.35 / maxf(0.05, zoom))
		if zoom >= 0.22 and not cache.bg_fine_segments.is_empty():
			canvas.draw_multiline(cache.bg_fine_segments, SkillTreePalette.BG_INK_FINE, 1.05 / maxf(0.05, zoom))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var ring_radii: Array[float] = cfg.ring_radii
	var hex_radii: Array[float] = cfg.hex_ring_radii
	for r_world: float in ring_radii:
		var r_px: float = r_world * zoom
		if origin.x + r_px < -16.0 or origin.x - r_px > vp_w + 16.0 or origin.y + r_px < -16.0 or origin.y - r_px > vp_h + 16.0:
			continue
		var is_hex_r: bool = false
		for hr: float in hex_radii:
			if is_equal_approx(r_world, hr):
				is_hex_r = true
				break
		var ring_col: Color = SkillTreePalette.GUIDE_HEX_RING_COLOR if is_hex_r else SkillTreePalette.GUIDE_OUTER_RING_COLOR
		var segs: int = clampi(int(r_px * 0.18), 48, 96)
		canvas.draw_arc(origin, r_px, 0.0, TAU, segs, ring_col, 1.2)

	var total_spokes: int = maxi(1, cfg.arm_count) * 2
	var spoke_step_deg: float = 360.0 / float(total_spokes)
	var minor_spoke_end_r: float = cfg.get_outer_hex_radius()
	var minor_spoke_col := Color(SkillTreePalette.GUIDE_ARM_COLOR.r, SkillTreePalette.GUIDE_ARM_COLOR.g, SkillTreePalette.GUIDE_ARM_COLOR.b, 0.22)
	for spoke_idx: int in total_spokes:
		var ang: float = deg_to_rad(cfg.arm_start_deg + float(spoke_idx) * spoke_step_deg)
		var dir := Vector2(cos(ang), sin(ang))
		var is_major_spoke: bool = (spoke_idx % 2 == 0)
		var end_r: float = cfg.arm_radius if is_major_spoke else minor_spoke_end_r
		var p_start: Vector2 = camera.world_to_screen(dir * 90.0, vp_size)
		var p_end: Vector2 = camera.world_to_screen(dir * end_r, vp_size)
		canvas.draw_line(p_start, p_end, SkillTreePalette.GUIDE_ARM_COLOR if is_major_spoke else minor_spoke_col, 1.0)

	if zoom >= cfg.min_label_zoom and font != null:
		var fsize: int = clampi(int(roundf(16.0 * clampf(zoom * 1.45, 0.55, 1.15))), 10, 16)
		var label_bounds := Rect2(Vector2(-120.0, -32.0), vp_size + Vector2(240.0, 64.0))
		for spec: Dictionary in cache.section_labels:
			var sp: Vector2 = camera.world_to_screen(spec["pos"] as Vector2, vp_size)
			if not label_bounds.has_point(sp):
				continue
			var txt: String = str(spec["text"]).to_upper()
			var box_w: float = 190.0
			canvas.draw_string(
				font,
				sp + Vector2(-box_w * 0.5, 5.0),
				txt,
				HORIZONTAL_ALIGNMENT_CENTER,
				box_w,
				fsize,
				SkillTreePalette.SECTION_LABEL_SHADOW
			)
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
				1.2
			)
			canvas.draw_circle(Vector2(sp.x, rule_y), 2.0, SkillTreePalette.GUIDE_ACCENT_COLOR)


static func _draw_cluster_arcs(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var vp_size: Vector2 = canvas.size
	var vp_w: float = vp_size.x
	var vp_h: float = vp_size.y
	var zoom: float = camera.zoom

	var sub_count: int = mini(cache.sub_rings.size(), cache.sub_ring_draw_states.size())
	for j: int in sub_count:
		var sr: Dictionary = cache.sub_rings[j]
		var sst: Dictionary = cache.sub_ring_draw_states[j]
		var sc_px: Vector2 = camera.world_to_screen(sr["center"] as Vector2, vp_size)
		var sr_px: float = float(sr["radius"]) * zoom
		if sc_px.x + sr_px < -8.0 or sc_px.x - sr_px > vp_w + 8.0 or sc_px.y + sr_px < -8.0 or sc_px.y - sr_px > vp_h + 8.0:
			continue
		var segs: int = clampi(int(sr_px * 0.50), 16, 32)
		canvas.draw_arc(sc_px, sr_px, 0.0, TAU, segs, sst["arc_col"] as Color, maxf(1.0, 1.1 * zoom))

	var count: int = mini(cache.clusters.size(), cache.cluster_draw_states.size())
	for i: int in count:
		var cl: Dictionary = cache.clusters[i]
		var st: Dictionary = cache.cluster_draw_states[i]
		var c_px: Vector2 = camera.world_to_screen(cl["center"] as Vector2, vp_size)
		var r_px: float = float(cl["radius"]) * zoom
		if c_px.x + r_px < -8.0 or c_px.x - r_px > vp_w + 8.0 or c_px.y + r_px < -8.0 or c_px.y - r_px > vp_h + 8.0:
			continue
		var ring_w: float = maxf(1.0, 1.3 * zoom)
		var segs: int = clampi(int(r_px * 0.55), 18, 36)
		canvas.draw_arc(c_px, r_px, 0.0, TAU, segs, st["arc_col"] as Color, ring_w)


static func _draw_connections(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var vp_size: Vector2 = canvas.size
	var vp_w: float = vp_size.x
	var vp_h: float = vp_size.y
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
			var is_cluster_arc: bool = bool(edge["same_cluster_ring"])
			var is_concentric_arc: bool = (not is_cluster_arc) and bool(edge.get("same_concentric_ring", false))

			var cull_pad: float = 180.0 if (is_cluster_arc or is_concentric_arc) else 48.0
			if (
				(p_a.x < -cull_pad and p_b.x < -cull_pad)
				or (p_a.x > vp_w + cull_pad and p_b.x > vp_w + cull_pad)
				or (p_a.y < -cull_pad and p_b.y < -cull_pad)
				or (p_a.y > vp_h + cull_pad and p_b.y > vp_h + cull_pad)
			):
				continue

			var line_col: Color = est["color"] as Color
			var is_common_travel: bool = bool(edge["is_common_travel"])
			var line_w: float
			match tier:
				4:
					line_w = clampf((3.6 if not is_common_travel else 3.2) * zoom * 1.4, 2.1, 4.4)
				3:
					line_w = clampf(2.3 * zoom * 1.35, 1.5, 2.8)
				2:
					line_w = clampf(2.3 * zoom * 1.3, 1.4, 2.9)
				1:
					line_w = clampf(1.9 * zoom * 1.25, 1.2, 2.4)
				_:
					line_w = clampf(2.0 * zoom * 1.25, 1.3, 2.5)

			var draw_shadow: bool = (tier >= 2)
			if is_cluster_arc or is_concentric_arc:
				var c_world: Vector2 = (edge["cluster_center"] as Vector2) if is_cluster_arc else Vector2.ZERO
				var r_world: float = float(edge["cluster_radius"]) if is_cluster_arc else float(edge["concentric_radius"])
				var c_px: Vector2 = camera.world_to_screen(c_world, vp_size)
				var r_px: float = r_world * zoom
				var a1: float = (p_a - c_px).angle()
				var da: float = wrapf((p_b - c_px).angle() - a1, -PI, PI)
				var a2: float = a1 + da
				var segs: int = clampi(int(absf(da) * r_px * 0.25), 8, 20)
				if draw_shadow:
					canvas.draw_arc(c_px, r_px, a1, a2, segs, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.2)
				canvas.draw_arc(c_px, r_px, a1, a2, segs, line_col, line_w)
			else:
				if draw_shadow:
					canvas.draw_line(p_a, p_b, SkillTreePalette.EDGE_SHADOW_COLOR, line_w + 2.2)
				canvas.draw_line(p_a, p_b, line_col, line_w)


static func _draw_nodes_base(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache
) -> void:
	var zoom: float = camera.zoom
	var vp_size: Vector2 = canvas.size
	var vp_w: float = vp_size.x
	var vp_h: float = vp_size.y
	var margin: float = 64.0
	var visible_items: Array[Dictionary] = []

	# Pasada 1: sockets de profundidad, aros de jerarquía, cuerpos y reflejo especular
	for node: SkillNodeData in cache.nodes:
		if node == null:
			continue
		var sid: StringName = node.skill_id
		if not cache.screen_centers.has(sid):
			continue
		var c: Vector2 = cache.screen_centers[sid] as Vector2
		if c.x < -margin or c.x > vp_w + margin or c.y < -margin or c.y > vp_h + margin:
			continue
		var nds: Dictionary = cache.node_draw_states.get(sid, {}) as Dictionary
		if nds.is_empty():
			continue

		var owned: bool = bool(nds["owned"])
		var can_buy: bool = bool(nds["can_buy"])
		var pending_warn: bool = bool(nds["pending_warn"])
		var pending_blocked: bool = bool(nds["pending_blocked"])
		var is_keystone: bool = bool(nds["is_keystone"])
		var is_special: bool = bool(nds.get("is_special", false))
		var has_cluster: bool = bool(nds.get("has_cluster", false))
		var cluster_theme: int = int(nds.get("cluster_theme", 0))
		var is_notable: bool = (node.node_type == SkillNodeData.NodeType.NOTABLE)
		var is_start: bool = (node.node_type == SkillNodeData.NodeType.START)
		var is_center: bool = (node.node_type == SkillNodeData.NodeType.CENTER)
		var radius: float = _compute_node_screen_radius(node, nds, cache, sid, zoom)

		var fill_col: Color = nds["fill_col"] as Color
		var rim_col: Color = nds["rim_col"] as Color
		var icon_col: Color = nds["icon_col"] as Color
		var halo_col: Color = nds["halo_col"] as Color
		var icon_id: StringName = nds.get("icon_id", &"skill_star") as StringName

		# Halo suave para nodos activos/especiales
		if halo_col.a > 0.0:
			var halo_pad: float = clampf(radius * 0.36, 2.4, 8.5)
			canvas.draw_circle(c, radius + halo_pad, Color(halo_col.r, halo_col.g, halo_col.b, halo_col.a * 0.45))
		elif is_special and not has_cluster and not pending_blocked:
			canvas.draw_circle(c, radius + clampf(radius * 0.32, 2.2, 7.5), SkillTreePalette.RING_SPECIAL_HALO)

		# Sombra de socket debajo del medallón para dar sensación física de profundidad
		var sock_off := Vector2(0.0, clampf(radius * 0.14, 1.0, 2.8))
		canvas.draw_circle(c + sock_off, radius * 1.08, SkillTreePalette.NODE_SOCKET_SHADOW)

		var segs: int = clampi(int(radius * 1.15), 14, 28)

		# Marcos exteriores de jerarquía (Keystones / Starts / Center / Especiales)
		if is_keystone:
			var ks_ring: Color = SkillTreePalette.RING_KEYSTONE_BLOCKED if pending_blocked else (SkillTreePalette.RING_KEYSTONE_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_KEYSTONE_OUTER)
			var ks_r: float = radius + 3.2
			canvas.draw_arc(c, ks_r, 0.0, TAU, segs, ks_ring, clampf(1.8 * zoom + 0.6, 1.4, 2.5))
			if radius >= 9.0:
				for p_i: int in 8:
					var pa: float = float(p_i) * (PI * 0.25)
					var p_dir := Vector2(cos(pa), sin(pa))
					var tip_len: float = 4.8 if (p_i % 2 == 0) else 2.8
					canvas.draw_line(c + p_dir * (ks_r - 0.5), c + p_dir * (ks_r + tip_len), ks_ring, 1.6 if (p_i % 2 == 0) else 1.1)
		elif is_center:
			canvas.draw_arc(c, radius + 2.6, 0.0, TAU, segs, SkillTreePalette.RING_CENTER_COLOR, 1.6)
		elif is_start:
			var start_ring_col: Color = SkillTreePalette.RING_START_OWNED_COLOR if owned else (SkillTreePalette.RING_START_BUYABLE_COLOR if can_buy else SkillTreePalette.RING_START_IDLE_COLOR)
			canvas.draw_arc(c, radius + 2.6, 0.0, TAU, segs, start_ring_col, 1.6)
		elif is_special and not has_cluster:
			var sp_ring_col: Color = SkillTreePalette.RING_SPECIAL_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_SPECIAL_IDLE
			var sp_r: float = radius + 3.2
			canvas.draw_arc(c, sp_r, 0.0, TAU, 8, sp_ring_col, clampf(1.6 * zoom + 0.6, 1.4, 2.2))
			if radius >= 8.0:
				for tick_i: int in 4:
					var ta: float = float(tick_i) * PI * 0.5
					var td := Vector2(cos(ta), sin(ta))
					var tp := Vector2(-td.y, td.x)
					var base_pt: Vector2 = c + td * (sp_r - 0.5)
					var tip_pt: Vector2 = c + td * (sp_r + 4.8)
					var mid_pt: Vector2 = c + td * (sp_r + 2.0)
					canvas.draw_line(base_pt, tip_pt, sp_ring_col, 1.6)
					if radius >= 11.0:
						canvas.draw_line(mid_pt - tp * 2.2, tip_pt, sp_ring_col, 1.1)
						canvas.draw_line(mid_pt + tp * 2.2, tip_pt, sp_ring_col, 1.1)
		elif is_special and has_cluster:
			var cl_col: Color = SkillTreePalette.get_cluster_accent_color(cluster_theme, owned or can_buy)
			var cl_r: float = radius + 2.5
			canvas.draw_arc(c, cl_r, 0.0, TAU, 16, Color(cl_col.r, cl_col.g, cl_col.b, cl_col.a * 0.65), clampf(1.2 * zoom + 0.4, 1.0, 1.7))
			if radius >= 9.0:
				for diag_i: int in 4:
					var da: float = float(diag_i) * PI * 0.5 + PI * 0.25
					var dd := Vector2(cos(da), sin(da))
					canvas.draw_line(c + dd * (cl_r - 0.5), c + dd * (cl_r + 2.8), cl_col, 1.3)

		# Cuerpo metálico con profundidad interna y brillo especular superior
		canvas.draw_circle(c, radius, fill_col)
		var stroke_w: float = clampf(1.7 * zoom + 0.5, 1.2, 2.4)
		if radius >= 8.5:
			if owned:
				canvas.draw_arc(c, radius * 0.84, PI * 0.14, PI * 0.86, 10, Color(0.0, 0.0, 0.0, 0.16), 1.2)
				canvas.draw_arc(c, radius - 1.5, -PI * 0.88, -PI * 0.12, 10, SkillTreePalette.NODE_OWNED_SHEEN, 1.4)
			else:
				canvas.draw_arc(c, radius * 0.80, 0.0, TAU, segs, SkillTreePalette.NODE_INNER_RECESS, 1.2)
				canvas.draw_arc(c, radius - 1.4, -PI * 0.86, -PI * 0.16, 10, SkillTreePalette.NODE_SPECULAR_SHEEN, 1.3)

		canvas.draw_arc(c, radius, 0.0, TAU, segs, rim_col, stroke_w)

		if is_notable and radius >= 9.0:
			canvas.draw_arc(c, radius - maxf(2.4, stroke_w + 1.1), 0.0, TAU, segs, Color(rim_col.r, rim_col.g, rim_col.b, 0.45), 1.0)

		if pending_warn and not owned and not pending_blocked:
			var badge_c: Vector2 = c + Vector2(radius * 0.72, -radius * 0.72)
			var badge_r: float = clampf(radius * 0.30, 3.2, 5.4)
			canvas.draw_circle(badge_c, badge_r + 1.1, SkillTreePalette.BADGE_WARN_RIM)
			canvas.draw_circle(badge_c, badge_r, SkillTreePalette.BADGE_WARN_BG)

		if radius >= 7.0:
			visible_items.append({
				"c": c,
				"r": radius,
				"icon_id": icon_id,
				"icon_col": icon_col,
			})

	# Pasada 2: símbolos vectoriales nativos agrupados
	for item: Dictionary in visible_items:
		var r: float = float(item["r"])
		SkillTreeVectorIcons.draw_symbol(
			canvas,
			item["icon_id"] as StringName,
			item["c"] as Vector2,
			r * 0.56,
			item["icon_col"] as Color,
			clampf(r * 0.11, 1.1, 2.1)
		)


static func _draw_focus_rings_and_caption(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	selected_skill_id: StringName,
	hovered_skill_id: StringName,
	font: Font
) -> void:
	var zoom: float = camera.zoom
	var vp_size: Vector2 = canvas.size
	var tree: SkillTreeData = cache._topo_tree
	if tree == null:
		return

	# Anillo de selección persistente (sin etiqueta flotante fija)
	if selected_skill_id != &"" and cache.screen_centers.has(selected_skill_id):
		var sel_nds: Dictionary = cache.node_draw_states.get(selected_skill_id, {}) as Dictionary
		var sel_node: SkillNodeData = tree.find_node(selected_skill_id)
		if not sel_nds.is_empty() and sel_node != null:
			var sc: Vector2 = cache.screen_centers[selected_skill_id] as Vector2
			var sr: float = _compute_node_screen_radius(sel_node, sel_nds, cache, selected_skill_id, zoom)
			canvas.draw_arc(sc, sr + 3.4, 0.0, TAU, 32, SkillTreePalette.RING_GAP_BG, 2.6)
			canvas.draw_arc(sc, sr + 5.8, 0.0, TAU, 32, SkillTreePalette.RING_SELECTED_COLOR, 2.1)
			if sr >= 9.0:
				for t_i: int in 4:
					var ta: float = float(t_i) * PI * 0.5
					var td := Vector2(cos(ta), sin(ta))
					canvas.draw_line(sc + td * (sr + 3.2), sc + td * (sr + 8.6), SkillTreePalette.RING_SELECTED_ACCENT, 1.8)

	# Anillo y etiqueta flotante EXCLUSIVOS de hover
	if hovered_skill_id != &"" and cache.screen_centers.has(hovered_skill_id):
		var hov_nds: Dictionary = cache.node_draw_states.get(hovered_skill_id, {}) as Dictionary
		var hov_node: SkillNodeData = tree.find_node(hovered_skill_id)
		if not hov_nds.is_empty() and hov_node != null:
			var hc: Vector2 = cache.screen_centers[hovered_skill_id] as Vector2
			var hr: float = _compute_node_screen_radius(hov_node, hov_nds, cache, hovered_skill_id, zoom)
			if hovered_skill_id != selected_skill_id:
				canvas.draw_arc(hc, hr + 4.2, 0.0, TAU, 28, SkillTreePalette.RING_HOVER_COLOR, 1.6)
			if font != null:
				var title_txt: String = hov_node.display_name.to_upper()
				var fsize: int = 11
				var text_sz: Vector2 = font.get_string_size(title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
				var cap_w: float = clampf(text_sz.x + 22.0, 96.0, 260.0)
				var cap_h: float = 22.0
				var prefer_y: float = hc.y + hr + 10.0
				if prefer_y + cap_h > vp_size.y - 96.0:
					prefer_y = maxf(8.0, hc.y - hr - cap_h - 10.0)
				var cap_pos := Vector2(clampf(hc.x - cap_w * 0.5, 8.0, vp_size.x - cap_w - 8.0), prefer_y)
				var shadow_rect := Rect2(cap_pos + Vector2(0.0, 2.0), Vector2(cap_w, cap_h))
				var cap_rect := Rect2(cap_pos, Vector2(cap_w, cap_h))
				canvas.draw_rect(shadow_rect, Color(0.0, 0.0, 0.0, 0.55), true)
				canvas.draw_rect(cap_rect, SkillTreePalette.CAPTION_BG_COLOR, true)
				canvas.draw_rect(cap_rect, SkillTreePalette.CAPTION_BORDER_COLOR, false, 1.0)
				canvas.draw_rect(Rect2(cap_pos, Vector2(3.0, cap_h)), SkillTreePalette.CAPTION_ACCENT_COLOR, true)
				canvas.draw_string(font, cap_pos + Vector2(6.0, 15.0), title_txt, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 10.0, fsize, hov_nds["cap_col"] as Color)


static func _draw_unlock_edge_surges(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	unlock_fx: Array[Dictionary]
) -> void:
	if unlock_fx.is_empty():
		return
	var vp_size: Vector2 = canvas.size
	var zoom: float = camera.zoom
	var screen_centers: Dictionary = cache.screen_centers
	for fx: Dictionary in unlock_fx:
		var sid: StringName = fx.get("skill_id", &"") as StringName
		if not screen_centers.has(sid):
			continue
		var dur: float = maxf(0.01, float(fx.get("duration", 0.65)))
		var t: float = clampf(float(fx.get("elapsed", 0.0)) / dur, 0.0, 1.0)
		var travel_t: float = clampf(t / 0.55, 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - travel_t, 2.5)
		var fade: float = 1.0 - smoothstep(0.35, 1.0, t)
		if fade <= 0.01:
			continue

		var source_ids: Array = fx.get("source_ids", []) as Array
		for src_var: Variant in source_ids:
			var src_id: StringName = src_var as StringName
			if not screen_centers.has(src_id):
				continue
			_draw_surge_along_edge(canvas, camera, cache, src_id, sid, vp_size, zoom, ease_t, fade, 1.0)

		if t >= 0.28:
			var aw_t: float = clampf((t - 0.28) / 0.58, 0.0, 1.0)
			var aw_ease: float = 1.0 - pow(1.0 - aw_t, 2.0)
			var aw_fade: float = (1.0 - aw_t) * 0.72
			var awakened_ids: Array = fx.get("awakened_ids", []) as Array
			for aw_var: Variant in awakened_ids:
				var aw_id: StringName = aw_var as StringName
				if not screen_centers.has(aw_id):
					continue
				_draw_surge_along_edge(canvas, camera, cache, sid, aw_id, vp_size, zoom, aw_ease, aw_fade, 0.55)


static func _draw_surge_along_edge(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	from_id: StringName,
	to_id: StringName,
	vp_size: Vector2,
	zoom: float,
	progress: float,
	alpha: float,
	intensity: float
) -> void:
	var p_from: Vector2 = cache.screen_centers[from_id] as Vector2
	var p_to: Vector2 = cache.screen_centers[to_id] as Vector2
	var ekey: String = SkillTreeSubRingDetector.make_edge_key(from_id, to_id)
	var edge: Dictionary = cache.edge_by_key.get(ekey, {}) as Dictionary
	var is_cluster_arc: bool = bool(edge.get("same_cluster_ring", false))
	var is_concentric_arc: bool = (not is_cluster_arc) and bool(edge.get("same_concentric_ring", false))

	var head_pt: Vector2
	var tail_start: float = maxf(0.0, progress - 0.42)
	var surge_col := Color(
		SkillTreePalette.FX_EDGE_SURGE_COLOR.r,
		SkillTreePalette.FX_EDGE_SURGE_COLOR.g,
		SkillTreePalette.FX_EDGE_SURGE_COLOR.b,
		alpha * intensity
	)
	var glow_w: float = clampf(4.2 * zoom * 1.3, 2.2, 5.2)

	if is_cluster_arc or is_concentric_arc:
		var c_world: Vector2 = (edge["cluster_center"] as Vector2) if is_cluster_arc else Vector2.ZERO
		var r_world: float = float(edge["cluster_radius"]) if is_cluster_arc else float(edge["concentric_radius"])
		var c_px: Vector2 = camera.world_to_screen(c_world, vp_size)
		var r_px: float = r_world * zoom
		var a1: float = (p_from - c_px).angle()
		var da: float = wrapf((p_to - c_px).angle() - a1, -PI, PI)
		var ang_tail: float = a1 + da * tail_start
		var ang_head: float = a1 + da * progress
		canvas.draw_arc(c_px, r_px, ang_tail, ang_head, 14, surge_col, glow_w)
		head_pt = c_px + Vector2(cos(ang_head), sin(ang_head)) * r_px
	else:
		var pt_tail: Vector2 = p_from.lerp(p_to, tail_start)
		head_pt = p_from.lerp(p_to, progress)
		canvas.draw_line(pt_tail, head_pt, surge_col, glow_w)

	if intensity >= 0.8 and progress < 0.98:
		var orb_r: float = clampf(4.0 * zoom + 1.4, 2.6, 5.8)
		canvas.draw_circle(head_pt, orb_r * 1.55, Color(surge_col.r, surge_col.g, surge_col.b, alpha * 0.32))
		canvas.draw_circle(head_pt, orb_r, Color(SkillTreePalette.FX_EDGE_CORE_COLOR.r, SkillTreePalette.FX_EDGE_CORE_COLOR.g, SkillTreePalette.FX_EDGE_CORE_COLOR.b, alpha))


static func _draw_unlock_node_pulses(
	canvas: Control,
	camera: SkillTreeCamera,
	cache: SkillTreeRenderCache,
	unlock_fx: Array[Dictionary]
) -> void:
	if unlock_fx.is_empty():
		return
	var zoom: float = camera.zoom
	var screen_centers: Dictionary = cache.screen_centers
	for fx: Dictionary in unlock_fx:
		var sid: StringName = fx.get("skill_id", &"") as StringName
		if not screen_centers.has(sid):
			continue
		var dur: float = maxf(0.01, float(fx.get("duration", 0.65)))
		var t: float = clampf(float(fx.get("elapsed", 0.0)) / dur, 0.0, 1.0)
		var c: Vector2 = screen_centers[sid] as Vector2
		var world_r: float = float(cache.node_radii.get(sid, 15.0))
		var base_r: float = clampf(world_r * zoom * 1.12, 6.0, 48.0)

		var ring_t: float = clampf((t - 0.10) / 0.85, 0.0, 1.0)
		if ring_t > 0.0:
			var expand: float = 1.0 - pow(1.0 - ring_t, 2.4)
			var fade: float = (1.0 - ring_t)
			var pulse_r: float = base_r + expand * clampf(30.0 * zoom + 10.0, 14.0, 42.0)
			var ring_col := Color(
				SkillTreePalette.FX_RING_PULSE_COLOR.r,
				SkillTreePalette.FX_RING_PULSE_COLOR.g,
				SkillTreePalette.FX_RING_PULSE_COLOR.b,
				fade * 0.90
			)
			canvas.draw_arc(c, pulse_r, 0.0, TAU, 28, ring_col, clampf(2.2 * zoom + 0.8, 1.4, 3.0))
			if ring_t < 0.55:
				var inner_alpha: float = (1.0 - ring_t / 0.55) * 0.34
				canvas.draw_circle(c, base_r * (1.0 + expand * 0.32), Color(0.95, 0.96, 1.0, inner_alpha))

		if t >= 0.42:
			var aw_t: float = clampf((t - 0.42) / 0.55, 0.0, 1.0)
			var aw_exp: float = 1.0 - pow(1.0 - aw_t, 2.0)
			var aw_fade: float = (1.0 - aw_t) * 0.62
			var awakened_ids: Array = fx.get("awakened_ids", []) as Array
			for aw_var: Variant in awakened_ids:
				var aw_id: StringName = aw_var as StringName
				if not screen_centers.has(aw_id):
					continue
				var ac: Vector2 = screen_centers[aw_id] as Vector2
				var aw_world_r: float = float(cache.node_radii.get(aw_id, 15.0))
				var aw_base: float = clampf(aw_world_r * zoom * 1.12, 5.5, 42.0)
				var aw_col := Color(
					SkillTreePalette.FX_AWAKEN_COLOR.r,
					SkillTreePalette.FX_AWAKEN_COLOR.g,
					SkillTreePalette.FX_AWAKEN_COLOR.b,
					aw_fade
				)
				canvas.draw_arc(ac, aw_base + aw_exp * clampf(12.0 * zoom + 5.0, 6.0, 18.0), 0.0, TAU, 22, aw_col, 1.5)
