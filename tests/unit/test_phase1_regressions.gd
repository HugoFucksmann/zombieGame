class_name TestPhase1Regressions
extends TestCaseBase


func run() -> void:
	_test_interact_suppression_and_single_crate_winner()
	_test_portable_chest_base_center_sync_and_chunk_prune()
	_test_permadeath_transfer_no_respawn_and_scaffold_cleanup()
	_test_companion_zero_ammo_consumption_and_switch_continuity()
	_test_combat_projectile_service_and_menus_smoke()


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


func _test_interact_suppression_and_single_crate_winner() -> void:
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()
	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_resolved").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase1InteractRoot")
	var player := CharacterBody3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.set_meta(EntityTags.META_ENTITY_ID, &"c1")
	root.add_child(player)

	var chest := BaseStashChest3D.new()
	root.add_child(chest)
	chest.set_chest_active(true, Vector3(0.0, 0.0, 0.0), &"chest_1", 0.0)
	player.global_position = Vector3(1.5, 0.0, 0.0)
	chest._process(0.016)
	assert_true(chest.is_player_in_range(), "stash chest detects player in range")
	assert_true(chest._prompt_label.visible, "stash chest shows [E] prompt when unsuppressed")
	chest.set_prompt_suppressed(true)
	assert_false(chest._prompt_label.visible, "stash chest hides [E] prompt when suppressed (e.g. build mode)")
	assert_true(chest.is_player_in_range(), "stash chest suppression keeps proximity range state accurate")
	chest.set_prompt_suppressed(false)
	assert_true(chest._prompt_label.visible, "stash chest restores [E] prompt when suppression clears")

	var base_svc := BaseService.new()
	root.add_child(base_svc)
	base_svc.bind_player_node(player)
	var door_res: Dictionary = base_svc.build_structure(&"base_door", Vector2i(0, 0), 0, 0, &"c1", [], true)
	var door_id: StringName = (door_res["record"] as Dictionary)["id"] as StringName
	var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
	player.global_position = door_node.global_position + Vector3(0.0, 0.0, 1.2)
	base_svc._update_interaction()
	assert_true(base_svc.has_active_interact_target(), "base_svc highlights nearby door target")
	base_svc.interact_suppressed = true
	assert_false(base_svc.has_active_interact_target(), "base_svc reports no active interact target while suppressed")
	assert_false(door_node._prompt_label.visible, "base_svc immediately hides door [E] prompt when suppressed")
	base_svc.interact_suppressed = false

	var terrain := WorldChunkTerrainService.new()
	root.add_child(terrain)
	var chunk_key := "0,0"
	var c_near := WorldLootCrate3D.new()
	var c_far := WorldLootCrate3D.new()
	c_near.configure(Vector2i(0, 0), &"crate_near", [], false)
	c_far.configure(Vector2i(0, 0), &"crate_far", [], false)
	root.add_child(c_near)
	root.add_child(c_far)
	c_near.global_position = Vector3(10.4, 0.0, 10.0)
	c_far.global_position = Vector3(11.8, 0.0, 10.0)
	var crate_arr: Array[WorldLootCrate3D] = [c_near, c_far]
	terrain._chunk_crates[chunk_key] = crate_arr
	terrain._chunk_origins[chunk_key] = Vector3.ZERO
	terrain._chunk_sizes[chunk_key] = 64.0
	player.global_position = Vector3(10.0, 0.0, 10.0)
	terrain._process(WorldChunkTerrainService.CRATE_WAKE_INTERVAL_SEC + 0.05)

	assert_true(c_near.interact_allowed, "elects closest unsearched crate as sole [E] winner")
	assert_false(c_far.interact_allowed, "suppresses competing nearby crate so only one crate reacts to [E]")
	terrain.set_interact_suppressed(true)
	assert_false(c_near.interact_allowed or c_far.interact_allowed, "disables all nearby crate interactions when world terrain is suppressed")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested after interact suppression test")
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_resolved").size(), base_loot_conns, "zero leaked loot_pickup_resolved after interact suppression test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after interact suppression test")


