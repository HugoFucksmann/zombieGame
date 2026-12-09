class_name TestPhase3Regressions
extends TestCaseBase


func run() -> void:
	_test_entity_tags_find_actor_by_id_and_allied_lookup()
	_test_base_and_projectile_services_use_unified_actor_lookup()
	_test_shot_fired_and_mid_hitscan_separation()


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

	var zombie := Node3D.new()
	zombie.add_to_group(EntityTags.GROUP_ZOMBIE)
	zombie.set_meta(EntityTags.META_ENTITY_ID, &"z_99")

	root.add_child(player)
	root.add_child(companion)
	root.add_child(zombie)

	var tree: SceneTree = root.get_tree()
	assert_eq(EntityTags.find_actor_by_id(tree, &"lead_hero"), player, "finds player node by META_ENTITY_ID")
	assert_eq(EntityTags.find_actor_by_id(tree, &"comp_elena"), companion, "finds companion node by META_ENTITY_ID")
	assert_true(EntityTags.find_actor_by_id(tree, &"z_99") == null, "default allied groups ignore zombie node")
	assert_eq(EntityTags.find_actor_by_id(tree, &"z_99", [EntityTags.GROUP_ZOMBIE]), zombie, "custom group lookup finds zombie node")
	assert_true(EntityTags.is_allied_actor_id(tree, &"lead_hero"), "is_allied_actor_id true for player")
	assert_true(EntityTags.is_allied_actor_id(tree, &"comp_elena"), "is_allied_actor_id true for companion")
	assert_false(EntityTags.is_allied_actor_id(tree, &"z_99"), "is_allied_actor_id false for zombie")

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
	var zs := ZombieService.new()
	root.add_child(zs)

	var arch := ZombieArchetypeData.new()
	arch.archetype_id = &"common"
	arch.entity_type = EntityTags.TYPE_ZOMBIE_COMMON
	arch.max_hp = 200.0
	arch.body_height = 1.8
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	var z_mid := zs.sim.spawn_zombie(&"zm_sep_1", &"common", Vector3(0.0, 0.0, -60.0))
	z_mid.lod_tier = SimLod.Tier.MID

	var shot_events: int = 0
	var mid_req_events: int = 0
	var shot_cb := func(_sid: StringName, _o: Vector3, _d: Vector3, _w: StringName, _r: float, _dmg: float, _rem: int) -> void:
		shot_events += 1
	var mid_cb := func(_sid: StringName, _o: Vector3, _d: Vector3, _w: StringName, _r: float, _dmg: float, _rem: int) -> void:
		mid_req_events += 1
	EventBus.shot_fired.connect(shot_cb)
	EventBus.mid_hitscan_requested.connect(mid_cb)

	# shot_fired por sí solo no ejecuta raycasts MID sobre ZombieService
	EventBus.shot_fired.emit(&"p1", Vector3(0.0, 1.0, -50.0), Vector3(0.0, 0.0, -1.0), &"rifle", 40.0, 35.0, 1)
	assert_near(z_mid.hp, z_mid.max_hp, 0.01, "shot_fired alone does not hit MID zombies")

	# CombatBallisticsUtils.resolve_hitscan_ray emite mid_hitscan_requested (sin reemitir shot_fired)
	shot_events = 0
	mid_req_events = 0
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
	assert_eq(shot_events, 0, "resolve_hitscan_ray does not emit shot_fired")
	assert_eq(mid_req_events, 1, "resolve_hitscan_ray emits mid_hitscan_requested for MID segment")
	assert_true(bool(ray_res["mid_hit"]), "resolve_hitscan_ray registers MID hit through mid_hitscan_requested")
	assert_true(z_mid.hp < z_mid.max_hp, "ZombieService applies damage to MID zombie on mid_hitscan_requested")

	EventBus.shot_fired.disconnect(shot_cb)
	EventBus.mid_hitscan_requested.disconnect(mid_cb)

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"mid_hitscan_requested").size(), base_mid_conns, "zero leaked mid_hitscan_requested on ZombieService exit")
	assert_eq(EventBus.get_signal_connection_list(&"shot_fired").size(), base_shot_conns, "zero leaked shot_fired")
