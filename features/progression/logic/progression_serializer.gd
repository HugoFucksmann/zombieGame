class_name ProgressionSerializer
extends RefCounted

## Serialización y saneado al deserializar el estado de progresión de un superviviente.


static func to_dict(prog: CharacterProgressionLogic) -> Dictionary:
	var rolled_out: Dictionary = {}
	for k: Variant in prog.rolled_base_stats.keys():
		rolled_out[str(k)] = int(prog.rolled_base_stats[k])

	var skills_out: Dictionary = {}
	for k: Variant in prog.skill_ranks.keys():
		var rank: int = int(prog.skill_ranks[k])
		if rank > 0:
			skills_out[str(k)] = rank

	var upgrades_out: Dictionary = {}
	for k: Variant in prog.stat_upgrade_levels.keys():
		var lvl: int = int(prog.stat_upgrade_levels[k])
		if lvl > 0:
			upgrades_out[str(k)] = lvl

	var resolved_skin_id: String = String(prog.skin_id) if prog.skin_id != &"" else String(GameDataCatalog.DEFAULT_SKIN_ID)
	return {
		"char_id": String(prog.char_id),
		"skin_id": resolved_skin_id,
		"level": prog.level,
		"xp": prog.xp,
		"xp_to_next": prog.xp_to_next,
		"available_skill_points": prog.available_skill_points,
		"available_stat_points": prog.available_stat_points,
		"rolled_base_stats": rolled_out,
		"skill_ranks": skills_out,
		"stat_upgrade_levels": upgrades_out,
	}


static func from_dict(
	data: Dictionary,
	p_class_data: CharacterClassData = null,
	p_config: ProgressionConfigData = null,
	p_skill_tree: SkillTreeData = null
) -> CharacterProgressionLogic:
	var cfg: ProgressionConfigData = p_config if p_config != null else GameDataCatalog.load_progression_config()
	var cid := StringName(str(data.get("char_id", "")))
	var fallback_skin: String = String(p_class_data.class_id) if (p_class_data != null and p_class_data.class_id != &"") else String(GameDataCatalog.DEFAULT_SKIN_ID)
	var skin_id := StringName(str(data.get("skin_id", data.get("class_id", fallback_skin))))
	var rolled_in: Dictionary = {}
	var raw_rolled: Variant = data.get("rolled_base_stats", {})
	if raw_rolled is Dictionary:
		for k: Variant in (raw_rolled as Dictionary).keys():
			var s_id := StringName(str(k))
			if StatDefinitionData.is_rolled_stat(s_id):
				rolled_in[s_id] = clampi(int((raw_rolled as Dictionary)[k]), cfg.stat_roll_min, cfg.stat_roll_max)

	var prog := CharacterProgressionLogic.new(cid, p_class_data, rolled_in, cfg, p_skill_tree, skin_id)
	prog.level = clampi(int(data.get("level", 1)), 1, cfg.max_level)
	prog.xp_to_next = maxi(1, int(data.get("xp_to_next", cfg.get_xp_for_level(prog.level))))
	prog.xp = clampi(int(data.get("xp", 0)), 0, maxi(0, prog.xp_to_next - 1))
	prog.available_skill_points = maxi(0, int(data.get("available_skill_points", 0)))
	prog.available_stat_points = maxi(0, int(data.get("available_stat_points", 0)))

	prog.skill_ranks.clear()
	var raw_skills: Variant = data.get("skill_ranks", {})
	if raw_skills is Dictionary:
		for k: Variant in (raw_skills as Dictionary).keys():
			var skill_id := StringName(str(k))
			var node: SkillNodeData = prog.find_skill_node(skill_id)
			if node == null:
				continue
			var rank: int = clampi(int((raw_skills as Dictionary)[k]), 0, node.max_rank)
			if rank > 0:
				prog.skill_ranks[skill_id] = rank

	prog.stat_upgrade_levels.clear()
	var raw_upgrades: Variant = data.get("stat_upgrade_levels", {})
	if raw_upgrades is Dictionary:
		for k: Variant in (raw_upgrades as Dictionary).keys():
			var stat_id := StringName(str(k))
			if not StatDefinitionData.STAT_ORDER.has(stat_id):
				continue
			var lvl: int = clampi(int((raw_upgrades as Dictionary)[k]), 0, cfg.get_stat_max_points(stat_id))
			if lvl > 0:
				prog.stat_upgrade_levels[stat_id] = lvl

	return prog
