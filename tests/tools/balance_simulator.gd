extends SceneTree

## Simulador independiente de balance y calibración (solo lectura sobre .tres y lógica de producción).
## Modela tanto el estado actual en `.tres` (vía GameDataCatalog + EffectiveStatsCalculator)
## como el modelo propuesto de progresión (tiradas 3..20, nodos comunes en puntos efectivos,
## nuevas estadísticas por clase de arma, sustitución de Construcción por Logística, y medicina pura).
##
## Uso headless en Godot:
##   godot --headless --script res://tests/tools/balance_simulator.gd

const ROLL_SAMPLES: int = 25000

## Tiradas de prueba para comparar escenarios mínimo / medio / alto / máximo
const ROLL_SCENARIOS: Array[Dictionary] = [
	{"label": "Peor (5) ", "roll": 5},
	{"label": "Media(11)", "roll": 11},
	{"label": "Alta (16)", "roll": 16},
	{"label": "Max  (20)", "roll": 20},
]

## Parámetros propuestos de tiradas 3..20 y puntos efectivos (para calibrar antes de tocar .tres)
const PROP_BASE_HP: float = 110.0
const PROP_HP_PER_EFF_PT: float = 4.5
const PROP_BASE_STAM: float = 105.0
const PROP_STAM_PER_EFF_PT: float = 4.5
const PROP_BASE_REGEN: float = 24.0
const PROP_REGEN_PER_EFF_PT: float = 1.0
const PROP_MOB_PER_EFF_PT: float = 0.03
const PROP_DODGE_PER_EFF_PT: float = 0.035
const PROP_CARRY_THRESHOLD_1: int = 13
const PROP_CARRY_THRESHOLD_2: int = 18

const PROP_STAT_HP_PER_LVL: float = 0.055
const PROP_STAT_STAM_PER_LVL: float = 0.055
const PROP_STAT_REGEN_PER_LVL: float = 0.06
const PROP_STAT_MOB_PER_LVL: float = 0.025
const PROP_STAT_DODGE_PER_LVL: float = 0.035
const PROP_STAT_DR_PER_LVL: float = 0.045
const PROP_STAT_MAX_POINTS: int = 10

const PROP_HEADSHOT_MULT: float = 2.60
const PROP_COMPANION_RANGED_SCALE: float = 0.85
const PROP_COMPANION_MIN_RANGED_CD: float = 0.18
const PROP_COMPANION_MIN_MELEE_CD: float = 0.15

const PROP_XP_BASE: int = 260
const PROP_XP_STEP: int = 180
const PROP_XP_QUAD: int = 42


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
	print(" SIMULADOR DE BALANCE - CALIBRACION INTEGRAL (Stats + Tiradas + Arbol + Armas)")
	print("========================================================================================")

	_sim_dice_rolls_and_effective_points(config)
	_sim_current_production_audit(config, skill_tree)
	_sim_proposed_archetypes_matrix(common, tank)
	_sim_all_weapons_calibration(melee_map, ranged_map, common, tank)
	_sim_xp_and_threat_curve(config, common, tank)

	print("========================================================================================")
	quit(0)


