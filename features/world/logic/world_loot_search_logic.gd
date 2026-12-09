class_name WorldLootSearchLogic
extends RefCounted

## Máquina de estados pura para cajas de botín del mundo con apertura por retención:
## - La primera vez requiere mantener la tecla de interacción durante `search_duration_sec`.
## - Si se suelta o se sale de rango antes de completar, el progreso se reinicia a 0.
## - Una vez abierta, si quedó sobrante por mochila llena, permite recoger al instante sin repetir espera.

const RESULT_IDLE: StringName = &"idle"
const RESULT_SEARCHING: StringName = &"searching"
const RESULT_SEARCH_CANCELLED: StringName = &"search_cancelled"
const RESULT_SEARCH_COMPLETED: StringName = &"search_completed"
const RESULT_AWAITING_REMAINDER: StringName = &"awaiting_remainder"
const RESULT_COLLECT_REMAINDER: StringName = &"collect_remainder"
const RESULT_EMPTY: StringName = &"empty"

var search_duration_sec: float = 1.4
var progress_sec: float = 0.0
var is_searched: bool = false
var items: Array[Dictionary] = [] # [{"item_id": StringName, "amount": int}]


func configure(
	p_items: Array[Dictionary],
	already_taken: bool,
	p_search_duration_sec: float = 1.4,
	already_searched: bool = false
) -> void:
	search_duration_sec = maxf(0.1, p_search_duration_sec)
	progress_sec = 0.0
	items.clear()
	if already_taken:
		is_searched = true
		return
	is_searched = already_searched
	set_remaining_items(p_items)


func set_remaining_items(p_items: Array[Dictionary]) -> bool:
	items.clear()
	for entry_var: Variant in p_items:
		if not (entry_var is Dictionary):
			continue
		var entry := entry_var as Dictionary
		var iid := StringName(str(entry.get("item_id", "")))
		var amt: int = int(entry.get("amount", 0))
		if iid != &"" and amt > 0:
			items.append({"item_id": iid, "amount": amt})
	return items.is_empty()


func get_remaining_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in items:
		out.append({
			"item_id": entry["item_id"] as StringName,
			"amount": int(entry["amount"]),
		})
	return out


func is_empty() -> bool:
	return items.is_empty()


func get_progress_ratio() -> float:
	if is_searched:
		return 1.0
	return clampf(progress_sec / maxf(0.01, search_duration_sec), 0.0, 1.0)


func step_interaction(
	delta: float,
	is_holding_interact: bool,
	just_pressed_interact: bool,
	can_interact: bool
) -> StringName:
	if items.is_empty():
		progress_sec = 0.0
		return RESULT_EMPTY

	if not is_searched:
		if can_interact and is_holding_interact:
			progress_sec = minf(search_duration_sec, progress_sec + maxf(0.0, delta))
			if progress_sec >= search_duration_sec:
				is_searched = true
				return RESULT_SEARCH_COMPLETED
			return RESULT_SEARCHING
		if progress_sec > 0.0:
			progress_sec = 0.0
			return RESULT_SEARCH_CANCELLED
		return RESULT_IDLE

	progress_sec = 0.0
	if can_interact and just_pressed_interact:
		return RESULT_COLLECT_REMAINDER
	return RESULT_AWAITING_REMAINDER


func apply_resolved_item(item_id: StringName, remaining_amount: int) -> bool:
	for i: int in items.size():
		if (items[i]["item_id"] as StringName) == item_id:
			if remaining_amount <= 0:
				items.remove_at(i)
			else:
				items[i]["amount"] = remaining_amount
			break
	return items.is_empty()
