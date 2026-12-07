class_name EffectiveStatsCalculator
extends RefCounted

## Cálculo puro y determinista de estadísticas efectivas combinando:
## - Tirada inicial según `ProgressionConfigData` (`StatUpgradeLogic`)
## - Puntos efectivos de atributo desde nodos comunes del árbol (`stat_pts_*`)
## - Puntos de mejora en atributos (`StatUpgradeLogic` + `ProgressionConfigData`)
## - Especializaciones por categoría de arma y medicina (`SkillTreeGraphLogic`)
## - Bonos de equipamiento recibidos por evento

const FLOAT_MULTIPLIER_KEYS: Array[String] = [
	"melee_damage_mult",
	"melee_speed_mult",
	"melee_arc_mult",
	"extra_ammo_mult",
	"healing_efficiency_mult",
	"heal_speed_mult",
]

const FLOAT_ADDITIVE_KEYS: Array[String] = [
	"stamina_on_own_kill",
	"dismember_bonus",
	"knockdown_bonus",
	"instant_kill_bonus",
	"base_heal_power",
	"interruption_resistance",
	"post_reload_damage_mult",
	"not_sprinting_dr_pct",
	"full_hp_target_headshot_mult",
	"stationary_damage_mult",
	"unalerted_damage_mult",
	"on_kill_mobility_boost",
	"close_range_damage_mult",
	"sprint_dodge_dr_pct",
	"point_blank_damage_mult",
	"melee_incoming_dr_pct",
	"low_mag_damage_mult",
	"post_dodge_damage_mult",
]

const INT_ADDITIVE_KEYS: Array[String] = [
	"post_reload_empower_shots",
	"post_dodge_empower_shots",
]


