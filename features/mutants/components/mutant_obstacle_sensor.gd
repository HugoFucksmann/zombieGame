class_name MutantObstacleSensor
extends RefCounted

## Sonda física escalonada para mutados NEAR.
## Mantiene un presupuesto fijo de rayos por frame y delega la geometría en ObstacleProbeUtils.


var _round_robin_cursor: int = 0


func sample_batch(
	space_state: PhysicsDirectSpaceState3D,
	active_actors: Dictionary,
	records: Dictionary,
	max_probes_per_frame: int,
	archetype_lookup: Callable = Callable()
) -> Dictionary:
	var sensor_map: Dictionary = {}
	if space_state == null or active_actors.is_empty():
		return sensor_map

	var keys: Array = active_actors.keys()
	var total: int = keys.size()
	var budget: int = mini(total, maxi(1, max_probes_per_frame))
	if _round_robin_cursor >= total:
		_round_robin_cursor = 0

	var checked: int = 0
	# Priorizar mutados NEAR recién activados/moviéndose que aún no tienen lectura de sensor
	for key_var: Variant in keys:
		if checked >= budget:
			break
		var z_id: StringName = key_var as StringName
		var rec: MutantRecord = records.get(z_id, null) as MutantRecord
		if rec == null or rec.is_dead or not MutantStateMachine.can_move(rec.ai_state):
			continue
		if not rec.last_sensor.is_empty():
			continue
		sensor_map[z_id] = _probe_with_archetype(space_state, rec, archetype_lookup)
		checked += 1

	var steps: int = 0
	while checked < budget and steps < total:
		var idx: int = (_round_robin_cursor + steps) % total
		steps += 1
		var z_id: StringName = keys[idx] as StringName
		if sensor_map.has(z_id):
			continue
		var rec: MutantRecord = records.get(z_id, null) as MutantRecord
		if rec == null or rec.is_dead:
			continue
		if not MutantStateMachine.can_move(rec.ai_state):
			continue
		sensor_map[z_id] = _probe_with_archetype(space_state, rec, archetype_lookup)
		checked += 1

	_round_robin_cursor = (_round_robin_cursor + steps) % maxi(1, total)
	return sensor_map


static func _probe_with_archetype(
	space_state: PhysicsDirectSpaceState3D,
	rec: MutantRecord,
	archetype_lookup: Callable
) -> Dictionary:
	var lookahead: float = ObstacleProbeUtils.DEFAULT_PROBE_DIST
	var measure_extent: bool = false
	var waist_y: float = ObstacleProbeUtils.DEFAULT_WAIST_Y
	var chest_y: float = ObstacleProbeUtils.DEFAULT_CHEST_Y
	if archetype_lookup.is_valid():
		var arch := archetype_lookup.call(rec.archetype_id) as MutantArchetypeData
		if arch != null:
			lookahead = maxf(ObstacleProbeUtils.DEFAULT_PROBE_DIST, arch.obstacle_lookahead)
			measure_extent = arch.steps_over_obstacles
			var h_scale: float = clampf(arch.body_height / 1.75, 0.45, 1.35)
			waist_y = clampf(ObstacleProbeUtils.DEFAULT_WAIST_Y * h_scale, 0.18, 0.40)
			chest_y = clampf(arch.body_height * 0.78, 0.75, 1.75)
	return probe_record(space_state, rec, lookahead, measure_extent, waist_y, chest_y)


static func probe_record(
	space_state: PhysicsDirectSpaceState3D,
	rec: MutantRecord,
	probe_distance: float = ObstacleProbeUtils.DEFAULT_PROBE_DIST,
	measure_extent: bool = false,
	waist_y: float = ObstacleProbeUtils.DEFAULT_WAIST_Y,
	chest_y: float = ObstacleProbeUtils.DEFAULT_CHEST_Y
) -> Dictionary:
	var fwd := Vector3(-sin(rec.yaw), 0.0, -cos(rec.yaw))
	if rec.desired_velocity.length_squared() > 0.04:
		var vel_dir: Vector3 = MathUtils.flat_direction(rec.desired_velocity)
		if vel_dir.length_squared() > 0.01:
			fwd = vel_dir

	return ObstacleProbeUtils.probe_forward_and_vault(
		space_state,
		rec.position,
		fwd,
		[],
		probe_distance,
		ObstacleProbeUtils.DEFAULT_WHISKER_RAD,
		waist_y,
		chest_y,
		ObstacleProbeUtils.DEFAULT_ENV_MASK,
		measure_extent
	)
