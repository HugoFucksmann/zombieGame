class_name ZombieVaultLogic
extends RefCounted

## Solo se inicia el cruce con el obstáculo a esta distancia (m) o menos: los zombis con sonda larga ya lo ven antes.
const VAULT_TRIGGER_DISTANCE: float = 1.7

## Ciclo cinemático puro de desborde y salto sobre rejas/barricadas bajas (VAULTING),
## activado por presión de masa y con manejo explícito de casos límite.


static func should_trigger_vault(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	sensor: Dictionary,
	crowd_behind: int,
	pressing_vaultable: bool,
	dt: float,
	config: ZombieHordeConfigData
) -> bool:
	if not can_cross(arch) or rec.is_dismembered or rec.vault_cooldown_timer > 0.0:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

	if is_far_hit(sensor):
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

	var is_vaultable: bool = bool(sensor.get("is_vaultable", false))
	var landing_ok: bool = bool(sensor.get("vault_landing_ok", false))
	var landing_free: bool = bool(sensor.get("landing_free", false))

	# Altura medida por la sonda: reglas por altura (medio / alto / techo duro)
	var height: float = float(sensor.get("barrier_height", -1.0))
	if height > 0.0:
		if (
			not pressing_vaultable
			or not bool(sensor.get("climbable", false))
			or not landing_ok
			or not landing_free
			or height > arch.max_climb_height # techo duro: ni con pila se supera
		):
			rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
			return false
		var hold: float
		if height <= arch.max_hop_height:
			# Medio: se vuelca solo tras una breve espera; la multitud detrás acorta la espera.
			hold = maxf(0.08, config.hop_hesitation_sec * (1.0 - 0.15 * float(crowd_behind)))
		else:
			# Alto: solo trepa si su alcance (base + agilidad + pila de zombis detrás) llega al borde.
			if height > climb_reach(rec, arch, crowd_behind, config):
				rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt)
				return false
			hold = config.climb_hold_sec
		rec.barrier_pressure_timer += dt
		return rec.barrier_pressure_timer >= hold

	# Sonda sin altura (compatibilidad): regla antigua de presión por multitud
	if not pressing_vaultable or not is_vaultable or not landing_ok or not landing_free:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

	# Presión total en el frente = este zombi (1) + compañeros empujando detrás
	var total_pressure: int = 1 + crowd_behind
	if total_pressure >= config.vault_crowd_threshold:
		rec.barrier_pressure_timer += dt
		if rec.barrier_pressure_timer >= config.vault_pressure_hold_sec:
			return true
	else:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt)

	return false


## True si el obstáculo de frente está aún lejos para empezar a cruzarlo (solo hay lugar para esquivar).
static func is_far_hit(sensor: Dictionary) -> bool:
	return float(sensor.get("hit_distance", -1.0)) > VAULT_TRIGGER_DISTANCE


## True si el arquetipo sabe cruzar obstáculos: vuelco (`can_vault`) o paso por encima (`steps_over_obstacles`).
static func can_cross(arch: ZombieArchetypeData) -> bool:
	return arch.can_vault or arch.steps_over_obstacles


## Decide cómo trata un pesado (`steps_over_obstacles`) un obstáculo escalable: 0 = pasar por encima,
## -1 = rodear por la izquierda, +1 = rodear por la derecha. Rodea si algún extremo está a menos de
## `step_around_max_extent` m del punto de choque (elige el más cercano); sin medida, lo cruza.
static func step_around_dir(sensor: Dictionary, config: ZombieHordeConfigData) -> float:
	var left: float = float(sensor.get("extent_left", -1.0))
	var right: float = float(sensor.get("extent_right", -1.0))
	if left < 0.0 or right < 0.0:
		return 0.0
	if minf(left, right) >= config.step_around_max_extent:
		return 0.0
	return -1.0 if left <= right else 1.0


## Alcance (m) para trepar: base de salto + bonus si es ágil + pila de zombis detrás. Nunca pasa del techo duro.
static func climb_reach(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	crowd_behind: int,
	config: ZombieHordeConfigData
) -> float:
	var pile: float = float(mini(crowd_behind, config.pile_max_count)) * config.pile_height_per_zombie
	var agile: float = config.agile_climb_bonus if rec.agile_dodger else 0.0
	return minf(arch.max_climb_height, arch.max_hop_height + agile + pile)


