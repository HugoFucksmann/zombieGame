class_name SkillTreeRenderCache
extends RefCounted

## Caché multinivel para el renderizado del árbol compartido:
## 1) Topología estática: aristas deduplicadas, clusters, etiquetas de sección, radios e íconos.
## 2) Estado de progresión: `get_skill_status()` y paleta calculados 1 sola vez por cambio real
##    de ranks/puntos/personaje (cero búsquedas repetidas durante pan, zoom o hover).
## 3) Proyección a pantalla: recalculada solo cuando cambian cámara, viewport o topología.

var layout_config: SkillTreeLayoutConfig
var nodes: Array[SkillNodeData] = []
var node_radii: Dictionary = {} # StringName -> float
var node_icons: Dictionary = {} # StringName -> StringName
var section_labels: Array[Dictionary] = []
var clusters: Array[Dictionary] = []
var sub_rings: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var edge_by_key: Dictionary = {} # String -> Dictionary

var status_by_id: Dictionary = {} # StringName -> Dictionary
var node_draw_states: Dictionary = {} # StringName -> Dictionary
var cluster_draw_states: Array[Dictionary] = []
var sub_ring_draw_states: Array[Dictionary] = []
var edge_draw_states: Array[Dictionary] = []
var screen_centers: Dictionary = {} # StringName -> Vector2

var bg_circles: Array[Dictionary] = [] # {center, radius, is_major, min_zoom}
var bg_major_segments: PackedVector2Array = PackedVector2Array()
var bg_fine_segments: PackedVector2Array = PackedVector2Array()

var _topo_tree: SkillTreeData
var _topo_node_count: int = -1
var _topo_version: int = 0

var _prog_dirty: bool = true
var _prog_char_id: StringName = &""
var _prog_points: int = -1
var _prog_ranks_hash: int = -1
var _prog_topo_version: int = -1

var _proj_dirty: bool = true
var _proj_zoom: float = -1.0
var _proj_pan: Vector2 = Vector2(INF, INF)
var _proj_viewport: Vector2 = Vector2(-1.0, -1.0)
var _proj_topo_version: int = -1


func mark_progression_dirty() -> void:
	_prog_dirty = true


func mark_projection_dirty() -> void:
	_proj_dirty = true


func sync(prog: CharacterProgressionLogic, camera: SkillTreeCamera, viewport_size: Vector2) -> void:
	if prog == null:
		return
	var tree: SkillTreeData = prog.skill_tree
	sync_topology(tree)
	sync_progression(prog)
	sync_screen_positions(camera, viewport_size)


