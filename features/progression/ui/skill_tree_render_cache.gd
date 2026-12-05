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

var status_by_id: Dictionary = {} # StringName -> Dictionary
var node_draw_states: Dictionary = {} # StringName -> Dictionary
var cluster_draw_states: Array[Dictionary] = []
var sub_ring_draw_states: Array[Dictionary] = []
var edge_draw_states: Array[Dictionary] = []
var screen_centers: Dictionary = {} # StringName -> Vector2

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
			node_icons[node.skill_id] = SkillTreeIconMapper.resolve_icon_id(node)

	for summary: Dictionary in tree.get_cluster_summaries():
		var radius_world: float = float(summary.get("radius", 0.0))
		if radius_world <= 1.0:
			continue
		clusters.append({
			"center": summary["center"] as Vector2,
			"radius": radius_world,
			"nodes": summary["nodes"] as Array[SkillNodeData],
		})

	var sub_ring_by_edge: Dictionary = _detect_geometric_sub_rings(tree)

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

			edges.append({
				"id_a": id_a,
				"id_b": id_b,
				"same_cluster_ring": same_cluster_ring,
				"same_concentric_ring": same_concentric_ring,
				"concentric_radius": (r_a + r_b) * 0.5,
				"is_common_travel": is_common_travel,
				"touches_keystone": touches_keystone,
				"cluster_center": cl_center,
				"cluster_radius": cl_radius,
			})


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
		var owned_cnt: int = 0
		var has_buyable: bool = false
		for cn: SkillNodeData in (cl["nodes"] as Array[SkillNodeData]):
			if cn == null:
				continue
			if int(prog.skill_ranks.get(cn.skill_id, 0)) > 0:
				owned_cnt += 1
			elif bool((status_by_id.get(cn.skill_id, {}) as Dictionary).get("can_buy", false)):
				has_buyable = true
		var arc_col: Color = SkillTreePalette.CLUSTER_ARC_IDLE_COLOR
		if owned_cnt > 0:
			arc_col = SkillTreePalette.CLUSTER_ARC_OWNED_COLOR
		elif has_buyable:
			arc_col = SkillTreePalette.CLUSTER_ARC_BUYABLE_COLOR
		cluster_draw_states.append({
			"owned_cnt": owned_cnt,
			"has_buyable": has_buyable,
			"arc_col": arc_col,
		})

	for sr: Dictionary in sub_rings:
		var owned_cnt: int = 0
		var has_buyable: bool = false
		for cn: SkillNodeData in (sr["nodes"] as Array[SkillNodeData]):
			if cn == null:
				continue
			if int(prog.skill_ranks.get(cn.skill_id, 0)) > 0:
				owned_cnt += 1
			elif bool((status_by_id.get(cn.skill_id, {}) as Dictionary).get("can_buy", false)):
				has_buyable = true
		var arc_col: Color = SkillTreePalette.SUB_RING_ARC_IDLE_COLOR
		if owned_cnt > 0:
			arc_col = SkillTreePalette.SUB_RING_ARC_OWNED_COLOR
		elif has_buyable:
			arc_col = SkillTreePalette.SUB_RING_ARC_BUYABLE_COLOR
		sub_ring_draw_states.append({"arc_col": arc_col})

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
	var best_dist: float = INF
	for node: SkillNodeData in nodes:
		if node == null or not screen_centers.has(node.skill_id):
			continue
		var c: Vector2 = screen_centers[node.skill_id] as Vector2
		var world_r: float = float(node_radii.get(node.skill_id, 15.0))
		var hit_r: float = maxf(13.0, world_r * zoom + 5.0)
		var d: float = c.distance_to(screen_pos)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_id = node.skill_id
	return best_id


