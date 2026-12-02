class_name ZombieSimLogic
extends RefCounted

## Simulación pura coordinadora para hordas (200+ instancias) en 3 niveles SimLod:
## - NEAR: estado + steering táctico + vaulting por presión (física en ZombieActor3D).
## - MID:  separación espacial ligera y desplazamiento por roles a baja frecuencia.
## - FAR:  simulación espaciada en memoria sin render ni grilla.

const DEFAULT_NEAR_RADIUS: float = 44.0
const DEFAULT_MID_RADIUS: float = 115.0
const DEFAULT_MAX_NEAR_ACTIVE: int = 72
const MID_TICK_INTERVAL: float = 0.20
## Al llegar a un punto de investigación sin hallar a nadie, el zombi busca durante este tiempo (s) girando sobre sí mismo.
const SEARCH_DURATION: float = 2.5
const SEARCH_TURN_SPEED: float = 1.3
## Tiempo (s) que un zombi MID/FAR mantiene el lado elegido al rodear un muro.
const LIGHT_DETOUR_COMMIT: float = 1.4
const FAR_TICK_INTERVAL: float = 1.50

## Detección gradual: segundos para confirmar un avistamiento (cerca / en el límite de visión).
const REACTION_TIME_CLOSE: float = 0.35
const REACTION_TIME_FAR: float = 1.2
const AWARENESS_DECAY_PER_SEC: float = 0.6
## Radio en el que un zombi que avista alerta a los demás.
const SHOUT_RADIUS: float = 14.0

const HEADSHOT_DAMAGE_MULT: float = 2.20
const HEADSHOT_INSTANT_KILL_CHANCE: float = 0.25
const LEGS_DAMAGE_MULT: float = 0.65
const LEGS_KNOCKDOWN_CHANCE: float = 0.45
const LEGS_DISMEMBER_CHANCE: float = 0.35

enum HitZone {
	BODY = 0,
	HEAD = 1,
	LEGS = 2,
}

var near_radius: float = DEFAULT_NEAR_RADIUS
var mid_radius: float = DEFAULT_MID_RADIUS
## Opcional: corrige el desplazamiento de zombis MID/FAR (sin colisión física) para que no atraviesen paredes.
## Firma: func(from: Vector3, to: Vector3) -> Vector3. Lo inyecta el servicio (la lógica no conoce la física).
var move_blocker: Callable = Callable()
var fall_deaths: Array[Dictionary] = []
var max_near_active: int = DEFAULT_MAX_NEAR_ACTIVE
var hostility_enabled: bool = true
var safe_zone_center: Vector3 = Vector3.ZERO
var safe_zone_radius: float = 0.0

var config: ZombieHordeConfigData = ZombieHordeConfigData.new()
var spatial_grid: ZombieSpatialGridLogic = ZombieSpatialGridLogic.new()
var aim_focuses: Dictionary = {} # shooter_id -> {"origin": Vector3, "dir": Vector3}
var last_step_ai_usec: int = 0
## Choques contra obstáculos pendientes de emitir como ruido: {"origin": Vector3, "radius": float, "kind": StringName}.
## El nodo de servicio los vacía con `drain_barrier_events()` y los publica por EventBus.
var barrier_events: Array[Dictionary] = []
var _barrier_noise_cooldown: float = 0.0

var archetypes: Dictionary = {} # archetype_id -> ZombieArchetypeData
var records: Dictionary = {} # zombie_id -> ZombieRecord
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 2026) -> void:
	_rng.seed = seed_value


func register_archetype(data: ZombieArchetypeData) -> void:
	if data != null:
		archetypes[data.archetype_id] = data


func get_archetype(archetype_id: StringName) -> ZombieArchetypeData:
	if archetypes.has(archetype_id):
		return archetypes[archetype_id] as ZombieArchetypeData
	if not archetypes.is_empty():
		return archetypes.values()[0] as ZombieArchetypeData
	return ZombieArchetypeData.new()


func set_aim_focus(shooter_id: StringName, origin: Vector3, forward_dir: Vector3) -> void:
	var flat_dir: Vector3 = MathUtils.flat_direction(forward_dir)
	if shooter_id == &"" or flat_dir.length_squared() < 0.001:
		return
	aim_focuses[shooter_id] = {
		"origin": origin,
		"dir": flat_dir,
	}


