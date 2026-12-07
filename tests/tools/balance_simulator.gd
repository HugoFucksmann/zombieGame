extends SceneTree

## Simulador independiente de balance y calibración (solo lectura sobre .tres y lógica de producción).
## Lee parámetros directamente de ProgressionConfigData, SkillTreeData y catálogos en `data/`
## para auditar tiradas (2d4+5 + overdrive), progresión Lv1..Lv30, árbol de 318 nodos,
## armas (6 rango + 5 melee) y curva cuadrática de XP sin hardcodes locales.
##
## Uso headless en Godot:
##   godot --headless --script res://tests/tools/balance_simulator.gd

const ROLL_SAMPLES: int = 25000
const HEADSHOT_BASE_MULT: float = ZombieDamageLogic.HEADSHOT_DAMAGE_MULT
const COMPANION_RANGED_SCALE: float = 0.85
const COMPANION_MIN_RANGED_CD: float = 0.18


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var config: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var skill_tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	var melee_map: Dictionary = GameDataCatalog.load_melee_weapon_map()
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var common := load("res://data/zombies/common_zombie.tres") as ZombieArchetypeData
	var tank := load("res://data/zombies/tank_zombie.tres") as ZombieArchetypeData

	print("========================================================================================")
	print(" SIMULADOR DE BALANCE - FASE 1 (Max Lv %d | Tirada %s [%d..%d])" % [
		config.max_level, config.get_roll_formula_label(), config.stat_roll_min, config.stat_roll_max
	])
	print("========================================================================================")

	_sim_dice_rolls_and_effective_points(config)
	_sim_production_audit(config, skill_tree)
	_sim_archetypes_matrix(config, common, tank)
	_sim_all_weapons_calibration(config, melee_map, ranged_map, common, tank)
	_sim_xp_and_threat_curve(config, common, tank)

	print("========================================================================================")
	quit(0)


func _get_roll_scenarios(config: ProgressionConfigData) -> Array[Dictionary]:
	return [
		{"label": "Min  (%2d)" % config.stat_roll_min, "roll": config.stat_roll_min},
		{"label": "Neut (%2d)" % config.stat_roll_neutral, "roll": config.stat_roll_neutral},
		{"label": "Alta (%2d)" % config.stat_roll_high_threshold, "roll": config.stat_roll_high_threshold},
		{"label": "Max  (%2d)" % config.stat_roll_max, "roll": config.stat_roll_max},
	]


# ==============================================================================
# [1] TIRADAS INICIALES (CONFIG-DRIVEN) + PESO RELATIVO EN LV 1
# ==============================================================================
func _sim_dice_rolls_and_effective_points(config: ProgressionConfigData) -> void:
	print("\n[1] TIRADA INICIAL (%s, rango %d..%d, overdrive >=%d @ %.0f%%) (N = %d)" % [
		config.get_roll_formula_label(),
		config.stat_roll_min,
		config.stat_roll_max,
		config.stat_roll_overdrive_threshold,
		config.stat_roll_overdrive_chance * 100.0,
		ROLL_SAMPLES,
	])
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612

	var stats: Dictionary = _sample_roll_distribution(config, rng)
	print("  Media=%.2f | P(>=%d)=%.1f%% | P(%d)=%.2f%% | P(Veterano>=%d)=%.1f%% | P(Elite>=%d)=%.2f%%" % [
		float(stats["mean"]),
		config.stat_roll_high_threshold,
		float(stats["p_high"]),
		config.stat_roll_max,
		float(stats["p_max"]),
		config.stat_roll_tier_veteran_total,
		float(stats["p_vet"]),
		config.stat_roll_tier_elite_total,
		float(stats["p_elite"]),
	])

	print("\n  Comparativa Nivel 1 (sin gastar puntos de nivel):")
	for sc: Dictionary in _get_roll_scenarios(config):
		var r: int = int(sc["roll"])
		var delta: float = float(r - config.stat_roll_neutral)
		var hp: float = config.base_max_hp + delta * config.hp_per_roll_point
		var stam: float = config.base_max_stamina + delta * config.stamina_per_roll_point
		var regen: float = config.base_stamina_regen + delta * config.stamina_regen_per_roll_point
		var mob: float = 1.0 + delta * config.mobility_per_roll_point
		var dodge_cd: float = config.base_dodge_cooldown / maxf(config.min_dodge_roll_factor, 1.0 + delta * config.dodge_per_roll_point)
		print("    %s | HP %3.0f | Stam %3.0f (+%.1f/s) | Mob x%.3f | Dodge %.2fs" % [
			str(sc["label"]), hp, stam, regen, mob, dodge_cd
		])