func _test_portable_chest_base_center_sync_and_chunk_prune() -> void:
	var base_zone_conns: int = EventBus.get_signal_connection_list(&"base_zone_changed").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase1BaseCenterRoot")
	var comm := CommunityService.new()
	var base_svc := BaseService.new()
	var build_ctrl := BaseBuildController.new()
	var terrain := WorldChunkTerrainService.new()
	var player := PlayerCombatController.new()
	root.add_child(comm)
	root.add_child(base_svc)
	root.add_child(build_ctrl)
	root.add_child(terrain)
	root.add_child(player)

	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	build_ctrl.bind_services(base_svc, player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var cid: StringName = comm.recruit_survivor("Campero", &"survivor_01", stats, Color.WHITE)
	comm.set_base_zone(false, Vector3.ZERO)
	comm.grant_stash_chest_to_character(cid)
	base_svc.grid.config.enforce_build_radius = true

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
		return comm.pickup_stash_chest_to_inventory(comm.roster.active_char_id, false)

	# Precargar un chunk en (2, -1) con un obstáculo y una caja sin registrar dentro del futuro radio seguro
	var chunk_coord := Vector2i(2, -1)
	terrain._on_world_chunk_loaded(chunk_coord, Vector3(128.0, 0.0, -64.0), 64.0, &"suburb", 1, 4242, true)
	var chunk_key: String = WorldChunkGridLogic.chunk_key(chunk_coord)
	var chunk_root: Node3D = terrain._chunk_nodes[chunk_key] as Node3D

	var obs_pos := Vector3(156.0, 0.0, -32.0)
	var obs_body := StaticBody3D.new()
	obs_body.position = obs_pos + Vector3(0.0, 1.0, 0.0)
	obs_body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
	obs_body.set_meta(&"footprint_r", 2.0)
	chunk_root.add_child(obs_body)

	var inner_crate := WorldLootCrate3D.new()
	inner_crate.configure(chunk_coord, &"prune_crate", [{"item_id": &"mat_scrap", "count": 2}], false)
	inner_crate.position = Vector3(160.0, 0.0, -32.0)
	chunk_root.add_child(inner_crate)
	(terrain._chunk_crates[chunk_key] as Array).append(inner_crate)

	build_ctrl.set_enabled(true)
	build_ctrl.select_slot(8)
	player.global_position = Vector3(150.0, 0.05, -32.0)
	build_ctrl._last_aim_result = BaseBuildAimLogic.evaluate_aim_hit(
		true, obs_pos, Vector3.UP, null,
		Vector3(156.0, 2.0, -29.0), Vector3(0.0, -0.5, -1.0).normalized(),
		base_svc.grid, &"base_stash_chest", [], 0, [], 12.0, 0, 0, false, true
	)
	assert_true(bool(build_ctrl._last_aim_result.get("can_build", false)), "portable chest skips build_radius check when grid is empty")

	var place_res: Dictionary = build_ctrl.try_place_current()
	assert_true(bool(place_res.get("ok", false)), "places portable chest at far world coordinate (156, 0, -32)")
	var rec: Dictionary = place_res.get("record", {}) as Dictionary
	assert_true(base_svc.grid.base_center.is_equal_approx(obs_pos), "syncs BaseService.grid.base_center to portable chest world position")
	assert_eq(rec.get("cell", Vector2i(99, 99)), Vector2i.ZERO, "portable chest anchors at Vector2i.ZERO relative to rebased base_center")
	assert_false(obs_body.get_parent() == chunk_root, "base_zone_changed prunes overlapping procedural obstacles from already-loaded chunks")
	assert_false((terrain._chunk_crates[chunk_key] as Array).has(inner_crate), "base_zone_changed prunes overlapping unsearched loot crates from already-loaded chunks")

	var chest_sid: StringName = rec["id"] as StringName
	build_ctrl._last_aim_result = {
		"has_target": true, "can_build": false, "reason": "", "cell": Vector2i.ZERO, "level": 0, "rot_steps": 0,
		"world_pos": obs_pos, "target_structure_id": chest_sid, "target_record": base_svc.grid.get_structure(chest_sid),
		"target_debris_id": &"", "target_debris_record": {},
	}
	var pick_res: Dictionary = build_ctrl.try_repair_or_demolish(false, false)
	assert_true(bool(pick_res.get("ok", false)), "picks up portable chest cleanly into backpack")
	assert_true(base_svc.grid.base_center.is_equal_approx(Vector3.ZERO), "resets BaseService.grid.base_center to ZERO when chest leaves an empty grid")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"base_zone_changed").size(), base_zone_conns, "zero leaked base_zone_changed after base_center sync test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after base_center sync test")


