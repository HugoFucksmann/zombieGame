class_name TestDataIntegrity
extends TestCaseBase

## Integridad de `res://data/`: todo recurso listado en el catálogo carga y tiene ids únicos,
## no hay `.tres` huérfanos fuera del catálogo, las referencias cruzadas existen y el árbol de
## habilidades es un grafo coherente de 318 nodos.

const EXPECTED_SKILL_NODES: int = 318
const EXPECTED_START_NODES: int = 6


func run() -> void:
	_test_catalog_paths_load_and_ids_are_unique()
	_test_no_orphan_data_files()
	_test_cross_references_resolve()
	_test_mutant_archetypes_and_variants()
	_test_skill_tree_graph()
	_test_progression_config_sanity()


func _list_tres(dir_path: String, recursive: bool = false) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f: String in dir.get_files():
		if f.ends_with(".tres"):
			out.append("%s/%s" % [dir_path, f])
	if recursive:
		for sub: String in dir.get_directories():
			out.append_array(_list_tres("%s/%s" % [dir_path, sub], true))
	return out


func _assert_paths_load(paths: Array[String], label: String) -> void:
	for p: String in paths:
		assert_true(ResourceLoader.exists(p), "%s: %s exists" % [label, p])
		assert_true(load(p) != null, "%s: %s loads" % [label, p])


func _assert_unique(ids: Array, label: String) -> void:
	var seen: Dictionary = {}
	var dup: int = 0
	for id_val: Variant in ids:
		if seen.has(id_val):
			dup += 1
		seen[id_val] = true
	assert_eq(dup, 0, "%s ids are unique" % label)


func _test_catalog_paths_load_and_ids_are_unique() -> void:
	_assert_paths_load(GameDataCatalog.BASE_PIECE_PATHS, "base piece")
	_assert_paths_load(GameDataCatalog.RANGED_WEAPON_PATHS, "ranged weapon")
	_assert_paths_load(GameDataCatalog.MELEE_WEAPON_PATHS, "melee weapon")
	_assert_paths_load(GameDataCatalog.EQUIPMENT_PATHS, "equipment")
	_assert_paths_load(GameDataCatalog.WEAPON_MOD_PATHS, "weapon mod")
	_assert_paths_load(GameDataCatalog.MEDICINE_PATHS, "medicine")
	_assert_paths_load(GameDataCatalog.AMMO_PATHS, "ammo")
	_assert_paths_load(GameDataCatalog.MATERIAL_PATHS, "material")
	_assert_paths_load(GameDataCatalog.DEPLOYABLE_PATHS, "deployable")
	_assert_paths_load(GameDataCatalog.MUTANT_ARCHETYPE_PATHS, "mutant archetype")

	assert_eq(GameDataCatalog.load_base_pieces().size(), GameDataCatalog.BASE_PIECE_PATHS.size(), "every base piece path yields a typed resource")
	assert_eq(GameDataCatalog.load_ranged_weapons().size(), GameDataCatalog.RANGED_WEAPON_PATHS.size(), "every ranged weapon path yields a typed resource")
	assert_eq(GameDataCatalog.load_melee_weapons().size(), GameDataCatalog.MELEE_WEAPON_PATHS.size(), "every melee weapon path yields a typed resource")
	assert_eq(GameDataCatalog.load_equipment().size(), GameDataCatalog.EQUIPMENT_PATHS.size(), "every equipment path yields a typed resource")
	assert_eq(GameDataCatalog.load_weapon_mods().size(), GameDataCatalog.WEAPON_MOD_PATHS.size(), "every mod path yields a typed resource")
	assert_eq(GameDataCatalog.load_mutant_archetypes().size(), GameDataCatalog.MUTANT_ARCHETYPE_PATHS.size(), "every archetype path yields a typed resource")

	var all_ids: Array = []
	for rw: RangedWeaponData in GameDataCatalog.load_ranged_weapons():
		all_ids.append(rw.weapon_id)
	for mw: MeleeWeaponData in GameDataCatalog.load_melee_weapons():
		all_ids.append(mw.weapon_id)
	_assert_unique(all_ids, "weapon")
	var piece_ids: Array = []
	for bp: BasePieceData in GameDataCatalog.load_base_pieces():
		piece_ids.append(bp.piece_id)
	_assert_unique(piece_ids, "base piece")
	var arch_ids: Array = []
	var entity_types: Array = []
	for arch: MutantArchetypeData in GameDataCatalog.load_mutant_archetypes():
		arch_ids.append(arch.archetype_id)
		entity_types.append(arch.entity_type)
	_assert_unique(arch_ids, "mutant archetype")
	_assert_unique(entity_types, "mutant entity_type")
	var template_ids: Array = GameDataCatalog.load_all_item_templates().keys()
	_assert_unique(template_ids, "item template")


