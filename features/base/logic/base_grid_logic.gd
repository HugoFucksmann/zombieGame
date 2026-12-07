class_name BaseGridLogic
extends RefCounted

## Estado y lógica pura de la grilla de construcción de la base (sin nodos de escena).
## Administra ocupación (cell + level), colocación, puertas, daño, reparación, demolición y persistencia.

var config: BaseConfigData
var pieces: Dictionary = {} # StringName (piece_id) -> BasePieceData
var base_center: Vector3 = Vector3.ZERO
var id_gen: IdGenerator = IdGenerator.new()
var structures: Dictionary = {} # StringName (structure_id) -> Dictionary
var occupied_cells: Dictionary = {} # String ("cx,cz,lvl") -> StringName (structure_id)
var has_seeded_starter: bool = false


func _init(
	p_config: BaseConfigData = null,
	p_pieces: Dictionary = {},
	p_base_center: Vector3 = Vector3.ZERO
) -> void:
	config = p_config if p_config != null else GameDataCatalog.load_base_config()
	pieces = p_pieces.duplicate() if not p_pieces.is_empty() else GameDataCatalog.load_base_piece_map()
	base_center = p_base_center


static func cell_key(cell: Vector2i, level: int) -> String:
	return "%d,%d,%d" % [cell.x, cell.y, level]


func get_piece(piece_id: StringName) -> BasePieceData:
	return pieces.get(piece_id, null) as BasePieceData


func world_to_cell(world_pos: Vector3) -> Dictionary:
	return BasePlacementRulesLogic.snap_aim_point_to_cell(world_pos, base_center, config)


func cell_to_world(cell: Vector2i, level: int) -> Vector3:
	return BasePlacementRulesLogic.cell_to_world(cell, level, base_center, config)


func is_within_build_radius(cell: Vector2i) -> bool:
	var pos: Vector3 = cell_to_world(cell, 0)
	var radius: float = maxf(1.0, config.build_radius_m)
	return SimLod.flat_distance_sq(pos, base_center) <= radius * radius + 0.001


func can_place(
	piece_id: StringName,
	cell: Vector2i,
	level: int,
	unlocked_blueprints: Array = []
) -> Dictionary:
	var piece: BasePieceData = get_piece(piece_id)
	if piece == null:
		return {"ok": false, "reason": "Pieza desconocida"}
	if not BasePlacementRulesLogic.is_blueprint_unlocked(piece, unlocked_blueprints):
		return {"ok": false, "reason": "Plano bloqueado"}
	if level < 0 or level > config.max_level:
		return {"ok": false, "reason": "Nivel fuera de rango (0..%d)" % config.max_level}
	if not is_within_build_radius(cell):
		return {"ok": false, "reason": "Fuera del perímetro de construcción"}
	if occupied_cells.has(cell_key(cell, level)):
		return {"ok": false, "reason": "Celda ya ocupada"}
	return {"ok": true, "reason": ""}


func place_structure(
	piece_id: StringName,
	cell: Vector2i,
	level: int,
	rot_steps: int = 0,
	custom_id: StringName = &"",
	unlocked_blueprints: Array = []
) -> Dictionary:
	var check: Dictionary = can_place(piece_id, cell, level, unlocked_blueprints)
	if not bool(check["ok"]):
		return {}

	var sid: StringName = custom_id if custom_id != &"" else id_gen.next_id(&"bstr")
	if structures.has(sid):
		return {}

	var piece: BasePieceData = get_piece(piece_id)
	var record: Dictionary = {
		"id": sid,
		"piece_id": piece_id,
		"cell": cell,
		"level": level,
		"rot_steps": BasePlacementRulesLogic.normalize_rot_steps(rot_steps),
		"hp": piece.max_hp,
		"max_hp": piece.max_hp,
		"is_open": false,
	}
	structures[sid] = record
	occupied_cells[cell_key(cell, level)] = sid
	return record.duplicate(true)


