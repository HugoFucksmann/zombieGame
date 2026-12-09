class_name TestPhase3Regressions
extends TestCaseBase


func run() -> void:
	_test_entity_tags_find_actor_by_id_and_allied_lookup()
	_test_base_and_projectile_services_use_unified_actor_lookup()
	_test_shot_fired_and_mid_hitscan_separation()
	_test_container_loot_logic_and_community_service()


func _mount_root(root_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)
	return root


func _unmount_root(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()


func _test_entity_tags_find_actor_by_id_and_allied_lookup() -> void:
	assert_true(EntityTags.find_actor_by_id(null, &"p1") == null, "null tree safely returns null")
	assert_true(EntityTags.find_actor_by_id(Engine.get_main_loop() as SceneTree, &"") == null, "empty id safely returns null")

	var root: Node3D = _mount_root("TestPhase3EntityTagsRoot")
	var player := Node3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.set_meta(EntityTags.META_ENTITY_ID, &"lead_hero")

	var companion := Node3D.new()
	companion.add_to_group(EntityTags.GROUP_COMPANION)
	companion.set_meta(EntityTags.META_ENTITY_ID, &"comp_elena")

	var mutant := Node3D.new()
	mutant.add_to_group(EntityTags.GROUP_MUTANT)
	mutant.set_meta(EntityTags.META_ENTITY_ID, &"z_99")

	root.add_child(player)
	root.add_child(companion)
	root.add_child(mutant)

	var tree: SceneTree = root.get_tree()
	assert_eq(EntityTags.find_actor_by_id(tree, &"lead_hero"), player, "finds player node by META_ENTITY_ID")
	assert_eq(EntityTags.find_actor_by_id(tree, &"comp_elena"), companion, "finds companion node by META_ENTITY_ID")
	assert_true(EntityTags.find_actor_by_id(tree, &"z_99") == null, "default allied groups ignore mutant node")
	assert_eq(EntityTags.find_actor_by_id(tree, &"z_99", [EntityTags.GROUP_MUTANT]), mutant, "custom group lookup finds mutant node")
	assert_true(EntityTags.is_allied_actor_id(tree, &"lead_hero"), "is_allied_actor_id true for player")
	assert_true(EntityTags.is_allied_actor_id(tree, &"comp_elena"), "is_allied_actor_id true for companion")
	assert_false(EntityTags.is_allied_actor_id(tree, &"z_99"), "is_allied_actor_id false for mutant")

	_unmount_root(root)


func _test_base_and_projectile_services_use_unified_actor_lookup() -> void:
	var base_proj_conns: int = EventBus.get_signal_connection_list(&"projectile_spawn_requested").size()
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()

	var root: Node3D = _mount_root("TestPhase3ServicesLookupRoot")
	var player := CharacterBody3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.set_meta(EntityTags.META_ENTITY_ID, &"hero_1")

	var companion := CharacterBody3D.new()
	companion.add_to_group(EntityTags.GROUP_COMPANION)
	companion.set_meta(EntityTags.META_ENTITY_ID, &"comp_1")

	var base_svc := BaseService.new()
	var proj_svc := CombatProjectileService.new()
	root.add_child(player)
	root.add_child(companion)
	root.add_child(base_svc)
	root.add_child(proj_svc)
	base_svc.bind_player_node(player)

	assert_eq(base_svc._find_actor_node(&"hero_1"), player, "BaseService fast-path resolves bound player")
	assert_eq(base_svc._find_actor_node(&"comp_1"), companion, "BaseService delegates companion lookup to EntityTags.find_actor_by_id")
	var comp_rids: Array[RID] = proj_svc._find_shooter_exclude_rids(&"comp_1")
	assert_eq(comp_rids.size(), 1, "CombatProjectileService resolves shooter RID via EntityTags.find_actor_by_id")
	if comp_rids.size() == 1:
		assert_eq(comp_rids[0], companion.get_rid(), "exclude RID matches companion body RID")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"projectile_spawn_requested").size(), base_proj_conns, "zero leaked projectile_spawn_requested")
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested")


