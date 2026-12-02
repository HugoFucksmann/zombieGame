class_name CommunityService
extends Node

## Servicio de comunidad en escena:
## - Administra la comunidad (6–8 miembros, clases repetibles, muerte permanente).
## - Administra la mochila en grilla y equipamiento (CharacterInventoryLogic) de cada personaje.
## - Administra el baúl compartido en base (BaseStashLogic).
## - Restringe el cambio de control a personajes cercanos al jugador activo (<= 25m o juntos en base).

signal roster_changed()

const MAX_SWITCH_DISTANCE: float = 25.0
const BASE_ZONE_RADIUS: float = 22.0
const BASE_REST_HEAL_INTERVAL: float = 5.0
const BASE_REST_HEAL_AMOUNT: float = 2.0

var roster: CommunityRosterLogic = CommunityRosterLogic.new()
var base_stash: BaseStashLogic = BaseStashLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var base_position: Vector3 = Vector3.ZERO

var inventories: Dictionary = {} # char_id -> CharacterInventoryLogic
var _class_catalog: Dictionary = {} # class_id -> CharacterClassData
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _item_templates: Dictionary = {} # item_id -> Resource
var _stats_cache: Dictionary = {} # char_id -> Dictionary

var _companion_nodes: Dictionary = {} # char_id -> CompanionFollower3D
var companion_orders: Dictionary = {} # char_id -> StringName
var _companion_container: Node3D
var _companion_ai_config: CompanionAiConfigData
var _player_node: Node3D
var _base_rest_timer: float = 0.0


func _ready() -> void:
	_load_data_catalogs()

	_companion_container = Node3D.new()
	_companion_container.name = "ExpeditionCompanions"
	add_child(_companion_container)

	EventBus.character_switch_requested.connect(switch_to_character)
	EventBus.quick_switch_companion_requested.connect(quick_switch_companion)
	EventBus.companion_order_changed.connect(_on_companion_order_changed)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.character_effective_stats_updated.connect(_on_character_stats_updated)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_ammo_sync.connect(_on_character_ammo_sync)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.medkit_use_requested.connect(_on_medkit_use_requested)
	EventBus.loot_pickup_requested.connect(_on_loot_pickup_requested)
	EventBus.world_state_reset.connect(_on_world_state_reset)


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
	_class_catalog = GameDataCatalog.load_class_map()
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	_melee_catalog = GameDataCatalog.load_melee_weapon_map()
	_item_templates = GameDataCatalog.load_all_item_templates()
	var loaded_cfg: Resource = load("res://data/companion_ai_config.tres")
	_companion_ai_config = loaded_cfg as CompanionAiConfigData if loaded_cfg is CompanionAiConfigData else CompanionAiConfigData.new()


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node
	_sync_companions_3d()


func recruit_survivor(display_name: String, class_id: StringName, rolled_stats: Dictionary, tint_color: Color) -> StringName:
	var char_id: StringName = id_gen.next_id(&"char")
	if not roster.recruit_member(char_id, display_name, class_id, rolled_stats, tint_color):
		return &""

	var cls: CharacterClassData = _class_catalog.get(class_id, null) as CharacterClassData
	var inv := CharacterInventoryLogic.new(char_id, cls, _item_templates, id_gen)
	inventories[char_id] = inv

	EventBus.character_recruited.emit(char_id, roster.community_id, class_id)
	EventBus.character_loadout_updated.emit(char_id, _build_loadout_snapshot(char_id, inv))
	var rec: Dictionary = roster.members.get(char_id, {})
	EventBus.character_vitals_updated.emit(char_id, float(rec.get("hp", 100.0)), float(rec.get("max_hp", 100.0)))
	if roster.active_char_id == char_id:
		EventBus.character_switched.emit(char_id, &"")
		EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return char_id


func get_inventory(char_id: StringName) -> CharacterInventoryLogic:
	return inventories.get(char_id, null) as CharacterInventoryLogic


