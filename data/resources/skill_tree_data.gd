class_name SkillTreeData
extends Resource

## Árbol compartido de 174 nodos (6 inicios gratuitos + 168 nodos de progresión en formato PoE de clusters).
## Fuente única en `data/progression/shared_skill_tree.tres`, ensamblada desde `data/progression/sections/*.tres`.

@export var tree_id: StringName = &"shared_sanctuary_tree"
@export var layout_config: SkillTreeLayoutConfig
@export var sections: Array[SkillTreeSectionData] = []:
	set(value):
		sections = value
		_rebuild_from_sections()

## Colección aplanada derivada de `sections` (o asignable directamente en tests unitarios).
## No se exporta para evitar duplicar los 174 nodos dentro de `shared_skill_tree.tres`.
var _nodes_backing: Array[SkillNodeData] = []
var nodes: Array[SkillNodeData]:
	get:
		if _nodes_backing.is_empty() and not sections.is_empty():
			_rebuild_from_sections()
		return _nodes_backing
	set(value):
		_nodes_backing = value
		_invalidate_index()

var _node_by_id: Dictionary = {} # StringName -> SkillNodeData
var _start_by_class: Dictionary = {} # StringName -> SkillNodeData
var _neighbors_by_id: Dictionary = {} # StringName -> Array[StringName]
var _cluster_summaries_cache: Array[Dictionary] = []
var _index_dirty: bool = true
var _indexed_count: int = -1


func _invalidate_index() -> void:
	_index_dirty = true
	_indexed_count = -1


func _rebuild_from_sections() -> void:
	var collected: Array[SkillNodeData] = []
	for sec: SkillTreeSectionData in sections:
		if sec == null:
			continue
		for node: SkillNodeData in sec.nodes:
			if node != null:
				collected.append(node)
	_nodes_backing = collected
	_invalidate_index()


func _ensure_index() -> void:
	var all_nodes: Array[SkillNodeData] = nodes
	if not _index_dirty and _indexed_count == all_nodes.size():
		return

	_node_by_id.clear()
	_start_by_class.clear()
	_neighbors_by_id.clear()
	_cluster_summaries_cache.clear()

	var by_cluster: Dictionary = {}
	var cluster_order: Array[StringName] = []

	for node: SkillNodeData in all_nodes:
		if node == null:
			continue
		if node.skill_id != &"":
			_node_by_id[node.skill_id] = node
			var nb_list: Array[StringName] = []
			for nb: StringName in node.neighbor_ids:
				if nb != &"" and not nb_list.has(nb):
					nb_list.append(nb)
			_neighbors_by_id[node.skill_id] = nb_list

		if node.is_starting_node and node.starting_class_id != &"":
			_start_by_class[node.starting_class_id] = node

		if node.cluster_id != &"":
			if not by_cluster.has(node.cluster_id):
				cluster_order.append(node.cluster_id)
				by_cluster[node.cluster_id] = {
					"cluster_id": node.cluster_id,
					"theme": node.cluster_theme,
					"center": node.cluster_center,
					"radius": node.cluster_radius,
					"branch_name": node.branch_name,
					"nodes": [] as Array[SkillNodeData],
				}
			var entry: Dictionary = by_cluster[node.cluster_id] as Dictionary
			(entry["nodes"] as Array[SkillNodeData]).append(node)

	# Completa simetría bidireccional de aristas en el índice O(1)
	for other: SkillNodeData in all_nodes:
		if other == null or other.skill_id == &"":
			continue
		for nb: StringName in other.neighbor_ids:
			if nb == &"" or nb == other.skill_id:
				continue
			if not _neighbors_by_id.has(nb):
				_neighbors_by_id[nb] = ([] as Array[StringName])
			var rev_list: Array[StringName] = _neighbors_by_id[nb] as Array[StringName]
			if not rev_list.has(other.skill_id):
				rev_list.append(other.skill_id)

	for cid: StringName in cluster_order:
		_cluster_summaries_cache.append(by_cluster[cid] as Dictionary)

	_indexed_count = all_nodes.size()
	_index_dirty = false


func find_node(skill_id: StringName) -> SkillNodeData:
	_ensure_index()
	return _node_by_id.get(skill_id, null) as SkillNodeData


func get_starting_node(class_id: StringName) -> SkillNodeData:
	_ensure_index()
	return _start_by_class.get(class_id, null) as SkillNodeData


func get_starting_node_id(class_id: StringName) -> StringName:
	var n: SkillNodeData = get_starting_node(class_id)
	return n.skill_id if n != null else &""


func get_neighbors(skill_id: StringName) -> Array[StringName]:
	_ensure_index()
	if not _neighbors_by_id.has(skill_id):
		return []
	return (_neighbors_by_id[skill_id] as Array[StringName]).duplicate()


func get_cluster_summaries() -> Array[Dictionary]:
	_ensure_index()
	return _cluster_summaries_cache


func get_section_labels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sec: SkillTreeSectionData in sections:
		if sec == null or sec.label_text.is_empty():
			continue
		out.append({
			"section_id": sec.section_id,
			"text": sec.label_text,
			"pos": sec.label_pos,
		})
	return out
