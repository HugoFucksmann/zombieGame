class_name TestBase
extends TestCaseBase


const TEST_BASE_SAVE_DIR: String = "user://test_base_saves_tmp"


func run() -> void:
	_test_material_and_loot_drops()
	_test_community_supply_consumption_and_signals()
	_test_base_data_catalog_and_placement_rules()
	_test_base_grid_crud_damage_repair_demolish_and_save()
	_test_base_service_build_door_repair_demolish_and_save()
	_test_spikes_trap_slow_and_zombie_barrier_attack()
	_test_base_friendly_fire_and_trap_damage_to_survivors()
	_test_build_controller_aim_combat_suppression_and_hud()
	_test_sandbox_arena_has_no_perimeter_barricade_ring()


func _test_material_and_loot_drops() -> void:
	var mats: Dictionary = GameDataCatalog.load_material_map()
	assert_true(mats.has(&"mat_scrap"), "material map loads mat_scrap")
	var scrap := mats[&"mat_scrap"] as MaterialItemData
	assert_true(scrap != null, "mat_scrap is MaterialItemData")
	assert_eq(scrap.grid_size, Vector2i.ONE, "mat_scrap occupies 1x1 slot")
	assert_eq(scrap.max_stack, 50, "mat_scrap stacks up to 50")

	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	assert_true(templates.has(&"mat_scrap"), "unified template catalog includes mat_scrap")
	assert_eq(GameDataCatalog.get_item_max_stack(templates[&"mat_scrap"] as Resource), 50, "catalog exposes mat_scrap max_stack")

	var id_gen := IdGenerator.new()
	var inv := CharacterInventoryLogic.new(&"char_test", templates, id_gen, false)
	var added: int = inv.add_item_to_backpack(&"mat_scrap", 75)
	assert_eq(added, 75, "backpack stores 75 mat_scrap across two stacks")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 75, "backpack total count tracks 75 mat_scrap")

	var found_scrap_drop: bool = false
	for idx: int in range(30):
		var bundle: Array[Dictionary] = WorldChunkLayoutLogic.roll_loot_bundle(1000 + idx, StringName("crate_%d" % idx), 2)
		for entry: Dictionary in bundle:
			if entry["item_id"] == &"mat_scrap" and int(entry["amount"]) > 0:
				found_scrap_drop = true
				break
		if found_scrap_drop:
			break
	assert_true(found_scrap_drop, "world chunk loot rolls include mat_scrap drops")


func _test_community_supply_consumption_and_signals() -> void:
	var base_req_conns: int = EventBus.get_signal_connection_list(&"supply_consume_requested").size()
	var base_res_conns: int = EventBus.get_signal_connection_list(&"supply_consume_resolved").size()
	var base_cnt_conns: int = EventBus.get_signal_connection_list(&"supply_counts_changed").size()

	var root := Node3D.new()
	root.name = "TestBaseSupplyIntRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	comm.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Tomas", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)

	var inv: CharacterInventoryLogic = comm.get_inventory(c1)
	assert_true(inv != null, "recruited survivor has inventory")
	inv.add_item_to_backpack(&"mat_scrap", 15)
	comm.base_stash.grid.add_stackable(&"mat_scrap", 20, comm.get_item_templates(), comm.id_gen)

	var tracker: Dictionary = {
		"resolved_count": 0,
		"last_req_id": &"",
		"last_success": false,
		"last_consumed": -1,
		"last_bp_count": -1,
		"last_stash_count": -1,
	}
	var on_resolved := func(req_id: StringName, ok: bool, consumed: int) -> void:
		tracker["resolved_count"] = int(tracker["resolved_count"]) + 1
		tracker["last_req_id"] = req_id
		tracker["last_success"] = ok
		tracker["last_consumed"] = consumed
	var on_counts := func(_cid: StringName, item_id: StringName, bp_cnt: int, st_cnt: int) -> void:
		if item_id == &"mat_scrap":
			tracker["last_bp_count"] = bp_cnt
			tracker["last_stash_count"] = st_cnt

	EventBus.supply_consume_resolved.connect(on_resolved)
	EventBus.supply_counts_changed.connect(on_counts)

	# Rechazo atómico si supera total disponible (15 + 20 = 35 < 50)
	EventBus.supply_consume_requested.emit(&"req_fail", c1, &"mat_scrap", 50, true)
	assert_eq(int(tracker["resolved_count"]), 1, "supply request emits supply_consume_resolved")
	assert_false(bool(tracker["last_success"]), "insufficient scrap rejects atomically")
	assert_eq(int(tracker["last_consumed"]), 0, "atomic failure consumes zero scrap")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 15, "backpack unchanged after failed consume")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 20, "stash unchanged after failed consume")

	# En la base, consume primero del baúl compartido (20) y completa con mochila (5)
	EventBus.supply_consume_requested.emit(&"req_in_base", c1, &"mat_scrap", 25, true)
	assert_true(bool(tracker["last_success"]), "in-base request consumes combined stash + backpack")
	assert_eq(int(tracker["last_consumed"]), 25, "consumed exact requested amount")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 0, "stash prioritized when in base")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 10, "backpack covers remainder")
	assert_eq(int(tracker["last_bp_count"]), 10, "supply_counts_changed reports updated backpack scrap")
	assert_eq(int(tracker["last_stash_count"]), 0, "supply_counts_changed reports updated stash scrap")

	# Fuera de la base no puede tocar el baúl compartido aunque include_base_stash sea true
	comm.base_stash.grid.add_stackable(&"mat_scrap", 12, comm.get_item_templates(), comm.id_gen)
	player.global_position = Vector3(100.0, 0.0, 0.0)
	EventBus.supply_consume_requested.emit(&"req_far_fail", c1, &"mat_scrap", 15, true)
	assert_false(bool(tracker["last_success"]), "out-of-base ignores stash even with include_base_stash=true")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 12, "stash stays untouched outside base")

	EventBus.supply_consume_requested.emit(&"req_far_ok", c1, &"mat_scrap", 6, true)
	assert_true(bool(tracker["last_success"]), "out-of-base consumes from backpack")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 4, "backpack decremented by 6 outside base")

	EventBus.supply_consume_resolved.disconnect(on_resolved)
	EventBus.supply_counts_changed.disconnect(on_counts)

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"supply_consume_requested").size(), base_req_conns, "zero leaked supply_consume_requested connections")
	assert_eq(EventBus.get_signal_connection_list(&"supply_consume_resolved").size(), base_res_conns, "zero leaked supply_consume_resolved connections")
	assert_eq(EventBus.get_signal_connection_list(&"supply_counts_changed").size(), base_cnt_conns, "zero leaked supply_counts_changed connections")