## Radio de ruido (m) del choque contra un obstáculo según su tipo (`EntityTags.META_OBSTACLE_KIND`).
static func barrier_noise_radius(kind: StringName, config: ZombieHordeConfigData) -> float:
	match kind:
		EntityTags.OBSTACLE_KIND_FENCE:
			return config.barrier_noise_fence
		EntityTags.OBSTACLE_KIND_BARRICADE:
			return config.barrier_noise_barricade
		EntityTags.OBSTACLE_KIND_VEHICLE:
			return config.barrier_noise_vehicle
	return config.barrier_noise_default


## True si la sonda midió un escalable con altura dentro del techo duro (aunque aún no llegue a él).
static func is_climb_candidate(arch: ZombieArchetypeData, sensor: Dictionary) -> bool:
	var h: float = float(sensor.get("barrier_height", -1.0))
	return bool(sensor.get("climbable", false)) and h > 0.0 and h <= arch.max_climb_height


## Los obstáculos altos alargan el vuelco (hasta `climb_duration_scale_max` en el techo duro).
static func duration_scale_for(arch: ZombieArchetypeData, sensor: Dictionary, config: ZombieHordeConfigData) -> float:
	var h: float = float(sensor.get("barrier_height", -1.0))
	if arch.steps_over_obstacles:
		return config.step_over_duration_scale
	if h <= arch.max_hop_height:
		return 1.0
	var span: float = maxf(0.05, arch.max_climb_height - arch.max_hop_height)
	return lerpf(1.0, config.climb_duration_scale_max, clampf((h - arch.max_hop_height) / span, 0.0, 1.0))


## True si el obstáculo escalable medido es lo bastante bajo para cruzarlo sin ayuda de la horda.
## Sin `barrier_height` en la sonda (-1) se conserva la regla antigua de presión por multitud.
static func is_hoppable_alone(arch: ZombieArchetypeData, sensor: Dictionary) -> bool:
	var h: float = float(sensor.get("barrier_height", -1.0))
	return h > 0.0 and h <= arch.max_hop_height


static func start_vault(
	rec: ZombieRecord,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: ZombieHordeConfigData,
	duration_scale: float = 1.0,
	graceful: bool = false
) -> void:
	rec.vault_graceful = graceful
	rec.ai_state = ZombieStateMachine.AiState.VAULTING
	rec.vault_start = rec.position
	rec.vault_end = landing_pos
	# Para el vuelco, `vault_peak_y` guarda la altura del borde del obstáculo.
	rec.vault_peak_y = barrier_top_y
	rec.vault_progress = 0.0
	rec.vault_duration = maxf(0.25, config.vault_duration * maxf(0.5, duration_scale))
	rec.barrier_pressure_timer = 0.0
	rec.desired_velocity = Vector3.ZERO
	rec.attack_pending = false
	var dir: Vector3 = MathUtils.flat_direction(landing_pos - rec.position)
	if dir.length_squared() > 0.001:
		rec.yaw = atan2(-dir.x, -dir.z)


