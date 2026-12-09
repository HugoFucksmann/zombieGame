class_name CommunityService
extends Node

## Servicio coordinador de comunidad en escena:
## - Orquesta roster (CommunityRosterLogic), inventarios (CharacterInventoryLogic),
##   baúl compartido (BaseStashLogic), escuadrón 3D (CompanionSquadController),
##   suministros/medicina (CommunitySupplyLogic) y persistencia (CommunitySaveLogic).
## - Mantiene la frontera pública por métodos y señales de EventBus.

signal roster_changed()
signal base_zone_changed(placed: bool, base_pos: Vector3)
signal base_stash_chest_emergency_deploy_requested(world_pos: Vector3)

const MAX_SWITCH_DISTANCE: float = 25.0
const BASE_ZONE_RADIUS: float = 22.0
const BASE_REST_HEAL_INTERVAL: float = 5.0
const BASE_REST_HEAL_AMOUNT: float = 2.0

var roster: CommunityRosterLogic = CommunityRosterLogic.new()
var base_stash: BaseStashLogic = BaseStashLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var base_placed: bool = false
var base_position: Vector3 = Vector3.ZERO

var inventories: Dictionary = {} # char_id -> CharacterInventoryLogic
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _item_templates: Dictionary = {} # item_id -> Resource
var _stats_cache: Dictionary = {} # char_id -> Dictionary

var _squad: CompanionSquadController = CompanionSquadController.new()
var companion_orders: Dictionary:
	get:
		return _squad.orders

var _companion_ai_config: CompanionAiConfigData
var _player_node: Node3D
var _base_rest_timer: float = 0.0
var _bound_events: Array[Array] = []
var _chest: CommunityStashChestHandler
var _supply: CommunitySupplyBridge


func _init() -> void:
	_chest = CommunityStashChestHandler.new(self)
	_supply = CommunitySupplyBridge.new(self)


