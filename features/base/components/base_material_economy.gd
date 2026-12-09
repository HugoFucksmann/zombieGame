class_name BaseMaterialEconomy
extends RefCounted

## Cobro y reembolso de materiales (chatarra + aleación) de la base vía `EventBus`.
## Consume suministros de forma síncrona (`supply_consume_requested` → `supply_consume_resolved`) y devuelve vía `loot_pickup_requested`.

var _grid: BaseGridLogic
var _pending_results: Dictionary = {} # request_id -> {"ok": bool, "consumed": int}
var _req_seq: int = 0


func _init(p_grid: BaseGridLogic) -> void:
	_grid = p_grid


func reset() -> void:
	_pending_results.clear()


func on_supply_consume_resolved(request_id: StringName, success: bool, consumed_amount: int) -> void:
	_pending_results[request_id] = {"ok": success, "consumed": consumed_amount}


func request_consume(actor_id: StringName, scrap_cost: int, alloy_cost: int) -> Dictionary:
	if alloy_cost > 0:
		var paid_alloy: Dictionary = _request_consume_supply(actor_id, _grid.config.advanced_material_item_id, alloy_cost)
		if not bool(paid_alloy["ok"]):
			return {"ok": false, "reason": "Aleación insuficiente (%d requerida)" % alloy_cost}
	if scrap_cost > 0:
		var paid_scrap: Dictionary = _request_consume_supply(actor_id, _grid.config.material_item_id, scrap_cost)
		if not bool(paid_scrap["ok"]):
			if alloy_cost > 0:
				grant_refund(actor_id, _grid.config.advanced_material_item_id, alloy_cost)
			return {"ok": false, "reason": "Chatarra insuficiente (%d requerida)" % scrap_cost}
	return {"ok": true, "reason": ""}


func _request_consume_supply(actor_id: StringName, item_id: StringName, amount: int) -> Dictionary:
	_req_seq += 1
	var req_id := StringName("basesup_%d" % _req_seq)
	_pending_results.erase(req_id)
	EventBus.supply_consume_requested.emit(req_id, actor_id, item_id, amount, true)
	var result: Dictionary = _pending_results.get(req_id, {"ok": false, "consumed": 0}) as Dictionary
	_pending_results.erase(req_id)
	return result


func grant_refund(actor_id: StringName, item_id: StringName, amount: int) -> void:
	if amount <= 0 or actor_id == &"":
		return
	_req_seq += 1
	var pickup_id := StringName("baserefund_%d" % _req_seq)
	EventBus.loot_pickup_requested.emit(pickup_id, actor_id, item_id, amount)
