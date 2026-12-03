class_name ZombiePerceptionLogic
extends RefCounted

## Lógica pura de percepción de zombis: detección visual y por proximidad,
## confirmación gradual de avistamiento, grito de horda, reacción al ruido,
## foco de apuntado y verificación real de alcance cuerpo a cuerpo.

## Detección gradual: segundos para confirmar un avistamiento (cerca / en el límite de visión).
const REACTION_TIME_CLOSE: float = 0.35
const REACTION_TIME_FAR: float = 1.2
const AWARENESS_DECAY_PER_SEC: float = 0.6
## Radio en el que un zombi que avista alerta a los demás.
const SHOUT_RADIUS: float = 14.0


static func apply_noise(
	records: Dictionary,
	archetypes: Dictionary,
	hostility_enabled: bool,
	origin: Vector3,
	radius: float,
	source_id: StringName = &""
) -> int:
	## Alerta a todos los zombis cuyo radio auditivo alcance el sonido. Devuelve cantidad alertada.
	if not hostility_enabled or radius <= 0.0:
		return 0
	var alerted_count: int = 0
	var fallback_arch: ZombieArchetypeData = (archetypes.values()[0] as ZombieArchetypeData) if not archetypes.is_empty() else ZombieArchetypeData.new()
	for rec_var: Variant in records.values():
		var rec := rec_var as ZombieRecord
		if rec == null or rec.is_dead or not ZombieStateMachine.can_detect(rec.ai_state):
			continue
		if rec.ai_state == ZombieStateMachine.AiState.ATTACK:
			continue
		var arch: ZombieArchetypeData = (archetypes[rec.archetype_id] as ZombieArchetypeData) if archetypes.has(rec.archetype_id) else fallback_arch
		var eff_radius: float = radius * arch.hearing_sensitivity
		var dist_sq: float = SimLod.flat_distance_sq(rec.position, origin)
		if rec.ai_state == ZombieStateMachine.AiState.CHASE and rec.target_id != &"":
			# No robar objetivo a otra fuente; pero si el mismo objetivo perseguido hace ruido tras perder visión, actualizar su última posición
			if source_id == rec.target_id and rec.alert_timer < 6.5 and dist_sq <= eff_radius * eff_radius:
				rec.target_pos = origin
				rec.alert_timer = maxf(rec.alert_timer, 6.0)
				alerted_count += 1
			continue
		if dist_sq <= eff_radius * eff_radius:
			rec.investigate_pos = origin
			rec.investigate_timer = 7.5
			if rec.ai_state == ZombieStateMachine.AiState.IDLE or rec.ai_state == ZombieStateMachine.AiState.WANDER:
				rec.ai_state = ZombieStateMachine.AiState.INVESTIGATE
				alerted_count += 1
			elif rec.ai_state == ZombieStateMachine.AiState.INVESTIGATE:
				alerted_count += 1
			if source_id != &"" and dist_sq <= (arch.sight_range * 1.15) * (arch.sight_range * 1.15):
				rec.target_id = source_id
				rec.target_pos = origin
				rec.alert_timer = 7.0
	return alerted_count


static func step_perception(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	records: Dictionary,
	hostility_enabled: bool,
	los_checker: Callable,
	config: ZombieHordeConfigData
) -> void:
	if not hostility_enabled:
		rec.target_id = &""
		rec.last_assigned_target_id = &""
		rec.awareness = 0.0
		rec.alert_timer = 0.0
		rec.investigate_timer = 0.0
		rec.attack_pending = false
		if (
			rec.ai_state == ZombieStateMachine.AiState.CHASE
			or rec.ai_state == ZombieStateMachine.AiState.ATTACK
			or rec.ai_state == ZombieStateMachine.AiState.INVESTIGATE
		):
			rec.ai_state = ZombieStateMachine.AiState.WANDER
		return

	var best_target: Dictionary = {}
	if not targets.is_empty():
		best_target = _find_detected_target(rec, arch, targets, los_checker)
	var engaged: bool = (
		rec.ai_state == ZombieStateMachine.AiState.CHASE
		or rec.ai_state == ZombieStateMachine.AiState.ATTACK
	)
	if not engaged:
		rec.alert_timer = maxf(0.0, rec.alert_timer - dt)

	if not best_target.is_empty():
		# Un avistamiento nuevo requiere acumular conciencia; si ya está en combate o fue
		# alertado (ruido, daño) por ese mismo objetivo, reacciona al instante.
		var pre_alerted: bool = rec.alert_timer > 0.0 and rec.target_id == best_target["id"]
		var aware: bool = engaged or pre_alerted or _accumulate_awareness(rec, arch, best_target, dt)
		if aware:
			rec.awareness = 1.0
			rec.target_id = best_target["id"]
			rec.target_pos = best_target["pos"]
			rec.alert_timer = 7.0
			ZombieTacticsLogic.ensure_role_for_target(rec, arch, rec.target_id, records, config)
			if rec.ai_state != ZombieStateMachine.AiState.ATTACK:
				rec.ai_state = ZombieStateMachine.AiState.CHASE
			if not engaged:
				_alert_nearby(rec, best_target["pos"], records)
		else:
			# Sospecha: se acerca con cautela hacia lo que cree haber visto
			rec.investigate_pos = best_target["pos"]
			rec.investigate_timer = 3.0
			if rec.ai_state == ZombieStateMachine.AiState.IDLE or rec.ai_state == ZombieStateMachine.AiState.WANDER:
				rec.ai_state = ZombieStateMachine.AiState.INVESTIGATE
	elif engaged:
		# Sin contacto visual NO se actualiza target_pos con la posición real: el zombi
		# va a la última posición vista y, si no ve a nadie, pasa a investigar.
		rec.alert_timer -= dt
		var to_last_seen: Vector3 = rec.target_pos - rec.position
		to_last_seen.y = 0.0
		var reached_last_seen: bool = to_last_seen.length_squared() <= 1.2 * 1.2
		if rec.alert_timer > 0.0 and not reached_last_seen and rec.target_id != &"":
			ZombieTacticsLogic.ensure_role_for_target(rec, arch, rec.target_id, records, config)
		else:
			rec.investigate_pos = rec.target_pos
			rec.investigate_timer = 5.0
			rec.target_id = &""
			rec.last_assigned_target_id = &""
			rec.ai_state = ZombieStateMachine.AiState.INVESTIGATE
	else:
		rec.awareness = maxf(0.0, rec.awareness - AWARENESS_DECAY_PER_SEC * dt)