static func compute(
	config: ProgressionConfigData,
	stat_logic: StatUpgradeLogic,
	graph_logic: SkillTreeGraphLogic,
	equipment_bonuses: Dictionary
) -> Dictionary:
	var acc: Dictionary = _accumulate_skill_bonuses(graph_logic)
	var out: Dictionary = _compute_core_attributes(config, stat_logic, acc, equipment_bonuses)

	var cat_ranged_dmg_bonus: Dictionary = acc["cat_ranged_dmg_bonus"] as Dictionary
	var cat_reload_bonus: Dictionary = acc["cat_reload_bonus"] as Dictionary
	var cat_fire_rate_bonus: Dictionary = acc["cat_fire_rate_bonus"] as Dictionary
	var cat_mag_bonus: Dictionary = acc["cat_mag_bonus"] as Dictionary
	var cat_range_bonus: Dictionary = acc["cat_range_bonus"] as Dictionary
	var cat_pellets_bonus: Dictionary = acc["cat_pellets_bonus"] as Dictionary
	var cat_headshot_bonus: Dictionary = acc["cat_headshot_bonus"] as Dictionary
	var cat_body_bonus: Dictionary = acc["cat_body_bonus"] as Dictionary
	var cat_spread_cone_bonus: Dictionary = acc["cat_spread_cone_bonus"] as Dictionary
	var cat_pierce_bonus: Dictionary = acc["cat_pierce_bonus"] as Dictionary

	var skill_ranged_mult: float = float(cat_ranged_dmg_bonus.get(-1, 0.0))
	var skill_reload_mult: float = float(cat_reload_bonus.get(-1, 0.0))
	var skill_fire_rate_mult: float = float(cat_fire_rate_bonus.get(-1, 0.0))
	var skill_mag_mult: float = float(cat_mag_bonus.get(-1, 0.0))
	var skill_range_mult: float = float(cat_range_bonus.get(-1, 0.0))
	var skill_headshot_mult: float = float(cat_headshot_bonus.get(-1, 0.0))
	var skill_body_mult: float = float(cat_body_bonus.get(-1, 0.0))
	var skill_spread_cone_bonus: float = float(cat_spread_cone_bonus.get(-1, 0.0))
	var skill_pierce_count: int = int(cat_pierce_bonus.get(-1, 0))
	var base_spread_mult: float = clampf(1.0 - float(acc["skill_spread_red"]), config.min_spread_mult, config.max_spread_mult)

	var ranged_category_damage_mult: Dictionary = {}
	var ranged_category_reload_mult: Dictionary = {}
	var ranged_category_fire_rate_mult: Dictionary = {}
	var ranged_category_magazine_mult: Dictionary = {}
	var ranged_category_range_mult: Dictionary = {}
	var ranged_category_pellets_bonus: Dictionary = {}
	var ranged_category_headshot_mult: Dictionary = {}
	var ranged_category_body_mult: Dictionary = {}
	var ranged_category_spread_mult: Dictionary = {}
	var ranged_category_pierce_count: Dictionary = {}

	for cat_var: Variant in RangedWeaponData.WeaponCategory.values():
		var cat: int = int(cat_var)
		ranged_category_damage_mult[cat] = 1.0 + skill_ranged_mult + float(cat_ranged_dmg_bonus.get(cat, 0.0))
		ranged_category_reload_mult[cat] = clampf(
			1.0 + skill_reload_mult + float(cat_reload_bonus.get(cat, 0.0)),
			config.min_reload_mult,
			config.max_reload_mult
		)
		ranged_category_fire_rate_mult[cat] = clampf(
			1.0 + skill_fire_rate_mult + float(cat_fire_rate_bonus.get(cat, 0.0)),
			config.min_fire_rate_mult,
			config.max_fire_rate_mult
		)
		ranged_category_magazine_mult[cat] = clampf(
			1.0 + skill_mag_mult + float(cat_mag_bonus.get(cat, 0.0)),
			config.min_magazine_mult,
			config.max_magazine_mult
		)
		ranged_category_range_mult[cat] = clampf(
			1.0 + skill_range_mult + float(cat_range_bonus.get(cat, 0.0)),
			config.min_range_mult,
			config.max_range_mult
		)
		ranged_category_pellets_bonus[cat] = clampi(
			int(cat_pellets_bonus.get(cat, 0)),
			0,
			config.max_pellets_bonus
		)
		ranged_category_headshot_mult[cat] = maxf(
			0.5,
			1.0 + skill_headshot_mult + float(cat_headshot_bonus.get(cat, 0.0))
		)
		ranged_category_body_mult[cat] = maxf(
			0.5,
			1.0 + skill_body_mult + float(cat_body_bonus.get(cat, 0.0))
		)
		var cat_cone_scale: float = clampf(
			1.0 + skill_spread_cone_bonus + float(cat_spread_cone_bonus.get(cat, 0.0)),
			0.25,
			2.20
		)
		ranged_category_spread_mult[cat] = clampf(
			base_spread_mult * cat_cone_scale,
			config.min_spread_mult,
			2.20
		)
		ranged_category_pierce_count[cat] = clampi(
			skill_pierce_count + int(cat_pierce_bonus.get(cat, 0)),
			0,
			config.max_pierce_count
		)

	var eq_noise_bonus: float = float(equipment_bonuses.get(&"noise_mult_bonus", 0.0))

	out["melee_stamina_cost_mult"] = clampf(
		1.0 - float(acc["skill_melee_stam_red"]),
		config.min_melee_stamina_cost_mult,
		config.max_melee_stamina_cost_mult
	)
	out["ranged_damage_mult"] = 1.0 + skill_ranged_mult
	out["ranged_category_damage_mult"] = ranged_category_damage_mult
	out["reload_speed_mult"] = clampf(1.0 + skill_reload_mult, config.min_reload_mult, config.max_reload_mult)
	out["ranged_category_reload_mult"] = ranged_category_reload_mult
	out["fire_rate_mult"] = clampf(1.0 + skill_fire_rate_mult, config.min_fire_rate_mult, config.max_fire_rate_mult)
	out["ranged_category_fire_rate_mult"] = ranged_category_fire_rate_mult
	out["magazine_size_mult"] = clampf(1.0 + skill_mag_mult, config.min_magazine_mult, config.max_magazine_mult)
	out["ranged_category_magazine_mult"] = ranged_category_magazine_mult
	out["max_range_mult"] = clampf(1.0 + skill_range_mult, config.min_range_mult, config.max_range_mult)
	out["ranged_category_range_mult"] = ranged_category_range_mult
	out["ranged_category_pellets_bonus"] = ranged_category_pellets_bonus
	out["headshot_damage_mult"] = maxf(0.5, 1.0 + skill_headshot_mult)
	out["ranged_category_headshot_mult"] = ranged_category_headshot_mult
	out["body_damage_mult"] = maxf(0.5, 1.0 + skill_body_mult)
	out["ranged_category_body_mult"] = ranged_category_body_mult
	out["ranged_pierce_count"] = clampi(skill_pierce_count, 0, config.max_pierce_count)
	out["ranged_category_pierce_count"] = ranged_category_pierce_count

	out["spread_mult"] = base_spread_mult
	out["ranged_category_spread_mult"] = ranged_category_spread_mult
	out["recoil_mult"] = clampf(1.0 - float(acc["skill_recoil_red"]), config.min_recoil_mult, config.max_recoil_mult)
	out["noise_mult"] = clampf(
		(1.0 - float(acc["skill_noise_red"])) * maxf(config.min_equipment_noise_factor, 1.0 + eq_noise_bonus),
		config.min_noise_mult,
		config.max_noise_mult
	)

	var float_mults: Dictionary = acc["float_mults"] as Dictionary
	for k: String in FLOAT_MULTIPLIER_KEYS:
		out[k] = 1.0 + float(float_mults.get(k, 0.0))

	var float_adds: Dictionary = acc["float_adds"] as Dictionary
	for k: String in FLOAT_ADDITIVE_KEYS:
		out[k] = float(float_adds.get(k, 0.0))

	var int_adds: Dictionary = acc["int_adds"] as Dictionary
	for k: String in INT_ADDITIVE_KEYS:
		out[k] = int(int_adds.get(k, 0))

	out["unlocked_blueprints"] = acc["blueprints"]
	return out