func _test_base_data_catalog_and_placement_rules() -> void:
	var cfg: BaseConfigData = GameDataCatalog.load_base_config()
	assert_near(cfg.cell_size_m, 2.5, 0.001, "base config cell size is 2.5m")
	assert_near(cfg.level_height_m, 2.0, 0.001, "base config level height is 2.0m")
	assert_eq(cfg.max_level, 2, "base config max_level is 2")

	var pieces: Dictionary = GameDataCatalog.load_base_piece_map()
	assert_true(pieces.has(&"base_wall"), "catalog loads base_wall")
	assert_true(pieces.has(&"base_door"), "catalog loads base_door")
	assert_true(pieces.has(&"base_spikes"), "catalog loads base_spikes")
	assert_true(pieces.has(&"base_ramp"), "catalog loads base_ramp")

	var wall := pieces[&"base_wall"] as BasePieceData
	var door := pieces[&"base_door"] as BasePieceData
	var spikes := pieces[&"base_spikes"] as BasePieceData
	var ramp := pieces[&"base_ramp"] as BasePieceData

	assert_true(door.is_door and door.blocks_movement and door.blocks_zombies, "base_door starts solid with door flag")
	assert_true(spikes.is_trap and not spikes.blocks_movement and not spikes.blocks_zombies, "base_spikes is non-blocking trap")
	assert_true(spikes.trap_damage > 0.0 and spikes.trap_wear_per_hit > 0.0 and spikes.trap_slow_factor < 1.0, "base_spikes configures damage, slow and wear")
	assert_true(ramp.is_ramp and ramp.blocks_movement, "base_ramp is solid ramp")

	assert_eq(BasePlacementRulesLogic.normalize_rot_steps(-1), 3, "normalize_rot_steps wraps negatives")
	assert_near(BasePlacementRulesLogic.rot_steps_to_yaw(2), PI, 0.001, "rot_steps=2 rotates PI radians")
	assert_true(BasePlacementRulesLogic.is_blueprint_unlocked(wall), "empty required_blueprint_id is unlocked by default")

	var gated := BasePieceData.new()
	gated.required_blueprint_id = &"reinforced_wall"
	assert_false(BasePlacementRulesLogic.is_blueprint_unlocked(gated, []), "locked blueprint requires skill unlock")
	assert_true(BasePlacementRulesLogic.is_blueprint_unlocked(gated, [&"reinforced_wall"]), "matching blueprint unlocks piece")

	var snap0: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(2.4, 0.0, -5.1), Vector3.ZERO, cfg)
	assert_eq(snap0["cell"], Vector2i(1, -2), "world point snaps to nearest 2.5m grid cell")
	assert_eq(int(snap0["level"]), 0, "ground level snaps to 0")

	var snap1: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(0.0, 2.0, 0.0), Vector3.ZERO, cfg)
	assert_eq(int(snap1["level"]), 1, "top of level 0 cube (y=2.0) snaps to level 1")

	var snap_clamped: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(0.0, 9.5, 0.0), Vector3.ZERO, cfg)
	assert_eq(int(snap_clamped["level"]), 2, "high y clamps to max_level=2")

	var actors_inside: Array[Vector3] = [Vector3(0.2, 0.0, 0.1)]
	var actors_roof: Array[Vector3] = [Vector3(0.2, 2.0, 0.1)]
	var actors_origin: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]
	assert_true(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, actors_inside, Vector3.ZERO, cfg),
		"solid wall detects actor standing inside target cell"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, actors_roof, Vector3.ZERO, cfg),
		"actor standing on roof above level 0 does not block level 0 check"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, spikes, actors_origin, Vector3.ZERO, cfg),
		"non-blocking spikes can be placed under actors"
	)