func get_stats_snapshot(char_id: StringName) -> Dictionary:
	return _stats_cache.get(char_id, {}) as Dictionary


func get_stats_cache() -> Dictionary:
	return _stats_cache


func get_item_templates() -> Dictionary:
	return _item_templates


func is_player_in_base() -> bool:
	if _player_node == null:
		return true
	return SimLod.flat_distance_sq(_player_node.global_position, base_position) <= BASE_ZONE_RADIUS * BASE_ZONE_RADIUS


func can_switch_to(target_char_id: StringName) -> Dictionary:
	## Solo permite cambiar a un personaje que esté cerca del jugador activo o ambos en la base.
	if target_char_id == roster.active_char_id or not roster.is_alive(target_char_id):
		return {"allowed": false, "reason": "No disponible"}
	if _player_node == null:
		return {"allowed": true, "reason": ""}

	if _companion_nodes.has(target_char_id):
		var comp: Node3D = _companion_nodes[target_char_id] as Node3D
		var dist: float = _player_node.global_position.distance_to(comp.global_position)
		if dist <= MAX_SWITCH_DISTANCE:
			return {"allowed": true, "reason": ""}
		return {"allowed": false, "reason": "Demasiado lejos (%.0fm)" % dist}

	if is_player_in_base():
		return {"allowed": true, "reason": ""}
	return {"allowed": false, "reason": "Volvé a la base para cambiar"}


func toggle_companion(char_id: StringName) -> bool:
	if not roster.companion_ids.has(char_id) and not is_player_in_base():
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
	var target_companion_pos: Vector3 = old_pos
	var had_companion_node: bool = _companion_nodes.has(target_char_id)
	if had_companion_node:
		target_companion_pos = (_companion_nodes[target_char_id] as Node3D).global_position

	var res: Dictionary = roster.switch_active(target_char_id)
	if not res["changed"]:
		return false

	var prev_id: StringName = res["previous"]
	var new_id: StringName = res["current"]

	if _player_node != null and had_companion_node:
		_player_node.global_position = target_companion_pos

	var new_inv: CharacterInventoryLogic = get_inventory(new_id)
	if new_inv != null:
		EventBus.character_loadout_updated.emit(new_id, _build_loadout_snapshot(new_id, new_inv))

	var new_rec: Dictionary = roster.members.get(new_id, {})
	if not new_rec.is_empty():
		EventBus.character_vitals_updated.emit(new_id, float(new_rec["hp"]), float(new_rec["max_hp"]))

	EventBus.character_switched.emit(new_id, prev_id)
	_sync_companions_3d(prev_id, old_pos)
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func quick_switch_companion() -> void:
	if roster.companion_ids.is_empty():
		EventBus.system_notification.emit("No tenés acompañantes en expedición")
		return
	var best_id: StringName = &""
	var best_dist: float = INF
	for cid: StringName in roster.companion_ids:
		if _companion_nodes.has(cid) and _player_node != null:
			var d: float = _player_node.global_position.distance_to((_companion_nodes[cid] as Node3D).global_position)
			if d <= MAX_SWITCH_DISTANCE and d < best_dist:
				best_dist = d
				best_id = cid
		elif _player_node == null:
			best_id = cid
			break
	if best_id != &"":
		switch_to_character(best_id)
	else:
		EventBus.system_notification.emit("Ningún acompañante cerca (máx. %.0fm)" % MAX_SWITCH_DISTANCE)


func get_companion_order(char_id: StringName) -> StringName:
	return StringName(companion_orders.get(char_id, EntityTags.ORDER_FOLLOW))


