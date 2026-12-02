class_name CharacterProgressionLogic
extends RefCounted

## Progresión pura de un superviviente:
## - Tirada inicial 4d6 en 7 stats base (Reducción de daño % arranca en 0).
## - Árbol de habilidades estilo Path of Exile / Diablo 2 (puntos fijos no reasignables).
## - Puntos de stats compartidos entre todas las clases (+5% por punto; DR +4% multiplicativo).
## - Combina tirada + puntos + árbol + bonos de equipamiento por zona corporal.

const STAT_POINT_PCT: float = 0.05
const DR_POINT_MULT: float = 0.04
const MAX_DAMAGE_REDUCTION: float = 0.70
const BASE_DODGE_COOLDOWN: float = 2.40
const BASE_GRID_ROWS: int = 4
const MAX_GRID_ROWS: int = 8
const MAX_LEVEL: int = 15

var char_id: StringName
var class_data: CharacterClassData
var rolled_base_stats: Dictionary = {} # StringName -> int (3..18 para los 7 tirados)
var equipment_bonuses: Dictionary = {} # StringName -> float (de CharacterInventoryLogic.get_equipment_modifiers)

var level: int = 1
var xp: int = 0
var xp_to_next: int = 100

var available_skill_points: int = 1
var available_stat_points: int = 2

var skill_ranks: Dictionary = {} # skill_id -> int (irreversible)
var stat_upgrade_levels: Dictionary = {} # stat_id -> int


func _init(p_char_id: StringName, p_class_data: CharacterClassData, p_rolled_stats: Dictionary = {}) -> void:
	char_id = p_char_id
	class_data = p_class_data if p_class_data != null else CharacterClassData.new()
	rolled_base_stats = p_rolled_stats.duplicate() if not p_rolled_stats.is_empty() else StatRollerLogic.roll_all_stats()


func set_equipment_bonuses(bonuses: Dictionary) -> void:
	equipment_bonuses = bonuses.duplicate()


func add_xp(amount: int) -> bool:
	## Suma experiencia y devuelve true si subió de nivel (respetando MAX_LEVEL).
	if amount <= 0 or level >= MAX_LEVEL:
		return false
	xp += amount
	var leveled_up: bool = false
	while xp >= xp_to_next and level < MAX_LEVEL:
		xp -= xp_to_next
		level += 1
		xp_to_next = int(roundf(float(xp_to_next) * 1.28))
		available_skill_points += 1
		available_stat_points += 2
		leveled_up = true
	if level >= MAX_LEVEL:
		xp = mini(xp, xp_to_next)
	return leveled_up


func find_skill_node(skill_id: StringName) -> SkillNodeData:
	for node: SkillNodeData in class_data.skill_nodes:
		if node != null and node.skill_id == skill_id:
			return node
	return null


func can_invest_skill(skill_id: StringName) -> bool:
	if available_skill_points <= 0:
		return false
	var node: SkillNodeData = find_skill_node(skill_id)
	if node == null:
		return false
	var current_rank: int = int(skill_ranks.get(skill_id, 0))
	if current_rank >= node.max_rank:
		return false
	if node.prerequisite_ids.is_empty():
		return true
	# Grafo estilo PoE: alcanza con tener al menos 1 nodo conectado desbloqueado
	for req_id: StringName in node.prerequisite_ids:
		if int(skill_ranks.get(req_id, 0)) > 0:
			return true
	return false


func invest_skill(skill_id: StringName) -> bool:
	## Asignación permanente: no se puede quitar ni reasignar.
	if not can_invest_skill(skill_id):
		return false
	available_skill_points -= 1
	skill_ranks[skill_id] = int(skill_ranks.get(skill_id, 0)) + 1
	return true


func can_invest_stat(stat_id: StringName) -> bool:
	return available_stat_points > 0 and StatDefinitionData.STAT_ORDER.has(stat_id)


func invest_stat(stat_id: StringName) -> bool:
	if not can_invest_stat(stat_id):
		return false
	available_stat_points -= 1
	stat_upgrade_levels[stat_id] = int(stat_upgrade_levels.get(stat_id, 0)) + 1
	return true


func get_stat_upgrade_multiplier(stat_id: StringName) -> float:
	var lvl: int = int(stat_upgrade_levels.get(stat_id, 0))
	return 1.0 + float(lvl) * STAT_POINT_PCT


