class_name BasePlacementRulesLogic
extends RefCounted

## Reglas espaciales puras de grilla (2.0 m), celdas, aristas/bordes, rotación, snap y solapamiento con actores.
## Convención de rotación: rot_steps=0 orienta el frente/borde hacia Norte (-Z);
## cada paso suma +90° alrededor de +Y (0=N, 1=O, 2=S, 3=E).
## Aristas canónicas: edge_axis=0 es borde Norte (-Z) de `canon_cell` (corre en X);
## edge_axis=1 es borde Oeste (-X) de `canon_cell` (corre en Z).

const EDGE_AXIS_X: int = 0
const EDGE_AXIS_Z: int = 1
const EDGE_HALF_THICKNESS_M: float = 0.18


static func normalize_rot_steps(rot_steps: int) -> int:
	return posmod(rot_steps, 4)


static func rot_steps_to_yaw(rot_steps: int) -> float:
	return float(normalize_rot_steps(rot_steps)) * (PI * 0.5)


static func is_blueprint_unlocked(piece: BasePieceData, unlocked_blueprints: Array = []) -> bool:
	if piece == null:
		return false
	if piece.required_blueprint_id == &"":
		return true
	for bp: Variant in unlocked_blueprints:
		if StringName(str(bp)) == piece.required_blueprint_id:
			return true
	return false


static func normalize_edge(cell: Vector2i, rot_steps: int) -> Dictionary:
	var r: int = normalize_rot_steps(rot_steps)
	match r:
		1:
			return {"canon_cell": cell, "edge_axis": EDGE_AXIS_Z, "rot_steps": 1}
		2:
			return {"canon_cell": cell + Vector2i(0, 1), "edge_axis": EDGE_AXIS_X, "rot_steps": 2}
		3:
			return {"canon_cell": cell + Vector2i(1, 0), "edge_axis": EDGE_AXIS_Z, "rot_steps": 3}
		_:
			return {"canon_cell": cell, "edge_axis": EDGE_AXIS_X, "rot_steps": 0}


static func placement_cell_for_canonical_edge(canon_cell: Vector2i, edge_axis: int, rot_steps: int) -> Vector2i:
	var r: int = normalize_rot_steps(rot_steps)
	if edge_axis == EDGE_AXIS_X:
		return canon_cell - Vector2i(0, 1) if r == 2 else canon_cell
	return canon_cell - Vector2i(1, 0) if r == 3 else canon_cell


static func world_to_cell(
	world_point: Vector3,
	base_center: Vector3,
	config: BaseConfigData
) -> Vector2i:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.0)
	var local_x: float = world_point.x - base_center.x
	var local_z: float = world_point.z - base_center.z
	return Vector2i(
		int(roundf(local_x / cell_size)),
		int(roundf(local_z / cell_size))
	)


static func world_y_to_level(
	world_y: float,
	base_center: Vector3,
	config: BaseConfigData
) -> int:
	var lvl_h: float = maxf(0.1, config.level_height_m if config != null else 2.0)
	var max_lvl: int = maxi(0, config.max_level if config != null else 0)
	var raw_lvl: int = int(floorf((world_y - base_center.y + 0.15) / lvl_h))
	return clampi(raw_lvl, 0, max_lvl)


static func cell_to_world(
	cell: Vector2i,
	level: int,
	base_center: Vector3,
	config: BaseConfigData
) -> Vector3:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.0)
	var lvl_h: float = maxf(0.1, config.level_height_m if config != null else 2.0)
	return Vector3(
		base_center.x + float(cell.x) * cell_size,
		base_center.y + float(level) * lvl_h,
		base_center.z + float(cell.y) * cell_size
	)


static func edge_to_world(
	canon_cell: Vector2i,
	edge_axis: int,
	level: int,
	base_center: Vector3,
	config: BaseConfigData
) -> Vector3:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.0)
	var center: Vector3 = cell_to_world(canon_cell, level, base_center, config)
	if edge_axis == EDGE_AXIS_X:
		return center + Vector3(0.0, 0.0, -cell_size * 0.5)
	return center + Vector3(-cell_size * 0.5, 0.0, 0.0)


static func snap_aim_point_to_cell(
	world_point: Vector3,
	base_center: Vector3,
	config: BaseConfigData,
	level_override: int = -1
) -> Dictionary:
	var cell: Vector2i = world_to_cell(world_point, base_center, config)
	var max_lvl: int = maxi(0, config.max_level if config != null else 0)
	var level: int = (
		clampi(level_override, 0, max_lvl)
		if level_override >= 0
		else world_y_to_level(world_point.y, base_center, config)
	)
	return {
		"cell": cell,
		"level": level,
		"world_pos": cell_to_world(cell, level, base_center, config),
	}