func get_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {}
	return (structures[structure_id] as Dictionary).duplicate(true)


func get_structure_at(cell: Vector2i, level: int) -> Dictionary:
	var key: String = cell_key(cell, level)
	if not occupied_cells.has(key):
		return {}
	return get_structure(occupied_cells[key] as StringName)


func toggle_door(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "is_open": false, "record": {}}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec["piece_id"] as StringName)
	if piece == null or not piece.is_door:
		return {"valid": false, "is_open": false, "record": {}}
	var next_open: bool = not bool(rec["is_open"])
	rec["is_open"] = next_open
	return {
		"valid": true,
		"is_open": next_open,
		"record": rec.duplicate(true),
	}


func apply_damage(structure_id: StringName, amount: float) -> Dictionary:
	if not structures.has(structure_id) or amount <= 0.0:
		return {
			"valid": false,
			"damage_applied": 0.0,
			"destroyed": false,
			"hp": 0.0,
			"max_hp": 0.0,
			"record": {},
		}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var prev_hp: float = float(rec["hp"])
	var max_hp: float = float(rec["max_hp"])
	var next_hp: float = maxf(0.0, prev_hp - amount)
	var applied: float = prev_hp - next_hp
	rec["hp"] = next_hp
	var destroyed: bool = next_hp <= 0.0
	var snapshot: Dictionary = rec.duplicate(true)
	if destroyed:
		occupied_cells.erase(cell_key(rec["cell"] as Vector2i, int(rec["level"])))
		structures.erase(structure_id)
	return {
		"valid": true,
		"damage_applied": applied,
		"destroyed": destroyed,
		"hp": next_hp,
		"max_hp": max_hp,
		"record": snapshot,
	}


func compute_repair_cost(structure_id: StringName) -> int:
	if not structures.has(structure_id):
		return 0
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec["piece_id"] as StringName)
	if piece == null or piece.scrap_cost <= 0:
		return 0
	var cur_hp: float = float(rec["hp"])
	var max_hp: float = maxf(1.0, float(rec["max_hp"]))
	var missing_ratio: float = clampf((max_hp - cur_hp) / max_hp, 0.0, 1.0)
	if missing_ratio <= 0.001:
		return 0
	return maxi(1, int(ceilf(float(piece.scrap_cost) * config.repair_cost_ratio * missing_ratio)))


func repair_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "repaired": false, "hp": 0.0, "max_hp": 0.0, "record": {}}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var cur_hp: float = float(rec["hp"])
	var max_hp: float = float(rec["max_hp"])
	if cur_hp >= max_hp - 0.001:
		return {"valid": true, "repaired": false, "hp": cur_hp, "max_hp": max_hp, "record": rec.duplicate(true)}
	rec["hp"] = max_hp
	return {
		"valid": true,
		"repaired": true,
		"hp": max_hp,
		"max_hp": max_hp,
		"record": rec.duplicate(true),
	}


func compute_demolish_refund(structure_id: StringName) -> int:
	if not structures.has(structure_id):
		return 0
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec["piece_id"] as StringName)
	if piece == null or piece.scrap_cost <= 0:
		return 0
	var hp_ratio: float = clampf(float(rec["hp"]) / maxf(1.0, float(rec["max_hp"])), 0.0, 1.0)
	return maxi(1, int(floorf(float(piece.scrap_cost) * config.demolish_refund_ratio * hp_ratio)))


func remove_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "refund": 0, "record": {}}
	var refund: int = compute_demolish_refund(structure_id)
	var rec: Dictionary = (structures[structure_id] as Dictionary).duplicate(true)
	occupied_cells.erase(cell_key(rec["cell"] as Vector2i, int(rec["level"])))
	structures.erase(structure_id)
	return {
		"valid": true,
		"refund": refund,
		"record": rec,
	}


