class_name CharacterProgressionLogic
extends RefCounted

## Progresión pura de un superviviente:
## - Tirada inicial 4d6 en 6 stats base (Reducción de daño % arranca en 0).
## - Grafo compartido de 174 nodos estilo PoE por clusters (6 inicios gratuitos por clase + 168 comprables).
## - Lee reglas, topes, curva de XP y árbol compartido desde `res://data/`.
## - Combina tirada + puntos + árbol + bonos de equipamiento por zona corporal.

var char_id: StringName
var class_data: CharacterClassData
var config: ProgressionConfigData
var skill_tree: SkillTreeData
var rolled_base_stats: Dictionary = {} # StringName -> int (3..18 para los 6 tirados)
var equipment_bonuses: Dictionary = {} # StringName -> float (de CharacterInventoryLogic.get_equipment_modifiers)

var level: int = 1
var xp: int = 0
var xp_to_next: int = 100

var available_skill_points: int = 1
var available_stat_points: int = 2

var skill_ranks: Dictionary = {} # skill_id -> int (irreversible)
var stat_upgrade_levels: Dictionary = {} # stat_id -> int


func _init(
	p_char_id: StringName,
	p_class_data: CharacterClassData,
	p_rolled_stats: Dictionary = {},
	p_config: ProgressionConfigData = null,
	p_skill_tree: SkillTreeData = null
) -> void:
	char_id = p_char_id
	class_data = p_class_data if p_class_data != null else CharacterClassData.new()
	config = p_config if p_config != null else GameDataCatalog.load_progression_config()
	skill_tree = p_skill_tree if p_skill_tree != null else GameDataCatalog.load_skill_tree()
	rolled_base_stats = p_rolled_stats.duplicate() if not p_rolled_stats.is_empty() else StatRollerLogic.roll_all_stats()
	xp_to_next = config.get_xp_for_level(level)
	available_skill_points = config.skill_points_per_level
	available_stat_points = config.stat_points_per_level
	_grant_starting_skill()


func _grant_starting_skill() -> void:
	if skill_tree == null or class_data == null:
		return
	var start_id: StringName = skill_tree.get_starting_node_id(class_data.class_id)
	if start_id != &"" and int(skill_ranks.get(start_id, 0)) <= 0:
		skill_ranks[start_id] = 1


func get_max_level() -> int:
	return config.max_level


func get_stat_max_points(stat_id: StringName) -> int:
	return config.get_stat_max_points(stat_id)


func set_equipment_bonuses(bonuses: Dictionary) -> void:
	equipment_bonuses = bonuses.duplicate()


func add_xp(amount: int) -> bool:
	## Suma experiencia y devuelve true si subió de nivel (respetando config.max_level).
	if amount <= 0 or level >= config.max_level:
		return false
	xp += amount
	var leveled_up: bool = false
	while xp >= xp_to_next and level < config.max_level:
		xp -= xp_to_next
		level += 1
		xp_to_next = config.get_xp_for_level(level)
		available_skill_points += config.skill_points_per_level
		available_stat_points += config.stat_points_per_level
		leveled_up = true
	if level >= config.max_level:
		xp = mini(xp, maxi(0, xp_to_next - 1))
	return leveled_up


func get_all_skill_nodes() -> Array[SkillNodeData]:
	return skill_tree.nodes if skill_tree != null else []


func get_starting_skill_id() -> StringName:
	if skill_tree == null or class_data == null:
		return &""
	return skill_tree.get_starting_node_id(class_data.class_id)


func find_skill_node(skill_id: StringName) -> SkillNodeData:
	return skill_tree.find_node(skill_id) if skill_tree != null else null


func is_node_pending_blocked(node: SkillNodeData) -> bool:
	if node == null or not node.is_pending:
		return false
	if node.pending_blocks_purchase:
		return true
	var neighbors: Array[StringName] = skill_tree.get_neighbors(node.skill_id) if skill_tree != null else []
	return neighbors.size() <= 1