func set_companion_order(char_id: StringName, order_id: StringName, notify: bool = true) -> bool:
	if not EntityTags.is_valid_companion_order(order_id):
		return false
	var targets: Array[StringName] = []
	if char_id == &"":
		targets = roster.companion_ids.duplicate()
	elif roster.companion_ids.has(char_id):
		targets.append(char_id)
	else:
		return false
	if targets.is_empty():
		return false

	for cid: StringName in targets:
		var hold_pos: Vector3 = Vector3.ZERO
		if order_id == EntityTags.ORDER_HOLD:
			if _companion_nodes.has(cid):
				hold_pos = (_companion_nodes[cid] as Node3D).global_position
			elif _player_node != null:
				hold_pos = _player_node.global_position
		companion_orders[cid] = order_id
		EventBus.companion_order_requested.emit(cid, order_id, hold_pos)

	if notify:
		var label: String = _order_display_name(order_id)
		if char_id == &"":
			EventBus.system_notification.emit("Escuadrón: %s" % label)
		else:
			var cname: String = str(roster.members.get(targets[0], {}).get("name", String(targets[0])))
			EventBus.system_notification.emit("%s: %s" % [cname, label])
	roster_changed.emit()
	return true


func cycle_squad_order() -> StringName:
	if roster.companion_ids.is_empty():
		EventBus.system_notification.emit("No tenés acompañantes en expedición")
		return &""
	var cur_order: StringName = get_companion_order(roster.companion_ids[0])
	var idx: int = EntityTags.ORDER_CYCLE.find(cur_order)
	var next_order: StringName = EntityTags.ORDER_CYCLE[(idx + 1) % EntityTags.ORDER_CYCLE.size()]
	set_companion_order(&"", next_order, false)
	EventBus.system_notification.emit("Escuadrón: %s" % _order_display_name(next_order))
	return next_order


func _order_display_name(order_id: StringName) -> String:
	match order_id:
		EntityTags.ORDER_HOLD:
			return "MANTENER POSICIÓN"
		EntityTags.ORDER_STEALTH:
			return "MODO SIGILO"
		_:
			return "SEGUIR AL LÍDER"


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	if roster.companion_ids.has(char_id) and EntityTags.is_valid_companion_order(order_id):
		companion_orders[char_id] = order_id


func _build_loadout_snapshot(char_id: StringName, inv: CharacterInventoryLogic) -> Dictionary:
	var snap: Dictionary = inv.to_snapshot()
	var rec: Dictionary = roster.members.get(char_id, {})
	if rec.has("tint_color"):
		snap["tint_color"] = rec["tint_color"]
	return snap


func _publish_inventory(char_id: StringName, inv: CharacterInventoryLogic) -> void:
	## Notifica a los demás módulos (por EventBus) y a la UI que el inventario cambió.
	EventBus.character_loadout_updated.emit(char_id, _build_loadout_snapshot(char_id, inv))
	roster_changed.emit()


func _run_inventory_action(char_id: StringName, action: Callable, fail_message: String = "") -> bool:
	## Ejecuta `action(inv) -> bool` sobre el inventario del personaje. Si tiene éxito publica el
	## cambio; si falla, avisa con `fail_message` (si hay) y devuelve false.
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null or not bool(action.call(inv)):
		if fail_message != "":
			EventBus.system_notification.emit(fail_message)
		return false
	_publish_inventory(char_id, inv)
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
		"Arma incompatible con la clase o sin espacio para intercambio")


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
		"Tu clase no permite intercambiar esas ranuras de arma")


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


func use_medicine_item(char_id: StringName, med_instance_id: StringName) -> bool:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null or not roster.is_alive(char_id):
		return false
	var med_inst: ItemInstanceLogic = inv.backpack.items.get(med_instance_id, null) as ItemInstanceLogic
	if med_inst == null:
		return false
	var med_preview: MedicineData = med_inst.get_template(inv.templates) as MedicineData
	if med_preview == null:
		return false
	var rec: Dictionary = roster.members.get(char_id, {})
	var cur_hp: float = float(rec.get("hp", 100.0))
	var max_hp: float = float(rec.get("max_hp", 100.0))
	var aura_radius: float = float(_stats_cache.get(char_id, {}).get("field_medic_aura_radius", 0.0))
	var can_aura_heal: bool = med_preview.supports_medic_aura and aura_radius > 0.0 and char_id == roster.active_char_id
	if cur_hp >= max_hp - 0.05 and not can_aura_heal:
		EventBus.system_notification.emit("Salud ya al máximo")
		return false

	var med: MedicineData = inv.consume_medicine_instance(med_instance_id)
	if med == null:
		return false
	_apply_medicine(char_id, inv, med, aura_radius)
	roster_changed.emit()
	return true