func _sample_roll_distribution(config: ProgressionConfigData, rng: RandomNumberGenerator) -> Dictionary:
	var sum_vals: float = 0.0
	var count_vals: int = 0
	var c_high: int = 0
	var c_max: int = 0
	var t_vet: int = 0
	var t_elite: int = 0

	for _i: int in ROLL_SAMPLES:
		var total: int = 0
		for _s: int in StatDefinitionData.ROLLED_STAT_ORDER.size():
			var val: int = StatDefinitionData.roll_stat(config, rng)
			sum_vals += float(val)
			count_vals += 1
			total += val
			if val >= config.stat_roll_high_threshold:
				c_high += 1
			if val >= config.stat_roll_max:
				c_max += 1
		if total >= config.stat_roll_tier_veteran_total:
			t_vet += 1
		if total >= config.stat_roll_tier_elite_total:
			t_elite += 1

	var cf: float = maxf(1.0, float(count_vals))
	var sf: float = maxf(1.0, float(ROLL_SAMPLES))
	return {
		"mean": sum_vals / cf,
		"p_high": float(c_high) / cf * 100.0,
		"p_max": float(c_max) / cf * 100.0,
		"p_vet": float(t_vet) / sf * 100.0,
		"p_elite": float(t_elite) / sf * 100.0,
	}


