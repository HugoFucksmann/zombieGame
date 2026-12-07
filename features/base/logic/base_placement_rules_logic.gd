class_name BasePlacementRulesLogic
extends RefCounted

## Reglas espaciales puras de grilla, rotación, snap y solapamiento con actores.
## Convención de rotación: rot_steps=0 orienta el frente/subida hacia Norte (-Z);
## cada paso suma +90° alrededor de +Y (0=N, 1=O, 2=S, 3=E).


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


static func world_to_cell(
	world_point: Vector3,
	base_center: Vector3,
	config: BaseConfigData
) -> Vector2i:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.5)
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
	var max_lvl: int = maxi(0, config.max_level if config != null else 2)
	var raw_lvl: int = int(floorf((world_y - base_center.y + 0.15) / lvl_h))
	return clampi(raw_lvl, 0, max_lvl)


static func cell_to_world(
	cell: Vector2i,
	level: int,
	base_center: Vector3,
	config: BaseConfigData
) -> Vector3:
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.5)
	var lvl_h: float = maxf(0.1, config.level_height_m if config != null else 2.0)
	return Vector3(
		base_center.x + float(cell.x) * cell_size,
		base_center.y + float(level) * lvl_h,
		base_center.z + float(cell.y) * cell_size
	)


static func snap_aim_point_to_cell(
	world_point: Vector3,
	base_center: Vector3,
	config: BaseConfigData,
	level_override: int = -1
) -> Dictionary:
	var cell: Vector2i = world_to_cell(world_point, base_center, config)
	var max_lvl: int = maxi(0, config.max_level if config != null else 2)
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


static func would_overlap_actor(
	cell: Vector2i,
	level: int,
	piece: BasePieceData,
	actor_positions: Array[Vector3],
	base_center: Vector3,
	config: BaseConfigData,
	actor_margin_m: float = 0.45
) -> bool:
	if piece == null or not piece.blocks_movement:
		return false
	var cell_size: float = maxf(0.1, config.cell_size_m if config != null else 2.5)
	var lvl_h: float = maxf(0.1, config.level_height_m if config != null else 2.0)
	var center: Vector3 = cell_to_world(cell, level, base_center, config)
	var half_xz: float = cell_size * 0.5 + actor_margin_m
	var y_min: float = center.y - 0.15
	var y_max: float = center.y + lvl_h - 0.05

	for pos: Vector3 in actor_positions:
		if absf(pos.x - center.x) >= half_xz or absf(pos.z - center.z) >= half_xz:
			continue
		if pos.y < y_max and (pos.y + 1.65) > y_min:
			return true
	return false