func _apply_medicine(char_id: StringName, inv: CharacterInventoryLogic, med: MedicineData, aura_radius: float) -> void:
	## Aplica una medicina ya consumida: cura escalada por eficiencia, aura solo si la medicina la soporta y el usuario es el activo.
	var heal_eff: float = float(_stats_cache.get(char_id, {}).get("healing_efficiency_mult", 1.0))
	var final_heal: float = med.heal_amount * heal_eff
	var final_aura: float = aura_radius if (med.supports_medic_aura and char_id == roster.active_char_id) else 0.0
	EventBus.character_loadout_updated.emit(char_id, _build_loadout_snapshot(char_id, inv))
	if roster.is_in_base(char_id):
		roster.heal_member(char_id, final_heal)
		var rec: Dictionary = roster.members.get(char_id, {})
		if not rec.is_empty():
			EventBus.character_vitals_updated.emit(char_id, float(rec["hp"]), float(rec["max_hp"]))
	EventBus.character_healed.emit(char_id, final_heal, final_aura)
	EventBus.system_notification.emit("%s usado (+%.0f HP)" % [med.display_name, final_heal])
	roster_changed.emit()


func deposit_item_to_stash(char_id: StringName, instance_id: StringName, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	if not is_player_in_base():
		EventBus.system_notification.emit("Volvé al campamento base para usar el baúl")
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


func kill_member_permanently(char_id: StringName) -> void:
	var dead_name: String = str(roster.members.get(char_id, {}).get("name", String(char_id)))
	var res: Dictionary = roster.mark_dead_permanently(char_id)
	if not res["died"]:
		return
	inventories.erase(char_id)
	_stats_cache.erase(char_id)
	companion_orders.erase(char_id)
	EventBus.character_died_permanently.emit(char_id, roster.community_id)
	var new_active: StringName = res["new_active"]
	if new_active != &"" and new_active != char_id:
		if _player_node != null:
			if _companion_nodes.has(new_active):
				_player_node.global_position = (_companion_nodes[new_active] as Node3D).global_position
			else:
				_player_node.global_position = base_position + Vector3(0.0, 0.1, 0.0)
		var new_inv: CharacterInventoryLogic = get_inventory(new_active)
		if new_inv != null:
			EventBus.character_loadout_updated.emit(new_active, _build_loadout_snapshot(new_active, new_inv))
		var new_rec: Dictionary = roster.members.get(new_active, {})
		if not new_rec.is_empty():
			EventBus.character_vitals_updated.emit(new_active, float(new_rec["hp"]), float(new_rec["max_hp"]))
		EventBus.character_switched.emit(new_active, char_id)
	if roster.get_alive_count() > 0:
		EventBus.system_notification.emit("%s ha muerto permanentemente" % dead_name)
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _sync_companions_3d(swapped_prev_id: StringName = &"", swapped_prev_pos: Vector3 = Vector3.ZERO) -> void:
	for existing_id: StringName in _companion_nodes.keys():
		if not roster.companion_ids.has(existing_id):
			var node: Node = _companion_nodes[existing_id]
			_companion_nodes.erase(existing_id)
			companion_orders.erase(existing_id)
			node.queue_free()

	for i: int in roster.companion_ids.size():
		var cid: StringName = roster.companion_ids[i]
		var rec: Dictionary = roster.members[cid]
		var inv: CharacterInventoryLogic = get_inventory(cid)
		var loadout: Dictionary = _build_loadout_snapshot(cid, inv) if inv != null else {}
		var r_id: StringName = inv.get_equipped_ranged_id() if inv != null else &""
		var m_id: StringName = inv.get_equipped_melee_id() if inv != null else &"combat_knife"
		var r_data: RangedWeaponData = _ranged_catalog.get(r_id, null) as RangedWeaponData
		var m_data: MeleeWeaponData = _melee_catalog.get(m_id, null) as MeleeWeaponData

		var comp_node: CompanionFollower3D
		if _companion_nodes.has(cid):
			comp_node = _companion_nodes[cid] as CompanionFollower3D
		else:
			comp_node = CompanionFollower3D.new()
			comp_node.name = "Companion_%s" % String(cid)
			_companion_container.add_child(comp_node)
			_companion_nodes[cid] = comp_node
			if cid == swapped_prev_id and swapped_prev_pos != Vector3.ZERO:
				comp_node.global_position = swapped_prev_pos
			elif _player_node != null:
				comp_node.global_position = _player_node.global_position + Vector3(-2.1 + float(i) * 4.2, 0.0, 2.2)

		comp_node.set_ai_config(_companion_ai_config)
		comp_node.configure(
			cid,
			str(rec["name"]),
			rec["tint_color"],
			i,
			float(rec["hp"]),
			float(rec["max_hp"]),
			_stats_cache.get(cid, {}),
			loadout,
			r_data,
			m_data
		)
		comp_node.set_leader(_player_node)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_stats_cache[char_id] = stats
	if not roster.members.has(char_id):
		return
	var new_max: float = maxf(1.0, float(stats.get("max_hp", 100.0)))
	if not roster.is_vitals_initialized(char_id):
		roster.mark_vitals_initialized(char_id)
		roster.set_member_vitals(char_id, new_max, new_max)
		EventBus.character_vitals_updated.emit(char_id, new_max, new_max)
	else:
		var old_hp: float = float(roster.members[char_id]["hp"])
		var old_max: float = float(roster.members[char_id]["max_hp"])
		var next_hp: float = clampf(old_hp + maxf(0.0, new_max - old_max), 1.0, new_max)
		roster.set_member_vitals(char_id, next_hp, new_max)

	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv != null:
		var prev_rows: int = inv.backpack.unlocked_rows
		var new_rows: int = inv.update_grid_capacity(int(stats.get("carry_stat_rows_bonus", 0)))
		if new_rows != prev_rows:
			EventBus.character_loadout_updated.emit(char_id, _build_loadout_snapshot(char_id, inv))
	roster_changed.emit()


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	roster.set_member_vitals(char_id, current_hp, max_hp)


func _on_character_ammo_sync(char_id: StringName, weapon_id: StringName, mag_ammo: int, reserve_ammo: int) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv != null:
		inv.sync_ammo(weapon_id, mag_ammo, reserve_ammo)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, ranged_slot_idx: int = -1) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null:
		return
	var ui_dirty: bool = false
	var prev_slot: int = inv.active_ranged_slot
	if ranged_slot_idx >= 0:
		if inv.select_ranged_slot(ranged_slot_idx):
			ui_dirty = ui_dirty or (inv.active_ranged_slot != prev_slot)
		elif ranged_id != &"" and inv.equip_ranged(ranged_id):
			ui_dirty = true
	elif ranged_id != &"":
		if inv.equip_ranged(ranged_id):
			ui_dirty = ui_dirty or (inv.active_ranged_slot != prev_slot)
	if melee_id != &"" and melee_id != inv.get_equipped_melee_id():
		if inv.equip_melee(melee_id):
			ui_dirty = true
	if ui_dirty:
		roster_changed.emit()


