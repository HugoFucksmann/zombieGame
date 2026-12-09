class_name BaseBuildAimLogic
extends RefCounted

## Evaluación pura de la puntería de construcción: convierte el impacto del raycast en celda/borde/rotación,
## resuelve la estructura o escombro apuntado y calcula si se puede construir (costos, planos, actores, superficie del cofre).

const MAX_AIM_DISTANCE: float = 12.0
const MIN_AIM_DISTANCE: float = 1.2
const CHEST_SURFACE_HEIGHT_TOL_M: float = 0.25
## La base nace al desplegar el cofre del alijo: hasta entonces solo se puede colocar el cofre.
const ANCHOR_REQUIRED_REASON: String = "Colocá primero el cofre del alijo para fundar la base"


static func evaluate_aim_hit(
	p_has_hit: bool,
	p_hit_pos: Vector3,
	p_hit_normal: Vector3,
	p_collider: Object,
	ray_origin: Vector3,
	ray_dir: Vector3,
	grid: BaseGridLogic,
	piece_id: StringName,
	actor_positions: Array[Vector3] = [],
	available_scrap: int = 0,
	p_unlocked_blueprints: Array = [],
	max_distance: float = MAX_AIM_DISTANCE,
	rot_steps_hint: int = -1,
	available_alloy: int = 0,
	lock_rotation: bool = false,
	p_has_required_item: bool = true,
	p_base_anchored: bool = true
) -> Dictionary:
	if grid == null:
		return {"has_target": false}

	var has_hit: bool = p_has_hit
	var hit_pos: Vector3 = p_hit_pos
	var hit_normal: Vector3 = p_hit_normal
	var collider: Object = p_collider

	if not has_hit and ray_dir.y < -0.02:
		var t: float = (grid.base_center.y - ray_origin.y) / ray_dir.y
		if t >= MIN_AIM_DISTANCE and t <= max_distance:
			has_hit = true
			hit_pos = ray_origin + ray_dir * t
			hit_normal = Vector3.UP
			collider = null

	if not has_hit:
		return {
			"has_target": false,
			"can_build": false,
			"reason": "Apunta al suelo o a una estructura dentro de la base",
			"cell": Vector2i.ZERO,
			"level": 0,
			"rot_steps": maxi(0, rot_steps_hint),
			"world_pos": Vector3.ZERO,
			"target_structure_id": &"",
			"target_record": {},
			"target_debris_id": &"",
			"target_debris_record": {},
		}

	var target_sid: StringName = resolve_target_structure_id(collider, hit_pos, grid)
	var target_rec: Dictionary = grid.get_structure(target_sid) if target_sid != &"" else {}
	var target_deb_id: StringName = &""
	var target_deb_rec: Dictionary = {}
	if target_sid == &"":
		var probe_lvl: int = BasePlacementRulesLogic.world_y_to_level(hit_pos.y + 0.05, grid.base_center, grid.config)
		target_deb_rec = grid.find_nearest_debris(hit_pos, probe_lvl, 1.15)
		target_deb_id = target_deb_rec.get("id", &"") as StringName

	var piece: BasePieceData = grid.get_piece(piece_id)
	var is_edge: bool = piece != null and piece.is_edge_piece()
	var cell: Vector2i
	var level: int
	var eff_rot: int
	var world_pos: Vector3

	if is_edge:
		var push_dist: float = (
			grid.config.cell_size_m * 0.5
			if (absf(hit_normal.y) < 0.5 and target_sid != &"" and int(target_rec.get("edge_axis", -1)) >= 0)
			else 0.12
		)
		var eff_rot_hint: int = rot_steps_hint
		if eff_rot_hint < 0 and absf(hit_normal.y) >= 0.5 and target_sid != &"" and int(target_rec.get("edge_axis", -1)) >= 0:
			eff_rot_hint = int(target_rec.get("rot_steps", -1))
		var place_point: Vector3 = hit_pos + hit_normal * push_dist
		var edge_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_edge(
			place_point, grid.base_center, grid.config, eff_rot_hint, -1, lock_rotation
		)
		cell = edge_snap["cell"] as Vector2i
		level = int(edge_snap["level"])
		eff_rot = int(edge_snap["rot_steps"])
		world_pos = edge_snap["world_pos"] as Vector3
	else:
		var place_point: Vector3 = hit_pos + hit_normal * 0.12
		var cell_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(
			place_point, grid.base_center, grid.config
		)
		cell = cell_snap["cell"] as Vector2i
		level = int(cell_snap["level"])
		eff_rot = BasePlacementRulesLogic.normalize_rot_steps(maxi(0, rot_steps_hint))
		world_pos = cell_snap["world_pos"] as Vector3

	var check: Dictionary = grid.can_place(piece_id, cell, level, p_unlocked_blueprints, eff_rot)
	var can_build: bool = bool(check["ok"])
	var reason: String = str(check["reason"])
	var surface_valid: bool = true
	var surface_reason: String = ""
	if piece != null and piece.is_chest:
		if hit_normal.y < 0.85:
			surface_valid = false
			surface_reason = "Apunta al suelo plano para colocar el cofre"
		elif absf(hit_pos.y - world_pos.y) > CHEST_SURFACE_HEIGHT_TOL_M:
			surface_valid = false
			surface_reason = "Superficie elevada o bloqueada para el cofre"

	if can_build and piece != null and not piece.is_chest and not p_base_anchored:
		can_build = false
		reason = ANCHOR_REQUIRED_REASON
	if can_build and piece != null and piece.requires_inventory_item_id != &"" and not p_has_required_item:
		can_build = false
		reason = "Necesitás llevar %s en la mochila" % piece.display_name
	if can_build and not surface_valid:
		can_build = false
		reason = surface_reason
	if can_build and BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, grid.base_center, grid.config, 0.45, eff_rot):
		can_build = false
		reason = "Bloqueado por un personaje o mutado"
	if can_build and piece != null and piece.scrap_cost > 0 and available_scrap < piece.scrap_cost:
		can_build = false
		reason = "Chatarra insuficiente (%d/%d)" % [available_scrap, piece.scrap_cost]
	if can_build and piece != null and piece.advanced_cost > 0 and available_alloy < piece.advanced_cost:
		can_build = false
		reason = "Aleación insuficiente (%d/%d)" % [available_alloy, piece.advanced_cost]

	return {
		"has_target": true,
		"can_build": can_build,
		"area_valid": surface_valid,
		"area_inspected": false,
		"reason": reason,
		"cell": cell,
		"level": level,
		"rot_steps": eff_rot,
		"world_pos": world_pos,
		"target_structure_id": target_sid,
		"target_record": target_rec,
		"target_debris_id": target_deb_id,
		"target_debris_record": target_deb_rec,
	}


static func resolve_target_structure_id(collider: Object, hit_pos: Vector3, grid: BaseGridLogic) -> StringName:
	if collider is Node:
		var col_node := collider as Node
		if col_node.has_meta(EntityTags.META_ENTITY_ID):
			var meta_id := col_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if meta_id != &"" and grid.structures.has(meta_id):
				return meta_id
		if col_node.has_meta(EntityTags.META_STRUCTURE_REF):
			var ref_id := col_node.get_meta(EntityTags.META_STRUCTURE_REF, &"") as StringName
			if ref_id != &"" and grid.structures.has(ref_id):
				return ref_id

	var probe_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(
		hit_pos + Vector3(0.0, 0.05, 0.0), grid.base_center, grid.config
	)
	var probe_lvl: int = int(probe_snap["level"])
	var probe_rec: Dictionary = grid.get_structure_at(probe_snap["cell"] as Vector2i, probe_lvl)
	if not probe_rec.is_empty():
		return probe_rec.get("id", &"") as StringName
	var edge_rec: Dictionary = grid.find_nearest_edge_structure(hit_pos, probe_lvl, 0.45)
	if not edge_rec.is_empty():
		return edge_rec.get("id", &"") as StringName
	return &""