func _ready() -> void:
	_load_data_catalogs()

	_squad.name = "ExpeditionCompanions"
	add_child(_squad)

	_bound_events = SignalBinder.bind([
		[EventBus.companion_order_changed, _on_companion_order_changed],
		[EventBus.entity_died, _on_entity_died],
		[EventBus.character_effective_stats_updated, _on_character_stats_updated],
		[EventBus.character_vitals_updated, _on_character_vitals_updated],
		[EventBus.character_ammo_sync, _on_character_ammo_sync],
		[EventBus.character_weapons_sync, _on_character_weapons_sync],
		[EventBus.medkit_use_requested, _supply.on_medkit_use_requested],
		[EventBus.loot_pickup_requested, _supply.on_loot_pickup_requested],
		[EventBus.supply_consume_requested, _supply.on_supply_consume_requested],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _process(delta: float) -> void:
	if roster.get_alive_count() <= 0:
		return
	_base_rest_timer += delta
	if _base_rest_timer < BASE_REST_HEAL_INTERVAL:
		return
	_base_rest_timer = 0.0
	var healed_ids: Array[StringName] = roster.heal_base_members_list(BASE_REST_HEAL_AMOUNT)
	if not healed_ids.is_empty():
		for cid: StringName in healed_ids:
			var rec: Dictionary = roster.members.get(cid, {})
			if not rec.is_empty():
				EventBus.character_vitals_updated.emit(cid, float(rec["hp"]), float(rec["max_hp"]))
		roster_changed.emit()


func _load_data_catalogs() -> void:
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	_melee_catalog = GameDataCatalog.load_melee_weapon_map()
	_item_templates = GameDataCatalog.load_all_item_templates()
	var loaded_cfg: Resource = load("res://data/companion_ai_config.tres")
	_companion_ai_config = loaded_cfg as CompanionAiConfigData if loaded_cfg is CompanionAiConfigData else CompanionAiConfigData.new()


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node
	_sync_companions_3d()


func recruit_survivor(
	display_name: String,
	skin_id: StringName,
	rolled_stats: Dictionary,
	tint_color: Color,
	starting_melee_id: StringName = &""
) -> StringName:
	var char_id: StringName = id_gen.next_id(&"char")
	var safe_skin: StringName = GameDataCatalog.resolve_skin_id(skin_id)
	if not roster.recruit_member(char_id, display_name, safe_skin, rolled_stats, tint_color):
		return &""

	var inv := CharacterInventoryLogic.new(char_id, _item_templates, id_gen, true, starting_melee_id)
	inventories[char_id] = inv

	var rec: Dictionary = roster.members.get(char_id, {})
	EventBus.character_recruited.emit(char_id, roster.community_id, safe_skin)
	EventBus.character_loadout_updated.emit(char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
	EventBus.character_vitals_updated.emit(char_id, float(rec.get("hp", 100.0)), float(rec.get("max_hp", 100.0)))
	if roster.active_char_id == char_id:
		EventBus.character_switched.emit(char_id, &"")
		EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return char_id


func get_inventory(char_id: StringName) -> CharacterInventoryLogic:
	return inventories.get(char_id, null) as CharacterInventoryLogic


func get_stats_cache() -> Dictionary:
	return _stats_cache


func get_item_templates() -> Dictionary:
	return _item_templates


func get_available_supply(item_id: StringName, char_id: StringName = &"", include_base_stash: bool = true) -> int:
	var target_cid: StringName = char_id if char_id != &"" else roster.active_char_id
	var inv: CharacterInventoryLogic = get_inventory(target_cid)
	var total: int = inv.backpack.get_total_count(item_id) if inv != null else 0
	if include_base_stash and is_player_in_base() and base_stash != null:
		total += base_stash.grid.get_total_count(item_id)
	return total


func is_player_in_base() -> bool:
	if not base_placed:
		return false
	if _player_node == null:
		return true
	return SimLod.flat_distance_sq(_player_node.global_position, base_position) <= BASE_ZONE_RADIUS * BASE_ZONE_RADIUS


func set_base_zone(placed: bool, pos: Vector3 = Vector3.ZERO, emit_change: bool = true) -> void:
	var target_pos: Vector3 = pos if placed else Vector3.ZERO
	var changed: bool = (base_placed != placed) or (placed and base_position.distance_squared_to(target_pos) > 0.0001)
	base_placed = placed
	base_position = target_pos
	if emit_change and changed:
		_emit_base_zone_signals()
		roster_changed.emit()


func _emit_base_zone_signals() -> void:
	base_zone_changed.emit(base_placed, base_position)
	EventBus.base_zone_changed.emit(
		base_placed,
		base_position,
		BASE_ZONE_RADIUS if base_placed else 0.0
	)


func has_stash_chest_in_inventory(char_id: StringName = &"") -> bool:
	return _chest.has_in_inventory(char_id)


func grant_stash_chest_to_character(char_id: StringName = &"") -> bool:
	return _chest.grant_to_character(char_id)


func can_pickup_stash_chest(char_id: StringName = &"") -> Dictionary:
	return _chest.can_pickup(char_id)


func pickup_stash_chest_to_inventory(char_id: StringName = &"", notify: bool = true) -> Dictionary:
	return _chest.pickup_to_inventory(char_id, notify)


func consume_stash_chest_from_inventory(char_id: StringName = &"", world_pos: Vector3 = Vector3.ZERO) -> bool:
	return _chest.consume_from_inventory(char_id, world_pos)


func use_medicine_item(char_id: StringName, med_instance_id: StringName) -> bool:
	return _supply.use_medicine_item(char_id, med_instance_id)


func notify_supply_changed(char_id: StringName, item_id: StringName) -> void:
	if _supply != null:
		_supply.emit_supply_counts(char_id, item_id)


func can_switch_to(target_char_id: StringName) -> Dictionary:
	return _squad.can_switch_to(roster, target_char_id, _player_node, is_player_in_base(), MAX_SWITCH_DISTANCE)


func toggle_companion(char_id: StringName, bypass_base_check: bool = false) -> bool:
	if not bypass_base_check and not roster.companion_ids.has(char_id) and not is_player_in_base():
		EventBus.system_notification.emit("Debés estar en la base para sumar acompañantes")
		return false
	if not roster.toggle_companion(char_id):
		return false
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func switch_to_character(target_char_id: StringName) -> bool:
	var check: Dictionary = can_switch_to(target_char_id)
	if not bool(check["allowed"]):
		if str(check["reason"]) != "":
			EventBus.system_notification.emit("Cambio bloqueado: %s" % str(check["reason"]))
		return false

	var old_pos: Vector3 = _player_node.global_position if _player_node != null else Vector3.ZERO
	var had_companion_node: bool = _squad.has_companion_node(target_char_id)
	var target_companion_pos: Vector3 = _squad.get_node_position(target_char_id, old_pos)
	var live_companion_mag: int = _squad.get_live_mag_ammo(target_char_id)

	var res: Dictionary = roster.switch_active(target_char_id)
	if not res["changed"]:
		return false

	var prev_id: StringName = res["previous"]
	var new_id: StringName = res["current"]

	if live_companion_mag >= 0:
		var new_inv: CharacterInventoryLogic = get_inventory(new_id)
		if new_inv != null:
			var cur_r_id: StringName = new_inv.get_equipped_ranged_id()
			if cur_r_id != &"":
				new_inv.sync_ammo(cur_r_id, live_companion_mag, new_inv.get_reserve(cur_r_id))

	if _player_node != null and had_companion_node:
		_player_node.global_position = target_companion_pos
		EntityTags.reset_actor_velocity(_player_node)

	_emit_active_character_sync(new_id, prev_id)
	_sync_companions_3d(prev_id, old_pos)
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func quick_switch_companion() -> void:
	if roster.companion_ids.is_empty():
		EventBus.system_notification.emit("No tenés acompañantes en expedición")
		return
	var best_id: StringName = _squad.pick_quick_switch_target(roster, _player_node, MAX_SWITCH_DISTANCE)
	if best_id != &"":
		switch_to_character(best_id)
	else:
		EventBus.system_notification.emit("Ningún acompañante cerca (máx. %.0fm)" % MAX_SWITCH_DISTANCE)


func get_companion_order(char_id: StringName) -> StringName:
	return _squad.get_order(char_id)


func set_companion_order(char_id: StringName, order_id: StringName, notify: bool = true) -> bool:
	if not _squad.set_order(roster, char_id, order_id, _player_node, notify):
		return false
	roster_changed.emit()
	return true


func cycle_squad_order() -> StringName:
	var next_order: StringName = _squad.cycle_order(roster, _player_node)
	if next_order != &"":
		roster_changed.emit()
	return next_order


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	_squad.on_order_changed(roster, char_id, order_id)


func _emit_active_character_sync(char_id: StringName, prev_id: StringName) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	var rec: Dictionary = roster.members.get(char_id, {})
	if inv != null:
		EventBus.character_loadout_updated.emit(char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
	if not rec.is_empty():
		EventBus.character_vitals_updated.emit(char_id, float(rec["hp"]), float(rec["max_hp"]))
	EventBus.character_switched.emit(char_id, prev_id)


func publish_inventory(char_id: StringName, inv: CharacterInventoryLogic) -> void:
	var rec: Dictionary = roster.members.get(char_id, {})
	EventBus.character_loadout_updated.emit(char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
	roster_changed.emit()


func _run_inventory_action(char_id: StringName, action: Callable, fail_message: String = "") -> bool:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null or not bool(action.call(inv)):
		if fail_message != "":
			EventBus.system_notification.emit(fail_message)
		return false
	publish_inventory(char_id, inv)
	return true


func move_backpack_item(char_id: StringName, instance_id: StringName, target_pos: Vector2i) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.backpack.merge_or_move_item(instance_id, target_pos, inv.templates))


func equip_armor_item(char_id: StringName, instance_id: StringName) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.equip_armor_from_backpack(instance_id),
		"No se pudo equipar la pieza en esa ranura")


func unequip_armor_item(char_id: StringName, slot_key: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.unequip_armor(slot_key, preferred_pos),
		"Sin espacio o filas inferiores ocupadas para quitar este equipo")


func equip_ranged_item(char_id: StringName, instance_id: StringName, slot_idx: int) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.equip_ranged_from_backpack(instance_id, slot_idx),
		"No se pudo equipar el arma en esa ranura o falta espacio")


func unequip_ranged_item(char_id: StringName, slot_idx: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.unequip_ranged_slot(slot_idx, preferred_pos),
		"No hay espacio suficiente en la mochila")


func select_ranged_slot(char_id: StringName, slot_idx: int) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.select_ranged_slot(slot_idx))


func swap_ranged_slots(char_id: StringName) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.swap_ranged_slots(),
		"No se pudieron intercambiar las ranuras de arma")