func clear_aim_focus(shooter_id: StringName) -> void:
	aim_focuses.erase(shooter_id)


func spawn_zombie(
	zombie_id: StringName,
	archetype_id: StringName,
	spawn_pos: Vector3,
	variant_index: int = 0
) -> ZombieRecord:
	var arch: ZombieArchetypeData = get_archetype(archetype_id)
	var rec := ZombieRecord.new()
	rec.zombie_id = zombie_id
	rec.archetype_id = arch.archetype_id
	rec.variant_index = variant_index
	rec.position = spawn_pos
	rec.stuck_anchor_pos = spawn_pos
	rec.yaw = _rng.randf_range(-PI, PI)
	rec.max_hp = arch.max_hp
	rec.hp = arch.max_hp
	rec.wander_target = spawn_pos
	rec.wander_timer = _rng.randf_range(0.5, 4.0)
	rec.mid_accum = _rng.randf_range(0.0, MID_TICK_INTERVAL)
	rec.far_accum = _rng.randf_range(0.0, FAR_TICK_INTERVAL)
	ZombieTacticsLogic.assign_initial_traits(rec, arch, config)
	records[zombie_id] = rec
	return rec


func remove_zombie(zombie_id: StringName) -> void:
	records.erase(zombie_id)


static func resolve_hit_zone_from_height(
	hit_pos: Vector3,
	zombie_pos: Vector3,
	body_height: float,
	is_dismembered: bool = false
) -> HitZone:
	var h: float = maxf(0.5, body_height)
	var rel_y: float = (hit_pos.y - zombie_pos.y) / h
	if is_dismembered:
		return HitZone.HEAD if rel_y >= 0.42 else HitZone.BODY
	if rel_y >= 0.76:
		return HitZone.HEAD
	if rel_y <= 0.36:
		return HitZone.LEGS
	return HitZone.BODY


func apply_zonal_damage(
	zombie_id: StringName,
	base_amount: float,
	hit_zone: HitZone,
	source_id: StringName = &"",
	hit_pos: Vector3 = Vector3.ZERO
) -> Dictionary:
	var rec: ZombieRecord = records.get(zombie_id, null) as ZombieRecord
	if rec == null or rec.is_dead or base_amount <= 0.0:
		return {
			"damage_applied": 0.0,
			"killed": false,
			"hit_zone": hit_zone,
			"dismembered": false,
			"knocked_down": false,
			"headshot": false,
		}

	var dmg_mult: float = 1.0
	if hit_zone == HitZone.HEAD:
		dmg_mult = HEADSHOT_DAMAGE_MULT
	elif hit_zone == HitZone.LEGS:
		dmg_mult = LEGS_DAMAGE_MULT

	var final_damage: float = base_amount * dmg_mult
	var killed: bool = apply_damage(zombie_id, final_damage, source_id, hit_pos)
	var dismembered: bool = false
	var knocked_down: bool = false

	if not killed:
		if hit_zone == HitZone.HEAD and _rng.randf() < HEADSHOT_INSTANT_KILL_CHANCE:
			var ik_res: Dictionary = apply_melee_outcome(zombie_id, false, false, true)
			killed = bool(ik_res["killed"])
		elif hit_zone == HitZone.LEGS:
			var want_dism: bool = _rng.randf() < LEGS_DISMEMBER_CHANCE
			var want_kd: bool = _rng.randf() < LEGS_KNOCKDOWN_CHANCE
			if want_dism or want_kd:
				var leg_res: Dictionary = apply_melee_outcome(zombie_id, want_dism, want_kd, false)
				dismembered = bool(leg_res["dismembered"])
				knocked_down = bool(leg_res["knocked_down"])

	return {
		"damage_applied": final_damage,
		"killed": killed,
		"hit_zone": hit_zone,
		"dismembered": dismembered,
		"knocked_down": knocked_down,
		"headshot": hit_zone == HitZone.HEAD,
	}