func _test_base_grid_crud_damage_repair_demolish_and_save() -> void:
	var grid := BaseGridLogic.new()
	assert_false(bool(grid.can_place(&"unknown_piece", Vector2i.ZERO, 0)["ok"]), "rejects unknown piece")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i.ZERO, -1)["ok"]), "rejects negative level")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i.ZERO, 3)["ok"]), "rejects level above max_level")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i(12, 0), 0)["ok"]), "rejects placement outside build_radius_m")

	var w0: Dictionary = grid.place_structure(&"base_wall", Vector2i(1, -2), 0, 5)
	assert_false(w0.is_empty(), "places base_wall on level 0")
	assert_eq(int(w0["rot_steps"]), 1, "rot_steps normalized on placement")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i(1, -2), 0)["ok"]), "blocks duplicate occupancy on same cell+level")

	var w1: Dictionary = grid.place_structure(&"base_wall", Vector2i(1, -2), 1, 0)
	assert_false(w1.is_empty(), "allows stacking level 1 above occupied level 0")

	var door_rec: Dictionary = grid.place_structure(&"base_door", Vector2i(0, -2), 0, 2)
	assert_false(door_rec.is_empty(), "places base_door")
	var door_id: StringName = door_rec["id"] as StringName
	assert_false(bool(grid.get_structure(door_id)["is_open"]), "door starts closed")
	var t_open: Dictionary = grid.toggle_door(door_id)
	assert_true(bool(t_open["valid"]) and bool(t_open["is_open"]), "toggle_door opens door")
	assert_false(bool(grid.toggle_door(w0["id"] as StringName)["valid"]), "toggle_door rejects non-door wall")

	# Daño, reparación y destrucción
	var w0_id: StringName = w0["id"] as StringName
	var dmg_res: Dictionary = grid.apply_damage(w0_id, 130.0)
	assert_true(bool(dmg_res["valid"]) and not bool(dmg_res["destroyed"]), "partial damage preserves structure")
	assert_near(float(dmg_res["hp"]), 130.0, 0.01, "wall hp decreases by damage amount")
	assert_true(grid.compute_repair_cost(w0_id) > 0, "damaged wall reports positive repair cost")

	var rep_res: Dictionary = grid.repair_structure(w0_id)
	assert_true(bool(rep_res["repaired"]), "repair_structure restores wall HP")
	assert_near(float(rep_res["hp"]), float(w0["max_hp"]), 0.01, "repaired wall returns to max_hp")
	assert_eq(grid.compute_repair_cost(w0_id), 0, "undamaged wall costs 0 to repair")

	var lethal_res: Dictionary = grid.apply_damage(w0_id, 999.0)
	assert_true(bool(lethal_res["destroyed"]), "lethal damage destroys wall")
	assert_true(grid.get_structure_at(Vector2i(1, -2), 0).is_empty(), "destroyed wall frees grid cell")
	assert_true(bool(grid.can_place(&"base_wall", Vector2i(1, -2), 0)["ok"]), "cell can be rebuilt after destruction")

	# Demolición y reembolso
	var ramp_rec: Dictionary = grid.place_structure(&"base_ramp", Vector2i(3, -2), 0, 0)
	var ramp_id: StringName = ramp_rec["id"] as StringName
	var expected_refund: int = grid.compute_demolish_refund(ramp_id)
	assert_true(expected_refund > 0, "demolishing ramp calculates positive scrap refund")
	var rem_res: Dictionary = grid.remove_structure(ramp_id)
	assert_true(bool(rem_res["valid"]), "remove_structure succeeds")
	assert_eq(int(rem_res["refund"]), expected_refund, "remove_structure returns expected scrap refund")
	assert_true(grid.get_structure(ramp_id).is_empty(), "removed structure is erased")

	# Puesto inicial y roundtrip de guardado
	grid.clear()
	var seeded: Array[Dictionary] = grid.seed_starter_outpost()
	assert_eq(seeded.size(), 8, "starter outpost seeds 8 initial pieces")
	var seen_pieces: Dictionary = {}
	for srec: Dictionary in seeded:
		seen_pieces[srec["piece_id"]] = true
		var s_world: Vector3 = grid.cell_to_world(srec["cell"] as Vector2i, int(srec["level"]))
		assert_true(s_world.z <= -10.0, "starter outpost keeps central spawn, chest, barrel and dummies clear")
	assert_true(seen_pieces.has(&"base_wall") and seen_pieces.has(&"base_door") and seen_pieces.has(&"base_spikes") and seen_pieces.has(&"base_ramp"), "starter outpost includes all 4 initial piece types")
	assert_true(grid.seed_starter_outpost().is_empty(), "seed_starter_outpost does not double-seed")

	var door_in_outpost: Dictionary = grid.get_structure_at(Vector2i(0, -6), 0)
	var outpost_door_id: StringName = door_in_outpost["id"] as StringName
	grid.toggle_door(outpost_door_id)
	var wall_in_outpost: Dictionary = grid.get_structure_at(Vector2i(-2, -6), 0)
	var outpost_wall_id: StringName = wall_in_outpost["id"] as StringName
	grid.apply_damage(outpost_wall_id, 60.0)

	var saved: Dictionary = grid.to_dict()
	var restored := BaseGridLogic.new()
	restored.from_dict(saved)
	assert_eq(restored.structures.size(), 8, "from_dict restores all 8 structures")
	assert_true(bool(restored.get_structure(outpost_door_id)["is_open"]), "from_dict restores open door state")
	assert_near(float(restored.get_structure(outpost_wall_id)["hp"]), 200.0, 0.01, "from_dict restores damaged HP")

	# Si el jugador demolió toda la base, al recargar no debe re-sembrar el puesto inicial
	for sid_var: Variant in restored.structures.keys():
		restored.remove_structure(sid_var as StringName)
	assert_eq(restored.structures.size(), 0, "all starter structures can be demolished")
	var saved_empty: Dictionary = restored.to_dict()
	var reloaded_empty := BaseGridLogic.new()
	reloaded_empty.from_dict(saved_empty)
	assert_true(reloaded_empty.has_seeded_starter, "from_dict preserves has_seeded_starter flag")
	assert_true(reloaded_empty.seed_starter_outpost().is_empty(), "empty post-demolition base does not re-seed on load")


