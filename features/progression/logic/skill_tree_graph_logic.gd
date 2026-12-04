class_name SkillTreeGraphLogic
extends RefCounted

## Gestión del grafo compartido de habilidades (sistema sin clases):
## - Nivel 1 inicia con 0 nodos adquiridos y 1 punto de habilidad para elegir cualquiera de los 6 orígenes.
## - Validación de conectividad bidireccional abierta (incluidos otros nodos de origen), nodos pendientes y rangos.

enum StatusCode {
	UNKNOWN,
	OWN_START,
	OWNED,
	PENDING_BLOCKED,
	DISCONNECTED,
	NO_POINTS,
	BUYABLE_PENDING_WARN,
	BUYABLE,
}

var skill_tree: SkillTreeData
var class_data: CharacterClassData
var skill_ranks: Dictionary = {} # skill_id -> int (irreversible)


func _init(p_skill_tree: SkillTreeData, p_class_data: CharacterClassData = null) -> void:
	skill_tree = p_skill_tree
	class_data = p_class_data


func get_all_nodes() -> Array[SkillNodeData]:
	return skill_tree.nodes if skill_tree != null else ([] as Array[SkillNodeData])


func get_starting_skill_id() -> StringName:
	if skill_tree == null:
		return &""
	for node: SkillNodeData in skill_tree.nodes:
		if node != null and node.is_starting_node and int(skill_ranks.get(node.skill_id, 0)) > 0:
			return node.skill_id
	return &""


func find_node(skill_id: StringName) -> SkillNodeData:
	return skill_tree.find_node(skill_id) if skill_tree != null else null


func is_node_pending_blocked(node: SkillNodeData) -> bool:
	if node == null or not node.is_pending:
		return false
	if node.pending_blocks_purchase:
		return true
	var neighbors: Array[StringName] = skill_tree.get_neighbors(node.skill_id) if skill_tree != null else []
	return neighbors.size() <= 1


func get_skill_status(skill_id: StringName, available_skill_points: int) -> Dictionary:
	var node: SkillNodeData = find_node(skill_id)
	if node == null:
		return {
			"exists": false,
			"owned": false,
			"is_start_node": false,
			"is_own_start": false,
			"pending_warn": false,
			"pending_blocked": false,
			"can_buy": false,
			"status_code": StatusCode.UNKNOWN,
			"reason": "Nodo desconocido.",
		}

	var is_start: bool = node.is_starting_node
	var current_rank: int = int(skill_ranks.get(skill_id, 0))
	if current_rank >= node.max_rank:
		return {
			"exists": true,
			"owned": true,
			"is_start_node": is_start,
			"is_own_start": is_start,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"status_code": StatusCode.OWN_START if is_start else StatusCode.OWNED,
			"reason": "Origen adquirido." if is_start else "Ya adquirido.",
		}

	if is_node_pending_blocked(node):
		var blocked_msg: String = node.pending_note if not node.pending_note.is_empty() else "Pendiente de implementación (final de cadena no comprable)."
		return {
			"exists": true,
			"owned": false,
			"is_start_node": is_start,
			"is_own_start": false,
			"pending_warn": true,
			"pending_blocked": true,
			"can_buy": false,
			"status_code": StatusCode.PENDING_BLOCKED,
			"reason": blocked_msg,
		}

	var tree_is_empty: bool = skill_ranks.is_empty()
	var neighbors: Array[StringName] = skill_tree.get_neighbors(skill_id) if skill_tree != null else []
	var has_connected_neighbor: bool = neighbors.is_empty() and get_all_nodes().size() <= 1
	if is_start and tree_is_empty:
		has_connected_neighbor = true
	else:
		for nb_id: StringName in neighbors:
			if int(skill_ranks.get(nb_id, 0)) > 0:
				has_connected_neighbor = true
				break

	if not has_connected_neighbor:
		var disc_reason: String = "Elige uno de los 6 nodos de origen para iniciar tu recorrido." if tree_is_empty else "Requiere un nodo conectado comprado."
		return {
			"exists": true,
			"owned": false,
			"is_start_node": is_start,
			"is_own_start": false,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"status_code": StatusCode.DISCONNECTED,
			"reason": disc_reason,
		}

	if available_skill_points <= 0:
		return {
			"exists": true,
			"owned": false,
			"is_start_node": is_start,
			"is_own_start": false,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"status_code": StatusCode.NO_POINTS,
			"reason": "Sin puntos de árbol disponibles.",
		}

	var ok_reason: String = ""
	if is_start and tree_is_empty:
		ok_reason = "Puerta de origen disponible para iniciar tu camino."
	elif node.is_pending:
		ok_reason = node.pending_note if not node.pending_note.is_empty() else "Aviso: efecto aún pendiente (se compra para avanzar)."
	return {
		"exists": true,
		"owned": false,
		"is_start_node": is_start,
		"is_own_start": false,
		"pending_warn": node.is_pending,
		"pending_blocked": false,
		"can_buy": true,
		"status_code": StatusCode.BUYABLE_PENDING_WARN if node.is_pending else StatusCode.BUYABLE,
		"reason": ok_reason,
	}


func can_invest(skill_id: StringName, available_skill_points: int) -> bool:
	return bool(get_skill_status(skill_id, available_skill_points).get("can_buy", false))


func invest(skill_id: StringName, xp_logic: XpLevelLogic) -> bool:
	## Asignación permanente: no se puede quitar ni reasignar.
	if xp_logic == null or not can_invest(skill_id, xp_logic.available_skill_points):
		return false
	if not xp_logic.spend_skill_point():
		return false
	skill_ranks[skill_id] = int(skill_ranks.get(skill_id, 0)) + 1
	return true
