class_name BaseGridSerializer
extends RefCounted

## Serialización pura de `BaseGridLogic` (`to_dict` / `from_dict`): filas ordenadas y deterministas, sin I/O.


static func to_dict(grid: BaseGridLogic) -> Dictionary:
	var sorted_ids: Array = grid.structures.keys()
	sorted_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b)
	)
	var rows: Array[Dictionary] = []
	for sid_var: Variant in sorted_ids:
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		var cell: Vector2i = rec["cell"] as Vector2i
		rows.append({
			"id": str(rec["id"]),
			"piece_id": str(rec["piece_id"]),
			"slot_type": int(rec.get("slot_type", 0)),
			"cx": cell.x,
			"cz": cell.y,
			"edge_axis": int(rec.get("edge_axis", -1)),
			"level": int(rec["level"]),
			"rot_steps": int(rec["rot_steps"]),
			"hp": float(rec["hp"]),
			"max_hp": float(rec["max_hp"]),
			"is_open": bool(rec["is_open"]),
			"pit_falls": int(rec.get("pit_falls", 0)),
			"pit_max_falls": int(rec.get("pit_max_falls", 0)),
		})
	var deb_ids: Array = grid.debris.keys()
	deb_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b)
	)
	var deb_rows: Array[Dictionary] = []
	for did_var: Variant in deb_ids:
		var drec: Dictionary = grid.debris[did_var] as Dictionary
		var dcell: Vector2i = drec["cell"] as Vector2i
		deb_rows.append({
			"id": str(drec["id"]),
			"piece_id": str(drec["piece_id"]),
			"slot_type": int(drec.get("slot_type", 0)),
			"cx": dcell.x,
			"cz": dcell.y,
			"edge_axis": int(drec.get("edge_axis", -1)),
			"level": int(drec["level"]),
			"rot_steps": int(drec["rot_steps"]),
			"refund_scrap": int(drec.get("refund_scrap", 0)),
			"refund_alloy": int(drec.get("refund_alloy", 0)),
		})
	return {
		"id_counters": grid.id_gen.export_counters(),
		"base_center": [grid.base_center.x, grid.base_center.y, grid.base_center.z],
		"has_seeded_starter": grid.has_seeded_starter,
		"structures": rows,
		"debris": deb_rows,
	}


static func from_dict(grid: BaseGridLogic, data: Dictionary) -> void:
	grid.clear()
	if data.is_empty():
		return

	var counters: Variant = data.get("id_counters", {})
	if counters is Dictionary:
		grid.id_gen.import_counters(counters as Dictionary)

	var bc: Variant = data.get("base_center", [0.0, 0.0, 0.0])
	if bc is Array and (bc as Array).size() >= 3:
		var arr := bc as Array
		grid.base_center = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	elif bc is Vector3:
		grid.base_center = bc as Vector3

	grid.has_seeded_starter = bool(data.get("has_seeded_starter", false))

	var rows: Variant = data.get("structures", [])
	if rows is Array:
		for row_var: Variant in rows as Array:
			if not (row_var is Dictionary):
				continue
			var row := row_var as Dictionary
			var sid := StringName(str(row.get("id", "")))
			var piece_id := StringName(str(row.get("piece_id", "")))
			var piece: BasePieceData = grid.get_piece(piece_id)
			if sid == &"" or piece == null:
				continue
			var raw_cell := Vector2i(int(row.get("cx", 0)), int(row.get("cz", 0)))
			var raw_rot: int = BasePlacementRulesLogic.normalize_rot_steps(int(row.get("rot_steps", 0)))
			var level: int = clampi(int(row.get("level", 0)), 0, grid.config.max_level)
			var max_hp: float = maxf(1.0, float(row.get("max_hp", piece.max_hp)))
			var hp: float = clampf(float(row.get("hp", max_hp)), 0.0, max_hp)
			if hp <= 0.0:
				continue

			var edge_axis: int = int(row.get("edge_axis", -1))
			var cell: Vector2i = raw_cell
			var rot_steps: int = raw_rot
			if piece.is_edge_piece() and edge_axis < 0:
				var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(raw_cell, raw_rot)
				cell = norm["canon_cell"] as Vector2i
				edge_axis = int(norm["edge_axis"])
				rot_steps = int(norm["rot_steps"])

			var rec: Dictionary = {
				"id": sid,
				"piece_id": piece_id,
				"slot_type": int(row.get("slot_type", piece.placement_slot)),
				"cell": cell,
				"edge_axis": edge_axis,
				"level": level,
				"rot_steps": rot_steps,
				"hp": hp,
				"max_hp": max_hp,
				"is_open": bool(row.get("is_open", false)) if piece.is_door else false,
				"pit_falls": clampi(int(row.get("pit_falls", 0)), 0, piece.pit_max_falls) if piece.is_pit else 0,
				"pit_max_falls": int(row.get("pit_max_falls", piece.pit_max_falls)) if piece.is_pit else 0,
				"scaffold_occupants": [],
			}
			grid.structures[sid] = rec
			if edge_axis >= 0:
				grid.occupied_edges[BaseGridLogic.edge_key(cell, edge_axis, level)] = sid
			else:
				grid.occupied_cells[BaseGridLogic.cell_key(cell, level)] = sid

	var deb_rows: Variant = data.get("debris", [])
	if deb_rows is Array:
		for d_var: Variant in deb_rows as Array:
			if not (d_var is Dictionary):
				continue
			var drow := d_var as Dictionary
			var did := StringName(str(drow.get("id", "")))
			if did == &"":
				continue
			var dpiece := StringName(str(drow.get("piece_id", "")))
			grid.debris[did] = {
				"id": did,
				"piece_id": dpiece,
				"slot_type": int(drow.get("slot_type", 0)),
				"cell": Vector2i(int(drow.get("cx", 0)), int(drow.get("cz", 0))),
				"edge_axis": int(drow.get("edge_axis", -1)),
				"level": clampi(int(drow.get("level", 0)), 0, grid.config.max_level),
				"rot_steps": BasePlacementRulesLogic.normalize_rot_steps(int(drow.get("rot_steps", 0))),
				"refund_scrap": maxi(0, int(drow.get("refund_scrap", 0))),
				"refund_alloy": maxi(0, int(drow.get("refund_alloy", 0))),
			}