# ==============================================================================
# [2] AUDITORIA DE PRODUCCION REAL (.tres + EffectiveStatsCalculator + SkillTree)
# ==============================================================================
func _sim_production_audit(config: ProgressionConfigData, skill_tree: SkillTreeData) -> void:
	print("\n[2] AUDITORIA DE PRODUCCION (.tres + EffectiveStatsCalculator + SkillTreeGraphLogic)")
	if skill_tree == null:
		print("  [ERROR] No se pudo cargar shared_skill_tree.tres")
		return

	var total_nodes: int = skill_tree.nodes.size()
	var pending_nodes: int = 0
	for node: SkillNodeData in skill_tree.nodes:
		if node != null and (node.is_pending or node.pending_blocks_purchase):
			pending_nodes += 1
	print("  Nodos totales: %d | Nodos pendientes: %d | Presupuesto Lv%d: %d pts arbol, %d pts stats" % [
		total_nodes,
		pending_nodes,
		config.max_level,
		config.max_level * config.skill_points_per_level,
		config.max_level * config.stat_points_per_level,
	])

	var targets: Array[StringName] = [&"soldier_a1", &"sniper_a1", &"hunter_a1", &"raider_a1", &"breacher_a1", &"gunslinger_a1"]
	var dists: Array[String] = []
	for tgt: StringName in targets:
		var d: int = _bfs_distance(skill_tree, &"start_soldier", tgt)
		dists.append("%s=%d" % [String(tgt), d])
	print("  Distancia en grafo desde start_soldier hasta rama arma: %s" % " | ".join(dists))

	# Build real Lv max_level: 1 Keystone de arma (soldier_ka, 17 pts) + 1 Keystone de zona lateral (zone_mec_ka, 7 pts) + 6 flex pts
	var rolled: Dictionary = {}
	for sid: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		rolled[sid] = config.stat_roll_neutral
	var stat_logic := StatUpgradeLogic.new(config, rolled)
	var xp_logic := XpLevelLogic.new(config)
	for _lvl: int in range(1, config.max_level):
		xp_logic.add_xp(config.get_xp_for_level(xp_logic.level))
	var graph := SkillTreeGraphLogic.new(skill_tree)

	var total_skill_pts: int = xp_logic.available_skill_points
	var total_stat_pts: int = xp_logic.available_stat_points

	var soldier_path: Array[StringName] = [
		&"start_soldier", &"soldier_l1", &"soldier_l2", &"soldier_hub", &"hex2_mid_1",
		&"soldier_ap1", &"soldier_ad1a", &"soldier_am1",
		&"soldier_ap2", &"soldier_ad2a", &"soldier_ad3a", &"soldier_am2",
		&"soldier_ap3", &"soldier_a1", &"soldier_a2", &"soldier_an", &"soldier_ka",
		&"soldier_l3", &"hex2_0", &"zone_mec_l", &"zone_mec_a1", &"zone_mec_a2", &"zone_mec_an", &"zone_mec_ka",
		&"soldier_r1", &"soldier_r2", &"soldier_r3", &"soldier_bridge", &"soldier_bm1", &"soldier_bp2",
	]
	for sk: StringName in soldier_path:
		graph.invest(sk, xp_logic)
	for sid: StringName in [
		StatDefinitionData.STAT_MAX_HP,
		StatDefinitionData.STAT_DAMAGE_REDUCTION,
		StatDefinitionData.STAT_MAX_STAMINA,
		StatDefinitionData.STAT_STAMINA_REGEN,
		StatDefinitionData.STAT_MOBILITY,
		StatDefinitionData.STAT_DODGE_COOLDOWN,
	]:
		while stat_logic.can_invest(sid, xp_logic.available_stat_points):
			stat_logic.invest(sid, xp_logic)

	var eff: Dictionary = EffectiveStatsCalculator.compute(config, stat_logic, graph, {})
	var rifle_dmg_mult: float = float((eff["ranged_category_damage_mult"] as Dictionary).get(RangedWeaponData.WeaponCategory.ASSAULT_RIFLE, 1.0))
	var rifle_rel_mult: float = float((eff["ranged_category_reload_mult"] as Dictionary).get(RangedWeaponData.WeaponCategory.ASSAULT_RIFLE, 1.0))
	var dr: float = float(eff["damage_reduction"])
	var hp: float = float(eff["max_hp"])
	print("  Build real Lv%d (Soldado + Zona Noreste, roll %d, %d/%d arbol, %d/%d stats): HP=%.0f | DR=%.1f%% | EHP=%.0f | RifleDmg x%.2f | Reload x%.2f | Pierce=%d" % [
		config.max_level,
		config.stat_roll_neutral,
		total_skill_pts - xp_logic.available_skill_points,
		total_skill_pts,
		total_stat_pts - xp_logic.available_stat_points,
		total_stat_pts,
		hp,
		dr * 100.0,
		hp / maxf(0.1, 1.0 - dr),
		rifle_dmg_mult,
		rifle_rel_mult,
		int((eff["ranged_category_pierce_count"] as Dictionary).get(RangedWeaponData.WeaponCategory.ASSAULT_RIFLE, 0)),
	])


func _bfs_distance(tree: SkillTreeData, start_id: StringName, target_id: StringName) -> int:
	if start_id == target_id:
		return 0
	var visited: Dictionary = {start_id: true}
	var queue: Array[Dictionary] = [{"id": start_id, "d": 0}]
	while not queue.is_empty():
		var cur: Dictionary = queue.pop_front() as Dictionary
		var cur_id: StringName = cur["id"] as StringName
		var cur_d: int = int(cur["d"])
		for nb: StringName in tree.get_neighbors(cur_id):
			if nb == target_id:
				return cur_d + 1
			if not visited.has(nb):
				visited[nb] = true
				queue.append({"id": nb, "d": cur_d + 1})
	return -1


