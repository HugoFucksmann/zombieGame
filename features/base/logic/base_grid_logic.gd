class_name BaseGridLogic
extends RefCounted

## Estado y lógica pura de la grilla de construcción de la base (sin nodos de escena).
## Soporta grilla de 2.0 m con ocupación separada por Celda (trampas/fosos) y Borde/Arista (muros/medios muros/rejas/puertas),
## economía dual (chatarra + aleación), validación única de comandos y serialización.

var config: BaseConfigData
var pieces: Dictionary = {} # StringName (piece_id) -> BasePieceData
var base_center: Vector3 = Vector3.ZERO
var id_gen: IdGenerator = IdGenerator.new()
var structures: Dictionary = {} # StringName (structure_id) -> Dictionary
var debris: Dictionary = {} # StringName (debris_id) -> Dictionary
var occupied_cells: Dictionary = {} # String ("cx,cz,lvl") -> StringName (structure_id)
var occupied_edges: Dictionary = {} # String ("ex,ez,axis,lvl") -> StringName (structure_id)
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


static func edge_key(canon_cell: Vector2i, edge_axis: int, level: int) -> String:
	return "%d,%d,%d,%d" % [canon_cell.x, canon_cell.y, edge_axis, level]


static func format_material_pair(scrap: int, alloy: int) -> String:
	if alloy > 0 and scrap > 0:
		return "%d ch. + %d al." % [scrap, alloy]
	if alloy > 0:
		return "%d al." % alloy
	return "%d ch." % scrap


func get_piece(piece_id: StringName) -> BasePieceData:
	return pieces.get(piece_id, null) as BasePieceData


func cell_to_world(cell: Vector2i, level: int) -> Vector3:
	return BasePlacementRulesLogic.cell_to_world(cell, level, base_center, config)


func get_structure_world_pos(rec: Dictionary) -> Vector3:
	if rec.is_empty():
		return base_center
	var cell: Vector2i = rec.get("cell", Vector2i.ZERO) as Vector2i
	var level: int = int(rec.get("level", 0))
	var axis: int = int(rec.get("edge_axis", -1))
	if axis >= 0:
		return BasePlacementRulesLogic.edge_to_world(cell, axis, level, base_center, config)
	return BasePlacementRulesLogic.cell_to_world(cell, level, base_center, config)


func is_within_build_radius(world_pos: Vector3) -> bool:
	if config == null or not config.enforce_build_radius or config.build_radius_m <= 0.0:
		return true
	var radius: float = maxf(1.0, config.build_radius_m)
	return SimLod.flat_distance_sq(world_pos, base_center) <= radius * radius + 0.001


func compute_nav_sync_anchor_cell() -> Vector2i:
	if structures.is_empty():
		return Vector2i.ZERO
	var min_cx: int = 2147483647
	var max_cx: int = -2147483648
	var min_cz: int = 2147483647
	var max_cz: int = -2147483648
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		var c: Vector2i = rec.get("cell", Vector2i.ZERO) as Vector2i
		min_cx = mini(min_cx, c.x)
		max_cx = maxi(max_cx, c.x)
		min_cz = mini(min_cz, c.y)
		max_cz = maxi(max_cz, c.y)
	if absi(min_cx) <= 18 and absi(max_cx) <= 18 and absi(min_cz) <= 18 and absi(max_cz) <= 18:
		return Vector2i.ZERO
	return Vector2i(int(roundf(float(min_cx + max_cx) * 0.5)), int(roundf(float(min_cz + max_cz) * 0.5)))


func compute_nav_sync_bounds() -> Dictionary:
	var anchor_cell: Vector2i = compute_nav_sync_anchor_cell()
	var sync_center: Vector3 = cell_to_world(anchor_cell, 0)
	var max_dist: float = config.build_radius_m if config != null else 26.0
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		var pos: Vector3 = get_structure_world_pos(rec)
		var dist: float = sqrt(SimLod.flat_distance_sq(pos, sync_center)) + 4.0
		if dist > max_dist:
			max_dist = dist
	return {
		"anchor_cell": anchor_cell,
		"center": sync_center,
		"radius": max_dist,
	}


