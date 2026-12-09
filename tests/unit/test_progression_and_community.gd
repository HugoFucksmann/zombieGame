class_name TestProgressionAndCommunity
extends TestCaseBase


func run() -> void:
	_test_stat_roller_excludes_damage_reduction()
	_test_progression_7_stats_dr_and_skill_tree()
	_test_catalog_skins_equipment_mods_medicines_ammo()
	_test_d2_grid_capacity_and_stacking()
	_test_equipment_slot_restrictions_and_dr()
	_test_free_weapons_starter_kit_and_mods()
	_test_medicines_ammo_reload_and_base_stash()
	_test_community_roster_switching_and_permadeath()
	_test_etapa2_drag_drop_merge_swap_and_locked_rows()
	_test_phase1_mod_mag_refund_and_slot_selection()
	_test_paso_a_atomic_grid_duplicate_get_mag_and_vitals_flag()
	_test_bloque2_unarmed_loadout_and_equip_melee_return()
	_test_community_supply_and_save_logic()
	_test_inventory_submodules_armor_weapons_and_serialization()
	_test_progression_and_community_edge_cases()
	_test_phase_a_movable_stash_chest_and_base_zone()
	_test_unified_mutant_xp_and_levelup_notification()


func _test_stat_roller_excludes_damage_reduction() -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	assert_eq(cfg.get_roll_formula_label(), "2d4+5", "config builds 2d4+5 roll formula label")
	assert_eq(cfg.get_roll_tier_id(cfg.stat_roll_tier_elite_total), "Élite", "classifies elite roll total from config")
	assert_eq(cfg.get_roll_tier_id(cfg.stat_roll_tier_veteran_total), "Veterano", "classifies veteran roll total from config")
	assert_eq(cfg.get_roll_tier_id(cfg.stat_roll_neutral * 6), "Superviviente", "classifies standard roll total from config")

	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var stats: Dictionary = StatUpgradeLogic.roll_all_stats(rng, cfg)
	assert_eq(stats.size(), 6, "rolls exactly 6 base stats using ProgressionConfigData")
	assert_false(stats.has(StatDefinitionData.STAT_DAMAGE_REDUCTION), "damage_reduction excluded from dice roll")
	assert_false(stats.has(&"melee_power"), "removed melee_power stat")
	assert_false(stats.has(&"weapon_handling"), "removed weapon_handling stat")
	for stat_id: StringName in StatUpgradeLogic.STAT_ORDER:
		var v: int = int(stats[stat_id])
		assert_true(v >= cfg.stat_roll_min and v <= cfg.stat_roll_max, "config-driven roll within 7..15 range")

	var saw_overdrive: bool = false
	for _i: int in 400:
		var rv: int = StatDefinitionData.roll_stat(cfg, rng)
		assert_true(rv >= cfg.stat_roll_min and rv <= cfg.stat_roll_max, "config roll respects 7..15 bounds")
		if rv >= cfg.stat_roll_overdrive_threshold + 2:
			saw_overdrive = true
	assert_true(saw_overdrive, "config overdrive roll can reach rare max values (14..15)")


func _test_progression_7_stats_dr_and_skill_tree() -> void:
	assert_eq(StatDefinitionData.STAT_ORDER.size(), 7, "7 total character stats defined")

	var base_stats: Dictionary = {
		StatDefinitionData.STAT_MAX_HP: 12,
		StatDefinitionData.STAT_MAX_STAMINA: 12,
		StatDefinitionData.STAT_STAMINA_REGEN: 12,
		StatDefinitionData.STAT_MOBILITY: 12,
		StatDefinitionData.STAT_CARRY_CAPACITY: 12,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 12,
	}
	var prog := CharacterProgressionLogic.new(&"char_000001", base_stats)
	assert_eq(prog.get_max_level(), 30, "max level configured to 30")
	assert_eq(prog.available_skill_points, 1, "starts with 1 skill point at level 1")
	assert_eq(prog.available_stat_points, 2, "starts with 2 stat points at level 1")
	assert_true(prog.skill_ranks.is_empty(), "level 1 starts with 0 owned skill nodes")
	assert_eq(prog.get_starting_skill_id(), &"", "empty tree has no chosen origin yet")

	var initial_eff: Dictionary = prog.compute_effective_stats()
	assert_near(float(initial_eff["damage_reduction"]), 0.0, 0.0001, "damage_reduction starts at 0 without armor or points")
	assert_true(float(initial_eff["mobility_mult"]) > 1.0, "computes mobility_mult")
	assert_true(float(initial_eff["dodge_cooldown"]) > 0.65, "computes dodge_cooldown")
	assert_eq(int(initial_eff["carry_grid_rows"]), CharacterInventoryLogic.BASE_GRID_ROWS, "starts with base 4 backpack rows at roll 12")

	# Fórmulas centradas en tirada 10 (bases 110, 105, 24)
	var roll10_stats: Dictionary = {
		StatDefinitionData.STAT_MAX_HP: 10,
		StatDefinitionData.STAT_MAX_STAMINA: 10,
		StatDefinitionData.STAT_STAMINA_REGEN: 10,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 10,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	}
	var prog_10 := CharacterProgressionLogic.new(&"char_roll10", roll10_stats)
	var eff_10: Dictionary = prog_10.compute_effective_stats()
	assert_near(float(eff_10["max_hp"]), 110.0, 0.01, "roll 10 gives base 110 max_hp")
	assert_near(float(eff_10["max_stamina"]), 105.0, 0.01, "roll 10 gives base 105 max_stamina")
	assert_near(float(eff_10["stamina_regen"]), 24.0, 0.01, "roll 10 gives base 24 stamina_regen")

	var roll14_stats: Dictionary = {
		StatDefinitionData.STAT_MAX_HP: 14,
		StatDefinitionData.STAT_MAX_STAMINA: 14,
		StatDefinitionData.STAT_STAMINA_REGEN: 14,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 10,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	}
	var prog_14 := CharacterProgressionLogic.new(&"char_roll14", roll14_stats)
	var eff_14: Dictionary = prog_14.compute_effective_stats()
	assert_near(float(eff_14["max_hp"]), 118.0, 0.01, "roll 14 gives 110 + 4*2.0 = 118 max_hp")
	assert_near(float(eff_14["max_stamina"]), 113.0, 0.01, "roll 14 gives 105 + 4*2.0 = 113 max_stamina")
	assert_near(float(eff_14["stamina_regen"]), 26.0, 0.01, "roll 14 gives 24 + 4*0.5 = 26 stamina_regen")

	# Sistema sin clases: las 6 puertas START están abiertas en árbol vacío y cuestan 1 punto
	for door_id: StringName in [&"start_soldier", &"start_breacher", &"start_sniper", &"start_hunter", &"start_raider", &"start_gunslinger"]:
		var st_door: Dictionary = prog.get_skill_status(door_id)
		assert_true(bool(st_door["can_buy"]) and bool(st_door["is_start_node"]), "empty tree exposes start door %s as buyable" % String(door_id))
	assert_false(prog.can_invest_skill(&"breacher_r1"), "blocks inner node before choosing a start door")
	assert_false(prog.invest_skill(&"breacher_a1"), "blocks disconnected cluster node without owned hub")
	assert_true(prog.invest_skill(&"start_breacher"), "buys chosen origin start_breacher for 1 point")
	assert_eq(prog.available_skill_points, 0, "origin purchase consumes level-1 skill point")
	assert_eq(prog.get_starting_skill_id(), &"start_breacher", "tracks first owned origin node")
	assert_false(prog.can_invest_skill(&"start_soldier"), "distant unlinked start node stays locked by graph adjacency")

	# Subir nivel da 1 punto de habilidad y 2 puntos de stat (curva cuadrática Lv1->2=220, Lv2->3=380)
	assert_true(prog.add_xp(220), "levels up at 220 xp")
	assert_eq(prog.level, 2, "reached level 2")
	assert_eq(prog.available_skill_points, 1, "gained 1 skill point on level up")
	assert_eq(prog.available_stat_points, 4, "gained 2 stat points on level up (2 initial + 2)")
	assert_true(prog.invest_skill(&"breacher_r1"), "unlocks breacher common right-rail node from chosen origin")

	assert_true(prog.add_xp(380), "levels up to 3 at 380 xp")
	assert_eq(prog.level, 3, "reached level 3")

	# Avanza por carril común derecho (recarga global +8%, dispersión -6%, sin filtrar daño de armas)
	assert_true(prog.invest_skill(&"breacher_r2"), "unlocks second right-rail common node via neighbor connection")

	# Puntos de stat compartidos: Reducción de daño (+4.5% multiplicativo) + equipo capado a 70%
	assert_true(prog.invest_stat(StatDefinitionData.STAT_DAMAGE_REDUCTION), "upgrades damage_reduction stat")
	assert_true(prog.invest_stat(StatDefinitionData.STAT_CARRY_CAPACITY), "upgrades carry_capacity stat")
	prog.set_equipment_bonuses({&"damage_reduction_pct": 0.50, &"carry_grid_rows_bonus": 2.0})
	var eff: Dictionary = prog.compute_effective_stats()
	var expected_dr: float = 1.0 - (1.0 - 0.50) * (1.0 - 0.045)
	assert_near(float(eff["damage_reduction"]), expected_dr, 0.001, "combines armor DR and stat DR multiplicatively")
	assert_true(int(eff["carry_grid_rows"]) >= 6, "equipment and carry capacity expand grid rows")

	# Cap estricto de reducción de daño en 70% y alcance común en carriles conectores
	prog.set_equipment_bonuses({&"damage_reduction_pct": 0.70})
	var capped_eff: Dictionary = prog.compute_effective_stats()
	assert_true(float(capped_eff["damage_reduction"]) <= 0.7001, "damage reduction capped at 70%")
	var cat_dmg: Dictionary = capped_eff["ranged_category_damage_mult"] as Dictionary
	var cat_rel: Dictionary = capped_eff["ranged_category_reload_mult"] as Dictionary
	assert_near(float(cat_dmg[RangedWeaponData.WeaponCategory.SHOTGUN]), 1.06, 0.001, "origin grants +6% to shotgun only while common rail adds no global damage")
	assert_near(float(cat_dmg[RangedWeaponData.WeaponCategory.PISTOL]), 1.0, 0.001, "common rail keeps pistol damage isolated")
	assert_near(float(cat_rel[RangedWeaponData.WeaponCategory.SHOTGUN]), 1.08, 0.001, "common rail boosts reload globally")
	assert_near(float(capped_eff["spread_mult"]), 0.94, 0.001, "common rail reduces spread globally")
	assert_near(float(capped_eff["recoil_mult"]), 0.92, 0.001, "common rail reduces recoil globally")

	# Carga: tirada >= 13 da +1 fila, efectivo >= 17 da +2 filas, máximo 9 pts (+3 filas) y otros stats máx 10 pts
	assert_eq(prog.get_stat_max_points(StatDefinitionData.STAT_CARRY_CAPACITY), 9, "carry_capacity capped at 9 points")
	assert_eq(prog.get_stat_max_points(StatDefinitionData.STAT_MAX_HP), 10, "max_hp capped at 10 points")
	var high_carry_stats := base_stats.duplicate()
	high_carry_stats[StatDefinitionData.STAT_CARRY_CAPACITY] = 13
	var carry_prog := CharacterProgressionLogic.new(&"char_carry", high_carry_stats)
	assert_eq(int(carry_prog.compute_effective_stats()["carry_grid_rows"]), 5, "roll >= 13 grants +1 base row (5)")
	for _k: int in 6:
		carry_prog.add_xp(1000)
	for _c: int in 9:
		assert_true(carry_prog.invest_stat(StatDefinitionData.STAT_CARRY_CAPACITY), "invests carry_capacity up to 9")
	assert_false(carry_prog.can_invest_stat(StatDefinitionData.STAT_CARRY_CAPACITY), "blocks carry_capacity past 9 points")
	assert_eq(int(carry_prog.compute_effective_stats()["carry_grid_rows"]), 8, "13+ roll (+1) + 9 pts (+3) = 8 rows")

	var elite_carry_stats := base_stats.duplicate()
	elite_carry_stats[StatDefinitionData.STAT_CARRY_CAPACITY] = 17
	var elite_carry_prog := CharacterProgressionLogic.new(&"char_carry_17", elite_carry_stats)
	assert_eq(int(elite_carry_prog.compute_effective_stats()["carry_grid_rows"]), 6, "effective carry >= 17 grants +2 base rows (6)")

	# Respeta tope de nivel 30
	for _i: int in 60:
		prog.add_xp(50000)
	assert_eq(prog.level, prog.get_max_level(), "caps at max_level (30)")


