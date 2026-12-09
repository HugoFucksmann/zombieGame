class_name TestProgressionSerializer
extends TestCaseBase

## `ProgressionSerializer`: roundtrip y saneado de datos corruptos o fuera de rango al cargar.


func run() -> void:
	_test_roundtrip_preserves_progress()
	_test_from_dict_clamps_and_drops_invalid_entries()
	_test_empty_dict_yields_fresh_profile()


func _first_skill_id(tree: SkillTreeData) -> StringName:
	for n: SkillNodeData in tree.nodes:
		if n.is_starting_node:
			return n.skill_id
	return &""


func _test_roundtrip_preserves_progress() -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	var rolled: Dictionary = StatUpgradeLogic.roll_all_stats()
	var prog := CharacterProgressionLogic.new(&"char_a", rolled, cfg, tree)
	prog.add_xp(120)
	var start_id: StringName = _first_skill_id(tree)
	prog.skill_ranks[start_id] = 1
	prog.stat_upgrade_levels[StatDefinitionData.STAT_MAX_HP] = 2

	var data: Dictionary = ProgressionSerializer.to_dict(prog)
	assert_eq(data["char_id"], "char_a", "to_dict stores the char id as a String")
	assert_true((data["skill_ranks"] as Dictionary).has(String(start_id)), "to_dict stores purchased skills")
	assert_false((data["skill_ranks"] as Dictionary).has("zero_rank"), "to_dict omits unpurchased skills")

	var restored: CharacterProgressionLogic = ProgressionSerializer.from_dict(data, cfg, tree)
	assert_eq(restored.char_id, &"char_a", "from_dict restores the char id")
	assert_eq(restored.level, prog.level, "roundtrip keeps level")
	assert_eq(restored.xp, prog.xp, "roundtrip keeps xp")
	assert_eq(restored.xp_to_next, prog.xp_to_next, "roundtrip keeps xp_to_next")
	assert_eq(restored.available_skill_points, prog.available_skill_points, "roundtrip keeps skill points")
	assert_eq(restored.available_stat_points, prog.available_stat_points, "roundtrip keeps stat points")
	assert_eq(int(restored.skill_ranks.get(start_id, 0)), 1, "roundtrip keeps skill ranks")
	assert_eq(int(restored.stat_upgrade_levels.get(StatDefinitionData.STAT_MAX_HP, 0)), 2, "roundtrip keeps stat upgrades")
	for k: Variant in prog.rolled_base_stats.keys():
		assert_eq(int(restored.rolled_base_stats.get(k, -1)), int(prog.rolled_base_stats[k]), "roundtrip keeps rolled stat %s" % str(k))


func _test_from_dict_clamps_and_drops_invalid_entries() -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	var start_id: StringName = _first_skill_id(tree)
	var corrupt: Dictionary = {
		"char_id": "hacker",
		"level": 9999,
		"xp": 999999,
		"xp_to_next": 100,
		"available_skill_points": -5,
		"available_stat_points": -1,
		"rolled_base_stats": {
			String(StatDefinitionData.ROLLED_STAT_ORDER[0]): 99,
			"not_a_stat": 12,
		},
		"skill_ranks": {String(start_id): 99, "ghost_skill": 3},
		"stat_upgrade_levels": {String(StatDefinitionData.STAT_MAX_HP): 9999, "ghost_stat": 4},
	}
	var prog: CharacterProgressionLogic = ProgressionSerializer.from_dict(corrupt, cfg, tree)
	assert_eq(prog.level, cfg.max_level, "level is clamped to max_level")
	assert_true(prog.xp < prog.xp_to_next, "xp is clamped below xp_to_next")
	assert_eq(prog.available_skill_points, 0, "negative skill points are clamped to 0")
	assert_eq(prog.available_stat_points, 0, "negative stat points are clamped to 0")
	var first_stat: StringName = StatDefinitionData.ROLLED_STAT_ORDER[0]
	assert_eq(int(prog.rolled_base_stats.get(first_stat, 0)), cfg.stat_roll_max, "rolled stat is clamped to stat_roll_max")
	assert_false(prog.rolled_base_stats.has(&"not_a_stat"), "unknown rolled stats are dropped")
	assert_false(prog.skill_ranks.has(&"ghost_skill"), "unknown skills are dropped")
	var node: SkillNodeData = tree.find_node(start_id)
	assert_eq(int(prog.skill_ranks.get(start_id, 0)), node.max_rank, "skill rank is clamped to the node max_rank")
	assert_false(prog.stat_upgrade_levels.has(&"ghost_stat"), "unknown stat upgrades are dropped")
	assert_eq(
		int(prog.stat_upgrade_levels.get(StatDefinitionData.STAT_MAX_HP, 0)),
		cfg.get_stat_max_points(StatDefinitionData.STAT_MAX_HP),
		"stat upgrade level is clamped to the configured cap"
	)


func _test_empty_dict_yields_fresh_profile() -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var prog: CharacterProgressionLogic = ProgressionSerializer.from_dict({}, cfg, GameDataCatalog.load_skill_tree())
	assert_eq(prog.level, 1, "empty data yields a level 1 profile")
	assert_eq(prog.xp, 0, "empty data yields 0 xp")
	assert_true(prog.skill_ranks.is_empty(), "empty data yields no skills")
	assert_true(prog.stat_upgrade_levels.is_empty(), "empty data yields no stat upgrades")