func _test_base_service_build_door_repair_demolish_and_save() -> void:
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()
	var base_sup_conns: int = EventBus.get_signal_connection_list(&"supply_consume_resolved").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root := Node3D.new()
	root.name = "TestBaseServiceIntRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	var save_svc := SaveService.new()
	save_svc.repository = SaveRepositoryLogic.new(TEST_BASE_SAVE_DIR)
	save_svc.repository.delete_slot("base_rt")

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(base_svc)
	root.add_child(save_svc)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)

	save_svc.register_section(&"progression", Callable(prog, "export_state"), Callable(prog, "import_state"), 10)
	save_svc.register_section(&"community", Callable(comm, "export_state"), Callable(comm, "import_state"), 20)
	save_svc.register_section(&"player", Callable(player, "export_state"), Callable(player, "import_state"), 30)
	save_svc.register_section(&"base", Callable(base_svc, "export_state"), Callable(base_svc, "import_state"), 45)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Camila", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)
	comm.base_stash.grid.add_stackable(&"mat_scrap", 100, comm.get_item_templates(), comm.id_gen)

	var seeded: Array[Dictionary] = base_svc.initialize_starter_outpost()
	assert_eq(seeded.size(), 8, "BaseService seeds 8 starter outpost structures")
	assert_eq(base_svc.structures_3d.size(), 8, "BaseService spawns 8 BaseStructure3D nodes")

	# No permite construir sobre el jugador; sí en celda libre consumiendo chatarra del baúl
	player.global_position = Vector3.ZERO
	var player_actors: Array[Vector3] = [player.global_position]
	var overlap_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i.ZERO, 0, 0, c1, player_actors)
	assert_false(bool(overlap_res["ok"]), "BaseService blocks building directly on top of player")

	var build_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 3), 0, 1, c1, player_actors)
	assert_true(bool(build_res["ok"]), "BaseService builds wall consuming scrap")
	var built_id: StringName = (build_res["record"] as Dictionary)["id"] as StringName
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 94, "building base_wall consumes 6 scrap from stash")
	assert_true(base_svc.structures_3d.has(built_id), "built wall has BaseStructure3D node")

	var built_node: BaseStructure3D = base_svc.structures_3d[built_id] as BaseStructure3D
	var wall_body: StaticBody3D = built_node.get_node_or_null("WallBody") as StaticBody3D
	assert_true(wall_body != null and wall_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "wall collider carries GROUP_BASE_STRUCTURE")
	assert_eq(wall_body.get_meta(EntityTags.META_ENTITY_ID, &""), built_id, "wall collider carries META_ENTITY_ID")

	# Verificar puerta: cerrada bloquea (GROUP_BASE_STRUCTURE y colisión activa), abierta deja pasar
	var door_rec: Dictionary = base_svc.grid.get_structure_at(Vector2i(0, -6), 0)
	var door_id: StringName = door_rec["id"] as StringName
	var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
	var leaf_body: StaticBody3D = door_node.get_node("DoorHinge/DoorLeafBody") as StaticBody3D
	var leaf_col: CollisionShape3D = leaf_body.get_child(0) as CollisionShape3D
	assert_false(leaf_col.disabled, "closed door enables leaf collision")
	assert_true(leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "closed door blocks zombies via GROUP_BASE_STRUCTURE")

	assert_true(base_svc.toggle_door(door_id), "BaseService toggles door open")
	assert_true(leaf_col.disabled, "open door disables leaf collision")
	assert_false(leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "open door removes blocking GROUP_BASE_STRUCTURE from leaf")

	# Rampa con ConvexPolygonShape3D
	var ramp_rec: Dictionary = base_svc.grid.get_structure_at(Vector2i(2, -5), 0)
	var ramp_node: BaseStructure3D = base_svc.structures_3d[ramp_rec["id"] as StringName] as BaseStructure3D
	var ramp_body: StaticBody3D = ramp_node.get_node("RampBody") as StaticBody3D
	var ramp_col: CollisionShape3D = ramp_body.get_child(0) as CollisionShape3D
	assert_true(ramp_col.shape is ConvexPolygonShape3D, "base_ramp uses walkable ConvexPolygonShape3D")

	# Daño vía EventBus.damage_requested + reparación con chatarra
	EventBus.damage_requested.emit(built_id, 130.0, &"z_test", Vector3(0.0, 1.0, 7.5), true, &"")
	assert_near(float(base_svc.grid.get_structure(built_id)["hp"]), 130.0, 0.01, "EventBus.damage_requested reduces structure HP")
	var rep_res: Dictionary = base_svc.repair_structure(built_id, c1)
	assert_true(bool(rep_res["ok"]), "repair_structure succeeds with scrap")
	assert_near(float(base_svc.grid.get_structure(built_id)["hp"]), 260.0, 0.01, "repair_structure restores full HP")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 92, "repair consumes proportional scrap")

	# Demolición devuelve reembolso a mochila
	var inv1: CharacterInventoryLogic = comm.get_inventory(c1)
	var bp_before: int = inv1.backpack.get_total_count(&"mat_scrap")
	var dem_res: Dictionary = base_svc.demolish_structure(built_id, c1, true)
	assert_true(bool(dem_res["ok"]), "demolish_structure succeeds")
	assert_false(base_svc.structures_3d.has(built_id), "demolished structure is removed from scene map")
	assert_eq(inv1.backpack.get_total_count(&"mat_scrap"), bp_before + int(dem_res["refund"]), "demolish refund drops into player backpack")

	# Ghost preview visibilidad
	base_svc.ghost_preview.update_preview(true, base_svc.grid.get_piece(&"base_ramp"), base_svc.grid.config, Vector3(2.5, 0.0, 0.0), 1, true)
	assert_true(base_svc.ghost_preview.visible, "BaseGhostPreview3D shows on active placement")
	base_svc.ghost_preview.update_preview(false, null, base_svc.grid.config, Vector3.ZERO, 0, false)
	assert_false(base_svc.ghost_preview.visible, "BaseGhostPreview3D hides when disabled")

	# Guardado y carga roundtrip
	assert_true(save_svc.save_game("base_rt"), "saves multi-module state with base section")
	var build_extra: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 4), 0, 0, c1, [], true)
	assert_true(bool(build_extra["ok"]), "builds extra wall before load")
	assert_eq(base_svc.structures_3d.size(), 9, "9 structures before load")

	assert_true(save_svc.load_game("base_rt"), "loads base section cleanly")
	assert_eq(base_svc.structures_3d.size(), 8, "load restores exact 8 structures")
	var restored_door: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
	assert_true(restored_door.is_open, "load restores open door 3D state")

	save_svc.repository.delete_slot("base_rt")
	DirAccess.remove_absolute(TEST_BASE_SAVE_DIR)

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested connections")
	assert_eq(EventBus.get_signal_connection_list(&"supply_consume_resolved").size(), base_sup_conns, "zero leaked supply_consume_resolved connections")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections")