static func _accumulate_skill_bonuses(graph_logic: SkillTreeGraphLogic) -> Dictionary:
	var float_mults: Dictionary = {}
	for k: String in FLOAT_MULTIPLIER_KEYS:
		float_mults[k] = 0.0
	var float_adds: Dictionary = {}
	for k: String in FLOAT_ADDITIVE_KEYS:
		float_adds[k] = 0.0
	var int_adds: Dictionary = {}
	for k: String in INT_ADDITIVE_KEYS:
		int_adds[k] = 0

	var tree_attr_pts: Dictionary = {
		StatDefinitionData.STAT_MAX_HP: 0,
		StatDefinitionData.STAT_MAX_STAMINA: 0,
		StatDefinitionData.STAT_STAMINA_REGEN: 0,
		StatDefinitionData.STAT_MOBILITY: 0,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 0,
		StatDefinitionData.STAT_CARRY_CAPACITY: 0,
	}

	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_mobility_mult: float = 0.0
	var skill_dodge_cd_red: float = 0.0
	var skill_damage_red: float = 0.0
	var skill_carry_rows: int = 0
	var skill_melee_stam_red: float = 0.0

	var skill_spread_red: float = 0.0
	var skill_recoil_red: float = 0.0
	var skill_noise_red: float = 0.0

	var cat_ranged_dmg_bonus: Dictionary = {}
	var cat_reload_bonus: Dictionary = {}
	var cat_fire_rate_bonus: Dictionary = {}
	var cat_mag_bonus: Dictionary = {}
	var cat_range_bonus: Dictionary = {}
	var cat_pellets_bonus: Dictionary = {}
	var cat_headshot_bonus: Dictionary = {}
	var cat_body_bonus: Dictionary = {}
	var cat_spread_cone_bonus: Dictionary = {}
	var cat_pierce_bonus: Dictionary = {}

	var blueprints: Array[StringName] = []

	if graph_logic != null:
		for node: SkillNodeData in graph_logic.get_all_nodes():
			if node == null:
				continue
			var rank: int = int(graph_logic.skill_ranks.get(node.skill_id, 0))
			if rank <= 0:
				continue
			var b: Dictionary = node.bonuses_per_rank
			var r_f: float = float(rank)

			# Puntos efectivos de atributo desde nodos comunes del árbol
			tree_attr_pts[StatDefinitionData.STAT_MAX_HP] += int(b.get("stat_pts_max_hp", 0)) * rank
			tree_attr_pts[StatDefinitionData.STAT_MAX_STAMINA] += int(b.get("stat_pts_max_stamina", 0)) * rank
			tree_attr_pts[StatDefinitionData.STAT_STAMINA_REGEN] += int(b.get("stat_pts_stamina_regen", 0)) * rank
			tree_attr_pts[StatDefinitionData.STAT_MOBILITY] += int(b.get("stat_pts_mobility", 0)) * rank
			tree_attr_pts[StatDefinitionData.STAT_DODGE_COOLDOWN] += int(b.get("stat_pts_dodge_cooldown", 0)) * rank
			tree_attr_pts[StatDefinitionData.STAT_CARRY_CAPACITY] += int(b.get("stat_pts_carry_capacity", 0)) * rank

			skill_max_hp_mult += float(b.get("max_hp_mult", 0.0)) * r_f
			skill_max_stam_mult += float(b.get("max_stamina_mult", 0.0)) * r_f
			skill_regen_mult += float(b.get("stamina_regen_mult", 0.0)) * r_f
			skill_mobility_mult += float(b.get("mobility_mult", 0.0)) * r_f
			skill_dodge_cd_red += float(b.get("dodge_cooldown_reduction", 0.0)) * r_f
			skill_damage_red += float(b.get("damage_reduction_pct", 0.0)) * r_f
			skill_carry_rows += int(b.get("carry_grid_rows", 0)) * rank
			skill_melee_stam_red += float(b.get("melee_stamina_cost_mult", 0.0)) * r_f
			skill_spread_red += float(b.get("spread_reduction_mult", 0.0)) * r_f
			skill_recoil_red += float(b.get("recoil_reduction_mult", 0.0)) * r_f
			skill_noise_red += float(b.get("noise_reduction_mult", 0.0)) * r_f

			var ranged_bucket: int = node.weapon_category if node.weapon_category >= 0 else -1
			cat_ranged_dmg_bonus[ranged_bucket] = float(cat_ranged_dmg_bonus.get(ranged_bucket, 0.0)) + float(b.get("ranged_damage_mult", 0.0)) * r_f
			cat_reload_bonus[ranged_bucket] = float(cat_reload_bonus.get(ranged_bucket, 0.0)) + float(b.get("reload_speed_mult", 0.0)) * r_f
			cat_fire_rate_bonus[ranged_bucket] = float(cat_fire_rate_bonus.get(ranged_bucket, 0.0)) + float(b.get("fire_rate_mult", 0.0)) * r_f
			cat_mag_bonus[ranged_bucket] = float(cat_mag_bonus.get(ranged_bucket, 0.0)) + float(b.get("magazine_size_mult", 0.0)) * r_f
			cat_range_bonus[ranged_bucket] = float(cat_range_bonus.get(ranged_bucket, 0.0)) + float(b.get("max_range_mult", 0.0)) * r_f
			cat_headshot_bonus[ranged_bucket] = float(cat_headshot_bonus.get(ranged_bucket, 0.0)) + float(b.get("headshot_damage_mult", 0.0)) * r_f
			cat_body_bonus[ranged_bucket] = float(cat_body_bonus.get(ranged_bucket, 0.0)) + float(b.get("body_damage_mult", 0.0)) * r_f
			cat_spread_cone_bonus[ranged_bucket] = float(cat_spread_cone_bonus.get(ranged_bucket, 0.0)) + float(b.get("spread_cone_mult", 0.0)) * r_f
			cat_pierce_bonus[ranged_bucket] = int(cat_pierce_bonus.get(ranged_bucket, 0)) + int(b.get("ranged_pierce_count", 0)) * rank
			if ranged_bucket >= 0:
				cat_pellets_bonus[ranged_bucket] = int(cat_pellets_bonus.get(ranged_bucket, 0)) + int(b.get("pellets_bonus", 0)) * rank

			for k: String in FLOAT_MULTIPLIER_KEYS:
				if b.has(k):
					float_mults[k] = float(float_mults[k]) + float(b.get(k, 0.0)) * r_f
			for k: String in FLOAT_ADDITIVE_KEYS:
				if b.has(k):
					float_adds[k] = float(float_adds[k]) + float(b.get(k, 0.0)) * r_f
			for k: String in INT_ADDITIVE_KEYS:
				if b.has(k):
					int_adds[k] = int(int_adds[k]) + int(b.get(k, 0)) * rank

			for bp: StringName in node.unlocked_blueprints:
				if not blueprints.has(bp):
					blueprints.append(bp)

	return {
		"tree_attr_pts": tree_attr_pts,
		"skill_max_hp_mult": skill_max_hp_mult,
		"skill_max_stam_mult": skill_max_stam_mult,
		"skill_regen_mult": skill_regen_mult,
		"skill_mobility_mult": skill_mobility_mult,
		"skill_dodge_cd_red": skill_dodge_cd_red,
		"skill_damage_red": skill_damage_red,
		"skill_carry_rows": skill_carry_rows,
		"skill_melee_stam_red": skill_melee_stam_red,
		"skill_spread_red": skill_spread_red,
		"skill_recoil_red": skill_recoil_red,
		"skill_noise_red": skill_noise_red,
		"cat_ranged_dmg_bonus": cat_ranged_dmg_bonus,
		"cat_reload_bonus": cat_reload_bonus,
		"cat_fire_rate_bonus": cat_fire_rate_bonus,
		"cat_mag_bonus": cat_mag_bonus,
		"cat_range_bonus": cat_range_bonus,
		"cat_pellets_bonus": cat_pellets_bonus,
		"cat_headshot_bonus": cat_headshot_bonus,
		"cat_body_bonus": cat_body_bonus,
		"cat_spread_cone_bonus": cat_spread_cone_bonus,
		"cat_pierce_bonus": cat_pierce_bonus,
		"float_mults": float_mults,
		"float_adds": float_adds,
		"int_adds": int_adds,
		"blueprints": blueprints,
	}


