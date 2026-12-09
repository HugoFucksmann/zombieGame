class_name CommunityStashChestHandler
extends RefCounted

## Reglas del Cofre Base portátil sobre `CommunityService`: quién lo lleva, validar y ejecutar recogida/colocación,
## y traspaso al morir el portador. No guarda estado propio: lee roster, inventarios y zona del servicio.

var _svc: CommunityService


func _init(p_service: CommunityService) -> void:
	_svc = p_service


func has_in_inventory(char_id: StringName = &"") -> bool:
	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	if inv == null:
		return false
	return inv.backpack.get_total_count(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID) > 0


func find_owner_id(preferred_char_id: StringName = &"") -> StringName:
	var pref: StringName = preferred_char_id if preferred_char_id != &"" else _svc.roster.active_char_id
	if pref != &"" and _svc.roster.is_alive(pref) and has_in_inventory(pref):
		return pref
	for cid: StringName in _svc.roster.get_alive_ids():
		if has_in_inventory(cid):
			return cid
	return &""


func grant_to_character(char_id: StringName = &"") -> bool:
	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	if target_cid == &"" or not _svc.roster.is_alive(target_cid):
		return false
	if has_in_inventory(target_cid):
		return true
	if _svc.base_placed or find_owner_id() != &"":
		return false
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	if inv == null:
		return false
	if inv.add_item_to_backpack(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, 1) <= 0:
		return false
	_svc.publish_inventory(target_cid, inv)
	return true


func can_pickup(char_id: StringName = &"") -> Dictionary:
	if not _svc.base_placed:
		return {"allowed": false, "reason": "No hay un cofre base colocado"}
	if _svc.base_stash != null and not _svc.base_stash.is_empty():
		return {"allowed": false, "reason": "Vaciá el baúl antes de recoger el cofre"}
	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	if target_cid == &"" or not _svc.roster.is_alive(target_cid):
		return {"allowed": false, "reason": "Superviviente no disponible"}
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	if inv == null:
		return {"allowed": false, "reason": "Superviviente sin inventario"}
	if find_owner_id() != &"":
		return {"allowed": false, "reason": "Ya llevás un cofre base en el inventario"}
	var chest_tmpl: Resource = _svc.get_item_templates().get(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, null) as Resource
	var chest_size: Vector2i = GameDataCatalog.get_item_grid_size(chest_tmpl)
	if inv.backpack.find_first_fit(chest_size).x < 0:
		return {"allowed": false, "reason": "Necesitás espacio libre (%d×%d) en la mochila" % [chest_size.x, chest_size.y]}
	return {"allowed": true, "reason": ""}


func pickup_to_inventory(char_id: StringName = &"", notify: bool = true) -> Dictionary:
	var chk: Dictionary = can_pickup(char_id)
	if not bool(chk["allowed"]):
		if notify and str(chk["reason"]) != "":
			EventBus.system_notification.emit(str(chk["reason"]))
		return {"ok": false, "reason": str(chk["reason"])}

	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	if inv == null or inv.add_item_to_backpack(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, 1) <= 0:
		return {"ok": false, "reason": "No entró el cofre en la mochila"}

	_svc.set_base_zone(false, Vector3.ZERO, true)
	_svc.publish_inventory(target_cid, inv)
	return {"ok": true, "reason": ""}


func consume_from_inventory(char_id: StringName = &"", world_pos: Vector3 = Vector3.ZERO) -> bool:
	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	if target_cid == &"" or not _svc.roster.is_alive(target_cid):
		return false
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	if inv == null or inv.backpack.get_total_count(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID) <= 0:
		return false
	var consumed: int = inv.backpack.consume_item_quantity(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, 1, _svc.get_item_templates())
	if consumed <= 0:
		return false
	_svc.set_base_zone(true, world_pos, true)
	_svc.publish_inventory(target_cid, inv)
	return true


func transfer_rescued(chest_inst: ItemInstanceLogic, preferred_char_id: StringName) -> StringName:
	if chest_inst == null:
		return &""
	var candidates: Array[StringName] = []
	if preferred_char_id != &"" and _svc.roster.is_alive(preferred_char_id):
		candidates.append(preferred_char_id)
	for alive_id: StringName in _svc.roster.get_alive_ids():
		if not candidates.has(alive_id):
			candidates.append(alive_id)
	for cand_id: StringName in candidates:
		var cand_inv: CharacterInventoryLogic = _svc.get_inventory(cand_id)
		if cand_inv != null and cand_inv.backpack.add_item(chest_inst, _svc.get_item_templates()):
			return cand_id
	return &""
