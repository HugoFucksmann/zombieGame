extends SceneTree

## Simulador independiente de balance y calibración (solo lectura sobre .tres y lógica de producción).
## Lee parámetros directamente de ProgressionConfigData, SkillTreeData y catálogos en `data/`
## para auditar tiradas (2d4+5 + overdrive), progresión Lv1..Lv30, árbol de 318 nodos,
## armas (12 especializaciones A/B *_ka/*_kb en 6 categorías de rango + 5 melee) y curva de XP sin hardcodes locales.
##
## Uso headless en Godot:
##   godot --headless --script res://tests/tools/balance_simulator.gd

const ROLL_SAMPLES: int = 25000
const HEADSHOT_BASE_MULT: float = MutantDamageLogic.HEADSHOT_DAMAGE_MULT
const COMPANION_RANGED_SCALE: float = 0.85  # igual a CompanionCombatExecutor.COMPANION_RANGED_DAMAGE_SCALE
const COMPANION_MIN_RANGED_CD: float = 0.18


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var config: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var horde_cfg := load("res://data/mutants/horde_config.tres") as MutantHordeConfigData
	if horde_cfg == null:
		horde_cfg = MutantHordeConfigData.new()
	var skill_tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	var melee_map: Dictionary = GameDataCatalog.load_melee_weapon_map()
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var arch_map: Dictionary = GameDataCatalog.load_mutant_archetype_map()
	var common := arch_map.get(&"common", MutantArchetypeData.new()) as MutantArchetypeData
	var crawler := arch_map.get(&"crawler", common) as MutantArchetypeData
	var long_z := arch_map.get(&"long", common) as MutantArchetypeData
	var tank := arch_map.get(&"tank", common) as MutantArchetypeData

	print("========================================================================================")
	print(" SIMULADOR DE BALANCE - FASE 1 (Max Lv %d | Tirada %s [%d..%d])" % [
		config.max_level, config.get_roll_formula_label(), config.stat_roll_min, config.stat_roll_max
	])
	print("========================================================================================")

	_sim_dice_rolls_and_effective_points(config)
	_sim_production_audit(config, skill_tree)
	_sim_archetypes_matrix(config, horde_cfg, skill_tree, common, crawler, long_z, tank)
	_sim_all_weapons_calibration(config, horde_cfg, skill_tree, melee_map, ranged_map, common, crawler, long_z, tank)
	_sim_xp_and_threat_curve(config, horde_cfg, common, crawler, long_z, tank)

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
# HELPERS DE CONSTRUCCION DE BUILDS REALES (.tres)
# ==============================================================================
func _build_sim_character(
	config: ProgressionConfigData,
	skill_tree: SkillTreeData,
	roll: int,
	node_ids: Array[StringName],
	stat_targets: Array[Array]
) -> Dictionary:
	var rolled: Dictionary = {}
	for sid: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		rolled[sid] = roll
	var stat_logic := StatUpgradeLogic.new(config, rolled)
	var xp_logic := XpLevelLogic.new(config)
	for _lvl: int in range(1, config.max_level):
		xp_logic.add_xp(config.get_xp_for_level(xp_logic.level))
	var graph := SkillTreeGraphLogic.new(skill_tree)

	var total_skill_pts: int = xp_logic.available_skill_points
	var total_stat_pts: int = xp_logic.available_stat_points

	for sk: StringName in node_ids:
		if not graph.invest(sk, xp_logic):
			push_warning("[balance_simulator] No se pudo invertir nodo: %s" % String(sk))

	for entry: Array in stat_targets:
		if entry.size() < 2:
			continue
		var stat_id: StringName = entry[0] as StringName
		var target_pts: int = int(entry[1])
		for _p: int in target_pts:
			if not stat_logic.invest(stat_id, xp_logic):
				break

	var eff: Dictionary = EffectiveStatsCalculator.compute(config, stat_logic, graph, {})
	return {
		"eff": eff,
		"spent_skill_pts": total_skill_pts - xp_logic.available_skill_points,
		"total_skill_pts": total_skill_pts,
		"spent_stat_pts": total_stat_pts - xp_logic.available_stat_points,
		"total_stat_pts": total_stat_pts,
	}


