class_name SkillTreeRingTemplate
extends RefCounted

## Plantilla estructural y de validación para los anillos del árbol (Centro → Afuera):
## - Núcleo central (`CENTER_RING`): 6 nodos START desconectados entre sí (`start_*`).
## - Anillo medio hexagonal (`OUTER_RING`, outer_hex2): 12 nodos COMMON en ciclo cerrado (6 vértices + 6 puntos medios).
## - Anillo exterior compartido (`OUTER_RING`, outer_hex3): 18 nodos COMMON (6 arcos de 3 nodos entre brazos adyacentes).

const EXPECTED_CENTER_NODES: int = 6
const EXPECTED_HEX2_NODES: int = 12
const EXPECTED_HEX3_NODES: int = 18


static func validate_center_ring(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		return ["Sección central nula."]
	if section.section_kind != SkillTreeSectionData.SectionKind.CENTER_RING:
		errors.append("Sección central '%s' debe ser CENTER_RING." % String(section.section_id))
	if section.nodes.size() != EXPECTED_CENTER_NODES:
		errors.append("Núcleo central '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), EXPECTED_CENTER_NODES, section.nodes.size()
		])

	var start_ids: Array[StringName] = []
	for n: SkillNodeData in section.nodes:
		if n != null and n.skill_id != &"":
			start_ids.append(n.skill_id)

	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Núcleo central '%s': nodo nulo." % String(section.section_id))
			continue
		if n.node_type != SkillNodeData.NodeType.START or not n.is_starting_node:
			errors.append("Núcleo central: '%s' debe ser START con is_starting_node=true." % String(n.skill_id))
		if n.node_scope != SkillNodeData.NodeScope.COMMON:
			errors.append("Núcleo central: '%s' debe ser COMMON." % String(n.skill_id))
		if n.is_pending or n.pending_blocks_purchase:
			errors.append("Núcleo central: '%s' no debe estar marcado pendiente/bloqueado." % String(n.skill_id))
		for nb_id: StringName in n.neighbor_ids:
			if start_ids.has(nb_id):
				errors.append("Núcleo central: '%s' no debe conectarse directamente con otro START (%s)." % [
					String(n.skill_id), String(nb_id)
				])
	return errors


static func validate_outer_ring(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		return ["Sección exterior nula."]
	if section.section_kind != SkillTreeSectionData.SectionKind.OUTER_RING:
		errors.append("Sección '%s' debe ser OUTER_RING." % String(section.section_id))
	var expected_nodes: int = EXPECTED_HEX3_NODES if section.section_id == &"outer_hex3" else EXPECTED_HEX2_NODES
	if section.nodes.size() != expected_nodes:
		errors.append("Anillo '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), expected_nodes, section.nodes.size()
		])
	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Anillo medio '%s': nodo nulo." % String(section.section_id))
			continue
		var is_hex3_hybrid: bool = (
			section.section_id == &"outer_hex3"
			and n.node_type == SkillNodeData.NodeType.NOTABLE
			and String(n.skill_id).ends_with("_c")
		)
		var expected_scope: int = SkillNodeData.NodeScope.SPECIAL if is_hex3_hybrid else SkillNodeData.NodeScope.COMMON
		if n.node_scope != expected_scope:
			var scope_name: String = "SPECIAL" if expected_scope == SkillNodeData.NodeScope.SPECIAL else "COMMON"
			errors.append("Anillo medio: '%s' debe ser %s." % [String(n.skill_id), scope_name])
		if n.node_type == SkillNodeData.NodeType.START or n.node_type == SkillNodeData.NodeType.KEYSTONE:
			errors.append("Anillo medio: '%s' no puede ser START ni KEYSTONE." % String(n.skill_id))
		if n.is_pending or n.pending_blocks_purchase:
			errors.append("Anillo medio: '%s' no debe estar marcado pendiente/bloqueado." % String(n.skill_id))
	return errors
