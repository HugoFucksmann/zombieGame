class_name ZombieAiLogic
extends RefCounted

## Lógica pura del paso de IA por zombi individual: estados incapacitados y de salto,
## máquina de decisiones (ATTACK, CHASE, INVESTIGATE, WANDER) e integración ligera
## de posición con rodeo de muros para niveles MID/FAR.

## Al llegar a un punto de investigación sin hallar a nadie, el zombi busca durante este tiempo (s) girando sobre sí mismo.
const SEARCH_DURATION: float = 2.5
const SEARCH_TURN_SPEED: float = 1.3
## Tiempo (s) que un zombi MID/FAR mantiene el lado elegido al rodear un muro.
const LIGHT_DETOUR_COMMIT: float = 1.4

const EVENT_ATTACK: StringName = &"attack"
const EVENT_FALL_DEATH: StringName = &"fall_death"
const EVENT_BARRIER_IMPACT: StringName = &"barrier_impact"


static func step_zombie(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	integrate_position: bool,
	los_checker: Callable,
	records: Dictionary,
	spatial_grid: ZombieSpatialGridLogic,
	aim_focuses: Dictionary,
	config: ZombieHordeConfigData,
	rng: RandomNumberGenerator,
	hostility_enabled: bool,
	safe_zone_center: Vector3,
	safe_zone_radius: float,
	move_blocker: Callable,
	env_perception: Dictionary = {}
) -> Dictionary:
	if rec.attack_cooldown_timer > 0.0:
		rec.attack_cooldown_timer = maxf(0.0, rec.attack_cooldown_timer - dt)
	if rec.vault_cooldown_timer > 0.0:
		rec.vault_cooldown_timer = maxf(0.0, rec.vault_cooldown_timer - dt)
	if rec.slow_timer > 0.0:
		rec.slow_timer = maxf(0.0, rec.slow_timer - dt)
		if rec.slow_timer <= 0.0:
			rec.slow_factor = 1.0

	# Salto cinemático por presión sobre barricada baja
	if rec.ai_state == ZombieStateMachine.AiState.VAULTING:
		if ZombieVaultLogic.step_vault(rec, dt, rng, config) and rec.hp <= 0.0:
			ZombieDamageLogic.mark_dead(rec)
			return {"event": EVENT_FALL_DEATH, "zombie_id": rec.zombie_id, "position": rec.position}
		return {}

	# Estados incapacitados: derribo y levantarse
	if rec.ai_state == ZombieStateMachine.AiState.KNOCKED_DOWN:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			rec.ai_state = ZombieStateMachine.AiState.GETTING_UP
			rec.state_timer = arch.getup_duration
		return {}

	if rec.ai_state == ZombieStateMachine.AiState.GETTING_UP:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			if hostility_enabled and rec.target_id != &"":
				rec.ai_state = ZombieStateMachine.AiState.CHASE
				rec.alert_timer = 6.0
			else:
				rec.ai_state = ZombieStateMachine.AiState.WANDER
		return {}

	if rec.barrier_target_id != &"":
		rec.alert_timer = maxf(rec.alert_timer, 2.5)

	ZombiePerceptionLogic.step_perception(
		rec,
		arch,
		dt,
		targets,
		records,
		hostility_enabled,
		los_checker,
		config,
		env_perception
	)
	if not hostility_enabled:
		rec.barrier_target_id = &""

	# Detector de atasco para respaldar a los rayos ante esquinas o cuellos de botella
	if ZombieSteeringLogic.update_stuck_detector(rec, dt, config):
		ZombieTacticsLogic.rotate_role_on_stuck(rec, arch)

	var slow_mult: float = clampf(rec.slow_factor, 0.15, 1.0) if rec.slow_timer > 0.0 else 1.0
	var speed_mult: float = (arch.crawl_speed_mult if rec.is_dismembered else 1.0) * slow_mult
	var is_light_lod: bool = (rec.lod_tier != SimLod.Tier.NEAR)
	var sensor: Dictionary = {} if is_light_lod else rec.last_sensor
	var step_event: Dictionary = {}

	match rec.ai_state:
		ZombieStateMachine.AiState.ATTACK:
			step_event = _step_attack(rec, arch, dt, targets, los_checker)

		ZombieStateMachine.AiState.CHASE:
			var vault_event: Dictionary = _step_chase(
				rec,
				arch,
				dt,
				speed_mult,
				sensor,
				is_light_lod,
				spatial_grid,
				aim_focuses,
				config
			)
			if not vault_event.is_empty():
				return vault_event
			if rec.ai_state == ZombieStateMachine.AiState.VAULTING:
				return {}

		ZombieStateMachine.AiState.INVESTIGATE:
			_step_investigate(rec, arch, dt, speed_mult, sensor, is_light_lod, spatial_grid, config)

		ZombieStateMachine.AiState.WANDER:
			_step_wander(
				rec,
				arch,
				dt,
				speed_mult,
				sensor,
				is_light_lod,
				spatial_grid,
				config,
				rng,
				safe_zone_center,
				safe_zone_radius
			)

		_:
			rec.desired_velocity = Vector3.ZERO

	if integrate_position:
		if ZombieStateMachine.can_move(rec.ai_state):
			rec.position = resolve_light_move(rec, rec.position + rec.desired_velocity * dt, move_blocker)
		if rec.knockback_velocity.length_squared() > 0.001:
			rec.position = resolve_light_move(rec, rec.position + rec.knockback_velocity * dt, move_blocker, false)
			rec.knockback_velocity = rec.knockback_velocity.move_toward(Vector3.ZERO, 18.0 * dt)

	return step_event