static func snap_aim_point_to_edge(
	world_point: Vector3,
	base_center: Vector3,
	config: BaseConfigData,
	rot_steps_hint: int = -1,
	level_override: int = -1,
	lock_rotation: bool = false
) -> Dictionary:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.0)
	var half_cs: float = cell_size * 0.5
	var max_lvl: int = maxi(0, config.max_level if config != null else 0)
	var level: int = (
		clampi(level_override, 0, max_lvl)
		if level_override >= 0
		else world_y_to_level(world_point.y, base_center, config)
	)

	if lock_rotation and rot_steps_hint >= 0:
		var locked_rot: int = normalize_rot_steps(rot_steps_hint)
		var locked_axis: int = EDGE_AXIS_X if (locked_rot % 2) == 0 else EDGE_AXIS_Z
		var local_x: float = world_point.x - base_center.x
		var local_z: float = world_point.z - base_center.z
		var locked_canon: Vector2i
		if locked_axis == EDGE_AXIS_X:
			locked_canon = Vector2i(
				int(roundf(local_x / cell_size)),
				int(roundf((local_z + half_cs - 0.0001) / cell_size))
			)
		else:
			locked_canon = Vector2i(
				int(roundf((local_x + half_cs - 0.0001) / cell_size)),
				int(roundf(local_z / cell_size))
			)
		var locked_place_cell: Vector2i = placement_cell_for_canonical_edge(locked_canon, locked_axis, locked_rot)
		return {
			"cell": locked_place_cell,
			"canon_cell": locked_canon,
			"edge_axis": locked_axis,
			"rot_steps": locked_rot,
			"level": level,
			"world_pos": edge_to_world(locked_canon, locked_axis, level, base_center, config),
		}

	var cell: Vector2i = world_to_cell(world_point, base_center, config)
	var center: Vector3 = cell_to_world(cell, level, base_center, config)
	var dx: float = world_point.x - center.x
	var dz: float = world_point.z - center.z

	var dists: Array[float] = [
		absf(dz + half_cs), # 0: Norte (-Z)
		absf(dx + half_cs), # 1: Oeste (-X)
		absf(dz - half_cs), # 2: Sur (+Z)
		absf(dx - half_cs), # 3: Este (+X)
	]
	var best_rot: int = 0
	var min_d: float = dists[0]
	for r: int in range(1, 4):
		if dists[r] < min_d:
			min_d = dists[r]
			best_rot = r

	var norm: Dictionary
	var eff_rot: int = best_rot
	if rot_steps_hint >= 0 and min_d > cell_size * 0.22:
		eff_rot = normalize_rot_steps(rot_steps_hint)
		norm = normalize_edge(cell, eff_rot)
	else:
		norm = normalize_edge(cell, best_rot)
		var axis: int = int(norm["edge_axis"])
		if rot_steps_hint >= 0:
			var hint_norm: int = normalize_rot_steps(rot_steps_hint)
			if (hint_norm % 2) == axis:
				eff_rot = hint_norm

	var canon_cell: Vector2i = norm["canon_cell"] as Vector2i
	var edge_axis: int = int(norm["edge_axis"])
	var place_cell: Vector2i = placement_cell_for_canonical_edge(canon_cell, edge_axis, eff_rot)
	return {
		"cell": place_cell,
		"canon_cell": canon_cell,
		"edge_axis": edge_axis,
		"rot_steps": eff_rot,
		"level": level,
		"world_pos": edge_to_world(canon_cell, edge_axis, level, base_center, config),
	}


static func would_overlap_actor(
	cell: Vector2i,
	level: int,
	piece: BasePieceData,
	actor_positions: Array[Vector3],
	base_center: Vector3,
	config: BaseConfigData,
	actor_margin_m: float = 0.45,
	rot_steps: int = 0
) -> bool:
	if piece == null or not piece.blocks_movement:
		return false
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.0)
	var lvl_h: float = maxf(0.1, config.level_height_m if config != null else 2.0)
	var piece_h: float = piece.height_m if piece.height_m > 0.0 else lvl_h

	var center: Vector3
	var half_x: float
	var half_z: float
	var yaw: float = rot_steps_to_yaw(rot_steps)
	var edge_margin: float = minf(actor_margin_m, 0.35)
	if piece.is_edge_piece():
		var norm: Dictionary = normalize_edge(cell, rot_steps)
		var canon_cell: Vector2i = norm["canon_cell"] as Vector2i
		var edge_axis: int = int(norm["edge_axis"])
		center = edge_to_world(canon_cell, edge_axis, level, base_center, config)
		if edge_axis == EDGE_AXIS_X:
			half_x = cell_size * 0.5 + edge_margin
			half_z = EDGE_HALF_THICKNESS_M + edge_margin
		else:
			half_x = EDGE_HALF_THICKNESS_M + edge_margin
			half_z = cell_size * 0.5 + edge_margin
	else:
		center = cell_to_world(cell, level, base_center, config)
		half_x = cell_size * 0.5 + actor_margin_m
		half_z = cell_size * 0.5 + actor_margin_m

	var y_min: float = center.y - 0.15
	var y_max: float = center.y + piece_h - 0.05

	for pos: Vector3 in actor_positions:
		if absf(pos.x - center.x) < half_x and absf(pos.z - center.z) < half_z:
			if pos.y < y_max and (pos.y + 1.65) > y_min:
				return true
		if piece.scaffold_enabled and piece.is_edge_piece():
			var rel: Vector3 = (pos - center).rotated(Vector3.UP, -yaw)
			var deck_y: float = center.y + piece.scaffold_deck_y
			if (
				absf(rel.x) < cell_size * 0.5 + edge_margin
				and rel.z >= 0.10
				and rel.z <= 1.55 + edge_margin
				and pos.y < (deck_y + 0.35)
				and (pos.y + 1.65) > (deck_y - 0.14)
			):
				return true
	return false