# ==============================================================================
# [1] TIRADAS INICIALES (4d6 vs 3..20 CON RAREZA) + PUNTOS EFECTIVOS
# ==============================================================================
func _sim_dice_rolls_and_effective_points(config: ProgressionConfigData) -> void:
	print("\n[1] TIRADA INICIAL Y ESCALA DE PUNTOS EFECTIVOS (N = %d personajes)" % ROLL_SAMPLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612

	var cur_stats: Dictionary = _sample_roll_distribution(rng, false)
	var prop_stats: Dictionary = _sample_roll_distribution(rng, true)

	print("  Actual (4d6 drop lowest, 3..18): media=%.2f | P(>=15)=%.1f%% | P(>=18)=%.2f%% | P(Total>=75)=%.1f%%" % [
		float(cur_stats["mean"]),
		float(cur_stats["p15"]),
		float(cur_stats["p18"]),
		float(cur_stats["t75"]),
	])
	print("  Propuesta (3d6 + overdrive, 3..20): media=%.2f | P(>=15)=%.1f%% | P(>=18)=%.2f%% | P(20)=%.2f%% | P(Total>=75)=%.1f%% | P(Total>=85)=%.2f%%" % [
		float(prop_stats["mean"]),
		float(prop_stats["p15"]),
		float(prop_stats["p18"]),
		float(prop_stats["p20"]),
		float(prop_stats["t75"]),
		float(prop_stats["t85"]),
	])

	print("\n  Comparativa Nivel 1 (sin gastar puntos de nivel) -> Impacto por tirada + bono +2 pts del arbol:")
	for sc: Dictionary in ROLL_SCENARIOS:
		var r: int = int(sc["roll"])
		var cur_hp: float = config.base_max_hp + float(mini(r, 18) - config.stat_roll_neutral) * config.hp_per_roll_point
		var cur_stam: float = config.base_max_stamina + float(mini(r, 18) - config.stat_roll_neutral) * config.stamina_per_roll_point
		var prop_hp: float = PROP_BASE_HP + float(r - 10) * PROP_HP_PER_EFF_PT
		var prop_stam: float = PROP_BASE_STAM + float(r - 10) * PROP_STAM_PER_EFF_PT
		var prop_mob: float = 1.0 + float(r - 10) * PROP_MOB_PER_EFF_PT
		var prop_hp_tree2: float = PROP_BASE_HP + float((r + 2) - 10) * PROP_HP_PER_EFF_PT
		print("    %s | Actual Lv1: HP %3.0f, Stam %3.0f | Propuesta Lv1: HP %3.0f, Stam %3.0f, Mob x%.2f | (+2 pts arbol -> HP %3.0f)" % [
			str(sc["label"]), cur_hp, cur_stam, prop_hp, prop_stam, prop_mob, prop_hp_tree2
		])


func _sample_roll_distribution(rng: RandomNumberGenerator, proposed: bool) -> Dictionary:
	var sum_vals: float = 0.0
	var count_vals: int = 0
	var c15: int = 0
	var c18: int = 0
	var c20: int = 0
	var t75: int = 0
	var t85: int = 0

	for _i: int in ROLL_SAMPLES:
		var total: int = 0
		for _s: int in 6:
			var val: int = _roll_proposed_stat(rng) if proposed else StatDefinitionData.roll_4d6_drop_lowest(rng)
			sum_vals += float(val)
			count_vals += 1
			total += val
			if val >= 15:
				c15 += 1
			if val >= 18:
				c18 += 1
			if val >= 20:
				c20 += 1
		if total >= 75:
			t75 += 1
		if total >= 85:
			t85 += 1

	var cf: float = maxf(1.0, float(count_vals))
	var sf: float = maxf(1.0, float(ROLL_SAMPLES))
	return {
		"mean": sum_vals / cf,
		"p15": float(c15) / cf * 100.0,
		"p18": float(c18) / cf * 100.0,
		"p20": float(c20) / cf * 100.0,
		"t75": float(t75) / sf * 100.0,
		"t85": float(t85) / sf * 100.0,
	}


func _roll_proposed_stat(rng: RandomNumberGenerator) -> int:
	var s: int = rng.randi_range(1, 6) + rng.randi_range(1, 6) + rng.randi_range(1, 6)
	if s >= 15 and rng.randf() < 0.30:
		s += 1
		if s >= 17 and rng.randf() < 0.25:
			s += 1
			if s >= 19 and rng.randf() < 0.20:
				s += 1
	return clampi(s, 3, 20)


# ==============================================================================
# [2] AUDITORIA DEL ARBOL Y STATS REALES DE PRODUCCION (.tres actuales)
# ==============================================================================
func _sim_current_production_audit(config: ProgressionConfigData, skill_tree: SkillTreeData) -> void:
	print("\n[2] AUDITORIA DE PRODUCCION ACTUAL (.tres + EffectiveStatsCalculator + SkillTreeGraphLogic)")
	if skill_tree == null:
		print("  [ERROR] No se pudo cargar shared_skill_tree.tres")
		return

	var total_nodes: int = skill_tree.nodes.size()
	var mech_nodes: int = 0
	var neg_stam_nodes: Array[String] = []
	for node: SkillNodeData in skill_tree.nodes:
		if node == null:
			continue
		if node.bonuses_per_rank.has("build_speed_mult") or node.bonuses_per_rank.has("repair_efficiency_mult") or node.bonuses_per_rank.has("improved_constructions_mult"):
			mech_nodes += 1
		if node.bonuses_per_rank.has("melee_stamina_cost_mult") and float(node.bonuses_per_rank["melee_stamina_cost_mult"]) < 0.0:
			neg_stam_nodes.append(String(node.skill_id))

	print("  Nodos totales: %d | Nodos de construccion/mecanico a reemplazar: %d | Signo invertido melee_stamina: %s" % [
		total_nodes, mech_nodes, (", ".join(neg_stam_nodes) if not neg_stam_nodes.is_empty() else "ninguno")
	])

	# Verificar cuántos pasos cuesta hoy saltar desde start_soldier a especializaciones de otras armas
	var targets: Array[StringName] = [&"soldier_a1", &"sniper_a1", &"hunter_a1", &"raider_a1", &"breacher_a1", &"gunslinger_a1"]
	var dists: Array[String] = []
	for tgt: StringName in targets:
		var d: int = _bfs_distance(skill_tree, &"start_soldier", tgt)
		dists.append("%s=%d" % [String(tgt), d])
	print("  Distancia actual en grafo desde start_soldier hasta rama arma: %s" % " | ".join(dists))

	# Simulación real de build Lv 25 con las clases reales actuales (Soldado con tirada media=12)
	var rolled: Dictionary = {}
	for sid: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		rolled[sid] = 12
	var stat_logic := StatUpgradeLogic.new(config, rolled)
	var xp_logic := XpLevelLogic.new(config)
	for _lvl: int in range(1, config.max_level):
		xp_logic.add_xp(config.get_xp_for_level(xp_logic.level))
	var graph := SkillTreeGraphLogic.new(skill_tree)

	var soldier_path: Array[StringName] = [
		&"start_soldier", &"soldier_r1", &"soldier_r2", &"soldier_hub",
		&"soldier_a1", &"soldier_a2", &"soldier_a3", &"soldier_an", &"soldier_ka",
		&"soldier_l1", &"soldier_l2", &"soldier_l3", &"hex2_5", &"hex2_0",
		&"zone_dist_1", &"zone_dist_2", &"zone_dist_a1", &"zone_dist_a2", &"zone_dist_a3", &"zone_dist_an", &"zone_dist_ka",
		&"soldier_b1", &"soldier_b2", &"soldier_b3", &"soldier_bn"
	]
	for sk: StringName in soldier_path:
		graph.invest(sk, xp_logic)
	for sid: StringName in [StatDefinitionData.STAT_MAX_HP, StatDefinitionData.STAT_DAMAGE_REDUCTION, StatDefinitionData.STAT_MAX_STAMINA, StatDefinitionData.STAT_MOBILITY, StatDefinitionData.STAT_DODGE_COOLDOWN]:
		while stat_logic.can_invest(sid, xp_logic.available_stat_points):
			stat_logic.invest(sid, xp_logic)

	var eff: Dictionary = EffectiveStatsCalculator.compute(config, stat_logic, graph, {})
	var rifle_dmg_mult: float = float((eff["ranged_category_damage_mult"] as Dictionary).get(RangedWeaponData.WeaponCategory.ASSAULT_RIFLE, 1.0))
	var dr: float = float(eff["damage_reduction"])
	var hp: float = float(eff["max_hp"])
	print("  Build real ACTUAL Lv25 (Soldado, roll 12, %d/%d pts usados): HP=%.0f | DR=%.0f%% | EHP=%.0f | RifleDmg x%.2f | Pierce=%d" % [
		25 - xp_logic.available_skill_points,
		50 - xp_logic.available_stat_points,
		hp, dr * 100.0, hp / maxf(0.1, 1.0 - dr),
		rifle_dmg_mult, int(eff.get("ranged_pierce_count", 0))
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
# [3] MATRIZ DEL MODELO PROPUESTO: TIRADAS x PUNTOS DE NIVEL x ARBOL (COMUN = PTS)
# ==============================================================================
func _sim_proposed_archetypes_matrix(common: ZombieArchetypeData, tank: ZombieArchetypeData) -> void:
	print("\n[3] MODELO PROPUESTO: TIRADAS (5/11/16/20) x PUNTOS NIVEL (2/nv) x ARBOL (1/nv, nodos comunes = pts)")
	print("    * Nota: 'Puntos efectivos' = Tirada inicial + pts ganados en nodos comunes del arbol (pueden pasar de 20).")

	var archetypes: Array[Dictionary] = [
		{
			"name": "Especialista Rifle + Logistica (Lv25)",
			"stat_lvls": {"hp": 10, "dr": 10, "stam": 10, "regen": 8, "mob": 6, "dodge": 3, "carry": 3},
			"tree_pts": {"hp": 4, "stam": 3, "regen": 2, "mob": 2, "dodge": 2, "carry": 4, "dr_pct": 0.04},
			"dmg_mult": 1.45,
		},
		{
			"name": "Breacher Escopeta + Resistencia/Melee (Lv25)",
			"stat_lvls": {"hp": 10, "dr": 10, "stam": 10, "regen": 6, "mob": 4, "dodge": 4, "carry": 6},
			"tree_pts": {"hp": 6, "stam": 4, "regen": 2, "mob": 1, "dodge": 1, "carry": 3, "dr_pct": 0.08},
			"dmg_mult": 1.40,
		},
		{
			"name": "Sniper / Ballesta + Medico/Movilidad (Lv25)",
			"stat_lvls": {"hp": 8, "dr": 6, "stam": 10, "regen": 10, "mob": 8, "dodge": 8, "carry": 0},
			"tree_pts": {"hp": 2, "stam": 4, "regen": 5, "mob": 5, "dodge": 5, "carry": 1, "dr_pct": 0.00},
			"dmg_mult": 1.50,
		},
	]

	var endgame_scaling: Dictionary = _enemy_scaling(20, 25, false)
	var c_dmg_end: float = common.attack_damage * float(endgame_scaling["dmg_mult"])
	var t_dmg_end: float = tank.attack_damage * float(endgame_scaling["dmg_mult"])

	for arch: Dictionary in archetypes:
		print("\n  Arquetipo: %s (Dano arma x%.2f)" % [str(arch["name"]), float(arch["dmg_mult"])])
		for sc: Dictionary in ROLL_SCENARIOS:
			var r: int = int(sc["roll"])
			var eff_stats: Dictionary = _compute_proposed_survivor_stats(r, arch["stat_lvls"] as Dictionary, arch["tree_pts"] as Dictionary)
			var hp: float = float(eff_stats["max_hp"])
			var dr: float = float(eff_stats["dr"])
			var ehp: float = float(eff_stats["ehp"])
			var hits_common: int = ceili(ehp / c_dmg_end)
			var hits_tank: int = ceili(ehp / t_dmg_end)
			print("    %s -> HP %3.0f | DR %2.0f%% | EHP %4.0f | Stam %3.0f (+%.1f/s) | Mob x%.2f | Dodge %.2fs | Filas %d | Aguanta %dc / %dT" % [
				str(sc["label"]),
				hp, dr * 100.0, ehp,
				float(eff_stats["max_stamina"]), float(eff_stats["stamina_regen"]),
				float(eff_stats["mobility_mult"]), float(eff_stats["dodge_cooldown"]),
				int(eff_stats["carry_rows"]), hits_common, hits_tank
			])


func _compute_proposed_survivor_stats(roll: int, stat_lvls: Dictionary, tree_pts: Dictionary) -> Dictionary:
	var eff_hp: int = roll + int(tree_pts.get("hp", 0))
	var eff_stam: int = roll + int(tree_pts.get("stam", 0))
	var eff_regen: int = roll + int(tree_pts.get("regen", 0))
	var eff_mob: int = roll + int(tree_pts.get("mob", 0))
	var eff_dodge: int = roll + int(tree_pts.get("dodge", 0))
	var eff_carry: int = roll + int(tree_pts.get("carry", 0))

	var hp_base: float = PROP_BASE_HP + float(eff_hp - 10) * PROP_HP_PER_EFF_PT
	var stam_base: float = PROP_BASE_STAM + float(eff_stam - 10) * PROP_STAM_PER_EFF_PT
	var regen_base: float = PROP_BASE_REGEN + float(eff_regen - 10) * PROP_REGEN_PER_EFF_PT

	var max_hp: float = hp_base * (1.0 + float(int(stat_lvls.get("hp", 0))) * PROP_STAT_HP_PER_LVL)
	var max_stamina: float = stam_base * (1.0 + float(int(stat_lvls.get("stam", 0))) * PROP_STAT_STAM_PER_LVL)
	var stamina_regen: float = regen_base * (1.0 + float(int(stat_lvls.get("regen", 0))) * PROP_STAT_REGEN_PER_LVL)

	var mob_base: float = 1.0 + float(eff_mob - 10) * PROP_MOB_PER_EFF_PT
	var mobility_mult: float = clampf(mob_base * (1.0 + float(int(stat_lvls.get("mob", 0))) * PROP_STAT_MOB_PER_LVL), 0.55, 2.05)

	var dodge_factor: float = maxf(0.5, 1.0 + float(eff_dodge - 10) * PROP_DODGE_PER_EFF_PT)
	var dodge_cd: float = clampf((2.40 / dodge_factor) * (1.0 - float(int(stat_lvls.get("dodge", 0))) * PROP_STAT_DODGE_PER_LVL), 0.60, 4.0)

	var dr_lvl: int = int(stat_lvls.get("dr", 0))
	var stat_dr: float = 1.0 - pow(1.0 - PROP_STAT_DR_PER_LVL, float(dr_lvl))
	var total_dr: float = clampf(stat_dr + float(tree_pts.get("dr_pct", 0.0)), 0.0, 0.70)

	var carry_roll_rows: int = (1 if eff_carry >= PROP_CARRY_THRESHOLD_1 else 0) + (1 if eff_carry >= PROP_CARRY_THRESHOLD_2 else 0)
	var carry_lvl_rows: int = int(stat_lvls.get("carry", 0)) / 3
	var carry_rows: int = clampi(4 + carry_roll_rows + carry_lvl_rows, 4, 13)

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
	melee_map: Dictionary,
	ranged_map: Dictionary,
	common: ZombieArchetypeData,
	tank: ZombieArchetypeData
) -> void:
	print("\n[4] TABLA COMPLETA DE ARMAS (Lv1 Base vs Lv25 Especializado c/ Stats Nuevos)")
	var end_s: Dictionary = _enemy_scaling(20, 25, false)
	var end_c_hp: float = common.max_hp * float(end_s["hp_mult"])
	var end_t_hp: float = tank.max_hp * float(end_s["hp_mult"])

	print("  Zombi Comun: Lv1=%.0f HP | Lv25/Dia20=%.0f HP | Tanque: Lv1=%.0f HP | Lv25/Dia20=%.0f HP" % [
		common.max_hp, end_c_hp, tank.max_hp, end_t_hp
	])

	# Perfil de especialización propuesto al Lv25 para cada categoría de arma a distancia
	var ranged_specs: Dictionary = {
		&"pistol": {"dmg": 1.35, "rof": 1.15, "mag": 1.25, "reload": 1.35, "hs": 1.25, "pellets": 0, "range": 1.10, "pierce": 0},
		&"smg": {"dmg": 1.35, "rof": 1.25, "mag": 1.40, "reload": 1.30, "hs": 1.10, "pellets": 0, "range": 1.10, "pierce": 0},
		&"assault_rifle": {"dmg": 1.45, "rof": 1.18, "mag": 1.30, "reload": 1.30, "hs": 1.15, "pellets": 0, "range": 1.15, "pierce": 2},
		&"shotgun": {"dmg": 1.35, "rof": 1.12, "mag": 1.25, "reload": 1.35, "hs": 1.10, "pellets": 3, "range": 1.35, "pierce": 0},
		&"sniper": {"dmg": 1.45, "rof": 1.10, "mag": 1.20, "reload": 1.25, "hs": 1.35, "pellets": 0, "range": 1.30, "pierce": 3},
		&"crossbow": {"dmg": 1.45, "rof": 1.00, "mag": 1.00, "reload": 1.45, "hs": 1.30, "pellets": 0, "range": 1.25, "pierce": 1},
	}

	print("\n  --- ARMAS A DISTANCIA (6 categorias) ---")
	var ranged_order: Array[StringName] = [&"pistol", &"smg", &"assault_rifle", &"shotgun", &"sniper", &"crossbow"]
	for wid: StringName in ranged_order:
		var rw: RangedWeaponData = ranged_map.get(wid, null) as RangedWeaponData
		if rw == null:
			continue
		var sp: Dictionary = ranged_specs.get(wid, {}) as Dictionary

		# Lv 1 Base
		var base_shot: float = rw.damage * float(rw.pellets)
		var base_hs: float = base_shot * ZombieDamageLogic.HEADSHOT_DAMAGE_MULT
		var base_dps_sust: float = _sustained_dps(base_shot, rw.fire_rate, rw.magazine_size, rw.reload_time)
		var base_c_b: int = ceili(common.max_hp / base_shot)
		var base_c_h: int = ceili(common.max_hp / base_hs)

		# Lv 25 Especializado
		var eff_pellets: int = rw.pellets + int(sp.get("pellets", 0))
		var eff_shot: float = rw.damage * float(sp.get("dmg", 1.0)) * float(eff_pellets)
		var eff_rof: float = rw.fire_rate * float(sp.get("rof", 1.0))
		var eff_mag: int = maxi(1, int(roundf(float(rw.magazine_size) * float(sp.get("mag", 1.0)))))
		var eff_rel: float = rw.reload_time / float(sp.get("reload", 1.0))
		var eff_hs_mult: float = PROP_HEADSHOT_MULT * float(sp.get("hs", 1.0))
		var eff_hs: float = eff_shot * eff_hs_mult
		var eff_dps_sust: float = _sustained_dps(eff_shot, eff_rof, eff_mag, eff_rel)
		var pierce_n: int = int(sp.get("pierce", 0))
		var pierce_dps: float = eff_dps_sust * float(1 + pierce_n)

		var end_c_b: int = ceili(end_c_hp / eff_shot)
		var end_c_h: int = ceili(end_c_hp / eff_hs)
		var end_t_b: int = ceili(end_t_hp / eff_shot)
		var end_t_h: int = ceili(end_t_hp / eff_hs)

		# Acompañante con misma arma (0.85x dmg, min 0.18s cd)
		var comp_rof: float = minf(eff_rof, 1.0 / PROP_COMPANION_MIN_RANGED_CD)
		var comp_dps: float = _sustained_dps(eff_shot * PROP_COMPANION_RANGED_SCALE, comp_rof, eff_mag, eff_rel)

		print("    %-19s | Lv1: %3.0fd (%db/%dh, %.0f DPS) | Lv25: %3.0fd x%d mag=%d rel=%.2fs rng=%.0fm | Comun:%db/%dh Tanque:%db/%dh | DPS=%.0f (Piercing x%d=%.0f) | Comp=%.0f DPS" % [
			rw.display_name,
			base_shot, base_c_b, base_c_h, base_dps_sust,
			eff_shot, eff_pellets, eff_mag, eff_rel, rw.max_range * float(sp.get("range", 1.0)),
			end_c_b, end_c_h, end_t_b, end_t_h,
			eff_dps_sust, 1 + pierce_n, pierce_dps, comp_dps
		])

	print("\n  --- ARMAS CUERPO A CUERPO (5 armas, con Lv25 +45% dmg / +25% vel / -25% stam) ---")
	var melee_order: Array[StringName] = [&"combat_knife", &"crowbar", &"machete", &"spiked_bat", &"fire_axe"]
	for mwid: StringName in melee_order:
		var mw: MeleeWeaponData = melee_map.get(mwid, null) as MeleeWeaponData
		if mw == null:
			continue

		var lv1_hits: int = ceili(common.max_hp / mw.damage)
		var lv1_exp: float = _expected_hits_with_ik(lv1_hits, mw.instant_kill_chance)
		var lv1_ttk: float = float(lv1_hits - 1) * mw.cooldown
		var lv1_z_per_bar: float = 105.0 / (float(lv1_hits) * mw.stamina_cost)

		var lv25_dmg: float = mw.damage * 1.45
		var lv25_cd: float = maxf(0.18, mw.cooldown / 1.25)
		var lv25_stam: float = mw.stamina_cost * 0.75
		var lv25_c_hits: int = ceili(end_c_hp / lv25_dmg)
		var lv25_t_hits: int = ceili(end_t_hp / lv25_dmg)
		var lv25_dps: float = lv25_dmg / lv25_cd
		var lv25_z_per_bar: float = 185.0 / maxf(1.0, float(lv25_c_hits) * lv25_stam)

		print("    %-19s | Lv1: %2.0fd %dg (%.2f c/IK %.0f%%) %.2fs TTK %.1f z/barra | Lv25: %3.0fd %.2fs cd | Comun:%dg Tanque:%dg | DPS=%.0f | %.1f z/barra" % [
			mw.display_name,
			mw.damage, lv1_hits, lv1_exp, mw.instant_kill_chance * 100.0, lv1_ttk, lv1_z_per_bar,
			lv25_dmg, lv25_cd, lv25_c_hits, lv25_t_hits, lv25_dps, lv25_z_per_bar
		])


func _sustained_dps(shot_dmg: float, fire_rate: float, mag_size: int, reload_time: float) -> float:
	var mag_f: float = float(maxi(1, mag_size))
	var fire_time: float = mag_f / maxf(0.1, fire_rate)
	return (shot_dmg * mag_f) / maxf(0.05, fire_time + reload_time)


# ==============================================================================
# [5] CURVA DE XP Y ESCALAMIENTO HIBRIDO (DIA + NIVEL + NOCHE)
# ==============================================================================
func _sim_xp_and_threat_curve(config: ProgressionConfigData, common: ZombieArchetypeData, tank: ZombieArchetypeData) -> void:
	print("\n[5] CURVA DE XP Y ESCALAMIENTO HIBRIDO (Dia + Nivel + Noche)")
	var cur_total: int = 0
	var prop_total: int = 0
	var avg_base_xp: float = float(common.xp_reward) * 0.93 + float(tank.xp_reward) * 0.07

	for lvl: int in range(1, config.max_level):
		cur_total += config.get_xp_for_level(lvl)
		prop_total += _get_proposed_xp_for_level(lvl)

	print("  XP Actual (100 + 40*d)             : Lv1->2=%d | Lv24->25=%d | Total=%d (~%.0f bajas)" % [
		config.get_xp_for_level(1), config.get_xp_for_level(config.max_level - 1), cur_total, float(cur_total) / avg_base_xp
	])
	print("  XP Propuesta (260 + 180*d + 42*d^2): Lv1->2=%d | Lv24->25=%d | Total=%d" % [
		_get_proposed_xp_for_level(1), _get_proposed_xp_for_level(config.max_level - 1), prop_total
	])

	var est_hours: float = 0.0
	var est_kills: float = 0.0
	var acc_xp: int = 0
	for lvl: int in range(1, config.max_level):
		var req: int = _get_proposed_xp_for_level(lvl)
		var th: float = _hybrid_threat(lvl, lvl)
		var tank_r: float = minf(0.24, 0.07 + 0.12 * th)
		var base_xp: float = float(common.xp_reward) * (1.0 - tank_r) + float(tank.xp_reward) * tank_r
		var eff_xp_kill: float = base_xp * (1.0 + 0.40 * th)
		var pace_kph: float = 85.0 + float(lvl - 1) / 23.0 * 115.0
		var kills_lvl: float = float(req) / eff_xp_kill
		est_kills += kills_lvl
		est_hours += kills_lvl / pace_kph
		acc_xp += req
		if lvl in [1, 4, 9, 14, 19, 24]:
			print("    Hito Lv %2d | Req=%5d XP | Acum=%6d XP | ~%.0f bajas | ~%.1fh" % [
				lvl + 1, req, acc_xp, est_kills, est_hours
			])

	var stages: Array[Dictionary] = [
		{"label": "Dia 1  Lv 1  (Dia)  ", "day": 1, "lvl": 1, "night": false},
		{"label": "Dia 5  Lv 5  (Dia)  ", "day": 5, "lvl": 5, "night": false},
		{"label": "Dia 10 Lv 12 (Dia)  ", "day": 10, "lvl": 12, "night": false},
		{"label": "Dia 20 Lv 25 (Dia)  ", "day": 20, "lvl": 25, "night": false},
		{"label": "Dia 25 Lv 25 (Noche)", "day": 25, "lvl": 25, "night": true},
	]
	print("\n  Proyeccion de amenaza por etapa:")
	for st: Dictionary in stages:
		var s: Dictionary = _enemy_scaling(int(st["day"]), int(st["lvl"]), bool(st["night"]))
		var c_hp: float = common.max_hp * float(s["hp_mult"])
		var c_dmg: float = common.attack_damage * float(s["dmg_mult"])
		var t_hp: float = tank.max_hp * float(s["hp_mult"])
		var t_dmg: float = tank.attack_damage * float(s["dmg_mult"])
		print("    %s | amenaza=%.2f | Comun=%.0f HP (%.1f dmg, x%.2f spd) | Tanque(%.0f%%)=%.0f HP (%.1f dmg)" % [
			str(st["label"]), float(s["threat"]), c_hp, c_dmg, float(s["spd_mult"]),
			float(s["tank_ratio"]) * 100.0, t_hp, t_dmg
		])


func _get_proposed_xp_for_level(p_level: int) -> int:
	var d: int = maxi(0, p_level - 1)
	return PROP_XP_BASE + PROP_XP_STEP * d + PROP_XP_QUAD * d * d


func _hybrid_threat(day: int, player_lvl: int) -> float:
	var eff_d: float = float(maxi(0, day - 1))
	var eff_l: float = float(maxi(0, player_lvl - 1))
	var t_day: float = (eff_d / (eff_d + 14.0)) * 1.45
	var t_lvl: float = eff_l / 24.0
	return 0.50 * t_day + 0.50 * t_lvl


func _enemy_scaling(day: int, player_lvl: int, is_night: bool) -> Dictionary:
	var threat: float = _hybrid_threat(day, player_lvl)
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
