class_name BaseGridHazardState
extends RefCounted

## Estado puro por registro de fosos (caídas/colmatado) y ocupación de andamios sobre `BaseGridLogic`.


static func is_pit_exhausted(grid: BaseGridLogic, rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
	if piece == null or not piece.is_pit:
		return false
	var max_f: int = maxi(1, int(rec.get("pit_max_falls", piece.pit_max_falls)))
	return int(rec.get("pit_falls", 0)) >= max_f


static func record_pit_fall(grid: BaseGridLogic, structure_id: StringName) -> Dictionary:
	if not grid.structures.has(structure_id):
		return {"valid": false, "exhausted": false, "pit_falls": 0, "pit_max_falls": 0}
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
	if piece == null or not piece.is_pit:
		return {"valid": false, "exhausted": false, "pit_falls": 0, "pit_max_falls": 0}
	var max_f: int = maxi(1, int(rec.get("pit_max_falls", piece.pit_max_falls)))
	var cur_f: int = mini(max_f, int(rec.get("pit_falls", 0)) + 1)
	rec["pit_falls"] = cur_f
	return {
		"valid": true,
		"exhausted": cur_f >= max_f,
		"pit_falls": cur_f,
		"pit_max_falls": max_f,
		"record": rec.duplicate(true),
	}


static func has_scaffold(grid: BaseGridLogic, structure_id: StringName) -> bool:
	if not grid.structures.has(structure_id):
		return false
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
	return piece != null and piece.scaffold_enabled


static func get_scaffold_occupants(grid: BaseGridLogic, structure_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if not grid.structures.has(structure_id):
		return out
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var raw_occ: Variant = rec.get("scaffold_occupants", [])
	if raw_occ is Array:
		for v: Variant in raw_occ as Array:
			var aid := StringName(str(v))
			if aid != &"":
				out.append(aid)
	return out


static func can_enter_scaffold(grid: BaseGridLogic, structure_id: StringName, actor_id: StringName) -> bool:
	if not has_scaffold(grid, structure_id) or actor_id == &"":
		return false
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
	var cap: int = maxi(1, piece.scaffold_capacity if piece != null else 2)
	var occ: Array[StringName] = get_scaffold_occupants(grid, structure_id)
	return occ.has(actor_id) or occ.size() < cap


static func add_scaffold_occupant(grid: BaseGridLogic, structure_id: StringName, actor_id: StringName) -> bool:
	if not can_enter_scaffold(grid, structure_id, actor_id):
		return false
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var occ: Array = rec.get("scaffold_occupants", []) as Array
	if not occ.has(actor_id):
		occ.append(actor_id)
		rec["scaffold_occupants"] = occ
	return true


static func remove_scaffold_occupant(grid: BaseGridLogic, structure_id: StringName, actor_id: StringName) -> bool:
	if not grid.structures.has(structure_id) or actor_id == &"":
		return false
	var rec: Dictionary = grid.structures[structure_id] as Dictionary
	var occ: Array = rec.get("scaffold_occupants", []) as Array
	if occ.has(actor_id):
		occ.erase(actor_id)
		rec["scaffold_occupants"] = occ
		return true
	return false
