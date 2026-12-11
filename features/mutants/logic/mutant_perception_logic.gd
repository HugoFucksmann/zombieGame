class_name MutantPerceptionLogic
extends RefCounted

## Lógica pura de percepción de mutados: detección visual y por proximidad,
## modulación por clima/visibilidad y fase horaria (día/amanecer/atardecer/noche),
## confirmación gradual de avistamiento, grito de horda, reacción al ruido,
## foco de apuntado y verificación real de alcance cuerpo a cuerpo.

## Detección gradual: segundos para confirmar un avistamiento (cerca / en el límite de visión).
const REACTION_TIME_CLOSE: float = 0.35
const REACTION_TIME_FAR: float = 1.2
const AWARENESS_DECAY_PER_SEC: float = 0.6
## Radio en el que un mutado que avista alerta a los demás.
const SHOUT_RADIUS: float = 14.0

const PHASE_DAWN: StringName = &"dawn"
const PHASE_DAY: StringName = &"day"
const PHASE_DUSK: StringName = &"dusk"
const PHASE_NIGHT: StringName = &"night"
const WEATHER_HEAVY_FOG: StringName = &"heavy_fog"
const TARGET_EYE_HEIGHT: float = 1.35
## Un objetivo más alto que esto sobre el mutado está en otra plataforma.
const ELEVATED_TARGET_DY_M: float = 1.85


static func compute_eye_height(arch: MutantArchetypeData, is_dismembered: bool = false) -> float:
	var h: float = arch.body_height if arch != null else 1.75
	if is_dismembered:
		return clampf(h * 0.35, 0.45, 0.75)
	if arch != null and arch.clip_profile == &"crawler":
		return clampf(h * 0.58, 0.45, 0.85)
	return clampf(h * 0.78, 0.75, 1.75)


static func compute_environment_modifiers(
	phase_id: StringName,
	weather_id: StringName,
	visibility_factor: float,
	config: MutantHordeConfigData = null
) -> Dictionary:
	var cfg: MutantHordeConfigData = config if config != null else MutantHordeConfigData.new()
	if not cfg.env_perception_enabled:
		return {
			"phase_sight_mult": 1.0,
			"weather_sight_mult": 1.0,
			"sight_mult": 1.0,
			"hearing_mult": 1.0,
			"flashlight_darkness_negation": 0.0,
			"min_env_sight_mult": 0.35,
		}

	var phase_sight: float = cfg.day_sight_mult
	var phase_hearing: float = 1.0
	match phase_id:
		PHASE_NIGHT:
			phase_sight = cfg.night_sight_mult
			phase_hearing = cfg.night_hearing_mult
		PHASE_DAWN, PHASE_DUSK:
			phase_sight = cfg.twilight_sight_mult
			phase_hearing = cfg.twilight_hearing_mult
		_:
			phase_sight = cfg.day_sight_mult
			phase_hearing = 1.0

	var weather_sight: float = clampf(visibility_factor, 0.35, 1.25)
	var weather_hearing: float = 1.0
	if weather_sight < 0.80:
		var fog_t: float = clampf((0.80 - weather_sight) / 0.24, 0.0, 1.0)
		weather_hearing = lerpf(1.0, cfg.heavy_fog_hearing_mult, fog_t)
	elif weather_id == WEATHER_HEAVY_FOG:
		weather_hearing = cfg.heavy_fog_hearing_mult

	var combined_sight: float = maxf(cfg.min_env_sight_mult, phase_sight * weather_sight)
	var combined_hearing: float = clampf(phase_hearing * weather_hearing, 0.5, 1.6)
	return {
		"phase_sight_mult": phase_sight,
		"weather_sight_mult": weather_sight,
		"sight_mult": combined_sight,
		"hearing_mult": combined_hearing,
		"flashlight_darkness_negation": cfg.flashlight_darkness_negation,
		"min_env_sight_mult": cfg.min_env_sight_mult,
	}


static func compute_target_sight_scale(target: Dictionary, env_modifiers: Dictionary) -> float:
	var target_vis: float = clampf(float(target.get("visibility_mult", 1.0)), 0.35, 1.5)
	if env_modifiers.is_empty():
		return target_vis

	var phase_sight: float = float(env_modifiers.get("phase_sight_mult", 1.0))
	var weather_sight: float = float(env_modifiers.get("weather_sight_mult", 1.0))
	var min_env: float = float(env_modifiers.get("min_env_sight_mult", 0.35))
	if bool(target.get("flashlight_on", false)) and phase_sight < 1.0:
		var neg: float = clampf(float(env_modifiers.get("flashlight_darkness_negation", 0.75)), 0.0, 1.0)
		phase_sight = lerpf(phase_sight, 1.0, neg)

	var env_sight: float = maxf(min_env, phase_sight * weather_sight)
	return clampf(target_vis * env_sight, 0.25, 1.6)