func _test_spikes_trap_slow_and_zombie_barrier_attack() -> void:
	var base_slow_conns: int = EventBus.get_signal_connection_list(&"entity_slow_requested").size()
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()

	var root := Node3D.new()
	root.name = "TestBaseTrapZombieRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var player := PlayerCombatController.new()
	var zombies := ZombieService.new()
	var base_svc := BaseService.new()
	root.add_child(player)
	root.add_child(zombies)
	root.add_child(base_svc)

	var spike_res: Dictionary = base_svc.build_structure(&"base_spikes", Vector2i.ZERO, 0, 0, &"", [], true)
	assert_true(bool(spike_res["ok"]), "places base_spikes trap")
	var spike_id: StringName = (spike_res["record"] as Dictionary)["id"] as StringName

	var z_id: StringName = zombies.spawn_zombie(&"common", Vector3(0.0, 0.0, 0.0))
	var zrec: ZombieRecord = zombies.sim.records[z_id] as ZombieRecord
	zrec.lod_tier = SimLod.Tier.NEAR
	zrec.ai_state = ZombieStateMachine.AiState.CHASE
	zrec.target_id = player.entity_id
	zrec.target_pos = Vector3(0.0, 0.0, -10.0)
	zrec.alert_timer = 7.0
	zombies._near_pool.sync_with_sim(0.016, zombies.sim, zombies._all_variants)

	var z_hp_before: float = zrec.hp
	var spike_hp_before: float = float(base_svc.grid.get_structure(spike_id)["hp"])
	base_svc.step_traps(0.05)

	assert_near(zrec.hp, z_hp_before - 14.0, 0.05, "spikes deal trap_damage to zombie on contact")
	assert_eq(zrec.target_id, player.entity_id, "spikes damage does not overwrite zombie target_id")
	assert_near(zrec.slow_factor, 0.48, 0.01, "spikes emit entity_slow_requested applied by ZombieService")
	assert_true(zrec.slow_timer > 0.5, "zombie receives slow duration from spikes")
	assert_near(float(base_svc.grid.get_structure(spike_id)["hp"]), spike_hp_before - 4.0, 0.05, "spikes lose durability on hit")

	# Cooldown evita tick inmediato, pero tras el intervalo vuelve a dañar
	base_svc.step_traps(0.10)
	assert_near(zrec.hp, z_hp_before - 14.0, 0.05, "trap cooldown prevents immediate double tick")
	base_svc.step_traps(0.60)
	assert_near(zrec.hp, z_hp_before - 28.0, 0.05, "spikes tick again once cooldown expires")

	# Verificar que la ralentización reduce desired_velocity del zombi en CHASE
	var arch: ZombieArchetypeData = zombies.sim.get_archetype(zrec.archetype_id)
	ZombieAiLogic.step_zombie(
		zrec, arch, 0.016,
		[{"id": player.entity_id, "pos": Vector3(0.0, 0.0, -10.0), "visibility_mult": 1.0, "flashlight_on": false}],
		false, Callable(), zombies.sim.records, zombies.sim.spatial_grid,
		zombies.sim.aim_focuses, zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
	)
	assert_true(zrec.desired_velocity.length() <= arch.chase_speed * 0.52, "slow_factor reduces zombie chase velocity")

	# Ataque zombi contra muro bloqueante cuando no tiene paso (left y right bloqueados)
	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -2), 0, 0, &"", [], true)
	var wall_id: StringName = (wall_res["record"] as Dictionary)["id"] as StringName
	var wall_pos: Vector3 = base_svc.grid.cell_to_world(Vector2i(0, -2), 0)
	zrec.position = Vector3(0.0, 0.0, -3.1)
	zrec.target_pos = Vector3(0.0, 0.0, -9.0)
	zrec.attack_cooldown_timer = 0.0
	zrec.last_sensor = {
		"center_blocked": true,
		"left_blocked": true,
		"right_blocked": true,
		"is_base_structure": true,
		"structure_id": wall_id,
		"hit_distance": 0.9,
		"hit_pos": wall_pos + Vector3(0.0, 0.5, 1.25),
	}

	var barrier_ev: Dictionary = ZombieAiLogic.step_zombie(
		zrec, arch, 0.016,
		[{"id": player.entity_id, "pos": Vector3(0.0, 0.0, -9.0), "visibility_mult": 1.0, "flashlight_on": false}],
		false, Callable(), zombies.sim.records, zombies.sim.spatial_grid,
		zombies.sim.aim_focuses, zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
	)
	assert_eq(zrec.ai_state, ZombieStateMachine.AiState.ATTACK, "blocked zombie enters ATTACK against blocking structure")
	assert_eq(zrec.barrier_target_id, wall_id, "zombie targets blocking structure ID without losing target")
	assert_true(barrier_ev.is_empty(), "attack windup starts before delivering hit")

	var wall_hp_before: float = float(base_svc.grid.get_structure(wall_id)["hp"])
	var hit_ev: Dictionary = ZombieAiLogic.step_zombie(
		zrec, arch, 0.85,
		[{"id": player.entity_id, "pos": Vector3(0.0, 0.0, -9.0), "visibility_mult": 1.0, "flashlight_on": false}],
		false, Callable(), zombies.sim.records, zombies.sim.spatial_grid,
		zombies.sim.aim_focuses, zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
	)
	assert_eq(hit_ev.get("event", &""), ZombieAiLogic.EVENT_ATTACK, "zombie completes attack swing against wall")
	assert_eq(hit_ev.get("target_id", &""), wall_id, "attack event targets wall structure ID")
	EventBus.damage_requested.emit(
		hit_ev["target_id"], float(hit_ev["damage"]), hit_ev["zombie_id"], hit_ev["position"], true, &""
	)
	assert_true(float(base_svc.grid.get_structure(wall_id)["hp"]) < wall_hp_before, "zombie barrier attack damages blocking wall via EventBus")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"entity_slow_requested").size(), base_slow_conns, "zero leaked entity_slow_requested connections")
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested connections after trap+zombie test")


