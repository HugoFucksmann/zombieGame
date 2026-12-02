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

	# Presión total en el frente = este zombi (1) + compañeros empujando detrás
	var total_pressure: int = 1 + crowd_behind
	if total_pressure >= config.vault_crowd_threshold:
		rec.barrier_pressure_timer += dt
		if rec.barrier_pressure_timer >= config.vault_pressure_hold_sec:
			return true
	else:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt)

	return false


static func start_vault(
	rec: ZombieRecord,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: ZombieHordeConfigData
) -> void:
	rec.ai_state = ZombieStateMachine.AiState.VAULTING
	rec.vault_start = rec.position
	rec.vault_end = landing_pos
	rec.vault_peak_y = maxf(rec.position.y, maxf(landing_pos.y, barrier_top_y)) + config.vault_arc_height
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
	var t: float = rec.vault_progress

	var xz: Vector3 = rec.vault_start.lerp(rec.vault_end, t)
	var base_y: float = lerpf(rec.vault_start.y, rec.vault_end.y, t)
	var arc_lift: float = maxf(0.0, rec.vault_peak_y - base_y) * sin(t * PI)
	rec.position = Vector3(xz.x, base_y + arc_lift, xz.z)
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