static func apply_noise(
	records: Dictionary,
	archetypes: Dictionary,
	hostility_enabled: bool,
	origin: Vector3,
	radius: float,
	source_id: StringName = &"",
	env_hearing_mult: float = 1.0
) -> int:
	## Alerta a todos los mutados cuyo radio auditivo alcance el sonido. Devuelve cantidad alertada.
	if not hostility_enabled or radius <= 0.0:
		return 0
	var hearing_scale: float = clampf(env_hearing_mult, 0.5, 1.6)
	var alerted_count: int = 0
	var fallback_arch: MutantArchetypeData = (archetypes.values()[0] as MutantArchetypeData) if not archetypes.is_empty() else MutantArchetypeData.new()
	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead or not MutantStateMachine.can_detect(rec.ai_state):
			continue
		if rec.ai_state == MutantStateMachine.AiState.ATTACK:
			continue
		var arch: MutantArchetypeData = (archetypes[rec.archetype_id] as MutantArchetypeData) if archetypes.has(rec.archetype_id) else fallback_arch
		var eff_radius: float = radius * arch.hearing_sensitivity * hearing_scale
		var dist_sq: float = SimLod.flat_distance_sq(rec.position, origin)
		if rec.ai_state == MutantStateMachine.AiState.CHASE and rec.target_id != &"":
			# No robar objetivo a otra fuente; pero si el mismo objetivo perseguido hace ruido tras perder visión, actualizar su última posición
			if source_id == rec.target_id and rec.alert_timer < 6.5 and dist_sq <= eff_radius * eff_radius:
				rec.target_pos = origin
				rec.alert_timer = maxf(rec.alert_timer, 6.0)
				alerted_count += 1
			continue
		if dist_sq <= eff_radius * eff_radius:
			rec.investigate_pos = origin
			rec.investigate_timer = 7.5
			if rec.ai_state == MutantStateMachine.AiState.IDLE or rec.ai_state == MutantStateMachine.AiState.WANDER:
				rec.ai_state = MutantStateMachine.AiState.INVESTIGATE
				alerted_count += 1
			elif rec.ai_state == MutantStateMachine.AiState.INVESTIGATE:
				alerted_count += 1
			var lock_range: float = arch.sight_range * 1.15 * lerpf(1.0, hearing_scale, 0.5)
			if source_id != &"" and dist_sq <= lock_range * lock_range:
				rec.target_id = source_id
				rec.target_pos = origin
				rec.alert_timer = 7.0
	return alerted_count


