class_name BaseBuildHudLogic
extends RefCounted

## Lógica pura para serializar el snapshot del modo construcción hacia `BaseBuildHud`
## y calcular una firma liviana de comparación para evitar emisiones redundantes cada frame.


static func build_snapshot(
	active: bool,
	selected_index: int,
	rot_steps: int,
	scrap: int,
	alloy: int,
	piece_order: Array[StringName],
	grid: BaseGridLogic,
	aim_result: Dictionary,
	channel_info: Dictionary,
	manual_rot_locked: bool = false,
	demolish_hold: Dictionary = {},
	owned_item_ids: Dictionary = {}
) -> Dictionary:
	var pieces_list: Array[Dictionary] = []
	for i: int in piece_order.size():
		var pid: StringName = piece_order[i]
		var piece: BasePieceData = grid.get_piece(pid) if grid != null else null
		var p_name: String = piece.display_name if piece != null else String(pid)
		var p_cost: int = piece.scrap_cost if piece != null else 0
		var p_adv: int = piece.advanced_cost if piece != null else 0
		var placed_cnt: int = grid.count_structures_by_piece(pid) if grid != null else 0
		var already_placed: bool = piece != null and piece.max_placed_count > 0 and placed_cnt >= piece.max_placed_count
		var requires_item: bool = piece != null and piece.requires_inventory_item_id != &""
		var has_item: bool = true
		if requires_item:
			has_item = bool(owned_item_ids.get(piece.requires_inventory_item_id, true))
		var affordable: bool = (not already_placed) and has_item and scrap >= p_cost and alloy >= p_adv
		pieces_list.append({
			"index": i,
			"key": str(i + 1),
			"piece_id": pid,
			"name": p_name,
			"cost": p_cost,
			"alloy_cost": p_adv,
			"already_placed": already_placed,
			"requires_item": requires_item,
			"has_item": has_item,
			"affordable": affordable,
			"selected": i == selected_index,
		})

	var target_info: Dictionary = {}
	var target_sid: StringName = aim_result.get("target_structure_id", &"") as StringName
	if grid != null and target_sid != &"" and grid.structures.has(target_sid):
		var rec: Dictionary = grid.get_structure(target_sid)
		var t_piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
		var rep_costs: Dictionary = grid.compute_repair_costs(target_sid)
		var dem_refunds: Dictionary = grid.compute_demolish_refunds(target_sid)
		target_info = {
			"id": target_sid,
			"name": t_piece.display_name if t_piece != null else "Estructura",
			"hp": float(rec.get("hp", 0.0)),
			"max_hp": float(rec.get("max_hp", 1.0)),
			"repair_cost": int(rep_costs.get("scrap", 0)),
			"repair_costs": rep_costs,
			"refund": int(dem_refunds.get("scrap", 0)),
			"refunds": dem_refunds,
			"pit_falls": int(rec.get("pit_falls", 0)),
			"pit_max_falls": int(rec.get("pit_max_falls", 0)),
			"pickup_on_demolish": t_piece != null and t_piece.pickup_on_demolish,
			"indestructible": t_piece != null and t_piece.indestructible,
		}

	var debris_info: Dictionary = {}
	var target_did: StringName = aim_result.get("target_debris_id", &"") as StringName
	if grid != null and target_did != &"" and grid.debris.has(target_did):
		var drec: Dictionary = grid.get_debris(target_did)
		debris_info = {
			"id": target_did,
			"refund": int(drec.get("refund_scrap", 0)),
			"alloy_refund": int(drec.get("refund_alloy", 0)),
		}

	return {
		"active": active,
		"selected_index": selected_index,
		"rot_steps": int(aim_result.get("rot_steps", rot_steps)),
		"manual_rot_locked": manual_rot_locked,
		"scrap_count": scrap,
		"alloy_count": alloy,
		"pieces": pieces_list,
		"has_target": bool(aim_result.get("has_target", false)),
		"can_build": bool(aim_result.get("can_build", false)),
		"reason": str(aim_result.get("reason", "")),
		"level": int(aim_result.get("level", 0)),
		"target_structure": target_info,
		"target_debris": debris_info,
		"channel": channel_info,
		"demolish_hold": demolish_hold,
	}


static func build_signature(
	active: bool,
	selected_index: int,
	rot_steps: int,
	scrap: int,
	alloy: int,
	grid: BaseGridLogic,
	aim_result: Dictionary,
	channel_info: Dictionary,
	manual_rot_locked: bool = false,
	demolish_hold: Dictionary = {},
	owned_item_ids: Dictionary = {}
) -> String:
	var eff_rot: int = int(aim_result.get("rot_steps", rot_steps))
	var has_target: bool = bool(aim_result.get("has_target", false))
	var can_build: bool = bool(aim_result.get("can_build", false))
	var reason: String = str(aim_result.get("reason", ""))
	var level: int = int(aim_result.get("level", 0))

	var target_sid: StringName = aim_result.get("target_structure_id", &"") as StringName
	var t_hp: int = -1
	var t_rep_scrap: int = -1
	var t_rep_alloy: int = 0
	var t_dem_scrap: int = -1
	var t_dem_alloy: int = 0
	var t_pit_falls: int = -1
	var valid_sid_str: String = ""
	if grid != null and target_sid != &"" and grid.structures.has(target_sid):
		valid_sid_str = String(target_sid)
		var rec: Dictionary = grid.get_structure(target_sid)
		var rep_costs: Dictionary = grid.compute_repair_costs(target_sid)
		var dem_refs: Dictionary = grid.compute_demolish_refunds(target_sid)
		t_hp = int(roundf(float(rec.get("hp", 0.0))))
		t_rep_scrap = int(rep_costs.get("scrap", 0))
		t_rep_alloy = int(rep_costs.get("alloy", 0))
		t_dem_scrap = int(dem_refs.get("scrap", 0))
		t_dem_alloy = int(dem_refs.get("alloy", 0))
		t_pit_falls = int(rec.get("pit_falls", 0))

	var target_did: StringName = aim_result.get("target_debris_id", &"") as StringName
	var valid_did_str: String = ""
	var d_alloy: int = 0
	if grid != null and target_did != &"" and grid.debris.has(target_did):
		valid_did_str = String(target_did)
		var drec: Dictionary = grid.get_debris(target_did)
		d_alloy = int(drec.get("refund_alloy", 0))

	var owned_keys: Array = owned_item_ids.keys()
	owned_keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b)
	)
	var owned_parts: Array[String] = []
	for ok_var: Variant in owned_keys:
		owned_parts.append("%s:%s" % [str(ok_var), str(bool(owned_item_ids[ok_var]))])
	var chest_placed_cnt: int = grid.count_structures_by_piece(&"base_stash_chest") if grid != null else 0

	return "%s|%d|%d|%s|%d|%d|%s|%s|%d|%s|%s|%d|%d|%d|%d|%d|%d|%s|%d|%s|%.2f|%s|%.2f|%d|%s" % [
		str(active),
		selected_index,
		eff_rot,
		str(manual_rot_locked),
		scrap,
		alloy,
		str(has_target),
		str(can_build),
		level,
		reason,
		valid_sid_str,
		t_hp,
		t_rep_scrap,
		t_rep_alloy,
		t_dem_scrap,
		t_dem_alloy,
		t_pit_falls,
		valid_did_str,
		d_alloy,
		str(channel_info.get("active", false)),
		snappedf(float(channel_info.get("progress", 0.0)), 0.05),
		str(demolish_hold.get("active", false)),
		snappedf(float(demolish_hold.get("progress", 0.0)), 0.05),
		chest_placed_cnt,
		",".join(owned_parts),
	]