# ==============================================================================
# [3] MATRIZ DE ARQUETIPOS LV MAX: IMPACTO REAL DE TIRADA INICIAL VS PROGRESION
# ==============================================================================
func _sim_archetypes_matrix(config: ProgressionConfigData, common: ZombieArchetypeData, tank: ZombieArchetypeData) -> void:
	print("\n[3] IMPACTO TIRADA (%d..%d) VS PROGRESION COMPLETA (Lv%d, %d pts stats + %d pts arbol)" % [
		config.stat_roll_min,
		config.stat_roll_max,
		config.max_level,
		config.max_level * config.stat_points_per_level,
		config.max_level * config.skill_points_per_level,
	])

	var archetypes: Array[Dictionary] = [
		{
			"name": "Soldado Rifle + Supervivencia/Medicina",
			"stat_lvls": {"hp": 10, "dr": 10, "stam": 10, "regen": 10, "mob": 10, "dodge": 7, "carry": 3},
			"tree_pts": {"hp": 5, "stam": 2, "regen": 1, "mob": 0, "dodge": 0, "carry": 0, "dr_pct": 0.19},
			"hp_mult": 0.26,
		},
		{
			"name": "Breacher Escopeta + Movimiento/Sigilo",
			"stat_lvls": {"hp": 10, "dr": 10, "stam": 10, "regen": 9, "mob": 6, "dodge": 6, "carry": 9},
			"tree_pts": {"hp": 3, "stam": 0, "regen": 0, "mob": 2, "dodge": 1, "carry": 2, "dr_pct": 0.06},
			"hp_mult": 0.00,
		},
		{
			"name": "Sniper / Ballesta + Movimiento/Sigilo",
			"stat_lvls": {"hp": 10, "dr": 8, "stam": 10, "regen": 10, "mob": 10, "dodge": 10, "carry": 2},
			"tree_pts": {"hp": 0, "stam": 1, "regen": 2, "mob": 2, "dodge": 1, "carry": 0, "dr_pct": 0.00},
			"hp_mult": 0.00,
		},
	]

	var endgame_scaling: Dictionary = _enemy_scaling(config, 20, config.max_level, false)
	var c_dmg_end: float = common.attack_damage * float(endgame_scaling["dmg_mult"])
	var t_dmg_end: float = tank.attack_damage * float(endgame_scaling["dmg_mult"])

	for arch: Dictionary in archetypes:
		print("\n  Arquetipo: %s" % str(arch["name"]))
		var min_ehp: float = 0.0
		var max_ehp: float = 0.0
		for sc: Dictionary in _get_roll_scenarios(config):
			var r: int = int(sc["roll"])
			var eff_stats: Dictionary = _compute_survivor_stats(
				config,
				r,
				arch["stat_lvls"] as Dictionary,
				arch["tree_pts"] as Dictionary,
				float(arch["hp_mult"])
			)
			var hp: float = float(eff_stats["max_hp"])
			var dr: float = float(eff_stats["dr"])
			var ehp: float = float(eff_stats["ehp"])
			if r == config.stat_roll_min:
				min_ehp = ehp
			if r == config.stat_roll_max:
				max_ehp = ehp
			var hits_common: int = ceili(ehp / c_dmg_end)
			var hits_tank: int = ceili(ehp / t_dmg_end)
			print("    %s -> HP %3.0f | DR %2.0f%% | EHP %4.0f | Stam %3.0f (+%.1f/s) | Mob x%.2f | Dodge %.2fs | Filas %d | Aguanta %dc / %dT" % [
				str(sc["label"]),
				hp, dr * 100.0, ehp,
				float(eff_stats["max_stamina"]), float(eff_stats["stamina_regen"]),
				float(eff_stats["mobility_mult"]), float(eff_stats["dodge_cooldown"]),
				int(eff_stats["carry_rows"]), hits_common, hits_tank
			])
		if min_ehp > 0.0:
			print("    Brecha EHP roll Min->Max al Lv%d: +%.1f%%" % [
				config.max_level, ((max_ehp - min_ehp) / min_ehp) * 100.0
			])