func _test_catalog_skins_equipment_mods_medicines_ammo() -> void:
	assert_eq(GameDataCatalog.SURVIVOR_SKINS.size(), 12, "12 optional cosmetic skins defined")
	assert_eq(GameDataCatalog.get_skin_model_path(&"survivor_07"), "res://assets/models_v3/characters/survivor_male_strong_opt.glb", "maps survivor_07 to MPFB strong model")
	for skin_entry: Dictionary in GameDataCatalog.SURVIVOR_SKINS:
		assert_true(ResourceLoader.exists(str(skin_entry["model"])), "skin model exists: %s" % skin_entry["id"])
	assert_eq(GameDataCatalog.get_skin_model_path(&"survivor_01"), "res://assets/models_v3/characters/breacher_rigged.glb", "maps survivor_01 to breacher model")
	assert_eq(GameDataCatalog.get_skin_model_path(&"survivor_06"), "res://assets/models_v3/characters/woman_rigged.glb", "maps survivor_06 to woman model")
	assert_eq(GameDataCatalog.get_skin_model_path(&"unknown_skin"), GameDataCatalog.DEFAULT_CHARACTER_MODEL_PATH, "falls back to default character model")
	assert_eq(GameDataCatalog.STARTER_RANGED_ID, &"pistol", "common starter ranged weapon is pistol")
	assert_eq(GameDataCatalog.STARTER_MELEE_ID, &"combat_knife", "common starter melee weapon is combat_knife")
	assert_eq(GameDataCatalog.COMPANION_STARTER_MELEE_ID, &"crowbar", "starter companion melee override is crowbar")

	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	assert_true(templates.has(GameDataCatalog.STARTER_RANGED_ID), "starter pistol exists in catalog")
	assert_true(templates.has(GameDataCatalog.STARTER_MELEE_ID), "starter combat_knife exists in catalog")
	assert_true(templates.has(GameDataCatalog.COMPANION_STARTER_MELEE_ID), "companion crowbar exists in catalog")
	assert_eq(GameDataCatalog.load_ranged_weapon_map().size(), 6, "6 ranged weapons loaded")
	assert_eq(GameDataCatalog.load_melee_weapon_map().size(), 5, "5 melee weapons loaded")
	assert_eq(GameDataCatalog.load_equipment_map().size(), 12, "12 equipment pieces loaded")
	assert_eq(GameDataCatalog.load_weapon_mod_map().size(), 11, "11 weapon mods loaded")
	assert_eq(GameDataCatalog.load_medicine_map().size(), 3, "3 medicine types loaded")
	assert_eq(GameDataCatalog.load_ammo_map().size(), 6, "6 category ammo types loaded")

	var bandage := templates.get(&"med_bandage", null) as MedicineData
	var painkiller := templates.get(&"med_painkiller", null) as MedicineData
	var medkit := templates.get(&"med_medkit", null) as MedicineData
	assert_eq(bandage.grid_size, Vector2i(2, 1), "bandage occupies 2x1")
	assert_eq(painkiller.grid_size, Vector2i(1, 2), "painkiller occupies 1x2")
	assert_eq(medkit.grid_size, Vector2i(2, 2), "medkit occupies 2x2")
	assert_near(medkit.heal_amount, 85.0, 0.01, "medkit heals 85 HP")

	for am: AmmoTypeData in GameDataCatalog.load_ammo_types():
		assert_eq(am.grid_size, Vector2i(1, 1), "ammo %s occupies 1x1" % String(am.item_id))

	var shared_tree: SkillTreeData = GameDataCatalog.load_skill_tree()
	assert_true(shared_tree != null, "shared skill tree resource loads cleanly")
	assert_eq(shared_tree.nodes.size(), 318, "shared skill tree has exactly 318 nodes (6 center starts + 312 purchasable)")
	var start_count: int = 0
	var center_count: int = 0
	var notable_count: int = 0
	var keystone_count: int = 0
	var common_count: int = 0
	var special_count: int = 0
	for n: SkillNodeData in shared_tree.nodes:
		assert_true(n != null and n.skill_id != &"", "shared node has valid skill_id")
		assert_false(n.is_pending or n.pending_blocks_purchase, "node %s has no pending lock" % String(n.skill_id))
		if n.is_starting_node:
			start_count += 1
		if n.node_scope == SkillNodeData.NodeScope.COMMON:
			common_count += 1
		else:
			special_count += 1
		match n.node_type:
			SkillNodeData.NodeType.CENTER:
				center_count += 1
			SkillNodeData.NodeType.NOTABLE:
				notable_count += 1
			SkillNodeData.NodeType.KEYSTONE:
				keystone_count += 1
		for nb_id: StringName in n.neighbor_ids:
			var nb: SkillNodeData = shared_tree.find_node(nb_id)
			assert_true(nb != null and nb.neighbor_ids.has(n.skill_id), "edge %s <-> %s is symmetric" % [String(n.skill_id), String(nb_id)])
	assert_eq(start_count, 6, "shared skill tree has exactly 6 disconnected center origin START doors")
	assert_eq(center_count, 0, "legacy CENTER ring nodes replaced by disconnected center START origins")
	assert_eq(notable_count, 72, "shared skill tree includes 72 notables across hubs, bridges, arms, mid/outer rings and cluster rims")
	assert_eq(keystone_count, 18, "shared skill tree has 18 keystone nodes (12 outer branch + 6 mid-ring utility clusters)")
	assert_eq(common_count, 192, "shared skill tree has 192 COMMON start/travel/hub/ring nodes")
	assert_eq(special_count, 126, "shared skill tree has 126 SPECIAL nodes across 18 clusters, bridges and special notables")

	var clusters: Array[Dictionary] = shared_tree.get_cluster_summaries()
	assert_eq(clusters.size(), 18, "shared skill tree defines exactly 18 PoE clusters")
	for csum: Dictionary in clusters:
		var cnodes: Array[SkillNodeData] = csum["nodes"] as Array[SkillNodeData]
		assert_eq(cnodes.size(), 5, "cluster %s has 5 nodes (3 small + 1 notable + 1 keystone)" % String(csum["cluster_id"]))
		assert_true(int(csum["theme"]) != int(SkillNodeData.ClusterTheme.NONE), "cluster %s has bonus theme color" % String(csum["cluster_id"]))
		var lateral_nodes: Array[SkillNodeData] = []
		for cn: SkillNodeData in cnodes:
			if String(cn.skill_id).ends_with("2") or String(cn.skill_id).ends_with("3"):
				lateral_nodes.append(cn)
		assert_eq(lateral_nodes.size(), 2, "cluster %s has 2 lateral ring nodes" % String(csum["cluster_id"]))
		assert_true(lateral_nodes[0].bonuses_per_rank.keys() != lateral_nodes[1].bonuses_per_rank.keys(), "cluster %s lateral nodes grant distinct bonuses" % String(csum["cluster_id"]))

	var start_ids: Array[StringName] = [&"start_soldier", &"start_raider", &"start_breacher", &"start_gunslinger", &"start_hunter", &"start_sniper"]
	for start_id: StringName in start_ids:
		var s_node: SkillNodeData = shared_tree.find_node(start_id)
		assert_true(s_node != null and s_node.node_type == SkillNodeData.NodeType.START and s_node.is_starting_node, "%s exists as START origin node" % String(start_id))
		for nb_id: StringName in s_node.neighbor_ids:
			assert_false(start_ids.has(nb_id), "center START %s stays disconnected from other START (%s)" % [String(start_id), String(nb_id)])
	var sol_hub: SkillNodeData = shared_tree.find_node(&"soldier_hub")
	assert_true(sol_hub != null and sol_hub.node_type == SkillNodeData.NodeType.NOTABLE and sol_hub.node_scope == SkillNodeData.NodeScope.COMMON, "branch union hub is NOTABLE and COMMON")
	var sol_bridge: SkillNodeData = shared_tree.find_node(&"soldier_bridge")
	assert_true(sol_bridge != null and sol_bridge.node_type == SkillNodeData.NodeType.NOTABLE and sol_bridge.neighbor_ids.has(&"soldier_am1") and sol_bridge.neighbor_ids.has(&"soldier_bm1"), "soldier_bridge connects Arm A and Arm B internally")
	var h2_0: SkillNodeData = shared_tree.find_node(&"hex2_0")
	assert_true(h2_0 != null and h2_0.neighbor_ids.has(&"hunter_r3") and h2_0.neighbor_ids.has(&"soldier_l3") and h2_0.neighbor_ids.has(&"zone_mec_l") and h2_0.neighbor_ids.has(&"zone_mec_r"), "hex2_0 connects Hunter right rail, Soldier left rail and Supervivencia / Medicina")
	var h2_5: SkillNodeData = shared_tree.find_node(&"hex2_5")
	assert_true(h2_5 != null and h2_5.neighbor_ids.has(&"sniper_r3") and h2_5.neighbor_ids.has(&"hunter_l3") and h2_5.neighbor_ids.has(&"zone_dist_l") and h2_5.neighbor_ids.has(&"zone_dist_r"), "hex2_5 connects Sniper right rail, Hunter left rail and Movimiento / Sigilo")
	var h3_0_c: SkillNodeData = shared_tree.find_node(&"hex3_0_c")
	assert_true(h3_0_c != null and h3_0_c.node_type == SkillNodeData.NodeType.NOTABLE and h3_0_c.node_scope == SkillNodeData.NodeScope.SPECIAL and h3_0_c.neighbor_ids.has(&"hex3_0_l") and h3_0_c.neighbor_ids.has(&"hex3_0_r"), "outer_hex3 bridges Hunter bm2 to Soldier am2 with NOTABLE SPECIAL")

	var prog_cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	assert_eq(prog_cfg.max_level, 30, "ProgressionConfigData max_level is 30")


func _test_d2_grid_capacity_and_stacking() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()
	var grid := GridInventoryLogic.new(8, 4, 8)

	# Ítems de forma fija sin rotación: med_painkiller ocupa 1x2
	var pk := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_painkiller", 1)
	assert_false(grid.add_item(pk, templates, Vector2i(0, 3)), "rejects 1x2 item overflowing row 3 when only 4 rows unlocked")
	assert_true(grid.add_item(pk, templates, Vector2i(0, 2)), "places 1x2 item at row 2..3 inside 4 unlocked rows")

	# Al desbloquear la fila 5 por Capacidad de Carga/Equipo, ahora entra en la fila 4
	grid.set_unlocked_rows(5)
	var pk2 := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_painkiller", 1)
	assert_true(grid.add_item(pk2, templates, Vector2i(1, 3)), "unlocked row 5 permits 1x2 placement at y=3")

	# Apilamiento de munición y división en múltiples celdas 1x1
	var added_ammo: int = grid.add_stackable(&"ammo_pistol", 45, templates, id_gen)
	assert_eq(added_ammo, 45, "adds 45 pistol rounds into stackable 1x1 cells")
	assert_eq(grid.get_total_count(&"ammo_pistol"), 45, "tracks total stacked pistol ammo")
	assert_true(grid.move_item(pk.instance_id, Vector2i(5, 0), templates), "moves fixed-shape item to free cells")


func _test_equipment_slot_restrictions_and_dr() -> void:
	var eq := EquipmentData.new()
	eq.slot = EquipmentData.EquipSlot.HEAD
	eq.damage_reduction_pct = 0.15
	eq.noise_mult_bonus = -0.05
	eq.max_hp_bonus = 999.0 # Prohibido en cabeza
	eq.mobility_mult_bonus = 0.50 # Prohibido en cabeza

	var clean: Dictionary = eq.get_sanitized_modifiers()
	assert_near(float(clean[&"damage_reduction_pct"]), 0.15, 0.001, "HEAD preserves DR")
	assert_near(float(clean[&"noise_mult_bonus"]), -0.05, 0.001, "HEAD preserves noise modifier")
	assert_near(float(clean[&"max_hp_bonus"]), 0.0, 0.001, "HEAD zeroes forbidden max_hp_bonus")
	assert_near(float(clean[&"mobility_mult_bonus"]), 0.0, 0.001, "HEAD zeroes forbidden mobility_mult_bonus")

	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var inv := CharacterInventoryLogic.new(&"c_eq", templates)
	var before_dr: float = float(inv.get_equipment_modifiers()[&"damage_reduction_pct"])
	assert_near(before_dr, 0.0, 0.001, "classless starter inventory starts with zero armor DR")
	assert_eq(inv.add_item_to_backpack(&"eq_head_riot", 1), 1, "stores riot helmet (2x2) in backpack")
	var helmet_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"eq_head_riot")
	assert_true(inv.equip_armor_from_backpack(helmet_inst.instance_id), "equips riot helmet from backpack")
	var after_dr: float = float(inv.get_equipment_modifiers()[&"damage_reduction_pct"])
	assert_true(after_dr > before_dr, "equipping armor increases character damage reduction")


func _test_free_weapons_starter_kit_and_mods() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	var inv := CharacterInventoryLogic.new(&"c_free", templates, id_gen)
	assert_eq(inv.get_equipped_ranged_id(), &"pistol", "common survival kit equips pistol")
	assert_eq(inv.get_equipped_melee_id(), &"combat_knife", "common survival kit equips combat_knife")
	assert_eq(inv.backpack.get_total_count(&"ammo_pistol"), 45, "common kit includes 45 pistol ammo")
	assert_eq(inv.backpack.get_total_count(&"med_bandage"), 2, "common kit includes 2 bandages")
	assert_eq(inv.backpack.get_total_count(&"med_painkiller"), 1, "common kit includes 1 painkiller")
	for slot_key: int in inv.equipped_armor.keys():
		assert_true(inv.equipped_armor[slot_key] == null, "common kit starts with empty armor slot %d" % slot_key)

	var comp_inv := CharacterInventoryLogic.new(
		&"c_comp",
		templates,
		id_gen,
		true,
		GameDataCatalog.COMPANION_STARTER_MELEE_ID
	)
	assert_eq(comp_inv.get_equipped_ranged_id(), &"pistol", "companion shares common ranged pistol")
	assert_eq(comp_inv.get_equipped_melee_id(), &"crowbar", "companion differs only in crowbar starter melee")
	assert_eq(comp_inv.backpack.get_total_count(&"ammo_pistol"), 45, "companion shares common ammo kit")

	for w_id: StringName in [&"shotgun", &"pistol", &"sniper", &"assault_rifle", &"smg", &"crossbow"]:
		assert_true(inv.can_use_ranged(w_id), "classless character can equip %s" % String(w_id))
		var wdata := templates[w_id] as RangedWeaponData
		assert_true(inv.can_equip_in_ranged_slot(0, wdata) and inv.can_equip_in_ranged_slot(1, wdata), "%s fits both ranged slots" % String(w_id))

	# Equipar rifle en slot 0 y acoplar/desacoplar mods desde la mochila
	assert_eq(inv.add_item_to_backpack(&"assault_rifle", 1), 1, "adds assault rifle to backpack")
	var rifle_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"assault_rifle")
	assert_true(rifle_inst != null and inv.equip_ranged_from_backpack(rifle_inst.instance_id, 0), "equips rifle in primary slot")
	var base_stats: Dictionary = inv.get_effective_weapon_stats(0, false)

	assert_eq(inv.add_item_to_backpack(&"mod_suppressor", 1), 1, "adds suppressor 1x1 to backpack")
	assert_eq(inv.add_item_to_backpack(&"mod_mag_extended", 1), 1, "adds extended mag 1x1 to backpack")
	assert_eq(inv.add_item_to_backpack(&"mod_bipod", 1), 1, "adds bipod 1x1 to backpack")
	assert_eq(inv.add_item_to_backpack(&"mod_choke", 1), 1, "adds shotgun choke 1x1 to backpack")

	var sup_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"mod_suppressor")
	var mag_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"mod_mag_extended")
	var bipod_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"mod_bipod")
	var choke_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(&"mod_choke")

	assert_true(inv.attach_mod_to_ranged_slot(0, sup_inst.instance_id), "attaches suppressor to assault rifle")
	assert_true(inv.attach_mod_to_ranged_slot(0, mag_inst.instance_id), "attaches extended mag to assault rifle")
	assert_true(inv.attach_mod_to_ranged_slot(0, bipod_inst.instance_id), "attaches bipod to assault rifle")
	assert_false(inv.attach_mod_to_ranged_slot(0, choke_inst.instance_id), "rejects shotgun choke on assault rifle")
	assert_false(inv.melee_weapon.can_attach_mod(sup_inst, templates), "melee weapon strictly rejects mods")

	var modded_moving: Dictionary = inv.get_effective_weapon_stats(0, false)
	var modded_stationary: Dictionary = inv.get_effective_weapon_stats(0, true)
	assert_true(float(modded_moving["noise_radius"]) < float(base_stats["noise_radius"]), "suppressor reduces noise radius")
	assert_true(int(modded_moving["magazine_size"]) > int(base_stats["magazine_size"]), "extended mag increases magazine size")
	assert_true(float(modded_stationary["spread_deg"]) < float(modded_moving["spread_deg"]), "bipod improves spread when stationary")

	# Desacoplar libremente devuelve el mod a la mochila
	assert_true(inv.detach_mod_from_ranged_slot(0, WeaponModData.ModSlotType.MUZZLE), "detaches suppressor back to backpack")
	assert_eq(inv.backpack.get_total_count(&"mod_suppressor"), 1, "detached mod returns to backpack grid")