static func _step_attack(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	los_checker: Callable
) -> Dictionary:
	rec.desired_velocity = Vector3.ZERO
	if rec.barrier_target_id != &"":
		var to_b: Vector3 = rec.barrier_attack_pos - rec.position
		to_b.y = 0.0
		if to_b.length_squared() > 0.01:
			rec.yaw = atan2(-to_b.x, -to_b.z)
		if rec.attack_pending:
			rec.attack_windup_timer -= dt
			if rec.attack_windup_timer <= 0.0:
				rec.attack_pending = false
				if to_b.length() <= arch.attack_range + 1.25:
					var dmg_b: float = arch.attack_damage * (0.65 if rec.is_dismembered else 1.0)
					return {
						"event": EVENT_ATTACK,
						"zombie_id": rec.zombie_id,
						"target_id": rec.barrier_target_id,
						"damage": dmg_b,
						"position": rec.barrier_attack_pos,
					}
		elif rec.attack_cooldown_timer <= arch.attack_cooldown * 0.25:
			rec.barrier_target_id = &""
			rec.ai_state = ZombieStateMachine.AiState.CHASE
		return {}

	var to_t: Vector3 = rec.target_pos - rec.position
	to_t.y = 0.0
	if to_t.length_squared() > 0.01:
		rec.yaw = atan2(-to_t.x, -to_t.z)
	if rec.attack_pending:
		rec.attack_windup_timer -= dt
		if rec.attack_windup_timer <= 0.0:
			rec.attack_pending = false
			# El golpe solo daña si el objetivo REAL está al alcance (y sin pared de por medio):
			# `target_pos` puede ser la última posición vista y no donde está ahora.
			var live_pos: Variant = ZombiePerceptionLogic.live_target_pos_in_reach(rec, arch, targets, los_checker)
			if live_pos != null and rec.target_id != &"":
				var dmg: float = arch.attack_damage * (0.65 if rec.is_dismembered else 1.0)
				return {
					"event": EVENT_ATTACK,
					"zombie_id": rec.zombie_id,
					"target_id": rec.target_id,
					"damage": dmg,
					"position": (live_pos as Vector3) + Vector3(0.0, 1.0, 0.0),
				}
	elif rec.attack_cooldown_timer <= arch.attack_cooldown * 0.25 or to_t.length() > arch.attack_range + 0.35:
		rec.ai_state = ZombieStateMachine.AiState.CHASE
	return {}


