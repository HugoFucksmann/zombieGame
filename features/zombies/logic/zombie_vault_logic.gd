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
	if not pressing_vaultable or not is_vaultable or not landing_ok or not landing_free:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

	# Obstáculo medio: se vuelca solo tras una breve espera; la multitud detrás acorta la espera.
	if is_hoppable_alone(arch, sensor):
		var hold: float = maxf(0.08, config.hop_hesitation_sec * (1.0 - 0.15 * float(crowd_behind)))
		rec.barrier_pressure_timer += dt
		return rec.barrier_pressure_timer >= hold

	# Presión total en el frente = este zombi (1) + compañeros empujando detrás
	var total_pressure: int = 1 + crowd_behind
	if total_pressure >= config.vault_crowd_threshold:
		rec.barrier_pressure_timer += dt
		if rec.barrier_pressure_timer >= config.vault_pressure_hold_sec:
			return true
	else:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt)

	return false


## True si el obstáculo escalable medido es lo bastante bajo para cruzarlo sin ayuda de la horda.
## Sin `barrier_height` en la sonda (-1) se conserva la regla antigua de presión por multitud.
static func is_hoppable_alone(arch: ZombieArchetypeData, sensor: Dictionary) -> bool:
	var h: float = float(sensor.get("barrier_height", -1.0))
	return h > 0.0 and h <= arch.max_hop_height


static func start_vault(
	rec: ZombieRecord,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: ZombieHordeConfigData
) -> void:
	rec.ai_state = ZombieStateMachine.AiState.VAULTING
	rec.vault_start = rec.position
	rec.vault_end = landing_pos
	# Para el vuelco, `vault_peak_y` guarda la altura del borde del obstáculo.
	rec.vault_peak_y = barrier_top_y
	rec.vault_progress = 0.0
	rec.vault_duration = maxf(0.25, config.vault_duration)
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

	if rng.randf() < config.vault_stumble_knockdown_chance:
		rec.ai_state = ZombieStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = maxf(0.4, config.vault_stumble_duration)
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