func _make_arm_node_path(cls_key: String, mid_idx: int, arm: String) -> Array[StringName]:
	var suffixes: Array[String] = [
		"p1", "d1a", "d1b", "m1",
		"p2", "d2a", "d2b", "d3a", "d3b", "m2",
		"p3", "1", "2", "3", "n",
	]
	var path: Array[StringName] = [
		StringName("start_%s" % cls_key),
		StringName("%s_l1" % cls_key),
		StringName("%s_l2" % cls_key),
		StringName("%s_hub" % cls_key),
		StringName("hex2_mid_%d" % mid_idx),
	]
	for suf: String in suffixes:
		path.append(StringName("%s_%s%s" % [cls_key, arm, suf]))
	path.append(StringName("%s_k%s" % [cls_key, arm]))
	return path


# ==============================================================================
# [3] MATRIZ DE ARQUETIPOS LV MAX: IMPACTO REAL DE TIRADA INICIAL VS PROGRESION
# ==============================================================================
func _sim_archetypes_matrix(
	config: ProgressionConfigData,
	horde_cfg: MutantHordeConfigData,
	skill_tree: SkillTreeData,
	common: MutantArchetypeData,
	crawler: MutantArchetypeData,
	long_z: MutantArchetypeData,
	tank: MutantArchetypeData
) -> void:
	print("\n[3] IMPACTO TIRADA (%d..%d) VS PROGRESION COMPLETA (.tres Lv%d, %d pts stats + %d pts arbol)" % [
		config.stat_roll_min,
		config.stat_roll_max,
		config.max_level,
		config.max_level * config.stat_points_per_level,
		config.max_level * config.skill_points_per_level,
	])
	if skill_tree == null:
		print("  [ERROR] No se pudo cargar shared_skill_tree.tres")
		return

	var soldier_ka_nodes: Array[StringName] = _make_arm_node_path("soldier", 1, "a")
	soldier_ka_nodes.append_array([
		&"soldier_l3", &"hex2_0",
		&"zone_mec_l", &"zone_mec_r", &"zone_mec_a1", &"zone_mec_a2", &"zone_mec_a3", &"zone_mec_an", &"zone_mec_ka",
	])

	var breacher_kb_nodes: Array[StringName] = _make_arm_node_path("breacher", 3, "b")
	breacher_kb_nodes.append_array([
		&"breacher_r1", &"breacher_r2", &"breacher_r3", &"hex2_2",
		&"zone_res_r", &"zone_res_a1", &"zone_res_a2", &"zone_res_an", &"zone_res_ka",
	])

	var sniper_kb_nodes: Array[StringName] = _make_arm_node_path("sniper", 5, "b")
	sniper_kb_nodes.append_array([
		&"zone_dist_l", &"zone_dist_a1", &"zone_dist_r", &"zone_dist_a2", &"zone_dist_a3", &"zone_dist_an", &"zone_dist_ka",
		&"sniper_r1", &"sniper_r2",
	])

	var archetypes: Array[Dictionary] = [
		{
			"name": "Soldado Rifle (Arm A) + Supervivencia/Medicina (NE)",
			"nodes": soldier_ka_nodes,
			"stats": [
				[StatDefinitionData.STAT_MAX_HP, 10],
				[StatDefinitionData.STAT_DAMAGE_REDUCTION, 10],
				[StatDefinitionData.STAT_MAX_STAMINA, 10],
				[StatDefinitionData.STAT_STAMINA_REGEN, 10],
				[StatDefinitionData.STAT_MOBILITY, 10],
				[StatDefinitionData.STAT_DODGE_COOLDOWN, 7],
				[StatDefinitionData.STAT_CARRY_CAPACITY, 3],
			],
		},
		{
			"name": "Breacher Escopeta (Arm B) + Movimiento/Sigilo (SE)",
			"nodes": breacher_kb_nodes,
			"stats": [
				[StatDefinitionData.STAT_MAX_HP, 10],
				[StatDefinitionData.STAT_DAMAGE_REDUCTION, 10],
				[StatDefinitionData.STAT_MAX_STAMINA, 10],
				[StatDefinitionData.STAT_STAMINA_REGEN, 9],
				[StatDefinitionData.STAT_MOBILITY, 6],
				[StatDefinitionData.STAT_DODGE_COOLDOWN, 6],
				[StatDefinitionData.STAT_CARRY_CAPACITY, 9],
			],
		},
		{
			"name": "Sniper (Arm B) + Movimiento/Sigilo (NO)",
			"nodes": sniper_kb_nodes,
			"stats": [
				[StatDefinitionData.STAT_MAX_HP, 10],
				[StatDefinitionData.STAT_DAMAGE_REDUCTION, 8],
				[StatDefinitionData.STAT_MAX_STAMINA, 10],
				[StatDefinitionData.STAT_STAMINA_REGEN, 10],
				[StatDefinitionData.STAT_MOBILITY, 10],
				[StatDefinitionData.STAT_DODGE_COOLDOWN, 10],
				[StatDefinitionData.STAT_CARRY_CAPACITY, 2],
			],
		},
	]

	var endgame_scaling: Dictionary = MutantThreatLogic.compute_scaling(20, config.max_level, config.max_level, false, horde_cfg)
	var dmg_mult: float = float(endgame_scaling["dmg_mult"])
	var c_dmg_end: float = common.attack_damage * dmg_mult
	var cr_dmg_end: float = crawler.attack_damage * dmg_mult
	var l_dmg_end: float = long_z.attack_damage * dmg_mult
	var t_dmg_end: float = tank.attack_damage * dmg_mult

	for arch: Dictionary in archetypes:
		print("\n  Arquetipo: %s" % str(arch["name"]))
		var min_ehp: float = 0.0
		var max_ehp: float = 0.0
		var arch_nodes: Array[StringName] = arch["nodes"] as Array[StringName]
		var arch_stats: Array[Array] = []
		for raw_entry: Variant in (arch["stats"] as Array):
			arch_stats.append(raw_entry as Array)
		for sc: Dictionary in _get_roll_scenarios(config):
			var r: int = int(sc["roll"])
			var built: Dictionary = _build_sim_character(config, skill_tree, r, arch_nodes, arch_stats)
			var eff: Dictionary = built["eff"] as Dictionary
			var hp: float = float(eff["max_hp"])
			var dr: float = float(eff["damage_reduction"])
			var ehp: float = hp / maxf(0.1, 1.0 - dr)
			if r == config.stat_roll_min:
				min_ehp = ehp
			if r == config.stat_roll_max:
				max_ehp = ehp
			var hits_common: int = ceili(ehp / c_dmg_end)
			var hits_crawler: int = ceili(ehp / cr_dmg_end)
			var hits_long: int = ceili(ehp / l_dmg_end)
			var hits_tank: int = ceili(ehp / t_dmg_end)
			print("    %s -> HP %3.0f | DR %2.0f%% | EHP %4.0f | Stam %3.0f (+%.1f/s) | Mob x%.2f | Dodge %.2fs | Filas +%d | Aguanta %dc/%dr/%dl/%dT" % [
				str(sc["label"]),
				hp, dr * 100.0, ehp,
				float(eff["max_stamina"]), float(eff["stamina_regen"]),
				float(eff["mobility_mult"]), float(eff["dodge_cooldown"]),
				int(eff["carry_stat_rows_bonus"]), hits_common, hits_crawler, hits_long, hits_tank
			])
		if min_ehp > 0.0:
			print("    Brecha EHP roll Min->Max al Lv%d: +%.1f%%" % [
				config.max_level, ((max_ehp - min_ehp) / min_ehp) * 100.0
			])


