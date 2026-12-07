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
	font: Font,
	unlock_fx: Array[Dictionary] = []
) -> void:
	if canvas == null or camera == null or cache == null:
		return
	_draw_backdrop_and_guides(canvas, camera, cache, font)
	_draw_cluster_arcs(canvas, camera, cache)
	_draw_connections(canvas, camera, cache)
	_draw_unlock_edge_surges(canvas, camera, cache, unlock_fx)
	_draw_nodes(canvas, camera, cache, selected_skill_id, hovered_skill_id, font)
	_draw_unlock_node_pulses(canvas, camera, cache, unlock_fx)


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
		var cluster_theme: int = int(nds.get("cluster_theme", 0))
		var is_stone_locked: bool = bool(nds.get("is_stone_locked", false))

		var is_notable: bool = (node.node_type == SkillNodeData.NodeType.NOTABLE)
		var is_start: bool = (node.node_type == SkillNodeData.NodeType.START)
		var is_center: bool = (node.node_type == SkillNodeData.NodeType.CENTER)
		var min_px: float = 9.5 if (is_keystone or is_start or is_center) else (8.0 if (is_notable or (is_special and not has_cluster)) else 5.2)
		var max_px: float = 48.0 if is_keystone else (40.0 if (is_notable or is_start or is_center) else 29.0)
		var world_r: float = float(cache.node_radii.get(sid, 15.0))
		var radius: float = clampf(world_r * zoom * 1.12, min_px, max_px)

		var fill_col: Color = nds["fill_col"] as Color
		var rim_col: Color = nds["rim_col"] as Color
		var icon_col: Color = nds["icon_col"] as Color
		var halo_col: Color = nds["halo_col"] as Color
		var icon_id: StringName = nds.get("icon_id", &"skill_star") as StringName

		if halo_col.a > 0.0:
			var halo_pad: float = clampf(radius * 0.38, 2.5, 9.5)
			canvas.draw_circle(c, radius + halo_pad, Color(halo_col.r, halo_col.g, halo_col.b, halo_col.a * 0.45))
		elif is_special and not has_cluster and not pending_blocked:
			canvas.draw_circle(c, radius + clampf(radius * 0.34, 2.5, 8.0), SkillTreePalette.RING_SPECIAL_HALO)

		# Sombra física bajo nodos de piedra tallada dormidos
		if is_stone_locked:
			var shadow_off := Vector2(clampf(radius * 0.10, 1.0, 2.4), clampf(radius * 0.14, 1.4, 3.2))
			canvas.draw_circle(c + shadow_off, radius * 1.02, SkillTreePalette.NODE_LOCKED_STONE_SHADOW)

		# Anillo de selección o hover estilo medallón con hueco oscuro
		if sid == selected_skill_id:
			canvas.draw_arc(c, radius + 3.4, 0.0, TAU, 36, SkillTreePalette.RING_GAP_BG, 2.6, true)
			canvas.draw_arc(c, radius + 5.6, 0.0, TAU, 36, SkillTreePalette.RING_SELECTED_COLOR, 2.2, true)
		elif sid == hovered_skill_id:
			canvas.draw_arc(c, radius + 4.0, 0.0, TAU, 32, SkillTreePalette.RING_HOVER_COLOR, 1.5, true)

		# Aro exterior arquitectónico para Keystones / Starts / Center / Especiales
		if is_keystone:
			var ks_ring: Color = SkillTreePalette.RING_KEYSTONE_BLOCKED if pending_blocked else (SkillTreePalette.RING_KEYSTONE_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_KEYSTONE_OUTER)
			var ks_r: float = radius + 3.0
			canvas.draw_arc(c, ks_r, 0.0, TAU, 36, ks_ring, clampf(1.8 * zoom + 0.6, 1.4, 2.5), true)
			if radius >= 9.0:
				for p_i: int in 8:
					var pa: float = float(p_i) * (PI * 0.25)
					var p_dir := Vector2(cos(pa), sin(pa))
					var tip_len: float = 4.6 if (p_i % 2 == 0) else 2.8
					canvas.draw_line(c + p_dir * (ks_r - 0.5), c + p_dir * (ks_r + tip_len), ks_ring, 1.5 if (p_i % 2 == 0) else 1.1, true)
		elif is_center:
			canvas.draw_arc(c, radius + 2.4, 0.0, TAU, 28, SkillTreePalette.RING_CENTER_COLOR, 1.5, true)
		elif is_start:
			var start_ring_col: Color = SkillTreePalette.RING_START_OWNED_COLOR if owned else (SkillTreePalette.RING_START_BUYABLE_COLOR if can_buy else SkillTreePalette.RING_START_IDLE_COLOR)
			canvas.draw_arc(c, radius + 2.4, 0.0, TAU, 28, start_ring_col, 1.6, true)
		elif is_special and not has_cluster:
			var sp_ring_col: Color = SkillTreePalette.RING_SPECIAL_ACTIVE if (owned or can_buy) else SkillTreePalette.RING_SPECIAL_IDLE
			var sp_r: float = radius + 3.2
			canvas.draw_arc(c, sp_r, 0.0, TAU, 8, sp_ring_col, clampf(1.6 * zoom + 0.6, 1.4, 2.2), true)
			if radius >= 8.0:
				for tick_i: int in 4:
					var ta: float = float(tick_i) * PI * 0.5
					var td := Vector2(cos(ta), sin(ta))
					var tp := Vector2(-td.y, td.x)
					var base_pt: Vector2 = c + td * (sp_r - 0.5)
					var tip_pt: Vector2 = c + td * (sp_r + 4.8)
					var mid_pt: Vector2 = c + td * (sp_r + 2.0)
					canvas.draw_line(base_pt, tip_pt, sp_ring_col, 1.6, true)
					if radius >= 11.0:
						canvas.draw_line(mid_pt - tp * 2.2, tip_pt, sp_ring_col, 1.1, true)
						canvas.draw_line(mid_pt + tp * 2.2, tip_pt, sp_ring_col, 1.1, true)
		elif is_special and has_cluster:
			var cl_col: Color = SkillTreePalette.get_cluster_accent_color(cluster_theme, owned or can_buy)
			var cl_r: float = radius + 2.5
			canvas.draw_arc(c, cl_r, 0.0, TAU, 24, Color(cl_col.r, cl_col.g, cl_col.b, cl_col.a * 0.65), clampf(1.2 * zoom + 0.4, 1.0, 1.7), true)
			if radius >= 9.0:
				for diag_i: int in 4:
					var da: float = float(diag_i) * PI * 0.5 + PI * 0.25
					var dd := Vector2(cos(da), sin(da))
					canvas.draw_line(c + dd * (cl_r - 0.5), c + dd * (cl_r + 2.8), cl_col, 1.3, true)

		# Cuerpo circular medallón
		canvas.draw_circle(c, radius, fill_col)
		var stroke_w: float = clampf(1.8 * zoom + 0.5, 1.2, 2.4)
		if is_stone_locked:
			var chisel_w: float = maxf(1.2, stroke_w * 1.05)
			canvas.draw_arc(c, radius, PI * 0.82, PI * 1.82, 16, SkillTreePalette.NODE_LOCKED_STONE_HIGHLIGHT, chisel_w, true)
			canvas.draw_arc(c, radius, -PI * 0.18, PI * 0.82, 16, SkillTreePalette.NODE_LOCKED_STONE_SHADOW, chisel_w, true)
			if radius >= 7.5:
				canvas.draw_arc(c, radius * 0.78, 0.0, TAU, 20, SkillTreePalette.NODE_LOCKED_STONE_RECESS, 1.0, true)
			if radius >= 9.5:
				var h_val: int = absi(int(String(sid).hash()))
				var a_crack: float = float(h_val % 360) * (PI / 180.0)
				var c_dir := Vector2(cos(a_crack), sin(a_crack))
				var c_perp := Vector2(-c_dir.y, c_dir.x)
				canvas.draw_line(c + c_dir * (radius * 0.52), c + c_dir * (radius * 0.92) + c_perp * (radius * 0.16), SkillTreePalette.NODE_LOCKED_STONE_CRACK, 1.0, true)
				canvas.draw_line(c - c_dir * (radius * 0.60), c - c_dir * (radius * 0.90) - c_perp * (radius * 0.12), SkillTreePalette.NODE_LOCKED_STONE_CRACK, 1.0, true)
			if pending_warn and not pending_blocked:
				canvas.draw_arc(c, radius, 0.0, TAU, 28, rim_col, stroke_w, true)
		else:
			canvas.draw_arc(c, radius, 0.0, TAU, 32, rim_col, stroke_w, true)

		if is_notable and radius >= 9.0:
			var inner_a: float = 0.25 if is_stone_locked else 0.48
			canvas.draw_arc(c, radius - maxf(2.2, stroke_w + 1.0), 0.0, TAU, 28, Color(rim_col.r, rim_col.g, rim_col.b, inner_a), 1.1, true)

		# Ícono vectorial centrado dentro del medallón
		if radius >= 7.2:
			var icon_tex: Texture2D = UiIcons.get_icon(icon_id, 48)
			if icon_tex != null:
				var icon_half: float = radius * 0.60
				var icon_rect := Rect2(c - Vector2(icon_half, icon_half), Vector2(icon_half * 2.0, icon_half * 2.0))
				canvas.draw_texture_rect(icon_tex, icon_rect, false, icon_col)

		if pending_warn and not owned and not pending_blocked:
			var badge_c: Vector2 = c + Vector2(radius * 0.72, -radius * 0.72)
			var badge_r: float = clampf(radius * 0.30, 3.4, 5.8)
			canvas.draw_circle(badge_c, badge_r + 1.2, SkillTreePalette.BADGE_WARN_RIM)
			canvas.draw_circle(badge_c, badge_r, SkillTreePalette.BADGE_WARN_BG)

		var is_focus: bool = (sid == selected_skill_id or sid == hovered_skill_id)
		if font != null and is_focus:
			var cap_w: float = 160.0
			var cap_pos := Vector2(clampf(c.x - cap_w * 0.5, 6.0, vp_size.x - cap_w - 6.0), c.y + radius + 8.0)
			canvas.draw_rect(Rect2(cap_pos, Vector2(cap_w, 16.0)), SkillTreePalette.CAPTION_BG_COLOR, true)
			canvas.draw_string(font, cap_pos + Vector2(3.0, 12.0), node.display_name, HORIZONTAL_ALIGNMENT_CENTER, cap_w - 6.0, 10, nds["cap_col"] as Color)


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
			var aw_fade: float = (1.0 - aw_t) * 0.78
			var awakened_ids: Array = fx.get("awakened_ids", []) as Array
			for aw_var: Variant in awakened_ids:
				var aw_id: StringName = aw_var as StringName
				if not screen_centers.has(aw_id):
					continue
				_draw_surge_along_edge(canvas, camera, cache, sid, aw_id, vp_size, zoom, aw_ease, aw_fade, 0.62)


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
	var glow_w: float = clampf(4.6 * zoom * 1.35, 2.4, 5.8)

	if is_cluster_arc or is_concentric_arc:
		var c_world: Vector2 = (edge["cluster_center"] as Vector2) if is_cluster_arc else Vector2.ZERO
		var r_world: float = float(edge["cluster_radius"]) if is_cluster_arc else float(edge["concentric_radius"])
		var c_px: Vector2 = camera.world_to_screen(c_world, vp_size)
		var r_px: float = r_world * zoom
		var a1: float = (p_from - c_px).angle()
		var da: float = wrapf((p_to - c_px).angle() - a1, -PI, PI)
		var ang_tail: float = a1 + da * tail_start
		var ang_head: float = a1 + da * progress
		canvas.draw_arc(c_px, r_px, ang_tail, ang_head, 16, surge_col, glow_w, true)
		head_pt = c_px + Vector2(cos(ang_head), sin(ang_head)) * r_px
	else:
		var pt_tail: Vector2 = p_from.lerp(p_to, tail_start)
		head_pt = p_from.lerp(p_to, progress)
		canvas.draw_line(pt_tail, head_pt, surge_col, glow_w, true)

	if intensity >= 0.8 and progress < 0.98:
		var orb_r: float = clampf(4.2 * zoom + 1.5, 2.8, 6.2)
		canvas.draw_circle(head_pt, orb_r * 1.6, Color(surge_col.r, surge_col.g, surge_col.b, alpha * 0.35))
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
			var pulse_r: float = base_r + expand * clampf(32.0 * zoom + 10.0, 14.0, 44.0)
			var ring_col := Color(
				SkillTreePalette.FX_RING_PULSE_COLOR.r,
				SkillTreePalette.FX_RING_PULSE_COLOR.g,
				SkillTreePalette.FX_RING_PULSE_COLOR.b,
				fade * 0.92
			)
			canvas.draw_arc(c, pulse_r, 0.0, TAU, 36, ring_col, clampf(2.4 * zoom + 0.8, 1.5, 3.2), true)
			if ring_t < 0.55:
				var inner_alpha: float = (1.0 - ring_t / 0.55) * 0.38
				canvas.draw_circle(c, base_r * (1.0 + expand * 0.35), Color(1.0, 0.95, 0.80, inner_alpha))

		if t >= 0.42:
			var aw_t: float = clampf((t - 0.42) / 0.55, 0.0, 1.0)
			var aw_exp: float = 1.0 - pow(1.0 - aw_t, 2.0)
			var aw_fade: float = (1.0 - aw_t) * 0.68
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
				canvas.draw_arc(ac, aw_base + aw_exp * clampf(14.0 * zoom + 5.0, 6.0, 20.0), 0.0, TAU, 28, aw_col, 1.6, true)
