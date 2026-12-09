class_name SandboxPanelsBridge
extends RefCounted

## Puente de paneles estratégicos de GameSandbox (`scenes/`).
## Conecta señales y sincroniza el refresco de InventoryOverlayPanel, CommunityPanel
## y ProgressionPanel contra CommunityService, ProgressionService y MenuRouter.

var _inventory_panel: InventoryOverlayPanel
var _community_panel: CommunityPanel
var _progression_panel: ProgressionPanel
var _active_crate: WorldLootCrate3D
var _active_crate_grid: GridInventoryLogic


func bind(
	community: CommunityService,
	progression: ProgressionService,
	menu_router: MenuRouter,
	inventory_panel: InventoryOverlayPanel,
	community_panel: CommunityPanel,
	progression_panel: ProgressionPanel,
	on_refresh: Callable
) -> void:
	_inventory_panel = inventory_panel
	_community_panel = community_panel
	_progression_panel = progression_panel

	_bind_inventory_panel(community, menu_router)
	_bind_community_panel(community, menu_router, on_refresh)
	_bind_progression_panel(progression, on_refresh)


func open_world_crate(crate: WorldLootCrate3D, community: CommunityService) -> bool:
	if _inventory_panel == null or crate == null or not is_instance_valid(crate) or community == null:
		return false
	_active_crate = crate
	var built: Dictionary = community.build_container_grid(crate.search_logic.get_remaining_items())
	_active_crate_grid = built["grid"] as GridInventoryLogic
	if bool(built.get("resolved_generic_ammo", false)):
		_active_crate.apply_container_remaining_items(built["remaining"] as Array[Dictionary])
	_inventory_panel.set_world_crate_mode(_active_crate_grid)
	return true


func close_world_crate() -> void:
	_active_crate = null
	_active_crate_grid = null


func get_active_crate() -> WorldLootCrate3D:
	return _active_crate


func withdraw_crate_item(
	char_id: StringName,
	instance_id: StringName,
	target_cell: Vector2i,
	community: CommunityService
) -> bool:
	if _active_crate_grid == null or community == null:
		return false
	var res: Dictionary = community.withdraw_container_item(_active_crate_grid, char_id, instance_id, target_cell)
	if not bool(res.get("ok", false)):
		return false
	if _active_crate != null and is_instance_valid(_active_crate):
		_active_crate.apply_container_remaining_items(res["remaining"] as Array[Dictionary])
	return true


func take_all_crate_items(char_id: StringName, community: CommunityService) -> int:
	if _active_crate_grid == null or community == null:
		return 0
	var res: Dictionary = community.take_all_container_items(_active_crate_grid, char_id)
	var moved_count: int = int(res.get("moved_count", 0))
	if moved_count > 0 and _active_crate != null and is_instance_valid(_active_crate):
		_active_crate.apply_container_remaining_items(res["remaining"] as Array[Dictionary])
	return moved_count


func refresh(community: CommunityService, progression: ProgressionService, active_lvl: int) -> void:
	if _inventory_panel != null:
		_inventory_panel.refresh(
			community.roster,
			community.inventories,
			community.base_stash,
			community.get_stats_cache(),
			community.is_player_in_base(),
			active_lvl
		)

	if _community_panel == null:
		return

	var switch_checks: Dictionary = {}
	var char_meta: Dictionary = {}
	for cid: StringName in community.roster.get_alive_ids():
		switch_checks[cid] = community.can_switch_to(cid)
		var cid_prog: CharacterProgressionLogic = progression.get_profile(cid)
		if cid_prog != null:
			char_meta[cid] = {
				"level": cid_prog.level,
				"skill_points": cid_prog.available_skill_points,
				"stat_points": cid_prog.available_stat_points,
			}

	_community_panel.set_diorama_context(community.inventories, char_meta)
	_community_panel.refresh(
		community.roster,
		switch_checks,
		community.companion_orders
	)

	var selected_id: StringName = _community_panel.get_selected_char_id()
	var rec: Dictionary = community.roster.members.get(selected_id, {})
	if not rec.is_empty() and _progression_panel != null:
		var prog: CharacterProgressionLogic = progression.get_profile(selected_id)
		var is_active: bool = (selected_id == community.roster.active_char_id)
		_progression_panel.refresh(prog, str(rec["name"]), is_active)