# ==============================================================================
# [4] CALIBRACION COMPLETA DE ARMAS (12 RAMAS A/B EN 6 CATEGORIAS + 5 MELEE)
# ==============================================================================
func _sim_all_weapons_calibration(
	config: ProgressionConfigData,
	horde_cfg: MutantHordeConfigData,
	skill_tree: SkillTreeData,
	melee_map: Dictionary,
	ranged_map: Dictionary,
	common: MutantArchetypeData,
	crawler: MutantArchetypeData,
	long_z: MutantArchetypeData,
	tank: MutantArchetypeData
) -> void:
	print("\n[4] TABLA COMPLETA DE ARMAS (.tres Lv1 Base vs Lv%d Especializado Ramas A/B)" % config.max_level)
	if skill_tree == null:
		print("  [ERROR] No se pudo cargar shared_skill_tree.tres")
		return

	var end_s: Dictionary = MutantThreatLogic.compute_scaling(20, config.max_level, config.max_level, false, horde_cfg)
	var hp_mult: float = float(end_s["hp_mult"])
	var end_c_hp: float = common.max_hp * hp_mult
	var end_cr_hp: float = crawler.max_hp * hp_mult
	var end_l_hp: float = long_z.max_hp * hp_mult
	var end_t_hp: float = tank.max_hp * hp_mult

	print("  Mutados HP Lv1->Dia20/Lv%d | Comun: %.0f->%.0f | Rastrero: %.0f->%.0f | Largo: %.0f->%.0f | Tanque: %.0f->%.0f" % [
		config.max_level,
		common.max_hp, end_c_hp,
		crawler.max_hp, end_cr_hp,
		long_z.max_hp, end_l_hp,
		tank.max_hp, end_t_hp,
	])

	var weapon_branches: Array[Dictionary] = [
		{"wid": &"sniper", "cls": "sniper", "mid_idx": 5},
		{"wid": &"crossbow", "cls": "hunter", "mid_idx": 0},
		{"wid": &"assault_rifle", "cls": "soldier", "mid_idx": 1},
		{"wid": &"smg", "cls": "raider", "mid_idx": 2},
		{"wid": &"shotgun", "cls": "breacher", "mid_idx": 3},
		{"wid": &"pistol", "cls": "gunslinger", "mid_idx": 4},
	]

	print("\n  --- ARMAS A DISTANCIA (6 categorias x Ramas A/B desde .tres, 21 pts c/u) ---")
	for wb: Dictionary in weapon_branches:
		var wid: StringName = wb["wid"] as StringName
		var cls_key: String = str(wb["cls"])
		var mid_idx: int = int(wb["mid_idx"])
		var rw: RangedWeaponData = ranged_map.get(wid, null) as RangedWeaponData
		if rw == null:
			continue

		var base_shot: float = rw.damage * float(rw.pellets)
		var base_hs: float = base_shot * HEADSHOT_BASE_MULT
		var base_dps_sust: float = _sustained_dps(base_shot, rw.fire_rate, rw.magazine_size, rw.reload_time)
		var base_c_b: int = ceili(common.max_hp / base_shot)
		var base_c_h: int = ceili(common.max_hp / base_hs)

		print("\n    [%s] Lv1 Base: %3.0fd x%d (%db/%dh) mag=%d rel=%.2fs rng=%.0fm | %.0f DPS" % [
			rw.display_name, rw.damage, rw.pellets, base_c_b, base_c_h,
			rw.magazine_size, rw.reload_time, rw.max_range, base_dps_sust
		])

		var cat: int = int(rw.category)
		for arm: String in ["a", "b"]:
			var arm_nodes: Array[StringName] = _make_arm_node_path(cls_key, mid_idx, arm)
			var built: Dictionary = _build_sim_character(config, skill_tree, config.stat_roll_neutral, arm_nodes, [])
			var eff: Dictionary = built["eff"] as Dictionary
			var snap := CombatStatsSnapshot.new()
			snap.apply(eff)

			var ks_id: StringName = StringName("%s_k%s" % [cls_key, arm])
			var ks_node: SkillNodeData = skill_tree.find_node(ks_id)
			var ks_name: String = ks_node.display_name if ks_node != null else String(ks_id)

			var eff_pellets: int = maxi(1, rw.pellets + snap.get_pellets_bonus(cat))
			var dmg_mult: float = snap.get_ranged_damage_mult(cat, false)
			var rof_mult: float = snap.get_fire_rate_mult(cat)
			var mag_mult: float = snap.get_magazine_size_mult(cat)
			var rel_mult: float = snap.get_reload_speed_mult(cat)
			var rng_mult: float = snap.get_max_range_mult(cat)
			var hs_scale: float = snap.get_headshot_damage_mult(cat)
			var body_scale: float = snap.get_body_damage_mult(cat)
			var pierce_n: int = snap.get_pierce_count(cat)

			var eff_shot: float = rw.damage * dmg_mult * float(eff_pellets)
			var eff_rof: float = rw.fire_rate * rof_mult
			var eff_mag: int = maxi(1, int(roundf(float(rw.magazine_size) * mag_mult)))
			var eff_rel: float = rw.reload_time / maxf(0.25, rel_mult)
			var eff_hs: float = eff_shot * HEADSHOT_BASE_MULT * hs_scale
			var eff_body: float = eff_shot * body_scale
			var eff_dps_sust: float = _sustained_dps(eff_shot, eff_rof, eff_mag, eff_rel)
			var pierce_dps: float = eff_dps_sust * float(1 + pierce_n)

			var end_c_b: int = ceili(end_c_hp / eff_body)
			var end_c_h: int = ceili(end_c_hp / eff_hs)
			var end_cr_b: int = ceili(end_cr_hp / eff_body)
			var end_cr_h: int = ceili(end_cr_hp / eff_hs)
			var end_l_b: int = ceili(end_l_hp / eff_body)
			var end_l_h: int = ceili(end_l_hp / eff_hs)
			var end_t_b: int = ceili(end_t_hp / eff_body)
			var end_t_h: int = ceili(end_t_hp / eff_hs)

			var comp_rof: float = minf(eff_rof, 1.0 / COMPANION_MIN_RANGED_CD)
			var comp_dps: float = _sustained_dps(eff_shot * COMPANION_RANGED_SCALE, comp_rof, eff_mag, eff_rel)
			var extra: String = _format_tactical_summary(eff, snap, cat)

			print("      Rama %s (%s): %3.0fd x%d mag=%d rel=%.2fs rng=%.0fm | Com:%db/%dh Rast:%db/%dh Larg:%db/%dh Tanq:%db/%dh | DPS=%.0f (Px%d=%.0f) | Comp=%.0f%s" % [
				arm.to_upper(), ks_name,
				eff_shot, eff_pellets, eff_mag, eff_rel, rw.max_range * rng_mult,
				end_c_b, end_c_h, end_cr_b, end_cr_h, end_l_b, end_l_h, end_t_b, end_t_h,
				eff_dps_sust, 1 + pierce_n, pierce_dps, comp_dps,
				"" if extra.is_empty() else " | " + extra
			])

	var melee_nodes: Array[StringName] = [
		&"start_soldier", &"soldier_r1", &"soldier_r2", &"soldier_r3", &"hex2_1",
		&"zone_mel_l", &"zone_mel_a1", &"zone_mel_r", &"zone_mel_a2", &"zone_mel_a3", &"zone_mel_an", &"zone_mel_ka",
	]
	var melee_built: Dictionary = _build_sim_character(config, skill_tree, config.stat_roll_neutral, melee_nodes, [
		[StatDefinitionData.STAT_MAX_STAMINA, config.get_stat_max_points(StatDefinitionData.STAT_MAX_STAMINA)],
	])
	var melee_eff: Dictionary = melee_built["eff"] as Dictionary
	var m_dmg_mult: float = float(melee_eff["melee_damage_mult"])
	var m_spd_mult: float = float(melee_eff["melee_speed_mult"])
	var m_stam_mult: float = float(melee_eff["melee_stamina_cost_mult"])
	var m_ik_bonus: float = float(melee_eff["instant_kill_bonus"])
	var m_max_stam: float = float(melee_eff["max_stamina"])

	print("\n  --- ARMAS CUERPO A CUERPO (5 armas, Lv%d .tres zone_mel_ka: +%.0f%% dmg / +%.0f%% vel / -%.0f%% stam / +%.0f%% IK | Stam=%.0f) ---" % [
		config.max_level,
		(m_dmg_mult - 1.0) * 100.0,
		(m_spd_mult - 1.0) * 100.0,
		(1.0 - m_stam_mult) * 100.0,
		m_ik_bonus * 100.0,
		m_max_stam,
	])
	var melee_order: Array[StringName] = [&"combat_knife", &"crowbar", &"machete", &"spiked_bat", &"fire_axe"]
	for mwid: StringName in melee_order:
		var mw: MeleeWeaponData = melee_map.get(mwid, null) as MeleeWeaponData
		if mw == null:
			continue

		var lv1_hits: int = ceili(common.max_hp / mw.damage)
		var lv1_exp: float = _expected_hits_with_ik(lv1_hits, mw.instant_kill_chance)
		var lv1_ttk: float = float(lv1_hits - 1) * mw.cooldown
		var lv1_z_per_bar: float = config.base_max_stamina / (float(lv1_hits) * mw.stamina_cost)

		var end_dmg: float = mw.damage * m_dmg_mult
		var end_cd: float = MeleeCombatUtils.compute_swing_cooldown(mw.cooldown, m_spd_mult, 0.1)
		var end_stam: float = MeleeCombatUtils.compute_stamina_cost(mw.stamina_cost, m_stam_mult)
		var end_c_hits: int = ceili(end_c_hp / end_dmg)
		var end_cr_hits: int = ceili(end_cr_hp / end_dmg)
		var end_l_hits: int = ceili(end_l_hp / end_dmg)
		var end_t_hits: int = ceili(end_t_hp / end_dmg)
		var end_ik: float = clampf(mw.instant_kill_chance + m_ik_bonus, 0.0, 0.95)
		var end_c_exp: float = _expected_hits_with_ik(end_c_hits, end_ik)
		var end_dps: float = end_dmg / end_cd
		var end_z_per_bar: float = m_max_stam / maxf(1.0, float(end_c_hits) * end_stam)

		print("    %-19s | Lv1: %2.0fd %dg (%.2f c/IK %.0f%%) %.2fs TTK %.1f z/barra | Lv%d: %3.0fd %.2fs cd | Com:%dg(%.2f IK %.0f%%) Rast:%dg Larg:%dg Tanq:%dg | DPS=%.0f | %.1f z/barra" % [
			mw.display_name,
			mw.damage, lv1_hits, lv1_exp, mw.instant_kill_chance * 100.0, lv1_ttk, lv1_z_per_bar,
			config.max_level,
			end_dmg, end_cd, end_c_hits, end_c_exp, end_ik * 100.0, end_cr_hits, end_l_hits, end_t_hits, end_dps, end_z_per_bar
		])


