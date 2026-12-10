class_name MutantVaultLogic
extends RefCounted

## Solo se inicia el cruce con el obstáculo a esta distancia (m) o menos: los mutados con sonda larga ya lo ven antes.
const VAULT_TRIGGER_DISTANCE: float = 1.7
## Escaleras verticales: segundos de montaje/desmontaje y velocidad de trepa (m/s).
const LADDER_MOUNT_SEC: float = 0.9
const LADDER_SPEED_MPS: float = 1.4
## Caída controlada: tiempo base del salto hacia fuera.
const DROP_BASE_SEC: float = 0.35

## Ciclo cinemático puro de desborde y salto sobre rejas/barricadas bajas (VAULTING),
## activado por presión de masa y con manejo explícito de casos límite.


static func should_trigger_vault(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	sensor: Dictionary,
	crowd_behind: int,
	pressing_vaultable: bool,
	dt: float,
	config: MutantHordeConfigData
) -> bool:
	if not can_cross(arch) or rec.is_dismembered or rec.vault_cooldown_timer > 0.0:
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

	if is_far_hit(sensor):
		rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
		return false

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
			# Alto: solo trepa si su alcance (base + agilidad + pila de mutados detrás) llega al borde.
			if height > climb_reach(rec, arch, crowd_behind, config):
				rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt)
				return false
			hold = config.climb_hold_sec
		rec.barrier_pressure_timer += dt
		return rec.barrier_pressure_timer >= hold

	# Sin altura medida no hay obstáculo cruzable.
	rec.barrier_pressure_timer = maxf(0.0, rec.barrier_pressure_timer - dt * 2.0)
	return false


## True si el obstáculo de frente está aún lejos para empezar a cruzarlo (solo hay lugar para esquivar).
static func is_far_hit(sensor: Dictionary) -> bool:
	return float(sensor.get("hit_distance", -1.0)) > VAULT_TRIGGER_DISTANCE


## True si el arquetipo sabe cruzar obstáculos: vuelco (`can_vault`) o paso por encima (`steps_over_obstacles`).
static func can_cross(arch: MutantArchetypeData) -> bool:
	return arch.can_vault or arch.steps_over_obstacles


## Decide cómo trata un pesado (`steps_over_obstacles`) un obstáculo escalable: 0 = pasar por encima,
## -1 = rodear por la izquierda, +1 = rodear por la derecha. Rodea si algún extremo está a menos de
## `step_around_max_extent` m del punto de choque (elige el más cercano); sin medida, lo cruza.
static func step_around_dir(sensor: Dictionary, config: MutantHordeConfigData) -> float:
	var left: float = float(sensor.get("extent_left", -1.0))
	var right: float = float(sensor.get("extent_right", -1.0))
	if left < 0.0 or right < 0.0:
		return 0.0
	if minf(left, right) >= config.step_around_max_extent:
		return 0.0
	return -1.0 if left <= right else 1.0


## Alcance (m) para trepar: base de salto + bonus si es ágil + pila de mutados detrás. Nunca pasa del techo duro.
static func climb_reach(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	crowd_behind: int,
	config: MutantHordeConfigData
) -> float:
	var pile: float = float(mini(crowd_behind, config.pile_max_count)) * config.pile_height_per_mutant
	var agile: float = config.agile_climb_bonus if rec.agile_dodger else 0.0
	return minf(arch.max_climb_height, arch.max_hop_height + agile + pile)


## Radio de ruido (m) del choque contra un obstáculo según su tipo (`EntityTags.META_OBSTACLE_KIND`).
static func barrier_noise_radius(kind: StringName, config: MutantHordeConfigData) -> float:
	match kind:
		EntityTags.OBSTACLE_KIND_FENCE:
			return config.barrier_noise_fence
		EntityTags.OBSTACLE_KIND_BARRICADE:
			return config.barrier_noise_barricade
		EntityTags.OBSTACLE_KIND_VEHICLE:
			return config.barrier_noise_vehicle
	return config.barrier_noise_default


## True si la sonda midió un escalable con altura dentro del techo duro (aunque aún no llegue a él).
static func is_climb_candidate(arch: MutantArchetypeData, sensor: Dictionary) -> bool:
	var h: float = float(sensor.get("barrier_height", -1.0))
	return bool(sensor.get("climbable", false)) and h > 0.0 and h <= arch.max_climb_height


