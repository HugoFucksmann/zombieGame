class_name CharacterProgressionLogic
extends RefCounted

## Progresión pura de un superviviente:
## - Tirada inicial Baldur's Gate en los 6 stats básicos.
## - Árbol de habilidades propio de la clase estilo Diablo 2 (puntos fijos no reasignables).
## - Puntos de stats compartidos entre todas las clases (+5% por punto).
## - Solo gana XP cuando el usuario lo está controlando.

const STAT_POINT_PCT: float = 0.05

var char_id: StringName
var class_data: CharacterClassData
var rolled_base_stats: Dictionary = {} # StringName -> int (3..18)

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


func add_xp(amount: int) -> bool:
	## Suma experiencia y devuelve true si subió de nivel.
	if amount <= 0:
		return false
	xp += amount
	var leveled_up: bool = false
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = int(roundf(float(xp_to_next) * 1.35))
		available_skill_points += 1
		available_stat_points += 2
		leveled_up = true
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
	for req_id: StringName in node.prerequisite_ids:
		if int(skill_ranks.get(req_id, 0)) <= 0:
			return false
	return true


func invest_skill(skill_id: StringName) -> bool:
	## Asignación permanente al estilo Diablo 2: no se puede quitar ni reasignar.
	if not can_invest_skill(skill_id):
		return false
	available_skill_points -= 1
	skill_ranks[skill_id] = int(skill_ranks.get(skill_id, 0)) + 1
	return true


func can_invest_stat(stat_id: StringName) -> bool:
	return available_stat_points > 0 and StatRollerLogic.STAT_ORDER.has(stat_id)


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
	## Combina tirada Baldur's Gate + mejoras % de stats + bonos del árbol de clase.
	var hp_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_HP, 12))
	var stam_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_STAMINA, 12))
	var regen_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_STAMINA_REGEN, 12))
	var spd_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MOVE_SPEED, 12))
	var melee_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MELEE_POWER, 12))
	var handling_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_WEAPON_HANDLING, 12))

	# Bonos acumulados del árbol de habilidades de la clase
	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_speed_mult: float = 0.0
	var skill_melee_mult: float = 0.0
	var skill_ranged_mult: float = 0.0
	var skill_reload_mult: float = 0.0
	var skill_spread_red: float = 0.0
	var dismember_bonus: float = 0.0
	var knockdown_bonus: float = 0.0
	var instant_kill_bonus: float = 0.0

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
		skill_speed_mult += float(b.get("move_speed_mult", 0.0)) * float(rank)
		skill_melee_mult += float(b.get("melee_damage_mult", 0.0)) * float(rank)
		skill_ranged_mult += float(b.get("ranged_damage_mult", 0.0)) * float(rank)
		skill_reload_mult += float(b.get("reload_speed_mult", 0.0)) * float(rank)
		skill_spread_red += float(b.get("spread_reduction_mult", 0.0)) * float(rank)
		dismember_bonus += float(b.get("dismember_bonus", 0.0)) * float(rank)
		knockdown_bonus += float(b.get("knockdown_bonus", 0.0)) * float(rank)
		instant_kill_bonus += float(b.get("instant_kill_bonus", 0.0)) * float(rank)

	# Escala base desde tirada Baldur's Gate (10 = 1.0x; +/- 2.5% por punto sobre/bajo 10)
	var max_hp: float = (85.0 + float(hp_roll) * 2.5) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_HP) * (1.0 + skill_max_hp_mult)
	var max_stamina: float = (80.0 + float(stam_roll) * 2.5) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_STAMINA) * (1.0 + skill_max_stam_mult)
	var stamina_regen: float = (18.0 + float(regen_roll) * 0.6) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_STAMINA_REGEN) * (1.0 + skill_regen_mult)

	var move_speed_mult: float = (1.0 + float(spd_roll - 10) * 0.02) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MOVE_SPEED) * (1.0 + skill_speed_mult)
	var melee_damage_mult: float = (1.0 + float(melee_roll - 10) * 0.03) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MELEE_POWER) * (1.0 + skill_melee_mult)

	var handling_factor: float = (1.0 + float(handling_roll - 10) * 0.025) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_WEAPON_HANDLING)
	var reload_speed_mult: float = handling_factor * (1.0 + skill_reload_mult)
	var spread_mult: float = clampf((1.0 / maxf(0.5, handling_factor)) * (1.0 - skill_spread_red), 0.25, 1.4)

	return {
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"move_speed_mult": move_speed_mult,
		"melee_damage_mult": melee_damage_mult,
		"ranged_damage_mult": 1.0 + skill_ranged_mult,
		"reload_speed_mult": reload_speed_mult,
		"spread_mult": spread_mult,
		"dismember_bonus": dismember_bonus,
		"knockdown_bonus": knockdown_bonus,
		"instant_kill_bonus": instant_kill_bonus,
		"preferred_weapon_id": class_data.preferred_weapon_id,
		"starting_melee_id": class_data.starting_melee_id,
	}