static func _compute_core_attributes(
	config: ProgressionConfigData,
	stat_logic: StatUpgradeLogic,
	acc: Dictionary,
	equipment_bonuses: Dictionary
) -> Dictionary:
	var neutral: int = config.stat_roll_neutral
	var tree_pts: Dictionary = acc["tree_attr_pts"] as Dictionary

	var hp_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MAX_HP) + int(tree_pts.get(StatDefinitionData.STAT_MAX_HP, 0))
	var stam_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MAX_STAMINA) + int(tree_pts.get(StatDefinitionData.STAT_MAX_STAMINA, 0))
	var regen_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_STAMINA_REGEN) + int(tree_pts.get(StatDefinitionData.STAT_STAMINA_REGEN, 0))
	var mob_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MOBILITY) + int(tree_pts.get(StatDefinitionData.STAT_MOBILITY, 0))
	var carry_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_CARRY_CAPACITY) + int(tree_pts.get(StatDefinitionData.STAT_CARRY_CAPACITY, 0))
	var dodge_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_DODGE_COOLDOWN) + int(tree_pts.get(StatDefinitionData.STAT_DODGE_COOLDOWN, 0))

	var eff_attr_points: Dictionary = {
		StatDefinitionData.STAT_MAX_HP: hp_roll,
		StatDefinitionData.STAT_MAX_STAMINA: stam_roll,
		StatDefinitionData.STAT_STAMINA_REGEN: regen_roll,
		StatDefinitionData.STAT_MOBILITY: mob_roll,
		StatDefinitionData.STAT_CARRY_CAPACITY: carry_roll,
		StatDefinitionData.STAT_DODGE_COOLDOWN: dodge_roll,
	}

	var eq_hp_bonus: float = float(equipment_bonuses.get(&"max_hp_bonus", 0.0))
	var eq_stam_bonus: float = float(equipment_bonuses.get(&"max_stamina_bonus", 0.0))
	var eq_regen_bonus: float = float(equipment_bonuses.get(&"stamina_regen_bonus", 0.0))
	var eq_mobility_bonus: float = float(equipment_bonuses.get(&"mobility_mult_bonus", 0.0))
	var eq_dodge_mult_bonus: float = float(equipment_bonuses.get(&"dodge_cooldown_mult_bonus", 0.0))
	var eq_carry_rows: int = clampi(
		int(roundf(float(equipment_bonuses.get(&"carry_grid_rows_bonus", 0.0)))),
		0,
		config.max_carry_equipment_rows
	)
	var eq_dr: float = clampf(float(equipment_bonuses.get(&"damage_reduction_pct", 0.0)), 0.0, config.max_damage_reduction)

	var stat_bonus_hp: float = stat_logic.get_stat_upgrade_bonus(StatDefinitionData.STAT_MAX_HP)
	var stat_bonus_stam: float = stat_logic.get_stat_upgrade_bonus(StatDefinitionData.STAT_MAX_STAMINA)
	var stat_bonus_regen: float = stat_logic.get_stat_upgrade_bonus(StatDefinitionData.STAT_STAMINA_REGEN)
	var stat_bonus_mob: float = stat_logic.get_stat_upgrade_bonus(StatDefinitionData.STAT_MOBILITY)
	var stat_bonus_dodge: float = stat_logic.get_stat_upgrade_bonus(StatDefinitionData.STAT_DODGE_COOLDOWN)

	var hp_base: float = config.base_max_hp + float(hp_roll - neutral) * config.hp_per_roll_point
	var stam_base: float = config.base_max_stamina + float(stam_roll - neutral) * config.stamina_per_roll_point
	var regen_base: float = config.base_stamina_regen + float(regen_roll - neutral) * config.stamina_regen_per_roll_point

	var max_hp: float = (hp_base + eq_hp_bonus) * (1.0 + stat_bonus_hp + float(acc["skill_max_hp_mult"]))
	var max_stamina: float = (stam_base + eq_stam_bonus) * (1.0 + stat_bonus_stam + float(acc["skill_max_stam_mult"]))
	var stamina_regen: float = (regen_base + eq_regen_bonus) * (1.0 + stat_bonus_regen + float(acc["skill_regen_mult"]))

	var mob_base: float = (1.0 + float(mob_roll - neutral) * config.mobility_per_roll_point) * maxf(
		config.min_equipment_mobility_factor,
		1.0 + eq_mobility_bonus
	)
	var mobility_mult: float = clampf(
		mob_base * (1.0 + stat_bonus_mob + float(acc["skill_mobility_mult"])),
		config.min_mobility_mult,
		config.max_mobility_mult
	)

	var carry_pts: int = stat_logic.get_clamped_upgrade_level(StatDefinitionData.STAT_CARRY_CAPACITY)
	var carry_roll_bonus: int = config.get_carry_roll_bonus_rows(carry_roll)
	var carry_pts_bonus: int = config.get_carry_points_bonus_rows(carry_pts)
	var clamped_skill_carry_rows: int = clampi(int(acc["skill_carry_rows"]), 0, config.max_carry_skill_rows)
	var carry_stat_rows_bonus: int = carry_roll_bonus + carry_pts_bonus + clamped_skill_carry_rows
	var carry_grid_rows: int = clampi(
		config.base_grid_rows + carry_stat_rows_bonus + eq_carry_rows,
		config.base_grid_rows,
		config.max_grid_rows
	)

	var dodge_roll_factor: float = maxf(
		config.min_dodge_roll_factor,
		1.0 + float(dodge_roll - neutral) * config.dodge_per_roll_point
	)
	var dodge_base: float = (config.base_dodge_cooldown / dodge_roll_factor) * maxf(
		config.min_equipment_dodge_factor,
		1.0 + eq_dodge_mult_bonus
	)
	var dodge_cooldown: float = clampf(
		dodge_base * maxf(config.min_dodge_stat_skill_factor, 1.0 - stat_bonus_dodge - float(acc["skill_dodge_cd_red"])),
		config.min_dodge_cooldown,
		config.max_dodge_cooldown
	)

	var dr_lvl: int = stat_logic.get_clamped_upgrade_level(StatDefinitionData.STAT_DAMAGE_REDUCTION)
	var stat_dr: float = 1.0 - pow(1.0 - config.get_stat_point_bonus(StatDefinitionData.STAT_DAMAGE_REDUCTION), float(dr_lvl))
	var base_dr: float = 1.0 - (1.0 - eq_dr) * (1.0 - stat_dr)
	var skill_dr: float = clampf(float(acc["skill_damage_red"]), 0.0, config.max_damage_reduction)
	var total_dr: float = clampf(1.0 - (1.0 - base_dr) * (1.0 - skill_dr), 0.0, config.max_damage_reduction)

	return {
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"damage_reduction": total_dr,
		"mobility_mult": mobility_mult,
		"carry_stat_rows_bonus": carry_stat_rows_bonus,
		"carry_grid_rows": carry_grid_rows,
		"dodge_cooldown": dodge_cooldown,
		"tree_attribute_points": tree_pts,
		"effective_attribute_points": eff_attr_points,
	}
