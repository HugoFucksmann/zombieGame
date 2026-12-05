class_name SkillTreeClusterTemplate
extends RefCounted

## Plantilla estructural y de validación para clusters PoE de 5 nodos:
## 1 entrada + 2 nodos laterales sobre un aro + 1 Notable en el borde opuesto + 1 Keystone exterior.
## Las secciones `.tres` son la fuente de verdad; esta plantilla sirve como guía y validador de invariantes.

const EXPECTED_NODE_COUNT: int = 5
const DEFAULT_CLUSTER_RADIUS: float = 58.0
const ZONE_CLUSTER_RADIUS: float = 54.0


static func compute_ring_positions(
	center: Vector2,
	radius: float,
	entry_angle_rad: float,
	keystone_distance: float = 140.0
) -> Dictionary:
	## Devuelve las posiciones canónicas para los 5 nodos del cluster dado su centro, radio y ángulo de entrada.
	var outward: float = entry_angle_rad + PI
	var entry_pos: Vector2 = center + Vector2(cos(entry_angle_rad), sin(entry_angle_rad)) * radius
	var lat_a_pos: Vector2 = center + Vector2(cos(entry_angle_rad + PI * 0.5), sin(entry_angle_rad + PI * 0.5)) * radius
	var lat_b_pos: Vector2 = center + Vector2(cos(entry_angle_rad - PI * 0.5), sin(entry_angle_rad - PI * 0.5)) * radius
	var notable_pos: Vector2 = center + Vector2(cos(outward), sin(outward)) * radius
	var keystone_pos: Vector2 = center + Vector2(cos(outward), sin(outward)) * keystone_distance
	return {
		"entry": entry_pos,
		"lateral_a": lat_a_pos,
		"lateral_b": lat_b_pos,
		"notable": notable_pos,
		"keystone": keystone_pos,
	}


static func validate_cluster(cluster_summary: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var cid: String = str(cluster_summary.get("cluster_id", ""))
	var cnodes: Array[SkillNodeData] = cluster_summary.get("nodes", []) as Array[SkillNodeData]
	if cnodes.size() != EXPECTED_NODE_COUNT:
		errors.append("Cluster '%s': se esperaban %d nodos, encontrados %d." % [cid, EXPECTED_NODE_COUNT, cnodes.size()])
		return errors

	if int(cluster_summary.get("theme", 0)) == int(SkillNodeData.ClusterTheme.NONE):
		errors.append("Cluster '%s': falta cluster_theme asignado." % cid)

	if float(cluster_summary.get("radius", 0.0)) <= 1.0:
		errors.append("Cluster '%s': cluster_radius inválido." % cid)

	var notables: int = 0
	var keystones: int = 0
	var laterals: Array[SkillNodeData] = []
	for n: SkillNodeData in cnodes:
		if n.node_scope != SkillNodeData.NodeScope.SPECIAL:
			errors.append("Cluster '%s': el nodo '%s' debe tener node_scope SPECIAL." % [cid, String(n.skill_id)])
		if n.is_pending or n.pending_blocks_purchase:
			errors.append("Cluster '%s': '%s' no debe estar pendiente ni bloqueado." % [cid, String(n.skill_id)])
		if n.node_type == SkillNodeData.NodeType.NOTABLE:
			notables += 1
		elif n.node_type == SkillNodeData.NodeType.KEYSTONE:
			keystones += 1
		if String(n.skill_id).ends_with("2") or String(n.skill_id).ends_with("3"):
			laterals.append(n)

	if notables != 1 or keystones != 1:
		errors.append("Cluster '%s': debe tener exactamente 1 NOTABLE y 1 KEYSTONE." % cid)
	if laterals.size() != 2:
		errors.append("Cluster '%s': debe tener 2 nodos laterales (*2 y *3)." % cid)
	elif laterals[0].bonuses_per_rank.keys() == laterals[1].bonuses_per_rank.keys():
		errors.append("Cluster '%s': los nodos laterales deben otorgar bonos distintos." % cid)

	return errors