func _compute_survivor_stats(
	config: ProgressionConfigData,
	roll: int,
	stat_lvls: Dictionary,
	tree_pts: Dictionary,
	skill_hp_mult: float
) -> Dictionary:
	var neutral: int = config.stat_roll_neutral
	var eff_hp: int = roll + int(tree_pts.get("hp", 0))
	var eff_stam: int = roll + int(tree_pts.get("stam", 0))
	var eff_regen: int = roll + int(tree_pts.get("regen", 0))
	var eff_mob: int = roll + int(tree_pts.get("mob", 0))
	var eff_dodge: int = roll + int(tree_pts.get("dodge", 0))
	var eff_carry: int = roll + int(tree_pts.get("carry", 0))

	var hp_base: float = config.base_max_hp + float(eff_hp - neutral) * config.hp_per_roll_point
	var stam_base: float = config.base_max_stamina + float(eff_stam - neutral) * config.stamina_per_roll_point
	var regen_base: float = config.base_stamina_regen + float(eff_regen - neutral) * config.stamina_regen_per_roll_point

	var max_hp: float = hp_base * (1.0 + float(int(stat_lvls.get("hp", 0))) * config.get_stat_point_bonus(StatDefinitionData.STAT_MAX_HP) + skill_hp_mult)
	var max_stamina: float = stam_base * (1.0 + float(int(stat_lvls.get("stam", 0))) * config.get_stat_point_bonus(StatDefinitionData.STAT_MAX_STAMINA))
	var stamina_regen: float = regen_base * (1.0 + float(int(stat_lvls.get("regen", 0))) * config.get_stat_point_bonus(StatDefinitionData.STAT_STAMINA_REGEN))

	var mob_base: float = 1.0 + float(eff_mob - neutral) * config.mobility_per_roll_point
	var mobility_mult: float = clampf(
		mob_base * (1.0 + float(int(stat_lvls.get("mob", 0))) * config.get_stat_point_bonus(StatDefinitionData.STAT_MOBILITY)),
		config.min_mobility_mult,
		config.max_mobility_mult
	)

	var dodge_factor: float = maxf(config.min_dodge_roll_factor, 1.0 + float(eff_dodge - neutral) * config.dodge_per_roll_point)
	var dodge_cd: float = clampf(
		(config.base_dodge_cooldown / dodge_factor) * (1.0 - float(int(stat_lvls.get("dodge", 0))) * config.get_stat_point_bonus(StatDefinitionData.STAT_DODGE_COOLDOWN)),
		config.min_dodge_cooldown,
		config.max_dodge_cooldown
	)

	var dr_lvl: int = int(stat_lvls.get("dr", 0))
	var stat_dr: float = 1.0 - pow(1.0 - config.get_stat_point_bonus(StatDefinitionData.STAT_DAMAGE_REDUCTION), float(dr_lvl))
	var skill_dr: float = clampf(float(tree_pts.get("dr_pct", 0.0)), 0.0, config.max_damage_reduction)
	var total_dr: float = clampf(1.0 - (1.0 - stat_dr) * (1.0 - skill_dr), 0.0, config.max_damage_reduction)

	var carry_roll_rows: int = config.get_carry_roll_bonus_rows(eff_carry)
	var carry_lvl_rows: int = config.get_carry_points_bonus_rows(int(stat_lvls.get("carry", 0)))
	var carry_rows: int = clampi(config.base_grid_rows + carry_roll_rows + carry_lvl_rows, config.base_grid_rows, config.max_grid_rows)

	return {
		"max_hp": max_hp,
		"max_stamina": max_stamina,
		"stamina_regen": stamina_regen,
		"mobility_mult": mobility_mult,
		"dodge_cooldown": dodge_cd,
		"dr": total_dr,
		"ehp": max_hp / maxf(0.1, 1.0 - total_dr),
		"carry_rows": carry_rows,
	}