func get_skill_status(skill_id: StringName) -> Dictionary:
	var node: SkillNodeData = find_skill_node(skill_id)
	if node == null:
		return {
			"exists": false,
			"owned": false,
			"is_own_start": false,
			"is_other_start": false,
			"pending_warn": false,
			"pending_blocked": false,
			"can_buy": false,
			"reason": "Nodo desconocido.",
		}

	if node.is_starting_node:
		var is_mine: bool = (class_data != null and node.starting_class_id == class_data.class_id)
		return {
			"exists": true,
			"owned": is_mine,
			"is_own_start": is_mine,
			"is_other_start": not is_mine,
			"pending_warn": false,
			"pending_blocked": false,
			"can_buy": false,
			"reason": "Inicio gratuito de tu clase." if is_mine else "Origen exclusivo de otra clase.",
		}

	var current_rank: int = int(skill_ranks.get(skill_id, 0))
	if current_rank >= node.max_rank:
		return {
			"exists": true,
			"owned": true,
			"is_own_start": false,
			"is_other_start": false,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"reason": "Ya adquirido.",
		}

	if is_node_pending_blocked(node):
		var blocked_msg: String = node.pending_note if not node.pending_note.is_empty() else "Pendiente de implementación (final de cadena no comprable)."
		return {
			"exists": true,
			"owned": false,
			"is_own_start": false,
			"is_other_start": false,
			"pending_warn": true,
			"pending_blocked": true,
			"can_buy": false,
			"reason": blocked_msg,
		}

	var neighbors: Array[StringName] = skill_tree.get_neighbors(skill_id) if skill_tree != null else []
	var has_connected_neighbor: bool = neighbors.is_empty() and get_all_skill_nodes().size() <= 1
	for nb_id: StringName in neighbors:
		if int(skill_ranks.get(nb_id, 0)) > 0:
			has_connected_neighbor = true
			break

	if not has_connected_neighbor:
		return {
			"exists": true,
			"owned": false,
			"is_own_start": false,
			"is_other_start": false,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"reason": "Requiere un nodo conectado comprado.",
		}

	if available_skill_points <= 0:
		return {
			"exists": true,
			"owned": false,
			"is_own_start": false,
			"is_other_start": false,
			"pending_warn": node.is_pending,
			"pending_blocked": false,
			"can_buy": false,
			"reason": "Sin puntos de árbol disponibles.",
		}

	var ok_reason: String = ""
	if node.is_pending:
		ok_reason = node.pending_note if not node.pending_note.is_empty() else "Aviso: efecto aún pendiente (se compra para avanzar)."
	return {
		"exists": true,
		"owned": false,
		"is_own_start": false,
		"is_other_start": false,
		"pending_warn": node.is_pending,
		"pending_blocked": false,
		"can_buy": true,
		"reason": ok_reason,
	}


func can_invest_skill(skill_id: StringName) -> bool:
	return bool(get_skill_status(skill_id).get("can_buy", false))


func invest_skill(skill_id: StringName) -> bool:
	## Asignación permanente: no se puede quitar ni reasignar.
	if not can_invest_skill(skill_id):
		return false
	available_skill_points -= 1
	skill_ranks[skill_id] = int(skill_ranks.get(skill_id, 0)) + 1
	return true


func can_invest_stat(stat_id: StringName) -> bool:
	if available_stat_points <= 0 or not StatDefinitionData.STAT_ORDER.has(stat_id):
		return false
	return int(stat_upgrade_levels.get(stat_id, 0)) < config.get_stat_max_points(stat_id)


func invest_stat(stat_id: StringName) -> bool:
	if not can_invest_stat(stat_id):
		return false
	available_stat_points -= 1
	stat_upgrade_levels[stat_id] = int(stat_upgrade_levels.get(stat_id, 0)) + 1
	return true


func get_stat_upgrade_bonus(stat_id: StringName) -> float:
	var lvl: int = clampi(int(stat_upgrade_levels.get(stat_id, 0)), 0, config.get_stat_max_points(stat_id))
	return float(lvl) * config.get_stat_point_bonus(stat_id)


func get_stat_upgrade_multiplier(stat_id: StringName) -> float:
	return 1.0 + get_stat_upgrade_bonus(stat_id)