func _test_medicines_ammo_reload_and_base_stash() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var inv := CharacterInventoryLogic.new(&"c_m", templates)

	# Recarga desde munición por categoría en grilla
	inv.sync_ammo(&"pistol", 5, 8)
	var reload_res: Dictionary = inv.reload_from_reserve(&"pistol", 15)
	assert_eq(int(reload_res["loaded"]), 8, "loads exact ammo rounds available in grid")
	assert_eq(int(reload_res["mag"]), 13, "updates magazine count")
	assert_eq(int(reload_res["reserve"]), 0, "depletes ammo stacks in grid")

	# Consumo de 3 tipos de medicina
	inv.add_item_to_backpack(&"med_medkit", 1)
	var used_pk: MedicineData = inv.consume_medicine(&"med_painkiller")
	assert_true(used_pk != null and used_pk.item_id == &"med_painkiller", "consumes preferred painkiller")
	assert_near(used_pk.heal_amount, 40.0, 0.01, "painkiller heals 40")
	var used_mk: MedicineData = inv.consume_medicine(&"med_medkit")
	assert_true(used_mk != null and is_equal_approx(used_mk.heal_amount, 85.0), "medkit consumes and heals 85")

	# Baúl compartido preserva mods instalados y munición en cargador
	var id_gen := IdGenerator.new()
	var rifle_inst := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"assault_rifle", 1, 19)
	var mod_inst := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_red_dot", 1)
	assert_true(bool(rifle_inst.attach_mod(mod_inst, templates)["attached"]), "installs optic on rifle instance")
	assert_true(inv.backpack.add_item(rifle_inst, templates), "places rifle into survivor backpack")

	var stash := BaseStashLogic.new()
	assert_true(stash.deposit_from_character(inv, rifle_inst.instance_id), "deposits rifle into shared base stash")
	assert_eq(inv.backpack.get_total_count(&"assault_rifle"), 0, "removed from survivor backpack")

	var peer_inv := CharacterInventoryLogic.new(&"c_sn", templates)
	assert_true(stash.withdraw_to_character(peer_inv, rifle_inst.instance_id), "withdraws rifle to companion backpack")
	var withdrawn: ItemInstanceLogic = peer_inv.backpack.items.get(rifle_inst.instance_id, null) as ItemInstanceLogic
	assert_true(withdrawn != null and withdrawn.mag_ammo == 19, "preserves mag_ammo across stash transfer")
	assert_true(withdrawn.installed_mods.has(int(WeaponModData.ModSlotType.OPTIC)), "preserves installed mods across stash transfer")


func _test_community_roster_switching_and_permadeath() -> void:
	var roster := CommunityRosterLogic.new()
	var stats := StatUpgradeLogic.roll_all_stats()

	# Soporta hasta 8 miembros incluyendo aspectos repetibles
	for i: int in 8:
		var cid := StringName("c_%d" % i)
		assert_true(roster.recruit_member(cid, "S%d" % i, &"survivor_01", stats, Color.WHITE), "recruits repeatable skin up to 8")
	assert_false(roster.recruit_member(&"c_9", "Extra", &"survivor_02", stats, Color.WHITE), "blocks 9th alive member")

	assert_true(roster.toggle_companion(&"c_1"), "adds 1st companion")
	assert_true(roster.toggle_companion(&"c_2"), "adds 2nd companion")
	assert_false(roster.toggle_companion(&"c_3"), "blocks 3rd companion")

	# Cambiar al acompañante c_1 intercambia puestos con c_0
	var sw: Dictionary = roster.switch_active(&"c_1")
	assert_true(sw["changed"], "switches active survivor")
	assert_eq(roster.active_char_id, &"c_1", "c_1 is now active")
	assert_true(roster.companion_ids.has(&"c_0"), "previous active becomes companion")

	# Muerte permanente
	var death: Dictionary = roster.mark_dead_permanently(&"c_1")
	assert_true(death["died"], "active survivor dies permanently")
	assert_false(roster.is_alive(&"c_1"), "dead survivor stays dead")
	assert_eq(roster.get_alive_count(), 7, "alive count reduced to 7")
	assert_true(roster.active_char_id != &"c_1", "control passes to another alive member")


func _test_etapa2_drag_drop_merge_swap_and_locked_rows() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	# 1) GridInventoryLogic.merge_or_move_item y get_highest_occupied_row
	var grid := GridInventoryLogic.new(8, 5, 8)
	var b1 := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_bandage", 1)
	var b2 := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_bandage", 2)
	assert_true(grid.add_item(b1, templates, Vector2i(0, 0)), "places first bandage stack")
	assert_true(grid.add_item(b2, templates, Vector2i(4, 4)), "places second bandage stack on row 4")
	assert_eq(grid.get_highest_occupied_row(templates), 4, "tracks highest occupied row index 4")
	assert_true(grid.merge_or_move_item(b2.instance_id, Vector2i(0, 0), templates), "merges compatible stackable onto target item")
	assert_eq(b1.stack_count, 3, "merged bandage stack sums to 3 (below max_stack)")
	assert_false(grid.items.has(b2.instance_id), "emptied source stack is removed after full merge")
	assert_eq(grid.get_highest_occupied_row(templates), 0, "highest occupied row updates after merge")

	# Fusión parcial cuando excede max_stack y movimiento normal de ítem único
	var a1 := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", 30)
	var a2 := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", 25)
	assert_true(grid.add_item(a1, templates, Vector2i(3, 0)), "places ammo stack 30")
	assert_true(grid.add_item(a2, templates, Vector2i(4, 0)), "places ammo stack 25")
	assert_true(grid.merge_or_move_item(a2.instance_id, Vector2i(3, 0), templates), "partially merges ammo stack up to max_stack")
	assert_eq(a1.stack_count, 45, "target ammo stack caps at pistol max_stack 45")
	assert_eq(a2.stack_count, 10, "source ammo stack keeps remainder 10")
	assert_true(grid.merge_or_move_item(a2.instance_id, Vector2i(6, 1), templates), "moves remainder stack to free cell")
	assert_eq(a2.grid_pos, Vector2i(6, 1), "remainder stack moved to (6,1)")

	# 2) Protección de filas bloqueadas al desequipar armadura con carry_grid_rows_bonus
	var inv_lock := CharacterInventoryLogic.new(&"c_lock", templates)
	assert_eq(inv_lock.backpack.unlocked_rows, 4, "starter inventory has 4 unlocked rows without armor")
	assert_eq(inv_lock.add_item_to_backpack(&"eq_legs_cargo", 1), 1, "adds cargo pants to backpack")
	var cargo_inst: ItemInstanceLogic = inv_lock.backpack.find_first_instance_by_id(&"eq_legs_cargo")
	assert_true(inv_lock.equip_armor_from_backpack(cargo_inst.instance_id), "equips cargo pants")
	assert_eq(inv_lock.backpack.unlocked_rows, 5, "cargo pants unlock row 5")

	var row5_item := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"mod_red_dot", 1)
	assert_true(inv_lock.backpack.add_item(row5_item, templates, Vector2i(0, 4)), "places 1x1 mod on unlocked row 5")
	assert_false(
		inv_lock.unequip_armor(EquipmentData.EquipSlot.LEGS),
		"blocks unequipping cargo pants while row 5 is occupied"
	)
	assert_true(inv_lock.backpack.move_item(row5_item.instance_id, Vector2i(7, 0), templates), "moves mod out of row 5")
	assert_true(
		inv_lock.unequip_armor(EquipmentData.EquipSlot.LEGS),
		"allows unequipping cargo pants after clearing row 5"
	)
	assert_eq(inv_lock.backpack.unlocked_rows, 4, "backpack shrinks back to 4 rows")

	# 3) Intercambio libre de slots a distancia + snapshot de mods
	var gun_inv := CharacterInventoryLogic.new(&"c_gun_sw", templates, id_gen)
	assert_true(gun_inv.primary_weapon != null and gun_inv.secondary_weapon == null, "survivor starts with primary pistol only")
	assert_eq(gun_inv.add_item_to_backpack(&"shotgun", 1), 1, "adds shotgun to backpack")
	var sg_inst: ItemInstanceLogic = gun_inv.backpack.find_first_instance_by_id(&"shotgun")
	assert_true(sg_inst != null and gun_inv.equip_ranged_from_backpack(sg_inst.instance_id, 1), "equips shotgun in secondary slot freely")
	assert_true(gun_inv.swap_ranged_slots(), "swaps pistol and shotgun freely between slots")
	assert_eq(gun_inv.primary_weapon.item_id, &"shotgun", "shotgun moved to primary slot")
	assert_eq(gun_inv.secondary_weapon.item_id, &"pistol", "pistol moved to secondary slot")
	assert_true(gun_inv.unequip_ranged_slot(0), "unequips shotgun back to backpack")
	gun_inv.active_ranged_slot = 0
	assert_true(gun_inv.swap_ranged_slots(), "swaps single secondary pistol back to primary slot")
	assert_true(gun_inv.primary_weapon != null and gun_inv.secondary_weapon == null, "pistol moved to primary slot")
	assert_eq(gun_inv.active_ranged_slot, 0, "active_ranged_slot follows non-empty slot after swap")
	assert_true(gun_inv.swap_ranged_slots(), "moves single pistol into secondary slot")
	assert_eq(gun_inv.active_ranged_slot, 1, "active_ranged_slot updates to secondary slot")

	# 4) Consumo por instancia de medicina y serialización de mods en to_snapshot()
	var bnd_inst: ItemInstanceLogic = gun_inv.backpack.find_first_instance_by_id(&"med_bandage")
	assert_true(bnd_inst != null and bnd_inst.stack_count == 2, "common starter kit includes 2x bandage stack")
	var used_med: MedicineData = gun_inv.consume_medicine_instance(bnd_inst.instance_id)
	assert_true(used_med != null and used_med.item_id == &"med_bandage", "consumes specific medicine instance")
	assert_eq(bnd_inst.stack_count, 1, "decrements stack count to 1")

	var rdot_inst := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_red_dot", 1)
	assert_true(gun_inv.backpack.add_item(rdot_inst, templates), "adds red dot mod to backpack")
	assert_true(gun_inv.attach_mod_to_ranged_slot(1, rdot_inst.instance_id), "attaches red dot to secondary pistol")
	var snap: Dictionary = gun_inv.to_snapshot()
	var mod_map: Dictionary = snap.get("equipped_mod_ids_by_slot", {}) as Dictionary
	assert_true(mod_map.has(1), "snapshot includes equipped_mod_ids_by_slot for secondary slot")
	assert_eq(StringName((mod_map[1] as Dictionary).get(int(WeaponModData.ModSlotType.OPTIC), &"")), &"mod_red_dot", "snapshot exposes attached optic id")