func _format_tactical_summary(eff: Dictionary, snap: CombatStatsSnapshot, cat: int) -> String:
	var tags: Array[String] = []
	var body_mult: float = snap.get_body_damage_mult(cat)
	if not is_equal_approx(body_mult, 1.0):
		tags.append("Cuerpo x%.2f" % body_mult)
	if snap.stationary_damage_mult > 0.0:
		tags.append("Quieto +%.0f%%" % (snap.stationary_damage_mult * 100.0))
	if snap.unalerted_damage_mult > 0.0:
		tags.append("Despr +%.0f%%" % (snap.unalerted_damage_mult * 100.0))
	if snap.full_hp_target_headshot_mult > 0.0:
		tags.append("FullHP-HS +%.0f%%" % (snap.full_hp_target_headshot_mult * 100.0))
	if snap.close_range_damage_mult > 0.0:
		tags.append("CortaDist +%.0f%%" % (snap.close_range_damage_mult * 100.0))
	if snap.point_blank_damage_mult > 0.0:
		tags.append("Quemarr +%.0f%%" % (snap.point_blank_damage_mult * 100.0))
	if snap.low_mag_damage_mult > 0.0:
		tags.append("CargBajo +%.0f%%" % (snap.low_mag_damage_mult * 100.0))
	if snap.post_reload_damage_mult > 0.0:
		tags.append("PostRec +%.0f%% x%d" % [snap.post_reload_damage_mult * 100.0, snap.get_resolved_post_reload_shots()])
	if snap.post_dodge_damage_mult > 0.0:
		tags.append("PostEsq +%.0f%% x%d" % [snap.post_dodge_damage_mult * 100.0, snap.get_resolved_post_dodge_shots()])
	if snap.on_kill_mobility_boost > 0.0:
		tags.append("KillMob +%.0f%%" % (snap.on_kill_mobility_boost * 100.0))
	if snap.noise_mult < 0.99:
		tags.append("Ruido x%.2f" % snap.noise_mult)
	if snap.mobility_mult > 1.01:
		tags.append("Mob x%.2f" % snap.mobility_mult)
	if snap.damage_reduction > 0.005:
		tags.append("DR %.0f%%" % (snap.damage_reduction * 100.0))
	if snap.not_sprinting_dr_pct > 0.0:
		tags.append("QuietDR +%.0f%%" % (snap.not_sprinting_dr_pct * 100.0))
	if snap.sprint_dodge_dr_pct > 0.0:
		tags.append("SprintDR +%.0f%%" % (snap.sprint_dodge_dr_pct * 100.0))
	if snap.melee_incoming_dr_pct > 0.0:
		tags.append("MeleeDR +%.0f%%" % (snap.melee_incoming_dr_pct * 100.0))
	var spread_m: float = snap.get_spread_mult(cat)
	if spread_m < 0.99:
		tags.append("Disp x%.2f" % spread_m)
	if float(eff.get("max_hp", 0.0)) > 115.0:
		tags.append("HP %.0f" % float(eff["max_hp"]))
	return " | ".join(tags)