func _on_medkit_use_requested(char_id: StringName, aura_radius: float) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null:
		return
	var med: MedicineData = inv.consume_medicine()
	if med == null:
		EventBus.system_notification.emit("Sin medicinas en la mochila de este personaje")
		return
	_apply_medicine(char_id, inv, med, aura_radius)


func _on_loot_pickup_requested(pickup_id: StringName, char_id: StringName, pickup_type: StringName, amount: int) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null:
		EventBus.loot_pickup_resolved.emit(pickup_id, amount)
		return

	var added: int = 0
	var remaining: int = amount

	if pickup_type == &"medkit" or pickup_type == &"med_medkit" or pickup_type == &"med_bandage" or pickup_type == &"med_painkiller":
		var med_id: StringName = &"med_medkit" if pickup_type == &"medkit" else pickup_type
		added = inv.add_item_to_backpack(med_id, amount)
		remaining = maxi(0, amount - added)
		var med_name: String = GameDataCatalog.get_item_display_name(med_id, _item_templates)
		if added > 0:
			EventBus.system_notification.emit("+%d %s guardado en mochila" % [added, med_name])
		else:
			EventBus.system_notification.emit("Mochila sin espacio para %s" % med_name)
	elif pickup_type == &"ammo":
		var ammo_mult: float = float(_stats_cache.get(char_id, {}).get("extra_ammo_mult", 1.0))
		var final_amt: int = maxi(1, int(roundf(float(amount) * ammo_mult)))
		var w_id: StringName = inv.get_equipped_ranged_id()
		if w_id == &"":
			remaining = amount
			EventBus.system_notification.emit("Sin arma a distancia equipada para guardar munición")
		else:
			added = inv.add_ammo(w_id, final_amt)
			remaining = maxi(0, amount - added)
			if added > 0:
				EventBus.system_notification.emit("+%d Munición (%s)" % [added, GameDataCatalog.get_weapon_display_name(w_id)])
			else:
				EventBus.system_notification.emit("Mochila sin espacio para munición")
	elif _item_templates.has(pickup_type):
		added = inv.add_item_to_backpack(pickup_type, amount)
		remaining = maxi(0, amount - added)
		var item_name: String = GameDataCatalog.get_item_display_name(pickup_type, _item_templates)
		if added > 0:
			EventBus.system_notification.emit("+%d %s recogido" % [added, item_name])
		else:
			EventBus.system_notification.emit("Mochila sin espacio para %s" % item_name)

	if added > 0:
		EventBus.character_loadout_updated.emit(char_id, _build_loadout_snapshot(char_id, inv))
		EventBus.loot_collected.emit(char_id, pickup_type, added)
	EventBus.loot_pickup_resolved.emit(pickup_id, remaining)