static func step_perception(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	records: Dictionary,
	hostility_enabled: bool,
	los_checker: Callable,
	config: MutantHordeConfigData,
	env_modifiers: Dictionary = {},
	nav_graph: BaseNavGraphLogic = null
) -> void:
	if not hostility_enabled:
		rec.target_id = &""
		rec.last_assigned_target_id = &""
		rec.awareness = 0.0
		rec.alert_timer = 0.0
		rec.investigate_timer = 0.0
		rec.attack_pending = false
		rec.los_cache.clear()
		if (
			rec.ai_state == MutantStateMachine.AiState.CHASE
			or rec.ai_state == MutantStateMachine.AiState.ATTACK
			or rec.ai_state == MutantStateMachine.AiState.INVESTIGATE
		):
			rec.ai_state = MutantStateMachine.AiState.WANDER
		return

	if not rec.los_cache.is_empty():
		for entry_var: Variant in rec.los_cache.values():
			var entry := entry_var as Dictionary
			var rem: float = float(entry.get("timer", 0.0))
			if rem > 0.0:
				entry["timer"] = maxf(0.0, rem - dt)

	var best_target: Dictionary = {}
	if not targets.is_empty():
		best_target = _find_detected_target(rec, arch, targets, los_checker, env_modifiers, nav_graph)
	var engaged: bool = (
		rec.ai_state == MutantStateMachine.AiState.CHASE
		or rec.ai_state == MutantStateMachine.AiState.ATTACK
	)
	if not engaged:
		rec.alert_timer = maxf(0.0, rec.alert_timer - dt)

	if not best_target.is_empty():
		# Un avistamiento nuevo requiere acumular conciencia; si ya está en combate o fue
		# alertado (ruido, daño) por ese mismo objetivo, reacciona al instante.
		var pre_alerted: bool = rec.alert_timer > 0.0 and rec.target_id == best_target["id"]
		var aware: bool = engaged or pre_alerted or _accumulate_awareness(rec, arch, best_target, dt, env_modifiers)
		if aware:
			rec.awareness = 1.0
			rec.target_id = best_target["id"]
			rec.target_pos = best_target["pos"]
			rec.alert_timer = 7.0
			MutantTacticsLogic.ensure_role_for_target(rec, arch, rec.target_id, records, config)
			if rec.ai_state != MutantStateMachine.AiState.ATTACK:
				rec.ai_state = MutantStateMachine.AiState.CHASE
			if not engaged:
				var shout_scale: float = clampf(float(env_modifiers.get("hearing_mult", 1.0)), 0.7, 1.4)
				_alert_nearby(rec, best_target["pos"], records, SHOUT_RADIUS * shout_scale)
		else:
			# Sospecha: se acerca con cautela hacia lo que cree haber visto
			rec.investigate_pos = best_target["pos"]
			rec.investigate_timer = 3.0
			if rec.ai_state == MutantStateMachine.AiState.IDLE or rec.ai_state == MutantStateMachine.AiState.WANDER:
				rec.ai_state = MutantStateMachine.AiState.INVESTIGATE
	elif engaged:
		# Sin contacto visual NO se actualiza target_pos con la posición real: el mutado
		# va a la última posición vista y, si no ve a nadie, pasa a investigar.
		rec.alert_timer -= dt
		var to_last_seen: Vector3 = rec.target_pos - rec.position
		# "Llegó" exige también el mismo nivel: al pie de una escalera, justo debajo del objetivo, aún no llegó.
		var same_level: bool = absf(to_last_seen.y) <= 1.5
		to_last_seen.y = 0.0
		var reached_last_seen: bool = same_level and to_last_seen.length_squared() <= 1.2 * 1.2
		if rec.barrier_target_id != &"" or (rec.alert_timer > 0.0 and not reached_last_seen and rec.target_id != &""):
			MutantTacticsLogic.ensure_role_for_target(rec, arch, rec.target_id, records, config)
		else:
			rec.investigate_pos = rec.target_pos
			rec.investigate_timer = 5.0
			rec.target_id = &""
			rec.last_assigned_target_id = &""
			rec.ai_state = MutantStateMachine.AiState.INVESTIGATE
	else:
		rec.awareness = maxf(0.0, rec.awareness - AWARENESS_DECAY_PER_SEC * dt)


static func is_aimed_at(mutant_pos: Vector3, aim_focuses: Dictionary) -> bool:
	if aim_focuses.is_empty():
		return false
	for focus_var: Variant in aim_focuses.values():
		var focus := focus_var as Dictionary
		var origin: Vector3 = focus.get("origin", Vector3.ZERO)
		var dir: Vector3 = focus.get("dir", Vector3.ZERO)
		var to_z := Vector3(mutant_pos.x - origin.x, 0.0, mutant_pos.z - origin.z)
		var d_sq: float = to_z.length_squared()
		if d_sq < 2.0 * 2.0 or d_sq > 16.0 * 16.0:
			continue
		var z_dir: Vector3 = to_z / sqrt(d_sq)
		if dir.dot(z_dir) >= 0.88:
			return true
	return false


## Posición real del objetivo del mutado si está al alcance del golpe y con línea de visión; si no, null.
static func live_target_pos_in_reach(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	targets: Array[Dictionary],
	los_checker: Callable
) -> Variant:
	for t: Dictionary in targets:
		if t["id"] != rec.target_id:
			continue
		var pos: Vector3 = t["pos"]
		if absf(pos.y - rec.position.y) > 1.85:
			return null
		var flat := Vector3(pos.x - rec.position.x, 0.0, pos.z - rec.position.z)
		if flat.length() > arch.attack_range + 0.45:
			return null
		if los_checker.is_valid():
			var eye_y: float = compute_eye_height(arch, rec.is_dismembered)
			var eye_from: Vector3 = rec.position + Vector3(0.0, eye_y, 0.0)
			var eye_to: Vector3 = pos + Vector3(0.0, TARGET_EYE_HEIGHT, 0.0)
			if not bool(los_checker.call(eye_from, eye_to)):
				return null
		return pos
	return null


## Punto al que apunta la línea de visión. Si el objetivo está en una plataforma por encima (pasarela, rampa),
## el piso taparía siempre el rayo: el mutado lo "oye" y mira a la vertical bajo sus pies, a su misma altura.
static func los_target_point(mutant_pos: Vector3, eye_from: Vector3, target_pos: Vector3) -> Vector3:
	if target_pos.y - mutant_pos.y > ELEVATED_TARGET_DY_M:
		return Vector3(target_pos.x, eye_from.y, target_pos.z)
	return target_pos + Vector3(0.0, TARGET_EYE_HEIGHT, 0.0)