func sync_topology(tree: SkillTreeData) -> void:
	var all_nodes: Array[SkillNodeData] = tree.nodes if tree != null else ([] as Array[SkillNodeData])
	if tree == _topo_tree and all_nodes.size() == _topo_node_count:
		return

	_topo_tree = tree
	_topo_node_count = all_nodes.size()
	_topo_version += 1
	_prog_dirty = true
	_proj_dirty = true

	nodes = all_nodes
	node_radii.clear()
	node_icons.clear()
	clusters.clear()
	sub_rings.clear()
	edges.clear()
	edge_by_key.clear()
	section_labels.clear()
	bg_circles.clear()
	bg_major_segments = PackedVector2Array()
	bg_fine_segments = PackedVector2Array()

	if tree != null and tree.layout_config != null:
		layout_config = tree.layout_config
	else:
		layout_config = GameDataCatalog.load_tree_layout_config()

	if tree == null:
		return

	section_labels = tree.get_section_labels()

	for node: SkillNodeData in nodes:
		if node != null and node.skill_id != &"":
			node_radii[node.skill_id] = SkillTreePalette.get_node_world_radius(node)
			node_icons[node.skill_id] = SkillTreeIconMapper.resolve_icon_id(node)

	for summary: Dictionary in tree.get_cluster_summaries():
		var radius_world: float = float(summary.get("radius", 0.0))
		if radius_world <= 1.0:
			continue
		clusters.append({
			"center": summary["center"] as Vector2,
			"radius": radius_world,
			"theme": int(summary.get("theme", 0)),
			"nodes": summary["nodes"] as Array[SkillNodeData],
		})

	var detected: Dictionary = SkillTreeSubRingDetector.detect(tree, nodes)
	sub_rings = detected["sub_rings"] as Array[Dictionary]
	var sub_ring_by_edge: Dictionary = detected["edge_map"] as Dictionary

	var seen_edges: Dictionary = {}
	for node_a: SkillNodeData in nodes:
		if node_a == null or node_a.skill_id == &"":
			continue
		var id_a: StringName = node_a.skill_id
		for id_b: StringName in tree.get_neighbors(id_a):
			var key: String = SkillTreeSubRingDetector.make_edge_key(id_a, id_b)
			if seen_edges.has(key):
				continue
			seen_edges[key] = true
			var node_b: SkillNodeData = tree.find_node(id_b)
			if node_b == null:
				continue

			var same_cluster_ring: bool = (
				node_a.cluster_id != &""
				and node_a.cluster_id == node_b.cluster_id
				and node_a.cluster_radius > 1.0
				and node_a.node_type != SkillNodeData.NodeType.KEYSTONE
				and node_b.node_type != SkillNodeData.NodeType.KEYSTONE
			)
			var cl_center: Vector2 = node_a.cluster_center
			var cl_radius: float = node_a.cluster_radius
			if not same_cluster_ring and sub_ring_by_edge.has(key):
				var sr_info: Dictionary = sub_ring_by_edge[key] as Dictionary
				same_cluster_ring = true
				cl_center = sr_info["center"] as Vector2
				cl_radius = float(sr_info["radius"])
			var r_a: float = node_a.graph_pos.length()
			var r_b: float = node_b.graph_pos.length()
			var ang_diff: float = absf(wrapf(node_a.graph_pos.angle() - node_b.graph_pos.angle(), -PI, PI))
			var same_concentric_ring: bool = (
				not same_cluster_ring
				and r_a > 100.0
				and absf(r_a - r_b) <= 3.0
				and ang_diff > 0.05
				and ang_diff <= deg_to_rad(72.0)
			)
			var is_common_travel: bool = (
				node_a.node_scope == SkillNodeData.NodeScope.COMMON
				and node_b.node_scope == SkillNodeData.NodeScope.COMMON
			)
			var touches_keystone: bool = (
				node_a.node_type == SkillNodeData.NodeType.KEYSTONE
				or node_b.node_type == SkillNodeData.NodeType.KEYSTONE
			)

			var edge_dict := {
				"id_a": id_a,
				"id_b": id_b,
				"same_cluster_ring": same_cluster_ring,
				"same_concentric_ring": same_concentric_ring,
				"concentric_radius": (r_a + r_b) * 0.5,
				"is_common_travel": is_common_travel,
				"touches_keystone": touches_keystone,
				"cluster_center": cl_center,
				"cluster_radius": cl_radius,
			}
			edges.append(edge_dict)
			edge_by_key[key] = edge_dict

	_build_ritual_backdrop_geometry()