func _test_base_friendly_fire_and_trap_damage_to_survivors() -> void:
	var base_slow_conns: int = EventBus.get_signal_connection_list(&"entity_slow_requested").size()
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()

	var root := Node3D.new()
	root.name = "TestBaseFriendlyFireTrapsRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var player := PlayerCombatController.new()
	var comp := CompanionFollower3D.new()
	var base_svc := BaseService.new()
	root.add_child(player)
	root.add_child(comp)
	root.add_child(base_svc)

	comp.char_id = &"comp_trap_test"
	comp.set_meta(EntityTags.META_ENTITY_ID, comp.char_id)
	comp.max_hp = 100.0
	comp.current_hp = 100.0

	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -3), 0, 0, &"", [], true)
	assert_true(bool(wall_res["ok"]), "places wall for friendly-fire test")
	var wall_id: StringName = (wall_res["record"] as Dictionary)["id"] as StringName
	var wall_hp_before: float = float(base_svc.grid.get_structure(wall_id)["hp"])

	# Fuego amigo de jugador y acompañante no daña estructuras de base
	assert_true(EntityTags.is_allied_actor_id(tree, player.entity_id), "EntityTags recognizes player as allied actor")
	assert_true(EntityTags.is_allied_actor_id(tree, comp.char_id), "EntityTags recognizes companion as allied actor")
	EventBus.damage_requested.emit(wall_id, 75.0, player.entity_id, Vector3.ZERO, false, &"pistol")
	EventBus.damage_requested.emit(wall_id, 75.0, comp.char_id, Vector3.ZERO, true, &"crowbar")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), wall_hp_before, 0.01, "friendly fire from player and companion deals zero damage to base structure")

	# Zombi sí daña la estructura
	EventBus.damage_requested.emit(wall_id, 40.0, &"zombie_99", Vector3.ZERO, true, &"")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), wall_hp_before - 40.0, 0.01, "non-allied zombie damage still damages base structure")

	# Pinchos dañan y ralentizan tanto al jugador como al acompañante (respetando invulnerabilidad de esquive)
	var spike_res: Dictionary = base_svc.build_structure(&"base_spikes", Vector2i(0, 0), 0, 0, &"", [], true)
	var spike_id: StringName = (spike_res["record"] as Dictionary)["id"] as StringName
	var spike_node: BaseStructure3D = base_svc.structures_3d[spike_id] as BaseStructure3D
	assert_true(spike_node.is_in_group(EntityTags.GROUP_HAZARD_TRAP), "spikes register in GROUP_HAZARD_TRAP")

	player.global_position = Vector3(0.1, 0.0, 0.1)
	comp.global_position = Vector3(-0.2, 0.0, -0.2)
	var p_hp_before: float = player.health_component.logic.current_hp
	var c_hp_before: float = comp.current_hp

	# Esquive invulnerable protege al jugador del daño/ralentización de los pinchos
	player.health_component.logic.invulnerable = true
	base_svc.step_traps(0.05)
	assert_near(player.health_component.logic.current_hp, p_hp_before, 0.01, "invulnerable dodge protects player from spikes")
	assert_near(player._slow_factor, 1.0, 0.001, "invulnerable dodge prevents spike slow on player")
	assert_near(comp.current_hp, c_hp_before - 14.0, 0.05, "spikes damage companion stepping on trap")
	assert_near(comp._slow_factor, 0.48, 0.01, "spikes slow companion stepping on trap")

	# Jugador vulnerable recibe daño y slow
	player.health_component.logic.invulnerable = false
	base_svc.step_traps(0.05)
	assert_near(player.health_component.logic.current_hp, p_hp_before - 14.0, 0.05, "spikes damage vulnerable player stepping on trap")
	assert_near(player._slow_factor, 0.48, 0.01, "spikes slow vulnerable player stepping on trap")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"entity_slow_requested").size(), base_slow_conns, "zero leaked entity_slow_requested connections after survivor trap test")
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested connections after friendly-fire+trap test")


