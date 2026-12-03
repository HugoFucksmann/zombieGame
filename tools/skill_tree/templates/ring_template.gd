class_name SkillTreeRingTemplate
extends RefCounted

## Plantilla estructural y de validación para los anillos hexagonales:
## - Hexágono central (`CENTER_RING`): 6 nodos CENTER en ciclo cerrado.
## - Segundo hexágono (`OUTER_RING`): 12 nodos COMMON en ciclo cerrado (6 vértices + 6 puntos medios).

const EXPECTED_CENTER_NODES: int = 6
const EXPECTED_OUTER_NODES: int = 12


static func validate_center_ring(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		return ["Sección central nula."]
	if section.nodes.size() != EXPECTED_CENTER_NODES:
		errors.append("Anillo central '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), EXPECTED_CENTER_NODES, section.nodes.size()
		])
	for n: SkillNodeData in section.nodes:
		if n == null:
			continue
		if n.node_type != SkillNodeData.NodeType.CENTER or n.node_scope != SkillNodeData.NodeScope.COMMON:
			errors.append("Anillo central: '%s' debe ser CENTER y COMMON." % String(n.skill_id))
	return errors


static func validate_outer_ring(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		return ["Sección exterior nula."]
	if section.nodes.size() != EXPECTED_OUTER_NODES:
		errors.append("2.º hexágono '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), EXPECTED_OUTER_NODES, section.nodes.size()
		])
	for n: SkillNodeData in section.nodes:
		if n == null:
			continue
		if n.node_scope != SkillNodeData.NodeScope.COMMON:
			errors.append("2.º hexágono: '%s' debe ser COMMON." % String(n.skill_id))
	return errors