func equip_melee_item(char_id: StringName, instance_id: StringName) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.equip_melee_from_backpack(instance_id))


func attach_weapon_mod(char_id: StringName, slot_idx: int, mod_instance_id: StringName) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.attach_mod_to_ranged_slot(slot_idx, mod_instance_id),
		"Mod incompatible con este arma o ranura")


func detach_weapon_mod(char_id: StringName, slot_idx: int, mod_slot_type: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return inv.detach_mod_from_ranged_slot(slot_idx, mod_slot_type, preferred_pos),
		"No hay espacio libre en la mochila para guardar el mod")


func deposit_item_to_stash(char_id: StringName, instance_id: StringName, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	if not is_player_in_base():
		EventBus.system_notification.emit("Volvé al campamento base para usar el baúl")
		return false
	var pre_inv: CharacterInventoryLogic = get_inventory(char_id)
	if pre_inv != null:
		var pre_inst: ItemInstanceLogic = pre_inv.backpack.items.get(instance_id, null) as ItemInstanceLogic
		if pre_inst != null and not GameDataCatalog.can_store_item_in_stash(pre_inst.get_template(_item_templates)):
			EventBus.system_notification.emit("Este ítem no se puede guardar dentro del baúl")
			return false
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return base_stash.deposit_from_character(inv, instance_id, preferred_pos),
		"El baúl no tiene espacio libre en esa posición")


