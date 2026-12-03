class_name SkillTreeData
extends Resource

## Árbol compartido de 174 nodos (6 inicios gratuitos + 168 nodos de progresión en formato PoE de clusters).
## Fuente única en `data/progression/shared_skill_tree.tres` editable en el Inspector.

@export var tree_id: StringName = &"shared_sanctuary_tree"
@export var nodes: Array[SkillNodeData] = []


func find_node(skill_id: StringName) -> SkillNodeData:
	for node: SkillNodeData in nodes:
		if node != null and node.skill_id == skill_id:
			return node
	return null


func get_starting_node(class_id: StringName) -> SkillNodeData:
	for node: SkillNodeData in nodes:
		if node != null and node.is_starting_node and node.starting_class_id == class_id:
			return node
	return null


func get_starting_node_id(class_id: StringName) -> StringName:
	var n: SkillNodeData = get_starting_node(class_id)
	return n.skill_id if n != null else &""


func get_neighbors(skill_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var target: SkillNodeData = find_node(skill_id)
	if target != null:
		for nb: StringName in target.neighbor_ids:
			if nb != &"" and not result.has(nb):
				result.append(nb)
	for other: SkillNodeData in nodes:
		if other == null or other.skill_id == skill_id:
			continue
		if other.neighbor_ids.has(skill_id) and not result.has(other.skill_id):
			result.append(other.skill_id)
	return result


func get_cluster_summaries() -> Array[Dictionary]:
	var by_id: Dictionary = {}
	var order: Array[StringName] = []
	for node: SkillNodeData in nodes:
		if node == null or node.cluster_id == &"":
			continue
		if not by_id.has(node.cluster_id):
			order.append(node.cluster_id)
			by_id[node.cluster_id] = {
				"cluster_id": node.cluster_id,
				"theme": node.cluster_theme,
				"center": node.cluster_center,
				"radius": node.cluster_radius,
				"branch_name": node.branch_name,
				"nodes": [] as Array[SkillNodeData],
			}
		var entry: Dictionary = by_id[node.cluster_id] as Dictionary
		(entry["nodes"] as Array[SkillNodeData]).append(node)
	var out: Array[Dictionary] = []
	for cid: StringName in order:
		out.append(by_id[cid] as Dictionary)
	return out