# ==============================================================================
# [4] CALIBRACION COMPLETA DE ARMAS (6 RANGO + 5 MELEE) + ACOMPANANTE
# ==============================================================================
func _sim_all_weapons_calibration(
	config: ProgressionConfigData,
	melee_map: Dictionary,
	ranged_map: Dictionary,
	common: ZombieArchetypeData,
	tank: ZombieArchetypeData
) -> void:
	print("\n[4] TABLA COMPLETA DE ARMAS (Lv1 Base vs Lv%d Especializado)" % config.max_level)
	var end_s: Dictionary = _enemy_scaling(config, 20, config.max_level, false)
	var end_c_hp: float = common.max_hp * float(end_s["hp_mult"])
	var end_t_hp: float = tank.max_hp * float(end_s["hp_mult"])

	print("  Zombi Comun: Lv1=%.0f HP | Lv%d/Dia20=%.0f HP | Tanque: Lv1=%.0f HP | Lv%d/Dia20=%.0f HP" % [
		common.max_hp, config.max_level, end_c_hp, tank.max_hp, config.max_level, end_t_hp
	])

	var ranged_specs: Dictionary = {
		&"pistol": {"dmg": 1.65, "rof": 1.26, "mag": 2.00, "reload": 1.06, "hs": 1.49, "pellets": 0, "range": 1.00, "pierce": 0},
		&"smg": {"dmg": 1.38, "rof": 1.48, "mag": 1.49, "reload": 1.16, "hs": 1.18, "pellets": 0, "range": 1.00, "pierce": 0},
		&"assault_rifle": {"dmg": 1.65, "rof": 1.24, "mag": 1.24, "reload": 1.20, "hs": 2.13, "pellets": 0, "range": 1.00, "pierce": 0},
		&"shotgun": {"dmg": 1.71, "rof": 1.00, "mag": 1.20, "reload": 1.10, "hs": 1.30, "pellets": 6, "range": 1.27, "pierce": 0},
		&"sniper": {"dmg": 1.61, "rof": 1.00, "mag": 1.15, "reload": 1.10, "hs": 1.69, "pellets": 0, "range": 1.21, "pierce": 4},
		&"crossbow": {"dmg": 1.65, "rof": 1.00, "mag": 1.12, "reload": 1.92, "hs": 1.60, "pellets": 0, "range": 1.20, "pierce": 0},
	}

	print("\n  --- ARMAS A DISTANCIA (6 categorias) ---")
	var ranged_order: Array[StringName] = [&"pistol", &"smg", &"assault_rifle", &"shotgun", &"sniper", &"crossbow"]
	for wid: StringName in ranged_order:
		var rw: RangedWeaponData = ranged_map.get(wid, null) as RangedWeaponData
		if rw == null:
			continue
		var sp: Dictionary = ranged_specs.get(wid, {}) as Dictionary

		var base_shot: float = rw.damage * float(rw.pellets)
		var base_hs: float = base_shot * HEADSHOT_BASE_MULT
		var base_dps_sust: float = _sustained_dps(base_shot, rw.fire_rate, rw.magazine_size, rw.reload_time)
		var base_c_b: int = ceili(common.max_hp / base_shot)
		var base_c_h: int = ceili(common.max_hp / base_hs)

		var eff_pellets: int = rw.pellets + int(sp.get("pellets", 0))
		var eff_shot: float = rw.damage * float(sp.get("dmg", 1.0)) * float(eff_pellets)
		var eff_rof: float = rw.fire_rate * float(sp.get("rof", 1.0))
		var eff_mag: int = maxi(1, int(roundf(float(rw.magazine_size) * float(sp.get("mag", 1.0)))))
		var rel_mult: float = clampf(float(sp.get("reload", 1.0)), config.min_reload_mult, config.max_reload_mult)
		var eff_rel: float = rw.reload_time / rel_mult
		var eff_hs_mult: float = HEADSHOT_BASE_MULT * float(sp.get("hs", 1.0))
		var eff_hs: float = eff_shot * eff_hs_mult
		var eff_dps_sust: float = _sustained_dps(eff_shot, eff_rof, eff_mag, eff_rel)
		var pierce_n: int = int(sp.get("pierce", 0))
		var pierce_dps: float = eff_dps_sust * float(1 + pierce_n)

		var end_c_b: int = ceili(end_c_hp / eff_shot)
		var end_c_h: int = ceili(end_c_hp / eff_hs)
		var end_t_b: int = ceili(end_t_hp / eff_shot)
		var end_t_h: int = ceili(end_t_hp / eff_hs)

		var comp_rof: float = minf(eff_rof, 1.0 / COMPANION_MIN_RANGED_CD)
		var comp_dps: float = _sustained_dps(eff_shot * COMPANION_RANGED_SCALE, comp_rof, eff_mag, eff_rel)

		print("    %-19s | Lv1: %3.0fd (%db/%dh, %.0f DPS) | Lv%d: %3.0fd x%d mag=%d rel=%.2fs rng=%.0fm | Comun:%db/%dh Tanque:%db/%dh | DPS=%.0f (Piercing x%d=%.0f) | Comp=%.0f DPS" % [
			rw.display_name,
			base_shot, base_c_b, base_c_h, base_dps_sust,
			config.max_level,
			eff_shot, eff_pellets, eff_mag, eff_rel, rw.max_range * float(sp.get("range", 1.0)),
			end_c_b, end_c_h, end_t_b, end_t_h,
			eff_dps_sust, 1 + pierce_n, pierce_dps, comp_dps
		])

	print("\n  --- ARMAS CUERPO A CUERPO (5 armas, con Lv%d +45%% dmg / +25%% vel / -25%% stam) ---" % config.max_level)
	var melee_order: Array[StringName] = [&"combat_knife", &"crowbar", &"machete", &"spiked_bat", &"fire_axe"]
	for mwid: StringName in melee_order:
		var mw: MeleeWeaponData = melee_map.get(mwid, null) as MeleeWeaponData
		if mw == null:
			continue

		var lv1_hits: int = ceili(common.max_hp / mw.damage)
		var lv1_exp: float = _expected_hits_with_ik(lv1_hits, mw.instant_kill_chance)
		var lv1_ttk: float = float(lv1_hits - 1) * mw.cooldown
		var lv1_z_per_bar: float = config.base_max_stamina / (float(lv1_hits) * mw.stamina_cost)

		var end_dmg: float = mw.damage * 1.45
		var end_cd: float = maxf(0.18, mw.cooldown / 1.25)
		var end_stam: float = mw.stamina_cost * 0.75
		var end_c_hits: int = ceili(end_c_hp / end_dmg)
		var end_t_hits: int = ceili(end_t_hp / end_dmg)
		var end_dps: float = end_dmg / end_cd
		var end_z_per_bar: float = 185.0 / maxf(1.0, float(end_c_hits) * end_stam)

		print("    %-19s | Lv1: %2.0fd %dg (%.2f c/IK %.0f%%) %.2fs TTK %.1f z/barra | Lv%d: %3.0fd %.2fs cd | Comun:%dg Tanque:%dg | DPS=%.0f | %.1f z/barra" % [
			mw.display_name,
			mw.damage, lv1_hits, lv1_exp, mw.instant_kill_chance * 100.0, lv1_ttk, lv1_z_per_bar,
			config.max_level,
			end_dmg, end_cd, end_c_hits, end_t_hits, end_dps, end_z_per_bar
		])


