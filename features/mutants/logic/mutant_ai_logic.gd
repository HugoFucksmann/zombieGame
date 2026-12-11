class_name MutantAiLogic
extends RefCounted

## Lógica pura del paso de IA por mutado individual: estados incapacitados y de salto,
## máquina de decisiones (ATTACK, CHASE, INVESTIGATE, WANDER) e integración ligera
## de posición con rodeo de muros para niveles MID/FAR.

## Al llegar a un punto de investigación sin hallar a nadie, el mutado busca durante este tiempo (s) girando sobre sí mismo.
const SEARCH_DURATION: float = 2.5
const SEARCH_TURN_SPEED: float = 1.3

const EVENT_ATTACK: StringName = &"attack"
const EVENT_FALL_DEATH: StringName = &"fall_death"
const EVENT_BARRIER_IMPACT: StringName = &"barrier_impact"


## Altura por encima de la cual un registro sin física (MID/FAR) se considera elevado: al salir de NEAR conserva su
## altura y, si al moverse se quedaría sin apoyo conocido (borde de una cubierta, estructura sin superficie
## publicada), no avanza.
const PERCH_MIN_Y: float = 0.6
## En MID/FAR el paso de un tick es largo: margen extra para dar por alcanzada la entrada de un enlace.
const LIGHT_LOD_REACH_BONUS_M: float = 1.5


## Movimiento de un registro sin física de `from_pos` a `to_pos` (plano) asentado en su apoyo: sube rampas, se
## mantiene sobre las cubiertas y no camina en el aire (devuelve `from_pos` si en destino no hay apoyo a su nivel).
static func settle_light_move(from_pos: Vector3, to_pos: Vector3, traversal: TraversalRegistry) -> Vector3:
	if traversal == null:
		return to_pos
	var support: float = traversal.support_height(Vector3(to_pos.x, from_pos.y, to_pos.z))
	if support < from_pos.y - PERCH_MIN_Y:
		return from_pos
	return Vector3(to_pos.x, support, to_pos.z)