func _bind_inventory_panel(community: CommunityService, menu_router: MenuRouter) -> void:
	if _inventory_panel == null:
		return
	_inventory_panel.backpack_move_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		community.move_backpack_item(cid, iid, cell)
	)
	_inventory_panel.armor_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		community.equip_armor_item(cid, iid)
	)
	_inventory_panel.armor_unequip_requested.connect(func(cid: StringName, skey: int, cell: Vector2i) -> void:
		community.unequip_armor_item(cid, skey, cell)
	)
	_inventory_panel.ranged_equip_requested.connect(func(cid: StringName, iid: StringName, sidx: int) -> void:
		community.equip_ranged_item(cid, iid, sidx)
	)
	_inventory_panel.ranged_unequip_requested.connect(func(cid: StringName, sidx: int, cell: Vector2i) -> void:
		community.unequip_ranged_item(cid, sidx, cell)
	)
	_inventory_panel.ranged_select_requested.connect(func(cid: StringName, sidx: int) -> void:
		community.select_ranged_slot(cid, sidx)
	)
	_inventory_panel.ranged_swap_requested.connect(func(cid: StringName) -> void:
		community.swap_ranged_slots(cid)
	)
	_inventory_panel.melee_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		community.equip_melee_item(cid, iid)
	)
	_inventory_panel.mod_attach_requested.connect(func(cid: StringName, sidx: int, mid: StringName) -> void:
		community.attach_weapon_mod(cid, sidx, mid)
	)
	_inventory_panel.mod_detach_requested.connect(func(cid: StringName, sidx: int, mslot: int, cell: Vector2i) -> void:
		community.detach_weapon_mod(cid, sidx, mslot, cell)
	)
	_inventory_panel.medicine_use_requested.connect(func(cid: StringName, iid: StringName) -> void:
		community.use_medicine_item(cid, iid)
	)
	_inventory_panel.stash_deposit_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		community.deposit_item_to_stash(cid, iid, cell)
	)
	_inventory_panel.stash_withdraw_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		community.withdraw_item_from_stash(cid, iid, cell)
	)
	_inventory_panel.stash_move_requested.connect(func(iid: StringName, cell: Vector2i) -> void:
		community.move_stash_item(iid, cell)
	)
	_inventory_panel.crate_withdraw_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		withdraw_crate_item(cid, iid, cell, community)
	)
	_inventory_panel.crate_take_all_requested.connect(func(cid: StringName) -> void:
		take_all_crate_items(cid, community)
	)
	_inventory_panel.close_requested.connect(func() -> void:
		menu_router.close_window(&"inventory")
	)


func _bind_community_panel(community: CommunityService, menu_router: MenuRouter, on_refresh: Callable) -> void:
	if _community_panel == null:
		return
	_community_panel.tab_changed.connect(func(tab_idx: int) -> void:
		if _progression_panel == null:
			return
		if tab_idx == CommunityPanel.TabIndex.ATTRIBUTES:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.ATTRIBUTES)
		elif tab_idx == CommunityPanel.TabIndex.SKILLS:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)
	)
	_community_panel.inspect_character_requested.connect(func(_id: StringName) -> void:
		if on_refresh.is_valid():
			on_refresh.call()
	)
	_community_panel.switch_character_requested.connect(func(id: StringName) -> void:
		community.switch_to_character(id)
		if on_refresh.is_valid():
			on_refresh.call()
	)
	_community_panel.toggle_companion_requested.connect(func(id: StringName) -> void:
		community.toggle_companion(id)
		if on_refresh.is_valid():
			on_refresh.call()
	)
	_community_panel.companion_order_requested.connect(func(id: StringName, oid: StringName) -> void:
		community.set_companion_order(id, oid)
	)
	_community_panel.close_requested.connect(func() -> void:
		menu_router.close_window(&"community")
	)


func _bind_progression_panel(progression: ProgressionService, on_refresh: Callable) -> void:
	if _progression_panel == null:
		return
	_progression_panel.skill_invest_requested.connect(func(cid: StringName, sid: StringName) -> void:
		progression.invest_skill(cid, sid)
		if on_refresh.is_valid():
			on_refresh.call()
	)
	_progression_panel.stat_invest_requested.connect(func(cid: StringName, stid: StringName) -> void:
		progression.invest_stat(cid, stid)
		if on_refresh.is_valid():
			on_refresh.call()
	)
	if OS.is_debug_build():
		_progression_panel.test_xp_requested.connect(func() -> void:
			progression.grant_xp_to_active(50)
			if on_refresh.is_valid():
				on_refresh.call()
		)