func _test_phase1_mod_mag_refund_and_slot_selection() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	# 1) Al desacoplar cargador extendido, las balas excedentes se reembolsan a la mochila
	var inv := CharacterInventoryLogic.new(&"c_mag", templates, id_gen)
	var base_cap: int = int(inv.get_effective_weapon_stats(0)["magazine_size"])
	var ext_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_mag_extended", 1)
	assert_true(inv.backpack.add_item(ext_mod, templates), "adds extended mag to backpack")
	assert_true(inv.attach_mod_to_ranged_slot(0, ext_mod.instance_id), "attaches extended mag to starter pistol")
	var ext_cap: int = int(inv.get_effective_weapon_stats(0)["magazine_size"])
	assert_true(ext_cap > base_cap, "extended mag raises magazine capacity")
	var res_before: int = inv.get_reserve(&"pistol")
	inv.sync_ammo(&"pistol", ext_cap, res_before)
	assert_true(inv.detach_mod_from_ranged_slot(0, WeaponModData.ModSlotType.MAGAZINE), "detaches extended mag")
	assert_eq(inv.primary_weapon.mag_ammo, base_cap, "clamps magazine ammo to base capacity after detach")
	assert_eq(inv.get_reserve(&"pistol"), res_before + (ext_cap - base_cap), "refunds overflow rounds back to backpack reserve")

	# 2) Equipar en slot 1 cuando slot 0 está vacío actualiza active_ranged_slot y ranged_slot_indices
	var gun_inv := CharacterInventoryLogic.new(&"c_slot", templates, id_gen)
	assert_true(gun_inv.unequip_ranged_slot(0), "unequips primary pistol to backpack")
	gun_inv.active_ranged_slot = 0
	var p_inst: ItemInstanceLogic = gun_inv.backpack.find_first_instance_by_id(&"pistol")
	assert_true(p_inst != null and gun_inv.equip_ranged_from_backpack(p_inst.instance_id, 1), "equips pistol in secondary slot")
	assert_eq(gun_inv.active_ranged_slot, 1, "active_ranged_slot switches to newly equipped slot when primary is empty")
	var snap: Dictionary = gun_inv.to_snapshot()
	var snap_indices: Array = snap.get("ranged_slot_indices", [])
	assert_true(snap_indices.size() == 1 and int(snap_indices[0]) == 1, "snapshot exports physical ranged_slot_indices")

	# 3) Curación directa de miembro en base en CommunityRosterLogic
	var roster := CommunityRosterLogic.new()
	var stats := StatUpgradeLogic.roll_all_stats()
	roster.recruit_member(&"c0", "Leader", &"survivor_01", stats, Color.WHITE)
	roster.recruit_member(&"c1", "BaseDoc", &"survivor_03", stats, Color.WHITE)
	roster.set_member_vitals(&"c1", 40.0, 100.0)
	assert_true(roster.is_in_base(&"c1"), "non-companion member rests in base")
	assert_near(roster.heal_member(&"c1", 35.0), 35.0, 0.01, "heals resting base member directly")
	assert_near(float(roster.members[&"c1"]["hp"]), 75.0, 0.01, "base member hp updated")


func _test_paso_a_atomic_grid_duplicate_get_mag_and_vitals_flag() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	# 1) Atomicidad en add_item cuando el merge parcial deja remanente sin celda libre
	var tiny_grid := GridInventoryLogic.new(1, 1, 1)
	var existing_ammo := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", 40)
	assert_true(tiny_grid.add_item(existing_ammo, templates, Vector2i(0, 0)), "fills 1x1 grid with partial ammo stack")
	var incoming_ammo := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", 10)
	assert_false(tiny_grid.add_item(incoming_ammo, templates), "rejects add_item atomically when remainder has no free cell")
	assert_eq(existing_ammo.stack_count, 40, "rolls back existing stack_count on atomic failure")
	assert_eq(incoming_ammo.stack_count, 10, "rolls back incoming stack_count on atomic failure")

	# 2) get_mag con arma duplicada en slot 0 y slot 1 prioriza active_ranged_slot
	var gun_inv := CharacterInventoryLogic.new(&"c_dup", templates, id_gen)
	gun_inv.primary_weapon.mag_ammo = 11
	var p2 := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"pistol", 1, 3)
	assert_true(gun_inv.backpack.add_item(p2, templates), "adds second pistol")
	assert_true(gun_inv.equip_ranged_from_backpack(p2.instance_id, 1), "equips second pistol in slot 1")
	assert_true(gun_inv.select_ranged_slot(1), "activates slot 1")
	assert_eq(gun_inv.get_mag(&"pistol"), 3, "get_mag reads active secondary pistol instead of primary")

	# 3) vitals_initialized y heal_base_members_list
	var roster := CommunityRosterLogic.new()
	var stats := StatUpgradeLogic.roll_all_stats()
	roster.recruit_member(&"c0", "Leader", &"survivor_01", stats, Color.WHITE)
	roster.recruit_member(&"c1", "MedicRest", &"survivor_03", stats, Color.WHITE)
	assert_false(roster.is_vitals_initialized(&"c1"), "new member starts with vitals_initialized=false")
	roster.mark_vitals_initialized(&"c1")
	assert_true(roster.is_vitals_initialized(&"c1"), "marks vitals_initialized=true")
	roster.set_member_vitals(&"c1", 60.0, 115.0)
	var healed_ids: Array[StringName] = roster.heal_base_members_list(5.0)
	assert_eq(healed_ids.size(), 1, "heal_base_members_list returns healed member IDs")
	assert_eq(healed_ids[0], &"c1", "returns c1 as healed resting base member")

	# 4) melee_slot_weapon_ids en to_snapshot() refleja solo melee equipado + mochila
	var owned_melees: Array = gun_inv.to_snapshot().get("melee_slot_weapon_ids", [])
	assert_eq(owned_melees.size(), 1, "snapshot starts with 1 owned melee weapon")
	assert_true(gun_inv.add_item_to_backpack(&"machete", 1) == 1, "adds machete to backpack")
	var updated_melees: Array = gun_inv.to_snapshot().get("melee_slot_weapon_ids", [])
	assert_eq(updated_melees.size(), 2, "snapshot exports both equipped and backpack melee weapons")


func _test_bloque2_unarmed_loadout_and_equip_melee_return() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	var inv := CharacterInventoryLogic.new(&"c_b2", templates, id_gen)
	assert_true(inv.unequip_ranged_slot(0), "unequips only ranged weapon into backpack")
	assert_eq(inv.get_equipped_ranged_id(), &"", "equipped_ranged_id becomes empty when both ranged slots empty")

	var snap: Dictionary = inv.to_snapshot()
	assert_true((snap.get("ranged_slot_weapon_ids", []) as Array).is_empty(), "snapshot exports empty ranged_slot_weapon_ids")
	assert_true((snap.get("ranged_slot_indices", []) as Array).is_empty(), "snapshot exports empty ranged_slot_indices")

	var cur_melee: StringName = inv.get_equipped_melee_id()
	assert_false(inv.equip_melee(cur_melee), "equip_melee returns false when selecting already equipped melee")
	assert_false(inv.equip_melee(&"fire_axe"), "equip_melee returns false when weapon is not in backpack")
	assert_eq(inv.add_item_to_backpack(&"machete", 1), 1, "stores machete in backpack")
	assert_true(inv.equip_melee(&"machete"), "equip_melee returns true when swapping to backpack melee")
	assert_eq(inv.get_equipped_melee_id(), &"machete", "updates active melee_weapon to machete")
	assert_eq(inv.backpack.get_total_count(cur_melee), 1, "previous melee moves cleanly back to backpack")


func _test_community_supply_and_save_logic() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()
	var roster := CommunityRosterLogic.new()
	var base_stats: Dictionary = StatUpgradeLogic.roll_all_stats()

	var c0: StringName = id_gen.next_id(&"char")
	var c1: StringName = id_gen.next_id(&"char")
	assert_true(roster.recruit_member(c0, "Alpha", &"survivor_01", base_stats, Color.CYAN), "recruits active member")
	assert_true(roster.recruit_member(c1, "Bravo", &"survivor_02", base_stats, Color.ORANGE), "recruits companion member")
	var inv0 := CharacterInventoryLogic.new(c0, templates, id_gen)
	var inv1 := CharacterInventoryLogic.new(c1, templates, id_gen, true, GameDataCatalog.COMPANION_STARTER_MELEE_ID)

	# 1) Snapshot de loadout incluye tint_color y skin_id
	var snap: Dictionary = CommunitySupplyLogic.build_loadout_snapshot(inv0, roster.members[c0])
	assert_eq(snap.get("tint_color"), Color.CYAN, "loadout snapshot injects member tint_color")
	assert_eq(snap.get("skin_id"), &"survivor_01", "loadout snapshot injects member skin_id")

	# 2) Validación y cálculo de medicina: bloquea con vida llena y escala con base_heal_power y healing_efficiency_mult
	assert_eq(inv0.add_item_to_backpack(&"med_medkit", 1), 1, "adds medkit")
	var band_inst: ItemInstanceLogic = inv0.backpack.find_first_instance_by_id(&"med_bandage")
	var mk_inst: ItemInstanceLogic = inv0.backpack.find_first_instance_by_id(&"med_medkit")

	var chk_full: Dictionary = CommunitySupplyLogic.can_use_medicine_item(
		inv0, roster.members[c0], band_inst.instance_id
	)
	assert_false(bool(chk_full["ok"]), "blocks bandage at full HP")

	var chk_mk_full: Dictionary = CommunitySupplyLogic.can_use_medicine_item(
		inv0, roster.members[c0], mk_inst.instance_id
	)
	assert_false(bool(chk_mk_full["ok"]), "blocks medkit at full HP without aura")

	roster.set_member_vitals(c0, 40.0, 100.0)
	var chk_injured: Dictionary = CommunitySupplyLogic.can_use_medicine_item(
		inv0, roster.members[c0], mk_inst.instance_id
	)
	assert_true(bool(chk_injured["ok"]), "allows medkit when member is injured")

	var med_eff: Dictionary = CommunitySupplyLogic.compute_medicine_effect(
		templates[&"med_medkit"] as MedicineData,
		{"base_heal_power": 15.0, "healing_efficiency_mult": 1.25}
	)
	assert_near(float(med_eff["heal"]), (85.0 + 15.0) * 1.25, 0.01, "scales medicine heal by base_heal_power and healing_efficiency_mult")

	# 3) Resolución de botín (medicina y munición con multiplicador y remanente parcial)
	var ammo_before: int = inv0.get_reserve(&"pistol")
	var loot_ammo: Dictionary = CommunitySupplyLogic.resolve_loot_pickup(
		inv0, &"ammo", 10, templates, {"extra_ammo_mult": 1.5}
	)
	assert_eq(int(loot_ammo["added"]), 15, "loot ammo respects extra_ammo_mult")
	assert_eq(int(loot_ammo["remaining"]), 0, "consumes full ammo pickup when space available")
	assert_eq(inv0.get_reserve(&"pistol"), ammo_before + 15, "adds looted ammo to inventory")

	var tight_inv := CharacterInventoryLogic.new(&"c_tight", templates, id_gen, true)
	for existing_id: StringName in tight_inv.backpack.items.keys():
		tight_inv.backpack.remove_item(existing_id)
	# Llenamos toda la grilla salvo 1 celda ocupada parcialmente por 35/50 balas (solo caben 15 más)
	var ammo_max: int = int(templates[&"ammo_pistol"].max_stack)
	for r: int in tight_inv.backpack.unlocked_rows:
		for c: int in GridInventoryLogic.DEFAULT_COLUMNS:
			if r == 0 and c == 0:
				continue
			tight_inv.backpack.add_item(ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", ammo_max), templates)
	tight_inv.backpack.add_item(ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_pistol", ammo_max - 15), templates)
	var partial_ammo: Dictionary = CommunitySupplyLogic.resolve_loot_pickup(
		tight_inv, &"ammo", 20, templates, {"extra_ammo_mult": 1.5}
	)
	assert_eq(int(partial_ammo["added"]), 15, "adds only remaining capacity in tight grid")
	assert_eq(int(partial_ammo["remaining"]), 10, "computes proportional remaining base ammo when partially collected")

	# 4) Sincronización de armas y stats efectivos (inicializa vitales y expande filas)
	assert_eq(inv0.add_item_to_backpack(&"machete", 1), 1, "adds machete for weapon sync")
	assert_true(
		CommunitySupplyLogic.sync_weapons_to_inventory(inv0, &"", &"machete", -1),
		"sync_weapons_to_inventory equips backpack melee"
	)
	assert_eq(inv0.get_equipped_melee_id(), &"machete", "melee weapon synced to machete")

	var eff_res: Dictionary = CommunitySupplyLogic.apply_effective_stats(
		roster, inv0, c0, {"max_hp": 140.0, "carry_stat_rows_bonus": 1}
	)
	assert_true(bool(eff_res["valid"]) and bool(eff_res["emit_vitals"]), "initializes member vitals on first stats sync")
	assert_true(bool(eff_res["rows_changed"]), "detects backpack row expansion on carry bonus")
	assert_near(float(roster.members[c0]["max_hp"]), 140.0, 0.01, "updates member max_hp")

	# 5) Serialización pura de núcleo comunitario (export_core_state / import_core_state)
	var stash := BaseStashLogic.new()
	var stash_item := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_painkiller", 2)
	assert_true(stash.grid.add_item(stash_item, templates), "places item in stash before export")
	var inventories: Dictionary = {c0: inv0, c1: inv1}
	var saved: Dictionary = CommunitySaveLogic.export_core_state(
		id_gen, Vector3(12.0, 0.0, -8.0), roster, stash, inventories
	)
	var id_gen_loaded := IdGenerator.new()
	var restored: Dictionary = CommunitySaveLogic.import_core_state(saved, id_gen_loaded, templates)
	assert_eq(restored["base_position"], Vector3(12.0, 0.0, -8.0), "restores base_position")
	var restored_roster := restored["roster"] as CommunityRosterLogic
	var restored_stash := restored["base_stash"] as BaseStashLogic
	var restored_invs := restored["inventories"] as Dictionary
	assert_eq(restored_roster.get_alive_count(), 2, "restores alive roster count")
	assert_eq(restored_roster.members[c0]["skin_id"], &"survivor_01", "preserves member skin_id across save roundtrip")
	assert_eq(restored_stash.grid.get_total_count(&"med_painkiller"), 2, "restores base stash contents")
	assert_true(restored_invs.has(c0) and restored_invs.has(c1), "restores alive member inventories")
	assert_eq((restored_invs[c0] as CharacterInventoryLogic).get_equipped_melee_id(), &"machete", "preserves equipped melee across save roundtrip")
	assert_eq((restored_invs[c1] as CharacterInventoryLogic).get_equipped_melee_id(), GameDataCatalog.COMPANION_STARTER_MELEE_ID, "preserves companion starter melee across save roundtrip")


func _test_inventory_submodules_armor_weapons_and_serialization() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()
	var backpack := GridInventoryLogic.new(8, 4, 8)
	var armor := InventoryArmorLogic.new(backpack, templates, 4, 8)
	var weapons := InventoryWeaponsLogic.new(templates, backpack, id_gen)

	# 1) InventoryArmorLogic: filas dinámicas y protección al desequipar
	assert_eq(armor.update_grid_capacity(2), 6, "carry stat bonus expands unlocked backpack rows")
	var cargo := ItemInstanceLogic.new(id_gen.next_id(&"eq"), &"eq_legs_cargo", 1)
	assert_true(backpack.add_item(cargo, templates), "stores cargo pants in backpack")
	assert_true(armor.equip_from_backpack(cargo.instance_id), "armor logic equips cargo pants")
	assert_eq(armor.update_grid_capacity(0), 5, "cargo pants keep row 5 unlocked without carry stat")
	var blocker := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"mod_red_dot", 1)
	assert_true(backpack.add_item(blocker, templates, Vector2i(0, 4)), "places item on row 5")
	assert_false(armor.unequip(EquipmentData.EquipSlot.LEGS), "blocks unequip while row 5 occupied")
	assert_true(backpack.move_item(blocker.instance_id, Vector2i(0, 0), templates), "clears row 5")
	assert_true(armor.unequip(EquipmentData.EquipSlot.LEGS), "unequips once row 5 is empty")

	# 2) InventoryWeaponsLogic: equipamiento inicial, mods y munición
	weapons.populate_starting_weapons()
	assert_eq(weapons.get_equipped_ranged_id(), &"pistol", "populates common starter pistol")
	assert_eq(weapons.get_mag(&"pistol"), 15, "initializes starter pistol magazine ammo")
	assert_eq(weapons.add_ammo(&"pistol", 20), 20, "adds reserve ammo stack to backpack")
	assert_eq(weapons.get_reserve(&"pistol"), 20, "tracks added reserve ammo")

	# 3) InventorySerializationLogic: snapshot y dict roundtrip
	var snap: Dictionary = InventorySerializationLogic.build_snapshot(
		&"c_sub", backpack, templates, armor, weapons, {&"med_bandage": 0, &"med_painkiller": 0, &"med_medkit": 0}, 0
	)
	assert_eq(snap.get("equipped_ranged_id"), &"pistol", "snapshot reports equipped ranged weapon")
	var serialized: Dictionary = InventorySerializationLogic.to_dict(&"c_sub", backpack, armor, weapons)

	var bp2 := GridInventoryLogic.new(8, 4, 8)
	var armor2 := InventoryArmorLogic.new(bp2, templates, 4, 8)
	var weapons2 := InventoryWeaponsLogic.new(templates, bp2, IdGenerator.new())
	InventorySerializationLogic.apply_from_dict(serialized, bp2, templates, armor2, weapons2)
	assert_eq(weapons2.get_equipped_ranged_id(), &"pistol", "restores equipped ranged weapon")
	assert_eq(weapons2.get_reserve(&"pistol"), 20, "restores reserve ammo in backpack")

	# 4) GridInventoryLogic.place_displaced_or_restore: coloca desplazado o hace rollback exacto
	var swap_bp := GridInventoryLogic.new(2, 2, 2)
	var old_wpn := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"assault_rifle", 1, 30) # 4x2, no entra en 2x2
	var new_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_red_dot", 1) # 1x1
	assert_true(swap_bp.add_item(new_mod, templates, Vector2i(1, 1)), "places mod at (1,1)")
	assert_true(swap_bp.remove_item(new_mod.instance_id) == new_mod, "removes mod cleanly before swap")
	assert_false(swap_bp.place_displaced_or_restore(new_mod, old_wpn, Vector2i(1, 1), templates), "rolls back when displaced item cannot fit")
	assert_true(swap_bp.items.has(new_mod.instance_id) and new_mod.grid_pos == Vector2i(1, 1), "restores removed item to exact prev_pos on failure")

	var fitting_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_scope_4x", 1) # 1x1
	assert_true(swap_bp.remove_item(new_mod.instance_id) == new_mod, "removes mod for valid swap")
	assert_true(swap_bp.place_displaced_or_restore(new_mod, fitting_mod, Vector2i(1, 1), templates), "places displaced 1x1 mod when grid has space")
	assert_true(swap_bp.items.has(fitting_mod.instance_id) and not swap_bp.items.has(new_mod.instance_id), "keeps displaced item and excludes equipped item")