func _sustained_dps(shot_dmg: float, fire_rate: float, mag_size: int, reload_time: float) -> float:
	var mag_f: float = float(maxi(1, mag_size))
	var fire_time: float = mag_f / maxf(0.1, fire_rate)
	return (shot_dmg * mag_f) / maxf(0.05, fire_time + reload_time)


# ==============================================================================
# [5] CURVA CUADRATICA DE XP Y ESCALAMIENTO HIBRIDO (CONFIG-DRIVEN)
# ==============================================================================
func _sim_xp_and_threat_curve(
	config: ProgressionConfigData,
	horde_cfg: MutantHordeConfigData,
	common: MutantArchetypeData,
	crawler: MutantArchetypeData,
	long_z: MutantArchetypeData,
	tank: MutantArchetypeData
) -> void:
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
		var th: float = MutantThreatLogic.compute_hybrid_threat(lvl, lvl, config.max_level, horde_cfg)
		var danger_tier: int = clampi(1 + int(lvl / 7), 1, 5)
		var ratios: Dictionary = MutantThreatLogic.resolve_archetype_ratios(danger_tier, th, horde_cfg, true, true, true)
		var eff_xp_kill: float = (
			float(common.xp_reward) * float(ratios["common"])
			+ float(crawler.xp_reward) * float(ratios["crawler"])
			+ float(long_z.xp_reward) * float(ratios["long"])
			+ float(tank.xp_reward) * float(ratios["tank"])
		)
		var pace_kph: float = 85.0 + float(lvl - 1) / max_span * 115.0
		var kills_lvl: float = float(req) / maxf(1.0, eff_xp_kill)
		est_kills += kills_lvl
		est_hours += kills_lvl / pace_kph
		acc_xp += req
		if lvl in [1, 4, 9, 14, 19, 24, config.max_level - 1]:
			print("    Hito Lv %2d | Req=%5d XP | Acum=%6d XP | XP/baja=%.1f | ~%.0f bajas | ~%.1fh" % [
				lvl + 1, req, acc_xp, eff_xp_kill, est_kills, est_hours
			])

	var stages: Array[Dictionary] = [
		{"label": "Dia 1  Lv 1  (Dia)  ", "day": 1, "lvl": 1, "night": false, "tier": 1},
		{"label": "Dia 5  Lv 5  (Dia)  ", "day": 5, "lvl": 5, "night": false, "tier": 2},
		{"label": "Dia 12 Lv 15 (Dia)  ", "day": 12, "lvl": 15, "night": false, "tier": 3},
		{"label": "Dia 22 Lv %d (Dia)  " % config.max_level, "day": 22, "lvl": config.max_level, "night": false, "tier": 4},
		{"label": "Dia 25 Lv %d (Noche)" % config.max_level, "day": 25, "lvl": config.max_level, "night": true, "tier": 5},
	]
	print("\n  Proyeccion de amenaza por etapa (MutantThreatLogic + HordeConfig):")
	for st: Dictionary in stages:
		var s: Dictionary = MutantThreatLogic.compute_scaling(
			int(st["day"]), int(st["lvl"]), config.max_level, bool(st["night"]), horde_cfg
		)
		var th_val: float = float(s["threat"])
		var ratios: Dictionary = MutantThreatLogic.resolve_archetype_ratios(int(st["tier"]), th_val, horde_cfg, true, true, true)
		var hp_m: float = float(s["hp_mult"])
		var dmg_m: float = float(s["dmg_mult"])
		var spd_m: float = float(s["spd_mult"])
		print("    %s | amen=%.2f (x%.2f spd) | Com:%.0fHP/%.1fd | Rast(%.0f%%):%.0fHP | Larg(%.0f%%):%.0fHP | Tanq(%.0f%%):%.0fHP/%.1fd" % [
			str(st["label"]), th_val, spd_m,
			common.max_hp * hp_m, common.attack_damage * dmg_m,
			float(ratios["crawler"]) * 100.0, crawler.max_hp * hp_m,
			float(ratios["long"]) * 100.0, long_z.max_hp * hp_m,
			float(ratios["tank"]) * 100.0, tank.max_hp * hp_m, tank.attack_damage * dmg_m
		])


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