func apply_damage(zombie_id: StringName, amount: float, source_id: StringName, hit_pos: Vector3 = Vector3.ZERO) -> bool:
	var rec: ZombieRecord = records.get(zombie_id, null) as ZombieRecord
	if rec == null or rec.is_dead or amount <= 0.0:
		return false

	rec.hp = maxf(0.0, rec.hp - amount)
	if rec.hp <= 0.0:
		_mark_dead(rec)
		return true

	# Al recibir daño, se alerta hacia el origen del ataque si puede detectar
	if ZombieStateMachine.can_detect(rec.ai_state):
		if source_id != &"":
			rec.target_id = source_id
		if hit_pos != Vector3.ZERO:
			rec.investigate_pos = hit_pos
			rec.investigate_timer = 8.0
		rec.alert_timer = 8.0
		if rec.ai_state == ZombieStateMachine.AiState.IDLE or rec.ai_state == ZombieStateMachine.AiState.WANDER:
			rec.ai_state = ZombieStateMachine.AiState.INVESTIGATE
	return false


func apply_melee_outcome(
	zombie_id: StringName,
	dismembered: bool,
	knocked_down: bool,
	instant_kill: bool
) -> Dictionary:
	## Aplica desmembramiento (queda lento arrastrándose), derribo (cae y luego se levanta) o muerte instantánea.
	var rec: ZombieRecord = records.get(zombie_id, null) as ZombieRecord
	if rec == null or rec.is_dead:
		return {"changed": false, "dismembered": false, "knocked_down": false, "killed": false}

	var arch: ZombieArchetypeData = get_archetype(rec.archetype_id)
	if instant_kill:
		if arch.instant_kill_resistance <= 0.0 or _rng.randf() >= arch.instant_kill_resistance:
			rec.hp = 0.0
			_mark_dead(rec)
			return {"changed": true, "dismembered": dismembered, "knocked_down": false, "killed": true}

	var applied_dismember: bool = false
	var applied_knockdown: bool = false

	if dismembered and not rec.is_dismembered:
		if arch.dismember_resistance <= 0.0 or _rng.randf() >= arch.dismember_resistance:
			rec.is_dismembered = true
			applied_dismember = true

	if knocked_down:
		if arch.knockdown_resistance <= 0.0 or _rng.randf() >= arch.knockdown_resistance:
			ZombieVaultLogic.cancel_vault(rec)
			rec.ai_state = ZombieStateMachine.AiState.KNOCKED_DOWN
			rec.state_timer = arch.knockdown_duration
			rec.attack_pending = false
			rec.desired_velocity = Vector3.ZERO
			applied_knockdown = true

	return {
		"changed": applied_dismember or applied_knockdown,
		"dismembered": applied_dismember,
		"knocked_down": applied_knockdown,
		"killed": false,
	}


func apply_knockback(zombie_id: StringName, direction: Vector3, strength: float) -> void:
	var rec: ZombieRecord = records.get(zombie_id, null) as ZombieRecord
	if rec == null or rec.is_dead or strength <= 0.0:
		return
	var flat_dir: Vector3 = MathUtils.flat_direction(direction)
	if flat_dir.length_squared() < 0.001:
		return
	var arch: ZombieArchetypeData = get_archetype(rec.archetype_id)
	var resist_scale: float = clampf(1.0 - arch.knockdown_resistance * 0.65, 0.2, 1.0)
	rec.knockback_velocity += flat_dir * (strength * resist_scale)


func apply_noise(origin: Vector3, radius: float, source_id: StringName = &"") -> int:
	## Alerta a todos los zombis cuyo radio auditivo alcance el sonido. Devuelve cantidad alertada.
	if not hostility_enabled or radius <= 0.0:
		return 0
	var alerted_count: int = 0
	for rec: ZombieRecord in records.values():
		if rec.is_dead or not ZombieStateMachine.can_detect(rec.ai_state):
			continue
		if (rec.ai_state == ZombieStateMachine.AiState.CHASE or rec.ai_state == ZombieStateMachine.AiState.ATTACK) and rec.target_id != &"":
			continue
		var arch: ZombieArchetypeData = get_archetype(rec.archetype_id)
		var eff_radius: float = radius * arch.hearing_sensitivity
		var dist_sq: float = SimLod.flat_distance_sq(rec.position, origin)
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


