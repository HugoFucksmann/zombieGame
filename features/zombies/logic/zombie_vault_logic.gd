class_name ZombieVaultLogic
extends RefCounted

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
	if not arch.can_vault or rec.is_dismembered or rec.vault_cooldown_timer > 0.0:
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
	duration_scale: float = 1.0
) -> void:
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
	rec.position = SteeringNavUtils.compute_tumble_position(rec.vault_start, rec.vault_end, rec.vault_peak_y, rec.vault_progress)
	rec.desired_velocity = Vector3.ZERO

	if rec.vault_progress < 1.0:
		return false

	rec.position = rec.vault_end
	rec.vault_progress = 0.0
	rec.vault_duration = 0.0
	rec.vault_cooldown_timer = config.vault_cooldown_sec

	# Caídas desde mucha altura siempre derriban y cuestan más levantarse
	var fall_height: float = rec.vault_peak_y - rec.vault_end.y
	var hard_fall: bool = fall_height > config.hard_fall_height
	if hard_fall or rng.randf() < config.vault_stumble_knockdown_chance:
		rec.ai_state = ZombieStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = maxf(0.4, config.vault_stumble_duration * (1.5 if hard_fall else 1.0))
	elif rec.target_id != &"":
		rec.ai_state = ZombieStateMachine.AiState.CHASE
		rec.alert_timer = maxf(rec.alert_timer, 5.0)
	else:
		rec.ai_state = ZombieStateMachine.AiState.WANDER

	return true


static func cancel_vault(rec: ZombieRecord) -> void:
	rec.vault_progress = 0.0
	rec.vault_duration = 0.0
	rec.barrier_pressure_timer = 0.0