func _test_permadeath_transfer_no_respawn_and_scaffold_cleanup() -> void:
	var base_died_conns: int = EventBus.get_signal_connection_list(&"character_died_permanently").size()
	var base_sw_conns: int = EventBus.get_signal_connection_list(&"character_switched").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase1PermadeathRoot")
	var comm := CommunityService.new()
	var base_svc := BaseService.new()
	var player := PlayerCombatController.new()
	root.add_child(comm)
	root.add_child(base_svc)
	root.add_child(player)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Líder", &"survivor_01", stats, Color.WHITE)
	var c2: StringName = comm.recruit_survivor("Explorador", &"survivor_02", stats, Color.CYAN)
	var c3: StringName = comm.recruit_survivor("Vigía", &"survivor_03", stats, Color.GREEN)

	var base_anchor := Vector3(80.0, 0.0, 20.0)
	comm.set_base_zone(true, base_anchor, true)
	assert_true(comm.toggle_companion(c2, true), "adds c2 as expedition companion")
	var comp_c2: Node3D = comm._squad.nodes[c2] as Node3D
	comp_c2.global_position = Vector3(42.0, 0.1, -18.0)

	var hw_res: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(0, -1), 0, 0, c1, [], true)
	var hw_id: StringName = (hw_res["record"] as Dictionary)["id"] as StringName
	assert_true(base_svc.grid.add_scaffold_occupant(hw_id, c1), "registers c1 on high-wall scaffold")

	# A) Al morir c1, el control pasa a c2 en su ubicación real de mundo (sin respawn) y limpia su ocupación en andamios
	player.global_position = Vector3(5.0, 0.1, 5.0)
	player.velocity = Vector3(4.0, 0.0, -3.0)
	comm.kill_member_permanently(c1)

	assert_eq(comm.roster.active_char_id, c2, "permadeath transfers control to next alive expedition member c2")
	assert_true(
		player.global_position.is_equal_approx(Vector3(42.0, 0.1, -18.0)),
		"control transfers at c2's exact live location without teleporting to base"
	)
	assert_true(player.velocity.is_equal_approx(Vector3.ZERO), "permadeath transfer resets active player velocity")
	assert_false(
		base_svc.grid.get_scaffold_occupants(hw_id).has(c1),
		"character_died_permanently immediately purges dead character from scaffold_occupants"
	)

	# B) Al morir c2, c3 está en campamento (sin nodo compañero) -> aparece fuera del colisionador del cofre base
	player.velocity = Vector3(3.0, 0.0, 2.0)
	comm.kill_member_permanently(c2)
	assert_eq(comm.roster.active_char_id, c3, "permadeath transfers control to camp survivor c3")
	assert_true(
		player.global_position.distance_to(base_anchor) > 1.0,
		"camp successor spawns safely outside BaseStashChest3D collider (distance > 1.0m)"
	)
	assert_true(player.velocity.is_equal_approx(Vector3.ZERO), "camp successor transfer resets velocity")

	# C) Al morir el último miembro (c3), no hay respawn y termina la partida con alive_count == 0
	player.velocity = Vector3(2.0, 0.0, 2.0)
	comm.kill_member_permanently(c3)
	assert_eq(comm.roster.get_alive_count(), 0, "killing last survivor leaves 0 alive members")
	assert_eq(comm.roster.active_char_id, &"", "zero alive members clears active_char_id for Game Over")
	assert_true(player.velocity.is_equal_approx(Vector3.ZERO), "Game Over death resets player velocity")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"character_died_permanently").size(), base_died_conns, "zero leaked character_died_permanently after permadeath test")
	assert_eq(EventBus.get_signal_connection_list(&"character_switched").size(), base_sw_conns, "zero leaked character_switched after permadeath test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after permadeath test")