func _test_no_orphan_data_files() -> void:
	var known: Dictionary = {}
	for group: Array in [
		GameDataCatalog.BASE_PIECE_PATHS, GameDataCatalog.RANGED_WEAPON_PATHS, GameDataCatalog.MELEE_WEAPON_PATHS,
		GameDataCatalog.EQUIPMENT_PATHS, GameDataCatalog.WEAPON_MOD_PATHS, GameDataCatalog.MEDICINE_PATHS,
		GameDataCatalog.AMMO_PATHS, GameDataCatalog.MATERIAL_PATHS, GameDataCatalog.DEPLOYABLE_PATHS,
		GameDataCatalog.MUTANT_ARCHETYPE_PATHS,
	]:
		for p_var: Variant in group:
			known[str(p_var)] = true
	for dir_path: String in ["res://data/weapons", "res://data/equipment", "res://data/mods", "res://data/items", "res://data/mutants"]:
		for p: String in _list_tres(dir_path):
			if p.ends_with("horde_config.tres"):
				continue
			assert_true(known.has(p), "data file is registered in GameDataCatalog (no orphan): %s" % p)
	for p: String in _list_tres("res://data/base"):
		if p.ends_with("base_config.tres"):
			continue
		assert_true(known.has(p), "base piece file is registered in GameDataCatalog: %s" % p)


func _test_cross_references_resolve() -> void:
	var ammo_map: Dictionary = GameDataCatalog.load_ammo_map()
	for rw: RangedWeaponData in GameDataCatalog.load_ranged_weapons():
		assert_true(ammo_map.has(rw.ammo_item_id), "%s uses a known ammo type (%s)" % [rw.weapon_id, rw.ammo_item_id])
		assert_true(rw.magazine_size > 0, "%s has a positive magazine size" % rw.weapon_id)
		assert_false(rw.display_name.is_empty(), "%s has a display name" % rw.weapon_id)
		assert_eq(GameDataCatalog.get_weapon_display_name(rw.weapon_id), rw.display_name, "%s name comes from its .tres" % rw.weapon_id)
	for mw: MeleeWeaponData in GameDataCatalog.load_melee_weapons():
		assert_false(mw.display_name.is_empty(), "%s has a display name" % mw.weapon_id)
		assert_eq(GameDataCatalog.get_weapon_display_name(mw.weapon_id), mw.display_name, "%s name comes from its .tres" % mw.weapon_id)
	assert_true(GameDataCatalog.load_ranged_weapon_map().has(GameDataCatalog.STARTER_RANGED_ID), "starter ranged weapon exists")
	var melee_map: Dictionary = GameDataCatalog.load_melee_weapon_map()
	assert_true(melee_map.has(GameDataCatalog.STARTER_MELEE_ID), "starter melee weapon exists")
	assert_true(melee_map.has(GameDataCatalog.COMPANION_STARTER_MELEE_ID), "companion starter melee weapon exists")
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	for item_id: Variant in GameDataCatalog.STARTER_AMMO.keys():
		assert_true(templates.has(item_id), "starter ammo %s is a known item" % str(item_id))
	for item_id: Variant in GameDataCatalog.STARTER_MEDICINES.keys():
		assert_true(templates.has(item_id), "starter medicine %s is a known item" % str(item_id))
	assert_true(templates.has(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID), "stash chest item is a known template")
	assert_true(GameDataCatalog.load_base_piece_map().has(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID), "stash chest has a matching base piece")
	assert_true(ResourceLoader.exists(GameDataCatalog.DEFAULT_CHARACTER_MODEL_PATH), "default character model exists")
	for mod: WeaponModData in GameDataCatalog.load_weapon_mods():
		assert_true(mod != null, "weapon mod resource is typed")


