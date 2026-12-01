class_name TestProgressionAndCommunity
extends TestCaseBase


func run() -> void:
	_test_baldurs_gate_stat_roller()
	_test_diablo2_skill_tree_and_shared_stats()
	_test_community_roster_switching_and_permadeath()
	_test_all_8_classes_load()


func _test_baldurs_gate_stat_roller() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var stats: Dictionary = StatRollerLogic.roll_all_stats(rng)
	assert_eq(stats.size(), 6, "rolls exactly 6 basic stats without stealth")
	assert_false(stats.has(&"stealth"), "no stealth stat present")
	for stat_id: StringName in StatRollerLogic.STAT_ORDER:
		var v: int = int(stats[stat_id])
		assert_true(v >= 3 and v <= 18, "4d6 drop lowest within 3..18 range")


func _test_diablo2_skill_tree_and_shared_stats() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()
	var breacher: CharacterClassData = catalog.get_by_id(&"breacher")
	assert_true(breacher != null, "breacher class loaded")

	var prog := CharacterProgressionLogic.new(&"char_000001", breacher, StatRollerLogic.roll_all_stats())
	assert_eq(prog.available_skill_points, 1, "starts with 1 skill point")
	assert_eq(prog.available_stat_points, 2, "starts with 2 stat points")

	# No puede desbloquear Tier 2 sin Tier 1
	assert_false(prog.invest_skill(&"close_quarters"), "blocks tier 2 without tier 1 prerequisite")
	assert_true(prog.invest_skill(&"buckshot_impact"), "unlocks tier 1 skill permanently")
	assert_eq(prog.available_skill_points, 0, "skill point consumed permanently")

	# Puntos de stats compartidos funcionan separados del árbol de clase
	assert_true(prog.invest_stat(StatDefinitionData.STAT_MAX_HP), "upgrades shared hp stat")
	var eff: Dictionary = prog.compute_effective_stats()
	assert_true(float(eff["ranged_damage_mult"]) > 1.05, "skill tree bonus applied to effective stats")

	# Subir nivel da 1 punto de habilidad y 2 puntos de stat
	assert_true(prog.add_xp(100), "levels up at 100 xp")
	assert_eq(prog.level, 2, "reached level 2")
	assert_eq(prog.available_skill_points, 1, "gained 1 skill point on level up")
	assert_eq(prog.available_stat_points, 3, "gained 2 stat points on level up")


func _test_community_roster_switching_and_permadeath() -> void:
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


func _test_all_8_classes_load() -> void:
	var catalog := ClassCatalog.new()
	catalog.load_defaults()
	assert_eq(catalog.get_all().size(), 8, "all 8 classes loaded")