static func _step_chase(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: ZombieSpatialGridLogic,
	aim_focuses: Dictionary,
	config: ZombieHordeConfigData
) -> Dictionary:
	var to_target: Vector3 = rec.target_pos - rec.position
	to_target.y = 0.0
	var dist: float = to_target.length()
	if dist <= arch.attack_range and rec.attack_cooldown_timer <= 0.0 and rec.lod_tier == SimLod.Tier.NEAR:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.ai_state = ZombieStateMachine.AiState.ATTACK
		rec.attack_pending = true
		rec.attack_windup_timer = clampf(arch.attack_cooldown * 0.42, 0.48, 0.72)
		rec.attack_cooldown_timer = arch.attack_cooldown
		return {}

	if not is_light_lod and rec.lod_tier == SimLod.Tier.NEAR and rec.attack_cooldown_timer <= 0.0:
		if bool(sensor.get("is_base_structure", false)) and (sensor.get("structure_id", &"") as StringName) != &"":
			var hit_dist: float = float(sensor.get("hit_distance", 99.0))
			var both_sides_blocked: bool = bool(sensor.get("left_blocked", false)) and bool(sensor.get("right_blocked", false))
			var stalled_front: bool = rec.stuck_timer >= 0.35 or rec.stuck_escape_timer > 0.0
			if hit_dist <= maxf(arch.attack_range + 0.25, 1.55) and (both_sides_blocked or stalled_front):
				var fallback_dir: Vector3 = MathUtils.flat_direction(to_target)
				rec.barrier_target_id = sensor["structure_id"] as StringName
				rec.barrier_attack_pos = sensor.get("hit_pos", rec.position + fallback_dir * 0.8) as Vector3
				rec.desired_velocity = Vector3.ZERO
				rec.ai_state = ZombieStateMachine.AiState.ATTACK
				rec.attack_pending = true
				rec.attack_windup_timer = clampf(arch.attack_cooldown * 0.42, 0.48, 0.72)
				rec.attack_cooldown_timer = arch.attack_cooldown
				rec.alert_timer = maxf(rec.alert_timer, 3.0)
				return {}

	if dist <= 0.25:
		rec.desired_velocity = Vector3.ZERO
		return {}

	var approach_pt: Vector3 = ZombieTacticsLogic.compute_approach_point(rec, arch, rec.target_pos, config)
	var to_goal := Vector3(approach_pt.x - rec.position.x, 0.0, approach_pt.z - rec.position.z)
	var goal_dir: Vector3 = MathUtils.flat_direction(to_goal)
	if goal_dir.length_squared() < 0.001:
		goal_dir = to_target / dist

	var nbr: Dictionary = _query_grid_if_active(rec, goal_dir, spatial_grid, config)
	var sep_vec: Vector3 = nbr["separation"]
	var crowd_behind: int = int(nbr["behind_crowd_count"])
	rec.last_crowd_behind = crowd_behind

	var sidestep_vec := Vector3.ZERO
	if not is_light_lod:
		var aimed_at: bool = ZombiePerceptionLogic.is_aimed_at(rec.position, aim_focuses)
		sidestep_vec = ZombieTacticsLogic.step_agile_sidestep(
			rec,
			arch,
			to_target / dist,
			dist,
			dt,
			aimed_at,
			sensor,
			config
		)

	var steer_res: Dictionary = ZombieSteeringLogic.compute_move_velocity(
		rec,
		arch,
		goal_dir,
		arch.chase_speed * speed_mult,
		sep_vec,
		sidestep_vec,
		sensor,
		is_light_lod,
		config,
		dt
	)
	rec.desired_velocity = steer_res["velocity"]
	rec.yaw = float(steer_res["yaw"])

	if not is_light_lod:
		var pressing: bool = bool(steer_res["pressing_vaultable"])
		if ZombieVaultLogic.should_trigger_vault(rec, arch, sensor, crowd_behind, pressing, dt, config):
			var landing_pos: Vector3 = sensor.get("landing_pos", rec.position + goal_dir * 1.45)
			var top_y: float = float(sensor.get("barrier_top_y", rec.position.y + 1.0))
			ZombieVaultLogic.start_vault(rec, landing_pos, top_y, config, ZombieVaultLogic.duration_scale_for(arch, sensor, config), arch.steps_over_obstacles)
			if not arch.steps_over_obstacles:
				return {
					"event": EVENT_BARRIER_IMPACT,
					"position": rec.position,
					"kind": StringName(str(sensor.get("obstacle_kind", ""))),
				}
	return {}


static func _step_investigate(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: ZombieSpatialGridLogic,
	config: ZombieHordeConfigData
) -> void:
	rec.investigate_timer -= dt
	var to_inv: Vector3 = rec.investigate_pos - rec.position
	to_inv.y = 0.0
	var dist_inv: float = to_inv.length()
	if rec.investigate_timer <= 0.0:
		rec.desired_velocity = Vector3.ZERO
		rec.ai_state = ZombieStateMachine.AiState.WANDER
		rec.wander_timer = 0.5
	elif dist_inv <= 1.4:
		# Llegó y no encontró a nadie: se queda mirando alrededor un momento antes de seguir vagando
		rec.investigate_timer = minf(rec.investigate_timer, SEARCH_DURATION)
		rec.desired_velocity = Vector3.ZERO
		rec.yaw += SEARCH_TURN_SPEED * (1.0 if posmod(rec.zombie_id.hash(), 2) == 0 else -1.0) * dt
	else:
		var inv_dir: Vector3 = to_inv / dist_inv
		var inv_speed: float = lerpf(arch.walk_speed, arch.chase_speed, 0.55) * speed_mult
		var nbr_inv: Dictionary = _query_grid_if_active(rec, inv_dir, spatial_grid, config)
		var steer_inv: Dictionary = ZombieSteeringLogic.compute_move_velocity(
			rec,
			arch,
			inv_dir,
			inv_speed,
			nbr_inv["separation"],
			Vector3.ZERO,
			sensor,
			is_light_lod,
			config,
			dt
		)
		rec.desired_velocity = steer_inv["velocity"]
		rec.yaw = float(steer_inv["yaw"])