func _test_mutant_archetypes_and_variants() -> void:
	var xp_map: Dictionary = GameDataCatalog.load_mutant_xp_by_entity_type()
	var known_types: Array[StringName] = [
		EntityTags.TYPE_MUTANT_COMMON, EntityTags.TYPE_MUTANT_TANK,
		EntityTags.TYPE_MUTANT_CRAWLER, EntityTags.TYPE_MUTANT_LONG,
	]
	var used_variants: Dictionary = {}
	for arch: MutantArchetypeData in GameDataCatalog.load_mutant_archetypes():
		assert_true(known_types.has(arch.entity_type), "%s entity_type matches an EntityTags constant" % arch.archetype_id)
		assert_true(xp_map.has(arch.entity_type), "%s has an XP reward entry" % arch.archetype_id)
		assert_true(arch.max_hp > 0.0 and arch.chase_speed >= arch.walk_speed, "%s has sane HP and speeds" % arch.archetype_id)
		assert_true(arch.xp_reward > 0, "%s rewards positive XP" % arch.archetype_id)
		assert_true(not arch.variants.is_empty(), "%s has at least one visual variant" % arch.archetype_id)
		for v: MutantVariantData in arch.variants:
			used_variants[v.resource_path] = true
			if v.model_path != "":
				assert_true(ResourceLoader.exists(v.model_path), "variant model exists: %s" % v.model_path)
	for p: String in _list_tres("res://data/mutants/variants"):
		assert_true(used_variants.has(p), "variant file is used by an archetype (no orphan): %s" % p)
	assert_true(load("res://data/mutants/horde_config.tres") is MutantHordeConfigData, "horde_config is a MutantHordeConfigData")


func _test_skill_tree_graph() -> void:
	var tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	assert_true(tree != null, "skill tree loads")
	if tree == null:
		return
	var nodes: Array[SkillNodeData] = tree.nodes
	assert_eq(nodes.size(), EXPECTED_SKILL_NODES, "skill tree has %d nodes" % EXPECTED_SKILL_NODES)
	var ids: Dictionary = {}
	var starts: int = 0
	var dangling: int = 0
	var asymmetric: int = 0
	for n: SkillNodeData in nodes:
		ids[n.skill_id] = true
	assert_eq(ids.size(), nodes.size(), "skill ids are unique")
	for n: SkillNodeData in nodes:
		if n.is_starting_node:
			starts += 1
		assert_true(n.max_rank >= 1, "%s has max_rank >= 1" % n.skill_id)
		for nb: StringName in n.neighbor_ids:
			if not ids.has(nb):
				dangling += 1
				continue
			var other: SkillNodeData = tree.find_node(nb)
			if other == null or not other.neighbor_ids.has(n.skill_id):
				asymmetric += 1
	assert_eq(starts, EXPECTED_START_NODES, "tree has %d starting gates" % EXPECTED_START_NODES)
	assert_eq(dangling, 0, "no neighbor id points to a missing node")
	assert_eq(asymmetric, 0, "neighbor links are symmetric")

	# Conectividad: todo nodo es alcanzable desde las puertas de inicio (las puertas no se conectan entre sí).
	var visited: Dictionary = {}
	var frontier: Array[StringName] = []
	for n: SkillNodeData in nodes:
		if n.is_starting_node:
			visited[n.skill_id] = true
			frontier.append(n.skill_id)
	while not frontier.is_empty():
		var cur: StringName = frontier.pop_back()
		for nb: StringName in tree.get_neighbors(cur):
			if not visited.has(nb):
				visited[nb] = true
				frontier.append(nb)
	assert_eq(visited.size(), nodes.size(), "every skill node is reachable from the starting gates")


func _test_progression_config_sanity() -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	assert_true(cfg != null, "progression config loads")
	if cfg == null:
		return
	assert_true(cfg.stat_roll_min < cfg.stat_roll_neutral and cfg.stat_roll_neutral < cfg.stat_roll_max, "roll range brackets the neutral value")
	var min_possible: int = cfg.stat_roll_dice_count + cfg.stat_roll_dice_offset
	var max_possible: int = cfg.stat_roll_dice_count * cfg.stat_roll_dice_sides + cfg.stat_roll_dice_offset
	assert_true(min_possible >= cfg.stat_roll_min, "dice minimum fits the configured roll range")
	assert_true(max_possible <= cfg.stat_roll_max + 3, "dice maximum stays near the configured roll range (overdrive aside)")
	assert_true(cfg.max_level > 1, "max level is above 1")
	assert_true(CharacterInventoryLogic.BASE_GRID_ROWS < CharacterInventoryLogic.MAX_GRID_ROWS, "backpack can grow beyond its base rows")
	var prev_xp: int = 0
	for lvl: int in range(1, mini(cfg.max_level, 30)):
		var need: int = cfg.get_xp_for_level(lvl)
		assert_true(need > 0, "level %d needs positive XP" % lvl)
		if lvl > 1:
			assert_true(need >= prev_xp, "XP requirement never decreases (level %d)" % lvl)
		prev_xp = need