func export_state() -> Dictionary:
	var inv_out: Dictionary = {}
	for cid: StringName in inventories.keys():
		var inv: CharacterInventoryLogic = inventories[cid] as CharacterInventoryLogic
		if inv != null:
			inv_out[String(cid)] = inv.to_dict()

	var comp_positions: Dictionary = {}
	var comp_orders: Dictionary = {}
	for cid: StringName in _companion_nodes.keys():
		var comp_node := _companion_nodes[cid] as CompanionFollower3D
		if comp_node != null and is_instance_valid(comp_node):
			var p: Vector3 = comp_node.global_position
			comp_positions[String(cid)] = [p.x, p.y, p.z]
			comp_orders[String(cid)] = comp_node.export_order_state()

	return {
		"id_counters": id_gen.export_counters(),
		"base_position": [base_position.x, base_position.y, base_position.z],
		"roster": roster.to_dict(),
		"base_stash": base_stash.to_dict(),
		"inventories": inv_out,
		"companion_positions": comp_positions,
		"companion_orders": comp_orders,
	}


func _reset_runtime_state() -> void:
	for existing_id: StringName in _companion_nodes.keys():
		var node: Node = _companion_nodes[existing_id] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_companion_nodes.clear()
	companion_orders.clear()
	inventories.clear()
	_stats_cache.clear()
	_base_rest_timer = 0.0