static func is_aimed_at(zombie_pos: Vector3, aim_focuses: Dictionary) -> bool:
	if aim_focuses.is_empty():
		return false
	for focus_var: Variant in aim_focuses.values():
		var focus := focus_var as Dictionary
		var origin: Vector3 = focus.get("origin", Vector3.ZERO)
		var dir: Vector3 = focus.get("dir", Vector3.ZERO)
		var to_z := Vector3(zombie_pos.x - origin.x, 0.0, zombie_pos.z - origin.z)
		var d_sq: float = to_z.length_squared()
		if d_sq < 2.0 * 2.0 or d_sq > 16.0 * 16.0:
			continue
		var z_dir: Vector3 = to_z / sqrt(d_sq)
		if dir.dot(z_dir) >= 0.88:
			return true
	return false


## Posición real del objetivo del zombi si está al alcance del golpe y con línea de visión; si no, null.
static func live_target_pos_in_reach(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	targets: Array[Dictionary],
	los_checker: Callable
) -> Variant:
	for t: Dictionary in targets:
		if t["id"] != rec.target_id:
			continue
		var pos: Vector3 = t["pos"]
		var flat := Vector3(pos.x - rec.position.x, 0.0, pos.z - rec.position.z)
		if flat.length() > arch.attack_range + 0.45:
			return null
		if los_checker.is_valid() and not bool(los_checker.call(rec.position, pos)):
			return null
		return pos
	return null


static func _find_detected_target(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	targets: Array[Dictionary],
	los_checker: Callable
) -> Dictionary:
	var best: Dictionary = {}
	var best_dist_sq: float = INF
	var fwd := Vector3(-sin(rec.yaw), 0.0, -cos(rec.yaw))

	for t: Dictionary in targets:
		var t_pos: Vector3 = t["pos"]
		var vis_mult: float = clampf(float(t.get("visibility_mult", 1.0)), 0.35, 1.5)
		var eff_sight: float = arch.sight_range * vis_mult
		var eff_prox: float = arch.proximity_sense_range * lerpf(1.0, vis_mult, 0.5)
		var to_t: Vector3 = t_pos - rec.position
		to_t.y = 0.0
		var d_sq: float = to_t.length_squared()
		if d_sq > eff_sight * eff_sight:
			continue

		var detected: bool = false
		if d_sq <= eff_prox * eff_prox:
			detected = true
		elif d_sq > 0.01:
			var dir: Vector3 = to_t / sqrt(d_sq)
			# Cono de visión amplio hacia adelante (~200°)
			if fwd.dot(dir) >= -0.20:
				detected = true

		if detected and los_checker.is_valid():
			if not bool(los_checker.call(rec.position, t_pos)):
				detected = false

		if detected and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = t
	return best


## Sube la conciencia del zombi sobre un objetivo avistado. Devuelve true al alcanzar 1.0.
## Dentro del rango de proximidad es instantáneo; más lejos tarda más (y más aún si el objetivo es sigiloso).
static func _accumulate_awareness(
	rec: ZombieRecord,
	arch: ZombieArchetypeData,
	target: Dictionary,
	dt: float
) -> bool:
	var vis_mult: float = clampf(float(target.get("visibility_mult", 1.0)), 0.35, 1.5)
	var eff_prox: float = arch.proximity_sense_range * lerpf(1.0, vis_mult, 0.5)
	var t_pos: Vector3 = target["pos"]
	var dist: float = sqrt(SimLod.flat_distance_sq(rec.position, t_pos))
	if dist <= eff_prox:
		rec.awareness = 1.0
		return true
	var eff_sight: float = maxf(0.1, arch.sight_range * vis_mult)
	var reaction: float = lerpf(REACTION_TIME_CLOSE, REACTION_TIME_FAR, clampf(dist / eff_sight, 0.0, 1.0)) / vis_mult
	rec.awareness = minf(1.0, rec.awareness + dt / maxf(0.05, reaction))
	return rec.awareness >= 1.0


## Grito de la horda: al avistar un zombi a un objetivo, los cercanos desocupados van a investigar.
static func _alert_nearby(source: ZombieRecord, pos: Vector3, records: Dictionary) -> void:
	var r_sq: float = SHOUT_RADIUS * SHOUT_RADIUS
	for other_var: Variant in records.values():
		var other := other_var as ZombieRecord
		if other == null or other == source or other.is_dead or not ZombieStateMachine.can_detect(other.ai_state):
			continue
		if other.ai_state == ZombieStateMachine.AiState.CHASE or other.ai_state == ZombieStateMachine.AiState.ATTACK:
			continue
		if SimLod.flat_distance_sq(other.position, source.position) > r_sq:
			continue
		other.investigate_pos = pos
		other.investigate_timer = 7.0
		other.awareness = maxf(other.awareness, 0.6)
		if other.ai_state == ZombieStateMachine.AiState.IDLE or other.ai_state == ZombieStateMachine.AiState.WANDER:
			other.ai_state = ZombieStateMachine.AiState.INVESTIGATE