static func _step_wander(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: ZombieSpatialGridLogic,
	config: ZombieHordeConfigData,
	rng: RandomNumberGenerator,
	safe_zone_center: Vector3,
	safe_zone_radius: float
) -> void:
	rec.wander_timer -= dt
	if safe_zone_radius > 0.0:
		var from_safe: Vector3 = rec.position - safe_zone_center
		from_safe.y = 0.0
		var safe_dist_sq: float = from_safe.length_squared()
		var min_safe: float = safe_zone_radius + 1.5
		if safe_dist_sq < min_safe * min_safe:
			var out_dir: Vector3 = from_safe.normalized() if safe_dist_sq > 0.01 else Vector3(cos(rec.yaw), 0.0, sin(rec.yaw))
			rec.wander_target = safe_zone_center + out_dir * (min_safe + 4.0)
			rec.wander_timer = maxf(rec.wander_timer, 1.5)
	if rec.wander_timer <= 0.0:
		var angle: float = rng.randf_range(-PI, PI)
		var rad: float = rng.randf_range(4.0, 12.0)
		var candidate: Vector3 = rec.position + Vector3(cos(angle) * rad, 0.0, sin(angle) * rad)
		if safe_zone_radius > 0.0:
			var to_cand: Vector3 = candidate - safe_zone_center
			to_cand.y = 0.0
			var min_safe: float = safe_zone_radius + 1.5
			if to_cand.length_squared() < min_safe * min_safe:
				var push_dir: Vector3 = to_cand.normalized() if to_cand.length_squared() > 0.01 else Vector3(cos(angle), 0.0, sin(angle))
				candidate = safe_zone_center + push_dir * (min_safe + 2.5)
		rec.wander_target = candidate
		rec.wander_timer = rng.randf_range(3.5, 7.5)

	var to_w: Vector3 = rec.wander_target - rec.position
	to_w.y = 0.0
	var dist_w: float = to_w.length()
	if dist_w > 0.7:
		var w_dir: Vector3 = to_w / dist_w
		var nbr_w: Dictionary = _query_grid_if_active(rec, w_dir, spatial_grid, config)
		var steer_w: Dictionary = ZombieSteeringLogic.compute_move_velocity(
			rec,
			arch,
			w_dir,
			arch.walk_speed * speed_mult,
			nbr_w["separation"],
			Vector3.ZERO,
			sensor,
			is_light_lod,
			config,
			dt
		)
		rec.desired_velocity = ZombieSteeringLogic.enforce_safe_zone_on_wander(
			rec,
			steer_w["velocity"],
			safe_zone_center,
			safe_zone_radius
		)
		rec.yaw = float(steer_w["yaw"])
	else:
		rec.desired_velocity = Vector3.ZERO


static func _query_grid_if_active(
	rec: ZombieRecord,
	forward_dir: Vector3,
	spatial_grid: ZombieSpatialGridLogic,
	config: ZombieHordeConfigData
) -> Dictionary:
	if rec.lod_tier == SimLod.Tier.FAR:
		return {"separation": Vector3.ZERO, "behind_crowd_count": 0, "nearby_count": 0}
	return spatial_grid.query_neighborhood(rec, forward_dir, config.separation_radius, config.vault_crowd_radius)


static func resolve_light_move(
	rec: ZombieRecord,
	to: Vector3,
	move_blocker: Callable,
	detour: bool = true
) -> Vector3:
	var from: Vector3 = rec.position
	if not move_blocker.is_valid():
		return to
	var result: Vector3 = move_blocker.call(from, to) as Vector3
	var wanted := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var wanted_len: float = wanted.length()
	if not detour or wanted_len < 0.01:
		return result
	var progress: float = Vector3(result.x - from.x, 0.0, result.z - from.z).dot(wanted / wanted_len)
	if progress >= wanted_len * 0.5:
		return result
	# Chocó de frente contra un muro: se desvía hacia un lado comprometido (sin sensores no podría rodearlo)
	if rec.avoid_commit_timer <= 0.0 or rec.avoid_turn_dir == 0.0:
		rec.avoid_turn_dir = 1.0 if posmod(rec.zombie_id.hash(), 2) == 0 else -1.0
	rec.avoid_commit_timer = maxf(rec.avoid_commit_timer, LIGHT_DETOUR_COMMIT)
	var dir: Vector3 = wanted / wanted_len
	var side := Vector3(-dir.z, 0.0, dir.x) * rec.avoid_turn_dir
	var detour_to: Vector3 = from + (side * 0.9 + dir * 0.4).normalized() * wanted_len
	var alt: Vector3 = move_blocker.call(from, detour_to) as Vector3
	var alt_progress: float = Vector3(alt.x - from.x, 0.0, alt.z - from.z).length()
	if alt_progress > Vector3(result.x - from.x, 0.0, result.z - from.z).length():
		return alt
	# El lado elegido también está cerrado: prueba el opuesto
	rec.avoid_turn_dir = -rec.avoid_turn_dir
	return result