## Los obstáculos altos alargan el vuelco (hasta `climb_duration_scale_max` en el techo duro).
static func duration_scale_for(arch: MutantArchetypeData, sensor: Dictionary, config: MutantHordeConfigData) -> float:
	var h: float = float(sensor.get("barrier_height", -1.0))
	if arch.steps_over_obstacles:
		return config.step_over_duration_scale
	if h <= arch.max_hop_height:
		return 1.0
	var span: float = maxf(0.05, arch.max_climb_height - arch.max_hop_height)
	return lerpf(1.0, config.climb_duration_scale_max, clampf((h - arch.max_hop_height) / span, 0.0, 1.0))


## True si el obstáculo escalable medido es lo bastante bajo para cruzarlo sin ayuda de la horda.
static func is_hoppable_alone(arch: MutantArchetypeData, sensor: Dictionary) -> bool:
	var h: float = float(sensor.get("barrier_height", -1.0))
	return h > 0.0 and h <= arch.max_hop_height


static func start_vault(
	rec: MutantRecord,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: MutantHordeConfigData,
	duration_scale: float = 1.0,
	graceful: bool = false
) -> void:
	rec.ai_state = MutantStateMachine.AiState.VAULTING
	# Para el vuelco, `peak_y` guarda la altura del borde del obstáculo.
	rec.traversal.begin(
		TraversalMotion.Style.STEP_OVER if graceful else TraversalMotion.Style.TUMBLE,
		rec.position, landing_pos, barrier_top_y,
		maxf(0.25, config.vault_duration * maxf(0.5, duration_scale))
	)
	rec.barrier_pressure_timer = 0.0
	rec.desired_velocity = Vector3.ZERO
	rec.attack_pending = false
	var dir: Vector3 = MathUtils.flat_direction(landing_pos - rec.position)
	if dir.length_squared() > 0.001:
		rec.yaw = atan2(-dir.x, -dir.z)


## Inicia el cruce de un enlace (vault o mantle) desde su extremo de entrada. Cruce controlado: sin vuelco.
static func start_link_traversal(rec: MutantRecord, link: TraversalLink, reverse: bool, config: MutantHordeConfigData) -> void:
	var entry: Vector3 = link.to_pos if reverse else link.from_pos
	var exit_pos: Vector3 = link.from_pos if reverse else link.to_pos
	var edge_h: float = maxf(0.0, link.edge_height(reverse))
	var start_pos: Vector3 = rec.position
	var style: TraversalMotion.Style = TraversalMotion.Style.ARC
	var peak_y: float = link.edge_y + 0.25
	var duration: float = config.vault_duration * (0.55 + 0.30 * edge_h)
	match link.kind:
		TraversalLink.Kind.MANTLE:
			style = TraversalMotion.Style.MANTLE
			peak_y = link.edge_y
		TraversalLink.Kind.LADDER:
			# Se monta desde el pie (o la cima) exacto de la escalera y la recorre a ritmo constante.
			style = TraversalMotion.Style.LADDER
			start_pos = Vector3(entry.x, entry.y, entry.z)
			peak_y = maxf(entry.y, exit_pos.y)
			duration = LADDER_MOUNT_SEC + link.height() / LADDER_SPEED_MPS
		TraversalLink.Kind.DROP:
			style = TraversalMotion.Style.DROP
			peak_y = rec.position.y
			duration = DROP_BASE_SEC + sqrt(2.0 * link.height() / 9.8)
	rec.ai_state = MutantStateMachine.AiState.VAULTING
	rec.traversal.begin(style, start_pos, exit_pos, peak_y, maxf(0.35, duration))
	rec.barrier_pressure_timer = 0.0
	rec.desired_velocity = Vector3.ZERO
	rec.attack_pending = false
	var dir: Vector3 = MathUtils.flat_direction(exit_pos - entry)
	if dir.length_squared() > 0.001:
		rec.yaw = atan2(-dir.x, -dir.z)