func _on_world_state_reset() -> void:
	_reset_runtime_state()
	id_gen.reset()
	roster = CommunityRosterLogic.new()
	base_stash = BaseStashLogic.new()


func import_state(data: Dictionary) -> void:
	_reset_runtime_state()

	var counters_raw: Variant = data.get("id_counters", {})
	if counters_raw is Dictionary:
		id_gen.import_counters(counters_raw as Dictionary)
	else:
		id_gen.reset()

	var bp_raw: Variant = data.get("base_position", [0.0, 0.0, 0.0])
	if bp_raw is Array and (bp_raw as Array).size() >= 3:
		var bp := bp_raw as Array
		base_position = Vector3(float(bp[0]), float(bp[1]), float(bp[2]))

	var roster_raw: Variant = data.get("roster", {})
	roster = CommunityRosterLogic.from_dict(roster_raw as Dictionary if roster_raw is Dictionary else {})

	var stash_raw: Variant = data.get("base_stash", {})
	base_stash = BaseStashLogic.new()
	if stash_raw is Dictionary:
		base_stash.from_dict(stash_raw as Dictionary, _item_templates)

	var inv_raw: Variant = data.get("inventories", {})
	var inv_dict: Dictionary = inv_raw as Dictionary if inv_raw is Dictionary else {}
	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members.get(cid, {})
		var cls_id: StringName = StringName(str(rec.get("class_id", "soldier")))
		var cls_data: CharacterClassData = _class_catalog.get(cls_id, null) as CharacterClassData
		var raw_char_inv: Variant = inv_dict.get(String(cid), null)
		var inv: CharacterInventoryLogic
		if raw_char_inv is Dictionary and not (raw_char_inv as Dictionary).is_empty():
			inv = CharacterInventoryLogic.from_dict(raw_char_inv as Dictionary, cls_data, _item_templates, id_gen)
		else:
			inv = CharacterInventoryLogic.new(cid, cls_data, _item_templates, id_gen)
		inventories[cid] = inv

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_id: StringName = StringName(str(rec.get("class_id", "soldier")))
		var inv: CharacterInventoryLogic = get_inventory(cid)
		EventBus.character_recruited.emit(cid, roster.community_id, cls_id)
		EventBus.character_vitals_updated.emit(cid, float(rec["hp"]), float(rec["max_hp"]))
		if inv != null:
			EventBus.character_loadout_updated.emit(cid, _build_loadout_snapshot(cid, inv))

	if roster.active_char_id != &"":
		EventBus.character_switched.emit(roster.active_char_id, &"")

	_sync_companions_3d()
	var comp_pos_raw: Variant = data.get("companion_positions", {})
	var comp_ord_raw: Variant = data.get("companion_orders", {})
	var comp_pos_dict: Dictionary = comp_pos_raw as Dictionary if comp_pos_raw is Dictionary else {}
	var comp_ord_dict: Dictionary = comp_ord_raw as Dictionary if comp_ord_raw is Dictionary else {}
	for cid: StringName in _companion_nodes.keys():
		var comp_n := _companion_nodes[cid] as CompanionFollower3D
		var pos_var: Variant = comp_pos_dict.get(String(cid), null)
		if pos_var is Array and (pos_var as Array).size() >= 3:
			var p_arr := pos_var as Array
			comp_n.global_position = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		var ord_var: Variant = comp_ord_dict.get(String(cid), null)
		if ord_var is Dictionary:
			comp_n.import_order_state(ord_var as Dictionary)
		else:
			EventBus.companion_order_changed.emit(cid, comp_n.current_order)
		companion_orders[cid] = comp_n.current_order
		comp_n.reset_after_load()

	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _on_entity_died(entity_id: StringName, _entity_type: StringName, _position: Vector3) -> void:
	if roster.is_alive(entity_id):
		kill_member_permanently(entity_id)