func compute_effective_stats() -> Dictionary:
	## Combina tirada 4d6 + mejoras de stats + árbol de clase + equipo equipado por zona.
	var hp_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_HP, 12))
	var stam_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_STAMINA, 12))
	var regen_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_STAMINA_REGEN, 12))
	var walk_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_WALK_SPEED, 12))
	var sprint_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_SPRINT_SPEED, 12))
	var carry_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_CARRY_CAPACITY, 12))
	var dodge_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_DODGE_COOLDOWN, 12))

	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_walk_mult: float = 0.0
	var skill_sprint_mult: float = 0.0
	var skill_legacy_move_mult: float = 0.0
	var skill_dodge_cd_red: float = 0.0
	var skill_damage_red: float = 0.0
	var skill_carry_rows: int = 0
	var skill_melee_mult: float = 0.0
	var skill_melee_speed_mult: float = 0.0
	var skill_melee_stam_red: float = 0.0
	var skill_ranged_mult: float = 0.0
	var skill_pistol_mult: float = 0.0
	var skill_reload_mult: float = 0.0
	var skill_spread_red: float = 0.0
	var skill_recoil_red: float = 0.0
	var skill_noise_red: float = 0.0
	var skill_extra_ammo: float = 0.0
	var dismember_bonus: float = 0.0
	var knockdown_bonus: float = 0.0
	var instant_kill_bonus: float = 0.0
	var skill_heal_eff: float = 0.0
	var skill_base_heal: float = 0.0
	var skill_aura_radius: float = 0.0
	var skill_build_speed: float = 0.0
	var skill_repair_eff: float = 0.0
	var blueprints: Array[StringName] = []

	for node: SkillNodeData in class_data.skill_nodes:
		if node == null:
			continue
		var rank: int = int(skill_ranks.get(node.skill_id, 0))
		if rank <= 0:
			continue
		var b: Dictionary = node.bonuses_per_rank
		skill_max_hp_mult += float(b.get("max_hp_mult", 0.0)) * float(rank)
		skill_max_stam_mult += float(b.get("max_stamina_mult", 0.0)) * float(rank)
		skill_regen_mult += float(b.get("stamina_regen_mult", 0.0)) * float(rank)
		skill_walk_mult += float(b.get("walk_speed_mult", 0.0)) * float(rank)
		skill_sprint_mult += float(b.get("sprint_speed_mult", 0.0)) * float(rank)
		skill_legacy_move_mult += float(b.get("move_speed_mult", 0.0)) * float(rank)
		skill_dodge_cd_red += float(b.get("dodge_cooldown_reduction", 0.0)) * float(rank)
		skill_damage_red += float(b.get("damage_reduction_pct", 0.0)) * float(rank)
		skill_carry_rows += int(b.get("carry_grid_rows", 0)) * rank
		skill_melee_mult += float(b.get("melee_damage_mult", 0.0)) * float(rank)
		skill_melee_speed_mult += float(b.get("melee_speed_mult", 0.0)) * float(rank)
		skill_melee_stam_red += float(b.get("melee_stamina_cost_mult", 0.0)) * float(rank)
		skill_ranged_mult += float(b.get("ranged_damage_mult", 0.0)) * float(rank)
		skill_pistol_mult += float(b.get("pistol_damage_mult", 0.0)) * float(rank)
		skill_reload_mult += float(b.get("reload_speed_mult", 0.0)) * float(rank)
		skill_spread_red += float(b.get("spread_reduction_mult", 0.0)) * float(rank)
		skill_recoil_red += float(b.get("recoil_reduction_mult", 0.0)) * float(rank)
		skill_noise_red += float(b.get("noise_reduction_mult", 0.0)) * float(rank)
		skill_extra_ammo += float(b.get("extra_ammo_mult", 0.0)) * float(rank)
		dismember_bonus += float(b.get("dismember_bonus", 0.0)) * float(rank)
		knockdown_bonus += float(b.get("knockdown_bonus", 0.0)) * float(rank)
		instant_kill_bonus += float(b.get("instant_kill_bonus", 0.0)) * float(rank)
		skill_heal_eff += float(b.get("healing_efficiency_mult", 0.0)) * float(rank)
		skill_base_heal += float(b.get("base_heal_power", 0.0)) * float(rank)
		skill_aura_radius += float(b.get("field_medic_aura_radius", 0.0)) * float(rank)
		skill_build_speed += float(b.get("build_speed_mult", 0.0)) * float(rank)
		skill_repair_eff += float(b.get("repair_efficiency_mult", 0.0)) * float(rank)
		for bp: StringName in node.unlocked_blueprints:
			if not blueprints.has(bp):
				blueprints.append(bp)

	var eq_hp_bonus: float = float(equipment_bonuses.get(&"max_hp_bonus", 0.0))
	var eq_stam_bonus: float = float(equipment_bonuses.get(&"max_stamina_bonus", 0.0))
	var eq_regen_bonus: float = float(equipment_bonuses.get(&"stamina_regen_bonus", 0.0))
	var eq_walk_bonus: float = float(equipment_bonuses.get(&"walk_speed_mult_bonus", 0.0))
	var eq_sprint_bonus: float = float(equipment_bonuses.get(&"sprint_speed_mult_bonus", 0.0))
	var eq_dodge_mult_bonus: float = float(equipment_bonuses.get(&"dodge_cooldown_mult_bonus", 0.0))
	var eq_carry_rows: int = int(roundf(float(equipment_bonuses.get(&"carry_grid_rows_bonus", 0.0))))
	var eq_noise_bonus: float = float(equipment_bonuses.get(&"noise_mult_bonus", 0.0))
	var eq_dr: float = clampf(float(equipment_bonuses.get(&"damage_reduction_pct", 0.0)), 0.0, MAX_DAMAGE_REDUCTION)

	var max_hp: float = (85.0 + float(hp_roll) * 2.5 + eq_hp_bonus) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_HP) * (1.0 + skill_max_hp_mult)
	var max_stamina: float = (80.0 + float(stam_roll) * 2.5 + eq_stam_bonus) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_STAMINA) * (1.0 + skill_max_stam_mult)
	var stamina_regen: float = (18.0 + float(regen_roll) * 0.6 + eq_regen_bonus) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_STAMINA_REGEN) * (1.0 + skill_regen_mult)

	var walk_speed_mult: float = clampf(
		(1.0 + float(walk_roll - 10) * 0.02) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_WALK_SPEED) * maxf(0.55, 1.0 + skill_walk_mult + skill_legacy_move_mult + eq_walk_bonus),
		0.55,
		1.85
	)
	var sprint_speed_mult: float = clampf(
		(1.0 + float(sprint_roll - 10) * 0.02) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_SPRINT_SPEED) * maxf(0.55, 1.0 + skill_sprint_mult + skill_legacy_move_mult + eq_sprint_bonus),
		0.55,
		1.95
	)

	var carry_score: float = float(carry_roll) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_CARRY_CAPACITY)
	var carry_stat_rows_bonus: int = clampi(int(floor((carry_score - 8.0) / 5.0)), 0, 3) + skill_carry_rows
	var carry_grid_rows: int = clampi(
		BASE_GRID_ROWS + carry_stat_rows_bonus + eq_carry_rows,
		BASE_GRID_ROWS,
		MAX_GRID_ROWS
	)

	var dodge_factor: float = (1.0 + float(dodge_roll - 10) * 0.025) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_DODGE_COOLDOWN)
	var dodge_cooldown: float = clampf(
		(BASE_DODGE_COOLDOWN / maxf(0.5, dodge_factor)) * maxf(0.55, 1.0 + eq_dodge_mult_bonus) * maxf(0.45, 1.0 - skill_dodge_cd_red),
		0.65,
		4.0
	)

	# Reducción de daño % multiplicativa entre equipo, puntos de stat y habilidades (arranca en 0%)
	var dr_lvl: int = int(stat_upgrade_levels.get(StatDefinitionData.STAT_DAMAGE_REDUCTION, 0))
	var stat_dr: float = 1.0 - pow(1.0 - DR_POINT_MULT, float(dr_lvl))
	var clamped_skill_dr: float = clampf(skill_damage_red, 0.0, 0.40)
	var total_dr: float = clampf(1.0 - (1.0 - eq_dr) * (1.0 - stat_dr) * (1.0 - clamped_skill_dr), 0.0, MAX_DAMAGE_REDUCTION)

	var melee_damage_mult: float = 1.0 + skill_melee_mult
	var reload_speed_mult: float = 1.0 + skill_reload_mult
	var spread_mult: float = clampf(1.0 - skill_spread_red, 0.25, 1.4)
	var recoil_mult: float = clampf(1.0 - skill_recoil_red, 0.25, 1.0)
	var noise_mult: float = clampf((1.0 - skill_noise_red) * maxf(0.40, 1.0 + eq_noise_bonus), 0.25, 1.2)

	return {
		"class_id": class_data.class_id,
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"damage_reduction": total_dr,
		"walk_speed_mult": walk_speed_mult,
		"sprint_speed_mult": sprint_speed_mult,
		"move_speed_mult": walk_speed_mult,
		"carry_stat_rows_bonus": carry_stat_rows_bonus,
		"carry_grid_rows": carry_grid_rows,
		"dodge_cooldown": dodge_cooldown,
		"melee_damage_mult": melee_damage_mult,
		"melee_speed_mult": 1.0 + skill_melee_speed_mult,
		"melee_stamina_cost_mult": clampf(1.0 - skill_melee_stam_red, 0.35, 1.0),
		"ranged_damage_mult": 1.0 + skill_ranged_mult,
		"pistol_damage_mult": 1.0 + skill_pistol_mult,
		"reload_speed_mult": reload_speed_mult,
		"spread_mult": spread_mult,
		"recoil_mult": recoil_mult,
		"noise_mult": noise_mult,
		"extra_ammo_mult": 1.0 + skill_extra_ammo,
		"dismember_bonus": dismember_bonus,
		"knockdown_bonus": knockdown_bonus,
		"instant_kill_bonus": instant_kill_bonus,
		"healing_efficiency_mult": 1.0 + skill_heal_eff,
		"base_heal_power": skill_base_heal,
		"field_medic_aura_radius": skill_aura_radius,
		"build_speed_mult": 1.0 + skill_build_speed,
		"repair_efficiency_mult": 1.0 + skill_repair_eff,
		"unlocked_blueprints": blueprints,
		"preferred_weapon_id": class_data.preferred_weapon_id,
		"allowed_primary_categories": class_data.allowed_primary_categories.duplicate(),
		"allowed_secondary_categories": class_data.allowed_secondary_categories.duplicate(),
		"starting_melee_id": class_data.starting_melee_id,
	}


