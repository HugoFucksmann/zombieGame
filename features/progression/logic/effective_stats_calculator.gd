class_name EffectiveStatsCalculator
extends RefCounted

## Cálculo puro y determinista de estadísticas efectivas combinando:
## - Tirada inicial 4d6 (`StatUpgradeLogic`)
## - Puntos de mejora en atributos (`StatUpgradeLogic` + `ProgressionConfigData`)
## - Nodos adquiridos del árbol compartido (`SkillTreeGraphLogic`)
## - Bonos de equipamiento recibidos por evento

const FLOAT_MULTIPLIER_KEYS: Array[String] = [
	"melee_damage_mult",
	"melee_speed_mult",
	"melee_arc_mult",
	"headshot_damage_mult",
	"extra_ammo_mult",
	"healing_efficiency_mult",
	"heal_speed_mult",
	"build_speed_mult",
	"repair_efficiency_mult",
	"improved_constructions_mult",
]

const FLOAT_ADDITIVE_KEYS: Array[String] = [
	"stamina_on_own_kill",
	"dismember_bonus",
	"knockdown_bonus",
	"instant_kill_bonus",
	"base_heal_power",
	"field_medic_aura_radius",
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
	"ranged_pierce_count",
	"post_reload_empower_shots",
	"post_dodge_empower_shots",
]