func sync_progression(prog: CharacterProgressionLogic) -> void:
	if prog == null:
		return
	var ranks_hash: int = prog.skill_ranks.hash()
	if (
		not _prog_dirty
		and _prog_topo_version == _topo_version
		and _prog_char_id == prog.char_id
		and _prog_points == prog.available_skill_points
		and _prog_ranks_hash == ranks_hash
	):
		return

	_prog_dirty = false
	_prog_topo_version = _topo_version
	_prog_char_id = prog.char_id
	_prog_points = prog.available_skill_points
	_prog_ranks_hash = ranks_hash

	status_by_id.clear()
	node_draw_states.clear()
	cluster_draw_states.clear()
	sub_ring_draw_states.clear()
	edge_draw_states.clear()

	for node: SkillNodeData in nodes:
		if node == null or node.skill_id == &"":
			continue
		var sid: StringName = node.skill_id
		var st: Dictionary = prog.get_skill_status(sid)
		status_by_id[sid] = st
		var icon_id: StringName = node_icons.get(sid, &"skill_star") as StringName
		node_draw_states[sid] = _build_node_draw_state(node, st, icon_id)

	for cl: Dictionary in clusters:
		var cl_nodes: Array[SkillNodeData] = cl["nodes"] as Array[SkillNodeData]
		var cl_theme: int = int(cl.get("theme", 0))
		var arc_state: Dictionary = _resolve_ring_arc_state(
			cl_nodes,
			prog.skill_ranks,
			status_by_id,
			SkillTreePalette.CLUSTER_ARC_IDLE_COLOR,
			SkillTreePalette.CLUSTER_ARC_OWNED_COLOR,
			SkillTreePalette.CLUSTER_ARC_BUYABLE_COLOR
		)
		arc_state["arc_col"] = SkillTreePalette.get_cluster_arc_color(
			cl_theme,
			int(arc_state["owned_cnt"]),
			bool(arc_state["has_buyable"])
		)
		cluster_draw_states.append(arc_state)

	for sr: Dictionary in sub_rings:
		sub_ring_draw_states.append(_resolve_ring_arc_state(
			sr["nodes"] as Array[SkillNodeData],
			prog.skill_ranks,
			status_by_id,
			SkillTreePalette.SUB_RING_ARC_IDLE_COLOR,
			SkillTreePalette.SUB_RING_ARC_OWNED_COLOR,
			SkillTreePalette.SUB_RING_ARC_BUYABLE_COLOR
		))

	for edge: Dictionary in edges:
		var id_a: StringName = edge["id_a"] as StringName
		var id_b: StringName = edge["id_b"] as StringName
		var own_a: bool = int(prog.skill_ranks.get(id_a, 0)) > 0
		var own_b: bool = int(prog.skill_ranks.get(id_b, 0)) > 0
		var st_a: Dictionary = status_by_id.get(id_a, {}) as Dictionary
		var st_b: Dictionary = status_by_id.get(id_b, {}) as Dictionary
		var is_common_travel: bool = bool(edge["is_common_travel"])
		var touches_keystone: bool = bool(edge["touches_keystone"])
		var touches_blocked: bool = bool(st_a.get("pending_blocked", false)) or bool(st_b.get("pending_blocked", false))

		var col: Color = SkillTreePalette.EDGE_DEFAULT_COLOR
		var tier: int = 0 # 0=default, 1=blocked, 2=keystone, 3=buyable, 4=owned
		if own_a and own_b:
			col = SkillTreePalette.EDGE_OWNED_COLOR
			tier = 4
		elif (own_a and bool(st_b.get("can_buy", false))) or (own_b and bool(st_a.get("can_buy", false))):
			col = SkillTreePalette.EDGE_BUYABLE_COLOR
			tier = 3
		elif touches_blocked:
			col = SkillTreePalette.EDGE_BLOCKED_ACTIVE_COLOR if (own_a or own_b) else SkillTreePalette.EDGE_BLOCKED_COLOR
			tier = 1
		elif touches_keystone and not is_common_travel:
			col = SkillTreePalette.EDGE_KEYSTONE_COLOR
			tier = 2

		edge_draw_states.append({
			"color": col,
			"tier": tier,
		})


func sync_screen_positions(camera: SkillTreeCamera, viewport_size: Vector2) -> void:
	if camera == null:
		return
	if (
		not _proj_dirty
		and _proj_topo_version == _topo_version
		and is_equal_approx(_proj_zoom, camera.zoom)
		and _proj_pan.is_equal_approx(camera.pan_offset)
		and _proj_viewport.is_equal_approx(viewport_size)
	):
		return

	_proj_dirty = false
	_proj_topo_version = _topo_version
	_proj_zoom = camera.zoom
	_proj_pan = camera.pan_offset
	_proj_viewport = viewport_size

	screen_centers.clear()
	for node: SkillNodeData in nodes:
		if node == null:
			continue
		screen_centers[node.skill_id] = camera.world_to_screen(node.graph_pos, viewport_size)