func _test_progression_and_community_edge_cases() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	# 1) CharacterProgressionLogic: multi-level-up, remanente XP, límites de inversión y from_dict clamping
	var prog := CharacterProgressionLogic.new(&"c_prog_edge")
	assert_false(prog.add_xp(0), "add_xp(0) does nothing")
	assert_false(prog.add_xp(-50), "negative XP is ignored")

	# Nivel 1->2 (220 XP, siguiente 380) + Nivel 2->3 (380 XP, siguiente 600) -> sobran 10 XP en nivel 3
	assert_true(prog.add_xp(610), "multi-level-up succeeds on large XP grant")
	assert_eq(prog.level, 3, "advances two levels from +610 XP")
	assert_eq(prog.xp, 10, "carries over exact XP remainder across levels")
	assert_eq(prog.xp_to_next, 600, "follows 220 + 130*d + 30*d^2 quadratic curve")
	assert_eq(prog.available_skill_points, 3, "awards +1 skill point per level (1 + 2)")
	assert_eq(prog.available_stat_points, 6, "awards +2 stat points per level (2 + 4)")

	var tip1_node: SkillNodeData = prog.find_skill_node(&"breacher_l1")
	assert_true(tip1_node != null, "finds breacher first common left-rail skill node")
	assert_false(prog.can_invest_skill(&"breacher_l1"), "blocks common node before choosing any origin")
	assert_true(prog.invest_skill(&"start_breacher"), "unlocks breacher origin gate freely with 1st skill point")
	for _r: int in tip1_node.max_rank:
		assert_true(prog.invest_skill(&"breacher_l1"), "invests skill up to max_rank")
	assert_false(prog.can_invest_skill(&"breacher_l1"), "blocks investing beyond node.max_rank")
	assert_false(prog.can_invest_stat(&"nonexistent_stat"), "rejects unknown stat_id")

	var clamped_prog: CharacterProgressionLogic = CharacterProgressionLogic.from_dict({
		"char_id": "c_clamp",
		"level": 99,
		"rolled_base_stats": {
			String(StatDefinitionData.STAT_MAX_HP): 1,
			String(StatDefinitionData.STAT_MOBILITY): 99,
		},
		"skill_ranks": {
			"breacher_l1": 99,
			"start_soldier": 1,
			"ghost_skill": 5,
		},
		"stat_upgrade_levels": {
			"invalid_stat": 4,
		},
	})
	assert_eq(clamped_prog.level, clamped_prog.get_max_level(), "from_dict clamps level to max_level")
	assert_eq(int(clamped_prog.rolled_base_stats[StatDefinitionData.STAT_MAX_HP]), clamped_prog.config.stat_roll_min, "from_dict clamps min stat roll to config.stat_roll_min")
	assert_eq(int(clamped_prog.rolled_base_stats[StatDefinitionData.STAT_MOBILITY]), clamped_prog.config.stat_roll_max, "from_dict clamps max stat roll to config.stat_roll_max")
	assert_false(clamped_prog.skill_ranks.has(&"start_breacher"), "from_dict does not inject free origin nodes")
	assert_eq(int(clamped_prog.skill_ranks.get(&"breacher_l1", 0)), tip1_node.max_rank, "from_dict clamps skill rank to max_rank")
	assert_eq(int(clamped_prog.skill_ranks.get(&"start_soldier", 0)), 1, "from_dict preserves valid starting node in classless tree")
	assert_false(clamped_prog.skill_ranks.has(&"ghost_skill"), "from_dict ignores unknown skill IDs")
	assert_false(clamped_prog.stat_upgrade_levels.has(&"invalid_stat"), "from_dict ignores unknown stat IDs")

	# 1b) Árbol compartido (318 nodos Centro -> Afuera en 3 anillos, tope 30 pts): 1 Keystone Arma + 1 Keystone Zona de Utilidad + flex
	var sol_prog := CharacterProgressionLogic.new(&"c_sol_tree", {
		StatDefinitionData.STAT_MAX_HP: 10,
		StatDefinitionData.STAT_MAX_STAMINA: 10,
		StatDefinitionData.STAT_STAMINA_REGEN: 10,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 12,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	})
	for _lv: int in 45:
		sol_prog.add_xp(50000)
	assert_eq(sol_prog.available_skill_points, 30, "max level 30 grants exact 30 skill points budget")

	var arm_a_path: Array[StringName] = [
		&"start_soldier", &"soldier_l1", &"soldier_l2", &"soldier_hub", &"hex2_mid_1",
		&"soldier_ap1", &"soldier_ad1a", &"soldier_am1",
		&"soldier_ap2", &"soldier_ad2a", &"soldier_ad3a", &"soldier_am2",
		&"soldier_ap3", &"soldier_a1", &"soldier_a2", &"soldier_an", &"soldier_ka",
	]
	for sid: StringName in arm_a_path:
		assert_true(sol_prog.invest_skill(sid), "reaches Soldier arm A final (%s) within 17 points" % String(sid))
	assert_eq(sol_prog.available_skill_points, 13, "reaching 1 outer keystone via hex2_mid_1 consumes 17 pts and leaves 13 pts")

	var sol_eff: Dictionary = sol_prog.compute_effective_stats()
	var sol_cat_dmg: Dictionary = sol_eff["ranged_category_damage_mult"] as Dictionary
	var sol_cat_rof: Dictionary = sol_eff["ranged_category_fire_rate_mult"] as Dictionary
	var sol_cat_hs: Dictionary = sol_eff["ranged_category_headshot_mult"] as Dictionary
	var sol_cat_pierce: Dictionary = sol_eff["ranged_category_pierce_count"] as Dictionary
	var sol_tree_pts: Dictionary = sol_eff["tree_attribute_points"] as Dictionary
	assert_near(float(sol_cat_dmg[RangedWeaponData.WeaponCategory.ASSAULT_RIFLE]), 1.65, 0.001, "rifle gets isolated arm A + cluster damage (+65%)")
	assert_near(float(sol_cat_dmg[RangedWeaponData.WeaponCategory.PISTOL]), 1.0, 0.001, "pistol stays at 1.0x without rifle leak")
	assert_near(float(sol_cat_rof[RangedWeaponData.WeaponCategory.ASSAULT_RIFLE]), 1.24, 0.001, "arm A grants +24% assault rifle fire rate")
	assert_near(float(sol_cat_hs[RangedWeaponData.WeaponCategory.ASSAULT_RIFLE]), 2.13, 0.001, "arm A grants +113% assault rifle headshot mult (2.13x)")
	assert_eq(int(sol_cat_pierce[RangedWeaponData.WeaponCategory.ASSAULT_RIFLE]), 0, "Soldier arm A grants 0 pierce (exclusive to Sniper)")
	assert_eq(int(sol_cat_pierce[RangedWeaponData.WeaponCategory.PISTOL]), 0, "pistol has 0 pierce")
	assert_near(float(sol_eff["post_reload_damage_mult"]), 0.0, 0.001, "Soldier Arm A (including soldier_a2) has no post-reload empower")
	assert_eq(int(sol_tree_pts[StatDefinitionData.STAT_MAX_HP]), 3, "start_soldier + l1 + hub grant +3 effective max_hp points")

	# Con 30 pts alcanza 1 Keystone de arma (17 pts) + 1 Keystone de zona lateral (+7 pts = 24) + 6 pts flex
	var util_dist_path: Array[StringName] = [
		&"soldier_l3", &"hex2_0",
		&"zone_mec_l", &"zone_mec_a1", &"zone_mec_a2", &"zone_mec_an", &"zone_mec_ka",
	]
	for sid_u: StringName in util_dist_path:
		assert_true(sol_prog.invest_skill(sid_u), "reaches utility zone keystone (%s)" % String(sid_u))
	assert_eq(sol_prog.available_skill_points, 6, "1 weapon keystone + 1 utility keystone leaves 6 flex points")

	var arm_b_flex: Array[StringName] = [
		&"soldier_bridge", &"soldier_bm1",
		&"soldier_bp2", &"soldier_bd2a", &"soldier_bd3a", &"soldier_bm2",
	]
	for sid_b: StringName in arm_b_flex:
		assert_true(sol_prog.invest_skill(sid_b), "spends remaining 6 flex pts via soldier_bridge (%s)" % String(sid_b))
	assert_eq(sol_prog.available_skill_points, 0, "all 30 skill points spent before second weapon keystone")
	assert_false(sol_prog.can_invest_skill(&"soldier_kb"), "budget blocks adding second weapon keystone on top of weapon + utility keystone")

	# Cruce de anillo exterior (outer_hex3) sin pasar por el centro
	var hex3_prog := CharacterProgressionLogic.new(&"c_hex3_tree")
	for _lv: int in 20:
		hex3_prog.add_xp(50000)
	for hsid: StringName in [
		&"start_soldier", &"soldier_l1", &"soldier_l2", &"soldier_hub", &"hex2_mid_1",
		&"soldier_bp1", &"soldier_bd1b", &"soldier_bm1", &"soldier_bp2",
		&"soldier_bd2b", &"soldier_bd3b", &"soldier_bm2",
		&"hex3_1_l", &"hex3_1_c", &"hex3_1_r", &"raider_am2",
	]:
		assert_true(hex3_prog.invest_skill(hsid), "traverses outer_hex3 cross-bridge cleanly (%s)" % String(hsid))

	# Cruce de anillo medio sin clases + Supervivencia / Medicina (carry rows, base heal & DR)
	var cross_prog := CharacterProgressionLogic.new(&"c_cross_tree", {
		StatDefinitionData.STAT_MAX_HP: 10,
		StatDefinitionData.STAT_MAX_STAMINA: 10,
		StatDefinitionData.STAT_STAMINA_REGEN: 10,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 12,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	})
	for _lv: int in 35:
		cross_prog.add_xp(50000)
	for sid: StringName in [&"start_soldier", &"soldier_l1", &"soldier_l2", &"soldier_l3", &"hex2_0"]:
		assert_true(cross_prog.invest_skill(sid), "reaches middle ring vertex hex2_0 from center origin (%s)" % String(sid))
	assert_true(
		cross_prog.invest_skill(&"hunter_r3") and cross_prog.invest_skill(&"hunter_r2") and cross_prog.invest_skill(&"hunter_r1") and cross_prog.invest_skill(&"start_hunter"),
		"traversing middle ring reaches neighbor sector START without class lock"
	)
	for m_sid: StringName in [&"zone_mec_l", &"zone_mec_a1", &"zone_mec_a2", &"zone_mec_an", &"zone_mec_ka"]:
		var st_m: Dictionary = cross_prog.get_skill_status(m_sid)
		assert_false(bool(st_m["pending_warn"]), "%s Supervivencia/Medicina node has no pending warning" % String(m_sid))
		assert_true(bool(st_m["can_buy"]) and cross_prog.invest_skill(m_sid), "buys %s in Supervivencia/Medicina cluster" % String(m_sid))
	var log_eff: Dictionary = cross_prog.compute_effective_stats()
	assert_eq(int(log_eff["carry_grid_rows"]), 5, "base(4) + zone_mec_an carry_grid_rows(1) = 5 rows")
	assert_near(float(log_eff["base_heal_power"]), 20.0, 0.01, "zone_mec_ka grants +20 base_heal_power")
	assert_near(float(log_eff["healing_efficiency_mult"]), 1.62, 0.01, "Supervivencia/Medicina boosts healing efficiency to 1.62x")
	assert_near(float(log_eff["damage_reduction"]), 0.19, 0.001, "Supervivencia/Medicina + soldier_l3 grants 19% skill damage_reduction")

	# DR multiplicativa (equipo + stats + skill) usando Supervivencia / Medicina
	cross_prog.set_equipment_bonuses({&"damage_reduction_pct": 0.40})
	cross_prog.invest_stat(StatDefinitionData.STAT_DAMAGE_REDUCTION)
	var res_eff_mult: Dictionary = cross_prog.compute_effective_stats()
	var exp_mult_dr: float = 1.0 - (1.0 - 0.40) * (1.0 - 0.045) * (1.0 - 0.19)
	assert_near(float(res_eff_mult["damage_reduction"]), exp_mult_dr, 0.001, "combines eq_dr, stat_dr, and skill_dr multiplicatively")

	# Zona Movimiento / Sigilo (zone_res_*) desde Breacher -> hex2_2
	var mob_prog := CharacterProgressionLogic.new(&"c_mob_zone")
	for _lv: int in 20:
		mob_prog.add_xp(50000)
	for r_sid: StringName in [&"start_breacher", &"breacher_l1", &"breacher_l2", &"breacher_l3", &"hex2_2", &"zone_res_l", &"zone_res_a1", &"zone_res_a2", &"zone_res_an", &"zone_res_ka"]:
		var st_r: Dictionary = mob_prog.get_skill_status(r_sid)
		assert_false(bool(st_r["pending_blocked"]), "%s is not blocked" % String(r_sid))
		assert_true(mob_prog.invest_skill(r_sid), "invests Movimiento/Sigilo path cleanly (%s)" % String(r_sid))
	var mob_eff: Dictionary = mob_prog.compute_effective_stats()
	assert_near(float(mob_eff["noise_mult"]), 0.72, 0.001, "Movimiento/Sigilo reduces noise by 28%")
	assert_near(float(mob_eff["unalerted_damage_mult"]), 0.12, 0.001, "Movimiento/Sigilo adds +12% unalerted damage")
	assert_near(float(mob_eff["on_kill_mobility_boost"]), 0.15, 0.001, "Movimiento/Sigilo grants +15% on-kill mobility boost")

	# Clamp de reload_speed_mult usando config.max_reload_mult
	var greedy_reload := SkillNodeData.new()
	greedy_reload.skill_id = &"test_greedy_reload"
	greedy_reload.max_rank = 1
	greedy_reload.bonuses_per_rank = {"reload_speed_mult": 5.0}
	var rel_tree := SkillTreeData.new()
	rel_tree.nodes = [greedy_reload]
	var rel_prog := CharacterProgressionLogic.new(&"c_rel_clamp", {
		StatDefinitionData.STAT_MAX_HP: 10,
		StatDefinitionData.STAT_MAX_STAMINA: 10,
		StatDefinitionData.STAT_STAMINA_REGEN: 10,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 10,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	}, null, rel_tree)
	assert_true(rel_prog.invest_skill(&"test_greedy_reload"), "invests mock high-reload skill")
	var rel_eff: Dictionary = rel_prog.compute_effective_stats()
	assert_near(float(rel_eff["reload_speed_mult"]), rel_prog.config.max_reload_mult, 0.001, "clamps global reload_speed_mult to config.max_reload_mult")

	# Combate Melee cruzado desde puerta Pistolas -> hex2_4 -> zone_med_*
	var med_prog := CharacterProgressionLogic.new(&"c_med_tree")
	for _lv: int in 20:
		med_prog.add_xp(50000)
	for msid: StringName in [&"start_gunslinger", &"gunslinger_r1", &"gunslinger_r2", &"gunslinger_r3", &"hex2_4", &"zone_med_l", &"zone_med_a1", &"zone_med_a3", &"zone_med_an", &"zone_med_ka"]:
		assert_true(med_prog.invest_skill(msid), "traverses Gunslinger into Combate Melee keystone cleanly (%s)" % String(msid))
	var med_eff: Dictionary = med_prog.compute_effective_stats()
	assert_near(float(med_eff["melee_damage_mult"]), 1.53, 0.01, "Combate Melee keystone path boosts melee damage by +53%")
	assert_near(float(med_eff["melee_speed_mult"]), 1.35, 0.01, "Combate Melee keystone path boosts melee speed by +35%")
	assert_near(float(med_eff["melee_stamina_cost_mult"]), 0.73, 0.001, "Combate Melee reduces melee stamina cost by 27%")
	assert_near(float(med_eff["instant_kill_bonus"]), 0.25, 0.001, "zone_med_ka grants +25% instant_kill_bonus")

	# Melee en anillo medio desde Soldier -> hex2_1 -> zone_mel_* (signo positivo reduce coste de stamina)
	var mel_prog := CharacterProgressionLogic.new(&"c_mel_fix")
	for _lv: int in 15:
		mel_prog.add_xp(50000)
	for mlsid: StringName in [&"start_soldier", &"soldier_r1", &"soldier_r2", &"soldier_r3", &"hex2_1", &"zone_mel_l", &"zone_mel_a1", &"zone_mel_a3"]:
		assert_true(mel_prog.invest_skill(mlsid), "invests melee path (%s)" % String(mlsid))
	var mel_eff: Dictionary = mel_prog.compute_effective_stats()
	assert_near(float(mel_eff["melee_stamina_cost_mult"]), 0.73, 0.001, "zone_mel_a1 + zone_mel_a3 reduce melee stamina cost by 27%")
	assert_near(float(mel_eff["melee_damage_mult"]), 1.18, 0.001, "hex2_1 + zone_mel_l boost melee damage by 18%")

	# 1c) Identidades únicas por arma (Etapa 1): Sniper pierce, Ballesta 3 virotes/recarga, Subfusil cuerpo/movimiento, Escopeta cono+perdigones, Pistola cargador/represalia, Rifle post-reload solo kb
	var ranged_catalog: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var xbow_data: RangedWeaponData = ranged_catalog.get(&"crossbow", null) as RangedWeaponData
	assert_true(xbow_data != null and xbow_data.magazine_size == 3, "Crossbow magazine_size is 3 bolts in Stage 1")

	var sniper_prog := CharacterProgressionLogic.new(&"c_sniper_id")
	for _lv: int in 25:
		sniper_prog.add_xp(50000)
	for ssid: StringName in [
		&"start_sniper", &"sniper_l1", &"sniper_l2", &"sniper_hub", &"hex2_mid_5",
		&"sniper_ap1", &"sniper_ad1a", &"sniper_am1", &"sniper_ap2", &"sniper_ad2a",
		&"sniper_ad3a", &"sniper_am2", &"sniper_ap3", &"sniper_a1", &"sniper_a2", &"sniper_an", &"sniper_ka",
	]:
		assert_true(sniper_prog.invest_skill(ssid), "invests Sniper Arm A (%s)" % String(ssid))
	var snp_eff: Dictionary = sniper_prog.compute_effective_stats()
	assert_eq(int((snp_eff["ranged_category_pierce_count"] as Dictionary)[RangedWeaponData.WeaponCategory.SNIPER]), 4, "Sniper Arm A grants +4 total pierce (+1/+1/+2)")
	assert_eq(int((snp_eff["ranged_category_pierce_count"] as Dictionary)[RangedWeaponData.WeaponCategory.BOW_CROSSBOW]), 0, "Crossbow inherits 0 Sniper pierce")

	var hunter_prog := CharacterProgressionLogic.new(&"c_hunter_id")
	for _lv: int in 25:
		hunter_prog.add_xp(50000)
	for htid: StringName in [
		&"start_hunter", &"hunter_l1", &"hunter_l2", &"hunter_hub", &"hex2_mid_0",
		&"hunter_ap1", &"hunter_ad1a", &"hunter_am1", &"hunter_ap2", &"hunter_ad2a",
		&"hunter_ad3a", &"hunter_am2", &"hunter_ap3", &"hunter_a1", &"hunter_a2", &"hunter_an", &"hunter_ka",
	]:
		assert_true(hunter_prog.invest_skill(htid), "invests Hunter Arm A (%s)" % String(htid))
	var hnt_eff: Dictionary = hunter_prog.compute_effective_stats()
	assert_eq(int((hnt_eff["ranged_category_pierce_count"] as Dictionary)[RangedWeaponData.WeaponCategory.BOW_CROSSBOW]), 0, "Hunter Arm A has 0 pierce")
	assert_near(float((hnt_eff["ranged_category_reload_mult"] as Dictionary)[RangedWeaponData.WeaponCategory.BOW_CROSSBOW]), 1.92, 0.001, "Hunter Arm A stays within max_reload_mult cap (1.92x)")

	var raider_a_prog := CharacterProgressionLogic.new(&"c_raider_a")
	var raider_b_prog := CharacterProgressionLogic.new(&"c_raider_b")
	for _lv: int in 25:
		raider_a_prog.add_xp(50000)
		raider_b_prog.add_xp(50000)
	for rsid: StringName in [
		&"start_raider", &"raider_l1", &"raider_l2", &"raider_hub", &"hex2_mid_2",
		&"raider_ap1", &"raider_ad1a", &"raider_am1", &"raider_ap2", &"raider_ad2a",
		&"raider_ad3a", &"raider_am2", &"raider_ap3", &"raider_a1", &"raider_a2", &"raider_an", &"raider_ka",
	]:
		assert_true(raider_a_prog.invest_skill(rsid), "invests Raider Arm A (%s)" % String(rsid))
	for rbid: StringName in [
		&"start_raider", &"raider_l1", &"raider_l2", &"raider_hub", &"hex2_mid_2",
		&"raider_bp1", &"raider_bd1a", &"raider_bm1", &"raider_bp2", &"raider_bd2a",
		&"raider_bd3a", &"raider_bm2", &"raider_bp3", &"raider_b1", &"raider_b2", &"raider_bn", &"raider_kb",
	]:
		assert_true(raider_b_prog.invest_skill(rbid), "invests Raider Arm B (%s)" % String(rbid))
	var rai_a_eff: Dictionary = raider_a_prog.compute_effective_stats()
	var rai_b_eff: Dictionary = raider_b_prog.compute_effective_stats()
	assert_near(float((rai_a_eff["ranged_category_body_mult"] as Dictionary)[RangedWeaponData.WeaponCategory.SMG]), 1.98, 0.001, "Raider Arm A grants +98% SMG body damage")
	assert_near(float(rai_b_eff["post_dodge_damage_mult"]), 0.0, 0.001, "Raider Arm B uses sprint/close-range mobility instead of post-dodge")
	assert_near(float(rai_b_eff["close_range_damage_mult"]), 0.47, 0.001, "Raider Arm B grants close-range burst damage")

	var breacher_prog := CharacterProgressionLogic.new(&"c_breacher_id")
	for _lv: int in 25:
		breacher_prog.add_xp(50000)
	for bsid: StringName in [
		&"start_breacher", &"breacher_l1", &"breacher_l2", &"breacher_hub", &"hex2_mid_3",
		&"breacher_ap1", &"breacher_ad1a", &"breacher_am1", &"breacher_ap2", &"breacher_ad2a",
		&"breacher_ad3a", &"breacher_am2", &"breacher_ap3", &"breacher_a1", &"breacher_a2", &"breacher_an", &"breacher_ka",
	]:
		assert_true(breacher_prog.invest_skill(bsid), "invests Breacher Arm A (%s)" % String(bsid))
	var brc_eff: Dictionary = breacher_prog.compute_effective_stats()
	assert_eq(int((brc_eff["ranged_category_pellets_bonus"] as Dictionary)[RangedWeaponData.WeaponCategory.SHOTGUN]), 6, "Breacher Arm A grants +6 bonus pellets")
	assert_near(float((brc_eff["ranged_category_spread_mult"] as Dictionary)[RangedWeaponData.WeaponCategory.SHOTGUN]), 1.85, 0.001, "Breacher Arm A widens shotgun spread cone to 1.85x")

	var gun_a_prog := CharacterProgressionLogic.new(&"c_gun_a")
	var gun_b_prog := CharacterProgressionLogic.new(&"c_gun_b")
	for _lv: int in 25:
		gun_a_prog.add_xp(50000)
		gun_b_prog.add_xp(50000)
	for gaid: StringName in [
		&"start_gunslinger", &"gunslinger_l1", &"gunslinger_l2", &"gunslinger_hub", &"hex2_mid_4",
		&"gunslinger_ap1", &"gunslinger_ad1a", &"gunslinger_am1", &"gunslinger_ap2", &"gunslinger_ad2a",
		&"gunslinger_ad3a", &"gunslinger_am2", &"gunslinger_ap3", &"gunslinger_a1", &"gunslinger_a2", &"gunslinger_an", &"gunslinger_ka",
	]:
		assert_true(gun_a_prog.invest_skill(gaid), "invests Gunslinger Arm A (%s)" % String(gaid))
	for gbid: StringName in [
		&"start_gunslinger", &"gunslinger_l1", &"gunslinger_l2", &"gunslinger_hub", &"hex2_mid_4",
		&"gunslinger_bp1", &"gunslinger_bd1a", &"gunslinger_bm1", &"gunslinger_bp2", &"gunslinger_bd2a",
		&"gunslinger_bd3a", &"gunslinger_bm2", &"gunslinger_bp3", &"gunslinger_b1", &"gunslinger_b2", &"gunslinger_bn", &"gunslinger_kb",
	]:
		assert_true(gun_b_prog.invest_skill(gbid), "invests Gunslinger Arm B (%s)" % String(gbid))
	var gun_a_eff: Dictionary = gun_a_prog.compute_effective_stats()
	var gun_b_eff: Dictionary = gun_b_prog.compute_effective_stats()
	assert_near(float((gun_a_eff["ranged_category_magazine_mult"] as Dictionary)[RangedWeaponData.WeaponCategory.PISTOL]), 2.00, 0.001, "Gunslinger Arm A reaches 2.00x pistol magazine cap")
	assert_near(float(gun_b_eff["post_dodge_damage_mult"]), 1.10, 0.001, "Gunslinger Arm B grants +110% single-shot dodge retaliation")
	assert_eq(int(gun_b_eff["post_dodge_empower_shots"]), 0, "Gunslinger Arm B keeps single-shot retaliation (no extra empower shots)")

	var sol_b_prog := CharacterProgressionLogic.new(&"c_sol_b")
	for _lv: int in 25:
		sol_b_prog.add_xp(50000)
	for sbid: StringName in [
		&"start_soldier", &"soldier_l1", &"soldier_l2", &"soldier_hub", &"hex2_mid_1",
		&"soldier_bp1", &"soldier_bd1a", &"soldier_bm1", &"soldier_bp2", &"soldier_bd2a",
		&"soldier_bd3a", &"soldier_bm2", &"soldier_bp3", &"soldier_b1", &"soldier_b2", &"soldier_bn", &"soldier_kb",
	]:
		assert_true(sol_b_prog.invest_skill(sbid), "invests Soldier Arm B (%s)" % String(sbid))
	var sol_b_eff: Dictionary = sol_b_prog.compute_effective_stats()
	assert_near(float(sol_b_eff["post_reload_damage_mult"]), 0.35, 0.001, "post_reload_damage_mult resides exclusively on Soldier kb keystone")
	assert_eq(int(sol_b_eff["post_reload_empower_shots"]), 3, "Soldier kb grants 3 post-reload empowered shots")

	# 1b) ProgressionService: XP solo por mutant_common (30) y mutant_tank (130), umbral Lv2=220
	var prog_svc := ProgressionService.new()
	var svc_prog: CharacterProgressionLogic = prog_svc.register_character(&"c_xp")
	prog_svc.active_char_id = &"c_xp"
	prog_svc._on_entity_died(&"z_1", EntityTags.TYPE_MUTANT_COMMON, Vector3.ZERO)
	assert_eq(svc_prog.xp, 30, "mutant_common awards 30 XP to active character")
	prog_svc._on_entity_died(&"z_2", EntityTags.TYPE_MUTANT_TANK, Vector3.ZERO)
	assert_eq(svc_prog.level, 1, "160 XP remains at level 1 under 220 XP curve")
	assert_eq(svc_prog.xp, 160, "accumulates 160 XP before level 2")
	prog_svc._on_entity_died(&"z_3", EntityTags.TYPE_MUTANT_COMMON, Vector3.ZERO)
	prog_svc._on_entity_died(&"z_4", EntityTags.TYPE_MUTANT_COMMON, Vector3.ZERO)
	assert_eq(svc_prog.level, 2, "220 total XP levels up to 2")
	assert_eq(svc_prog.xp, 0, "exact 220 XP leaves 0 remainder")
	prog_svc._on_entity_died(&"comp_1", EntityTags.TYPE_COMPANION, Vector3.ZERO)
	prog_svc._on_entity_died(&"other_1", &"neutral_prop", Vector3.ZERO)
	assert_eq(svc_prog.level, 2, "non-mutant entity deaths grant no XP")
	assert_eq(svc_prog.xp, 0, "XP unchanged for non-mutant deaths")
	prog_svc._on_entity_died(&"z_cr", EntityTags.TYPE_MUTANT_CRAWLER, Vector3.ZERO)
	assert_eq(svc_prog.xp, 35, "mutant_crawler awards 35 XP to active character")
	prog_svc._on_entity_died(&"z_lg", EntityTags.TYPE_MUTANT_LONG, Vector3.ZERO)
	assert_eq(svc_prog.xp, 85, "mutant_long awards 50 XP to active character")
	prog_svc.free()

	# 2) CommunityRosterLogic: validación atómica en set_companions, quick_cycle y filtros de descanso
	var roster := CommunityRosterLogic.new()
	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	for cid: StringName in [&"c0", &"c1", &"c2", &"c3", &"c4"]:
		assert_true(roster.recruit_member(cid, String(cid), &"survivor_01", stats, Color.WHITE), "recruits member %s" % String(cid))

	var empty_cycle: Dictionary = roster.quick_cycle_companion()
	assert_false(bool(empty_cycle["changed"]), "quick_cycle_companion no-ops when companion list empty")

	var valid_comps: Array[StringName] = [&"c1"]
	assert_true(roster.set_companions(valid_comps), "sets valid companion")
	var too_many: Array[StringName] = [&"c1", &"c2", &"c3"]
	assert_false(roster.set_companions(too_many), "rejects > MAX_COMPANIONS atomically")
	var dup_comp: Array[StringName] = [&"c1", &"c1"]
	assert_false(roster.set_companions(dup_comp), "rejects duplicate companion IDs")
	var self_comp: Array[StringName] = [&"c0"]
	assert_false(roster.set_companions(self_comp), "rejects active char as companion")
	roster.mark_dead_permanently(&"c4")
	var dead_comp: Array[StringName] = [&"c4"]
	assert_false(roster.set_companions(dead_comp), "rejects dead member as companion")
	assert_eq(roster.companion_ids.size(), 1, "failed set_companions preserves prior list")
	assert_eq(roster.companion_ids[0], &"c1", "failed set_companions keeps c1 intact")

	roster.set_member_vitals(&"c0", 40.0, 100.0) # activo: no descansa en base
	roster.set_member_vitals(&"c1", 40.0, 100.0) # acompañante: no descansa en base
	roster.set_member_vitals(&"c2", 100.0, 100.0) # en base, vida llena
	roster.set_member_vitals(&"c3", 50.0, 100.0) # en base, herido
	var rested_healed: Array[StringName] = roster.heal_base_members_list(10.0)
	assert_eq(rested_healed.size(), 1, "heals only wounded living members resting in base")
	assert_eq(rested_healed[0], &"c3", "skips active, companion, full-HP and dead members")

	var cycled: Dictionary = roster.quick_cycle_companion()
	assert_true(bool(cycled["changed"]) and roster.active_char_id == &"c1", "quick_cycle_companion promotes first companion")

	# 3) BaseStashLogic: rollback atómico cuando destino (baúl o mochila) está lleno
	var full_stash := BaseStashLogic.new(1, 1)
	var blocker_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_red_dot", 1)
	assert_true(full_stash.add_item(blocker_mod, templates, Vector2i(0, 0)), "fills 1x1 stash")

	var test_inv := CharacterInventoryLogic.new(&"c_stash", templates, id_gen, false)
	var extra_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_scope_4x", 1)
	assert_true(test_inv.backpack.add_item(extra_mod, templates, Vector2i(2, 1)), "places 1x1 mod at (2,1)")
	assert_false(full_stash.deposit_from_character(test_inv, extra_mod.instance_id), "deposit rolls back when stash is full")
	assert_true(test_inv.backpack.items.has(extra_mod.instance_id), "re-inserts item back in backpack on deposit rollback")
	assert_eq(extra_mod.grid_pos, Vector2i(2, 1), "restores original backpack grid_pos on deposit rollback")

	test_inv.backpack.remove_item(extra_mod.instance_id)
	for ry: int in [0, 2]:
		for rx: int in [0, 4]:
			var filler := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"assault_rifle", 1, 30)
			assert_true(test_inv.backpack.add_item(filler, templates, Vector2i(rx, ry)), "fills 8x4 backpack quadrant")
	assert_false(full_stash.withdraw_to_character(test_inv, blocker_mod.instance_id), "withdraw rolls back when backpack is full")
	assert_true(full_stash.grid.items.has(blocker_mod.instance_id), "keeps item in stash on withdraw rollback")
	assert_eq(blocker_mod.grid_pos, Vector2i(0, 0), "restores original stash grid_pos on withdraw rollback")

	# 4) InventoryArmorLogic: swap que reduce filas bloqueado si fila 5 está ocupada + apply_from_dict vacío limpia slots
	var armor_bp := GridInventoryLogic.new(8, 4, 8)
	var armor_logic := InventoryArmorLogic.new(armor_bp, templates, 4, 8)
	var cargo := ItemInstanceLogic.new(id_gen.next_id(&"eq"), &"eq_legs_cargo", 1)
	assert_true(armor_bp.add_item(cargo, templates, Vector2i(0, 0)), "adds cargo pants")
	assert_true(armor_logic.equip_from_backpack(cargo.instance_id), "equips cargo pants giving row 5")
	var row5_mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_bipod", 1)
	assert_true(armor_bp.add_item(row5_mod, templates, Vector2i(0, 4)), "occupies row 5")
	var jeans := ItemInstanceLogic.new(id_gen.next_id(&"eq"), &"eq_legs_jeans", 1)
	assert_true(armor_bp.add_item(jeans, templates, Vector2i(1, 0)), "places non-bonus jeans at (1,0)")
	assert_false(armor_logic.equip_from_backpack(jeans.instance_id), "blocks swapping away cargo bonus while row 5 is occupied")
	assert_eq((armor_logic.equipped_armor[EquipmentData.EquipSlot.LEGS] as ItemInstanceLogic).item_id, &"eq_legs_cargo", "rollback preserves equipped cargo pants")
	assert_true(armor_bp.items.has(jeans.instance_id) and jeans.grid_pos == Vector2i(1, 0), "rollback restores jeans at original grid_pos")
	assert_eq(armor_bp.unlocked_rows, 5, "rollback keeps row 5 unlocked")

	armor_logic.apply_from_dict({}, 0)
	assert_true(armor_logic.equipped_armor[EquipmentData.EquipSlot.LEGS] == null, "apply_from_dict({}) clears previously equipped armor")

	# 5) InventoryWeaponsLogic: desplazamiento de mod en mismo socket y rollback en mochila sin espacio para el arma desplazada
	var mod_bp := GridInventoryLogic.new(8, 4, 8)
	var wpn_logic := InventoryWeaponsLogic.new(templates, mod_bp, id_gen)
	wpn_logic.populate_starting_weapons()
	wpn_logic.primary_weapon = ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"assault_rifle", 1, 30)
	var rdot := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_red_dot", 1)
	var acog := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_scope_4x", 1)
	assert_true(mod_bp.add_item(rdot, templates) and mod_bp.add_item(acog, templates), "adds two optics to backpack")
	assert_true(wpn_logic.attach_mod_to_ranged_slot(0, rdot.instance_id), "attaches first optic")
	assert_true(wpn_logic.attach_mod_to_ranged_slot(0, acog.instance_id), "swaps optic on same socket")
	assert_eq((wpn_logic.primary_weapon.installed_mods[int(WeaponModData.ModSlotType.OPTIC)] as ItemInstanceLogic).item_id, &"mod_scope_4x", "new optic installed")
	assert_true(mod_bp.items.has(rdot.instance_id), "displaced optic returns cleanly to backpack")

	var tiny_bp := GridInventoryLogic.new(2, 2, 2)
	var tiny_wpn := InventoryWeaponsLogic.new(templates, tiny_bp, id_gen)
	tiny_wpn.primary_weapon = ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"assault_rifle", 1, 30) # 4x2
	var side_pistol := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"pistol", 1, 15) # 2x2
	assert_true(tiny_bp.add_item(side_pistol, templates, Vector2i(0, 0)), "fits 2x2 pistol in tiny 2x2 backpack")
	assert_false(tiny_wpn.equip_ranged_from_backpack(side_pistol.instance_id, 0), "blocks equip swap when 4x2 displaced rifle cannot fit in 2x2 grid")
	assert_eq(tiny_wpn.primary_weapon.item_id, &"assault_rifle", "rollback keeps assault rifle equipped")
	assert_true(tiny_bp.items.has(side_pistol.instance_id) and side_pistol.grid_pos == Vector2i(0, 0), "rollback restores pistol to (0,0)")

	tiny_wpn.apply_from_dict({})
	assert_true(tiny_wpn.primary_weapon == null and tiny_wpn.secondary_weapon == null and tiny_wpn.melee_weapon == null, "weapons apply_from_dict({}) clears all slots")

	# 6) Clamps explícitos de filas de carga: skill <= 2, equipo <= 3, total <= 13
	var greedy_skill := SkillNodeData.new()
	greedy_skill.skill_id = &"test_greedy_carry"
	greedy_skill.max_rank = 1
	greedy_skill.bonuses_per_rank = {"carry_grid_rows": 5}
	var clamp_tree := SkillTreeData.new()
	clamp_tree.nodes = [greedy_skill]

	var clamp_prog := CharacterProgressionLogic.new(&"c_carry_clamp", {
		StatDefinitionData.STAT_MAX_HP: 10,
		StatDefinitionData.STAT_MAX_STAMINA: 10,
		StatDefinitionData.STAT_STAMINA_REGEN: 10,
		StatDefinitionData.STAT_MOBILITY: 10,
		StatDefinitionData.STAT_CARRY_CAPACITY: 10,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	}, null, clamp_tree)
	assert_true(clamp_prog.invest_skill(&"test_greedy_carry"), "invests mock high-carry skill")
	clamp_prog.set_equipment_bonuses({&"carry_grid_rows_bonus": 6.0})
	var clamped_carry_eff: Dictionary = clamp_prog.compute_effective_stats()
	assert_eq(int(clamped_carry_eff["carry_stat_rows_bonus"]), 2, "clamps skill carry rows bonus to max 2")
	assert_eq(int(clamped_carry_eff["carry_grid_rows"]), 9, "base(4) + skill_clamped(2) + eq_clamped(3) = 9 rows")

	# Clamps en InventoryArmorLogic aunque dos piezas sumen > 3 filas
	var eq_body_bag := EquipmentData.new()
	eq_body_bag.item_id = &"test_body_bag"
	eq_body_bag.slot = EquipmentData.EquipSlot.BODY
	eq_body_bag.carry_grid_rows_bonus = 3
	var eq_legs_bag := EquipmentData.new()
	eq_legs_bag.item_id = &"test_legs_bag"
	eq_legs_bag.slot = EquipmentData.EquipSlot.LEGS
	eq_legs_bag.carry_grid_rows_bonus = 3
	var custom_templates: Dictionary = templates.duplicate()
	custom_templates[&"test_body_bag"] = eq_body_bag
	custom_templates[&"test_legs_bag"] = eq_legs_bag
	var eq_clamp_bp := GridInventoryLogic.new(8, 4, 13)
	var eq_clamp_armor := InventoryArmorLogic.new(eq_clamp_bp, custom_templates, 4, 13)
	eq_clamp_armor.equipped_armor[EquipmentData.EquipSlot.BODY] = ItemInstanceLogic.new(&"eq_b", &"test_body_bag", 1)
	eq_clamp_armor.equipped_armor[EquipmentData.EquipSlot.LEGS] = ItemInstanceLogic.new(&"eq_l", &"test_legs_bag", 1)
	assert_near(float(eq_clamp_armor.get_equipment_modifiers()[&"carry_grid_rows_bonus"]), 3.0, 0.001, "InventoryArmorLogic clamps equipment carry bonus to 3 rows")
	assert_eq(eq_clamp_armor.compute_target_rows(), 7, "InventoryArmorLogic computes 4 + 3 = 7 target rows")


