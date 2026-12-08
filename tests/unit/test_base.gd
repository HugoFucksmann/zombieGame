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
	_test_phase3_interact_targeting_and_blueprint_wiring()
	_test_sandbox_arena_has_no_perimeter_barricade_ring()
	_test_phase_b_movable_base_stash_chest()
	_test_phase_b_hud_ownership_rollback_and_save_roundtrip()
	_test_chest_area_inspection_and_far_portable_nav()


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


func _test_material_and_loot_drops() -> void:
	var mats: Dictionary = GameDataCatalog.load_material_map()
	assert_true(mats.has(&"mat_scrap"), "material map loads mat_scrap")
	assert_true(mats.has(&"mat_alloy"), "material map loads mat_alloy")
	var scrap := mats[&"mat_scrap"] as MaterialItemData
	var alloy := mats[&"mat_alloy"] as MaterialItemData
	assert_true(scrap != null and alloy != null, "both mat_scrap and mat_alloy are MaterialItemData")
	assert_eq(scrap.grid_size, Vector2i.ONE, "mat_scrap occupies 1x1 slot")
	assert_eq(scrap.max_stack, 50, "mat_scrap stacks up to 50")
	assert_eq(alloy.grid_size, Vector2i.ONE, "mat_alloy occupies 1x1 slot")
	assert_eq(alloy.max_stack, 50, "mat_alloy stacks up to 50")

	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	assert_true(templates.has(&"mat_scrap") and templates.has(&"mat_alloy"), "unified template catalog includes both materials")
	assert_eq(GameDataCatalog.get_item_max_stack(templates[&"mat_scrap"] as Resource), 50, "catalog exposes mat_scrap max_stack")
	assert_eq(GameDataCatalog.get_item_max_stack(templates[&"mat_alloy"] as Resource), 50, "catalog exposes mat_alloy max_stack")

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
	comm.set_base_zone(true, Vector3.ZERO)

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

	EventBus.supply_consume_requested.emit(&"req_fail", c1, &"mat_scrap", 50, true)
	assert_eq(int(tracker["resolved_count"]), 1, "supply request emits supply_consume_resolved")
	assert_false(bool(tracker["last_success"]), "insufficient scrap rejects atomically")
	assert_eq(int(tracker["last_consumed"]), 0, "atomic failure consumes zero scrap")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 15, "backpack unchanged after failed consume")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 20, "stash unchanged after failed consume")

	EventBus.supply_consume_requested.emit(&"req_in_base", c1, &"mat_scrap", 25, true)
	assert_true(bool(tracker["last_success"]), "in-base request consumes combined stash + backpack")
	assert_eq(int(tracker["last_consumed"]), 25, "consumed exact requested amount")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 0, "stash prioritized when in base")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 10, "backpack covers remainder")
	assert_eq(int(tracker["last_bp_count"]), 10, "supply_counts_changed reports updated backpack scrap")
	assert_eq(int(tracker["last_stash_count"]), 0, "supply_counts_changed reports updated stash scrap")

	comm.base_stash.grid.add_stackable(&"mat_scrap", 12, comm.get_item_templates(), comm.id_gen)
	player.global_position = Vector3(100.0, 0.0, 0.0)
	EventBus.supply_consume_requested.emit(&"req_far_fail", c1, &"mat_scrap", 15, true)
	assert_false(bool(tracker["last_success"]), "out-of-base ignores stash even with include_base_stash=true")
	assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 12, "stash stays untouched outside base")

	EventBus.supply_consume_requested.emit(&"req_far_ok", c1, &"mat_scrap", 6, true)
	assert_true(bool(tracker["last_success"]), "out-of-base consumes from backpack")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 4, "backpack decremented by 6 outside base")

	var alloy_counts: Dictionary = {"bp": -1, "st": -1}
	var on_alloy_counts := func(_cid: StringName, item_id: StringName, bp_cnt: int, st_cnt: int) -> void:
		if item_id == &"mat_alloy":
			alloy_counts["bp"] = bp_cnt
			alloy_counts["st"] = st_cnt
	EventBus.supply_counts_changed.connect(on_alloy_counts)
	comm.base_stash.grid.add_stackable(&"mat_alloy", 6, comm.get_item_templates(), comm.id_gen)
	player.global_position = Vector3.ZERO
	EventBus.supply_consume_requested.emit(&"req_alloy", c1, &"mat_alloy", 2, true)
	assert_true(bool(tracker["last_success"]), "consumes mat_alloy from stash in base")
	assert_eq(int(alloy_counts["bp"]), 0, "supply_counts_changed reports backpack mat_alloy")
	assert_eq(int(alloy_counts["st"]), 4, "supply_counts_changed reports updated stash mat_alloy")
	EventBus.supply_counts_changed.disconnect(on_alloy_counts)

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
	assert_near(cfg.cell_size_m, 2.0, 0.001, "base config cell size is 2.0m")
	assert_near(cfg.level_height_m, 2.0, 0.001, "base config level height is 2.0m")
	assert_eq(cfg.max_level, 0, "base config max_level is 0 (single ground level)")
	assert_false(cfg.enforce_build_radius, "base config disables fixed build radius")
	assert_near(cfg.build_radius_m, 26.0, 0.001, "base config build_radius_m is 26.0m")
	assert_eq(cfg.max_structure_count, 350, "base config technical max_structure_count is 350")
	assert_near(cfg.repair_cost_ratio, 0.35, 0.001, "base config repair_cost_ratio is 0.35")
	assert_near(cfg.demolish_refund_ratio, 0.0, 0.001, "base config demolish_refund_ratio is 0.0 (no demolish refund)")
	assert_near(cfg.debris_refund_ratio, 0.0, 0.001, "base config debris_refund_ratio is 0.0 (no debris refund)")
	assert_eq(cfg.advanced_material_item_id, &"mat_alloy", "base config advanced material is mat_alloy")

	var pieces: Dictionary = GameDataCatalog.load_base_piece_map()
	assert_eq(pieces.size(), 9, "catalog loads all 9 base pieces without ramp")
	assert_false(pieces.has(&"base_ramp"), "catalog removes base_ramp completely")
	for req_id: StringName in [&"base_half_wall", &"base_wall", &"base_door", &"base_fence", &"base_spikes", &"base_pit", &"base_high_wall", &"base_fire_trap", &"base_stash_chest"]:
		assert_true(pieces.has(req_id), "catalog loads %s" % String(req_id))

	var half_wall := pieces[&"base_half_wall"] as BasePieceData
	var wall := pieces[&"base_wall"] as BasePieceData
	var door := pieces[&"base_door"] as BasePieceData
	var fence := pieces[&"base_fence"] as BasePieceData
	var spikes := pieces[&"base_spikes"] as BasePieceData

	assert_true(half_wall.is_edge_piece() and half_wall.is_half_wall, "base_half_wall is an EDGE piece")
	assert_near(half_wall.height_m, 0.95, 0.001, "base_half_wall height is calibrated to 0.95m below melee/shot rays")
	assert_true(half_wall.allows_vision_and_shot and not half_wall.blocks_zombies, "base_half_wall allows vision/shot and rollover")

	assert_true(wall.is_edge_piece() and wall.blocks_movement and wall.blocks_zombies and not wall.allows_vision_and_shot, "base_wall is solid opaque EDGE barrier")
	assert_true(door.is_edge_piece() and door.is_door and door.blocks_movement and door.blocks_zombies, "base_door starts solid EDGE with door flag")
	assert_true(fence.is_edge_piece() and fence.is_fence and fence.blocks_movement and fence.blocks_zombies and fence.allows_vision_and_shot, "base_fence is blocking EDGE that allows vision and shots")
	assert_true(not spikes.is_edge_piece() and spikes.is_trap and not spikes.blocks_movement and not spikes.blocks_zombies, "base_spikes is non-blocking CELL trap")
	assert_true(spikes.trap_damage > 0.0 and spikes.trap_wear_per_hit > 0.0 and spikes.trap_slow_factor < 1.0, "base_spikes configures damage, slow and wear")

	assert_eq(BasePlacementRulesLogic.normalize_rot_steps(-1), 3, "normalize_rot_steps wraps negatives")
	assert_near(BasePlacementRulesLogic.rot_steps_to_yaw(2), PI, 0.001, "rot_steps=2 rotates PI radians")
	assert_true(BasePlacementRulesLogic.is_blueprint_unlocked(wall), "empty required_blueprint_id is unlocked by default")

	var gated := BasePieceData.new()
	gated.required_blueprint_id = &"reinforced_wall"
	assert_false(BasePlacementRulesLogic.is_blueprint_unlocked(gated, []), "locked blueprint requires skill unlock")
	assert_true(BasePlacementRulesLogic.is_blueprint_unlocked(gated, [&"reinforced_wall"]), "matching blueprint unlocks piece")

	# Grilla de 2.0 m: (2.4, 0, -5.1) -> x=1, z=round(-2.55)=-3
	var snap0: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(2.4, 0.0, -5.1), Vector3.ZERO, cfg)
	assert_eq(snap0["cell"], Vector2i(1, -3), "world point snaps to nearest 2.0m grid cell")
	assert_eq(int(snap0["level"]), 0, "ground level snaps to 0")

	var snap1: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(0.0, 2.0, 0.0), Vector3.ZERO, cfg)
	assert_eq(int(snap1["level"]), 0, "single-level config keeps y=2.0 clamped to level 0")

	var snap_clamped: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(Vector3(0.0, 9.5, 0.0), Vector3.ZERO, cfg)
	assert_eq(int(snap_clamped["level"]), 0, "high y clamps to max_level=0")

	# Normalización canónica de aristas opuestas (N de celda B == S de celda B-1; O de celda A == E de celda A-1)
	var n_north: Dictionary = BasePlacementRulesLogic.normalize_edge(Vector2i(0, -3), 0)
	var n_south: Dictionary = BasePlacementRulesLogic.normalize_edge(Vector2i(0, -4), 2)
	assert_eq(n_north["canon_cell"], n_south["canon_cell"], "South edge of (0,-4) shares canonical cell with North edge of (0,-3)")
	assert_eq(int(n_north["edge_axis"]), int(n_south["edge_axis"]), "opposing North/South edges share edge_axis")

	var n_west: Dictionary = BasePlacementRulesLogic.normalize_edge(Vector2i(0, -3), 1)
	var n_east: Dictionary = BasePlacementRulesLogic.normalize_edge(Vector2i(-1, -3), 3)
	assert_eq(n_west["canon_cell"], n_east["canon_cell"], "East edge of (-1,-3) shares canonical cell with West edge of (0,-3)")
	assert_eq(int(n_west["edge_axis"]), int(n_east["edge_axis"]), "opposing West/East edges share edge_axis")

	var edge_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_edge(Vector3(0.1, 0.0, -0.95), Vector3.ZERO, cfg)
	assert_eq(edge_snap["canon_cell"], Vector2i.ZERO, "aim near z=-1.0 snaps to North canonical edge of (0,0)")
	assert_eq(int(edge_snap["edge_axis"]), BasePlacementRulesLogic.EDGE_AXIS_X, "North border has EDGE_AXIS_X")

	# Con lock_rotation=true ([R]), mantiene la orientación elegida aunque el puntero se acerque a una arista perpendicular
	var locked_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_edge(
		Vector3(-0.96, 0.0, -0.45), Vector3.ZERO, cfg, 0, -1, true
	)
	assert_eq(int(locked_snap["rot_steps"]), 0, "locked rotation keeps rot_steps=0 even near perpendicular West edge")
	assert_eq(int(locked_snap["edge_axis"]), BasePlacementRulesLogic.EDGE_AXIS_X, "locked rotation preserves EDGE_AXIS_X")
	assert_eq(locked_snap["canon_cell"], Vector2i.ZERO, "locked rotation snaps cleanly to nearest parallel X edge")

	# Solapamiento de actores diferencia borde vs centro de celda
	var actor_center: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]
	var actor_on_edge: Array[Vector3] = [Vector3(0.0, 0.0, -0.92)]
	var actor_roof: Array[Vector3] = [Vector3(0.0, 2.0, -0.92)]
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, actor_center, Vector3.ZERO, cfg, 0.45, 0),
		"actor standing in cell center does not block placing wall on North edge (z=-1.0)"
	)
	assert_true(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, actor_on_edge, Vector3.ZERO, cfg, 0.45, 0),
		"edge wall blocks placement if actor is standing directly on edge line"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, wall, actor_roof, Vector3.ZERO, cfg, 0.45, 0),
		"actor standing above level 0 does not block level 0 edge wall"
	)
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, spikes, actor_center, Vector3.ZERO, cfg),
		"non-blocking spikes can be placed under actors"
	)

	var high_wall := pieces[&"base_high_wall"] as BasePieceData
	assert_false(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, high_wall, actor_center, Vector3.ZERO, cfg, 0.45, 0),
		"ground actor behind wall does not overlap elevated rear scaffold deck"
	)
	var actor_on_deck: Array[Vector3] = [Vector3(0.0, 1.80, -0.15)]
	assert_true(
		BasePlacementRulesLogic.would_overlap_actor(Vector2i.ZERO, 0, high_wall, actor_on_deck, Vector3.ZERO, cfg, 0.45, 0),
		"elevated actor standing on rear scaffold deck volume blocks placing high_wall"
	)