func compute_effective_stats() -> Dictionary:
	## Combina tirada 4d6 + mejoras de stats + árbol compartido + equipo equipado por zona.
	var hp_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_HP, 10))
	var stam_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MAX_STAMINA, 10))
	var regen_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_STAMINA_REGEN, 10))
	var mob_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_MOBILITY, 10))
	var carry_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_CARRY_CAPACITY, 10))
	var dodge_roll: int = int(rolled_base_stats.get(StatDefinitionData.STAT_DODGE_COOLDOWN, 10))

	var skill_max_hp_mult: float = 0.0
	var skill_max_stam_mult: float = 0.0
	var skill_regen_mult: float = 0.0
	var skill_mobility_mult: float = 0.0
	var skill_dodge_cd_red: float = 0.0
	var skill_damage_red: float = 0.0
	var skill_carry_rows: int = 0
	var skill_melee_mult: float = 0.0
	var skill_melee_speed_mult: float = 0.0
	var skill_melee_arc_mult: float = 0.0
	var skill_melee_stam_red: float = 0.0
	var skill_ranged_mult: float = 0.0
	var skill_reload_mult: float = 0.0
	var skill_headshot_mult: float = 0.0
	var skill_ranged_pierce_count: int = 0
	var skill_stamina_on_own_kill: float = 0.0
	var skill_spread_red: float = 0.0
	var skill_recoil_red: float = 0.0
	var skill_noise_red: float = 0.0
	var skill_extra_ammo: float = 0.0
	var dismember_bonus: float = 0.0
	var knockdown_bonus: float = 0.0
	var instant_kill_bonus: float = 0.0
	var skill_heal_eff: float = 0.0
	var skill_heal_speed: float = 0.0
	var skill_base_heal: float = 0.0
	var skill_aura_radius: float = 0.0
	var skill_build_speed: float = 0.0
	var skill_repair_eff: float = 0.0
	var skill_improved_constructions: float = 0.0
	var skill_interruption_res: float = 0.0
	var skill_post_reload_shots: int = 0
	var skill_post_reload_dmg: float = 0.0
	var skill_not_sprinting_dr: float = 0.0
	var skill_full_hp_hs_mult: float = 0.0
	var skill_stationary_dmg: float = 0.0
	var skill_unalerted_dmg: float = 0.0
	var skill_on_kill_mob: float = 0.0
	var skill_close_range_dmg: float = 0.0
	var skill_sprint_dodge_dr: float = 0.0
	var skill_point_blank_dmg: float = 0.0
	var skill_melee_in_dr: float = 0.0
	var skill_low_mag_dmg: float = 0.0
	var skill_post_dodge_shots: int = 0
	var skill_post_dodge_dmg: float = 0.0
	var cat_ranged_dmg_bonus: Dictionary = {} # int (WeaponCategory) -> float
	var cat_reload_bonus: Dictionary = {} # int (WeaponCategory) -> float
	var blueprints: Array[StringName] = []

	for node: SkillNodeData in get_all_skill_nodes():
		if node == null:
			continue
		var rank: int = int(skill_ranks.get(node.skill_id, 0))
		if rank <= 0:
			continue
		var b: Dictionary = node.bonuses_per_rank
		skill_max_hp_mult += float(b.get("max_hp_mult", 0.0)) * float(rank)
		skill_max_stam_mult += float(b.get("max_stamina_mult", 0.0)) * float(rank)
		skill_regen_mult += float(b.get("stamina_regen_mult", 0.0)) * float(rank)
		skill_mobility_mult += float(b.get("mobility_mult", 0.0)) * float(rank)
		skill_dodge_cd_red += float(b.get("dodge_cooldown_reduction", 0.0)) * float(rank)
		skill_damage_red += float(b.get("damage_reduction_pct", 0.0)) * float(rank)
		skill_carry_rows += int(b.get("carry_grid_rows", 0)) * rank
		skill_melee_mult += float(b.get("melee_damage_mult", 0.0)) * float(rank)
		skill_melee_speed_mult += float(b.get("melee_speed_mult", 0.0)) * float(rank)
		skill_melee_arc_mult += float(b.get("melee_arc_mult", 0.0)) * float(rank)
		skill_melee_stam_red += float(b.get("melee_stamina_cost_mult", 0.0)) * float(rank)

		if node.weapon_category >= 0:
			var cat: int = node.weapon_category
			cat_ranged_dmg_bonus[cat] = float(cat_ranged_dmg_bonus.get(cat, 0.0)) + float(b.get("ranged_damage_mult", 0.0)) * float(rank)
			cat_reload_bonus[cat] = float(cat_reload_bonus.get(cat, 0.0)) + float(b.get("reload_speed_mult", 0.0)) * float(rank)
		else:
			skill_ranged_mult += float(b.get("ranged_damage_mult", 0.0)) * float(rank)
			skill_reload_mult += float(b.get("reload_speed_mult", 0.0)) * float(rank)

		var direct_pistol: float = float(b.get("pistol_damage_mult", 0.0)) * float(rank)
		if direct_pistol != 0.0:
			var p_cat: int = int(RangedWeaponData.WeaponCategory.PISTOL)
			cat_ranged_dmg_bonus[p_cat] = float(cat_ranged_dmg_bonus.get(p_cat, 0.0)) + direct_pistol

		skill_headshot_mult += float(b.get("headshot_damage_mult", 0.0)) * float(rank)
		skill_ranged_pierce_count += int(b.get("ranged_pierce_count", 0)) * rank
		skill_stamina_on_own_kill += float(b.get("stamina_on_own_kill", 0.0)) * float(rank)
		skill_spread_red += float(b.get("spread_reduction_mult", 0.0)) * float(rank)
		skill_recoil_red += float(b.get("recoil_reduction_mult", 0.0)) * float(rank)
		skill_noise_red += float(b.get("noise_reduction_mult", 0.0)) * float(rank)
		skill_extra_ammo += float(b.get("extra_ammo_mult", 0.0)) * float(rank)
		dismember_bonus += float(b.get("dismember_bonus", 0.0)) * float(rank)
		knockdown_bonus += float(b.get("knockdown_bonus", 0.0)) * float(rank)
		instant_kill_bonus += float(b.get("instant_kill_bonus", 0.0)) * float(rank)
		skill_heal_eff += float(b.get("healing_efficiency_mult", 0.0)) * float(rank)
		skill_heal_speed += float(b.get("heal_speed_mult", 0.0)) * float(rank)
		skill_base_heal += float(b.get("base_heal_power", 0.0)) * float(rank)
		skill_aura_radius += float(b.get("field_medic_aura_radius", 0.0)) * float(rank)
		skill_build_speed += float(b.get("build_speed_mult", 0.0)) * float(rank)
		skill_repair_eff += float(b.get("repair_efficiency_mult", 0.0)) * float(rank)
		skill_improved_constructions += float(b.get("improved_constructions_mult", 0.0)) * float(rank)
		skill_interruption_res += float(b.get("interruption_resistance", 0.0)) * float(rank)
		skill_post_reload_shots += int(b.get("post_reload_empower_shots", 0)) * rank
		skill_post_reload_dmg += float(b.get("post_reload_damage_mult", 0.0)) * float(rank)
		skill_not_sprinting_dr += float(b.get("not_sprinting_dr_pct", 0.0)) * float(rank)
		skill_full_hp_hs_mult += float(b.get("full_hp_target_headshot_mult", 0.0)) * float(rank)
		skill_stationary_dmg += float(b.get("stationary_damage_mult", 0.0)) * float(rank)
		skill_unalerted_dmg += float(b.get("unalerted_damage_mult", 0.0)) * float(rank)
		skill_on_kill_mob += float(b.get("on_kill_mobility_boost", 0.0)) * float(rank)
		skill_close_range_dmg += float(b.get("close_range_damage_mult", 0.0)) * float(rank)
		skill_sprint_dodge_dr += float(b.get("sprint_dodge_dr_pct", 0.0)) * float(rank)
		skill_point_blank_dmg += float(b.get("point_blank_damage_mult", 0.0)) * float(rank)
		skill_melee_in_dr += float(b.get("melee_incoming_dr_pct", 0.0)) * float(rank)
		skill_low_mag_dmg += float(b.get("low_mag_damage_mult", 0.0)) * float(rank)
		skill_post_dodge_shots += int(b.get("post_dodge_empower_shots", 0)) * rank
		skill_post_dodge_dmg += float(b.get("post_dodge_damage_mult", 0.0)) * float(rank)
		for bp: StringName in node.unlocked_blueprints:
			if not blueprints.has(bp):
				blueprints.append(bp)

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
	var eq_noise_bonus: float = float(equipment_bonuses.get(&"noise_mult_bonus", 0.0))
	var eq_dr: float = clampf(float(equipment_bonuses.get(&"damage_reduction_pct", 0.0)), 0.0, config.max_damage_reduction)

	# Fórmula general: base centrada en tirada 10 * (1 + stats + árbol); equipo se aplica sobre la base.
	var stat_bonus_hp: float = get_stat_upgrade_bonus(StatDefinitionData.STAT_MAX_HP)
	var stat_bonus_stam: float = get_stat_upgrade_bonus(StatDefinitionData.STAT_MAX_STAMINA)
	var stat_bonus_regen: float = get_stat_upgrade_bonus(StatDefinitionData.STAT_STAMINA_REGEN)
	var stat_bonus_mob: float = get_stat_upgrade_bonus(StatDefinitionData.STAT_MOBILITY)
	var stat_bonus_dodge: float = get_stat_upgrade_bonus(StatDefinitionData.STAT_DODGE_COOLDOWN)

	var hp_base: float = config.base_max_hp + float(hp_roll - 10) * config.hp_per_roll_point
	var stam_base: float = config.base_max_stamina + float(stam_roll - 10) * config.stamina_per_roll_point
	var regen_base: float = config.base_stamina_regen + float(regen_roll - 10) * config.stamina_regen_per_roll_point

	var max_hp: float = (hp_base + eq_hp_bonus) * (1.0 + stat_bonus_hp + skill_max_hp_mult)
	var max_stamina: float = (stam_base + eq_stam_bonus) * (1.0 + stat_bonus_stam + skill_max_stam_mult)
	var stamina_regen: float = (regen_base + eq_regen_bonus) * (1.0 + stat_bonus_regen + skill_regen_mult)

	var mob_base: float = (1.0 + float(mob_roll - 10) * 0.02) * maxf(0.55, 1.0 + eq_mobility_bonus)
	var mobility_mult: float = clampf(mob_base * (1.0 + stat_bonus_mob + skill_mobility_mult), 0.55, 1.95)

	# Carga: tirada >= 14 (+1 fila) + cada 3 pts de stat (+1 fila, máx 9 pts = +3) + árbol (máx 2) + equipo (máx 3) -> 4..13 filas.
	var carry_pts: int = clampi(
		int(stat_upgrade_levels.get(StatDefinitionData.STAT_CARRY_CAPACITY, 0)),
		0,
		config.get_stat_max_points(StatDefinitionData.STAT_CARRY_CAPACITY)
	)
	var carry_roll_bonus: int = 1 if carry_roll >= config.carry_roll_bonus_threshold else 0
	var carry_pts_bonus: int = carry_pts / maxi(1, config.carry_points_per_row)
	var clamped_skill_carry_rows: int = clampi(skill_carry_rows, 0, config.max_carry_skill_rows)
	var carry_stat_rows_bonus: int = carry_roll_bonus + carry_pts_bonus + clamped_skill_carry_rows
	var carry_grid_rows: int = clampi(
		config.base_grid_rows + carry_stat_rows_bonus + eq_carry_rows,
		config.base_grid_rows,
		config.max_grid_rows
	)

	# Esquive: cooldown base * (1 - stats - árbol); equipo aplicado sobre la base como hoy.
	var dodge_roll_factor: float = maxf(0.5, 1.0 + float(dodge_roll - 10) * 0.025)
	var dodge_base: float = (config.base_dodge_cooldown / dodge_roll_factor) * maxf(0.55, 1.0 + eq_dodge_mult_bonus)
	var dodge_cooldown: float = clampf(
		dodge_base * maxf(0.25, 1.0 - stat_bonus_dodge - skill_dodge_cd_red),
		0.65,
		4.0
	)

	# Reducción de daño: puntos multiplicativos + equipo multiplicativo, árbol sumado en puntos porcentuales, tope 70%.
	var dr_lvl: int = clampi(
		int(stat_upgrade_levels.get(StatDefinitionData.STAT_DAMAGE_REDUCTION, 0)),
		0,
		config.get_stat_max_points(StatDefinitionData.STAT_DAMAGE_REDUCTION)
	)
	var stat_dr: float = 1.0 - pow(1.0 - config.get_stat_point_bonus(StatDefinitionData.STAT_DAMAGE_REDUCTION), float(dr_lvl))
	var base_dr: float = 1.0 - (1.0 - eq_dr) * (1.0 - stat_dr)
	var total_dr: float = clampf(base_dr + skill_damage_red, 0.0, config.max_damage_reduction)

	var ranged_category_damage_mult: Dictionary = {}
	var ranged_category_reload_mult: Dictionary = {}
	for cat: int in [
		RangedWeaponData.WeaponCategory.SHOTGUN,
		RangedWeaponData.WeaponCategory.SNIPER,
		RangedWeaponData.WeaponCategory.PISTOL,
		RangedWeaponData.WeaponCategory.BOW_CROSSBOW,
		RangedWeaponData.WeaponCategory.ASSAULT_RIFLE,
		RangedWeaponData.WeaponCategory.SMG,
	]:
		ranged_category_damage_mult[cat] = 1.0 + skill_ranged_mult + float(cat_ranged_dmg_bonus.get(cat, 0.0))
		ranged_category_reload_mult[cat] = 1.0 + skill_reload_mult + float(cat_reload_bonus.get(cat, 0.0))

	var pistol_cat: int = int(RangedWeaponData.WeaponCategory.PISTOL)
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
		"mobility_mult": mobility_mult,
		"carry_stat_rows_bonus": carry_stat_rows_bonus,
		"carry_grid_rows": carry_grid_rows,
		"dodge_cooldown": dodge_cooldown,
		"melee_damage_mult": melee_damage_mult,
		"melee_speed_mult": 1.0 + skill_melee_speed_mult,
		"melee_arc_mult": 1.0 + skill_melee_arc_mult,
		"melee_stamina_cost_mult": clampf(1.0 - skill_melee_stam_red, 0.35, 1.0),
		"ranged_damage_mult": 1.0 + skill_ranged_mult,
		"pistol_damage_mult": float(ranged_category_damage_mult[pistol_cat]),
		"ranged_category_damage_mult": ranged_category_damage_mult,
		"reload_speed_mult": reload_speed_mult,
		"ranged_category_reload_mult": ranged_category_reload_mult,
		"headshot_damage_mult": 1.0 + skill_headshot_mult,
		"ranged_pierce_count": skill_ranged_pierce_count,
		"stamina_on_own_kill": skill_stamina_on_own_kill,
		"spread_mult": spread_mult,
		"recoil_mult": recoil_mult,
		"noise_mult": noise_mult,
		"extra_ammo_mult": 1.0 + skill_extra_ammo,
		"dismember_bonus": dismember_bonus,
		"knockdown_bonus": knockdown_bonus,
		"instant_kill_bonus": instant_kill_bonus,
		"healing_efficiency_mult": 1.0 + skill_heal_eff,
		"heal_speed_mult": 1.0 + skill_heal_speed,
		"base_heal_power": skill_base_heal,
		"field_medic_aura_radius": skill_aura_radius,
		"build_speed_mult": 1.0 + skill_build_speed,
		"repair_efficiency_mult": 1.0 + skill_repair_eff,
		"improved_constructions_mult": 1.0 + skill_improved_constructions,
		"interruption_resistance": skill_interruption_res,
		"post_reload_empower_shots": skill_post_reload_shots,
		"post_reload_damage_mult": skill_post_reload_dmg,
		"not_sprinting_dr_pct": skill_not_sprinting_dr,
		"full_hp_target_headshot_mult": skill_full_hp_hs_mult,
		"stationary_damage_mult": skill_stationary_dmg,
		"unalerted_damage_mult": skill_unalerted_dmg,
		"on_kill_mobility_boost": skill_on_kill_mob,
		"close_range_damage_mult": skill_close_range_dmg,
		"sprint_dodge_dr_pct": skill_sprint_dodge_dr,
		"point_blank_damage_mult": skill_point_blank_dmg,
		"melee_incoming_dr_pct": skill_melee_in_dr,
		"low_mag_damage_mult": skill_low_mag_dmg,
		"post_dodge_empower_shots": skill_post_dodge_shots,
		"post_dodge_damage_mult": skill_post_dodge_dmg,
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


static func from_dict(
	data: Dictionary,
	p_class_data: CharacterClassData,
	p_config: ProgressionConfigData = null,
	p_skill_tree: SkillTreeData = null
) -> CharacterProgressionLogic:
	var cfg: ProgressionConfigData = p_config if p_config != null else GameDataCatalog.load_progression_config()
	var cid := StringName(str(data.get("char_id", "")))
	var rolled_in: Dictionary = {}
	var raw_rolled: Variant = data.get("rolled_base_stats", {})
	if raw_rolled is Dictionary:
		for k: Variant in (raw_rolled as Dictionary).keys():
			var s_id := StringName(str(k))
			if StatDefinitionData.is_rolled_stat(s_id):
				rolled_in[s_id] = clampi(int((raw_rolled as Dictionary)[k]), 3, 18)

	var prog := CharacterProgressionLogic.new(cid, p_class_data, rolled_in, cfg, p_skill_tree)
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
			if node.is_starting_node and (prog.class_data == null or node.starting_class_id != prog.class_data.class_id):
				continue
			var rank: int = clampi(int((raw_skills as Dictionary)[k]), 0, node.max_rank)
			if rank > 0:
				prog.skill_ranks[skill_id] = rank
	prog._grant_starting_skill()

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