func _detect_geometric_sub_rings(tree: SkillTreeData) -> Dictionary:
	## Detecta anillos circulares simétricos de 4 o 6 nodos en los brazos comunes (p -> laterales -> m)
	## para curvar sus conexiones en arco limpio y trazar un aro guía discreto sin alterar SkillTreeData.
	var edge_map: Dictionary = {}
	var used_pairs: Dictionary = {}
	for entry: SkillNodeData in nodes:
		if entry == null or entry.cluster_id != &"":
			continue
		var eid: StringName = entry.skill_id
		var entry_nbs: Array[StringName] = tree.get_neighbors(eid)

		var ring_nodes: Array[SkillNodeData] = []
		var ring_edges: Array = []
		var exit_node: SkillNodeData = null

		# Caso 1: anillo de 4 nodos (entry -> d_a, d_b -> exit), incluso si d_a/d_b enlazan hacia una zona lateral
		var nbs_no_cluster: Array[SkillNodeData] = []
		for nb_id: StringName in entry_nbs:
			var nb: SkillNodeData = tree.find_node(nb_id)
			if nb != null and nb.cluster_id == &"":
				nbs_no_cluster.append(nb)

		for ia: int in nbs_no_cluster.size():
			if exit_node != null:
				break
			var d_a: SkillNodeData = nbs_no_cluster[ia]
			var na_ids: Array[StringName] = tree.get_neighbors(d_a.skill_id)
			for ib: int in range(ia + 1, nbs_no_cluster.size()):
				var d_b: SkillNodeData = nbs_no_cluster[ib]
				var nb_ids: Array[StringName] = tree.get_neighbors(d_b.skill_id)
				for cand_exit_id: StringName in na_ids:
					if cand_exit_id == eid or not nb_ids.has(cand_exit_id):
						continue
					var cand_exit: SkillNodeData = tree.find_node(cand_exit_id)
					if cand_exit == null or cand_exit.cluster_id != &"":
						continue
					if entry.graph_pos.length_squared() >= cand_exit.graph_pos.length_squared():
						continue
					if d_a.graph_pos.length_squared() <= entry.graph_pos.length_squared() or d_b.graph_pos.length_squared() <= entry.graph_pos.length_squared():
						continue
					var c4: Vector2 = (entry.graph_pos + cand_exit.graph_pos) * 0.5
					var r4: float = entry.graph_pos.distance_to(cand_exit.graph_pos) * 0.5
					if r4 <= 10.0 or d_a.graph_pos.distance_to(d_b.graph_pos) < r4 * 1.5:
						continue
					if absf(d_a.graph_pos.distance_to(c4) - r4) <= 2.5 and absf(d_b.graph_pos.distance_to(c4) - r4) <= 2.5:
						exit_node = cand_exit
						ring_nodes = [entry, d_a, d_b, exit_node]
						ring_edges = [[eid, d_a.skill_id], [eid, d_b.skill_id], [d_a.skill_id, exit_node.skill_id], [d_b.skill_id, exit_node.skill_id]]
						break
				if exit_node != null:
					break

		# Caso 2: anillo de 6 nodos (entry -> d_a -> next_a -> exit, entry -> d_b -> next_b -> exit)
		if exit_node == null:
			var cand_nbs: Array[SkillNodeData] = []
			for nb: SkillNodeData in nbs_no_cluster:
				if tree.get_neighbors(nb.skill_id).size() == 2:
					cand_nbs.append(nb)
			if cand_nbs.size() == 2:
				var d_a: SkillNodeData = cand_nbs[0]
				var d_b: SkillNodeData = cand_nbs[1]
				var next_a: SkillNodeData = _other_neighbor(tree, d_a.skill_id, eid)
				var next_b: SkillNodeData = _other_neighbor(tree, d_b.skill_id, eid)
				if (
					next_a != null and next_b != null
					and next_a != next_b
					and next_a.cluster_id == &"" and next_b.cluster_id == &""
					and tree.get_neighbors(next_a.skill_id).size() == 2
					and tree.get_neighbors(next_b.skill_id).size() == 2
				):
					var end_a: SkillNodeData = _other_neighbor(tree, next_a.skill_id, d_a.skill_id)
					var end_b: SkillNodeData = _other_neighbor(tree, next_b.skill_id, d_b.skill_id)
					if end_a != null and end_a == end_b and end_a.cluster_id == &"" and entry.graph_pos.length_squared() < end_a.graph_pos.length_squared():
						exit_node = end_a
						ring_nodes = [entry, d_a, next_a, d_b, next_b, exit_node]
						ring_edges = [
							[eid, d_a.skill_id], [d_a.skill_id, next_a.skill_id], [next_a.skill_id, exit_node.skill_id],
							[eid, d_b.skill_id], [d_b.skill_id, next_b.skill_id], [next_b.skill_id, exit_node.skill_id],
						]

		if exit_node == null:
			continue

		var center: Vector2 = (entry.graph_pos + exit_node.graph_pos) * 0.5
		var radius: float = entry.graph_pos.distance_to(exit_node.graph_pos) * 0.5
		if radius <= 10.0:
			continue
		var on_circle: bool = true
		for rn: SkillNodeData in ring_nodes:
			if absf(rn.graph_pos.distance_to(center) - radius) > 2.5:
				on_circle = false
				break
		if not on_circle:
			continue

		var ring_ids: Array[String] = []
		for rn: SkillNodeData in ring_nodes:
			ring_ids.append(String(rn.skill_id))
		ring_ids.sort()
		var ring_key: String = "|".join(ring_ids)
		if used_pairs.has(ring_key):
			continue
		used_pairs[ring_key] = true
		sub_rings.append({"center": center, "radius": radius, "nodes": ring_nodes})
		for ep: Array in ring_edges:
			var sa: StringName = ep[0] as StringName
			var sb: StringName = ep[1] as StringName
			var ek: String = "%s|%s" % [String(sa), String(sb)] if String(sa) < String(sb) else "%s|%s" % [String(sb), String(sa)]
			edge_map[ek] = {"center": center, "radius": radius}
	return edge_map


static func _other_neighbor(tree: SkillTreeData, node_id: StringName, exclude_id: StringName) -> SkillNodeData:
	for nb_id: StringName in tree.get_neighbors(node_id):
		if nb_id != exclude_id:
			return tree.find_node(nb_id)
	return null


static func _build_node_draw_state(node: SkillNodeData, st: Dictionary, icon_id: StringName) -> Dictionary:
	var owned: bool = bool(st.get("owned", false))
	var is_start_node: bool = bool(st.get("is_start_node", node.is_starting_node))
	var can_buy: bool = bool(st.get("can_buy", false))
	var pending_warn: bool = bool(st.get("pending_warn", false))
	var pending_blocked: bool = bool(st.get("pending_blocked", false))
	var is_keystone: bool = (node.node_type == SkillNodeData.NodeType.KEYSTONE)

	var fill_col: Color = SkillTreePalette.NODE_LOCKED_FILL
	var rim_col: Color = SkillTreePalette.NODE_LOCKED_RIM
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

	var cap_col := Color(0.92, 0.93, 0.96, 0.96)
	if can_buy:
		cap_col = SkillTreePalette.NODE_BUYABLE_RIM
	elif pending_blocked:
		cap_col = Color(0.86, 0.50, 0.50, 0.96)

	return {
		"owned": owned,
		"is_start_node": is_start_node,
		"can_buy": can_buy,
		"pending_warn": pending_warn,
		"pending_blocked": pending_blocked,
		"is_keystone": is_keystone,
		"icon_id": icon_id,
		"fill_col": fill_col,
		"rim_col": rim_col,
		"icon_col": icon_col,
		"halo_col": halo_col,
		"cap_col": cap_col,
	}
