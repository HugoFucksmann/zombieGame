class_name TestBase
extends TestCaseBase


func run() -> void:
	_test_material_and_loot_drops()
	_test_community_supply_consumption_and_signals()
	_test_base_data_catalog_and_placement_rules()
	_test_base_grid_crud_damage_repair_demolish_and_save()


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
	comm.base_stash.grid.add_item_auto(&"mat_scrap", 20, comm.get_item_templates(), comm.id_gen)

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
	comm.base_stash.grid.add_item_auto(&"mat_scrap", 12, comm.get_item_templates(), comm.id_gen)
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

	assert_true(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, [Vector3(0.2, 0.0, 0.1)], Vector3.ZERO, cfg),
		"solid wall detects actor standing inside target cell"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, [Vector3(0.2, 2.0, 0.1)], Vector3.ZERO, cfg),
		"actor standing on roof above level 0 does not block level 0 check"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, spikes, [Vector3(0.0, 0.0, 0.0)], Vector3.ZERO, cfg),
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