func _sustained_dps(shot_dmg: float, fire_rate: float, mag_size: int, reload_time: float) -> float:
	var mag_f: float = float(maxi(1, mag_size))
	var fire_time: float = mag_f / maxf(0.1, fire_rate)
	return (shot_dmg * mag_f) / maxf(0.05, fire_time + reload_time)


# ==============================================================================
# [5] CURVA CUADRATICA DE XP Y ESCALAMIENTO HIBRIDO (CONFIG-DRIVEN)
# ==============================================================================
func _sim_xp_and_threat_curve(config: ProgressionConfigData, common: ZombieArchetypeData, tank: ZombieArchetypeData) -> void:
	print("\n[5] CURVA DE XP (%d + %d*d + %d*d^2) Y ESCALAMIENTO HIBRIDO (Lv1..Lv%d)" % [
		config.xp_base, config.xp_step_per_level, config.xp_quad_per_level, config.max_level
	])
	var total_xp: int = 0
	for lvl: int in range(1, config.max_level):
		total_xp += config.get_xp_for_level(lvl)

	print("  Lv1->2=%d | Lv%d->%d=%d | Total acumulado Lv%d=%d XP" % [
		config.get_xp_for_level(1),
		config.max_level - 1,
		config.max_level,
		config.get_xp_for_level(config.max_level - 1),
		config.max_level,
		total_xp,
	])

	var est_hours: float = 0.0
	var est_kills: float = 0.0
	var acc_xp: int = 0
	var max_span: float = maxf(1.0, float(config.max_level - 2))
	for lvl: int in range(1, config.max_level):
		var req: int = config.get_xp_for_level(lvl)
		var th: float = _hybrid_threat(config, lvl, lvl)
		var tank_r: float = minf(0.24, 0.07 + 0.12 * th)
		var base_xp: float = float(common.xp_reward) * (1.0 - tank_r) + float(tank.xp_reward) * tank_r
		var eff_xp_kill: float = base_xp * (1.0 + 0.40 * th)
		var pace_kph: float = 85.0 + float(lvl - 1) / max_span * 115.0
		var kills_lvl: float = float(req) / eff_xp_kill
		est_kills += kills_lvl
		est_hours += kills_lvl / pace_kph
		acc_xp += req
		if lvl in [1, 4, 9, 14, 19, 24, config.max_level - 1]:
			print("    Hito Lv %2d | Req=%5d XP | Acum=%6d XP | ~%.0f bajas | ~%.1fh" % [
				lvl + 1, req, acc_xp, est_kills, est_hours
			])

	var stages: Array[Dictionary] = [
		{"label": "Dia 1  Lv 1  (Dia)  ", "day": 1, "lvl": 1, "night": false},
		{"label": "Dia 5  Lv 5  (Dia)  ", "day": 5, "lvl": 5, "night": false},
		{"label": "Dia 12 Lv 15 (Dia)  ", "day": 12, "lvl": 15, "night": false},
		{"label": "Dia 22 Lv %d (Dia)  " % config.max_level, "day": 22, "lvl": config.max_level, "night": false},
		{"label": "Dia 25 Lv %d (Noche)" % config.max_level, "day": 25, "lvl": config.max_level, "night": true},
	]
	print("\n  Proyeccion de amenaza por etapa:")
	for st: Dictionary in stages:
		var s: Dictionary = _enemy_scaling(config, int(st["day"]), int(st["lvl"]), bool(st["night"]))
		var c_hp: float = common.max_hp * float(s["hp_mult"])
		var c_dmg: float = common.attack_damage * float(s["dmg_mult"])
		var t_hp: float = tank.max_hp * float(s["hp_mult"])
		var t_dmg: float = tank.attack_damage * float(s["dmg_mult"])
		print("    %s | amenaza=%.2f | Comun=%.0f HP (%.1f dmg, x%.2f spd) | Tanque(%.0f%%)=%.0f HP (%.1f dmg)" % [
			str(st["label"]), float(s["threat"]), c_hp, c_dmg, float(s["spd_mult"]),
			float(s["tank_ratio"]) * 100.0, t_hp, t_dmg
		])