func _test_base_grid_crud_damage_repair_demolish_and_save() -> void:
	var grid := BaseGridLogic.new()
	assert_false(bool(grid.can_place(&"unknown_piece", Vector2i.ZERO, 0)["ok"]), "rejects unknown piece")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i.ZERO, -1)["ok"]), "rejects negative level")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i.ZERO, 1)["ok"]), "rejects level above max_level=0")
	assert_true(bool(grid.can_place(&"base_wall", Vector2i(14, 0), 0)["ok"]), "allows free placement beyond 26m when enforce_build_radius is false")

	var bounded_cfg := BaseConfigData.new()
	bounded_cfg.enforce_build_radius = true
	bounded_cfg.build_radius_m = 26.0
	var bounded_grid := BaseGridLogic.new(bounded_cfg)
	assert_false(bool(bounded_grid.can_place(&"base_wall", Vector2i(14, 0), 0)["ok"]), "rejects placement outside 26m when enforce_build_radius is enabled")

	var w0: Dictionary = grid.place_structure(&"base_wall", Vector2i(1, -2), 0, 5)
	assert_false(w0.is_empty(), "places base_wall on edge level 0")
	assert_eq(int(w0["rot_steps"]), 1, "rot_steps normalized on placement")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i(1, -2), 0, [], 1)["ok"]), "blocks duplicate occupancy on same canonical edge")
	assert_false(bool(grid.can_place(&"base_wall", Vector2i(0, -2), 0, [], 3)["ok"]), "blocks opposing cell sharing identical West/East edge")
	assert_true(bool(grid.can_place(&"base_spikes", Vector2i(1, -2), 0)["ok"]), "cell trap can coexist on same cell alongside edge wall")

	var w1: Dictionary = grid.place_structure(&"base_wall", Vector2i(1, -2), 1, 1)
	assert_true(w1.is_empty(), "rejects stacking wall on level 1 under single-level design")

	var door_rec: Dictionary = grid.place_structure(&"base_door", Vector2i(0, -2), 0, 2)
	assert_false(door_rec.is_empty(), "places base_door on edge")
	var door_id: StringName = door_rec["id"] as StringName
	assert_false(bool(grid.get_structure(door_id)["is_open"]), "door starts closed")
	var t_open: Dictionary = grid.toggle_door(door_id)
	assert_true(bool(t_open["valid"]) and bool(t_open["is_open"]), "toggle_door opens door")
	assert_false(bool(grid.toggle_door(w0["id"] as StringName)["valid"]), "toggle_door rejects non-door wall")

	# Validación unificada de comandos (validate_command)
	var valid_cmd: Dictionary = grid.validate_command({"action": &"repair", "structure_id": door_id})
	assert_false(bool(valid_cmd["ok"]), "validate_command rejects repair on undamaged door")

	# Daño, reparación y destrucción
	var w0_id: StringName = w0["id"] as StringName
	var dmg_res: Dictionary = grid.apply_damage(w0_id, 130.0)
	assert_true(bool(dmg_res["valid"]) and not bool(dmg_res["destroyed"]), "partial damage preserves structure")
	assert_near(float(dmg_res["hp"]), 130.0, 0.01, "wall hp decreases by damage amount")
	assert_true(grid.compute_repair_cost(w0_id) > 0, "damaged wall reports positive repair cost")
	assert_true(bool(grid.validate_command({"action": &"repair", "structure_id": w0_id})["ok"]), "validate_command approves repair on damaged wall")

	var rep_res: Dictionary = grid.repair_structure(w0_id)
	assert_true(bool(rep_res["repaired"]), "repair_structure restores wall HP")
	assert_near(float(rep_res["hp"]), float(w0["max_hp"]), 0.01, "repaired wall returns to max_hp")
	assert_eq(grid.compute_repair_cost(w0_id), 0, "undamaged wall costs 0 to repair")

	var lethal_res: Dictionary = grid.apply_damage(w0_id, 999.0)
	assert_true(bool(lethal_res["destroyed"]), "lethal damage destroys wall")
	assert_true(grid.get_edge_structure_at(Vector2i(1, -2), 1, 0).is_empty(), "destroyed wall frees canonical edge")
	assert_true(bool(grid.can_place(&"base_wall", Vector2i(1, -2), 0, [], 1)["ok"]), "edge can be rebuilt after destruction")

	# Demolición sin devolución de materiales (demolish_refund_ratio = 0.0)
	var fence_rec: Dictionary = grid.place_structure(&"base_fence", Vector2i(3, -2), 0, 0)
	var fence_id: StringName = fence_rec["id"] as StringName
	assert_eq(grid.compute_demolish_refund(fence_id), 0, "undamaged base_fence refunds 0 scrap when demolish refund is disabled")
	grid.apply_damage(fence_id, float(fence_rec["max_hp"]) * 0.6)
	assert_eq(grid.compute_demolish_refund(fence_id), 0, "damaged base_fence also refunds 0 scrap")
	var rem_res: Dictionary = grid.remove_structure(fence_id)
	assert_true(bool(rem_res["valid"]), "remove_structure succeeds cleanly with 0 refund")
	assert_eq(int(rem_res["refund"]), 0, "remove_structure returns 0 scrap refund")
	assert_true(grid.get_structure(fence_id).is_empty(), "removed structure is erased")

	var high_rec: Dictionary = grid.place_structure(&"base_high_wall", Vector2i(4, -2), 0, 0)
	var high_id: StringName = high_rec["id"] as StringName
	assert_eq(grid.compute_demolish_refund(high_id), 0, "undamaged base_high_wall refunds 0 scrap and 0 alloy")
	assert_eq(int(grid.compute_demolish_refunds(high_id)["alloy"]), 0, "undamaged base_high_wall refunds 0 alloy")
	grid.remove_structure(high_id)

	# Puesto inicial y roundtrip de guardado
	grid.clear()
	var seeded: Array[Dictionary] = grid.seed_starter_outpost()
	assert_eq(seeded.size(), 8, "starter outpost seeds 8 initial pieces")
	var seen_pieces: Dictionary = {}
	for srec: Dictionary in seeded:
		seen_pieces[srec["piece_id"]] = true
		var s_world: Vector3 = grid.get_structure_world_pos(srec)
		assert_true(s_world.z <= -10.0, "starter outpost keeps central spawn, chest, barrel and dummies clear")
	for expected_pid: StringName in [&"base_wall", &"base_half_wall", &"base_door", &"base_fence", &"base_spikes"]:
		assert_true(seen_pieces.has(expected_pid), "starter outpost includes %s" % String(expected_pid))
	assert_true(grid.seed_starter_outpost().is_empty(), "seed_starter_outpost does not double-seed")

	var door_in_outpost: Dictionary = grid.get_edge_structure_at(Vector2i(0, -6), 0, 0)
	var outpost_door_id: StringName = door_in_outpost["id"] as StringName
	grid.toggle_door(outpost_door_id)
	var wall_in_outpost: Dictionary = grid.get_edge_structure_at(Vector2i(-2, -6), 0, 0)
	var outpost_wall_id: StringName = wall_in_outpost["id"] as StringName
	grid.apply_damage(outpost_wall_id, 60.0)

	var saved: Dictionary = grid.to_dict()
	var restored := BaseGridLogic.new()
	restored.from_dict(saved)
	assert_eq(restored.structures.size(), 8, "from_dict restores all 8 structures")
	assert_true(bool(restored.get_structure(outpost_door_id)["is_open"]), "from_dict restores open door state")
	assert_near(float(restored.get_structure(outpost_wall_id)["hp"]), 200.0, 0.01, "from_dict restores damaged HP")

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
	comm.set_base_zone(true, Vector3.ZERO)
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

	# No permite construir directamente sobre la línea de borde donde hay un jugador
	player.global_position = Vector3(0.0, 0.0, -1.0)
	var player_actors: Array[Vector3] = [player.global_position]
	var overlap_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i.ZERO, 0, 0, c1, player_actors)
	assert_false(bool(overlap_res["ok"]), "BaseService blocks building edge wall directly on top of player")

	# Muro en borde (0, 3) rot 1 consume scrap_cost actual del .tres
	var wall_cost: int = base_svc.grid.get_piece(&"base_wall").scrap_cost
	var build_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 3), 0, 1, c1, player_actors)
	var built_ok: bool = bool(build_res.get("ok", false))
	assert_true(built_ok, "BaseService builds edge wall consuming scrap")
	if built_ok:
		var built_id: StringName = (build_res["record"] as Dictionary)["id"] as StringName
		assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 100 - wall_cost, "building base_wall consumes scrap_cost from stash")
		assert_true(base_svc.structures_3d.has(built_id), "built wall has BaseStructure3D node")

		var built_node: BaseStructure3D = base_svc.structures_3d[built_id] as BaseStructure3D
		var wall_body: StaticBody3D = built_node.get_node_or_null("WallBody") as StaticBody3D
		assert_true(wall_body != null and wall_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "wall collider carries GROUP_BASE_STRUCTURE")
		assert_eq(wall_body.get_meta(EntityTags.META_ENTITY_ID, &""), built_id, "wall collider carries META_ENTITY_ID")
		assert_eq(wall_body.collision_layer, EntityTags.LAYER_WORLD_SOLID, "solid wall stays on LAYER_WORLD_SOLID")

	# Verificar Medio muro (0.95 m, escalable) y Reja (capa 16 pasante a balas y LOS, bloqueante a actores)
	var half_rec: Dictionary = base_svc.grid.get_edge_structure_at(Vector2i(-1, -6), 0, 0)
	var half_node: BaseStructure3D = base_svc.structures_3d[half_rec["id"] as StringName] as BaseStructure3D
	var half_body: StaticBody3D = half_node.get_node("HalfWallBody") as StaticBody3D
	var half_col: CollisionShape3D = half_body.get_child(0) as CollisionShape3D
	assert_true(half_body.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE), "half_wall registers in GROUP_CLIMBABLE_OBSTACLE")
	assert_false(half_body.is_in_group(EntityTags.GROUP_HIGH_OBSTACLE), "half_wall is not a high obstacle")
	assert_near((half_col.shape as BoxShape3D).size.y, 0.95, 0.01, "half_wall collider height is 0.95m")

	var fence_rec: Dictionary = base_svc.grid.get_edge_structure_at(Vector2i(1, -6), 0, 0)
	var fence_node: BaseStructure3D = base_svc.structures_3d[fence_rec["id"] as StringName] as BaseStructure3D
	var fence_body: StaticBody3D = fence_node.get_node("FenceBody") as StaticBody3D
	assert_eq(fence_body.collision_layer, EntityTags.LAYER_BALLISTIC_TRANSPARENT, "fence collider uses LAYER_BALLISTIC_TRANSPARENT (16)")
	assert_eq(CombatBallisticsUtils.HITSCAN_COLLISION_MASK & EntityTags.LAYER_BALLISTIC_TRANSPARENT, 0, "hitscan mask ignores fence layer so shots pass undamaged")
	assert_eq(ObstacleProbeUtils.DEFAULT_LOS_MASK & EntityTags.LAYER_BALLISTIC_TRANSPARENT, 0, "LOS probe mask ignores fence layer so vision passes through")
	assert_true((ObstacleProbeUtils.DEFAULT_ENV_MASK & EntityTags.LAYER_BALLISTIC_TRANSPARENT) != 0, "actor movement probe detects fence layer")

	# Verificar puerta: cerrada bloquea (GROUP_BASE_STRUCTURE), abierta deja pasar y su marco lleva META_STRUCTURE_REF
	var door_rec: Dictionary = base_svc.grid.get_edge_structure_at(Vector2i(0, -6), 0, 0)
	var door_id: StringName = door_rec["id"] as StringName
	var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
	var frame_body: StaticBody3D = door_node.get_node("DoorFrameBody") as StaticBody3D
	assert_eq(frame_body.get_meta(EntityTags.META_STRUCTURE_REF, &""), door_id, "door frame exposes META_STRUCTURE_REF for build aiming")
	assert_false(frame_body.has_meta(EntityTags.META_ENTITY_ID), "door frame does not expose META_ENTITY_ID to gunfire")
	var leaf_body: StaticBody3D = door_node.get_node("DoorHinge/DoorLeafBody") as StaticBody3D
	var leaf_col: CollisionShape3D = leaf_body.get_child(0) as CollisionShape3D
	assert_false(leaf_col.disabled, "closed door enables leaf collision")
	assert_true(leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "closed door blocks zombies via GROUP_BASE_STRUCTURE")

	assert_true(base_svc.toggle_door(door_id), "BaseService toggles door open")
	assert_true(leaf_col.disabled, "open door disables leaf collision")
	assert_false(leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE), "open door removes blocking GROUP_BASE_STRUCTURE from leaf")

	if built_ok:
		var built_id2: StringName = (build_res["record"] as Dictionary)["id"] as StringName
		# Daño vía EventBus.damage_requested + reparación con chatarra (35% de 6 * 0.5 = 1.05 -> 2 chatarra)
		EventBus.damage_requested.emit(built_id2, 130.0, &"z_test", Vector3(0.0, 1.0, 6.0), true, &"")
		assert_near(float(base_svc.grid.get_structure(built_id2)["hp"]), 130.0, 0.01, "EventBus.damage_requested reduces structure HP")
		var expected_rep: int = base_svc.grid.compute_repair_cost(built_id2)
		var rep_res: Dictionary = base_svc.repair_structure(built_id2, c1)
		assert_true(bool(rep_res["ok"]), "repair_structure succeeds with scrap")
		assert_near(float(base_svc.grid.get_structure(built_id2)["hp"]), 260.0, 0.01, "repair_structure restores full HP")
		assert_eq(comm.base_stash.grid.get_total_count(&"mat_scrap"), 100 - wall_cost - expected_rep, "repair consumes proportional scrap")

		# Demolición destruye la estructura sin devolver materiales a mochila
		var inv1: CharacterInventoryLogic = comm.get_inventory(c1)
		var bp_before: int = inv1.backpack.get_total_count(&"mat_scrap")
		var dem_res: Dictionary = base_svc.demolish_structure(built_id2, &"", true)
		assert_true(bool(dem_res["ok"]), "demolish_structure succeeds cleanly")
		assert_eq(int(dem_res["refund"]), 0, "demolishing undamaged base_wall returns 0 scrap")
		assert_false(base_svc.structures_3d.has(built_id2), "demolished structure is removed from scene map")
		assert_eq(inv1.backpack.get_total_count(&"mat_scrap"), bp_before, "demolishing leaves player backpack materials unchanged")

	# Ghost preview visibilidad
	base_svc.ghost_preview.update_preview(true, base_svc.grid.get_piece(&"base_fence"), base_svc.grid.config, Vector3(2.0, 0.0, 0.0), 1, true)
	assert_true(base_svc.ghost_preview.visible, "BaseGhostPreview3D shows on active placement")
	base_svc.ghost_preview.update_preview(false, null, base_svc.grid.config, Vector3.ZERO, 0, false)
	assert_false(base_svc.ghost_preview.visible, "BaseGhostPreview3D hides when disabled")

	# Guardado y carga roundtrip
	assert_true(save_svc.save_game("base_rt"), "saves multi-module state with base section")
	var build_extra: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 4), 0, 0, c1, [], true)
	assert_true(bool(build_extra["ok"]), "builds extra edge wall before load")
	assert_eq(base_svc.structures_3d.size(), 9 if built_ok else 8, "9 structures before load")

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
	player.global_position = Vector3(0.0, 0.0, -10.0)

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

	base_svc.step_traps(0.10)
	assert_near(zrec.hp, z_hp_before - 14.0, 0.05, "trap cooldown prevents immediate double tick")
	base_svc.step_traps(0.60)
	assert_near(zrec.hp, z_hp_before - 28.0, 0.05, "spikes tick again once cooldown expires")

	var arch: ZombieArchetypeData = zombies.sim.get_archetype(zrec.archetype_id)
	ZombieAiLogic.step_zombie(
		zrec, arch, 0.016,
		[{"id": player.entity_id, "pos": Vector3(0.0, 0.0, -10.0), "visibility_mult": 1.0, "flashlight_on": false}],
		false, Callable(), zombies.sim.records, zombies.sim.spatial_grid,
		zombies.sim.aim_focuses, zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
	)
	assert_true(zrec.desired_velocity.length() <= arch.chase_speed * 0.52, "slow_factor reduces zombie chase velocity")

	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -2), 0, 0, &"", [], true)
	var wall_id: StringName = (wall_res["record"] as Dictionary)["id"] as StringName
	var wall_pos: Vector3 = base_svc.grid.get_structure_world_pos(wall_res["record"] as Dictionary)
	zrec.position = wall_pos + Vector3(0.0, 0.0, 0.9)
	zrec.target_pos = Vector3(0.0, 0.0, -9.0)
	zrec.attack_cooldown_timer = 0.0
	zrec.last_sensor = {
		"center_blocked": true,
		"left_blocked": true,
		"right_blocked": true,
		"is_base_structure": true,
		"structure_id": wall_id,
		"hit_distance": 0.72,
		"hit_pos": wall_pos + Vector3(0.0, 0.5, 0.18),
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

	assert_true(EntityTags.is_allied_actor_id(tree, player.entity_id), "EntityTags recognizes player as allied actor")
	assert_true(EntityTags.is_allied_actor_id(tree, comp.char_id), "EntityTags recognizes companion as allied actor")
	EventBus.damage_requested.emit(wall_id, 75.0, player.entity_id, Vector3.ZERO, false, &"pistol")
	EventBus.damage_requested.emit(wall_id, 75.0, comp.char_id, Vector3.ZERO, true, &"crowbar")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), wall_hp_before, 0.01, "friendly fire from player and companion deals zero damage to base structure")

	EventBus.damage_requested.emit(wall_id, 40.0, &"zombie_99", Vector3.ZERO, true, &"")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), wall_hp_before - 40.0, 0.01, "non-allied zombie damage still damages base structure")

	var spike_res: Dictionary = base_svc.build_structure(&"base_spikes", Vector2i(0, 0), 0, 0, &"", [], true)
	var spike_id: StringName = (spike_res["record"] as Dictionary)["id"] as StringName
	var spike_node: BaseStructure3D = base_svc.structures_3d[spike_id] as BaseStructure3D
	assert_true(spike_node.is_in_group(EntityTags.GROUP_HAZARD_TRAP), "spikes register in GROUP_HAZARD_TRAP")

	player.global_position = Vector3(0.1, 0.0, 0.1)
	comp.global_position = Vector3(-0.2, 0.0, -0.2)
	var p_hp_before: float = player.health_component.logic.current_hp
	var c_hp_before: float = comp.current_hp

	player.health_component.logic.invulnerable = true
	base_svc.step_traps(0.05)
	assert_near(player.health_component.logic.current_hp, p_hp_before, 0.01, "invulnerable dodge protects player from spikes")
	assert_near(player._slow_factor, 1.0, 0.001, "invulnerable dodge prevents spike slow on player")
	assert_near(comp.current_hp, c_hp_before - 14.0, 0.05, "spikes damage companion stepping on trap")
	assert_near(comp._slow_factor, 0.48, 0.01, "spikes slow companion stepping on trap")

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
	comm.set_base_zone(true, Vector3.ZERO)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)
	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id
	build_ctrl.scrap_count_provider = func() -> int: return comm.get_available_supply(&"mat_scrap", comm.roster.active_char_id, true)
	build_ctrl.alloy_count_provider = func() -> int: return comm.get_available_supply(&"mat_alloy", comm.roster.active_char_id, true)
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

	# Seleccionar Reja [4], Pinchos [5] y Medio muro [1] y rotar [R]
	build_ctrl.select_slot(3)
	assert_eq(build_ctrl.get_selected_piece_id(), &"base_fence", "slot 3 selects base_fence")
	build_ctrl.select_slot(4)
	assert_eq(build_ctrl.get_selected_piece_id(), &"base_spikes", "slot 4 selects base_spikes")
	build_ctrl.select_slot(0)
	assert_eq(build_ctrl.get_selected_piece_id(), &"base_half_wall", "slot 0 selects base_half_wall")
	build_ctrl.rotate_cw()
	assert_eq(build_ctrl.rot_steps, 1, "rotate_cw advances rot_steps")
	assert_true(build_ctrl.manual_rot_locked, "rotate_cw locks manual rotation after pressing [R]")
	assert_eq(build_hud._orient_lbl.text, "O · FIJO", "BaseBuildHud shows compact direction + FIJO without NV.1")
	build_ctrl.reset_auto_rotation()
	assert_false(build_ctrl.manual_rot_locked, "reset_auto_rotation restores auto edge snapping")

	# Colocar muro de borde en (0, -2) rot=0 -> borde en (0.0, 0.0, -5.0)
	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -2), 0, 0, c1, [], false)
	var wall_ok: bool = bool(wall_res.get("ok", false))
	assert_true(wall_ok, "places edge base_wall at (0, -2) rot=0")
	var wall_id: StringName = &""
	var top_aim: Dictionary = {}
	if wall_ok:
		wall_id = (wall_res["record"] as Dictionary)["id"] as StringName
		var wall_node: BaseStructure3D = base_svc.structures_3d[wall_id] as BaseStructure3D
		var wall_body: StaticBody3D = wall_node.get_node("WallBody") as StaticBody3D

		top_aim = BaseBuildController.evaluate_aim_hit(
			true, Vector3(0.0, 2.0, -5.0), Vector3.UP, wall_body,
			Vector3(0.0, 4.0, -1.0), Vector3(0.0, -0.5, -1.0).normalized(),
			base_svc.grid, &"base_wall", [], 194, []
		)
		assert_false(bool(top_aim["can_build"]), "aiming top face of ground-level wall does not stack a second level")
		assert_eq(top_aim["cell"], Vector2i(0, -2), "top face keeps edge cell (0, -2)")
		assert_eq(int(top_aim["level"]), 0, "top face stays clamped at level 0")
		assert_eq(top_aim["target_structure_id"], wall_id, "top face detects existing wall for repair/demolish")

	# Apuntar al marco de una puerta abierta sigue resolviendo su ID vía META_STRUCTURE_REF
	var door_res: Dictionary = base_svc.build_structure(&"base_door", Vector2i(2, -2), 0, 0, c1, [], false)
	var door_ok: bool = bool(door_res.get("ok", false))
	assert_true(door_ok, "places edge base_door at (2, -2) rot=0")
	if door_ok:
		var door_id: StringName = (door_res["record"] as Dictionary)["id"] as StringName
		base_svc.toggle_door(door_id)
		var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
		var door_frame: StaticBody3D = door_node.get_node("DoorFrameBody") as StaticBody3D
		var frame_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
			true, Vector3(3.2, 1.0, -5.0), Vector3.FORWARD, door_frame,
			Vector3(3.2, 1.5, -1.0), Vector3.FORWARD,
			base_svc.grid, &"base_wall", [], 187, []
		)
		assert_eq(frame_aim["target_structure_id"], door_id, "aiming open DoorFrameBody resolves door ID via META_STRUCTURE_REF")

	# Pinchos sin collider físico igual son detectados por celda en grilla 2.0 m (celda (1,-2) -> x=2.0, z=-4.0)
	var spike_res: Dictionary = base_svc.build_structure(&"base_spikes", Vector2i(1, -2), 0, 0, c1, [], false)
	var spike_ok: bool = bool(spike_res.get("ok", false))
	assert_true(spike_ok, "places cell base_spikes at (1, -2)")
	if spike_ok:
		var spike_id: StringName = (spike_res["record"] as Dictionary)["id"] as StringName
		var spike_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
			true, Vector3(2.0, 0.0, -4.0), Vector3.UP, null,
			Vector3(2.0, 2.0, -2.0), Vector3(0.0, -0.5, -1.0).normalized(),
			base_svc.grid, &"base_wall", [], 182, []
		)
		assert_eq(spike_aim["target_structure_id"], spike_id, "aiming ground cell with base_spikes resolves trap structure ID without collider")

	# Brasero de fuego posee FireTrapPickArea en LAYER_BALLISTIC_TRANSPARENT para puntería sin bloquear balas ni paso
	comm.base_stash.grid.add_stackable(&"mat_alloy", 4, comm.get_item_templates(), comm.id_gen)
	var fire_res: Dictionary = base_svc.build_structure(&"base_fire_trap", Vector2i(3, -3), 0, 0, c1, [], false)
	var fire_ok: bool = bool(fire_res.get("ok", false))
	assert_true(fire_ok, "places base_fire_trap with alloy")
	if fire_ok:
		var fire_id: StringName = (fire_res["record"] as Dictionary)["id"] as StringName
		var fire_node: BaseStructure3D = base_svc.structures_3d[fire_id] as BaseStructure3D
		var fire_pick: Area3D = fire_node.get_node_or_null("FireTrapPickArea") as Area3D
		assert_true(fire_pick != null and fire_pick.collision_layer == EntityTags.LAYER_BALLISTIC_TRANSPARENT, "fire trap spawns FireTrapPickArea on ballistic-transparent layer")
		assert_eq(fire_pick.get_meta(EntityTags.META_STRUCTURE_REF, &""), fire_id, "FireTrapPickArea exposes META_STRUCTURE_REF")
		var fire_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
			true, Vector3(6.0, 0.25, -6.0), Vector3.UP, fire_pick,
			Vector3(6.0, 2.0, -4.0), Vector3(0.0, -0.5, -1.0).normalized(),
			base_svc.grid, &"base_wall", [], 170, []
		)
		assert_eq(fire_aim["target_structure_id"], fire_id, "aiming FireTrapPickArea resolves fire trap structure ID")

	# Ghost preview cambia silueta minimalista para puerta, brasero y muro alto sin texto
	base_svc.ghost_preview.update_preview(true, base_svc.grid.get_piece(&"base_door"), base_svc.grid.config, Vector3.ZERO, 0, true)
	assert_true(base_svc.ghost_preview.visible, "ghost preview renders door silhouette")
	base_svc.ghost_preview.update_preview(true, base_svc.grid.get_piece(&"base_high_wall"), base_svc.grid.config, Vector3.ZERO, 2, false)
	assert_true(base_svc.ghost_preview.visible, "ghost preview renders high_wall with rear scaffold")

	# [X] repara si está dañado; demolición canalizada requiere mantener 1.0s
	if wall_ok:
		base_svc.damage_structure(wall_id, 130.0)
		build_ctrl._last_aim_result = top_aim
		var rep_res: Dictionary = build_ctrl.try_repair_or_demolish(false)
		assert_true(bool(rep_res["ok"]), "try_repair_or_demolish repairs damaged wall first")
		assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), 260.0, 0.01, "wall repaired to full HP")

		build_ctrl._last_aim_result = top_aim
		var hold_start: Dictionary = build_ctrl.try_repair_or_demolish(false, true)
		assert_true(bool(hold_start.get("holding", false)), "channeled demolish on undamaged wall starts 1.0s hold")
		var blocked_place: Dictionary = build_ctrl.try_place_current()
		assert_false(bool(blocked_place["ok"]), "cannot place structure while demolish hold is active")
		var hold_half: Dictionary = build_ctrl.step_demolish_hold(0.45, true)
		assert_true(bool(hold_half["active"]) and not bool(hold_half["completed"]), "holding less than 1.0s does not demolish yet")
		var hold_abort: Dictionary = build_ctrl.step_demolish_hold(0.10, false)
		assert_true(bool(hold_abort["cancelled"]), "releasing [X] early cancels demolish hold")
		assert_true(base_svc.grid.structures.has(wall_id), "aborted demolish preserves structure")

		build_ctrl._last_aim_result = top_aim
		build_ctrl.try_repair_or_demolish(false, true)
		var hold_done: Dictionary = build_ctrl.step_demolish_hold(1.05, true)
		assert_true(bool(hold_done["completed"]), "holding [X] for 1.0s completes demolition")
		assert_false(base_svc.grid.structures.has(wall_id), "demolished wall removed from grid after 1.0s hold")

	build_ctrl.set_enabled(false)
	assert_false(player.build_mode_active, "disabling build mode restores combat input")
	assert_false(build_ctrl.manual_rot_locked, "disabling build mode resets manual rotation lock back to auto")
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

	SandboxArenaBuilder.build(root, false)

	var ring_barricades: int = 0
	var camp_lights: int = 0
	var camp_signs: int = 0
	for child: Node in root.get_children():
		if child is OmniLight3D:
			camp_lights += 1
		if child is Label3D and (child as Label3D).text == "CAMPAMENTO BASE":
			camp_signs += 1
		if child.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE) and child.get_meta(EntityTags.META_OBSTACLE_KIND, &"") == EntityTags.OBSTACLE_KIND_BARRICADE:
			ring_barricades += 1

	assert_eq(ring_barricades, 0, "SandboxArenaBuilder spawns zero indestructible perimeter ring barricades")
	assert_eq(camp_lights, 0, "SandboxArenaBuilder spawns zero fixed camp lights at origin")
	assert_eq(camp_signs, 0, "SandboxArenaBuilder spawns zero fixed CAMPAMENTO BASE sign at origin")

	var chest := BaseStashChest3D.new()
	root.add_child(chest)
	chest.set_chest_active(false, Vector3.ZERO)
	assert_true(chest._camp_light != null and not chest._camp_light.visible, "BaseStashChest3D camp light stays hidden while unplaced")
	chest.set_chest_active(true, Vector3(12.0, 0.0, -8.0), &"chest_test", 0.0)
	assert_true(chest._camp_light.visible, "BaseStashChest3D camp light turns visible when chest is placed")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	var env_root := Node3D.new()
	env_root.name = "TestArenaEnvOnlyRoot"
	env_root.process_mode = Node.PROCESS_MODE_DISABLED
	if tree != null and tree.root != null:
		tree.root.add_child(env_root)
	SandboxArenaBuilder.setup_environment(env_root)
	assert_true(env_root.get_node_or_null("SunLight") is DirectionalLight3D, "setup_environment creates SunLight")
	assert_true(env_root.get_node_or_null("WorldEnvironment") is WorldEnvironment, "setup_environment creates WorldEnvironment")
	var static_count: int = 0
	for c: Node in env_root.get_children():
		if c is StaticBody3D or c is CombatTargetDummy:
			static_count += 1
	assert_eq(static_count, 0, "setup_environment spawns zero test cover props or target dummies")
	if env_root.get_parent() != null:
		env_root.get_parent().remove_child(env_root)
	env_root.free()


