class_name CommunitySupplyBridge
extends RefCounted

## Puente de suministros y medicina de `CommunityService`: resuelve recogidas de botín, consumo de materiales
## (mochila + baúl en base) y uso de medicinas, publicando los cambios por `EventBus`.

var _svc: CommunityService


func _init(p_service: CommunityService) -> void:
	_svc = p_service


func use_medicine_item(char_id: StringName, med_instance_id: StringName) -> bool:
	var inv: CharacterInventoryLogic = _svc.get_inventory(char_id)
	var rec: Dictionary = _svc.roster.members.get(char_id, {})
	var check: Dictionary = CommunitySupplyLogic.can_use_medicine_item(inv, rec, med_instance_id)
	if not bool(check["ok"]):
		var notify_msg: String = str(check["notify"])
		if notify_msg != "":
			EventBus.system_notification.emit(notify_msg)
		return false

	var med: MedicineData = inv.consume_medicine_instance(med_instance_id)
	if med == null:
		return false
	_apply_medicine(char_id, inv, med)
	return true


func _apply_medicine(char_id: StringName, inv: CharacterInventoryLogic, med: MedicineData) -> void:
	var stats: Dictionary = _svc.get_stats_cache().get(char_id, {})
	var effect: Dictionary = CommunitySupplyLogic.compute_medicine_effect(med, stats)
	var final_heal: float = float(effect["heal"])
	var rec: Dictionary = _svc.roster.members.get(char_id, {})
	EventBus.character_loadout_updated.emit(char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
	if _svc.roster.is_in_base(char_id):
		_svc.roster.heal_member(char_id, final_heal)
		rec = _svc.roster.members.get(char_id, {})
		if not rec.is_empty():
			EventBus.character_vitals_updated.emit(char_id, float(rec["hp"]), float(rec["max_hp"]))
	EventBus.character_healed.emit(char_id, final_heal)
	EventBus.system_notification.emit(str(effect["message"]))
	_svc.roster_changed.emit()


func on_medkit_use_requested(char_id: StringName) -> void:
	var inv: CharacterInventoryLogic = _svc.get_inventory(char_id)
	if inv == null:
		return
	var med: MedicineData = inv.consume_medicine()
	if med == null:
		EventBus.system_notification.emit("Sin medicinas en la mochila de este personaje")
		return
	_apply_medicine(char_id, inv, med)


func on_loot_pickup_requested(pickup_id: StringName, char_id: StringName, pickup_type: StringName, amount: int) -> void:
	var inv: CharacterInventoryLogic = _svc.get_inventory(char_id)
	if inv == null:
		EventBus.loot_pickup_resolved.emit(pickup_id, amount)
		return

	var res: Dictionary = CommunitySupplyLogic.resolve_loot_pickup(
		inv, pickup_type, amount, _svc.get_item_templates(), _svc.get_stats_cache().get(char_id, {})
	)
	var msg: String = str(res["message"])
	if msg != "":
		EventBus.system_notification.emit(msg)
	var added: int = int(res["added"])
	if added > 0:
		var rec: Dictionary = _svc.roster.members.get(char_id, {})
		EventBus.character_loadout_updated.emit(char_id, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
		EventBus.loot_collected.emit(char_id, pickup_type, added)
		_emit_supply_counts(char_id, pickup_type)
	EventBus.loot_pickup_resolved.emit(pickup_id, int(res["remaining"]))


func on_supply_consume_requested(
	request_id: StringName,
	char_id: StringName,
	item_id: StringName,
	amount: int,
	include_base_stash: bool
) -> void:
	var target_cid: StringName = char_id if char_id != &"" else _svc.roster.active_char_id
	var inv: CharacterInventoryLogic = _svc.get_inventory(target_cid)
	var allow_stash: bool = include_base_stash and _svc.is_player_in_base()
	var res: Dictionary = CommunitySupplyLogic.consume_supply_quantity(
		inv, _svc.base_stash, item_id, amount, allow_stash, _svc.get_item_templates()
	)
	var ok: bool = bool(res["ok"])
	var consumed: int = int(res["consumed"])
	if ok and consumed > 0:
		if int(res["from_backpack"]) > 0 and inv != null:
			var rec: Dictionary = _svc.roster.members.get(target_cid, {})
			EventBus.character_loadout_updated.emit(target_cid, CommunitySupplyLogic.build_loadout_snapshot(inv, rec))
		_emit_supply_counts(target_cid, item_id)
		_svc.roster_changed.emit()
	EventBus.supply_consume_resolved.emit(request_id, ok, consumed)


func _emit_supply_counts(char_id: StringName, item_id: StringName) -> void:
	if item_id != &"mat_scrap" and item_id != &"mat_alloy":
		return
	var inv: CharacterInventoryLogic = _svc.get_inventory(char_id)
	var bp_cnt: int = inv.backpack.get_total_count(item_id) if inv != null else 0
	var st_cnt: int = _svc.base_stash.grid.get_total_count(item_id) if _svc.base_stash != null else 0
	EventBus.supply_counts_changed.emit(char_id, item_id, bp_cnt, st_cnt)