func step_all(
	delta: float,
	observer_pos: Vector3,
	targets: Array[Dictionary],
	los_checker: Callable = Callable(),
	sensor_map: Dictionary = {}
) -> Array[Dictionary]:
	## Actualiza LODs, grilla espacial, IA y movimiento de MID/FAR; devuelve ataques completados.
	var t_start_usec: int = Time.get_ticks_usec()
	_barrier_noise_cooldown = maxf(0.0, _barrier_noise_cooldown - delta)
	var completed_attacks: Array[Dictionary] = []
	var near_candidates: Array[Dictionary] = []

	for rec: ZombieRecord in records.values():
		if rec.is_dead:
			rec.dead_cleanup_timer += delta
			continue
		var d_sq: float = SimLod.flat_distance_sq(rec.position, observer_pos)
		var dist: float = sqrt(d_sq)
		var tier: SimLod.Tier = SimLod.compute_tier_with_hysteresis(
			rec.lod_tier,
			dist,
			near_radius,
			mid_radius,
			4.0
		)
		rec.lod_tier = tier
		if tier == SimLod.Tier.NEAR:
			near_candidates.append({"rec": rec, "dist_sq": d_sq})
		else:
			rec.last_sensor = {}

	if near_candidates.size() > max_near_active:
		near_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["dist_sq"]) < float(b["dist_sq"])
		)
		for i: int in range(max_near_active, near_candidates.size()):
			var demoted: ZombieRecord = near_candidates[i]["rec"] as ZombieRecord
			demoted.lod_tier = SimLod.Tier.MID
			demoted.last_sensor = {}

	spatial_grid.rebuild(records, config.grid_cell_size)

	for rec: ZombieRecord in records.values():
		if rec.is_dead:
			continue
		match rec.lod_tier:
			SimLod.Tier.NEAR:
				if sensor_map.has(rec.zombie_id):
					rec.last_sensor = sensor_map[rec.zombie_id] as Dictionary
				var atk: Dictionary = _step_zombie_ai(rec, delta, targets, false, los_checker)
				if not atk.is_empty():
					completed_attacks.append(atk)
			SimLod.Tier.MID:
				rec.mid_accum += delta
				if rec.mid_accum >= MID_TICK_INTERVAL:
					var step_dt: float = rec.mid_accum
					rec.mid_accum = 0.0
					_step_zombie_ai(rec, step_dt, targets, true, los_checker)
			SimLod.Tier.FAR:
				rec.far_accum += delta
				if rec.far_accum >= FAR_TICK_INTERVAL:
					var far_dt: float = rec.far_accum
					rec.far_accum = 0.0
					_step_zombie_ai(rec, far_dt, targets, true, los_checker)

	last_step_ai_usec = Time.get_ticks_usec() - t_start_usec
	return completed_attacks


func find_mid_ray_hit(ray_origin: Vector3, ray_dir: Vector3, max_range: float) -> Dictionary:
	## Permite impactar zombis en nivel MID (sin collider físico) con armas de largo alcance.
	var best_dist: float = max_range
	var best_id: StringName = &""
	var best_pos: Vector3 = Vector3.ZERO
	var dir_n: Vector3 = ray_dir.normalized()

	for rec: ZombieRecord in records.values():
		if rec.is_dead or rec.lod_tier != SimLod.Tier.MID:
			continue
		var arch: ZombieArchetypeData = get_archetype(rec.archetype_id)
		var center_y: float = arch.body_height * (0.28 if rec.is_dismembered else 0.52)
		var center: Vector3 = rec.position + Vector3(0.0, center_y, 0.0)
		var to_center: Vector3 = center - ray_origin
		var proj: float = to_center.dot(dir_n)
		if proj < 0.0 or proj > best_dist:
			continue
		var closest_pt: Vector3 = ray_origin + dir_n * proj
		var hit_radius: float = arch.body_radius * 1.45
		if closest_pt.distance_squared_to(center) <= hit_radius * hit_radius:
			best_dist = proj
			best_id = rec.zombie_id
			best_pos = closest_pt

	if best_id == &"":
		return {}
	return {"zombie_id": best_id, "position": best_pos, "distance": best_dist}


func get_counts_by_tier() -> Dictionary:
	var near_c: int = 0
	var mid_c: int = 0
	var far_c: int = 0
	var dead_c: int = 0
	for rec: ZombieRecord in records.values():
		if rec.is_dead:
			dead_c += 1
			continue
		match rec.lod_tier:
			SimLod.Tier.NEAR:
				near_c += 1
			SimLod.Tier.MID:
				mid_c += 1
			SimLod.Tier.FAR:
				far_c += 1
	return {
		"near": near_c,
		"mid": mid_c,
		"far": far_c,
		"alive": near_c + mid_c + far_c,
		"dead": dead_c,
	}


