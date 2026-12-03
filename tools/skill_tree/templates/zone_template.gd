class_name SkillTreeZoneTemplate
extends RefCounted

## Plantilla estructural y de validación para una zona de utilidad entre clases (8 nodos):
## puente COMMON de 3 nodos + 1 cluster PoE SPECIAL de 5 nodos conectado al nodo central del puente.

const EXPECTED_SECTION_NODES: int = 8
const EXPECTED_COMMON_COUNT: int = 3
const EXPECTED_SPECIAL_COUNT: int = 5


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
	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Zona '%s': nodo nulo." % String(section.section_id))
			continue
		if n.node_scope == SkillNodeData.NodeScope.COMMON:
			common_count += 1
		else:
			special_count += 1

	if common_count != EXPECTED_COMMON_COUNT or special_count != EXPECTED_SPECIAL_COUNT:
		errors.append("Zona '%s': distribución esperada %d COMMON / %d SPECIAL, actual %d / %d." % [
			String(section.section_id), EXPECTED_COMMON_COUNT, EXPECTED_SPECIAL_COUNT, common_count, special_count
		])
	return errors