func _test_phase3_interact_targeting_and_blueprint_wiring() -> void:
	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()
	var root: Node3D = _mount_root("TestBasePhase3Root")

	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	var build_ctrl := BaseBuildController.new()

	root.add_child(comm)
	root.add_child(player)
	root.add_child(base_svc)
	root.add_child(build_ctrl)

	comm.bind_player_node(player)
	comm.set_base_zone(true, Vector3.ZERO)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)
	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Sofia", &"survivor_01", stats, Color.WHITE)
	var hw_piece: BasePieceData = base_svc.grid.get_piece(&"base_high_wall")
	var need_scrap: int = maxi(120, hw_piece.scrap_cost * 4 if hw_piece != null else 120)
	var need_alloy: int = maxi(10, hw_piece.advanced_cost * 2 if hw_piece != null else 10)
	comm.base_stash.grid.add_stackable(&"mat_scrap", need_scrap, comm.get_item_templates(), comm.id_gen)
	comm.base_stash.grid.add_stackable(&"mat_alloy", need_alloy, comm.get_item_templates(), comm.id_gen)

	# Puerta en (0, -1) rot=0 -> borde norte en z = -3.0
	var door_res: Dictionary = base_svc.build_structure(&"base_door", Vector2i(0, -1), 0, 0, c1, [], false)
	var door_ok: bool = bool(door_res.get("ok", false))
	assert_true(door_ok, "places door for Phase 3 look-target test")
	if door_ok:
		var door_id: StringName = (door_res["record"] as Dictionary)["id"] as StringName
		var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
		var door_frame: StaticBody3D = door_node.get_node("DoorFrameBody") as StaticBody3D

		# Jugador cerca de la puerta pero mirando en sentido opuesto -> no debe activar la puerta por proximidad ciega
		var near_door_pos := Vector3(0.0, 0.0, -2.0)
		var look_away: Dictionary = base_svc.resolve_interact_target(
			near_door_pos, near_door_pos + Vector3(0.0, 1.4, 0.0), Vector3.BACK, null
		)
		assert_eq(look_away["id"], &"", "looking away from nearby door does not select door interact target")

		# Mirando hacia la puerta (cono de mirada y/o colision directa con DoorFrameBody) -> selecciona puerta
		var look_cone: Dictionary = base_svc.resolve_interact_target(
			near_door_pos, near_door_pos + Vector3(0.0, 1.4, 0.0), Vector3.FORWARD, null
		)
		assert_eq(look_cone["id"], door_id, "looking toward nearby door selects door interact target")
		assert_eq(look_cone["kind"], &"door", "door interact target reports kind=door")

		var look_direct: Dictionary = base_svc.resolve_interact_target(
			near_door_pos, near_door_pos + Vector3(0.0, 1.4, 0.0), Vector3.FORWARD, door_frame
		)
		assert_eq(look_direct["id"], door_id, "direct collider hit on DoorFrameBody selects door interact target")

		# Si el raycast apunta directamente a un collider interactivo externo (ej. BaseStashChest3D con is_player_in_range), cede el foco
		var chest_mock := Node3D.new()
		var chest_script := GDScript.new()
		chest_script.source_code = "extends Node3D\nfunc is_player_in_range() -> bool:\n\treturn true\n"
		chest_script.reload()
		chest_mock.set_script(chest_script)
		root.add_child(chest_mock)
		var yield_to_chest: Dictionary = base_svc.resolve_interact_target(
			near_door_pos, near_door_pos + Vector3(0.0, 1.4, 0.0), Vector3.FORWARD, chest_mock
		)
		assert_eq(yield_to_chest["id"], &"", "BaseService yields [E] interact focus when aiming directly at chest collider")

		# Muro alto en (2, -1) rot=0 -> borde en (4.0, 0.0, -3.0), escalera trasera en z = -1.55
		var high_res: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(2, -1), 0, 0, c1, [], false)
		var high_ok: bool = bool(high_res.get("ok", false))
		assert_true(high_ok, "places high wall for scaffold interact test")
		if high_ok:
			var high_id: StringName = (high_res["record"] as Dictionary)["id"] as StringName
			var high_node: BaseStructure3D = base_svc.structures_3d[high_id] as BaseStructure3D
			var high_body: StaticBody3D = high_node.get_node("HighWallBody") as StaticBody3D
			var front_near_pos := Vector3(4.0, 0.0, -3.8)
			var look_front_cone: Dictionary = base_svc.resolve_interact_target(
				front_near_pos, front_near_pos + Vector3(0.0, 1.4, 0.0), Vector3.BACK, null
			)
			assert_eq(look_front_cone["id"], &"", "standing in front of high wall (cone) does not allow scaffold_up")
			var look_front_direct: Dictionary = base_svc.resolve_interact_target(
				front_near_pos, front_near_pos + Vector3(0.0, 1.4, 0.0), Vector3.BACK, high_body
			)
			assert_eq(look_front_direct["id"], &"", "standing in front of high wall (direct collider) does not allow scaffold_up")
			assert_eq(base_svc.find_nearest_scaffold_id(front_near_pos), &"", "find_nearest_scaffold_id ignores front face of high wall")

			var ladder_near_pos := Vector3(4.0, 0.0, -1.2)
			var look_ladder: Dictionary = base_svc.resolve_interact_target(
				ladder_near_pos, ladder_near_pos + Vector3(0.0, 1.4, 0.0), Vector3.FORWARD, null
			)
			assert_eq(look_ladder["id"], high_id, "looking at rear scaffold ladder selects scaffold_up target")
			assert_eq(look_ladder["kind"], &"scaffold_up", "scaffold interact target reports kind=scaffold_up")

			# Usar el andamio cancela cualquier canal de reparacion activo del actor
			player.global_position = near_door_pos
			base_svc.damage_structure(door_id, 50.0)
			var rep_start: Dictionary = base_svc.start_repair_channel(c1, door_id, false)
			assert_true(bool(rep_start.get("ok", false)), "starts repair channel on damaged door")
			assert_true(bool(base_svc.get_channel_snapshot(c1)["active"]), "repair channel is active before scaffold toggle")
			player.global_position = ladder_near_pos
			var scaf_up: Dictionary = base_svc.toggle_scaffold(high_id, c1)
			assert_true(bool(scaf_up.get("ok", false)) and bool(scaf_up.get("on_scaffold", false)), "player teleports onto scaffold deck")
			assert_false(bool(base_svc.get_channel_snapshot(c1)["active"]), "using scaffold cancels active repair channel")

			# Estando sobre el andamio, siempre prioriza scaffold_down aunque mire hacia otro lado
			var on_deck_pos: Vector3 = player.global_position
			var look_down: Dictionary = base_svc.resolve_interact_target(
				on_deck_pos, on_deck_pos + Vector3(0.0, 1.4, 0.0), Vector3.BACK, null
			)
			assert_eq(look_down["id"], high_id, "standing on scaffold always keeps scaffold_down interact target")
			assert_eq(look_down["kind"], &"scaffold_down", "standing on scaffold reports kind=scaffold_down")

	# Bloqueo y desbloqueo de planos en BaseBuildController (set_unlocked_blueprints)
	var gated_piece := BasePieceData.new()
	gated_piece.piece_id = &"test_gated_wall"
	gated_piece.display_name = "Muro reforzado"
	gated_piece.placement_slot = BasePieceData.PlacementSlot.EDGE
	gated_piece.scrap_cost = 4
	gated_piece.max_hp = 300.0
	gated_piece.required_blueprint_id = &"reinforced_wall"
	base_svc.grid.pieces[&"test_gated_wall"] = gated_piece

	build_ctrl.set_unlocked_blueprints([])
	var locked_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(0.0, 0.0, 5.0), Vector3.UP, null,
		Vector3(0.0, 2.0, 7.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"test_gated_wall", [], 100, build_ctrl.unlocked_blueprints
	)
	assert_false(bool(locked_aim["can_build"]), "evaluate_aim_hit blocks piece when required blueprint is locked")

	build_ctrl.set_unlocked_blueprints([&"reinforced_wall"])
	assert_true(build_ctrl.unlocked_blueprints.has(&"reinforced_wall"), "set_unlocked_blueprints stores unlocked blueprint IDs")
	var unlocked_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(0.0, 0.0, 5.0), Vector3.UP, null,
		Vector3(0.0, 2.0, 7.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"test_gated_wall", [], 100, build_ctrl.unlocked_blueprints
	)
	assert_true(bool(unlocked_aim["can_build"]), "evaluate_aim_hit allows piece after set_unlocked_blueprints")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_conns, "zero leaked loot_pickup_requested connections after phase 3 test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections after phase 3 test")
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested connections after phase 3 test")


