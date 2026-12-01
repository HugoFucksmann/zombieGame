class_name CharacterProgressionLogic
extends RefCounted

## Progresión pura de un superviviente:
## - Tirada inicial Baldur's Gate en los 6 stats básicos.
## - Árbol de habilidades estilo Path of Exile / Diablo 2 (ramas densas, puntos fijos no reasignables).
## - Puntos de stats compartidos entre todas las clases (+5% por punto).
## - Tope de nivel para que siempre existan más nodos/ramas que puntos disponibles.
## - Solo gana XP cuando el usuario lo está controlando.

const STAT_POINT_PCT: float = 0.05
const MAX_LEVEL: int = 15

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
	## Combina tirada Baldur's Gate + mejoras % de stats + bonos del árbol de clase.
	var hp_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_HP, 12))
	var stam_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_STAMINA, 12))
	var regen_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_STAMINA_REGEN, 12))
	var spd_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MOVE_SPEED, 12))
	var melee_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MELEE_POWER, 12))
	var handling_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_WEAPON_HANDLING, 12))

	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_speed_mult: float = 0.0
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
	var skill_craft_ammo: float = 0.0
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
		skill_speed_mult += float(b.get("move_speed_mult", 0.0)) * float(rank)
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
		skill_craft_ammo += float(b.get("craft_ammo_bonus", 0.0)) * float(rank)
		for bp: StringName in node.unlocked_blueprints:
			if not blueprints.has(bp):
				blueprints.append(bp)

	var max_hp: float = (85.0 + float(hp_roll) * 2.5) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_HP) * (1.0 + skill_max_hp_mult)
	var max_stamina: float = (80.0 + float(stam_roll) * 2.5) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MAX_STAMINA) * (1.0 + skill_max_stam_mult)
	var stamina_regen: float = (18.0 + float(regen_roll) * 0.6) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_STAMINA_REGEN) * (1.0 + skill_regen_mult)

	var move_speed_mult: float = (1.0 + float(spd_roll - 10) * 0.02) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MOVE_SPEED) * (1.0 + skill_speed_mult)
	var melee_damage_mult: float = (1.0 + float(melee_roll - 10) * 0.03) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_MELEE_POWER) * (1.0 + skill_melee_mult)

	var handling_factor: float = (1.0 + float(handling_roll - 10) * 0.025) * get_stat_upgrade_multiplier(StatDefinitionData.STAT_WEAPON_HANDLING)
	var reload_speed_mult: float = handling_factor * (1.0 + skill_reload_mult)
	var spread_mult: float = clampf((1.0 / maxf(0.5, handling_factor)) * (1.0 - skill_spread_red), 0.20, 1.4)
	var recoil_mult: float = clampf(1.0 - skill_recoil_red, 0.25, 1.0)
	var noise_mult: float = clampf(1.0 - skill_noise_red, 0.30, 1.0)

	var is_medic: bool = (class_data.class_id == &"medic")
	var is_mechanic: bool = (class_data.class_id == &"mechanic")

	var healing_efficiency_mult: float = (1.25 if is_medic else 1.0) + skill_heal_eff
	var base_heal_power: float = (28.0 if is_medic else 0.0) + skill_base_heal
	var build_speed_mult: float = (1.25 if is_mechanic else 1.0) + skill_build_speed
	var repair_efficiency_mult: float = (1.20 if is_mechanic else 1.0) + skill_repair_eff
	var craft_ammo_bonus: float = (0.20 if is_mechanic else 0.0) + skill_craft_ammo

	return {
		"class_id": class_data.class_id,
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"move_speed_mult": move_speed_mult,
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
		"healing_efficiency_mult": healing_efficiency_mult,
		"base_heal_power": base_heal_power,
		"field_medic_aura_radius": skill_aura_radius,
		"build_speed_mult": build_speed_mult,
		"repair_efficiency_mult": repair_efficiency_mult,
		"craft_ammo_bonus": craft_ammo_bonus,
		"unlocked_blueprints": blueprints,
		"preferred_weapon_id": class_data.preferred_weapon_id,
		"allowed_ranged_ids": class_data.allowed_ranged_ids.duplicate(),
		"starting_melee_id": class_data.starting_melee_id,
	}