func _test_shot_fired_and_mid_hitscan_separation() -> void:
	var base_mid_conns: int = EventBus.get_signal_connection_list(&"mid_hitscan_requested").size()
	var base_shot_conns: int = EventBus.get_signal_connection_list(&"shot_fired").size()

	var root: Node3D = _mount_root("TestPhase1ShotMidSeparationRoot")
	var zs := MutantService.new()
	root.add_child(zs)

	var arch := MutantArchetypeData.new()
	arch.archetype_id = &"common"
	arch.entity_type = EntityTags.TYPE_MUTANT_COMMON
	arch.max_hp = 200.0
	arch.body_height = 1.8
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	var z_mid := zs.sim.spawn_mutant(&"zm_sep_1", &"common", Vector3(0.0, 0.0, -60.0))
	z_mid.lod_tier = SimLod.Tier.MID

	# Las lambdas capturan enteros por valor: los contadores van en un Dictionary compartido.
	var counters: Dictionary = {"shot": 0, "mid": 0}
	var shot_cb := func(_sid: StringName, _o: Vector3, _d: Vector3, _w: StringName, _r: float, _dmg: float, _rem: int) -> void:
		counters["shot"] = int(counters["shot"]) + 1
	var mid_cb := func(_sid: StringName, _o: Vector3, _d: Vector3, _w: StringName, _r: float, _dmg: float, _rem: int) -> void:
		counters["mid"] = int(counters["mid"]) + 1
	EventBus.shot_fired.connect(shot_cb)
	EventBus.mid_hitscan_requested.connect(mid_cb)

	# shot_fired por sí solo no ejecuta raycasts MID sobre MutantService
	EventBus.shot_fired.emit(&"p1", Vector3(0.0, 1.0, -50.0), Vector3(0.0, 0.0, -1.0), &"rifle", 40.0, 35.0, 1)
	assert_near(z_mid.hp, z_mid.max_hp, 0.01, "shot_fired alone does not hit MID mutants")

	# CombatBallisticsUtils.resolve_hitscan_ray emite mid_hitscan_requested (sin reemitir shot_fired)
	counters["shot"] = 0
	counters["mid"] = 0
	var space_state: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var ray_res: Dictionary = CombatBallisticsUtils.resolve_hitscan_ray(
		space_state,
		Vector3(0.0, 1.0, -50.0),
		Vector3(0.0, 0.0, -1.0),
		40.0,
		[],
		&"p1",
		&"rifle",
		35.0,
		true,
		0
	)
	assert_eq(int(counters["shot"]), 0, "resolve_hitscan_ray does not emit shot_fired")
	assert_eq(int(counters["mid"]), 1, "resolve_hitscan_ray emits mid_hitscan_requested for MID segment")
	assert_true(bool(ray_res["mid_hit"]), "resolve_hitscan_ray registers MID hit through mid_hitscan_requested")
	assert_true(z_mid.hp < z_mid.max_hp, "MutantService applies damage to MID mutant on mid_hitscan_requested")

	EventBus.shot_fired.disconnect(shot_cb)
	EventBus.mid_hitscan_requested.disconnect(mid_cb)

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"mid_hitscan_requested").size(), base_mid_conns, "zero leaked mid_hitscan_requested on MutantService exit")
	assert_eq(EventBus.get_signal_connection_list(&"shot_fired").size(), base_shot_conns, "zero leaked shot_fired")


func _test_container_loot_logic_and_community_service() -> void:
	var root: Node3D = _mount_root("TestPhase3ContainerLootRoot")
	var comm := CommunityService.new()
	root.add_child(comm)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var cid: StringName = comm.recruit_survivor("Scav", &"survivor_01", stats, Color.WHITE)
	var inv: CharacterInventoryLogic = comm.get_inventory(cid)
	var tmpls: Dictionary = comm.get_item_templates()
	var initial_scrap: int = inv.backpack.get_total_count(&"mat_scrap")
	var initial_ammo: int = inv.backpack.get_total_count(&"ammo_pistol")

	var entries: Array[Dictionary] = [
		{"item_id": &"ammo", "amount": 10},
		{"item_id": &"mat_scrap", "amount": 5},
		{"item_id": &"med_bandage", "amount": 1},
	]
	var built: Dictionary = comm.build_container_grid(entries, cid)
	var grid: GridInventoryLogic = built["grid"] as GridInventoryLogic
	assert_true(grid != null and grid.items.size() == 3, "build_container_grid populates 3 item entries")
	assert_true(bool(built["resolved_generic_ammo"]), "build_container_grid resolves generic ammo against active weapon")
	var rem_after_build: Array[Dictionary] = built["remaining"] as Array[Dictionary]
	assert_eq(rem_after_build[0]["item_id"] as StringName, &"ammo_pistol", "generic ammo converts to ammo_pistol for pistol")

	# Retirar una instancia específica hacia una celda concreta y verificar el remanente
	var scrap_inst_id: StringName = &""
	for iid: StringName in grid.items.keys():
		var inst := grid.items[iid] as ItemInstanceLogic
		if inst != null and inst.item_id == &"mat_scrap":
			scrap_inst_id = iid
			break
	assert_true(scrap_inst_id != &"", "finds mat_scrap instance in container grid")

	var w_res: Dictionary = comm.withdraw_container_item(grid, cid, scrap_inst_id, Vector2i(-1, -1))
	assert_true(bool(w_res["ok"]), "withdraw_container_item moves mat_scrap to backpack")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), initial_scrap + 5, "backpack receives mat_scrap stack")
	assert_eq((w_res["remaining"] as Array[Dictionary]).size(), 2, "remaining entries exclude withdrawn mat_scrap")

	# Tomar todo lo restante
	var all_res: Dictionary = comm.take_all_container_items(grid, cid)
	assert_eq(int(all_res["moved_count"]), 2, "take_all_container_items moves remaining 2 items")
	assert_eq(inv.backpack.get_total_count(&"ammo_pistol"), initial_ammo + 10, "backpack receives resolved ammo_pistol")
	assert_true((all_res["remaining"] as Array[Dictionary]).is_empty(), "container remainder is empty after take_all")
	assert_true(tmpls.has(&"med_bandage"), "templates remain valid")

	_unmount_root(root)