func withdraw_item_from_stash(char_id: StringName, instance_id: StringName, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	if not is_player_in_base():
		EventBus.system_notification.emit("Volvé al campamento base para retirar del baúl")
		return false
	return _run_inventory_action(char_id, func(inv: CharacterInventoryLogic) -> bool:
		return base_stash.withdraw_to_character(inv, instance_id, preferred_pos),
		"La mochila no tiene espacio libre para ese ítem")


func move_stash_item(instance_id: StringName, target_pos: Vector2i) -> bool:
	if not is_player_in_base():
		return false
	if not base_stash.grid.merge_or_move_item(instance_id, target_pos, _item_templates):
		return false
	roster_changed.emit()
	return true


func build_container_grid(entries: Array[Dictionary], char_id: StringName = &"") -> Dictionary:
	var target_cid: StringName = char_id if char_id != &"" else roster.active_char_id
	var inv: CharacterInventoryLogic = get_inventory(target_cid)
	var built: Dictionary = ContainerLootLogic.build_grid(entries, inv, _item_templates)
	var grid: GridInventoryLogic = built["grid"] as GridInventoryLogic
	var resolved_generic: bool = bool(built["resolved_generic_ammo"])
	var empty_rem: Array[Dictionary] = []
	var remaining: Array[Dictionary] = ContainerLootLogic.export_remaining_entries(grid) if resolved_generic else empty_rem
	return {
		"grid": grid,
		"resolved_generic_ammo": resolved_generic,
		"remaining": remaining,
	}


func withdraw_container_item(
	crate_grid: GridInventoryLogic,
	char_id: StringName,
	instance_id: StringName,
	target_cell: Vector2i = Vector2i(-1, -1)
) -> Dictionary:
	var empty_rem: Array[Dictionary] = []
	if crate_grid == null:
		return {"ok": false, "item_id": &"", "remaining": empty_rem}
	var target_cid: StringName = char_id if char_id != &"" else roster.active_char_id
	var inv: CharacterInventoryLogic = get_inventory(target_cid)
	if inv == null:
		return {"ok": false, "item_id": &"", "remaining": empty_rem}
	var res: Dictionary = ContainerLootLogic.transfer_item_to_backpack(
		crate_grid, inv, instance_id, target_cell, id_gen
	)
	if not bool(res.get("ok", false)):
		EventBus.system_notification.emit("La mochila no tiene espacio libre para ese ítem")
		return {"ok": false, "item_id": &"", "remaining": empty_rem}
	publish_inventory(target_cid, inv)
	notify_supply_changed(target_cid, res["item_id"] as StringName)
	return {
		"ok": true,
		"item_id": res["item_id"] as StringName,
		"remaining": ContainerLootLogic.export_remaining_entries(crate_grid),
	}


func take_all_container_items(crate_grid: GridInventoryLogic, char_id: StringName) -> Dictionary:
	var empty_rem: Array[Dictionary] = []
	if crate_grid == null:
		return {"moved_count": 0, "remaining": empty_rem}
	var target_cid: StringName = char_id if char_id != &"" else roster.active_char_id
	var inv: CharacterInventoryLogic = get_inventory(target_cid)
	if inv == null:
		return {"moved_count": 0, "remaining": empty_rem}
	var res: Dictionary = ContainerLootLogic.take_all_to_backpack(crate_grid, inv, id_gen)
	var moved_count: int = int(res.get("moved_count", 0))
	if moved_count > 0:
		publish_inventory(target_cid, inv)
		for sup_id: StringName in (res["touched_ids"] as Array):
			notify_supply_changed(target_cid, sup_id)
		if bool(res.get("has_remaining", false)):
			EventBus.system_notification.emit("Mochila llena: el resto quedó en la caja")
	elif bool(res.get("had_items", false)):
		EventBus.system_notification.emit("La mochila no tiene espacio libre")
	return {
		"moved_count": moved_count,
		"remaining": ContainerLootLogic.export_remaining_entries(crate_grid) if moved_count > 0 else empty_rem,
	}


func kill_member_permanently(char_id: StringName) -> void:
	var dead_name: String = str(roster.members.get(char_id, {}).get("name", String(char_id)))
	var res: Dictionary = roster.mark_dead_permanently(char_id)
	if not res["died"]:
		return

	var rescued_chest: ItemInstanceLogic = null
	var dead_inv: CharacterInventoryLogic = get_inventory(char_id)
	if dead_inv != null:
		var chest_inst: ItemInstanceLogic = dead_inv.backpack.find_first_instance_by_id(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
		if chest_inst != null:
			rescued_chest = dead_inv.backpack.remove_item(chest_inst.instance_id, _item_templates)

	inventories.erase(char_id)
	_stats_cache.erase(char_id)
	_squad.erase_member(char_id)
	EventBus.character_died_permanently.emit(char_id, roster.community_id)

	var new_active: StringName = res["new_active"]
	if rescued_chest != null and roster.get_alive_count() > 0:
		var transferred_to: StringName = _chest.transfer_rescued(rescued_chest, new_active)
		if transferred_to != &"":
			var receiver_name: String = str(roster.members.get(transferred_to, {}).get("name", String(transferred_to)))
			EventBus.system_notification.emit("Cofre Base transferido a %s" % receiver_name)
			if transferred_to != new_active:
				var receiver_inv: CharacterInventoryLogic = get_inventory(transferred_to)
				var receiver_rec: Dictionary = roster.members.get(transferred_to, {})
				if receiver_inv != null:
					EventBus.character_loadout_updated.emit(
						transferred_to, CommunitySupplyLogic.build_loadout_snapshot(receiver_inv, receiver_rec)
					)
		else:
			var fallback_pos: Vector3 = _player_node.global_position if _player_node != null else base_position
			base_stash_chest_emergency_deploy_requested.emit(fallback_pos)
			if not base_placed:
				set_base_zone(true, fallback_pos, true)

	if new_active != &"" and new_active != char_id:
		if _player_node != null:
			if _squad.has_companion_node(new_active):
				_player_node.global_position = _squad.get_node_position(new_active, _player_node.global_position)
			elif base_placed:
				_player_node.global_position = _compute_safe_base_transfer_pos()
			EntityTags.reset_actor_velocity(_player_node)
		_emit_active_character_sync(new_active, char_id)
	else:
		EntityTags.reset_actor_velocity(_player_node)

	if roster.get_alive_count() > 0:
		EventBus.system_notification.emit("%s ha muerto permanentemente" % dead_name)
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _compute_safe_base_transfer_pos() -> Vector3:
	var fallback: Vector3 = base_position + Vector3(1.9, 0.1, 0.0)
	if _player_node == null or not _player_node.is_inside_tree():
		return fallback
	var world_3d: World3D = _player_node.get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state if world_3d != null else null
	if space_state == null:
		return fallback

	var exclude_rids: Array[RID] = []
	if _player_node is CollisionObject3D:
		var prid: RID = (_player_node as CollisionObject3D).get_rid()
		if prid.is_valid():
			exclude_rids.append(prid)

	var probe_shape := SphereShape3D.new()
	probe_shape.radius = 0.42
	var offsets: Array[Vector3] = [
		Vector3(1.9, 0.0, 0.0),
		Vector3(-1.9, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.9),
		Vector3(0.0, 0.0, -1.9),
		Vector3(1.35, 0.0, 1.35),
		Vector3(-1.35, 0.0, 1.35),
		Vector3(1.35, 0.0, -1.35),
		Vector3(-1.35, 0.0, -1.35),
	]
	for off: Vector3 in offsets:
		var cand: Vector3 = base_position + off + Vector3(0.0, 0.08, 0.0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = probe_shape
		q.transform = Transform3D(Basis.IDENTITY, cand + Vector3(0.0, 0.85, 0.0))
		q.collision_mask = EntityTags.MASK_ACTOR_MOVE_ENV
		q.collide_with_areas = false
		q.exclude = exclude_rids
		if space_state.intersect_shape(q, 1).is_empty():
			return cand
	return fallback


func _sync_companions_3d(swapped_prev_id: StringName = &"", swapped_prev_pos: Vector3 = Vector3.ZERO) -> void:
	_squad.sync_nodes(
		roster, inventories, _stats_cache, _ranged_catalog, _melee_catalog,
		_companion_ai_config, _player_node, swapped_prev_id, swapped_prev_pos
	)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_stats_cache[char_id] = stats
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	var res: Dictionary = CommunitySupplyLogic.apply_effective_stats(roster, inv, char_id, stats)
	if not bool(res["valid"]):
		return
	if bool(res["emit_vitals"]):
		EventBus.character_vitals_updated.emit(char_id, float(res["hp"]), float(res["max_hp"]))
	if bool(res["rows_changed"]) and inv != null:
		EventBus.character_loadout_updated.emit(
			char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, roster.members[char_id])
		)
	roster_changed.emit()


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	roster.set_member_vitals(char_id, current_hp, max_hp)


func _on_character_ammo_sync(char_id: StringName, weapon_id: StringName, mag_ammo: int, reserve_ammo: int) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv != null:
		inv.sync_ammo(weapon_id, mag_ammo, reserve_ammo)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, ranged_slot_idx: int = -1) -> void:
	if CommunitySupplyLogic.sync_weapons_to_inventory(get_inventory(char_id), ranged_id, melee_id, ranged_slot_idx):
		roster_changed.emit()


func export_state() -> Dictionary:
	var out: Dictionary = CommunitySaveLogic.export_core_state(
		id_gen, base_position, roster, base_stash, inventories, base_placed
	)
	out.merge(_squad.export_states(), true)
	return out


func _reset_runtime_state() -> void:
	_squad.clear()
	inventories.clear()
	_stats_cache.clear()
	_base_rest_timer = 0.0


func _on_world_state_reset() -> void:
	_reset_runtime_state()
	id_gen.reset()
	roster = CommunityRosterLogic.new()
	base_stash = BaseStashLogic.new()
	base_placed = false
	base_position = Vector3.ZERO
	_emit_base_zone_signals()


func import_state(data: Dictionary) -> void:
	_reset_runtime_state()

	var loaded: Dictionary = CommunitySaveLogic.import_core_state(
		data, id_gen, _item_templates
	)
	base_placed = bool(loaded.get("base_placed", false))
	base_position = loaded["base_position"]
	roster = loaded["roster"]
	base_stash = loaded["base_stash"]
	inventories = loaded["inventories"]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var skin_id: StringName = GameDataCatalog.resolve_skin_id(rec.get("skin_id", ""))
		var inv: CharacterInventoryLogic = get_inventory(cid)
		EventBus.character_recruited.emit(cid, roster.community_id, skin_id)
		EventBus.character_vitals_updated.emit(cid, float(rec["hp"]), float(rec["max_hp"]))
		if inv != null:
			EventBus.character_loadout_updated.emit(cid, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))

	if roster.active_char_id != &"":
		EventBus.character_switched.emit(roster.active_char_id, &"")

	_sync_companions_3d()
	_squad.import_states(data)

	_emit_base_zone_signals()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _on_entity_died(entity_id: StringName, _entity_type: StringName, _position: Vector3) -> void:
	if roster.is_alive(entity_id):
		kill_member_permanently(entity_id)