static func step_vault(
	rec: MutantRecord,
	dt: float,
	rng: RandomNumberGenerator,
	config: MutantHordeConfigData
) -> bool:
	var finished: bool = rec.traversal.step(dt)
	rec.position = rec.traversal.position()
	rec.desired_velocity = Vector3.ZERO

	if not finished:
		return false

	rec.position = rec.traversal.end
	var graceful: bool = rec.traversal.is_graceful()
	var was_drop: bool = rec.traversal.style == TraversalMotion.Style.DROP
	rec.traversal.clear()
	rec.vault_cooldown_timer = config.vault_cooldown_sec

	# Una caída controlada desde mucha altura sí hace daño y derriba, aunque el cruce sea "controlado".
	if graceful and was_drop and rec.traversal.start.y - rec.traversal.end.y > config.hard_fall_height:
		var drop_h: float = rec.traversal.start.y - rec.traversal.end.y
		rec.hp = maxf(0.0, rec.hp - fall_damage(drop_h, config))
		rec.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = maxf(0.4, config.vault_stumble_duration * 1.5)
		return true

	# Un pesado baja con aplomo: sigue su camino sin tropezar ni recibir daño
	if graceful:
		rec.ai_state = MutantStateMachine.AiState.CHASE if rec.target_id != &"" else MutantStateMachine.AiState.WANDER
		if rec.target_id != &"":
			rec.alert_timer = maxf(rec.alert_timer, 5.0)
		return true

	# Caídas desde mucha altura siempre derriban y cuestan más levantarse
	var fall_height: float = rec.traversal.peak_y - rec.traversal.end.y
	var hard_fall: bool = fall_height > config.hard_fall_height
	if hard_fall:
		rec.hp = maxf(0.0, rec.hp - fall_damage(fall_height, config))
	if hard_fall or rng.randf() < config.vault_stumble_knockdown_chance:
		rec.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = maxf(0.4, config.vault_stumble_duration * (1.5 if hard_fall else 1.0))
	elif rec.target_id != &"":
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.alert_timer = maxf(rec.alert_timer, 5.0)
	else:
		rec.ai_state = MutantStateMachine.AiState.WANDER

	return true


static func start_crossing(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	landing_pos: Vector3,
	barrier_top_y: float,
	config: MutantHordeConfigData,
	duration_scale: float = 1.0
) -> void:
	var immune_kd: bool = (arch != null and arch.immune_to_fall_knockdown)
	var step_over: bool = (arch != null and arch.steps_over_obstacles)
	rec.ai_state = MutantStateMachine.AiState.CROSSING
	rec.crossing_knockdown_sec = 0.0 if immune_kd else config.crossing_knockdown_sec
	rec.traversal.begin(
		TraversalMotion.Style.STEP_OVER if (immune_kd or step_over) else TraversalMotion.Style.TUMBLE,
		rec.position, landing_pos, barrier_top_y,
		maxf(0.25, config.vault_duration * maxf(0.5, duration_scale))
	)
	rec.barrier_pressure_timer = 0.0
	rec.barrier_target_id = &""
	rec.desired_velocity = Vector3.ZERO
	rec.attack_pending = false
	var dir: Vector3 = MathUtils.flat_direction(landing_pos - rec.position)
	if dir.length_squared() > 0.001:
		rec.yaw = atan2(-dir.x, -dir.z)


static func step_crossing(
	rec: MutantRecord,
	dt: float,
	config: MutantHordeConfigData
) -> bool:
	var finished: bool = rec.traversal.step(dt)
	rec.position = rec.traversal.position()
	rec.desired_velocity = Vector3.ZERO

	if not finished:
		return false

	rec.position = rec.traversal.end
	var graceful: bool = rec.traversal.is_graceful()
	rec.traversal.clear()
	rec.vault_cooldown_timer = config.vault_cooldown_sec

	if rec.crossing_knockdown_sec > 0.0:
		rec.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = rec.crossing_knockdown_sec
	elif rec.target_id != &"":
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.alert_timer = maxf(rec.alert_timer, 5.0)
	else:
		rec.ai_state = MutantStateMachine.AiState.WANDER

	return true


## Daño de una caída desde `fall_height` metros: solo cuenta lo que excede `hard_fall_height`.
static func fall_damage(fall_height: float, config: MutantHordeConfigData) -> float:
	return maxf(0.0, fall_height - config.hard_fall_height) * config.fall_damage_per_meter


static func cancel_vault(rec: MutantRecord) -> void:
	rec.traversal.clear()
	rec.barrier_pressure_timer = 0.0