static func compute(
	class_data: CharacterClassData,
	config: ProgressionConfigData,
	stat_logic: StatUpgradeLogic,
	graph_logic: SkillTreeGraphLogic,
	equipment_bonuses: Dictionary
) -> Dictionary:
	var acc: Dictionary = _accumulate_skill_bonuses(graph_logic)
	var out: Dictionary = _compute_core_attributes(config, stat_logic, acc, equipment_bonuses)

	var skill_ranged_mult: float = float(acc["skill_ranged_mult"])
	var skill_reload_mult: float = float(acc["skill_reload_mult"])
	var cat_ranged_dmg_bonus: Dictionary = acc["cat_ranged_dmg_bonus"] as Dictionary
	var cat_reload_bonus: Dictionary = acc["cat_reload_bonus"] as Dictionary

	var ranged_category_damage_mult: Dictionary = {}
	var ranged_category_reload_mult: Dictionary = {}
	for cat_var: Variant in RangedWeaponData.WeaponCategory.values():
		var cat: int = int(cat_var)
		ranged_category_damage_mult[cat] = 1.0 + skill_ranged_mult + float(cat_ranged_dmg_bonus.get(cat, 0.0))
		ranged_category_reload_mult[cat] = 1.0 + skill_reload_mult + float(cat_reload_bonus.get(cat, 0.0))

	var pistol_cat: int = int(RangedWeaponData.WeaponCategory.PISTOL)
	var eq_noise_bonus: float = float(equipment_bonuses.get(&"noise_mult_bonus", 0.0))

	out["class_id"] = class_data.class_id if class_data != null else config.default_class_id
	out["melee_stamina_cost_mult"] = clampf(
		1.0 - float(acc["skill_melee_stam_red"]),
		config.min_melee_stamina_cost_mult,
		config.max_melee_stamina_cost_mult
	)
	out["ranged_damage_mult"] = 1.0 + skill_ranged_mult
	out["pistol_damage_mult"] = float(ranged_category_damage_mult[pistol_cat])
	out["ranged_category_damage_mult"] = ranged_category_damage_mult
	out["reload_speed_mult"] = 1.0 + skill_reload_mult
	out["ranged_category_reload_mult"] = ranged_category_reload_mult
	out["spread_mult"] = clampf(1.0 - float(acc["skill_spread_red"]), config.min_spread_mult, config.max_spread_mult)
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
	out["preferred_weapon_id"] = class_data.preferred_weapon_id if class_data != null else &""
	out["allowed_primary_categories"] = class_data.allowed_primary_categories.duplicate() if class_data != null else ([] as Array[int])
	out["allowed_secondary_categories"] = class_data.allowed_secondary_categories.duplicate() if class_data != null else ([] as Array[int])
	out["starting_melee_id"] = class_data.starting_melee_id if class_data != null else &""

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

	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_mobility_mult: float = 0.0
	var skill_dodge_cd_red: float = 0.0
	var skill_damage_red: float = 0.0
	var skill_carry_rows: int = 0
	var skill_melee_stam_red: float = 0.0
	var skill_ranged_mult: float = 0.0
	var skill_reload_mult: float = 0.0
	var skill_spread_red: float = 0.0
	var skill_recoil_red: float = 0.0
	var skill_noise_red: float = 0.0
	var cat_ranged_dmg_bonus: Dictionary = {}
	var cat_reload_bonus: Dictionary = {}
	var blueprints: Array[StringName] = []

	if graph_logic != null:
		var pistol_cat: int = int(RangedWeaponData.WeaponCategory.PISTOL)
		for node: SkillNodeData in graph_logic.get_all_nodes():
			if node == null:
				continue
			var rank: int = int(graph_logic.skill_ranks.get(node.skill_id, 0))
			if rank <= 0:
				continue
			var b: Dictionary = node.bonuses_per_rank
			var r_f: float = float(rank)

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

			if node.weapon_category >= 0:
				var cat: int = node.weapon_category
				cat_ranged_dmg_bonus[cat] = float(cat_ranged_dmg_bonus.get(cat, 0.0)) + float(b.get("ranged_damage_mult", 0.0)) * r_f
				cat_reload_bonus[cat] = float(cat_reload_bonus.get(cat, 0.0)) + float(b.get("reload_speed_mult", 0.0)) * r_f
			else:
				skill_ranged_mult += float(b.get("ranged_damage_mult", 0.0)) * r_f
				skill_reload_mult += float(b.get("reload_speed_mult", 0.0)) * r_f

			# Nota: zone_dist_3 usa clave heredada "pistol_damage_mult" con weapon_category = -1.
			var direct_pistol: float = float(b.get("pistol_damage_mult", 0.0)) * r_f
			if direct_pistol != 0.0:
				cat_ranged_dmg_bonus[pistol_cat] = float(cat_ranged_dmg_bonus.get(pistol_cat, 0.0)) + direct_pistol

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
		"skill_max_hp_mult": skill_max_hp_mult,
		"skill_max_stam_mult": skill_max_stam_mult,
		"skill_regen_mult": skill_regen_mult,
		"skill_mobility_mult": skill_mobility_mult,
		"skill_dodge_cd_red": skill_dodge_cd_red,
		"skill_damage_red": skill_damage_red,
		"skill_carry_rows": skill_carry_rows,
		"skill_melee_stam_red": skill_melee_stam_red,
		"skill_ranged_mult": skill_ranged_mult,
		"skill_reload_mult": skill_reload_mult,
		"skill_spread_red": skill_spread_red,
		"skill_recoil_red": skill_recoil_red,
		"skill_noise_red": skill_noise_red,
		"cat_ranged_dmg_bonus": cat_ranged_dmg_bonus,
		"cat_reload_bonus": cat_reload_bonus,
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
	var hp_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MAX_HP)
	var stam_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MAX_STAMINA)
	var regen_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_STAMINA_REGEN)
	var mob_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_MOBILITY)
	var carry_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_CARRY_CAPACITY)
	var dodge_roll: int = stat_logic.get_rolled_stat(StatDefinitionData.STAT_DODGE_COOLDOWN)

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
	var carry_roll_bonus: int = 1 if carry_roll >= config.carry_roll_bonus_threshold else 0
	var carry_pts_bonus: int = carry_pts / maxi(1, config.carry_points_per_row)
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
	var total_dr: float = clampf(base_dr + float(acc["skill_damage_red"]), 0.0, config.max_damage_reduction)

	return {
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"damage_reduction": total_dr,
		"mobility_mult": mobility_mult,
		"carry_stat_rows_bonus": carry_stat_rows_bonus,
		"carry_grid_rows": carry_grid_rows,
		"dodge_cooldown": dodge_cooldown,
	}