func find_node_at(screen_pos: Vector2, zoom: float) -> StringName:
	var best_id: StringName = &""
	var best_dist_sq: float = INF
	for node: SkillNodeData in nodes:
		if node == null:
			continue
		var sid: StringName = node.skill_id
		if not screen_centers.has(sid):
			continue
		var c: Vector2 = screen_centers[sid] as Vector2
		var world_r: float = float(node_radii.get(sid, 15.0))
		var hit_r: float = maxf(13.0, world_r * zoom + 5.0)
		if absf(c.x - screen_pos.x) > hit_r or absf(c.y - screen_pos.y) > hit_r:
			continue
		var d_sq: float = c.distance_squared_to(screen_pos)
		if d_sq <= hit_r * hit_r and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_id = sid
	return best_id


static func _resolve_ring_arc_state(
	ring_nodes: Array[SkillNodeData],
	skill_ranks: Dictionary,
	status_map: Dictionary,
	idle_col: Color,
	owned_col: Color,
	buyable_col: Color
) -> Dictionary:
	var owned_cnt: int = 0
	var has_buyable: bool = false
	for cn: SkillNodeData in ring_nodes:
		if cn == null:
			continue
		if int(skill_ranks.get(cn.skill_id, 0)) > 0:
			owned_cnt += 1
		elif bool((status_map.get(cn.skill_id, {}) as Dictionary).get("can_buy", false)):
			has_buyable = true
	var arc_col: Color = idle_col
	if owned_cnt > 0:
		arc_col = owned_col
	elif has_buyable:
		arc_col = buyable_col
	return {"arc_col": arc_col, "owned_cnt": owned_cnt, "has_buyable": has_buyable}


static func _build_node_draw_state(node: SkillNodeData, st: Dictionary, icon_id: StringName) -> Dictionary:
	var owned: bool = bool(st.get("owned", false))
	var is_start_node: bool = bool(st.get("is_start_node", node.is_starting_node))
	var can_buy: bool = bool(st.get("can_buy", false))
	var pending_warn: bool = bool(st.get("pending_warn", false))
	var pending_blocked: bool = bool(st.get("pending_blocked", false))
	var is_keystone: bool = (node.node_type == SkillNodeData.NodeType.KEYSTONE)
	var is_special: bool = (node.node_scope == SkillNodeData.NodeScope.SPECIAL)
	var has_cluster: bool = (node.cluster_id != &"")

	var fill_col: Color = SkillTreePalette.NODE_LOCKED_FILL
	var rim_col: Color = SkillTreePalette.NODE_PENDING_LOCKED_RIM if (pending_warn and not pending_blocked) else SkillTreePalette.NODE_LOCKED_RIM
	var icon_col: Color = SkillTreePalette.NODE_LOCKED_ICON
	var halo_col := Color(0, 0, 0, 0)

	if owned:
		fill_col = SkillTreePalette.NODE_OWNED_FILL
		rim_col = SkillTreePalette.NODE_OWNED_RIM
		icon_col = SkillTreePalette.NODE_OWNED_ICON
		halo_col = SkillTreePalette.NODE_OWNED_HALO
	elif pending_blocked:
		fill_col = SkillTreePalette.NODE_BLOCKED_FILL
		rim_col = SkillTreePalette.NODE_BLOCKED_RIM
		icon_col = SkillTreePalette.NODE_BLOCKED_ICON
	elif can_buy and pending_warn:
		fill_col = SkillTreePalette.NODE_WARN_FILL
		rim_col = SkillTreePalette.NODE_WARN_RIM
		icon_col = SkillTreePalette.NODE_WARN_ICON
		halo_col = SkillTreePalette.NODE_WARN_HALO
	elif can_buy:
		fill_col = SkillTreePalette.NODE_BUYABLE_FILL
		rim_col = SkillTreePalette.NODE_BUYABLE_RIM
		icon_col = SkillTreePalette.NODE_BUYABLE_ICON
		halo_col = SkillTreePalette.NODE_BUYABLE_HALO
	elif is_start_node:
		fill_col = SkillTreePalette.NODE_START_IDLE_FILL
		rim_col = SkillTreePalette.NODE_START_IDLE_RIM
		icon_col = SkillTreePalette.NODE_START_IDLE_ICON

	var cap_col: Color = SkillTreePalette.INSPECTOR_TITLE_COLOR
	if can_buy:
		cap_col = Color(0.92, 0.56, 0.54, 0.96)
	elif pending_blocked:
		cap_col = SkillTreePalette.INSPECTOR_COST_BLOCKED

	return {
		"owned": owned,
		"is_start_node": is_start_node,
		"can_buy": can_buy,
		"pending_warn": pending_warn,
		"pending_blocked": pending_blocked,
		"is_keystone": is_keystone,
		"is_special": is_special,
		"has_cluster": has_cluster,
		"cluster_theme": node.cluster_theme,
		"icon_id": icon_id,
		"fill_col": fill_col,
		"rim_col": rim_col,
		"icon_col": icon_col,
		"halo_col": halo_col,
		"cap_col": cap_col,
	}


