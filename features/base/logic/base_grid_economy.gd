class_name BaseGridEconomy
extends RefCounted

## Costos y reembolsos puros de la base: reparación, demolición y escombros (chatarra + aleación).


static func compute_repair_costs(grid: BaseGridLogic, structure_id: StringName) -> Dictionary:
	if not grid.structures.has(structure_id):
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
	if piece == null or piece.indestructible or (piece.scrap_cost <= 0 and piece.advanced_cost <= 0):
		return {"scrap": 0, "alloy": 0}
	var cur_hp: float = float(rec["hp"])
	var max_hp: float = maxf(1.0, float(rec["max_hp"]))
	var missing_ratio: float = clampf((max_hp - cur_hp) / max_hp, 0.0, 1.0)
	if piece.is_pit:
		var max_f: float = float(maxi(1, int(rec.get("pit_max_falls", piece.pit_max_falls))))
		var falls_ratio: float = clampf(float(rec.get("pit_falls", 0)) / max_f, 0.0, 1.0)
		missing_ratio = maxf(missing_ratio, falls_ratio * 0.65)
	if missing_ratio <= 0.001:
		return {"scrap": 0, "alloy": 0}
	var scrap_c: int = maxi(1, int(ceilf(float(piece.scrap_cost) * grid.config.repair_cost_ratio * missing_ratio))) if piece.scrap_cost > 0 else 0
	var alloy_c: int = maxi(1, int(ceilf(float(piece.advanced_cost) * grid.config.repair_cost_ratio * missing_ratio))) if piece.advanced_cost > 0 else 0
	return {"scrap": scrap_c, "alloy": alloy_c}


static func compute_demolish_refunds(grid: BaseGridLogic, structure_id: StringName) -> Dictionary:
	if not grid.structures.has(structure_id) or grid.config == null:
		return {"scrap": 0, "alloy": 0}
	var ratio: float = clampf(grid.config.demolish_refund_ratio, 0.0, 1.0)
	if ratio <= 0.0:
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
	if piece == null or (piece.scrap_cost <= 0 and piece.advanced_cost <= 0):
		return {"scrap": 0, "alloy": 0}
	var hp_ratio: float = clampf(float(rec["hp"]) / maxf(1.0, float(rec["max_hp"])), 0.0, 1.0)
	var scrap_r: int = int(floorf(float(piece.scrap_cost) * ratio * hp_ratio + 0.0001)) if piece.scrap_cost > 0 else 0
	var alloy_r: int = int(floorf(float(piece.advanced_cost) * ratio * hp_ratio + 0.0001)) if piece.advanced_cost > 0 else 0
	return {"scrap": scrap_r, "alloy": alloy_r}


static func compute_debris_refunds(grid: BaseGridLogic, debris_id: StringName) -> Dictionary:
	if not grid.debris.has(debris_id) or grid.config == null or grid.config.debris_refund_ratio <= 0.0:
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = grid.debris[debris_id] as Dictionary
	return {
		"scrap": int(rec.get("refund_scrap", 0)),
		"alloy": int(rec.get("refund_alloy", 0)),
	}
