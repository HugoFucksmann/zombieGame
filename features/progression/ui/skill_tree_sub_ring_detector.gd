class_name SkillTreeSubRingDetector
extends RefCounted

## Detector geométrico puro de sub-anillos circulares simétricos (4 o 6 nodos)
## dentro de los brazos comunes del árbol para curvar sus aristas y dibujar guías sutiles.

const RING_RADIUS_TOLERANCE_PX: float = 2.5
const MIN_RING_RADIUS_PX: float = 10.0


static func detect(tree: SkillTreeData, nodes: Array[SkillNodeData]) -> Dictionary:
	var sub_rings: Array[Dictionary] = []
	var edge_map: Dictionary = {}
	if tree == null:
		return {"sub_rings": sub_rings, "edge_map": edge_map}

	var used_rings: Dictionary = {}
	for entry: SkillNodeData in nodes:
		if entry == null or entry.cluster_id != &"":
			continue

		var nbs_no_cluster: Array[SkillNodeData] = []
		for nb_id: StringName in tree.get_neighbors(entry.skill_id):
			var nb: SkillNodeData = tree.find_node(nb_id)
			if nb != null and nb.cluster_id == &"":
				nbs_no_cluster.append(nb)

		var ring_info: Dictionary = _try_detect_four_node_ring(tree, entry, nbs_no_cluster)
		if ring_info.is_empty():
			ring_info = _try_detect_six_node_ring(tree, entry, nbs_no_cluster)
		if ring_info.is_empty():
			continue

		var ring_nodes: Array[SkillNodeData] = ring_info["nodes"] as Array[SkillNodeData]
		var exit_node: SkillNodeData = ring_info["exit"] as SkillNodeData
		var center: Vector2 = (entry.graph_pos + exit_node.graph_pos) * 0.5
		var radius: float = entry.graph_pos.distance_to(exit_node.graph_pos) * 0.5
		if radius <= MIN_RING_RADIUS_PX or not _all_nodes_on_circle(ring_nodes, center, radius):
			continue

		var ring_key: String = _canonical_ring_key(ring_nodes)
		if used_rings.has(ring_key):
			continue
		used_rings[ring_key] = true

		sub_rings.append({"center": center, "radius": radius, "nodes": ring_nodes})
		for ep: Array in (ring_info["edges"] as Array):
			var ek: String = make_edge_key(ep[0] as StringName, ep[1] as StringName)
			edge_map[ek] = {"center": center, "radius": radius}

	return {"sub_rings": sub_rings, "edge_map": edge_map}


static func make_edge_key(id_a: StringName, id_b: StringName) -> String:
	var sa: String = String(id_a)
	var sb: String = String(id_b)
	return "%s|%s" % [sa, sb] if sa < sb else "%s|%s" % [sb, sa]


static func _try_detect_four_node_ring(
	tree: SkillTreeData,
	entry: SkillNodeData,
	nbs_no_cluster: Array[SkillNodeData]
) -> Dictionary:
	var eid: StringName = entry.skill_id
	var entry_r2: float = entry.graph_pos.length_squared()

	for ia: int in nbs_no_cluster.size():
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
				if entry_r2 >= cand_exit.graph_pos.length_squared():
					continue
				if d_a.graph_pos.length_squared() <= entry_r2 or d_b.graph_pos.length_squared() <= entry_r2:
					continue
				var center: Vector2 = (entry.graph_pos + cand_exit.graph_pos) * 0.5
				var radius: float = entry.graph_pos.distance_to(cand_exit.graph_pos) * 0.5
				if radius <= MIN_RING_RADIUS_PX or d_a.graph_pos.distance_to(d_b.graph_pos) < radius * 1.5:
					continue
				if (
					absf(d_a.graph_pos.distance_to(center) - radius) <= RING_RADIUS_TOLERANCE_PX
					and absf(d_b.graph_pos.distance_to(center) - radius) <= RING_RADIUS_TOLERANCE_PX
				):
					var ring_nodes: Array[SkillNodeData] = [entry, d_a, d_b, cand_exit]
					return {
						"exit": cand_exit,
						"nodes": ring_nodes,
						"edges": [
							[eid, d_a.skill_id],
							[eid, d_b.skill_id],
							[d_a.skill_id, cand_exit.skill_id],
							[d_b.skill_id, cand_exit.skill_id],
						],
					}
	return {}


static func _try_detect_six_node_ring(
	tree: SkillTreeData,
	entry: SkillNodeData,
	nbs_no_cluster: Array[SkillNodeData]
) -> Dictionary:
	var eid: StringName = entry.skill_id
	var cand_nbs: Array[SkillNodeData] = []
	for nb: SkillNodeData in nbs_no_cluster:
		if tree.get_neighbors(nb.skill_id).size() == 2:
			cand_nbs.append(nb)
	if cand_nbs.size() != 2:
		return {}

	var d_a: SkillNodeData = cand_nbs[0]
	var d_b: SkillNodeData = cand_nbs[1]
	var next_a: SkillNodeData = _other_neighbor(tree, d_a.skill_id, eid)
	var next_b: SkillNodeData = _other_neighbor(tree, d_b.skill_id, eid)
	if (
		next_a == null or next_b == null
		or next_a == next_b
		or next_a.cluster_id != &"" or next_b.cluster_id != &""
		or tree.get_neighbors(next_a.skill_id).size() != 2
		or tree.get_neighbors(next_b.skill_id).size() != 2
	):
		return {}

	var end_a: SkillNodeData = _other_neighbor(tree, next_a.skill_id, d_a.skill_id)
	var end_b: SkillNodeData = _other_neighbor(tree, next_b.skill_id, d_b.skill_id)
	if end_a == null or end_a != end_b or end_a.cluster_id != &"":
		return {}
	if entry.graph_pos.length_squared() >= end_a.graph_pos.length_squared():
		return {}

	var ring_nodes: Array[SkillNodeData] = [entry, d_a, next_a, d_b, next_b, end_a]
	return {
		"exit": end_a,
		"nodes": ring_nodes,
		"edges": [
			[eid, d_a.skill_id],
			[d_a.skill_id, next_a.skill_id],
			[next_a.skill_id, end_a.skill_id],
			[eid, d_b.skill_id],
			[d_b.skill_id, next_b.skill_id],
			[next_b.skill_id, end_a.skill_id],
		],
	}


static func _all_nodes_on_circle(ring_nodes: Array[SkillNodeData], center: Vector2, radius: float) -> bool:
	for rn: SkillNodeData in ring_nodes:
		if absf(rn.graph_pos.distance_to(center) - radius) > RING_RADIUS_TOLERANCE_PX:
			return false
	return true


static func _canonical_ring_key(ring_nodes: Array[SkillNodeData]) -> String:
	var ring_ids: Array[String] = []
	for rn: SkillNodeData in ring_nodes:
		ring_ids.append(String(rn.skill_id))
	ring_ids.sort()
	return "|".join(ring_ids)


static func _other_neighbor(tree: SkillTreeData, node_id: StringName, exclude_id: StringName) -> SkillNodeData:
	for nb_id: StringName in tree.get_neighbors(node_id):
		if nb_id != exclude_id:
			return tree.find_node(nb_id)
	return null