func _build_ritual_backdrop_geometry() -> void:
	var cfg: SkillTreeLayoutConfig = layout_config if layout_config != null else SkillTreeLayoutConfig.get_default()
	var rings: Array[float] = cfg.ring_radii
	var start_rad: float = deg_to_rad(cfg.arm_start_deg)
	var major_pts: Array[Vector2] = []
	var fine_pts: Array[Vector2] = []

	# 1. Sello central con hexagrama inscrito alineado a las 6 armas
	if not rings.is_empty():
		var r0: float = rings[0]
		bg_circles.append({"center": Vector2.ZERO, "radius": r0 * 0.42, "is_major": true, "min_zoom": 0.0})
		bg_circles.append({"center": Vector2.ZERO, "radius": r0 * 0.48, "is_major": false, "min_zoom": 0.18})
		bg_circles.append({"center": Vector2.ZERO, "radius": r0 * 0.84, "is_major": true, "min_zoom": 0.0})
		bg_circles.append({"center": Vector2.ZERO, "radius": r0 * 1.13, "is_major": false, "min_zoom": 0.18})
		_append_star_polygon(major_pts, Vector2.ZERO, r0 * 0.84, 6, 2, start_rad)
		_append_star_polygon(fine_pts, Vector2.ZERO, r0 * 0.48, 3, 1, start_rad)
		_append_rune_band(fine_pts, Vector2.ZERO, r0 * 0.86, r0 * 0.98, 48, start_rad)

	# 2. Bandas dobles concéntricas y marcas rúnicas en los anillos globales
	for idx_r: int in rings.size():
		var r_w: float = rings[idx_r]
		bg_circles.append({"center": Vector2.ZERO, "radius": r_w - 11.0, "is_major": false, "min_zoom": 0.18})
		bg_circles.append({"center": Vector2.ZERO, "radius": r_w + 11.0, "is_major": false, "min_zoom": 0.18})
		var tick_count: int = clampi(int(roundf(r_w * 0.065)), 48, 120)
		_append_rune_band(fine_pts, Vector2.ZERO, r_w - 8.5, r_w + 8.5, tick_count, start_rad + float(idx_r) * 0.17)

	if not rings.is_empty():
		var r_outer: float = rings[rings.size() - 1]
		bg_circles.append({"center": Vector2.ZERO, "radius": r_outer + 42.0, "is_major": true, "min_zoom": 0.0})
		bg_circles.append({"center": Vector2.ZERO, "radius": r_outer + 58.0, "is_major": false, "min_zoom": 0.16})
		_append_tick_ring(major_pts, Vector2.ZERO, r_outer + 42.0, r_outer + 58.0, 24, start_rad)

	# 3. Círculos alquímicos y estrellas inscritas para los 18 clusters y 6 sub-anillos
	for cl_idx: int in clusters.size():
		var cl: Dictionary = clusters[cl_idx]
		var cc: Vector2 = cl["center"] as Vector2
		var cr: float = float(cl["radius"])
		var base_ang: float = cc.angle() if not cc.is_zero_approx() else 0.0
		bg_circles.append({"center": cc, "radius": cr * 0.82, "is_major": true, "min_zoom": 0.16})
		bg_circles.append({"center": cc, "radius": cr * 1.10, "is_major": false, "min_zoom": 0.18})
		bg_circles.append({"center": cc, "radius": cr * 1.22, "is_major": false, "min_zoom": 0.22})
		if cl_idx % 2 == 0:
			_append_star_polygon(major_pts, cc, cr * 0.82, 6, 2, base_ang)
		else:
			_append_star_polygon(major_pts, cc, cr * 0.82, 5, 2, base_ang)
		_append_rune_band(fine_pts, cc, cr * 1.11, cr * 1.20, 28, base_ang)

	for sr: Dictionary in sub_rings:
		var sc: Vector2 = sr["center"] as Vector2
		var srad: float = float(sr["radius"])
		var sang: float = sc.angle() if not sc.is_zero_approx() else 0.0
		bg_circles.append({"center": sc, "radius": srad * 0.82, "is_major": false, "min_zoom": 0.20})
		bg_circles.append({"center": sc, "radius": srad * 1.14, "is_major": false, "min_zoom": 0.22})
		_append_star_polygon(fine_pts, sc, srad * 0.82, 3, 1, sang)
		_append_star_polygon(fine_pts, sc, srad * 0.82, 3, 1, sang + PI)

	# 4. Zócalos ornamentales exactos para cada uno de los 318 nodos
	for node: SkillNodeData in nodes:
		if node == null or node.skill_id == &"":
			continue
		var p: Vector2 = node.graph_pos
		var wr: float = float(node_radii.get(node.skill_id, 15.0))
		var base_a: float = p.angle() if not p.is_zero_approx() else start_rad
		var is_special: bool = (node.node_scope == SkillNodeData.NodeScope.SPECIAL)
		var has_cluster: bool = (node.cluster_id != &"")

		if node.node_type == SkillNodeData.NodeType.KEYSTONE:
			bg_circles.append({"center": p, "radius": wr + 8.0, "is_major": true, "min_zoom": 0.0})
			bg_circles.append({"center": p, "radius": wr + 16.0, "is_major": true, "min_zoom": 0.0})
			bg_circles.append({"center": p, "radius": wr + 24.0, "is_major": false, "min_zoom": 0.18})
			_append_tick_ring(major_pts, p, wr + 8.0, wr + 33.0, 8, base_a)
			_append_star_polygon(major_pts, p, wr + 24.0, 4, 1, base_a)
			_append_star_polygon(fine_pts, p, wr + 24.0, 4, 1, base_a + PI * 0.25)
		elif node.node_type == SkillNodeData.NodeType.CENTER:
			bg_circles.append({"center": p, "radius": wr + 8.0, "is_major": true, "min_zoom": 0.0})
			bg_circles.append({"center": p, "radius": wr + 16.0, "is_major": false, "min_zoom": 0.16})
			_append_tick_ring(major_pts, p, wr + 8.0, wr + 24.0, 12, start_rad)
		elif node.node_type == SkillNodeData.NodeType.START:
			bg_circles.append({"center": p, "radius": wr + 7.0, "is_major": true, "min_zoom": 0.0})
			bg_circles.append({"center": p, "radius": wr + 14.0, "is_major": false, "min_zoom": 0.18})
			_append_tick_ring(major_pts, p, wr + 7.0, wr + 19.0, 6, base_a)
		elif is_special and not has_cluster:
			bg_circles.append({"center": p, "radius": wr + 6.5, "is_major": true, "min_zoom": 0.15})
			bg_circles.append({"center": p, "radius": wr + 13.0, "is_major": false, "min_zoom": 0.20})
			_append_tick_ring(major_pts, p, wr + 6.5, wr + 20.0, 4, base_a)
			_append_star_polygon(fine_pts, p, wr + 13.0, 4, 1, base_a + PI * 0.25)
		elif node.node_type == SkillNodeData.NodeType.NOTABLE or is_special:
			bg_circles.append({"center": p, "radius": wr + 5.5, "is_major": true, "min_zoom": 0.20})
			bg_circles.append({"center": p, "radius": wr + 10.0, "is_major": false, "min_zoom": 0.26})
			_append_tick_ring(fine_pts, p, wr + 5.5, wr + 13.5, 4, base_a)
		else:
			bg_circles.append({"center": p, "radius": wr + 4.8, "is_major": false, "min_zoom": 0.25})
			_append_tick_ring(fine_pts, p, wr + 4.8, wr + 9.5, 2, base_a)

	bg_major_segments = PackedVector2Array(major_pts)
	bg_fine_segments = PackedVector2Array(fine_pts)