func _test_companion_zero_ammo_consumption_and_switch_continuity() -> void:
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestPhase1CompanionAmmoRoot")
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	root.add_child(comm)
	root.add_child(player)
	comm.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Jugador", &"survivor_01", stats, Color.WHITE)
	var c2: StringName = comm.recruit_survivor("Compañero", &"survivor_02", stats, Color.BLUE)
	var inv1: CharacterInventoryLogic = comm.get_inventory(c1)
	var inv2: CharacterInventoryLogic = comm.get_inventory(c2)
	var tmpls: Dictionary = comm.get_item_templates()

	# Limpiar munición previa y cargar cantidades exactas conocidas
	for inv: CharacterInventoryLogic in [inv1, inv2]:
		for inst_id: StringName in inv.backpack.items.keys().duplicate():
			var inst: ItemInstanceLogic = inv.backpack.items[inst_id] as ItemInstanceLogic
			if inst != null and inst.item_id == &"ammo_pistol":
				inv.backpack.remove_item(inst_id, tmpls)
	inv1.backpack.add_item(ItemInstanceLogic.new(comm.id_gen.next_id(&"ap1"), &"ammo_pistol", 30), tmpls)
	inv2.backpack.add_item(ItemInstanceLogic.new(comm.id_gen.next_id(&"ap2"), &"ammo_pistol", 24), tmpls)
	comm.publish_inventory(c1, inv1)
	comm.publish_inventory(c2, inv2)

	var pistol_res: int = inv2.get_reserve_ammo(&"pistol")
	assert_eq(pistol_res, 24, "companion starts with exact 24 pistol reserve rounds")

	# Simular disparo y recarga completa de CompanionCombatExecutor sin tocar la mochila del acompañante
	var exec := CompanionCombatExecutor.new()
	exec.load_catalogs()
	var loadout2: Dictionary = CommunitySupplyLogic.build_loadout_snapshot(inv2, comm.roster.members[c2])
	exec.apply_loadout(loadout2, {})
	exec.mag_ammo = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var target := Node3D.new()
	root.add_child(target)
	target.global_position = Vector3(0.0, 0.0, -8.0)
	assert_true(
		exec.perform_shot(c2, Vector3.ZERO, Vector3(0.0, 1.3, 0.0), target, null, RID(), rng, true),
		"companion combat executor fires round from magazine"
	)
	assert_eq(exec.mag_ammo, 0, "firing depletes companion magazine to 0")
	assert_true(exec.try_start_reload(), "companion starts infinite-reserve reload")
	exec.tick_timers(c2, 5.0)
	assert_eq(exec.mag_ammo, exec.ranged_runtime.effective_magazine_size, "companion reloads full magazine")
	assert_eq(inv2.get_reserve_ammo(&"pistol"), 24, "companion shooting and reloading consumes ZERO inventory reserve ammo")
	assert_eq(inv1.get_reserve_ammo(&"pistol"), 30, "active player reserve ammo remains untouched")

	# Relevo hacia acompañante y de vuelta preserva reservas reales de ambos
	comm.set_base_zone(true, Vector3.ZERO, false)
	assert_true(comm.toggle_companion(c2, true), "equips c2 as companion for switch continuity check")
	assert_true(comm.switch_to_character(c2), "switches control to c2")
	assert_eq(player._arsenal.get_reserve(&"pistol"), 24, "newly controlled c2 inherits real 24 reserve rounds")
	assert_true(comm.switch_to_character(c1), "switches control back to c1")
	assert_eq(player._arsenal.get_reserve(&"pistol"), 30, "returning to c1 keeps exact 30 reserve rounds")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after companion ammo test")