func seed_starter_outpost(force: bool = false) -> Array[Dictionary]:
	if not force and (has_seeded_starter or not structures.is_empty()):
		return []
	has_seeded_starter = true
	var blueprint: Array[Dictionary] = [
		{"piece_id": &"base_wall", "cell": Vector2i(-2, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_wall", "cell": Vector2i(-1, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_door", "cell": Vector2i(0, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_wall", "cell": Vector2i(1, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_wall", "cell": Vector2i(2, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_ramp", "cell": Vector2i(2, -5), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_spikes", "cell": Vector2i(-1, -7), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_spikes", "cell": Vector2i(1, -7), "level": 0, "rot_steps": 0},
	]
	var created: Array[Dictionary] = []
	for spec: Dictionary in blueprint:
		var placed: Dictionary = place_structure(
			spec["piece_id"] as StringName,
			spec["cell"] as Vector2i,
			int(spec["level"]),
			int(spec["rot_steps"])
		)
		if not placed.is_empty():
			created.append(placed)
	return created


func clear() -> void:
	structures.clear()
	occupied_cells.clear()
	id_gen.reset()
	has_seeded_starter = false


func to_dict() -> Dictionary:
	var sorted_ids: Array = structures.keys()
	sorted_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b)
	)
	var rows: Array[Dictionary] = []
	for sid_var: Variant in sorted_ids:
		var rec: Dictionary = structures[sid_var] as Dictionary
		var cell: Vector2i = rec["cell"] as Vector2i
		rows.append({
			"id": str(rec["id"]),
			"piece_id": str(rec["piece_id"]),
			"cx": cell.x,
			"cz": cell.y,
			"level": int(rec["level"]),
			"rot_steps": int(rec["rot_steps"]),
			"hp": float(rec["hp"]),
			"max_hp": float(rec["max_hp"]),
			"is_open": bool(rec["is_open"]),
		})
	return {
		"id_counters": id_gen.export_counters(),
		"base_center": [base_center.x, base_center.y, base_center.z],
		"has_seeded_starter": has_seeded_starter,
		"structures": rows,
	}


func from_dict(data: Dictionary) -> void:
	clear()
	if data.is_empty():
		return

	var counters: Variant = data.get("id_counters", {})
	if counters is Dictionary:
		id_gen.import_counters(counters as Dictionary)

	var bc: Variant = data.get("base_center", [0.0, 0.0, 0.0])
	if bc is Array and (bc as Array).size() >= 3:
		var arr := bc as Array
		base_center = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	elif bc is Vector3:
		base_center = bc as Vector3

	has_seeded_starter = bool(data.get("has_seeded_starter", false))

	var rows: Variant = data.get("structures", [])
	if not (rows is Array):
		return
	for row_var: Variant in rows as Array:
		if not (row_var is Dictionary):
			continue
		var row := row_var as Dictionary
		var sid := StringName(str(row.get("id", "")))
		var piece_id := StringName(str(row.get("piece_id", "")))
		var piece: BasePieceData = get_piece(piece_id)
		if sid == &"" or piece == null:
			continue
		var cell := Vector2i(int(row.get("cx", 0)), int(row.get("cz", 0)))
		var level: int = clampi(int(row.get("level", 0)), 0, config.max_level)
		var max_hp: float = maxf(1.0, float(row.get("max_hp", piece.max_hp)))
		var hp: float = clampf(float(row.get("hp", max_hp)), 0.0, max_hp)
		if hp <= 0.0:
			continue
		var rec: Dictionary = {
			"id": sid,
			"piece_id": piece_id,
			"cell": cell,
			"level": level,
			"rot_steps": BasePlacementRulesLogic.normalize_rot_steps(int(row.get("rot_steps", 0))),
			"hp": hp,
			"max_hp": max_hp,
			"is_open": bool(row.get("is_open", false)) if piece.is_door else false,
		}
		structures[sid] = rec
		occupied_cells[cell_key(cell, level)] = sid
