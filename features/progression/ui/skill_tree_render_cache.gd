class_name SkillTreeRenderCache
extends RefCounted

## Caché multinivel para el renderizado del árbol compartido (174 nodos):
## 1) Topología estática: aristas deduplicadas, clusters, etiquetas de sección y radios.
## 2) Estado de progresión: `get_skill_status()` y tintes calculados 1 sola vez por cambio real
##    de ranks/puntos/personaje (cero búsquedas repetidas durante pan, zoom o hover).
## 3) Proyección a pantalla: recalculada solo cuando cambian cámara, viewport o topología.

var layout_config: SkillTreeLayoutConfig
var nodes: Array[SkillNodeData] = []
var node_radii: Dictionary = {} # StringName -> float
var section_labels: Array[Dictionary] = []
var clusters: Array[Dictionary] = []
var edges: Array[Dictionary] = []

var status_by_id: Dictionary = {} # StringName -> Dictionary
var node_draw_states: Dictionary = {} # StringName -> Dictionary
var cluster_draw_states: Array[Dictionary] = []
var edge_draw_states: Array[Dictionary] = []
var screen_centers: Dictionary = {} # StringName -> Vector2

var _topo_tree: SkillTreeData
var _topo_node_count: int = -1
var _topo_version: int = 0

var _prog_dirty: bool = true
var _prog_char_id: StringName = &""
var _prog_class_id: StringName = &""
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
	clusters.clear()
	edges.clear()
	section_labels.clear()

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

	for summary: Dictionary in tree.get_cluster_summaries():
		var radius_world: float = float(summary.get("radius", 0.0))
		if radius_world <= 1.0:
			continue
		var theme: SkillNodeData.ClusterTheme = int(summary.get("theme", 0)) as SkillNodeData.ClusterTheme
		clusters.append({
			"center": summary["center"] as Vector2,
			"radius": radius_world,
			"theme": theme,
			"theme_color": SkillTreePalette.get_cluster_theme_color(theme),
			"theme_tag": SkillTreePalette.get_cluster_theme_label(theme).to_upper(),
			"nodes": summary["nodes"] as Array[SkillNodeData],
		})

	var seen_edges: Dictionary = {}
	for node_a: SkillNodeData in nodes:
		if node_a == null or node_a.skill_id == &"":
			continue
		var id_a: StringName = node_a.skill_id
		for id_b: StringName in tree.get_neighbors(id_a):
			var key: String = "%s|%s" % [String(id_a), String(id_b)] if String(id_a) < String(id_b) else "%s|%s" % [String(id_b), String(id_a)]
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
			var is_common_travel: bool = (
				node_a.node_scope == SkillNodeData.NodeScope.COMMON
				and node_b.node_scope == SkillNodeData.NodeScope.COMMON
			)
			var touches_keystone: bool = (
				node_a.node_type == SkillNodeData.NodeType.KEYSTONE
				or node_b.node_type == SkillNodeData.NodeType.KEYSTONE
			)
			var ring_col: Color = SkillTreePalette.EDGE_DEFAULT_COLOR
			if same_cluster_ring:
				var theme_col: Color = SkillTreePalette.get_cluster_theme_color(node_a.cluster_theme)
				ring_col = theme_col.lerp(SkillTreePalette.EDGE_CLUSTER_LERP_COLOR, 0.35)
				ring_col.a = 0.80

			edges.append({
				"id_a": id_a,
				"id_b": id_b,
				"same_cluster_ring": same_cluster_ring,
				"is_common_travel": is_common_travel,
				"touches_keystone": touches_keystone,
				"cluster_center": node_a.cluster_center,
				"cluster_radius": node_a.cluster_radius,
				"ring_base_col": ring_col,
			})


