class_name TestProgressionAndCommunity
extends TestCaseBase


func run() -> void:
	_test_baldurs_gate_stat_roller()
	_test_poe_skill_tree_and_shared_stats()
	_test_medic_and_mechanic_roles_and_blueprints()
	_test_character_inventory_and_weapon_locks()
	_test_community_roster_switching_base_heal_and_permadeath()
	_test_all_8_classes_and_dense_trees()


func _test_baldurs_gate_stat_roller() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var stats: Dictionary = StatRollerLogic.roll_all_stats(rng)
	assert_eq(stats.size(), 6, "rolls exactly 6 basic stats without stealth")
	assert_false(stats.has(&"stealth"), "no stealth stat present")
	for stat_id: StringName in StatRollerLogic.STAT_ORDER:
		var v: int = int(stats[stat_id])
		assert_true(v >= 3 and v <= 18, "4d6 drop lowest within 3..18 range")


func _test_poe_skill_tree_and_shared_stats() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()
	var breacher: CharacterClassData = catalog.get_by_id(&"breacher")
	assert_true(breacher != null, "breacher class loaded")

	var prog := CharacterProgressionLogic.new(&"char_000001", breacher, StatRollerLogic.roll_all_stats())
	assert_eq(prog.available_skill_points, 1, "starts with 1 skill point")
	assert_eq(prog.available_stat_points, 2, "starts with 2 stat points")

	# No puede desbloquear Tier 2 sin Tier 1
	assert_false(prog.invest_skill(&"b_fast_shells"), "blocks tier 2 without tier 1 prerequisite")
	assert_true(prog.invest_skill(&"b_choke"), "unlocks tier 1 skill permanently")
	assert_eq(prog.available_skill_points, 0, "skill point consumed permanently")

	# Subir nivel da 1 punto de habilidad y 2 puntos de stat
	assert_true(prog.add_xp(100), "levels up at 100 xp")
	assert_eq(prog.level, 2, "reached level 2")
	assert_eq(prog.available_skill_points, 1, "gained 1 skill point on level up")
	assert_eq(prog.available_stat_points, 3, "gained 2 stat points on level up")

	# Grafo PoE: nodo puente b_buckshot acepta cualquiera de sus padres (b_choke o b_grit)
	assert_true(prog.invest_skill(&"b_buckshot"), "unlocks bridge node via OR prerequisite")

	# Puntos de stats compartidos funcionan separados del árbol de clase
	assert_true(prog.invest_stat(StatDefinitionData.STAT_MAX_HP), "upgrades shared hp stat")
	var eff: Dictionary = prog.compute_effective_stats()
	assert_true(float(eff["ranged_damage_mult"]) > 1.15, "skill tree bonus applied to effective stats")

	# Respeta tope de nivel para mantener decisiones de build
	for _i: int in 40:
		prog.add_xp(5000)
	assert_eq(prog.level, CharacterProgressionLogic.MAX_LEVEL, "caps at MAX_LEVEL")


func _test_medic_and_mechanic_roles_and_blueprints() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()

	var medic_cls: CharacterClassData = catalog.get_by_id(&"medic")
	var medic_prog := CharacterProgressionLogic.new(&"char_med", medic_cls, StatRollerLogic.roll_all_stats())
	var medic_eff: Dictionary = medic_prog.compute_effective_stats()
	assert_true(float(medic_eff["healing_efficiency_mult"]) > 1.2, "medic has superior healing efficiency")
	assert_true(float(medic_eff["base_heal_power"]) >= 25.0, "medic provides base healing power")

	var mech_cls: CharacterClassData = catalog.get_by_id(&"mechanic")
	var mech_prog := CharacterProgressionLogic.new(&"char_mech", mech_cls, StatRollerLogic.roll_all_stats())
	mech_prog.invest_skill(&"mc_hands")
	mech_prog.add_xp(100)
	mech_prog.invest_skill(&"mc_fortify")
	var mech_eff: Dictionary = mech_prog.compute_effective_stats()
	assert_true(float(mech_eff["build_speed_mult"]) > 1.5, "mechanic builds faster")
	var bps: Array = mech_eff["unlocked_blueprints"]
	assert_true(bps.has(&"reinforced_wall"), "mechanic unlocks exclusive reinforced_wall blueprint")