func to_dict() -> Dictionary:
	var rolled_out: Dictionary = {}
	for k: Variant in rolled_base_stats.keys():
		rolled_out[str(k)] = int(rolled_base_stats[k])

	var skills_out: Dictionary = {}
	for k: Variant in skill_ranks.keys():
		var rank: int = int(skill_ranks[k])
		if rank > 0:
			skills_out[str(k)] = rank

	var upgrades_out: Dictionary = {}
	for k: Variant in stat_upgrade_levels.keys():
		var lvl: int = int(stat_upgrade_levels[k])
		if lvl > 0:
			upgrades_out[str(k)] = lvl

	return {
		"char_id": String(char_id),
		"class_id": String(class_data.class_id) if class_data != null else "soldier",
		"level": level,
		"xp": xp,
		"xp_to_next": xp_to_next,
		"available_skill_points": available_skill_points,
		"available_stat_points": available_stat_points,
		"rolled_base_stats": rolled_out,
		"skill_ranks": skills_out,
		"stat_upgrade_levels": upgrades_out,
	}


static func from_dict(data: Dictionary, p_class_data: CharacterClassData) -> CharacterProgressionLogic:
	var cid := StringName(str(data.get("char_id", "")))
	var rolled_in: Dictionary = {}
	var raw_rolled: Variant = data.get("rolled_base_stats", {})
	if raw_rolled is Dictionary:
		for k: Variant in (raw_rolled as Dictionary).keys():
			var s_id := StringName(str(k))
			if s_id != &"":
				rolled_in[s_id] = clampi(int((raw_rolled as Dictionary)[k]), 3, 18)

	var prog := CharacterProgressionLogic.new(cid, p_class_data, rolled_in)
	prog.level = clampi(int(data.get("level", 1)), 1, MAX_LEVEL)
	prog.xp = maxi(0, int(data.get("xp", 0)))
	prog.xp_to_next = maxi(1, int(data.get("xp_to_next", 100)))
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
			var lvl: int = maxi(0, int((raw_upgrades as Dictionary)[k]))
			if lvl > 0:
				prog.stat_upgrade_levels[stat_id] = lvl

	return prog