static func step_vault(
	rec: ZombieRecord,
	dt: float,
	rng: RandomNumberGenerator,
	config: ZombieHordeConfigData
) -> bool:
	var dur: float = maxf(0.20, rec.vault_duration)
	rec.vault_progress = minf(1.0, rec.vault_progress + dt / dur)
	if rec.vault_graceful:
		rec.position = SteeringNavUtils.compute_step_over_position(rec.vault_start, rec.vault_end, rec.vault_peak_y, rec.vault_progress)
	else:
		rec.position = SteeringNavUtils.compute_tumble_position(rec.vault_start, rec.vault_end, rec.vault_peak_y, rec.vault_progress)
	rec.desired_velocity = Vector3.ZERO

	if rec.vault_progress < 1.0:
		return false

	rec.position = rec.vault_end
	rec.vault_progress = 0.0
	rec.vault_duration = 0.0
	rec.vault_cooldown_timer = config.vault_cooldown_sec

	# Un pesado baja con aplomo: sigue su camino sin tropezar ni recibir daño
	if rec.vault_graceful:
		rec.vault_graceful = false
		rec.ai_state = ZombieStateMachine.AiState.CHASE if rec.target_id != &"" else ZombieStateMachine.AiState.WANDER
		if rec.target_id != &"":
			rec.alert_timer = maxf(rec.alert_timer, 5.0)
		return true

	# Caídas desde mucha altura siempre derriban y cuestan más levantarse
	var fall_height: float = rec.vault_peak_y - rec.vault_end.y
	var hard_fall: bool = fall_height > config.hard_fall_height
	if hard_fall:
		rec.hp = maxf(0.0, rec.hp - fall_damage(fall_height, config))
	if hard_fall or rng.randf() < config.vault_stumble_knockdown_chance:
		rec.ai_state = ZombieStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = maxf(0.4, config.vault_stumble_duration * (1.5 if hard_fall else 1.0))
	elif rec.target_id != &"":
		rec.ai_state = ZombieStateMachine.AiState.CHASE
		rec.alert_timer = maxf(rec.alert_timer, 5.0)
	else:
		rec.ai_state = ZombieStateMachine.AiState.WANDER

	return true


static func start_crossing(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: ZombieHordeConfigData,
	duration_scale: float = 1.0
) -> void:
	var immune_kd: bool = (arch != null and arch.immune_to_fall_knockdown)
	var step_over: bool = (arch != null and arch.steps_over_obstacles)
	rec.ai_state = ZombieStateMachine.AiState.CROSSING
	rec.vault_graceful = immune_kd or step_over
	rec.crossing_knockdown_sec = 0.0 if immune_kd else config.crossing_knockdown_sec
	rec.vault_start = rec.position
	rec.vault_end = landing_pos
	rec.vault_peak_y = barrier_top_y
	rec.vault_progress = 0.0
	rec.vault_duration = maxf(0.25, config.vault_duration * maxf(0.5, duration_scale))
	rec.barrier_pressure_timer = 0.0
	rec.barrier_target_id = &""
	rec.desired_velocity = Vector3.ZERO
	rec.attack_pending = false
	var dir: Vector3 = MathUtils.flat_direction(landing_pos - rec.position)
	if dir.length_squared() > 0.001:
		rec.yaw = atan2(-dir.x, -dir.z)


static func step_crossing(
	rec: ZombieRecord,
	dt: float,
	config: ZombieHordeConfigData
) -> bool:
	var dur: float = maxf(0.20, rec.vault_duration)
	rec.vault_progress = minf(1.0, rec.vault_progress + dt / dur)
	if rec.vault_graceful:
		rec.position = SteeringNavUtils.compute_step_over_position(rec.vault_start, rec.vault_end, rec.vault_peak_y, rec.vault_progress)
	else:
		rec.position = SteeringNavUtils.compute_tumble_position(rec.vault_start, rec.vault_end, rec.vault_peak_y, rec.vault_progress)
	rec.desired_velocity = Vector3.ZERO

	if rec.vault_progress < 1.0:
		return false

	rec.position = rec.vault_end
	rec.vault_progress = 0.0
	rec.vault_duration = 0.0
	rec.vault_cooldown_timer = config.vault_cooldown_sec
	rec.vault_graceful = false

	if rec.crossing_knockdown_sec > 0.0:
		rec.ai_state = ZombieStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = rec.crossing_knockdown_sec
	elif rec.target_id != &"":
		rec.ai_state = ZombieStateMachine.AiState.CHASE
		rec.alert_timer = maxf(rec.alert_timer, 5.0)
	else:
		rec.ai_state = ZombieStateMachine.AiState.WANDER

	return true


## Daño de una caída desde `fall_height` metros: solo cuenta lo que excede `hard_fall_height`.
static func fall_damage(fall_height: float, config: ZombieHordeConfigData) -> float:
	return maxf(0.0, fall_height - config.hard_fall_height) * config.fall_damage_per_meter


static func cancel_vault(rec: ZombieRecord) -> void:
	rec.vault_progress = 0.0
	rec.vault_duration = 0.0
	rec.vault_graceful = false
	rec.barrier_pressure_timer = 0.0