func _test_phase_b_movable_base_stash_chest() -> void:
	var pieces: Dictionary = GameDataCatalog.load_base_piece_map()
	var chest_piece := pieces.get(&"base_stash_chest", null) as BasePieceData
	assert_true(chest_piece != null, "base_stash_chest BasePieceData loads from catalog")
	assert_true(chest_piece.is_chest and chest_piece.indestructible and chest_piece.pickup_on_demolish, "chest piece marks chest/indestructible/pickup_on_demolish flags")
	assert_eq(chest_piece.max_placed_count, 1, "chest piece restricts placement to 1 instance")
	assert_eq(chest_piece.scrap_cost, 0, "chest piece costs 0 scrap")
	assert_eq(chest_piece.advanced_cost, 0, "chest piece costs 0 alloy")
	assert_eq(chest_piece.requires_inventory_item_id, GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, "chest piece requires base_stash_chest item in backpack")

	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestPhaseBChestRoot")

	var comm := CommunityService.new()
	var base_svc := BaseService.new()
	var chest_3d := BaseStashChest3D.new()
	var player := PlayerCombatController.new()
	var build_ctrl := BaseBuildController.new()
	root.add_child(comm)
	root.add_child(base_svc)
	root.add_child(chest_3d)
	root.add_child(player)
	root.add_child(build_ctrl)

	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var cid: StringName = comm.recruit_survivor("Líder", &"survivor_01", stats, Color.WHITE)
	comm.set_base_zone(false, Vector3.ZERO)
	chest_3d.set_chest_active(false, Vector3.ZERO)

	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id
	build_ctrl.item_owned_provider = func(item_id: StringName) -> bool:
		return comm.has_stash_chest_in_inventory(comm.roster.active_char_id) if item_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID else true
	build_ctrl.custom_place_commit_handler = func(piece_id: StringName, world_pos: Vector3, _sid: StringName) -> bool:
		return piece_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID and comm.consume_stash_chest_from_inventory(comm.roster.active_char_id, world_pos)
	build_ctrl.custom_demolish_validator = func(_sid: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		var chk: Dictionary = comm.can_pickup_stash_chest(comm.roster.active_char_id)
		return {"ok": bool(chk.get("allowed", false)), "reason": str(chk.get("reason", ""))}
	build_ctrl.custom_demolish_commit_handler = func(_sid: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		return comm.pickup_stash_chest_to_inventory(comm.roster.active_char_id, false)

	build_ctrl.set_enabled(true)
	build_ctrl.select_slot(8)
	assert_eq(build_ctrl.get_selected_piece_id(), &"base_stash_chest", "slot 9 selects base_stash_chest")

	# Sin el cofre en mochila debe rechazar colocación
	var aim_missing: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(4.0, 0.0, 4.0), Vector3.UP, null,
		Vector3(4.0, 2.0, 7.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, false
	)
	assert_false(bool(aim_missing["can_build"]), "blocks chest placement when player does not carry it")

	# Al otorgar el cofre en mochila, permite colocarlo en una celda libre
	assert_true(comm.grant_stash_chest_to_character(cid), "grants base_stash_chest to starting character")
	player.global_position = Vector3(0.0, 0.05, 8.0)
	var first_pos := Vector3(4.0, 0.0, 4.0)
	build_ctrl._last_aim_result = BaseBuildController.evaluate_aim_hit(
		true, first_pos, Vector3.UP, null,
		Vector3(4.0, 2.0, 7.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	assert_true(bool(build_ctrl._last_aim_result["can_build"]), "allows chest placement while item is in backpack")
	var placed_res: Dictionary = build_ctrl.try_place_current()
	var placed_ok: bool = bool(placed_res.get("ok", false))
	assert_true(placed_ok, "try_place_current places base_stash_chest")
	if not placed_ok:
		_unmount_root(root)
		return
	var chest_sid: StringName = (placed_res["record"] as Dictionary)["id"] as StringName
	assert_false(comm.has_stash_chest_in_inventory(cid), "placing chest consumes item from backpack")
	assert_true(comm.base_placed, "placing chest activates base_placed")
	assert_near(comm.base_position.x, first_pos.x, 0.05, "base_position matches placed chest X")
	assert_near(comm.base_position.z, first_pos.z, 0.05, "base_position matches placed chest Z")

	chest_3d.set_chest_active(true, comm.base_position, chest_sid, 0.0)
	assert_true(chest_3d.active and chest_3d.visible, "BaseStashChest3D activates on placement")
	assert_eq(chest_3d.get_meta(EntityTags.META_ENTITY_ID, &""), chest_sid, "BaseStashChest3D links structure_id metadata")

	# Indestructible y límite de 1 instancia
	var dmg_res: Dictionary = base_svc.damage_structure(chest_sid, 500.0, &"z_att_1")
	assert_false(bool(dmg_res["valid"]), "chest rejects zombie/combat damage")
	assert_true(bool(dmg_res.get("indestructible", false)), "chest reports indestructible flag on damage attempt")
	assert_false(bool(base_svc.grid.can_place(&"base_stash_chest", Vector2i(5, 5), 0)["ok"]), "blocks placing a second chest")

	# Bloqueo al intentar recoger con ítems en el baúl
	var tmpls: Dictionary = comm.get_item_templates()
	comm.base_stash.grid.add_stackable(&"mat_scrap", 10, tmpls, comm.id_gen)
	build_ctrl._last_aim_result = {
		"has_target": true,
		"can_build": false,
		"reason": "",
		"cell": Vector2i(2, 2),
		"level": 0,
		"rot_steps": 0,
		"world_pos": first_pos,
		"target_structure_id": chest_sid,
		"target_record": base_svc.grid.get_structure(chest_sid),
		"target_debris_id": &"",
		"target_debris_record": {},
	}
	var blocked_pick: Dictionary = build_ctrl.try_repair_or_demolish(false, true)
	assert_false(bool(blocked_pick.get("ok", true)), "blocks [X] pickup while base_stash is non-empty")
	assert_true(base_svc.grid.structures.has(chest_sid), "chest remains placed after blocked pickup")

	# Vaciar baúl y recoger manteniendo [X] 1.0 s
	for iid_var: Variant in comm.base_stash.grid.items.keys().duplicate():
		comm.base_stash.grid.remove_item(iid_var as StringName, tmpls)
	var hold_start: Dictionary = build_ctrl.try_repair_or_demolish(false, true)
	assert_true(bool(hold_start.get("holding", false)), "starts 1.0s [X] hold once stash is empty and space is free")
	var step_done: Dictionary = build_ctrl.step_demolish_hold(BaseBuildController.DEMOLISH_HOLD_DURATION + 0.05, true)
	assert_true(bool(step_done.get("completed", false)), "completes chest pickup hold after 1.0s")
	assert_true(comm.has_stash_chest_in_inventory(cid), "returns base_stash_chest 2x3 item to backpack")
	assert_false(base_svc.grid.structures.has(chest_sid), "removes chest structure from BaseGridLogic on pickup")
	assert_false(comm.base_placed, "deactivates base_placed when chest is picked up")

	chest_3d.set_chest_active(false, Vector3.ZERO)
	assert_false(chest_3d.active or chest_3d.visible, "BaseStashChest3D hides when chest is picked up")

	# Reubicación en una segunda celda
	var second_pos := Vector3(-6.0, 0.0, 2.0)
	build_ctrl._last_aim_result = BaseBuildController.evaluate_aim_hit(
		true, second_pos, Vector3.UP, null,
		Vector3(-6.0, 2.0, 5.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	var relocated_res: Dictionary = build_ctrl.try_place_current()
	assert_true(bool(relocated_res["ok"]), "places relocated chest in second position")
	assert_true(comm.base_placed, "reactivated base_placed after relocation")
	assert_near(comm.base_position.x, second_pos.x, 0.05, "updated base_position X to second cell")
	assert_near(comm.base_position.z, second_pos.z, 0.05, "updated base_position Z to second cell")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_conns, "zero leaked loot_pickup_requested connections after phase B chest test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections after phase B chest test")


func _test_phase_b_hud_ownership_rollback_and_save_roundtrip() -> void:
	var base_switch_conns: int = EventBus.get_signal_connection_list(&"character_switched").size()
	var base_sup_conns: int = EventBus.get_signal_connection_list(&"supply_counts_changed").size()
	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhaseBHudSaveRoot")

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var zombies := ZombieService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	var chest_3d := BaseStashChest3D.new()
	var build_ctrl := BaseBuildController.new()
	var build_hud := BaseBuildHud.new()
	var save_svc := SaveService.new()
	save_svc.repository = SaveRepositoryLogic.new(TEST_BASE_SAVE_DIR)
	save_svc.repository.delete_slot("chest_roundtrip")

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(zombies)
	root.add_child(player)
	root.add_child(base_svc)
	root.add_child(chest_3d)
	root.add_child(build_ctrl)
	root.add_child(build_hud)
	root.add_child(save_svc)

	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)

	save_svc.register_section(&"progression", Callable(prog, "export_state"), Callable(prog, "import_state"), 10)
	save_svc.register_section(&"community", Callable(comm, "export_state"), Callable(comm, "import_state"), 20)
	save_svc.register_section(&"player", Callable(player, "export_state"), Callable(player, "import_state"), 30)
	save_svc.register_section(&"zombies", Callable(zombies, "export_state"), Callable(zombies, "import_state"), 40)
	save_svc.register_section(&"base", Callable(base_svc, "export_state"), Callable(base_svc, "import_state"), 45)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c_lead: StringName = comm.recruit_survivor("Líder", &"survivor_01", stats, Color.WHITE)
	var c_comp: StringName = comm.recruit_survivor("Elena", &"survivor_06", stats, Color.WHITE, &"crowbar")
	prog.register_character(c_lead, stats)
	prog.register_character(c_comp, stats)
	comm.toggle_companion(c_comp, true)
	comm.set_base_zone(false, Vector3.ZERO)
	comm.grant_stash_chest_to_character(c_lead)
	chest_3d.set_chest_active(false, Vector3.ZERO)
	assert_false(chest_3d.visible, "chest 3D starts hidden while carried in backpack")
	assert_true(chest_3d._col_shape != null and chest_3d._col_shape.disabled, "chest 3D disables collision while hidden")

	comm.base_zone_changed.connect(func(placed: bool, bpos: Vector3) -> void:
		var chest_ids: Array[StringName] = base_svc.grid.find_structure_ids_by_piece(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
		var c_sid: StringName = chest_ids[0] if (placed and not chest_ids.is_empty()) else &""
		chest_3d.set_chest_active(placed, bpos, c_sid, 0.0)
	)
	build_ctrl.build_state_updated.connect(func(snap: Dictionary) -> void: build_hud.apply_snapshot(snap))
	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id
	build_ctrl.item_owned_provider = func(item_id: StringName) -> bool:
		return comm.has_stash_chest_in_inventory(comm.roster.active_char_id) if item_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID else true

	var fail_commit := {"force_fail": false}
	build_ctrl.custom_place_commit_handler = func(piece_id: StringName, world_pos: Vector3, _sid: StringName) -> bool:
		if bool(fail_commit["force_fail"]):
			return false
		return piece_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID and comm.consume_stash_chest_from_inventory(comm.roster.active_char_id, world_pos)
	build_ctrl.custom_demolish_validator = func(_sid: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		var chk: Dictionary = comm.can_pickup_stash_chest(comm.roster.active_char_id)
		return {"ok": bool(chk.get("allowed", false)), "reason": str(chk.get("reason", ""))}
	build_ctrl.custom_demolish_commit_handler = func(_sid: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		return comm.pickup_stash_chest_to_inventory(comm.roster.active_char_id, false)

	build_ctrl.set_enabled(true)
	build_ctrl.select_slot(8)

	# 1) Estado de HUD y firma cuando el personaje activo lleva el cofre y al cambiar a compañero sin cofre
	var snap_lead: Dictionary = build_ctrl.build_hud_snapshot()
	var card9_lead: Dictionary = (snap_lead["pieces"] as Array)[8] as Dictionary
	assert_true(bool(card9_lead["requires_item"]) and bool(card9_lead["has_item"]) and bool(card9_lead["affordable"]), "slot 9 snapshot marks owned chest as buildable")
	assert_eq((build_hud._card_nodes[8]["cost"] as Label).text, "EN MOCH.", "BaseBuildHud renders EN MOCH. when active character owns chest")

	var sig_owned: String = BaseBuildHudLogic.build_signature(true, 8, 0, 0, 0, base_svc.grid, {}, {"active": false, "progress": 0.0}, false, {}, {&"base_stash_chest": true})
	var sig_missing: String = BaseBuildHudLogic.build_signature(true, 8, 0, 0, 0, base_svc.grid, {}, {"active": false, "progress": 0.0}, false, {}, {&"base_stash_chest": false})
	assert_true(sig_owned != sig_missing, "HUD signature invalidates when chest ownership changes")

	player.global_position = Vector3(1.0, 0.05, 1.0)
	comm.switch_to_character(c_comp)
	var snap_comp: Dictionary = build_ctrl.build_hud_snapshot()
	var card9_comp: Dictionary = (snap_comp["pieces"] as Array)[8] as Dictionary
	assert_false(bool(card9_comp["has_item"]) or bool(card9_comp["affordable"]), "switching to companion without chest disables slot 9 affordability")
	assert_eq((build_hud._card_nodes[8]["cost"] as Label).text, "SIN COFRE", "BaseBuildHud renders SIN COFRE when active character lacks chest")

	build_ctrl._last_aim_result = BaseBuildController.evaluate_aim_hit(
		true, Vector3(8.0, 0.0, -6.0), Vector3.UP, null,
		Vector3(8.0, 2.0, -3.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, false
	)
	assert_false(bool(build_ctrl.try_place_current()["ok"]), "rejects chest placement while switched to companion without item")

	# Volver al líder
	comm.switch_to_character(c_lead)
	assert_eq((build_hud._card_nodes[8]["cost"] as Label).text, "EN MOCH.", "BaseBuildHud restores EN MOCH. on switching back to chest carrier")

	# 2) Silueta ghost preview de cofre y rollback atómico si falla custom_place_commit_handler
	var chest_piece: BasePieceData = base_svc.grid.get_piece(&"base_stash_chest")
	base_svc.ghost_preview.update_preview(true, chest_piece, base_svc.grid.config, Vector3(8.0, 0.0, -6.0), 0, true)
	assert_true(base_svc.ghost_preview.visible, "ghost preview visible for chest")
	assert_eq(base_svc.ghost_preview._active_key, &"chest", "ghost preview uses dedicated chest silhouette")

	fail_commit["force_fail"] = true
	player.global_position = Vector3(0.0, 0.05, 0.0)
	build_ctrl._last_aim_result = BaseBuildController.evaluate_aim_hit(
		true, Vector3(8.0, 0.0, -6.0), Vector3.UP, null,
		Vector3(8.0, 2.0, -3.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	var rollback_res: Dictionary = build_ctrl.try_place_current()
	assert_false(bool(rollback_res["ok"]), "try_place_current fails cleanly if custom_place_commit_handler rejects")
	assert_eq(base_svc.grid.count_structures_by_piece(&"base_stash_chest"), 0, "failed commit rolls back chest from BaseGridLogic")
	assert_eq(base_svc.structures_3d.size(), 0, "failed commit leaves zero chest BaseStructure3D nodes")
	fail_commit["force_fail"] = false

	# 3) SaveService roundtrip con cofre sin colocar
	assert_true(save_svc.save_game("chest_roundtrip"), "saves game with unplaced chest in backpack")
	assert_true(save_svc.load_game("chest_roundtrip"), "loads game with unplaced chest")
	assert_false(build_ctrl.active, "load_game closes build mode on world_state_reset")
	assert_false(comm.base_placed, "loaded unplaced save keeps base_placed = false")
	assert_near(zombies.sim.safe_zone_radius, 0.0, 0.001, "loaded unplaced save keeps zombie safe_zone_radius = 0")
	assert_true(comm.has_stash_chest_in_inventory(c_lead), "loaded unplaced save keeps chest item in leader backpack")

	# 4) Colocar cofre -> sin malla duplicada en BaseStructure3D, bloquea celda, activa COLOCADO + colisión + safe_zone_radius
	build_ctrl.set_enabled(true)
	build_ctrl._last_aim_result = BaseBuildController.evaluate_aim_hit(
		true, Vector3(8.0, 0.0, -6.0), Vector3.UP, null,
		Vector3(8.0, 2.0, -3.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	var place_ok: Dictionary = build_ctrl.try_place_current()
	var placed_ok: bool = bool(place_ok.get("ok", false))
	assert_true(placed_ok, "places chest at (4, -3)")
	if placed_ok:
		var chest_sid: StringName = (place_ok["record"] as Dictionary)["id"] as StringName
		var chest_struct_node: BaseStructure3D = base_svc.structures_3d[chest_sid] as BaseStructure3D
		assert_eq(chest_struct_node.get_child_count(), 0, "BaseStructure3D omits duplicate mesh/collider for chest")
		assert_false(bool(base_svc.grid.can_place(&"base_spikes", Vector2i(4, -3), 0)["ok"]), "chest occupies ground cell preventing overlapping trap")
		assert_false(chest_3d._col_shape.disabled, "BaseStashChest3D enables collision after placement")
		assert_near(zombies.sim.safe_zone_radius, CommunityService.BASE_ZONE_RADIUS, 0.01, "placing chest activates zombie safe_zone_radius")
		assert_near(zombies.sim.safe_zone_center.x, 8.0, 0.05, "placing chest syncs zombie safe_zone_center X")
		assert_eq((build_hud._card_nodes[8]["cost"] as Label).text, "COLOCADO", "BaseBuildHud updates slot 9 to COLOCADO once placed")

		# 5) Prompts del HUD al apuntar y recoger + bloqueo por falta de espacio 2x3 con baúl vacío
		build_ctrl._last_aim_result = {
			"has_target": true,
			"can_build": false,
			"reason": "Solo se puede colocar 1",
			"cell": Vector2i(4, -3),
			"level": 0,
			"rot_steps": 0,
			"world_pos": Vector3(8.0, 0.0, -6.0),
			"target_structure_id": chest_sid,
			"target_record": base_svc.grid.get_structure(chest_sid),
			"target_debris_id": &"",
			"target_debris_record": {},
		}
		var aim_snap: Dictionary = build_ctrl.build_hud_snapshot()
		var tgt_info: Dictionary = aim_snap["target_structure"] as Dictionary
		assert_true(bool(tgt_info.get("pickup_on_demolish", false)) and bool(tgt_info.get("indestructible", false)), "HUD target snapshot exposes pickup_on_demolish & indestructible")
		build_hud.apply_snapshot(aim_snap)
		assert_true(build_hud._status_label.text.contains("Mantener [X] Recoger"), "status strip prompts Mantener [X] Recoger on placed chest")

		# Llenar mochila de c_lead para impedir 2x3 aun con base_stash vacío
		var lead_inv: CharacterInventoryLogic = comm.get_inventory(c_lead)
		var tmpls: Dictionary = comm.get_item_templates()
		var filler_ids: Array[StringName] = []
		for ry: int in lead_inv.backpack.unlocked_rows:
			for rx: int in lead_inv.backpack.columns:
				if lead_inv.backpack.can_place_at(Vector2i(rx, ry), Vector2i.ONE):
					var fi := ItemInstanceLogic.new(comm.id_gen.next_id(&"blk"), &"med_bandage", 1)
					if lead_inv.backpack.add_item(fi, tmpls, Vector2i(rx, ry)):
						filler_ids.append(fi.instance_id)
		var no_space_pick: Dictionary = build_ctrl.try_repair_or_demolish(false, true)
		assert_false(bool(no_space_pick.get("ok", true)) or bool(no_space_pick.get("holding", false)), "blocks [X] pickup when backpack lacks 2x3 space even if stash is empty")
		for fid: StringName in filler_ids:
			lead_inv.backpack.remove_item(fid, tmpls)

		# Iniciar hold de recogida -> status strip muestra Recogiendo...
		var pick_hold: Dictionary = build_ctrl.try_repair_or_demolish(false, true)
		assert_true(bool(pick_hold.get("holding", false)), "starts chest pickup hold once backpack has 2x3 space")
		assert_true(build_hud._status_label.text.contains("Recogiendo..."), "status strip shows Recogiendo... during chest pickup hold")
		build_ctrl.step_demolish_hold(0.1, false)

		# 6) SaveService roundtrip con cofre colocado y reconciliación de guardado legado sin estructura de cofre
		assert_true(save_svc.save_game("chest_roundtrip"), "saves game with placed chest")
		assert_true(save_svc.load_game("chest_roundtrip"), "loads game with placed chest")
		assert_true(comm.base_placed, "loaded placed save restores base_placed = true")
		assert_eq(base_svc.grid.count_structures_by_piece(&"base_stash_chest"), 1, "loaded placed save preserves chest structure in BaseService")
		assert_near(zombies.sim.safe_zone_radius, CommunityService.BASE_ZONE_RADIUS, 0.01, "loaded placed save preserves zombie safe_zone_radius")

		# Simular guardado legado: base_placed=true en Vector3.ZERO sin registro base_stash_chest en BaseGridLogic
		var loaded_chest_ids: Array[StringName] = base_svc.grid.find_structure_ids_by_piece(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
		if not loaded_chest_ids.is_empty():
			base_svc.demolish_structure(loaded_chest_ids[0], c_lead, false)
		comm.set_base_zone(true, Vector3.ZERO, false)
		assert_eq(base_svc.grid.count_structures_by_piece(&"base_stash_chest"), 0, "legacy setup starts with base_placed=true and 0 chest records")
		var legacy_res: Dictionary = base_svc.build_structure(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, Vector2i.ZERO, 0, 0, &"", [], true)
		assert_true(bool(legacy_res.get("ok", false)), "legacy reconciliation places missing chest structure freely")
		assert_eq(base_svc.grid.count_structures_by_piece(&"base_stash_chest"), 1, "legacy save holds exactly 1 chest after reconciliation")

	save_svc.repository.delete_slot("chest_roundtrip")
	DirAccess.remove_absolute(TEST_BASE_SAVE_DIR)

	_unmount_root(root)

	assert_eq(EventBus.get_signal_connection_list(&"character_switched").size(), base_switch_conns, "zero leaked character_switched connections")
	assert_eq(EventBus.get_signal_connection_list(&"supply_counts_changed").size(), base_sup_conns, "zero leaked supply_counts_changed connections")
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_conns, "zero leaked loot_pickup_requested connections")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections")


func _test_chest_area_inspection_and_far_portable_nav() -> void:
	var root: Node3D = _mount_root("TestChestInspectFarNavRoot")
	var comm := CommunityService.new()
	var zombies := ZombieService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	var build_ctrl := BaseBuildController.new()

	root.add_child(comm)
	root.add_child(zombies)
	root.add_child(player)
	root.add_child(base_svc)
	root.add_child(build_ctrl)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var cid: StringName = comm.recruit_survivor("Explorador", &"survivor_01", stats, Color.WHITE)
	comm.set_base_zone(false, Vector3.ZERO)
	comm.grant_stash_chest_to_character(cid)
	build_ctrl.active_actor_id_provider = func() -> StringName: return comm.roster.active_char_id
	build_ctrl.item_owned_provider = func(item_id: StringName) -> bool:
		return comm.has_stash_chest_in_inventory(comm.roster.active_char_id) if item_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID else true
	build_ctrl.custom_place_commit_handler = func(piece_id: StringName, world_pos: Vector3, _sid: StringName) -> bool:
		return piece_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID and comm.consume_stash_chest_from_inventory(comm.roster.active_char_id, world_pos)

	build_ctrl.set_enabled(true)
	build_ctrl.select_slot(8)
	player.global_position = Vector3(294.0, 0.05, -200.0)

	# 1) Rechaza impacto lateral (pared/obstáculo) o elevado (sobre caja/camión) al colocar el cofre
	var wall_side_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(300.0, 0.6, -200.0), Vector3.FORWARD, null,
		Vector3(300.0, 1.5, -197.0), Vector3(0.0, -0.3, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	assert_false(bool(wall_side_aim["can_build"]), "chest aim rejects vertical obstacle face")
	assert_false(bool(wall_side_aim["area_valid"]), "chest aim marks area_valid=false on vertical face")

	build_ctrl._last_aim_result = wall_side_aim
	var side_place: Dictionary = build_ctrl.try_place_current()
	assert_false(bool(side_place["ok"]), "try_place_current blocks chest placement when area_valid is false")
	assert_eq(base_svc.grid.count_structures_by_piece(&"base_stash_chest"), 0, "rejected area leaves chest unplaced")

	var elevated_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(300.0, 0.70, -200.0), Vector3.UP, null,
		Vector3(300.0, 2.0, -197.0), Vector3(0.0, -0.4, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	assert_false(bool(elevated_aim["can_build"]), "chest aim rejects elevated top surface of obstacle/crate")
	assert_false(bool(elevated_aim["area_valid"]), "chest aim marks area_valid=false on elevated surface")

	var flat_aim: Dictionary = BaseBuildController.evaluate_aim_hit(
		true, Vector3(300.0, 0.0, -200.0), Vector3.UP, null,
		Vector3(300.0, 2.0, -197.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	assert_true(bool(flat_aim["can_build"]) and bool(flat_aim["area_valid"]), "chest aim accepts clear flat ground at far portable coordinate")
	build_ctrl._last_aim_result = flat_aim
	var far_place: Dictionary = build_ctrl.try_place_current()
	assert_true(bool(far_place["ok"]), "places portable chest cleanly at (300, 0, -200)")

	# 2) BaseService sincroniza nav_graph con ancla dinámica al construir lejos del origen (300, 0, -200)
	var far_cell := Vector2i(150, -100)
	base_svc.build_structure(&"base_wall", far_cell, 0, 0, cid, [], true)
	base_svc.build_structure(&"base_wall", far_cell + Vector2i(-1, 0), 0, 0, cid, [], true)
	base_svc.build_structure(&"base_wall", far_cell + Vector2i(1, 0), 0, 0, cid, [], true)

	assert_true(zombies.sim.nav_graph.has_edges(), "far portable base syncs edges into ZombieSimLogic nav_graph")
	assert_true(
		zombies.sim.nav_graph.base_center.distance_to(Vector3(300.0, 0.0, -200.0)) <= 4.0,
		"nav_graph centers dynamically near far portable base instead of clamping at world origin"
	)
	var z_outside := Vector3(300.0, 0.05, -204.0)
	var p_inside := Vector3(300.0, 0.05, -198.0)
	var nav_q: Dictionary = zombies.sim.nav_graph.query_navigation(z_outside, cid, p_inside)
	assert_true(bool(nav_q["has_path"]), "far portable base nav_graph resolves path around far perimeter walls")
	var wp: Vector3 = nav_q["waypoint"] as Vector3
	assert_true(
		absf(wp.x - 300.0) > 0.5 and wp.z <= -200.5,
		"far portable base nav_graph detours laterally toward open flank around wall at x=300"
	)

	_unmount_root(root)



