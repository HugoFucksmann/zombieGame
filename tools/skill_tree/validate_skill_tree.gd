extends SceneTree

## Validador headless en Godot del árbol compartido modularizado (Centro → Afuera en 3 anillos, 318 nodos).
## Ejecutar con:
##   godot --headless --script res://tools/skill_tree/validate_skill_tree.gd

const EXPECTED_SECTION_COUNT: int = 15
const EXPECTED_NODE_COUNT: int = 318
const EXPECTED_CLUSTER_COUNT: int = 18
const EXPECTED_MAX_LEVEL: int = 24
const MIN_NODE_DISTANCE_PX: float = 84.0


func _init() -> void:
	var errors: Array[String] = []
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	if cfg == null:
		errors.append("No se pudo cargar res://data/progression/progression_config.tres")
	elif cfg.max_level != EXPECTED_MAX_LEVEL:
		errors.append("ProgressionConfigData.max_level esperado %d, encontrado %d." % [EXPECTED_MAX_LEVEL, cfg.max_level])

	var tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	if tree == null:
		errors.append("No se pudo cargar res://data/progression/shared_skill_tree.tres")
	else:
		if tree.sections.size() != EXPECTED_SECTION_COUNT:
			errors.append("Se esperaban %d secciones en SkillTreeData.sections, encontradas %d." % [
				EXPECTED_SECTION_COUNT, tree.sections.size()
			])
		if tree.layout_config == null:
			errors.append("SkillTreeData.layout_config es null.")
		if tree.nodes.size() != EXPECTED_NODE_COUNT:
			errors.append("Se esperaban %d nodos totales, encontrados %d." % [
				EXPECTED_NODE_COUNT, tree.nodes.size()
			])

		for sec: SkillTreeSectionData in tree.sections:
			if sec == null:
				errors.append("Sección nula en SkillTreeData.sections.")
				continue
			match sec.section_kind:
				SkillTreeSectionData.SectionKind.CENTER_RING:
					errors.append_array(SkillTreeRingTemplate.validate_center_ring(sec))
				SkillTreeSectionData.SectionKind.OUTER_RING:
					errors.append_array(SkillTreeRingTemplate.validate_outer_ring(sec))
				SkillTreeSectionData.SectionKind.BRANCH_SECTOR:
					errors.append_array(SkillTreeSectorTemplate.validate_section(sec))
				SkillTreeSectionData.SectionKind.UTILITY_ZONE:
					errors.append_array(SkillTreeZoneTemplate.validate_section(sec))

		var clusters: Array[Dictionary] = tree.get_cluster_summaries()
		if clusters.size() != EXPECTED_CLUSTER_COUNT:
			errors.append("Se esperaban %d clusters, encontrados %d." % [EXPECTED_CLUSTER_COUNT, clusters.size()])
		for csum: Dictionary in clusters:
			errors.append_array(SkillTreeClusterTemplate.validate_cluster(csum))

		for node: SkillNodeData in tree.nodes:
			if node == null or node.skill_id == &"":
				errors.append("Nodo nulo o sin skill_id.")
				continue
			for nb_id: StringName in node.neighbor_ids:
				var nb: SkillNodeData = tree.find_node(nb_id)
				if nb == null or not nb.neighbor_ids.has(node.skill_id):
					errors.append("Arista asimétrica o rota: %s -> %s" % [String(node.skill_id), String(nb_id)])

		# Distancia mínima entre cualquier par de nodos
		var total: int = tree.nodes.size()
		for i: int in total:
			var a: SkillNodeData = tree.nodes[i]
			if a == null:
				continue
			for j: int in range(i + 1, total):
				var b: SkillNodeData = tree.nodes[j]
				if b == null:
					continue
				var dist: float = a.graph_pos.distance_to(b.graph_pos)
				if dist < MIN_NODE_DISTANCE_PX:
					errors.append("Nodos demasiado cercanos (%.1f px < %.1f px): %s y %s" % [
						dist, MIN_NODE_DISTANCE_PX, String(a.skill_id), String(b.skill_id)
					])

		var snapshot_path: String = ProjectSettings.globalize_path("res://tools/skill_tree/golden_skill_tree_snapshot.json")
		if FileAccess.file_exists(snapshot_path):
			var raw_text: String = FileAccess.get_file_as_string(snapshot_path)
			var parsed: Variant = JSON.parse_string(raw_text)
			if parsed is Dictionary:
				var g_nodes: Array = (parsed as Dictionary).get("nodes", [])
				if g_nodes.size() != tree.nodes.size():
					errors.append("Cantidad de nodos difiere del snapshot dorado (%d vs %d)." % [tree.nodes.size(), g_nodes.size()])
				for g_entry: Variant in g_nodes:
					if not (g_entry is Dictionary):
						continue
					var gd := g_entry as Dictionary
					var sid := StringName(str(gd.get("skill_id", "")))
					var cur: SkillNodeData = tree.find_node(sid)
					if cur == null:
						errors.append("Falta nodo del snapshot dorado: %s" % String(sid))
						continue
					if cur.display_name != str(gd.get("display_name", "")):
						errors.append("display_name difiere en %s" % String(sid))
					if int(cur.node_type) != int(gd.get("node_type", -1)):
						errors.append("node_type difiere en %s" % String(sid))
					if int(cur.node_scope) != int(gd.get("node_scope", -1)):
						errors.append("node_scope difiere en %s" % String(sid))

	if errors.is_empty():
		print("[OK] validate_skill_tree.gd: %d secciones, %d nodos, %d clusters, separación >= %.0f px y simetría verificados." % [
			EXPECTED_SECTION_COUNT, EXPECTED_NODE_COUNT, EXPECTED_CLUSTER_COUNT, MIN_NODE_DISTANCE_PX
		])
		quit(0)
	else:
		for err: String in errors:
			push_error(err)
			print("[FAIL] " + err)
		quit(1)
