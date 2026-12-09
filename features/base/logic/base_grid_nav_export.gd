class_name BaseGridNavExport
extends RefCounted

## Exportación pura de la grilla hacia el grafo de navegación: ancla/radio de sincronización, aristas y celdas de foso.


static func compute_nav_sync_anchor_cell(grid: BaseGridLogic) -> Vector2i:
	if grid.structures.is_empty():
		return Vector2i.ZERO
	var min_cx: int = 2147483647
	var max_cx: int = -2147483648
	var min_cz: int = 2147483647
	var max_cz: int = -2147483648
	for sid_var: Variant in grid.structures.keys():
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		var c: Vector2i = rec.get("cell", Vector2i.ZERO) as Vector2i
		min_cx = mini(min_cx, c.x)
		max_cx = maxi(max_cx, c.x)
		min_cz = mini(min_cz, c.y)
		max_cz = maxi(max_cz, c.y)
	if absi(min_cx) <= 18 and absi(max_cx) <= 18 and absi(min_cz) <= 18 and absi(max_cz) <= 18:
		return Vector2i.ZERO
	return Vector2i(int(roundf(float(min_cx + max_cx) * 0.5)), int(roundf(float(min_cz + max_cz) * 0.5)))


static func compute_nav_sync_bounds(grid: BaseGridLogic) -> Dictionary:
	var anchor_cell: Vector2i = compute_nav_sync_anchor_cell(grid)
	var sync_center: Vector3 = grid.cell_to_world(anchor_cell, 0)
	var max_dist: float = grid.config.build_radius_m if grid.config != null else 26.0
	for sid_var: Variant in grid.structures.keys():
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		var pos: Vector3 = grid.get_structure_world_pos(rec)
		var dist: float = sqrt(SimLod.flat_distance_sq(pos, sync_center)) + 4.0
		if dist > max_dist:
			max_dist = dist
	return {
		"anchor_cell": anchor_cell,
		"center": sync_center,
		"radius": max_dist,
	}


static func compute_nav_sync_radius(grid: BaseGridLogic) -> float:
	return float(compute_nav_sync_bounds(grid)["radius"])


static func export_nav_edges(grid: BaseGridLogic, level: int = 0, anchor_cell: Vector2i = Vector2i.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid_var: Variant in grid.structures.keys():
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		if int(rec.get("level", 0)) != level or int(rec.get("edge_axis", -1)) < 0:
			continue
		var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
		var is_door: bool = piece.is_door if piece != null else false
		var is_open: bool = bool(rec.get("is_open", false)) if is_door else false
		var is_half: bool = piece.is_half_wall if piece != null else false
		var blocks_z: bool = (piece.blocks_mutants and not is_open) if piece != null else true
		out.append({
			"structure_id": rec["id"],
			"piece_id": rec["piece_id"],
			"canon_cell": (rec["cell"] as Vector2i) - anchor_cell,
			"edge_axis": int(rec["edge_axis"]),
			"level": level,
			"height_m": piece.height_m if piece != null else 2.0,
			"hp": float(rec["hp"]),
			"max_hp": float(rec["max_hp"]),
			"allows_vision_and_shot": piece.allows_vision_and_shot if piece != null else false,
			"is_door": is_door,
			"is_open": is_open,
			"is_half_wall": is_half,
			"blocks_mutants": blocks_z,
			"allow_stacking": blocks_z and not is_door and not is_half,
			"climb_wear_per_cross": piece.climb_wear_per_cross if piece != null else 0.0,
		})
	return out


static func export_nav_cells(grid: BaseGridLogic, level: int = 0, anchor_cell: Vector2i = Vector2i.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid_var: Variant in grid.structures.keys():
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		if int(rec.get("level", 0)) != level or int(rec.get("edge_axis", -1)) >= 0:
			continue
		var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
		if piece == null or not piece.is_pit:
			continue
		var exhausted: bool = grid.is_pit_exhausted(rec)
		out.append({
			"structure_id": rec["id"],
			"cell": (rec["cell"] as Vector2i) - anchor_cell,
			"level": level,
			"exhausted": exhausted,
			"extra_cost": (piece.pit_trap_sec * 0.5) if not exhausted else 0.0,
		})
	return out