func _test_combat_projectile_service_and_menus_smoke() -> void:
	var base_proj_conns: int = EventBus.get_signal_connection_list(&"projectile_spawn_requested").size()
	var base_mid_conns: int = EventBus.get_signal_connection_list(&"projectile_mid_hit").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase1SmokeRoot")
	var proj_svc := CombatProjectileService.new()
	root.add_child(proj_svc)

	EventBus.character_effective_stats_updated.emit(&"p_smoke", {"close_range_damage_mult": 0.15})
	assert_true(proj_svc._shooter_stats.has(&"p_smoke"), "CombatProjectileService caches shooter stats snapshot")
	var empty_rids: Array[RID] = []
	EventBus.projectile_spawn_requested.emit(
		&"p_smoke", Vector3(0.0, 1.5, 0.0), Vector3.FORWARD, &"crossbow", 70.0, 80.0, empty_rids
	)

	var spawned_bolt: CrossbowBoltProjectile = null
	for ch: Node in root.get_children():
		if ch is CrossbowBoltProjectile:
			spawned_bolt = ch as CrossbowBoltProjectile
			break
	assert_true(spawned_bolt != null, "CombatProjectileService spawns CrossbowBoltProjectile for crossbow")
	if spawned_bolt != null:
		assert_eq(spawned_bolt.weapon_id, &"crossbow", "spawned projectile preserves weapon_id")

	EventBus.world_state_reset.emit()
	assert_true(proj_svc._shooter_stats.is_empty(), "CombatProjectileService clears cached stats on world_state_reset")

	var pause_panel := PauseMenuPanel.new()
	var options_panel := OptionsMenuPanel.new()
	var slots_modal := SaveSlotsModal.new()
	root.add_child(pause_panel)
	root.add_child(options_panel)
	root.add_child(slots_modal)

	pause_panel.set_load_available(true, "Guardado listo", "Día 2 · Base", true)
	assert_true(pause_panel._save_chip.visible, "PauseMenuPanel shows save chip when summary is provided")
	pause_panel.show_load_error("Error simulado")
	assert_true(pause_panel._status_label.visible, "PauseMenuPanel displays load error label")

	options_panel.open_options()
	assert_true(options_panel.visible, "OptionsMenuPanel opens cleanly")
	assert_false(options_panel.has_unsaved_changes(), "OptionsMenuPanel starts with no unsaved draft changes")
	options_panel.discard_and_close()
	assert_false(options_panel.visible, "OptionsMenuPanel closes cleanly on discard_and_close")

	var slot_rows: Array[Dictionary] = [
		{"slot_name": "slot_1", "display_name": "RANURA 1", "exists": true, "ok": true, "summary": {"active_name": "Ana", "level": 2, "alive_count": 3, "day": 1}, "playtime_sec": 95.0}
	]
	slots_modal.open_slots(SaveSlotsModal.Mode.LOAD, slot_rows)
	assert_true(slots_modal.visible and slots_modal._focus_targets.size() == 1, "SaveSlotsModal populates slot row and opens")
	slots_modal.close_silent()
	assert_false(slots_modal.visible, "SaveSlotsModal closes cleanly")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"projectile_spawn_requested").size(), base_proj_conns, "zero leaked projectile_spawn_requested")
	assert_eq(EventBus.get_signal_connection_list(&"projectile_mid_hit").size(), base_mid_conns, "zero leaked projectile_mid_hit")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset")