func _test_character_inventory_and_weapon_locks() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()
	var shotgun := load("res://data/weapons/shotgun.tres") as RangedWeaponData
	var pistol := load("res://data/weapons/pistol.tres") as RangedWeaponData
	var wmap: Dictionary = {&"shotgun": shotgun, &"pistol": pistol}

	var breacher_inv := CharacterInventoryLogic.new(&"c_b", catalog.get_by_id(&"breacher"), wmap)
	assert_true(breacher_inv.can_use_ranged(&"shotgun"), "breacher can use shotgun")
	assert_true(breacher_inv.can_use_ranged(&"pistol"), "breacher can use pistol")
	assert_false(breacher_inv.can_use_ranged(&"sniper"), "breacher cannot use sniper")
	assert_false(breacher_inv.equip_ranged(&"assault_rifle"), "equip_ranged rejects forbidden weapon")

	var medic_inv := CharacterInventoryLogic.new(&"c_m", catalog.get_by_id(&"medic"), wmap)
	assert_true(medic_inv.can_use_ranged(&"pistol"), "medic can use pistol")
	assert_false(medic_inv.can_use_ranged(&"shotgun"), "medic cannot use shotgun")

	# Consumo y recarga desde reserva propia
	breacher_inv.sync_ammo(&"shotgun", 2, 5)
	var reload_res: Dictionary = breacher_inv.reload_from_reserve(&"shotgun", 8)
	assert_eq(int(reload_res["loaded"]), 5, "loads only available reserve rounds")
	assert_eq(int(reload_res["mag"]), 7, "updates magazine count")
	assert_eq(int(reload_res["reserve"]), 0, "depletes reserve count")

	# Botiquín y fabricación de munición con chatarra
	assert_true(breacher_inv.use_medkit(), "consumes personal medkit")
	var crafted: int = breacher_inv.craft_ammo_from_scrap(&"shotgun", 5, 6, 0.5)
	assert_eq(crafted, 9, "crafts ammo from scrap with mechanic bonus")


func _test_community_roster_switching_base_heal_and_permadeath() -> void:
	var roster := CommunityRosterLogic.new()
	var stats := StatRollerLogic.roll_all_stats()

	# Soporta hasta 8 miembros incluyendo clases repetidas
	for i: int in 8:
		var cid := StringName("c_%d" % i)
		assert_true(roster.recruit_member(cid, "S%d" % i, &"medic", stats, Color.WHITE), "recruits repeatable class up to 8")
	assert_false(roster.recruit_member(&"c_9", "Extra", &"soldier", stats, Color.WHITE), "blocks 9th alive member")

	assert_true(roster.toggle_companion(&"c_1"), "adds 1st companion")
	assert_true(roster.toggle_companion(&"c_2"), "adds 2nd companion")
	assert_false(roster.toggle_companion(&"c_3"), "blocks 3rd companion")

	# Curación en base solo afecta a quienes descansan en base (no al activo ni acompañantes)
	roster.set_member_vitals(&"c_0", 40.0, 100.0) # activo
	roster.set_member_vitals(&"c_1", 40.0, 100.0) # acompañante
	roster.set_member_vitals(&"c_3", 40.0, 100.0) # en base
	var healed_count: int = roster.heal_base_members(30.0)
	assert_eq(healed_count, 1, "only heals wounded member resting in base")
	assert_near(float(roster.members[&"c_0"]["hp"]), 40.0, 0.01, "active member untouched by base heal")
	assert_near(float(roster.members[&"c_3"]["hp"]), 70.0, 0.01, "base member healed")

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


func _test_all_8_classes_and_dense_trees() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()
	var all_classes: Array[CharacterClassData] = catalog.get_all()
	assert_eq(all_classes.size(), 8, "all 8 classes loaded")

	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var melee_map: Dictionary = GameDataCatalog.load_melee_weapon_map()
	assert_eq(ranged_map.size(), 6, "GameDataCatalog loads all 6 ranged weapons")
	assert_eq(melee_map.size(), 5, "GameDataCatalog loads all 5 melee weapons")

	for cls: CharacterClassData in all_classes:
		assert_true(cls.allowed_ranged_ids.has(&"pistol"), "%s allows pistol" % String(cls.class_id))
		for w_id: StringName in cls.allowed_ranged_ids:
			assert_true(ranged_map.has(w_id), "%s ranged weapon %s exists in catalog" % [String(cls.class_id), String(w_id)])
		assert_true(melee_map.has(cls.starting_melee_id), "%s starting melee exists in catalog" % String(cls.class_id))
		var total_ranks: int = 0
		for node: SkillNodeData in cls.skill_nodes:
			total_ranks += node.max_rank
		assert_true(
			total_ranks > CharacterProgressionLogic.MAX_LEVEL,
			"%s tree ranks (%d) exceed max points (%d)" % [String(cls.class_id), total_ranks, CharacterProgressionLogic.MAX_LEVEL]
		)