func compute_nav_sync_radius() -> float:
	return float(compute_nav_sync_bounds()["radius"])


func count_structures_by_piece(piece_id: StringName) -> int:
	var total: int = 0
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		if rec.get("piece_id", &"") == piece_id:
			total += 1
	return total


func find_structure_ids_by_piece(piece_id: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		if rec.get("piece_id", &"") == piece_id:
			ids.append(sid_var as StringName)
	return ids


func can_place(
	piece_id: StringName,
	cell: Vector2i,
	level: int,
	unlocked_blueprints: Array = [],
	rot_steps: int = 0
) -> Dictionary:
	var piece: BasePieceData = get_piece(piece_id)
	if piece == null:
		return {"ok": false, "reason": "Pieza desconocida"}
	if not BasePlacementRulesLogic.is_blueprint_unlocked(piece, unlocked_blueprints):
		return {"ok": false, "reason": "Plano bloqueado"}
	if piece.max_placed_count > 0 and count_structures_by_piece(piece_id) >= piece.max_placed_count:
		return {"ok": false, "reason": "Solo se puede colocar %d" % piece.max_placed_count}
	if level < 0 or level > config.max_level:
		var lvl_reason: String = (
			"Solo se puede construir al nivel del suelo"
			if config.max_level == 0
			else "Nivel fuera de rango (0..%d)" % config.max_level
		)
		return {"ok": false, "reason": lvl_reason}
	if structures.size() >= maxi(1, config.max_structure_count):
		return {"ok": false, "reason": "Límite técnico de piezas alcanzado (%d)" % config.max_structure_count}

	if piece.is_edge_piece():
		var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
		var canon_cell: Vector2i = norm["canon_cell"] as Vector2i
		var edge_axis: int = int(norm["edge_axis"])
		var world_pos: Vector3 = BasePlacementRulesLogic.edge_to_world(canon_cell, edge_axis, level, base_center, config)
		if not is_within_build_radius(world_pos):
			return {"ok": false, "reason": "Fuera del perímetro de construcción"}
		if occupied_edges.has(edge_key(canon_cell, edge_axis, level)):
			return {"ok": false, "reason": "Borde ya ocupado"}
	else:
		var world_pos: Vector3 = cell_to_world(cell, level)
		if not is_within_build_radius(world_pos):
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
	var check: Dictionary = can_place(piece_id, cell, level, unlocked_blueprints, rot_steps)
	if not bool(check["ok"]):
		return {}

	var sid: StringName = custom_id if custom_id != &"" else id_gen.next_id(&"bstr")
	if structures.has(sid):
		return {}

	var piece: BasePieceData = get_piece(piece_id)
	var stored_cell: Vector2i = cell
	var edge_axis: int = -1
	var stored_rot: int = BasePlacementRulesLogic.normalize_rot_steps(rot_steps)
	var slot_type: int = piece.placement_slot

	if piece.is_edge_piece():
		var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
		stored_cell = norm["canon_cell"] as Vector2i
		edge_axis = int(norm["edge_axis"])
		stored_rot = int(norm["rot_steps"])

	_clear_debris_at_slot(stored_cell, edge_axis, level)

	var record: Dictionary = {
		"id": sid,
		"piece_id": piece_id,
		"slot_type": slot_type,
		"cell": stored_cell,
		"edge_axis": edge_axis,
		"level": level,
		"rot_steps": stored_rot,
		"hp": piece.max_hp,
		"max_hp": piece.max_hp,
		"is_open": false,
		"pit_falls": 0,
		"pit_max_falls": piece.pit_max_falls if piece.is_pit else 0,
		"scaffold_occupants": [],
	}
	structures[sid] = record
	if edge_axis >= 0:
		occupied_edges[edge_key(stored_cell, edge_axis, level)] = sid
	else:
		occupied_cells[cell_key(stored_cell, level)] = sid
	return record.duplicate(true)


func get_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {}
	return (structures[structure_id] as Dictionary).duplicate(true)


func get_structure_at(cell: Vector2i, level: int) -> Dictionary:
	var key: String = cell_key(cell, level)
	if occupied_cells.has(key):
		return get_structure(occupied_cells[key] as StringName)
	return {}


func get_edge_structure_at(cell: Vector2i, rot_steps: int, level: int) -> Dictionary:
	var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
	var key: String = edge_key(norm["canon_cell"] as Vector2i, int(norm["edge_axis"]), level)
	if occupied_edges.has(key):
		return get_structure(occupied_edges[key] as StringName)
	return {}


func find_nearest_edge_structure(world_pos: Vector3, level: int, max_dist_m: float = 0.55) -> Dictionary:
	var best_rec: Dictionary = {}
	var best_sq: float = max_dist_m * max_dist_m
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		if int(rec.get("edge_axis", -1)) < 0 or int(rec.get("level", 0)) != level:
			continue
		var edge_pos: Vector3 = get_structure_world_pos(rec)
		var d_sq: float = SimLod.flat_distance_sq(world_pos, edge_pos)
		if d_sq <= best_sq:
			best_sq = d_sq
			best_rec = rec
	return best_rec.duplicate(true) if not best_rec.is_empty() else {}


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
	var piece_dmg: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
	if piece_dmg != null and piece_dmg.indestructible:
		return {
			"valid": false,
			"indestructible": true,
			"damage_applied": 0.0,
			"destroyed": false,
			"hp": float(rec["hp"]),
			"max_hp": float(rec["max_hp"]),
			"record": rec.duplicate(true),
		}
	var prev_hp: float = float(rec["hp"])
	var max_hp: float = float(rec["max_hp"])
	var next_hp: float = maxf(0.0, prev_hp - amount)
	var applied: float = prev_hp - next_hp
	rec["hp"] = next_hp
	var destroyed: bool = next_hp <= 0.0
	var snapshot: Dictionary = rec.duplicate(true)
	var debris_rec: Dictionary = {}
	if destroyed:
		_erase_occupancy(rec)
		structures.erase(structure_id)
		var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
		if piece != null and (piece.scrap_cost > 0 or piece.advanced_cost > 0):
			debris_rec = _spawn_debris_for_record(snapshot, piece)
	return {
		"valid": true,
		"damage_applied": applied,
		"destroyed": destroyed,
		"hp": next_hp,
		"max_hp": max_hp,
		"record": snapshot,
		"debris_record": debris_rec,
	}


func is_pit_exhausted(rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
	if piece == null or not piece.is_pit:
		return false
	var max_f: int = maxi(1, int(rec.get("pit_max_falls", piece.pit_max_falls)))
	return int(rec.get("pit_falls", 0)) >= max_f


func record_pit_fall(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "exhausted": false, "pit_falls": 0, "pit_max_falls": 0}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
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


func has_scaffold(structure_id: StringName) -> bool:
	if not structures.has(structure_id):
		return false
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
	return piece != null and piece.scaffold_enabled


func get_scaffold_occupants(structure_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if not structures.has(structure_id):
		return out
	var rec: Dictionary = structures[structure_id] as Dictionary
	var raw_occ: Variant = rec.get("scaffold_occupants", [])
	if raw_occ is Array:
		for v: Variant in raw_occ as Array:
			var aid := StringName(str(v))
			if aid != &"":
				out.append(aid)
	return out


func can_enter_scaffold(structure_id: StringName, actor_id: StringName) -> bool:
	if not has_scaffold(structure_id) or actor_id == &"":
		return false
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
	var cap: int = maxi(1, piece.scaffold_capacity if piece != null else 2)
	var occ: Array[StringName] = get_scaffold_occupants(structure_id)
	return occ.has(actor_id) or occ.size() < cap


func add_scaffold_occupant(structure_id: StringName, actor_id: StringName) -> bool:
	if not can_enter_scaffold(structure_id, actor_id):
		return false
	var rec: Dictionary = structures[structure_id] as Dictionary
	var occ: Array = rec.get("scaffold_occupants", []) as Array
	if not occ.has(actor_id):
		occ.append(actor_id)
		rec["scaffold_occupants"] = occ
	return true


func remove_scaffold_occupant(structure_id: StringName, actor_id: StringName) -> bool:
	if not structures.has(structure_id) or actor_id == &"":
		return false
	var rec: Dictionary = structures[structure_id] as Dictionary
	var occ: Array = rec.get("scaffold_occupants", []) as Array
	if occ.has(actor_id):
		occ.erase(actor_id)
		rec["scaffold_occupants"] = occ
		return true
	return false


func compute_repair_costs(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec["piece_id"] as StringName)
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
	var scrap_c: int = maxi(1, int(ceilf(float(piece.scrap_cost) * config.repair_cost_ratio * missing_ratio))) if piece.scrap_cost > 0 else 0
	var alloy_c: int = maxi(1, int(ceilf(float(piece.advanced_cost) * config.repair_cost_ratio * missing_ratio))) if piece.advanced_cost > 0 else 0
	return {"scrap": scrap_c, "alloy": alloy_c}


func compute_repair_cost(structure_id: StringName) -> int:
	return int(compute_repair_costs(structure_id)["scrap"])


func repair_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "repaired": false, "hp": 0.0, "max_hp": 0.0, "record": {}}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var cur_hp: float = float(rec["hp"])
	var max_hp: float = float(rec["max_hp"])
	var has_falls: bool = int(rec.get("pit_falls", 0)) > 0
	if cur_hp >= max_hp - 0.001 and not has_falls:
		return {"valid": true, "repaired": false, "hp": cur_hp, "max_hp": max_hp, "record": rec.duplicate(true)}
	rec["hp"] = max_hp
	rec["pit_falls"] = 0
	return {
		"valid": true,
		"repaired": true,
		"hp": max_hp,
		"max_hp": max_hp,
		"record": rec.duplicate(true),
	}


func compute_demolish_refunds(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id) or config == null:
		return {"scrap": 0, "alloy": 0}
	var ratio: float = clampf(config.demolish_refund_ratio, 0.0, 1.0)
	if ratio <= 0.0:
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = structures[structure_id] as Dictionary
	var piece: BasePieceData = get_piece(rec["piece_id"] as StringName)
	if piece == null or (piece.scrap_cost <= 0 and piece.advanced_cost <= 0):
		return {"scrap": 0, "alloy": 0}
	var hp_ratio: float = clampf(float(rec["hp"]) / maxf(1.0, float(rec["max_hp"])), 0.0, 1.0)
	var scrap_r: int = int(floorf(float(piece.scrap_cost) * ratio * hp_ratio + 0.0001)) if piece.scrap_cost > 0 else 0
	var alloy_r: int = int(floorf(float(piece.advanced_cost) * ratio * hp_ratio + 0.0001)) if piece.advanced_cost > 0 else 0
	return {"scrap": scrap_r, "alloy": alloy_r}


func compute_demolish_refund(structure_id: StringName) -> int:
	return int(compute_demolish_refunds(structure_id)["scrap"])


func remove_structure(structure_id: StringName) -> Dictionary:
	if not structures.has(structure_id):
		return {"valid": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
	var refunds: Dictionary = compute_demolish_refunds(structure_id)
	var rec: Dictionary = (structures[structure_id] as Dictionary).duplicate(true)
	_erase_occupancy(rec)
	structures.erase(structure_id)
	return {
		"valid": true,
		"refund": int(refunds["scrap"]),
		"refunds": refunds,
		"record": rec,
	}


func get_debris(debris_id: StringName) -> Dictionary:
	if not debris.has(debris_id):
		return {}
	return (debris[debris_id] as Dictionary).duplicate(true)


func compute_debris_refunds(debris_id: StringName) -> Dictionary:
	if not debris.has(debris_id) or config == null or config.debris_refund_ratio <= 0.0:
		return {"scrap": 0, "alloy": 0}
	var rec: Dictionary = debris[debris_id] as Dictionary
	return {
		"scrap": int(rec.get("refund_scrap", 0)),
		"alloy": int(rec.get("refund_alloy", 0)),
	}


func salvage_debris(debris_id: StringName) -> Dictionary:
	if not debris.has(debris_id):
		return {"valid": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
	var rec: Dictionary = (debris[debris_id] as Dictionary).duplicate(true)
	var refunds: Dictionary = compute_debris_refunds(debris_id)
	debris.erase(debris_id)
	return {
		"valid": true,
		"refund": int(refunds["scrap"]),
		"refunds": refunds,
		"record": rec,
	}


func find_nearest_debris(world_pos: Vector3, level: int, max_dist_m: float = 1.15) -> Dictionary:
	var best_rec: Dictionary = {}
	var best_sq: float = max_dist_m * max_dist_m
	for did_var: Variant in debris.keys():
		var rec: Dictionary = debris[did_var] as Dictionary
		if int(rec.get("level", 0)) != level:
			continue
		var dpos: Vector3 = get_structure_world_pos(rec)
		var d_sq: float = SimLod.flat_distance_sq(world_pos, dpos)
		if d_sq <= best_sq:
			best_sq = d_sq
			best_rec = rec
	return best_rec.duplicate(true) if not best_rec.is_empty() else {}


## Valida comandos de construcción bajo autoridad única sin mutar estado todavía.
func validate_command(
	cmd: Dictionary,
	actor_positions: Array[Vector3] = [],
	unlocked_blueprints: Array = []
) -> Dictionary:
	var action := StringName(str(cmd.get("action", "")))
	match action:
		&"place":
			var piece_id := StringName(str(cmd.get("piece_id", "")))
			var cell: Vector2i = cmd.get("cell", Vector2i.ZERO) as Vector2i
			var level: int = int(cmd.get("level", 0))
			var rot_steps: int = int(cmd.get("rot_steps", 0))
			var check: Dictionary = can_place(piece_id, cell, level, unlocked_blueprints, rot_steps)
			if not bool(check["ok"]):
				return {"ok": false, "action": action, "reason": str(check["reason"])}
			var piece: BasePieceData = get_piece(piece_id)
			if BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, base_center, config, 0.45, rot_steps):
				return {"ok": false, "action": action, "reason": "No podés construir sobre un superviviente o zombi"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"costs": {"scrap": piece.scrap_cost, "alloy": piece.advanced_cost},
			}
		&"repair":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not structures.has(sid):
				return {"ok": false, "action": action, "reason": "Estructura no encontrada"}
			var costs: Dictionary = compute_repair_costs(sid)
			if int(costs["scrap"]) <= 0 and int(costs["alloy"]) <= 0:
				return {"ok": false, "action": action, "reason": "No necesita reparación"}
			return {"ok": true, "action": action, "reason": "", "costs": costs}
		&"demolish":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not structures.has(sid):
				return {"ok": false, "action": action, "reason": "Estructura no encontrada"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"refunds": compute_demolish_refunds(sid),
			}
		&"toggle_door":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not structures.has(sid):
				return {"ok": false, "action": action, "reason": "Puerta no encontrada"}
			var rec: Dictionary = structures[sid] as Dictionary
			var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
			if piece == null or not piece.is_door:
				return {"ok": false, "action": action, "reason": "La pieza no es una puerta"}
			return {"ok": true, "action": action, "reason": ""}
		&"salvage_debris":
			var did := StringName(str(cmd.get("debris_id", "")))
			if did == &"" or not debris.has(did):
				return {"ok": false, "action": action, "reason": "Escombro no encontrado"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"refunds": compute_debris_refunds(did),
			}
		_:
			return {"ok": false, "action": action, "reason": "Comando de construcción desconocido"}


func seed_starter_outpost(force: bool = false) -> Array[Dictionary]:
	if not force and (has_seeded_starter or not structures.is_empty()):
		return []
	has_seeded_starter = true
	var blueprint: Array[Dictionary] = [
		{"piece_id": &"base_wall", "cell": Vector2i(-2, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_half_wall", "cell": Vector2i(-1, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_door", "cell": Vector2i(0, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_fence", "cell": Vector2i(1, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_wall", "cell": Vector2i(2, -6), "level": 0, "rot_steps": 0},
		{"piece_id": &"base_half_wall", "cell": Vector2i(3, -6), "level": 0, "rot_steps": 0},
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


func export_nav_edges(level: int = 0, anchor_cell: Vector2i = Vector2i.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		if int(rec.get("level", 0)) != level or int(rec.get("edge_axis", -1)) < 0:
			continue
		var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
		var is_door: bool = piece.is_door if piece != null else false
		var is_open: bool = bool(rec.get("is_open", false)) if is_door else false
		var is_half: bool = piece.is_half_wall if piece != null else false
		var blocks_z: bool = (piece.blocks_zombies and not is_open) if piece != null else true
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
			"blocks_zombies": blocks_z,
			"allow_stacking": blocks_z and not is_door and not is_half,
			"climb_wear_per_cross": piece.climb_wear_per_cross if piece != null else 0.0,
		})
	return out


func export_nav_cells(level: int = 0, anchor_cell: Vector2i = Vector2i.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid_var: Variant in structures.keys():
		var rec: Dictionary = structures[sid_var] as Dictionary
		if int(rec.get("level", 0)) != level or int(rec.get("edge_axis", -1)) >= 0:
			continue
		var piece: BasePieceData = get_piece(rec.get("piece_id", &"") as StringName)
		if piece == null or not piece.is_pit:
			continue
		var exhausted: bool = is_pit_exhausted(rec)
		out.append({
			"structure_id": rec["id"],
			"cell": (rec["cell"] as Vector2i) - anchor_cell,
			"level": level,
			"exhausted": exhausted,
			"extra_cost": (piece.pit_trap_sec * 0.5) if not exhausted else 0.0,
		})
	return out


func clear() -> void:
	structures.clear()
	debris.clear()
	occupied_cells.clear()
	occupied_edges.clear()
	id_gen.reset()
	base_center = Vector3.ZERO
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
	var deb_ids: Array = debris.keys()
	deb_ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(a) < str(b)
	)
	var deb_rows: Array[Dictionary] = []
	for did_var: Variant in deb_ids:
		var drec: Dictionary = debris[did_var] as Dictionary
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
		"id_counters": id_gen.export_counters(),
		"base_center": [base_center.x, base_center.y, base_center.z],
		"has_seeded_starter": has_seeded_starter,
		"structures": rows,
		"debris": deb_rows,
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
	if rows is Array:
		for row_var: Variant in rows as Array:
			if not (row_var is Dictionary):
				continue
			var row := row_var as Dictionary
			var sid := StringName(str(row.get("id", "")))
			var piece_id := StringName(str(row.get("piece_id", "")))
			var piece: BasePieceData = get_piece(piece_id)
			if sid == &"" or piece == null:
				continue
			var raw_cell := Vector2i(int(row.get("cx", 0)), int(row.get("cz", 0)))
			var raw_rot: int = BasePlacementRulesLogic.normalize_rot_steps(int(row.get("rot_steps", 0)))
			var level: int = clampi(int(row.get("level", 0)), 0, config.max_level)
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
			structures[sid] = rec
			if edge_axis >= 0:
				occupied_edges[edge_key(cell, edge_axis, level)] = sid
			else:
				occupied_cells[cell_key(cell, level)] = sid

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
			debris[did] = {
				"id": did,
				"piece_id": dpiece,
				"slot_type": int(drow.get("slot_type", 0)),
				"cell": Vector2i(int(drow.get("cx", 0)), int(drow.get("cz", 0))),
				"edge_axis": int(drow.get("edge_axis", -1)),
				"level": clampi(int(drow.get("level", 0)), 0, config.max_level),
				"rot_steps": BasePlacementRulesLogic.normalize_rot_steps(int(drow.get("rot_steps", 0))),
				"refund_scrap": maxi(0, int(drow.get("refund_scrap", 0))),
				"refund_alloy": maxi(0, int(drow.get("refund_alloy", 0))),
			}


func _spawn_debris_for_record(rec: Dictionary, piece: BasePieceData) -> Dictionary:
	var did: StringName = id_gen.next_id(&"bdeb")
	var ratio: float = clampf(config.debris_refund_ratio, 0.0, 0.5) if config != null else 0.0
	var r_scrap: int = 0
	var r_alloy: int = 0
	if ratio > 0.0:
		r_scrap = maxi(1, int(floorf(float(piece.scrap_cost) * ratio))) if piece.scrap_cost > 0 else 0
		r_alloy = int(floorf(float(piece.advanced_cost) * ratio)) if piece.advanced_cost > 0 else 0
	var drec: Dictionary = {
		"id": did,
		"piece_id": rec.get("piece_id", &""),
		"slot_type": int(rec.get("slot_type", piece.placement_slot)),
		"cell": rec.get("cell", Vector2i.ZERO),
		"edge_axis": int(rec.get("edge_axis", -1)),
		"level": int(rec.get("level", 0)),
		"rot_steps": int(rec.get("rot_steps", 0)),
		"refund_scrap": r_scrap,
		"refund_alloy": r_alloy,
	}
	debris[did] = drec
	return drec.duplicate(true)


func get_debris_at_slot(cell: Vector2i, level: int, rot_steps: int = 0, is_edge: bool = false) -> Array[Dictionary]:
	var target_cell: Vector2i = cell
	var target_axis: int = -1
	if is_edge:
		var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
		target_cell = norm["canon_cell"] as Vector2i
		target_axis = int(norm["edge_axis"])
	var out: Array[Dictionary] = []
	for did_var: Variant in debris.keys():
		var drec: Dictionary = debris[did_var] as Dictionary
		if (
			int(drec.get("level", -1)) == level
			and int(drec.get("edge_axis", -1)) == target_axis
			and (drec.get("cell", Vector2i.ZERO) as Vector2i) == target_cell
		):
			out.append(drec.duplicate(true))
	return out


func restore_debris_record(drec: Dictionary) -> void:
	if drec.is_empty():
		return
	var did: StringName = drec.get("id", &"") as StringName
	if did == &"" or debris.has(did):
		return
	debris[did] = drec.duplicate(true)


func _clear_debris_at_slot(cell: Vector2i, edge_axis: int, level: int) -> void:
	for did_var: Variant in debris.keys().duplicate():
		var drec: Dictionary = debris[did_var] as Dictionary
		if (
			int(drec.get("level", -1)) == level
			and int(drec.get("edge_axis", -1)) == edge_axis
			and (drec.get("cell", Vector2i.ZERO) as Vector2i) == cell
		):
			debris.erase(did_var)


func _erase_occupancy(rec: Dictionary) -> void:
	var cell: Vector2i = rec["cell"] as Vector2i
	var level: int = int(rec["level"])
	var edge_axis: int = int(rec.get("edge_axis", -1))
	if edge_axis >= 0:
		occupied_edges.erase(edge_key(cell, edge_axis, level))
	else:
		occupied_cells.erase(cell_key(cell, level))