func _hybrid_threat(config: ProgressionConfigData, day: int, player_lvl: int) -> float:
	var eff_d: float = float(maxi(0, day - 1))
	var eff_l: float = float(maxi(0, player_lvl - 1))
	var t_day: float = (eff_d / (eff_d + 14.0)) * 1.45
	var t_lvl: float = eff_l / maxf(1.0, float(config.max_level - 1))
	return 0.50 * t_day + 0.50 * t_lvl


func _enemy_scaling(config: ProgressionConfigData, day: int, player_lvl: int, is_night: bool) -> Dictionary:
	var threat: float = _hybrid_threat(config, day, player_lvl)
	var night_hp: float = 1.12 if is_night else 1.0
	var night_dmg: float = 1.15 if is_night else 1.0
	var night_spd: float = 1.08 if is_night else 1.0
	return {
		"threat": threat,
		"hp_mult": (1.0 + 1.85 * pow(threat, 1.15)) * night_hp,
		"dmg_mult": (1.0 + 1.15 * pow(threat, 1.05)) * night_dmg,
		"spd_mult": minf(1.28, (1.0 + 0.16 * threat) * night_spd),
		"tank_ratio": minf(0.24, 0.07 + 0.12 * threat),
	}


func _expected_hits_with_ik(max_hits: int, ik_chance: float) -> float:
	if ik_chance <= 0.0:
		return float(max_hits)
	var exp_val: float = 0.0
	var surv: float = 1.0
	for k: int in range(1, max_hits + 1):
		if k == max_hits:
			exp_val += float(k) * surv
		else:
			exp_val += float(k) * surv * ik_chance
			surv *= (1.0 - ik_chance)
	return exp_val