static func step_mutant(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	integrate_position: bool,
	los_checker: Callable,
	records: Dictionary,
	spatial_grid: MutantSpatialGridLogic,
	aim_focuses: Dictionary,
	config: MutantHordeConfigData,
	rng: RandomNumberGenerator,
	hostility_enabled: bool,
	safe_zone_center: Vector3,
	safe_zone_radius: float,
	move_blocker: Callable,
	env_perception: Dictionary = {},
	nav_graph: BaseNavGraphLogic = null,
	is_night: bool = false,
	traversal: TraversalRegistry = null
) -> Dictionary:
	if rec.attack_cooldown_timer > 0.0:
		rec.attack_cooldown_timer = maxf(0.0, rec.attack_cooldown_timer - dt)
	if rec.vault_cooldown_timer > 0.0:
		rec.vault_cooldown_timer = maxf(0.0, rec.vault_cooldown_timer - dt)
	if rec.pit_cooldown_timer > 0.0:
		rec.pit_cooldown_timer = maxf(0.0, rec.pit_cooldown_timer - dt)
	if rec.grab_cooldown_timer > 0.0:
		rec.grab_cooldown_timer = maxf(0.0, rec.grab_cooldown_timer - dt)

	# Mordiendo: pegado a la víctima, mordisco cada `bite_tick_sec` (ver `MutantGrabLogic`).
	if rec.ai_state == MutantStateMachine.AiState.BITING:
		var bite_night: float = config.night_dmg_mult if (is_night and config != null and config.threat_scaling_enabled) else 1.0
		return MutantGrabLogic.step_biting(rec, arch, dt, targets, maxf(0.5, rec.threat_dmg_mult) * bite_night)
	if rec.slow_timer > 0.0:
		rec.slow_timer = maxf(0.0, rec.slow_timer - dt)
		if rec.slow_timer <= 0.0:
			rec.slow_factor = 1.0

	# Salto cinemático por presión sobre barricada baja del mundo
	if rec.ai_state == MutantStateMachine.AiState.VAULTING:
		if MutantVaultLogic.step_vault(rec, dt, rng, config) and rec.hp <= 0.0:
			MutantDamageLogic.mark_dead(rec)
			return {"event": EVENT_FALL_DEATH, "mutant_id": rec.mutant_id, "position": rec.position}
		return {}

	# Estado CRUZANDO sobre medio muro o pila de barrera (sin colisión con jugadores/piezas, cae 2 s al aterrizar)
	if rec.ai_state == MutantStateMachine.AiState.CROSSING:
		if MutantVaultLogic.step_crossing(rec, dt, config) and rec.hp <= 0.0:
			MutantDamageLogic.mark_dead(rec)
			return {"event": EVENT_FALL_DEATH, "mutant_id": rec.mutant_id, "position": rec.position}
		return {}

	# En una pila (cuerpo, escalón o ancla): quieto; `MutantPileLogic` lo coloca y decide cuándo sale.
	if MutantStateMachine.is_held(rec.ai_state):
		rec.desired_velocity = Vector3.ZERO
		rec.knockback_velocity = Vector3.ZERO
		rec.attack_pending = false
		return {}

	# Estados incapacitados: derribo y levantarse
	if rec.ai_state == MutantStateMachine.AiState.KNOCKED_DOWN:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			rec.ai_state = MutantStateMachine.AiState.GETTING_UP
			rec.state_timer = arch.getup_duration
		return {}

	if rec.ai_state == MutantStateMachine.AiState.GETTING_UP:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			if hostility_enabled and rec.target_id != &"":
				rec.ai_state = MutantStateMachine.AiState.CHASE
				rec.alert_timer = 6.0
			else:
				rec.ai_state = MutantStateMachine.AiState.WANDER
		return {}

	if rec.ai_state == MutantStateMachine.AiState.PIT_TRAPPED:
		rec.barrier_target_id = &""
		rec.attack_pending = false
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			rec.position = rec.pit_exit_pos
			rec.pit_id = &""
			rec.pit_cooldown_timer = 1.2
			if hostility_enabled and rec.target_id != &"":
				rec.ai_state = MutantStateMachine.AiState.CHASE
				rec.alert_timer = 6.0
			else:
				rec.ai_state = MutantStateMachine.AiState.WANDER
		return {}

	if rec.barrier_target_id != &"" or rec.barrier_role != MutantRecord.BarrierRole.NONE:
		rec.alert_timer = maxf(rec.alert_timer, 2.5)

	MutantPerceptionLogic.step_perception(
		rec,
		arch,
		dt,
		targets,
		records,
		hostility_enabled,
		los_checker,
		config,
		env_perception,
		nav_graph
	)
	if not hostility_enabled:
		rec.barrier_target_id = &""

	# Detector de atasco para respaldar a los rayos ante esquinas o cuellos de botella
	if MutantSteeringLogic.update_stuck_detector(rec, dt, config):
		MutantTacticsLogic.rotate_role_on_stuck(rec, arch)

	var slow_mult: float = clampf(rec.slow_factor, 0.15, 1.0) if rec.slow_timer > 0.0 else 1.0
	var night_spd: float = config.night_spd_mult if (is_night and config != null and config.threat_scaling_enabled) else 1.0
	var spd_cap: float = maxf(1.0, config.threat_spd_max_mult) if config != null else 1.28
	var threat_spd: float = minf(spd_cap, maxf(0.5, rec.threat_spd_mult) * night_spd)
	var speed_mult: float = (arch.crawl_speed_mult if rec.is_dismembered else 1.0) * slow_mult * threat_spd
	var is_light_lod: bool = (rec.lod_tier != SimLod.Tier.NEAR)
	var sensor: Dictionary = {} if is_light_lod else rec.last_sensor
	var step_event: Dictionary = {}

	match rec.ai_state:
		MutantStateMachine.AiState.ATTACK:
			step_event = _step_attack(rec, arch, dt, targets, los_checker, config, is_night, rng)

		MutantStateMachine.AiState.CHASE:
			var vault_event: Dictionary = _step_chase(
				rec,
				arch,
				dt,
				speed_mult,
				sensor,
				is_light_lod,
				spatial_grid,
				aim_focuses,
				config,
				nav_graph,
				traversal
			)
			if not vault_event.is_empty():
				return vault_event
			if MutantStateMachine.is_in_air_crossing(rec.ai_state):
				return {}

		MutantStateMachine.AiState.INVESTIGATE:
			_step_investigate(rec, arch, dt, speed_mult, sensor, is_light_lod, spatial_grid, config, traversal)

		MutantStateMachine.AiState.WANDER:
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
		if MutantStateMachine.can_move(rec.ai_state):
			var walked: Vector3 = resolve_light_move(rec, rec.position + rec.desired_velocity * dt, move_blocker)
			rec.position = settle_light_move(rec.position, walked, traversal)
		if rec.knockback_velocity.length_squared() > 0.001:
			var pushed: Vector3 = resolve_light_move(rec, rec.position + rec.knockback_velocity * dt, move_blocker, false)
			rec.position = settle_light_move(rec.position, pushed, traversal)
			rec.knockback_velocity = rec.knockback_velocity.move_toward(Vector3.ZERO, 18.0 * dt)

	return step_event


