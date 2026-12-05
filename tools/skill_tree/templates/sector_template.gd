class_name SkillTreeSectorTemplate
extends RefCounted

## Plantilla estructural y de validación para un sector de arma (51 nodos, Centro → Afuera):
## - Zona interior (7 nodos COMMON): 3 riel izq + 3 riel der + 1 unión Notable (`*_hub`).
## - Dos brazos divergentes A y B (22 nodos c/u): 17 nodos COMMON de recorrido (con 3 Notables `am1..3`/`bm1..3`)
##   + 1 cluster final PoE SPECIAL de 5 nodos (`*1, *2, *3, *n, *ka`/`*kb`).

const EXPECTED_SECTION_NODES: int = 51
const EXPECTED_COMMON_COUNT: int = 41
const EXPECTED_SPECIAL_COUNT: int = 10
const EXPECTED_NOTABLE_COUNT: int = 10
const EXPECTED_KEYSTONE_COUNT: int = 2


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
	var notable_count: int = 0
	var keystone_count: int = 0
	var hub_count: int = 0
	for n: SkillNodeData in section.nodes:
		if n == null:
			errors.append("Sector '%s': nodo nulo." % String(section.section_id))
			continue
		if n.is_starting_node or n.node_type == SkillNodeData.NodeType.START:
			start_count += 1
		if n.is_pending or n.pending_blocks_purchase:
			errors.append("Sector '%s': '%s' no debe estar pendiente/bloqueado." % [
				String(section.section_id), String(n.skill_id)
			])
		if n.node_scope == SkillNodeData.NodeScope.COMMON:
			common_count += 1
			if n.node_type == SkillNodeData.NodeType.NOTABLE and String(n.skill_id).ends_with("_hub"):
				hub_count += 1
		else:
			special_count += 1
		if n.node_type == SkillNodeData.NodeType.NOTABLE:
			notable_count += 1
		elif n.node_type == SkillNodeData.NodeType.KEYSTONE:
			keystone_count += 1

	if start_count != 0:
		errors.append("Sector '%s': los nodos START viven en center_hex1, encontrados %d." % [
			String(section.section_id), start_count
		])
	if common_count != EXPECTED_COMMON_COUNT or special_count != EXPECTED_SPECIAL_COUNT:
		errors.append("Sector '%s': distribución esperada %d COMMON / %d SPECIAL, actual %d / %d." % [
			String(section.section_id), EXPECTED_COMMON_COUNT, EXPECTED_SPECIAL_COUNT, common_count, special_count
		])
	if notable_count != EXPECTED_NOTABLE_COUNT or keystone_count != EXPECTED_KEYSTONE_COUNT:
		errors.append("Sector '%s': se esperaban %d NOTABLE y %d KEYSTONE, actual %d / %d." % [
			String(section.section_id), EXPECTED_NOTABLE_COUNT, EXPECTED_KEYSTONE_COUNT, notable_count, keystone_count
		])
	if hub_count != 1:
		errors.append("Sector '%s': debe tener 1 nodo *_hub NOTABLE COMMON." % String(section.section_id))
	return errors
