extends SceneTree

## Validador headless en Godot del árbol compartido modularizado.
## Ejecutar con:
##   godot --headless --script res://tools/skill_tree/validate_skill_tree.gd


func _init() -> void:
	var errors: Array[String] = []
	var tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	if tree == null:
		errors.append("No se pudo cargar res://data/progression/shared_skill_tree.tres")
	else:
		if tree.sections.size() != 14:
			errors.append("Se esperaban 14 secciones en SkillTreeData.sections, encontradas %d." % tree.sections.size())
		if tree.layout_config == null:
			errors.append("SkillTreeData.layout_config es null.")
		if tree.nodes.size() != 174:
			errors.append("Se esperaban 174 nodos totales, encontrados %d." % tree.nodes.size())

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
		if clusters.size() != 18:
			errors.append("Se esperaban 18 clusters, encontrados %d." % clusters.size())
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
		print("[OK] validate_skill_tree.gd: 14 secciones, 174 nodos, 18 clusters y simetría verificados.")
		quit(0)
	else:
		for err: String in errors:
			push_error(err)
			print("[FAIL] " + err)
		quit(1)