static func _append_star_polygon(pts: Array[Vector2], center: Vector2, radius: float, sides: int, step: int, angle_offset: float) -> void:
	if sides < 3:
		return
	var step_ang: float = TAU / float(sides)
	for i: int in sides:
		var a1: float = angle_offset + float(i) * step_ang
		var a2: float = angle_offset + float((i + step) % sides) * step_ang
		pts.append(center + Vector2(cos(a1), sin(a1)) * radius)
		pts.append(center + Vector2(cos(a2), sin(a2)) * radius)


static func _append_tick_ring(pts: Array[Vector2], center: Vector2, r_in: float, r_out: float, count: int, angle_offset: float) -> void:
	if count <= 0:
		return
	var step_ang: float = TAU / float(count)
	for i: int in count:
		var a: float = angle_offset + float(i) * step_ang
		var dir := Vector2(cos(a), sin(a))
		pts.append(center + dir * r_in)
		pts.append(center + dir * r_out)


static func _append_rune_band(pts: Array[Vector2], center: Vector2, r_in: float, r_out: float, count: int, angle_offset: float) -> void:
	if count <= 0:
		return
	var step_ang: float = TAU / float(count)
	var mid_r: float = (r_in + r_out) * 0.5
	var half_span: float = (r_out - r_in) * 0.42
	for i: int in count:
		var a: float = angle_offset + float(i) * step_ang
		var rad_dir := Vector2(cos(a), sin(a))
		var tan_dir := Vector2(-rad_dir.y, rad_dir.x)
		var c: Vector2 = center + rad_dir * mid_r
		var kind: int = (i * 5 + 3) % 6
		match kind:
			0:
				pts.append(c - rad_dir * half_span)
				pts.append(c + rad_dir * half_span)
			1:
				pts.append(c - rad_dir * half_span - tan_dir * (half_span * 0.45))
				pts.append(c + rad_dir * half_span + tan_dir * (half_span * 0.45))
			2:
				pts.append(c - rad_dir * half_span)
				pts.append(c + rad_dir * half_span)
				pts.append(c + rad_dir * half_span - tan_dir * (half_span * 0.55))
				pts.append(c + rad_dir * half_span + tan_dir * (half_span * 0.55))
			3:
				pts.append(c - tan_dir * (half_span * 0.65))
				pts.append(c + tan_dir * (half_span * 0.65))
				pts.append(c - rad_dir * half_span)
				pts.append(c + rad_dir * half_span)
			4:
				pts.append(c - rad_dir * half_span - tan_dir * (half_span * 0.5))
				pts.append(c + rad_dir * half_span)
				pts.append(c + rad_dir * half_span)
				pts.append(c - rad_dir * half_span + tan_dir * (half_span * 0.5))
			_:
				pts.append(c - rad_dir * (half_span * 0.7) - tan_dir * (half_span * 0.35))
				pts.append(c + rad_dir * (half_span * 0.7) - tan_dir * (half_span * 0.35))
				pts.append(c - rad_dir * (half_span * 0.7) + tan_dir * (half_span * 0.35))
				pts.append(c + rad_dir * (half_span * 0.7) + tan_dir * (half_span * 0.35))