func sync_progression(prog: CharacterProgressionLogic) -> void:
	if prog == null:
		return
	var cls_id: StringName = prog.class_data.class_id if prog.class_data != null else &""
	var ranks_hash: int = prog.skill_ranks.hash()
	if (
		not _prog_dirty
		and _prog_topo_version == _topo_version
		and _prog_char_id == prog.char_id
		and _prog_class_id == cls_id
		and _prog_points == prog.available_skill_points
		and _prog_ranks_hash == ranks_hash
	):
		return

	_prog_dirty = false
	_prog_topo_version = _topo_version
	_prog_char_id = prog.char_id
	_prog_class_id = cls_id
	_prog_points = prog.available_skill_points
	_prog_ranks_hash = ranks_hash

	status_by_id.clear()
	node_draw_states.clear()
	cluster_draw_states.clear()
	edge_draw_states.clear()

	for node: SkillNodeData in nodes:
		if node == null or node.skill_id == &"":
			continue
		var sid: StringName = node.skill_id
		var st: Dictionary = prog.get_skill_status(sid)
		status_by_id[sid] = st
		node_draw_states[sid] = _build_node_draw_state(node, st)

	for cl: Dictionary in clusters:
		var owned_cnt: int = 0
		var has_buyable: bool = false
		for cn: SkillNodeData in (cl["nodes"] as Array[SkillNodeData]):
			if cn == null:
				continue
			if int(prog.skill_ranks.get(cn.skill_id, 0)) > 0:
				owned_cnt += 1
			elif bool((status_by_id.get(cn.skill_id, {}) as Dictionary).get("can_buy", false)):
				has_buyable = true
		cluster_draw_states.append({
			"owned_cnt": owned_cnt,
			"has_buyable": has_buyable,
			"fill_a": 0.14 if owned_cnt > 0 else (0.10 if has_buyable else 0.065),
			"ring_a": 0.74 if owned_cnt > 0 else (0.56 if has_buyable else 0.36),
			"tag_a": 0.88 if owned_cnt > 0 else 0.62,
		})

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

		var col: Color = (edge["ring_base_col"] as Color) if bool(edge["same_cluster_ring"]) else SkillTreePalette.EDGE_DEFAULT_COLOR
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
	var best_dist: float = INF
	for node: SkillNodeData in nodes:
		if node == null or not screen_centers.has(node.skill_id):
			continue
		var c: Vector2 = screen_centers[node.skill_id] as Vector2
		var world_r: float = float(node_radii.get(node.skill_id, 12.5))
		var hit_r: float = maxf(12.0, world_r * zoom + 5.0)
		var d: float = c.distance_to(screen_pos)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_id = node.skill_id
	return best_id


static func _build_node_draw_state(node: SkillNodeData, st: Dictionary) -> Dictionary:
	var owned: bool = bool(st.get("owned", false))
	var is_own_start: bool = bool(st.get("is_own_start", false))
	var is_other_start: bool = bool(st.get("is_other_start", false))
	var can_buy: bool = bool(st.get("can_buy", false))
	var pending_warn: bool = bool(st.get("pending_warn", false))
	var pending_blocked: bool = bool(st.get("pending_blocked", false))
	var is_keystone: bool = (node.node_type == SkillNodeData.NodeType.KEYSTONE)

	var tex_tint: Color = SkillTreePalette.NODE_DEFAULT_TINT
	var halo_col := Color(0, 0, 0, 0)
	if is_own_start or owned:
		tex_tint = SkillTreePalette.NODE_OWNED_TINT
		halo_col = SkillTreePalette.NODE_OWNED_HALO
	elif pending_blocked:
		tex_tint = SkillTreePalette.NODE_BLOCKED_TINT
		halo_col = SkillTreePalette.NODE_BLOCKED_HALO
	elif can_buy and pending_warn:
		tex_tint = SkillTreePalette.NODE_WARN_TINT
		halo_col = SkillTreePalette.NODE_WARN_HALO
	elif can_buy:
		tex_tint = SkillTreePalette.NODE_BUYABLE_TINT
		halo_col = SkillTreePalette.NODE_BUYABLE_HALO
	elif is_other_start:
		tex_tint = SkillTreePalette.NODE_OTHER_START_TINT
	elif is_keystone:
		tex_tint = SkillTreePalette.NODE_KEYSTONE_TINT

	var cap_col := Color(0.90, 0.90, 0.86, 0.96)
	if is_keystone:
		cap_col = Color(1.0, 0.72, 0.34, 0.98) if not pending_blocked else Color(0.94, 0.56, 0.48, 0.98)
	elif node.node_type == SkillNodeData.NodeType.CENTER:
		cap_col = Color(0.98, 0.86, 0.46, 0.98)
	elif pending_blocked:
		cap_col = Color(0.92, 0.54, 0.52, 0.98)

	var has_cluster_theme: bool = (node.cluster_id != &"" and node.cluster_theme != SkillNodeData.ClusterTheme.NONE)
	var cluster_theme_col: Color = SkillTreePalette.get_cluster_theme_color(node.cluster_theme) if has_cluster_theme else Color.WHITE

	return {
		"owned": owned,
		"is_own_start": is_own_start,
		"is_other_start": is_other_start,
		"can_buy": can_buy,
		"pending_warn": pending_warn,
		"pending_blocked": pending_blocked,
		"is_keystone": is_keystone,
		"tex_tint": tex_tint,
		"halo_col": halo_col,
		"cap_col": cap_col,
		"has_cluster_theme": has_cluster_theme,
		"cluster_theme_col": cluster_theme_col,
	}
