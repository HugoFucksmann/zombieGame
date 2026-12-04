class_name SkillTreeSectorTemplate
extends RefCounted

## Plantilla estructural y de validación para un sector de rama de arma (18 nodos):
## 1 inicio gratuito + 3 nodos rail izq + 3 nodos rail der + 1 unión Notable COMMON + 2 clusters (A y B) de 5 nodos.

const EXPECTED_SECTION_NODES: int = 18
const EXPECTED_COMMON_COUNT: int = 8 # 1 start + 3 left + 3 right + 1 hub
const EXPECTED_SPECIAL_COUNT: int = 10 # 2 clusters * 5 nodos


static func validate_section(section: SkillTreeSectionData) -> Array[String]:
	var errors: Array[String] = []
	if section == null:
		errors.append("Sección de rama nula.")
		return errors
	if section.section_kind != SkillTreeSectionData.SectionKind.BRANCH_SECTOR:
		errors.append("Sección '%s' debe ser BRANCH_SECTOR." % String(section.section_id))
	if section.nodes.size() != EXPECTED_SECTION_NODES:
		errors.append("Sector '%s': se esperaban %d nodos, encontrados %d." % [
			String(section.section_id), EXPECTED_SECTION_NODES, section.nodes.size()
		])

	var start_count: int = 0
	var common_count: int = 0
	var special_count: int = 0
	var hub_count: int = 0
	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Sector '%s': nodo nulo." % String(section.section_id))
			continue
		if n.is_starting_node:
			start_count += 1
		if n.node_scope == SkillNodeData.NodeScope.COMMON:
			common_count += 1
			if n.node_type == SkillNodeData.NodeType.NOTABLE and String(n.skill_id).ends_with("_hub"):
				hub_count += 1
		else:
			special_count += 1

	if start_count != 1:
		errors.append("Sector '%s': debe tener exactamente 1 nodo START." % String(section.section_id))
	if common_count != EXPECTED_COMMON_COUNT or special_count != EXPECTED_SPECIAL_COUNT:
		errors.append("Sector '%s': distribución esperada %d COMMON / %d SPECIAL, actual %d / %d." % [
			String(section.section_id), EXPECTED_COMMON_COUNT, EXPECTED_SPECIAL_COUNT, common_count, special_count
		])
	if hub_count != 1:
		errors.append("Sector '%s': debe tener 1 nodo *_hub NOTABLE COMMON." % String(section.section_id))
	return errors