func _step_zombie_ai(
	rec: ZombieRecord,
	dt: float,
	targets: Array[Dictionary],
	integrate_position: bool,
	los_checker: Callable
) -> Dictionary:
	var arch: ZombieArchetypeData = get_archetype(rec.archetype_id)
	if rec.attack_cooldown_timer > 0.0:
		rec.attack_cooldown_timer = maxf(0.0, rec.attack_cooldown_timer - dt)
	if rec.vault_cooldown_timer > 0.0:
		rec.vault_cooldown_timer = maxf(0.0, rec.vault_cooldown_timer - dt)

	# Salto cinemático por presión sobre barricada baja
	if rec.ai_state == ZombieStateMachine.AiState.VAULTING:
		if ZombieVaultLogic.step_vault(rec, dt, _rng, config) and rec.hp <= 0.0:
			_mark_dead(rec)
			fall_deaths.append({"zombie_id": rec.zombie_id, "position": rec.position})
		return {}

	# Estados incapacitados: derribo y levantarse
	if rec.ai_state == ZombieStateMachine.AiState.KNOCKED_DOWN:
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			rec.ai_state = ZombieStateMachine.AiState.GETTING_UP
			rec.state_timer = arch.getup_duration
		return {}

	if rec.ai_state == ZombieStateMachine.AiState.GETTING_UP:
		rec.desired_velocity = Vector3.ZERO
		rec.state_timer -= dt
		if rec.state_timer <= 0.0:
			if hostility_enabled and rec.target_id != &"":
				rec.ai_state = ZombieStateMachine.AiState.CHASE
				rec.alert_timer = 6.0
			else:
				rec.ai_state = ZombieStateMachine.AiState.WANDER
		return {}

	# Detección visual y de proximidad contra objetivos vivos (jugador + acompañantes)
	if hostility_enabled:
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
					_alert_nearby(rec, best_target["pos"])
			else:
				# Sospecha: se acerca con cautela hacia lo que cree haber visto
				rec.investigate_pos = best_target["pos"]
				rec.investigate_timer = 3.0
				if rec.ai_state == ZombieStateMachine.AiState.IDLE or rec.ai_state == ZombieStateMachine.AiState.WANDER:
					rec.ai_state = ZombieStateMachine.AiState.INVESTIGATE
		elif rec.ai_state == ZombieStateMachine.AiState.CHASE or rec.ai_state == ZombieStateMachine.AiState.ATTACK:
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
	else:
		rec.target_id = &""
		rec.last_assigned_target_id = &""
		if rec.ai_state == ZombieStateMachine.AiState.CHASE or rec.ai_state == ZombieStateMachine.AiState.ATTACK:
			rec.ai_state = ZombieStateMachine.AiState.WANDER

	# Detector de atasco para respaldar a los rayos ante esquinas o cuellos de botella
	if ZombieSteeringLogic.update_stuck_detector(rec, dt, config):
		ZombieTacticsLogic.rotate_role_on_stuck(rec, arch)

	var speed_mult: float = arch.crawl_speed_mult if rec.is_dismembered else 1.0
	var is_light_lod: bool = (rec.lod_tier != SimLod.Tier.NEAR)
	var sensor: Dictionary = {} if is_light_lod else rec.last_sensor
	var attack_event: Dictionary = {}

	match rec.ai_state:
		ZombieStateMachine.AiState.ATTACK:
			rec.desired_velocity = Vector3.ZERO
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
					var live_pos: Variant = _live_target_pos_in_reach(rec, arch, targets, los_checker)
					if live_pos != null and rec.target_id != &"":
						var dmg: float = arch.attack_damage * (0.65 if rec.is_dismembered else 1.0)
						attack_event = {
							"zombie_id": rec.zombie_id,
							"target_id": rec.target_id,
							"damage": dmg,
							"position": (live_pos as Vector3) + Vector3(0.0, 1.0, 0.0),
						}
					rec.ai_state = ZombieStateMachine.AiState.CHASE
			elif to_t.length() > arch.attack_range + 0.35:
				rec.ai_state = ZombieStateMachine.AiState.CHASE

		ZombieStateMachine.AiState.CHASE:
			var to_target: Vector3 = rec.target_pos - rec.position
			to_target.y = 0.0
			var dist: float = to_target.length()
			if dist <= arch.attack_range and rec.attack_cooldown_timer <= 0.0 and rec.lod_tier == SimLod.Tier.NEAR:
				rec.desired_velocity = Vector3.ZERO
				rec.ai_state = ZombieStateMachine.AiState.ATTACK
				rec.attack_pending = true
				rec.attack_windup_timer = 0.28
				rec.attack_cooldown_timer = arch.attack_cooldown
			elif dist > 0.25:
				var approach_pt: Vector3 = ZombieTacticsLogic.compute_approach_point(rec, arch, rec.target_pos, config)
				var to_goal := Vector3(approach_pt.x - rec.position.x, 0.0, approach_pt.z - rec.position.z)
				var goal_dir: Vector3 = MathUtils.flat_direction(to_goal)
				if goal_dir.length_squared() < 0.001:
					goal_dir = to_target / dist

				var nbr: Dictionary = _query_grid_if_active(rec, goal_dir)
				var sep_vec: Vector3 = nbr["separation"]
				var crowd_behind: int = int(nbr["behind_crowd_count"])
				rec.last_crowd_behind = crowd_behind

				var sidestep_vec := Vector3.ZERO
				if not is_light_lod:
					var aimed_at: bool = _is_aimed_at(rec.position)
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
							_queue_barrier_impact(rec, StringName(str(sensor.get("obstacle_kind", ""))))
						return {}
			else:
				rec.desired_velocity = Vector3.ZERO

		ZombieStateMachine.AiState.INVESTIGATE:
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
				var nbr_inv: Dictionary = _query_grid_if_active(rec, inv_dir)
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

		ZombieStateMachine.AiState.WANDER:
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
				var angle: float = _rng.randf_range(-PI, PI)
				var rad: float = _rng.randf_range(4.0, 12.0)
				var candidate: Vector3 = rec.position + Vector3(cos(angle) * rad, 0.0, sin(angle) * rad)
				if safe_zone_radius > 0.0:
					var to_cand: Vector3 = candidate - safe_zone_center
					to_cand.y = 0.0
					var min_safe: float = safe_zone_radius + 1.5
					if to_cand.length_squared() < min_safe * min_safe:
						var push_dir: Vector3 = to_cand.normalized() if to_cand.length_squared() > 0.01 else Vector3(cos(angle), 0.0, sin(angle))
						candidate = safe_zone_center + push_dir * (min_safe + 2.5)
				rec.wander_target = candidate
				rec.wander_timer = _rng.randf_range(3.5, 7.5)
			var to_w: Vector3 = rec.wander_target - rec.position
			to_w.y = 0.0
			var dist_w: float = to_w.length()
			if dist_w > 0.7:
				var w_dir: Vector3 = to_w / dist_w
				var nbr_w: Dictionary = _query_grid_if_active(rec, w_dir)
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

		_:
			rec.desired_velocity = Vector3.ZERO

	if integrate_position:
		if ZombieStateMachine.can_move(rec.ai_state):
			rec.position = _resolve_light_move(rec, rec.position + rec.desired_velocity * dt)
		if rec.knockback_velocity.length_squared() > 0.001:
			rec.position = _resolve_light_move(rec, rec.position + rec.knockback_velocity * dt, false)
			rec.knockback_velocity = rec.knockback_velocity.move_toward(Vector3.ZERO, 18.0 * dt)

	return attack_event


