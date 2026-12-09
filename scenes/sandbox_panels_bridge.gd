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
	_active_crate_grid = GridInventoryLogic.new(6, 6, 6)

	var active_cid: StringName = community.roster.active_char_id
	var inv: CharacterInventoryLogic = community.get_inventory(active_cid)
	var templates: Dictionary = community.get_item_templates()
	var resolved_ammo_id: StringName = &"ammo_pistol"
	if inv != null:
		var ranged_id: StringName = inv.get_equipped_ranged_id()
		if ranged_id != &"":
			var mapped_ammo: StringName = inv.get_ammo_item_id_for_weapon(ranged_id)
			if mapped_ammo != &"":
				resolved_ammo_id = mapped_ammo

	var crate_id_gen := IdGenerator.new()
	var had_generic_ammo: bool = false
	for entry: Dictionary in crate.search_logic.get_remaining_items():
		var raw_id: StringName = entry.get("item_id", &"") as StringName
		var amt: int = int(entry.get("amount", 0))
		if raw_id == &"" or amt <= 0:
			continue
		var concrete_id: StringName = raw_id
		if raw_id == &"ammo":
			concrete_id = resolved_ammo_id
			had_generic_ammo = true
		if not templates.has(concrete_id):
			continue
		var tmpl: Resource = templates[concrete_id] as Resource
		var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
		if max_stack > 1:
			_active_crate_grid.add_stackable(concrete_id, amt, templates, crate_id_gen)
		else:
			for _i: int in amt:
				var mag: int = (tmpl as RangedWeaponData).magazine_size if tmpl is RangedWeaponData else 0
				var inst := ItemInstanceLogic.new(crate_id_gen.next_id(&"crt"), concrete_id, 1, mag)
				_active_crate_grid.add_item(inst, templates)

	if had_generic_ammo:
		_sync_active_crate_remainder()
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
	var target_cid: StringName = char_id if char_id != &"" else community.roster.active_char_id
	var inv: CharacterInventoryLogic = community.get_inventory(target_cid)
	if inv == null:
		return false
	var res: Dictionary = _transfer_crate_item_to_backpack(inv, instance_id, target_cell, community)
	if not bool(res.get("ok", false)):
		EventBus.system_notification.emit("La mochila no tiene espacio libre para ese ítem")
		return false
	_sync_active_crate_remainder()
	community.publish_inventory(target_cid, inv)
	community.notify_supply_changed(target_cid, res["item_id"] as StringName)
	return true


func take_all_crate_items(char_id: StringName, community: CommunityService) -> int:
	if _active_crate_grid == null or community == null:
		return 0
	var target_cid: StringName = char_id if char_id != &"" else community.roster.active_char_id
	var inv: CharacterInventoryLogic = community.get_inventory(target_cid)
	if inv == null:
		return 0
	var had_items_initially: bool = not _active_crate_grid.items.is_empty()
	var moved_count: int = 0
	var touched_supplies: Dictionary = {}
	for inst_id: StringName in _active_crate_grid.items.keys().duplicate():
		var res: Dictionary = _transfer_crate_item_to_backpack(inv, inst_id, InventoryItemVisuals.NO_CELL, community)
		if bool(res.get("ok", false)):
			moved_count += 1
			var iid: StringName = res["item_id"] as StringName
			if iid != &"":
				touched_supplies[iid] = true
	if moved_count > 0:
		_sync_active_crate_remainder()
		community.publish_inventory(target_cid, inv)
		for sup_id: StringName in touched_supplies.keys():
			community.notify_supply_changed(target_cid, sup_id)
		if not _active_crate_grid.items.is_empty():
			EventBus.system_notification.emit("Mochila llena: el resto quedó en la caja")
	elif had_items_initially:
		EventBus.system_notification.emit("La mochila no tiene espacio libre")
	return moved_count


func _transfer_crate_item_to_backpack(
	inv: CharacterInventoryLogic,
	instance_id: StringName,
	target_cell: Vector2i,
	community: CommunityService
) -> Dictionary:
	if _active_crate_grid == null or inv == null or community == null:
		return {"ok": false, "item_id": &""}
	var crate_inst: ItemInstanceLogic = _active_crate_grid.items.get(instance_id, null) as ItemInstanceLogic
	if crate_inst == null:
		return {"ok": false, "item_id": &""}
	var templates: Dictionary = inv.templates
	var max_stack: int = crate_inst.get_max_stack(templates)
	var taken_id: StringName = crate_inst.item_id

	if max_stack > 1:
		var moved: int = 0
		if target_cell.x >= 0 and target_cell.y >= 0:
			var merge_target: ItemInstanceLogic = inv.backpack.get_item_at(target_cell)
			if merge_target != null:
				if merge_target.item_id == crate_inst.item_id and merge_target.stack_count < max_stack:
					moved = mini(max_stack - merge_target.stack_count, crate_inst.stack_count)
					merge_target.stack_count += moved
			else:
				var batch: int = mini(max_stack, crate_inst.stack_count)
				var new_stack := ItemInstanceLogic.new(community.id_gen.next_id(&"itm"), crate_inst.item_id, batch)
				if inv.backpack.add_item(new_stack, templates, target_cell):
					moved = batch
		else:
			moved = inv.backpack.add_stackable(crate_inst.item_id, crate_inst.stack_count, templates, community.id_gen)

		if moved <= 0:
			return {"ok": false, "item_id": &""}
		crate_inst.stack_count -= moved
		if crate_inst.stack_count <= 0:
			_active_crate_grid.remove_item(instance_id, templates)
		return {"ok": true, "item_id": taken_id}

	var copy_inst := ItemInstanceLogic.new(community.id_gen.next_id(&"itm"), crate_inst.item_id, 1, crate_inst.mag_ammo)
	if not inv.backpack.add_item(copy_inst, templates, target_cell):
		return {"ok": false, "item_id": &""}
	_active_crate_grid.remove_item(instance_id, templates)
	return {"ok": true, "item_id": taken_id}


func _sync_active_crate_remainder() -> void:
	if _active_crate == null or not is_instance_valid(_active_crate) or _active_crate_grid == null:
		return
	var totals_order: Array[StringName] = []
	var totals_by_id: Dictionary = {}
	for inst: ItemInstanceLogic in _active_crate_grid.items.values():
		if inst == null or inst.item_id == &"" or inst.stack_count <= 0:
			continue
		if not totals_by_id.has(inst.item_id):
			totals_order.append(inst.item_id)
			totals_by_id[inst.item_id] = 0
		totals_by_id[inst.item_id] = int(totals_by_id[inst.item_id]) + inst.stack_count
	var remaining: Array[Dictionary] = []
	for iid: StringName in totals_order:
		remaining.append({"item_id": iid, "amount": int(totals_by_id[iid])})
	_active_crate.apply_container_remaining_items(remaining)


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