static func _find_detected_target(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	targets: Array[Dictionary],
	los_checker: Callable,
	env_modifiers: Dictionary = {},
	nav_graph: BaseNavGraphLogic = null
) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = INF
	var use_nav_cost: bool = (nav_graph != null and nav_graph.has_data())
	var fwd := Vector3(-sin(rec.yaw), 0.0, -cos(rec.yaw))

	for t: Dictionary in targets:
		var t_pos: Vector3 = t["pos"]
		var vis_scale: float = compute_target_sight_scale(t, env_modifiers)
		var eff_sight: float = arch.sight_range * vis_scale
		var eff_prox: float = arch.proximity_sense_range * lerpf(1.0, clampf(vis_scale, 0.45, 1.5), 0.5)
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
			var t_id: StringName = t["id"] as StringName
			var los_ok: bool = false
			var cached: Variant = rec.los_cache.get(t_id, null)
			if rec.lod_tier == SimLod.Tier.NEAR and cached is Dictionary and float((cached as Dictionary).get("timer", 0.0)) > 0.0:
				los_ok = bool((cached as Dictionary).get("ok", false))
			else:
				var eye_y: float = compute_eye_height(arch, rec.is_dismembered)
				var eye_from: Vector3 = rec.position + Vector3(0.0, eye_y, 0.0)
				var eye_to: Vector3 = los_target_point(rec.position, eye_from, t_pos)
				los_ok = bool(los_checker.call(eye_from, eye_to))
				if rec.lod_tier == SimLod.Tier.NEAR:
					# Ventana < 0.10 s: escalona 60 Hz en ~5 frames y expira en pasos de prueba (dt >= 0.1)
					var stagger: float = 0.075 + float(posmod(int(rec.mutant_id.hash()), 5)) * 0.005
					if cached is Dictionary:
						var c_dict := cached as Dictionary
						c_dict["ok"] = los_ok
						c_dict["timer"] = stagger
					else:
						rec.los_cache[t_id] = {"ok": los_ok, "timer": stagger}
			if not los_ok:
				detected = false

		if detected:
			var score: float = (
				nav_graph.get_target_route_cost(rec.position, t["id"] as StringName, t_pos) + sqrt(d_sq) * 0.005
				if use_nav_cost
				else d_sq
			)
			if score < best_score:
				best_score = score
				best = t
	return best


## Sube la conciencia del mutado sobre un objetivo avistado. Devuelve true al alcanzar 1.0.
## Dentro del rango de proximidad es instantáneo; más lejos tarda más (y más aún si hay niebla/oscuridad/sigilo).
static func _accumulate_awareness(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	target: Dictionary,
	dt: float,
	env_modifiers: Dictionary = {}
) -> bool:
	var vis_scale: float = compute_target_sight_scale(target, env_modifiers)
	var eff_prox: float = arch.proximity_sense_range * lerpf(1.0, clampf(vis_scale, 0.45, 1.5), 0.5)
	var t_pos: Vector3 = target["pos"]
	var dist: float = sqrt(SimLod.flat_distance_sq(rec.position, t_pos))
	if dist <= eff_prox:
		rec.awareness = 1.0
		return true
	var eff_sight: float = maxf(0.1, arch.sight_range * vis_scale)
	var reaction: float = lerpf(REACTION_TIME_CLOSE, REACTION_TIME_FAR, clampf(dist / eff_sight, 0.0, 1.0)) / maxf(0.35, vis_scale)
	rec.awareness = minf(1.0, rec.awareness + dt / maxf(0.05, reaction))
	return rec.awareness >= 1.0


## Grito de la horda: al avistar un mutado a un objetivo, los cercanos desocupados van a investigar.
static func _alert_nearby(
	source: MutantRecord,
	pos: Vector3,
	records: Dictionary,
	shout_radius: float = SHOUT_RADIUS
) -> void:
	var r_sq: float = shout_radius * shout_radius
	for other_var: Variant in records.values():
		var other := other_var as MutantRecord
		if other == null or other == source or other.is_dead or not MutantStateMachine.can_detect(other.ai_state):
			continue
		if other.ai_state == MutantStateMachine.AiState.CHASE or other.ai_state == MutantStateMachine.AiState.ATTACK:
			continue
		if SimLod.flat_distance_sq(other.position, source.position) > r_sq:
			continue
		other.investigate_pos = pos
		other.investigate_timer = 7.0
		other.awareness = maxf(other.awareness, 0.6)
		if other.ai_state == MutantStateMachine.AiState.IDLE or other.ai_state == MutantStateMachine.AiState.WANDER:
			other.ai_state = MutantStateMachine.AiState.INVESTIGATE