func _test_phase_a_movable_stash_chest_and_base_zone() -> void:
	# 1) Catálogo y reglas de protección del ítem Cofre Base (2x3)
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var chest_tmpl: DeployableItemData = templates.get(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, null) as DeployableItemData
	assert_true(chest_tmpl != null, "catalog loads base_stash_chest DeployableItemData")
	assert_eq(GameDataCatalog.get_item_grid_size(chest_tmpl), Vector2i(2, 3), "base_stash_chest occupies 2x3 grid cells")
	assert_eq(GameDataCatalog.get_item_max_stack(chest_tmpl), 1, "base_stash_chest has max_stack 1")
	assert_false(GameDataCatalog.is_item_droppable(chest_tmpl), "base_stash_chest cannot be dropped")
	assert_false(GameDataCatalog.is_item_sellable(chest_tmpl), "base_stash_chest cannot be sold")
	assert_false(GameDataCatalog.can_store_item_in_stash(chest_tmpl), "base_stash_chest cannot be stored inside stash")

	# 2) BaseStashLogic bloquea guardar el cofre dentro del baúl y expone is_empty()
	var id_gen := IdGenerator.new()
	var stash := BaseStashLogic.new()
	assert_true(stash.is_empty(), "new BaseStashLogic starts empty")
	var inv := CharacterInventoryLogic.new(&"c_chest_guard", templates, id_gen, false)
	assert_eq(inv.add_item_to_backpack(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, 1), 1, "adds chest to backpack")
	var chest_inst: ItemInstanceLogic = inv.backpack.find_first_instance_by_id(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
	assert_true(chest_inst != null, "finds chest instance in backpack")
	assert_false(stash.deposit_from_character(inv, chest_inst.instance_id), "blocks depositing chest inside stash")
	assert_false(stash.add_item(ItemInstanceLogic.new(id_gen.next_id(&"itm"), GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, 1), templates), "blocks direct add_item of chest into stash")
	assert_true(inv.backpack.items.has(chest_inst.instance_id), "chest stays in backpack after blocked deposit")
	assert_true(stash.is_empty(), "stash remains empty after blocked deposit")

	# 3) CommunitySaveLogic mantiene default base_placed = false y persiste true/false
	var roster := CommunityRosterLogic.new()
	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	roster.recruit_member(&"c_s0", "Mara", &"survivor_01", stats, Color.WHITE)
	var saved_unplaced: Dictionary = CommunitySaveLogic.export_core_state(
		id_gen, Vector3.ZERO, roster, stash, {&"c_s0": inv}, false
	)
	var restored_unplaced: Dictionary = CommunitySaveLogic.import_core_state(saved_unplaced, IdGenerator.new(), templates)
	assert_false(bool(restored_unplaced["base_placed"]), "restores base_placed = false when saved unplaced")

	var legacy_dict: Dictionary = saved_unplaced.duplicate()
	legacy_dict.erase("base_placed")
	var restored_legacy: Dictionary = CommunitySaveLogic.import_core_state(legacy_dict, IdGenerator.new(), templates)
	assert_false(bool(restored_legacy["base_placed"]), "defaults base_placed = false when field is omitted")

	# 4) CommunityService: zona dinámica, recoger con validación (vacío + 2x3), colocar y rescate por muerte
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root := Node3D.new()
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var comm := CommunityService.new()
	var player := Node3D.new()
	root.add_child(comm)
	root.add_child(player)
	comm.bind_player_node(player)

	assert_false(comm.base_placed, "CommunityService defaults base_placed = false")
	var zone_events: Array[Dictionary] = []
	comm.base_zone_changed.connect(func(placed: bool, bpos: Vector3) -> void:
		zone_events.append({"placed": placed, "pos": bpos})
	)

	var c0: StringName = comm.recruit_survivor("Lia", &"survivor_01", stats, Color.WHITE)
	var c1: StringName = comm.recruit_survivor("Nico", &"survivor_02", stats, Color.WHITE)
	assert_true(c0 != &"" and c1 != &"", "recruits two survivors for chest tests")

	assert_false(comm.is_player_in_base(), "is_player_in_base is false when base is not placed")
	assert_true(comm.grant_stash_chest_to_character(c0), "grants unique chest to active survivor at new game")
	assert_true(comm.has_stash_chest_in_inventory(c0), "active survivor carries granted chest")
	assert_false(comm.grant_stash_chest_to_character(c1), "blocks granting duplicate chest to second survivor")

	var chest_pos := Vector3(35.0, 0.0, -18.0)
	player.global_position = chest_pos + Vector3(1.5, 0.0, 0.0)
	assert_true(comm.consume_stash_chest_from_inventory(c0, chest_pos), "consumes chest from backpack on placement")
	assert_false(comm.has_stash_chest_in_inventory(c0), "removes chest item from backpack once placed")
	assert_true(comm.base_placed, "base_placed becomes true when chest is placed")
	assert_eq(comm.base_position, chest_pos, "base_position moves to placed chest position")
	assert_true(comm.is_player_in_base(), "player near new chest position is inside base zone")

	player.global_position = chest_pos + Vector3(30.0, 0.0, 0.0)
	assert_false(comm.is_player_in_base(), "player > 22m from dynamic base_position is outside base zone")
	player.global_position = chest_pos

	# Bloqueo si el baúl tiene ítems
	comm.base_stash.grid.add_stackable(&"mat_scrap", 5, comm.get_item_templates(), comm.id_gen)
	var chk_non_empty: Dictionary = comm.can_pickup_stash_chest(c0)
	assert_false(bool(chk_non_empty["allowed"]), "blocks picking up chest while stash contains items")
	var pickup_non_empty: Dictionary = comm.pickup_stash_chest_to_inventory(c0, false)
	assert_false(bool(pickup_non_empty["ok"]), "pickup returns ok = false when stash is not empty")

	# Vaciar baúl pero llenar mochila para probar falta de espacio 2x3
	comm.base_stash.grid.consume_item_quantity(&"mat_scrap", 5, comm.get_item_templates())
	assert_true(comm.base_stash.is_empty(), "stash is empty after withdrawing scrap")
	var c0_inv: CharacterInventoryLogic = comm.get_inventory(c0)
	var filler_ids: Array[StringName] = []
	for ry: int in c0_inv.backpack.unlocked_rows:
		for rx: int in c0_inv.backpack.columns:
			if c0_inv.backpack.can_place_at(Vector2i(rx, ry), Vector2i.ONE):
				var f_inst := ItemInstanceLogic.new(comm.id_gen.next_id(&"fill"), &"med_bandage", 1)
				if c0_inv.backpack.add_item(f_inst, comm.get_item_templates(), Vector2i(rx, ry)):
					filler_ids.append(f_inst.instance_id)
	var chk_full_bp: Dictionary = comm.can_pickup_stash_chest(c0)
	assert_false(bool(chk_full_bp["allowed"]), "blocks picking up chest without 2x3 space in backpack")

	# Liberar celdas para que quepa 2x3 y recoger
	for fid: StringName in filler_ids:
		c0_inv.backpack.remove_item(fid, comm.get_item_templates())
	var pickup_ok: Dictionary = comm.pickup_stash_chest_to_inventory(c0, false)
	assert_true(bool(pickup_ok["ok"]), "picks up empty chest when backpack has 2x3 space")
	assert_false(comm.base_placed, "deactivates base zone on chest pickup")
	assert_false(comm.is_player_in_base(), "is_player_in_base is false after chest pickup")
	assert_true(comm.has_stash_chest_in_inventory(c0), "returns 2x3 chest item to backpack on pickup")
	assert_eq(zone_events.size(), 2, "emits base_zone_changed transitions cleanly")

	# Roundtrip save/load desde CommunityService manteniendo estado desarmado
	var exported_comm: Dictionary = comm.export_state()
	var comm2 := CommunityService.new()
	root.add_child(comm2)
	comm2.import_state(exported_comm)
	assert_false(comm2.base_placed, "CommunityService save/load preserves unplaced base state")
	assert_true(comm2.has_stash_chest_in_inventory(c0), "CommunityService save/load preserves chest in backpack")

	# Muerte permanente del portador: transfiere el cofre al siguiente superviviente vivo (c1)
	comm2.kill_member_permanently(c0)
	assert_eq(comm2.roster.active_char_id, c1, "promotes surviving member on permadeath")
	assert_true(comm2.has_stash_chest_in_inventory(c1), "rescues unique chest from dead survivor to next active member")

	if tree != null and tree.root != null:
		tree.root.remove_child(root)
	root.free()


func _test_unified_mutant_xp_and_levelup_notification() -> void:
	var xp_map: Dictionary = GameDataCatalog.load_mutant_xp_by_entity_type()
	assert_eq(int(xp_map.get(&"mutant_common", 0)), 30, "common archetype XP is 30")
	assert_eq(int(xp_map.get(&"mutant_crawler", 0)), 35, "crawler archetype XP is 35")
	assert_eq(int(xp_map.get(&"mutant_long", 0)), 50, "long archetype XP is 50")
	assert_eq(int(xp_map.get(&"mutant_tank", 0)), 130, "tank archetype XP is 130")

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root := Node.new()
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var ps := ProgressionService.new()
	root.add_child(ps)
	assert_eq(ps.get_xp_reward_for_entity(&"mutant_crawler"), 35, "ProgressionService reads crawler XP from catalog")
	assert_eq(ps.get_xp_reward_for_entity(&"mutant_long"), 50, "ProgressionService reads long XP from catalog")

	ps.register_character(&"c_xp_active", {})
	ps.register_character(&"c_xp_bench", {})
	ps.active_char_id = &"c_xp_active"

	var notes: Array[String] = []
	var cb := func(msg: String) -> void:
		notes.append(msg)
	EventBus.system_notification.connect(cb)

	# 2x tank (260 XP >= 220 requerido) debe subir a nivel 2 solo al activo y emitir banner
	ps._on_entity_died(&"z1", &"mutant_tank", Vector3.ZERO)
	ps._on_entity_died(&"z2", &"mutant_tank", Vector3.ZERO)
	var active_prog: CharacterProgressionLogic = ps.get_profile(&"c_xp_active")
	var bench_prog: CharacterProgressionLogic = ps.get_profile(&"c_xp_bench")
	assert_eq(active_prog.level, 2, "active survivor levels up from unified mutant XP")
	assert_eq(bench_prog.level, 1, "benched survivor does not receive combat XP")
	assert_true(not notes.is_empty() and notes[0].contains("NIVEL 2"), "level up emits system_notification banner")

	if EventBus.system_notification.is_connected(cb):
		EventBus.system_notification.disconnect(cb)
	if tree != null and tree.root != null:
		tree.root.remove_child(root)
	root.free()