static func _step_attack(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	los_checker: Callable,
	config: MutantHordeConfigData = null,
	is_night: bool = false,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	rec.desired_velocity = Vector3.ZERO
	var night_dmg: float = config.night_dmg_mult if (is_night and config != null and config.threat_scaling_enabled) else 1.0
	var dmg_scale: float = maxf(0.5, rec.threat_dmg_mult) * night_dmg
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
					var dmg_b: float = arch.attack_damage * dmg_scale * (0.65 if rec.is_dismembered else 1.0)
					return {
						"event": EVENT_ATTACK,
						"mutant_id": rec.mutant_id,
						"target_id": rec.barrier_target_id,
						"damage": dmg_b,
						"position": rec.barrier_attack_pos,
					}
		elif rec.attack_cooldown_timer <= arch.attack_cooldown * 0.25:
			rec.barrier_target_id = &""
			rec.ai_state = MutantStateMachine.AiState.CHASE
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
			var live_pos: Variant = MutantPerceptionLogic.live_target_pos_in_reach(rec, arch, targets, los_checker)
			if live_pos != null and rec.target_id != &"":
				var dmg: float = arch.attack_damage * dmg_scale * (0.65 if rec.is_dismembered else 1.0)
				var roll: float = rng.randf() if rng != null else randf()
				return {
					"event": EVENT_ATTACK,
					"mutant_id": rec.mutant_id,
					"target_id": rec.target_id,
					"damage": dmg,
					"position": (live_pos as Vector3) + Vector3(0.0, 1.0, 0.0),
					# Intento de agarre: lo concreta la simulación si el objetivo está libre (`MutantGrabLogic`).
					"grab": arch.can_grab and rec.grab_cooldown_timer <= 0.0 and roll < arch.grab_chance,
					"target_pos": live_pos as Vector3,
					"target_invulnerable": _target_flag(targets, rec.target_id, "invulnerable"),
				}
	elif rec.attack_cooldown_timer <= arch.attack_cooldown * 0.25 or to_t.length() > arch.attack_range + 0.35:
		rec.ai_state = MutantStateMachine.AiState.CHASE
	return {}


static func _target_flag(targets: Array[Dictionary], target_id: StringName, key: String) -> bool:
	for t: Dictionary in targets:
		if t.get("id", &"") == target_id:
			return bool(t.get(key, false))
	return false


static func _step_chase(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: MutantSpatialGridLogic,
	aim_focuses: Dictionary,
	config: MutantHordeConfigData,
	nav_graph: BaseNavGraphLogic = null,
	traversal: TraversalRegistry = null
) -> Dictionary:
	var to_target: Vector3 = rec.target_pos - rec.position
	var vertical_dy: float = absf(to_target.y)
	to_target.y = 0.0
	var dist: float = to_target.length()
	if dist <= arch.attack_range and vertical_dy <= 1.85 and rec.attack_cooldown_timer <= 0.0 and rec.lod_tier == SimLod.Tier.NEAR:
		rec.barrier_target_id = &""
		rec.desired_velocity = Vector3.ZERO
		rec.ai_state = MutantStateMachine.AiState.ATTACK
		rec.attack_pending = true
		rec.attack_windup_timer = clampf(arch.attack_cooldown * 0.42, 0.48, 0.72)
		rec.attack_cooldown_timer = arch.attack_cooldown
		return {}

	var has_nav: bool = (nav_graph != null and nav_graph.has_data())
	var has_nav_edges: bool = (nav_graph != null and nav_graph.has_edges())

	# Cupo de ataque asignado por MutantBarrierPressureLogic (máx. 2 atacantes por celda de contacto)
	if has_nav_edges and rec.barrier_role == MutantRecord.BarrierRole.ATTACKER and rec.attack_cooldown_timer <= 0.0 and rec.barrier_queue_structure_id != &"":
		var edge_dist: float = SimLod.flat_distance(rec.position, rec.barrier_queue_face_pos)
		var sensor_hit_match: bool = (
			not is_light_lod
			and bool(sensor.get("is_base_structure", false))
			and sensor.get("structure_id", &"") == rec.barrier_queue_structure_id
			and float(sensor.get("hit_distance", 99.0)) <= maxf(arch.attack_range + 0.35, 1.65)
		)
		if edge_dist <= maxf(arch.attack_range + 0.35, 1.65) or sensor_hit_match:
			rec.barrier_target_id = rec.barrier_queue_structure_id
			rec.barrier_attack_pos = rec.barrier_queue_face_pos
			rec.desired_velocity = Vector3.ZERO
			rec.ai_state = MutantStateMachine.AiState.ATTACK
			rec.attack_pending = true
			rec.attack_windup_timer = clampf(arch.attack_cooldown * 0.42, 0.48, 0.72)
			rec.attack_cooldown_timer = arch.attack_cooldown
			rec.alert_timer = maxf(rec.alert_timer, 3.0)
			return {}

	# Mutado en cola de presión detrás de los 2 atacantes: espera empujando hacia la barrera sin entrar en ATTACK
	if has_nav_edges and rec.barrier_role == MutantRecord.BarrierRole.QUEUED:
		rec.barrier_target_id = &""
		rec.barrier_pressure_timer = 0.25
		var to_face: Vector3 = MathUtils.flat_direction(rec.barrier_queue_face_pos - rec.position)
		if to_face.length_squared() > 0.001:
			rec.yaw = atan2(-to_face.x, -to_face.z)
		var to_hold := Vector3(rec.barrier_queue_hold_pos.x - rec.position.x, 0.0, rec.barrier_queue_hold_pos.z - rec.position.z)
		var hold_dist: float = to_hold.length()
		if hold_dist > 0.35:
			rec.desired_velocity = (to_hold / hold_dist) * (arch.chase_speed * speed_mult * 0.55)
		else:
			rec.desired_velocity = to_face * (arch.chase_speed * speed_mult * 0.18)
		return {}

	if dist <= 0.25:
		rec.desired_velocity = Vector3.ZERO
		return {}

	var nav_res: Dictionary = {}
	var approach_pt: Vector3
	if has_nav:
		nav_res = nav_graph.query_navigation(rec.position, rec.target_id, rec.target_pos)
		if bool(nav_res.get("has_path", false)) and not bool(nav_res.get("direct_to_target", false)):
			approach_pt = nav_res["waypoint"] as Vector3
		else:
			approach_pt = MutantTacticsLogic.compute_approach_point(rec, arch, rec.target_pos, config)
	else:
		approach_pt = MutantTacticsLogic.compute_approach_point(rec, arch, rec.target_pos, config)

	# Objetivo en otro nivel (pasarela, andamio): siguiente enlace de la ruta (`TraversalPlanner`/`TraversalRouter`).
	# En NEAR la rampa la sube la física; en MID/FAR la altura la pone `settle_light_move`.
	var on_link: bool = false
	if traversal != null:
		var plan: Dictionary = TraversalPlanner.plan(
			traversal, rec.position, rec.target_pos, arch.traversal_ability(), LIGHT_LOD_REACH_BONUS_M if is_light_lod else 0.0
		)
		var cross: TraversalLink = plan["link"] as TraversalLink
		if cross != null and rec.vault_cooldown_timer <= 0.0 and not rec.is_dismembered:
			MutantVaultLogic.start_link_traversal(rec, cross, bool(plan["reverse"]), config)
			return {}
		var climb_wp: Vector3 = plan["waypoint"] as Vector3
		if climb_wp.is_finite():
			approach_pt = climb_wp
			on_link = true

	var to_goal := Vector3(approach_pt.x - rec.position.x, 0.0, approach_pt.z - rec.position.z)
	var goal_dir: Vector3 = MathUtils.flat_direction(to_goal)
	if goal_dir.length_squared() < 0.001:
		goal_dir = to_target / dist

	# Cruce inmediato por encima de Medio muro (1.0 m) con caída de 2 s y desgaste al muro
	if has_nav_edges and not rec.is_dismembered and rec.vault_cooldown_timer <= 0.0:
		var hw_edge: Dictionary = _detect_half_wall_to_cross(rec, sensor, is_light_lod, goal_dir, nav_graph)
		if not hw_edge.is_empty():
			var hw_landing: Vector3 = nav_graph.compute_crossing_landing(rec.position, hw_edge)
			var hw_top_y: float = nav_graph.base_center.y + float(hw_edge["height_m"])
			var hw_dur_scale: float = config.step_over_duration_scale if arch.steps_over_obstacles else 0.85
			MutantVaultLogic.start_crossing(rec, arch, hw_landing, hw_top_y, config, hw_dur_scale)
			var wear: float = maxf(0.0, float(hw_edge.get("climb_wear_per_cross", 0.0)))
			if wear > 0.0:
				return {
					"event": EVENT_ATTACK,
					"mutant_id": rec.mutant_id,
					"target_id": hw_edge["structure_id"],
					"damage": wear,
					"position": nav_graph.edge_to_world(hw_edge, rec.position.y + 0.45),
				}
			return {}

	var nbr: Dictionary = _query_grid_if_active(rec, goal_dir, spatial_grid, config)
	var sep_vec: Vector3 = nbr["separation"]
	var crowd_behind: int = int(nbr["behind_crowd_count"])
	rec.last_crowd_behind = crowd_behind
	rec.solo_climb_reach = MutantVaultLogic.climb_reach(rec, arch, config)

	var sidestep_vec := Vector3.ZERO
	# Siguiendo un enlace de subida: sin esquivar rampa/barandas (los sensores las ven como pared) ni piruetas laterales.
	var steer_sensor: Dictionary = {} if on_link else sensor
	if not is_light_lod and not on_link:
		var aimed_at: bool = MutantPerceptionLogic.is_aimed_at(rec.position, aim_focuses)
		sidestep_vec = MutantTacticsLogic.step_agile_sidestep(
			rec,
			arch,
			to_target / dist,
			dist,
			dt,
			aimed_at,
			sensor,
			config
		)

	var steer_res: Dictionary = MutantSteeringLogic.compute_move_velocity(
		rec,
		arch,
		goal_dir,
		arch.chase_speed * speed_mult,
		sep_vec,
		sidestep_vec,
		steer_sensor,
		is_light_lod,
		config,
		dt
	)
	rec.desired_velocity = steer_res["velocity"]
	rec.yaw = float(steer_res["yaw"])

	# Obstáculos escalables del mundo (no estructuras de base, que usan el modelo de presión/cruce)
	if not is_light_lod and not on_link and not bool(sensor.get("is_base_structure", false)):
		var pressing: bool = bool(steer_res["pressing_vaultable"])
		# Demasiado alto para él solo: pide pila (la forma `MutantPileLogic` con los que empujan el mismo tramo).
		rec.pile_request = MutantVaultLogic.world_pile_face(rec, arch, sensor, pressing, config)
		if MutantVaultLogic.should_trigger_vault(rec, arch, sensor, crowd_behind, pressing, dt, config):
			var landing_pos: Vector3 = sensor.get("landing_pos", rec.position + goal_dir * 1.45)
			var top_y: float = float(sensor.get("barrier_top_y", rec.position.y + 1.0))
			MutantVaultLogic.start_vault(rec, landing_pos, top_y, config, MutantVaultLogic.duration_scale_for(arch, sensor, config), arch.steps_over_obstacles)
			if not arch.steps_over_obstacles:
				return {
					"event": EVENT_BARRIER_IMPACT,
					"position": rec.position,
					"kind": StringName(str(sensor.get("obstacle_kind", ""))),
				}
	return {}


static func _detect_half_wall_to_cross(
	rec: MutantRecord,
	sensor: Dictionary,
	is_light_lod: bool,
	goal_dir: Vector3,
	nav_graph: BaseNavGraphLogic
) -> Dictionary:
	if not is_light_lod and bool(sensor.get("is_base_structure", false)):
		var sid: StringName = sensor.get("structure_id", &"") as StringName
		var hit_dist: float = float(sensor.get("hit_distance", 99.0))
		if sid != &"" and hit_dist <= 1.75:
			var s_edge: Dictionary = nav_graph.get_edge_by_id(sid)
			if not s_edge.is_empty() and bool(s_edge.get("is_half_wall", false)):
				return s_edge
	return nav_graph.find_half_wall_ahead(rec.position, goal_dir, 1.15)


static func _step_investigate(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: MutantSpatialGridLogic,
	config: MutantHordeConfigData,
	traversal: TraversalRegistry = null
) -> void:
	rec.investigate_timer -= dt
	var goal: Vector3 = rec.investigate_pos
	# El punto a investigar puede estar en otro nivel (pasarela, andamio): se usan los mismos enlaces que al perseguir.
	if traversal != null:
		var plan: Dictionary = TraversalPlanner.plan(
			traversal, rec.position, rec.investigate_pos, arch.traversal_ability(), LIGHT_LOD_REACH_BONUS_M if is_light_lod else 0.0
		)
		var cross: TraversalLink = plan["link"] as TraversalLink
		if cross != null and rec.vault_cooldown_timer <= 0.0 and not rec.is_dismembered:
			MutantVaultLogic.start_link_traversal(rec, cross, bool(plan["reverse"]), config)
			return
		var wp: Vector3 = plan["waypoint"] as Vector3
		if wp.is_finite():
			goal = wp
	var to_inv: Vector3 = goal - rec.position
	var same_level: bool = absf(rec.investigate_pos.y - rec.position.y) <= TraversalPlanner.LEVEL_DIFF_M
	to_inv.y = 0.0
	var dist_inv: float = to_inv.length()
	if not same_level or goal != rec.investigate_pos:
		dist_inv = maxf(dist_inv, 1.5)  # aún no llegó: el punto está en otro nivel
	if rec.investigate_timer <= 0.0:
		rec.desired_velocity = Vector3.ZERO
		rec.ai_state = MutantStateMachine.AiState.WANDER
		rec.wander_timer = 0.5
	elif dist_inv <= 1.4:
		# Llegó y no encontró a nadie: se queda mirando alrededor un momento antes de seguir vagando
		rec.investigate_timer = minf(rec.investigate_timer, SEARCH_DURATION)
		rec.desired_velocity = Vector3.ZERO
		rec.yaw += SEARCH_TURN_SPEED * (1.0 if posmod(rec.mutant_id.hash(), 2) == 0 else -1.0) * dt
	else:
		var inv_dir: Vector3 = MathUtils.flat_direction(to_inv)
		var inv_speed: float = lerpf(arch.walk_speed, arch.chase_speed, 0.55) * speed_mult
		var nbr_inv: Dictionary = _query_grid_if_active(rec, inv_dir, spatial_grid, config)
		var steer_inv: Dictionary = MutantSteeringLogic.compute_move_velocity(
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
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	speed_mult: float,
	sensor: Dictionary,
	is_light_lod: bool,
	spatial_grid: MutantSpatialGridLogic,
	config: MutantHordeConfigData,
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
		var steer_w: Dictionary = MutantSteeringLogic.compute_move_velocity(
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
		rec.desired_velocity = MutantSteeringLogic.enforce_safe_zone_on_wander(
			rec,
			steer_w["velocity"],
			safe_zone_center,
			safe_zone_radius
		)
		rec.yaw = float(steer_w["yaw"])
	else:
		rec.desired_velocity = Vector3.ZERO


static func _query_grid_if_active(
	rec: MutantRecord,
	forward_dir: Vector3,
	spatial_grid: MutantSpatialGridLogic,
	config: MutantHordeConfigData
) -> Dictionary:
	if rec.lod_tier == SimLod.Tier.FAR:
		return {"separation": Vector3.ZERO, "behind_crowd_count": 0, "nearby_count": 0}
	return spatial_grid.query_neighborhood(rec, forward_dir, config.separation_radius, config.vault_crowd_radius)


## Normal en planta (hacia el mutado) del muro que frenó un avance `wanted` reducido a `moved`.
static func _estimate_wall_normal(wanted: Vector3, moved: Vector3) -> Vector3:
	var w := Vector3(wanted.x, 0.0, wanted.z)
	if moved.length_squared() < 0.0004:
		return -w.normalized()
	var along: Vector3 = moved.normalized()
	var cancelled: Vector3 = w - along * w.dot(along)
	if cancelled.length_squared() < 0.0001:
		return -w.normalized()
	return -cancelled.normalized()


static func resolve_light_move(
	rec: MutantRecord,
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
	var moved := Vector3(result.x - from.x, 0.0, result.z - from.z)
	# Sin física no hay contactos: si el bloqueador recortó el avance, la normal del muro se estima con lo que anuló
	# (`MutantDetourLogic` la usa para seguir el muro y doblar sus esquinas).
	var touched: bool = Vector2(result.x - to.x, result.z - to.z).length() > 0.02
	rec.wall_normal = _estimate_wall_normal(wanted, moved) if touched else Vector3.ZERO
	var progress: float = moved.dot(wanted / wanted_len)
	if progress >= wanted_len * 0.5:
		return result
	# Ya rodeando: deslizarse a lo largo del muro es justo el rodeo; solo cuenta como atasco si apenas avanza (tras
	# varios, el rodeo cambia de lado). Si no rodeaba, empieza y prueba ese lado en este mismo paso.
	if MutantDetourLogic.is_active(rec):
		if moved.length() < wanted_len * 0.3:
			MutantDetourLogic.on_stalled(rec, wanted)
		return result
	MutantDetourLogic.start(rec, wanted)
	var dir: Vector3 = wanted / wanted_len
	var side := Vector3(-dir.z, 0.0, dir.x) * rec.detour_side
	var detour_to: Vector3 = from + (side * 0.9 + dir * 0.4).normalized() * wanted_len
	var alt: Vector3 = move_blocker.call(from, detour_to) as Vector3
	var alt_progress: float = Vector3(alt.x - from.x, 0.0, alt.z - from.z).length()
	if alt_progress > Vector3(result.x - from.x, 0.0, result.z - from.z).length():
		return alt
	# El lado elegido también está cerrado: el rodeo irá por el opuesto
	rec.detour_side = -rec.detour_side
	return result
