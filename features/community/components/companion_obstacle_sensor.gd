class_name CompanionObstacleSensor
extends RefCounted

## Sonda física de acompañantes:
## - Delega en ObstacleProbeUtils los rayos de muros, cercas salteables y LOS.
## - Recolecta candidatos de amenaza en un presupuesto acotado de raycasts.
## - Detecta aliados dentro del cono frontal de disparo (fuego amigo) y posiciones hermanas.

const MAX_LOS_CANDIDATES_PER_SCAN: int = 10
const PROBE_DISTANCE: float = 1.45


static func probe_environment(
	space_state: PhysicsDirectSpaceState3D,
	pos: Vector3,
	fwd: Vector3,
	exclude_rids: Array[RID]
) -> Dictionary:
	return ObstacleProbeUtils.probe_forward_and_vault(
		space_state,
		pos,
		fwd,
		exclude_rids,
		PROBE_DISTANCE
	)


static func has_los_to_node(
	space_state: PhysicsDirectSpaceState3D,
	eye_pos: Vector3,
	target: Node3D,
	exclude_rids: Array[RID]
) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return ObstacleProbeUtils.has_line_of_sight(
		space_state,
		eye_pos,
		target.global_position + Vector3(0.0, 1.1, 0.0),
		exclude_rids
	)


static func gather_threat_candidates(
	tree: SceneTree,
	space_state: PhysicsDirectSpaceState3D,
	self_pos: Vector3,
	eye_pos: Vector3,
	exclude_rids: Array[RID],
	max_scan_range: float,
	out_nodes: Dictionary,
	unalerted_radius: float = INF,
	self_node: Node3D = null
) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	out_nodes.clear()
	if tree == null:
		return candidates

	# Cuántos otros compañeros ya fijaron a cada mutado
	var claims: Dictionary = {}
	for c: Node in tree.get_nodes_in_group(EntityTags.GROUP_COMPANION):
		if c == self_node or not c.has_meta(EntityTags.META_THREAT_ID):
			continue
		var cid: StringName = c.get_meta(EntityTags.META_THREAT_ID) as StringName
		claims[cid] = int(claims.get(cid, 0)) + 1

	var max_sq: float = max_scan_range * max_scan_range
	var raw: Array[Dictionary] = []
	var mutants: Array[Node] = tree.get_nodes_in_group(EntityTags.GROUP_MUTANT)
	for n: Node in mutants:
		var z := n as Node3D
		if z == null or not z.visible or not z.has_meta(EntityTags.META_ENTITY_ID):
			continue
		var d_sq: float = SimLod.flat_distance_sq(self_pos, z.global_position)
		if d_sq > max_sq:
			continue
		# Un mutado que no notó a nadie no es amenaza: dispararle haría ruido y despertaría a la horda
		if not bool(z.get_meta(EntityTags.META_ALERTED, false)) and d_sq > unalerted_radius * unalerted_radius:
			continue
		raw.append({"node": z, "d_sq": d_sq})

	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d_sq"]) < float(b["d_sq"])
	)

	var los_checks: int = 0
	for entry: Dictionary in raw:
		var z: Node3D = entry["node"] as Node3D
		var z_id: StringName = z.get_meta(EntityTags.META_ENTITY_ID) as StringName
		var has_los: bool = false
		if los_checks < MAX_LOS_CANDIDATES_PER_SCAN:
			has_los = has_los_to_node(space_state, eye_pos, z, exclude_rids)
			los_checks += 1
		candidates.append({
			"id": z_id,
			"pos": z.global_position,
			"has_los": has_los,
			"is_attacking": bool(z.get_meta(EntityTags.META_ATTACKING, false)),
			"claimed_by": int(claims.get(z_id, 0)),
		})
		out_nodes[z_id] = z

	return candidates


static func is_friendly_fire_blocked(
	tree: SceneTree,
	self_node: Node3D,
	self_pos: Vector3,
	aim_dir: Vector3,
	threat_dist: float,
	max_check_dist: float,
	cone_half_width: float
) -> bool:
	if tree == null:
		return false
	var flat_aim: Vector3 = MathUtils.flat_direction(aim_dir)
	if flat_aim.length_squared() < 0.001:
		return false
	var right_vec := Vector3(-flat_aim.z, 0.0, flat_aim.x)
	var limit_dist: float = minf(max_check_dist, maxf(0.5, threat_dist - 0.35))

	for group_name: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for n: Node in tree.get_nodes_in_group(group_name):
			var ally := n as Node3D
			if ally == null or ally == self_node or not ally.visible:
				continue
			var rel := Vector3(ally.global_position.x - self_pos.x, 0.0, ally.global_position.z - self_pos.z)
			var forward_proj: float = rel.dot(flat_aim)
			if forward_proj <= 0.30 or forward_proj >= limit_dist:
				continue
			var lateral: float = absf(rel.dot(right_vec))
			if lateral <= cone_half_width:
				return true

	return false


static func get_other_companion_positions(tree: SceneTree, self_node: Node3D) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if tree == null:
		return positions
	for n: Node in tree.get_nodes_in_group(EntityTags.GROUP_COMPANION):
		var ally := n as Node3D
		if ally == null or ally == self_node or not ally.visible:
			continue
		positions.append(ally.global_position)
	return positions


static func find_ground_y(
	space_state: PhysicsDirectSpaceState3D,
	pos: Vector3,
	exclude_rids: Array[RID]
) -> float:
	if space_state == null:
		return pos.y
	var hit: Dictionary = ObstacleProbeUtils.cast_env_ray(
		space_state,
		pos + Vector3(0.0, 1.2, 0.0),
		pos + Vector3(0.0, -4.0, 0.0),
		exclude_rids
	)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return pos.y


static func gather_nearby_hazards(
	tree: SceneTree,
	self_pos: Vector3,
	max_range: float = 7.5
) -> Array[Dictionary]:
	var hazards: Array[Dictionary] = []
	if tree == null:
		return hazards
	var max_sq: float = max_range * max_range
	for n: Node in tree.get_nodes_in_group(EntityTags.GROUP_HAZARD_TRAP):
		var hz := n as Node3D
		if hz == null or not is_instance_valid(hz) or not hz.visible:
			continue
		var hpos: Vector3 = hz.global_position if hz.is_inside_tree() else hz.position
		if absf(hpos.y - self_pos.y) > 1.25:
			continue
		if SimLod.flat_distance_sq(self_pos, hpos) > max_sq:
			continue
		hazards.append({
			"pos": hpos,
			"half_extent": float(hz.get_meta(EntityTags.META_HAZARD_HALF_EXTENT, 1.18)),
			"radius": float(hz.get_meta(EntityTags.META_HAZARD_RADIUS, 1.62)),
		})
	return hazards


static func is_point_in_hazard(
	point: Vector3,
	hazards: Array[Dictionary],
	margin: float = 0.45
) -> bool:
	return SteeringNavUtils.is_point_in_hazards(point, hazards, margin)