func _resolve_light_move(rec: ZombieRecord, to: Vector3, detour: bool = true) -> Vector3:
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


## Devuelve y vacía las muertes por caída desde la última llamada (el servicio emite `entity_died`).
func drain_fall_deaths() -> Array[Dictionary]:
	var out: Array[Dictionary] = fall_deaths
	fall_deaths = []
	return out


## Devuelve y vacía los choques contra obstáculos acumulados desde la última llamada.
func drain_barrier_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = barrier_events
	barrier_events = []
	return out


func _queue_barrier_impact(rec: ZombieRecord, kind: StringName) -> void:
	if _barrier_noise_cooldown > 0.0:
		return
	var radius: float = ZombieVaultLogic.barrier_noise_radius(kind, config)
	if radius <= 0.0:
		return
	_barrier_noise_cooldown = maxf(0.0, config.barrier_noise_cooldown)
	barrier_events.append({"origin": rec.position, "radius": radius, "kind": kind})


func _query_grid_if_active(rec: ZombieRecord, forward_dir: Vector3) -> Dictionary:
	if rec.lod_tier == SimLod.Tier.FAR:
		return {"separation": Vector3.ZERO, "behind_crowd_count": 0, "nearby_count": 0}
	return spatial_grid.query_neighborhood(rec, forward_dir, config.separation_radius, config.vault_crowd_radius)


