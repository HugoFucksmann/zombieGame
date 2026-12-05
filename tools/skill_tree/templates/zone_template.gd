class_name SkillTreeZoneTemplate
extends RefCounted

## Plantilla estructural y de validación para una zona compartida en anillo medio (7 nodos):
## - 2 puentes laterales COMMON (`zone_*_l`, `zone_*_r`) conectados al vértice `hex2_*`.
## - 1 cluster PoE SPECIAL de 5 nodos (`zone_*_a1`, `_a2`, `_a3`, `_an`, `_ka`).

const EXPECTED_SECTION_NODES: int = 7
const EXPECTED_COMMON_COUNT: int = 2
const EXPECTED_SPECIAL_COUNT: int = 5
const EXPECTED_NOTABLE_COUNT: int = 1
const EXPECTED_KEYSTONE_COUNT: int = 1


static func validate_section(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		errors.append("Sección de zona nula.")
		return errors
	if section.section_kind != SkillTreeSectionData.SectionKind.UTILITY_ZONE:
		errors.append("Sección '%s' debe ser UTILITY_ZONE." % String(section.section_id))
	if section.nodes.size() != EXPECTED_SECTION_NODES:
		errors.append("Zona '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), EXPECTED_SECTION_NODES, section.nodes.size()
		])

	var common_count: int = 0
	var special_count: int = 0
	var notable_count: int = 0
	var keystone_count: int = 0
	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Zona '%s': nodo nulo." % String(section.section_id))
			continue
		if n.is_pending or n.pending_blocks_purchase:
			errors.append("Zona '%s': '%s' no debe estar pendiente/bloqueado." % [
				String(section.section_id), String(n.skill_id)
			])
		if n.node_scope == SkillNodeData.NodeScope.COMMON:
			common_count += 1
		else:
			special_count += 1
		if n.node_type == SkillNodeData.NodeType.NOTABLE:
			notable_count += 1
		elif n.node_type == SkillNodeData.NodeType.KEYSTONE:
			keystone_count += 1

	if common_count != EXPECTED_COMMON_COUNT or special_count != EXPECTED_SPECIAL_COUNT:
		errors.append("Zona '%s': distribución esperada %d COMMON / %d SPECIAL, actual %d / %d." % [
			String(section.section_id), EXPECTED_COMMON_COUNT, EXPECTED_SPECIAL_COUNT, common_count, special_count
		])
	if notable_count != EXPECTED_NOTABLE_COUNT or keystone_count != EXPECTED_KEYSTONE_COUNT:
		errors.append("Zona '%s': se esperaban %d NOTABLE y %d KEYSTONE, actual %d / %d." % [
			String(section.section_id), EXPECTED_NOTABLE_COUNT, EXPECTED_KEYSTONE_COUNT, notable_count, keystone_count
		])
	return errors