func _test_build_controller_aim_combat_suppression_and_hud() -> void:
	var base_sup_conns: int = EventBus.get_signal_connection_list(&"supply_counts_changed").size()

	var root := Node3D.new()
	root.name = "TestBuildCtrlRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	var build_ctrl := BaseBuildController.new()
	var build_hud := BaseBuildHud.new()

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(base_svc)
	root.add_child(build_ctrl)
	root.add_child(build_hud)

	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)
	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id
	build_ctrl.scrap_count_provider = func() -> int: return comm.get_available_supply(&"mat_scrap", comm.roster.active_char_id, true)
	build_ctrl.build_mode_changed.connect(func(is_building: bool) -> void: player.set_build_mode_active(is_building))
	build_ctrl.build_state_updated.connect(func(snap: Dictionary) -> void: build_hud.apply_snapshot(snap))

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Mila", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)
	var added_scrap: int = comm.base_stash.grid.add_stackable(&"mat_scrap", 200, comm.get_item_templates(), comm.id_gen)
	assert_eq(added_scrap, 200, "base_stash cleanly fits 200 starter mat_scrap")
	assert_eq(comm.get_available_supply(&"mat_scrap", c1, true), 200, "get_available_supply sums stash scrap while in base")

	assert_true(build_ctrl.toggle(), "BaseBuildController toggles active")
	assert_true(player.build_mode_active, "build_mode_changed activates combat suppression on PlayerCombatController")
	assert_true(build_hud.visible, "BaseBuildHud becomes visible when build mode activates")

	# Seleccionar rampa [4] y rotar [R]
	build_ctrl.select_slot(3)
	assert_eq(build_ctrl.get_selected_piece_id(), &"base_ramp", "slot 3 selects base_ramp")
	build_ctrl.rotate_cw()
	assert_eq(build_ctrl.rot_steps, 1, "rotate_cw advances rot_steps")

	# Colocar cubo en (0, -2) nivel 0 y probar snap arriba (nivel 1) y al costado (celda adyacente)
	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -2), 0, 0, c1, [], false)
	assert_true(bool(wall_res["ok"]), "places base_wall at (0, -2)")
	var wall_id: StringName = (wall_res["record"] as Dictionary)["id"] as StringName
	var wall_node: BaseStructure3D = base_svc.structures_3d[wall_id] as BaseStructure3D
	var wall_body: StaticBody3D = wall_node.get_node("WallBody") as StaticBody3D

	var top_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(0.0, 2.0, -5.0), Vector3.UP, wall_body,
		Vector3(0.0, 4.0, -1.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_wall", [], 194, []
	)
	assert_true(bool(top_aim["can_build"]), "aiming top face of level-0 wall allows stacking level 1")
	assert_eq(top_aim["cell"], Vector2i(0, -2), "top face keeps same cell XZ")
	assert_eq(int(top_aim["level"]), 1, "top face snaps to level 1")
	assert_eq(top_aim["target_structure_id"], wall_id, "top face detects existing wall for repair/demolish")

	var side_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(0.0, 1.0, -3.75), Vector3(0.0, 0.0, 1.0), wall_body,
		Vector3(0.0, 1.5, 0.0), Vector3.FORWARD,
		base_svc.grid, &"base_wall", [], 194, []
	)
	assert_true(bool(side_aim["can_build"]), "aiming side face snaps to adjacent free cell")
	assert_eq(side_aim["cell"], Vector2i(0, -1), "side face along +Z snaps adjacent cell (0, -1)")
	assert_eq(int(side_aim["level"]), 0, "side face stays on level 0")

	# Pinchos sin collider físico igual son detectados por celda para [X]
	var spike_res: Dictionary = base_svc.build_structure(&"base_spikes", Vector2i(1, -2), 0, 0, c1, [], false)
	var spike_id: StringName = (spike_res["record"] as Dictionary)["id"] as StringName
	var spike_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(2.5, 0.0, -5.0), Vector3.UP, null,
		Vector3(2.5, 2.0, -2.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_wall", [], 189, []
	)
	assert_eq(spike_aim["target_structure_id"], spike_id, "aiming ground cell with base_spikes resolves trap structure ID without collider")

	# [X] repara si está dañado, y [Shift+X] / segundo [X] demuele
	base_svc.damage_structure(wall_id, 130.0)
	build_ctrl._last_aim_result = top_aim
	var rep_res: Dictionary = build_ctrl.try_repair_or_demolish(false)
	assert_true(bool(rep_res["ok"]), "try_repair_or_demolish repairs damaged wall first")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), 260.0, 0.01, "wall repaired to full HP")

	build_ctrl._last_aim_result = top_aim
	var dem_res: Dictionary = build_ctrl.try_repair_or_demolish(false)
	assert_true(bool(dem_res["ok"]), "try_repair_or_demolish demolishes undamaged wall")
	assert_false(base_svc.grid.structures.has(wall_id), "demolished wall removed from grid")

	build_ctrl.set_enabled(false)
	assert_false(player.build_mode_active, "disabling build mode restores combat input")
	assert_false(build_hud.visible, "BaseBuildHud hides when build mode exits")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"supply_counts_changed").size(), base_sup_conns, "zero leaked supply_counts_changed connections after build controller test")


func _test_sandbox_arena_has_no_perimeter_barricade_ring() -> void:
	var root := Node3D.new()
	root.name = "TestArenaPerimeterRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	SandboxArenaBuilder.build(root, CommunityService.BASE_ZONE_RADIUS, false)

	var ring_barricades: int = 0
	var camp_lights: int = 0
	for child: Node in root.get_children():
		if child is OmniLight3D:
			camp_lights += 1
		if child.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE) and child.get_meta(EntityTags.META_OBSTACLE_KIND, &"") == EntityTags.OBSTACLE_KIND_BARRICADE:
			ring_barricades += 1

	assert_eq(ring_barricades, 0, "SandboxArenaBuilder spawns zero indestructible perimeter ring barricades")
	assert_eq(camp_lights, 5, "SandboxArenaBuilder keeps 4 perimeter light posts plus central camp fire")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