func _is_aimed_at(zombie_pos: Vector3) -> bool:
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


func _find_detected_target(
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
func _accumulate_awareness(rec: ZombieRecord, arch: ZombieArchetypeData, target: Dictionary, dt: float) -> bool:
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
func _alert_nearby(source: ZombieRecord, pos: Vector3) -> void:
	var r_sq: float = SHOUT_RADIUS * SHOUT_RADIUS
	for other: ZombieRecord in records.values():
		if other == source or other.is_dead or not ZombieStateMachine.can_detect(other.ai_state):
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


## Posición real del objetivo del zombi si está al alcance del golpe y con línea de visión; si no, null.
func _live_target_pos_in_reach(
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


func _mark_dead(rec: ZombieRecord) -> void:
	ZombieVaultLogic.cancel_vault(rec)
	rec.is_dead = true
	rec.ai_state = ZombieStateMachine.AiState.DEAD
	rec.desired_velocity = Vector3.ZERO
	rec.knockback_velocity = Vector3.ZERO
	rec.attack_pending = false
	rec.dead_cleanup_timer = 0.0


func to_dict(include_dead: bool = false) -> Dictionary:
	var rec_out: Dictionary = {}
	for z_id: StringName in records.keys():
		var rec: ZombieRecord = records[z_id] as ZombieRecord
		if rec == null:
			continue
		if rec.is_dead and not include_dead:
			continue
		rec_out[String(z_id)] = rec.to_dict()

	return {
		"near_radius": near_radius,
		"mid_radius": mid_radius,
		"max_near_active": max_near_active,
		"hostility_enabled": hostility_enabled,
		"safe_zone_center": [safe_zone_center.x, safe_zone_center.y, safe_zone_center.z],
		"safe_zone_radius": safe_zone_radius,
		"records": rec_out,
	}


func from_dict(data: Dictionary) -> void:
	records.clear()
	near_radius = maxf(5.0, float(data.get("near_radius", DEFAULT_NEAR_RADIUS)))
	mid_radius = maxf(near_radius + 5.0, float(data.get("mid_radius", DEFAULT_MID_RADIUS)))
	max_near_active = maxi(1, int(data.get("max_near_active", DEFAULT_MAX_NEAR_ACTIVE)))
	hostility_enabled = bool(data.get("hostility_enabled", true))
	safe_zone_radius = maxf(0.0, float(data.get("safe_zone_radius", 0.0)))

	var szc: Variant = data.get("safe_zone_center", [0.0, 0.0, 0.0])
	if szc is Array and (szc as Array).size() >= 3:
		var a := szc as Array
		safe_zone_center = Vector3(float(a[0]), float(a[1]), float(a[2]))
	else:
		safe_zone_center = Vector3.ZERO

	var raw_records: Variant = data.get("records", {})
	if raw_records is Dictionary:
		var rec_dict := raw_records as Dictionary
		for k: Variant in rec_dict.keys():
			var item: Variant = rec_dict[k]
			if not (item is Dictionary):
				continue
			var entry := item as Dictionary
			if str(entry.get("zombie_id", "")).is_empty():
				entry = entry.duplicate()
				entry["zombie_id"] = str(k)
			var rec: ZombieRecord = ZombieRecord.from_dict(entry)
			if rec.zombie_id != &"":
				records[rec.zombie_id] = rec
	elif raw_records is Array:
		for item: Variant in (raw_records as Array):
			if not (item is Dictionary):
				continue
			var rec: ZombieRecord = ZombieRecord.from_dict(item as Dictionary)
			if rec.zombie_id != &"":
				records[rec.zombie_id] = rec
