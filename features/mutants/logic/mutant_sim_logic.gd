class_name MutantSimLogic
extends RefCounted

## Simulación pura coordinadora para hordas (200+ instancias) en 3 niveles SimLod:
## - NEAR: estado + steering táctico + vaulting por presión (física en MutantActor3D).
## - MID:  separación espacial ligera y desplazamiento por roles a baja frecuencia.
## - FAR:  simulación espaciada en memoria sin render ni grilla.
## Delega daño (`MutantDamageLogic`), percepción (`MutantPerceptionLogic`) y
## paso de IA/movimiento (`MutantAiLogic`).

const DEFAULT_NEAR_RADIUS: float = 44.0
const DEFAULT_MID_RADIUS: float = 115.0
const DEFAULT_MAX_NEAR_ACTIVE: int = 72
const MID_TICK_INTERVAL: float = 0.20
const FAR_TICK_INTERVAL: float = 1.50

var near_radius: float = DEFAULT_NEAR_RADIUS
var mid_radius: float = DEFAULT_MID_RADIUS
## Opcional: corrige el desplazamiento de mutados MID/FAR (sin colisión física) para que no atraviesen paredes.
## Firma: func(from: Vector3, to: Vector3) -> Vector3. Lo inyecta el servicio (la lógica no conoce la física).
var move_blocker: Callable = Callable()
var fall_deaths: Array[Dictionary] = []
var max_near_active: int = DEFAULT_MAX_NEAR_ACTIVE
var hostility_enabled: bool = true
var safe_zone_center: Vector3 = Vector3.ZERO
var safe_zone_radius: float = 0.0
var env_phase_id: StringName = &"day"
var env_weather_id: StringName = &"clear_haze"
var env_visibility_factor: float = 1.0
var world_day: int = 1
var player_level: int = 1
var max_player_level: int = 30
var _env_perception: Dictionary = {
	"phase_sight_mult": 1.0,
	"weather_sight_mult": 1.0,
	"sight_mult": 1.0,
	"hearing_mult": 1.0,
	"flashlight_darkness_negation": 0.75,
	"min_env_sight_mult": 0.35,
}
var _env_dirty: bool = true
var _cached_env_phase_id: StringName = &""
var _cached_env_weather_id: StringName = &""
var _cached_env_visibility: float = -1.0
var _cached_env_config: MutantHordeConfigData = null

var config: MutantHordeConfigData = MutantHordeConfigData.new()
var spatial_grid: MutantSpatialGridLogic = MutantSpatialGridLogic.new()
var nav_graph: BaseNavGraphLogic = BaseNavGraphLogic.new()
var traversal: TraversalRegistry = TraversalRegistry.new()
var barrier_pressure: MutantBarrierPressureLogic = MutantBarrierPressureLogic.new()
## Pilas físicas contra muros (base y obstáculos altos del mundo).
var piles: MutantPileLogic = MutantPileLogic.new()
var aim_focuses: Dictionary = {} # shooter_id -> {"origin": Vector3, "dir": Vector3}
var last_step_ai_usec: int = 0
## Choques contra obstáculos pendientes de emitir como ruido: {"origin": Vector3, "radius": float, "kind": StringName}.
## El nodo de servicio los vacía con `drain_barrier_events()` y los publica por EventBus.
var barrier_events: Array[Dictionary] = []
var _barrier_noise_cooldown: float = 0.0

var archetypes: Dictionary = {} # archetype_id -> MutantArchetypeData
var records: Dictionary = {} # mutant_id -> MutantRecord
var grabs: MutantGrabLogic = MutantGrabLogic.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 2026) -> void:
	_rng.seed = seed_value


func register_archetype(data: MutantArchetypeData) -> void:
	if data != null:
		archetypes[data.archetype_id] = data


func get_archetype(archetype_id: StringName) -> MutantArchetypeData:
	if archetypes.has(archetype_id):
		return archetypes[archetype_id] as MutantArchetypeData
	if not archetypes.is_empty():
		return archetypes.values()[0] as MutantArchetypeData
	return MutantArchetypeData.new()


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


func set_environment_perception(phase_id: StringName, weather_id: StringName, visibility_factor: float) -> void:
	env_phase_id = phase_id if phase_id != &"" else &"day"
	env_weather_id = weather_id if weather_id != &"" else &"clear_haze"
	env_visibility_factor = clampf(visibility_factor, 0.35, 1.25)
	_env_dirty = true
	_refresh_environment_perception()


func set_threat_context(p_world_day: int, p_player_level: int, p_max_player_level: int = -1) -> void:
	world_day = maxi(1, p_world_day)
	player_level = maxi(1, p_player_level)
	if p_max_player_level >= 2:
		max_player_level = p_max_player_level


func get_current_threat() -> float:
	return MutantThreatLogic.compute_hybrid_threat(world_day, player_level, max_player_level, config)


func get_current_scaling() -> Dictionary:
	var is_night: bool = (env_phase_id == MutantPerceptionLogic.PHASE_NIGHT)
	return MutantThreatLogic.compute_scaling(world_day, player_level, max_player_level, is_night, config)


func sync_base_nav_edges(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	edges: Array
) -> void:
	nav_graph.set_edges(p_base_center, p_cell_size_m, p_build_radius_m, edges)


func sync_base_nav_cells(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	cells: Array
) -> void:
	nav_graph.set_pit_cells(p_base_center, p_cell_size_m, p_build_radius_m, cells)


func trap_mutant_in_pit(
	mutant_id: StringName,
	pit_id: StringName,
	pit_center: Vector3,
	trap_sec: float,
	tank_trap_sec: float
) -> bool:
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec == null or rec.is_dead:
		return false
	if MutantStateMachine.is_in_air_crossing(rec.ai_state):
		return false
	if rec.ai_state == MutantStateMachine.AiState.PIT_TRAPPED or rec.pit_cooldown_timer > 0.0:
		return false
	var dur: float = tank_trap_sec if rec.archetype_id == &"tank" else trap_sec
	var goal: Vector3 = rec.target_pos if rec.target_id != &"" else pit_center
	rec.pit_exit_pos = nav_graph.find_best_pit_exit_pos(pit_center, goal)
	rec.position = Vector3(pit_center.x, rec.position.y, pit_center.z)
	rec.ai_state = MutantStateMachine.AiState.PIT_TRAPPED
	rec.state_timer = maxf(0.5, dur)
	rec.pit_id = pit_id
	rec.barrier_target_id = &""
	rec.attack_pending = false
	rec.desired_velocity = Vector3.ZERO
	return true


func compute_horde_proximity_intensity(
	observer_pos: Vector3,
	radius: float = 14.0,
	min_count: int = 5,
	max_count: int = 16
) -> float:
	var r_sq: float = radius * radius
	var nearby: int = 0
	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead:
			continue
		if SimLod.flat_distance_sq(rec.position, observer_pos) <= r_sq:
			nearby += 1
	if nearby < min_count:
		return 0.0
	var span: int = maxi(1, max_count - min_count + 1)
	return clampf(float(nearby - min_count + 1) / float(span), 0.22, 1.0)


func _refresh_environment_perception() -> void:
	if (
		not _env_dirty
		and _cached_env_config == config
		and _cached_env_phase_id == env_phase_id
		and _cached_env_weather_id == env_weather_id
		and is_equal_approx(_cached_env_visibility, env_visibility_factor)
	):
		return
	_env_dirty = false
	_cached_env_config = config
	_cached_env_phase_id = env_phase_id
	_cached_env_weather_id = env_weather_id
	_cached_env_visibility = env_visibility_factor
	_env_perception = MutantPerceptionLogic.compute_environment_modifiers(
		env_phase_id,
		env_weather_id,
		env_visibility_factor,
		config
	)


func spawn_mutant(
	mutant_id: StringName,
	archetype_id: StringName,
	spawn_pos: Vector3,
	variant_index: int = 0,
	spawn_chunk_key: String = ""
) -> MutantRecord:
	var arch: MutantArchetypeData = get_archetype(archetype_id)
	var rec := MutantRecord.new()
	rec.mutant_id = mutant_id
	rec.archetype_id = arch.archetype_id
	rec.variant_index = variant_index
	rec.spawn_chunk_key = spawn_chunk_key
	rec.position = spawn_pos
	rec.stuck_anchor_pos = spawn_pos
	rec.yaw = _rng.randf_range(-PI, PI)
	var scaling: Dictionary = get_current_scaling()
	var scaled_hp: float = maxf(1.0, roundf(arch.max_hp * float(scaling.get("hp_mult", 1.0))))
	rec.max_hp = scaled_hp
	rec.hp = scaled_hp
	rec.threat_dmg_mult = float(scaling.get("base_dmg_mult", 1.0))
	rec.threat_spd_mult = float(scaling.get("base_spd_mult", 1.0))
	rec.wander_target = spawn_pos
	rec.wander_timer = _rng.randf_range(0.5, 4.0)
	rec.mid_accum = _rng.randf_range(0.0, MID_TICK_INTERVAL)
	rec.far_accum = _rng.randf_range(0.0, FAR_TICK_INTERVAL)
	MutantTacticsLogic.assign_initial_traits(rec, arch, config)
	records[mutant_id] = rec
	return rec


func remove_mutant(mutant_id: StringName) -> void:
	var rec_rm: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec_rm != null and rec_rm.grab_target_id != &"":
		grabs.release(rec_rm, true)
	records.erase(mutant_id)


func apply_zonal_damage(
	mutant_id: StringName,
	base_amount: float,
	hit_zone: MutantDamageLogic.HitZone,
	source_id: StringName = &"",
	hit_pos: Vector3 = Vector3.ZERO,
	headshot_bonus_mult: float = 1.0,
	unalerted_bonus_mult: float = 1.0,
	full_hp_headshot_mult: float = 1.0,
	body_bonus_mult: float = 1.0
) -> Dictionary:
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	var arch: MutantArchetypeData = get_archetype(rec.archetype_id) if rec != null else null
	return MutantDamageLogic.apply_zonal_damage(
		rec, arch, base_amount, hit_zone, source_id, hit_pos, _rng,
		headshot_bonus_mult, unalerted_bonus_mult, full_hp_headshot_mult, body_bonus_mult
	)


func apply_damage(
	mutant_id: StringName,
	amount: float,
	source_id: StringName,
	hit_pos: Vector3 = Vector3.ZERO,
	unalerted_bonus_mult: float = 1.0
) -> bool:
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	return MutantDamageLogic.apply_damage(rec, amount, source_id, hit_pos, unalerted_bonus_mult)


func apply_melee_outcome(
	mutant_id: StringName,
	dismembered: bool,
	knocked_down: bool,
	instant_kill: bool
) -> Dictionary:
	## Aplica desmembramiento (queda lento arrastrándose), derribo (cae y luego se levanta) o muerte instantánea.
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec == null or rec.is_dead:
		return {"changed": false, "dismembered": false, "knocked_down": false, "killed": false}
	return MutantDamageLogic.apply_melee_outcome(rec, get_archetype(rec.archetype_id), dismembered, knocked_down, instant_kill, _rng)


func apply_knockback(mutant_id: StringName, direction: Vector3, strength: float) -> void:
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec == null or rec.is_dead or strength <= 0.0:
		return
	MutantDamageLogic.apply_knockback(rec, get_archetype(rec.archetype_id), direction, strength)


## La víctima `target_id` se zafó de su mordedor empujando hacia `push_dir`.
func break_grab(target_id: StringName, push_dir: Vector3) -> StringName:
	return grabs.break_free(records, archetypes, target_id, push_dir, _rng)


func apply_slow(mutant_id: StringName, factor: float, duration_sec: float) -> void:
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec == null or rec.is_dead or duration_sec <= 0.0:
		return
	var clamped: float = clampf(factor, 0.15, 1.0)
	rec.slow_factor = minf(rec.slow_factor, clamped) if rec.slow_timer > 0.0 else clamped
	rec.slow_timer = maxf(rec.slow_timer, duration_sec)


func apply_noise(origin: Vector3, radius: float, source_id: StringName = &"") -> int:
	## Alerta a todos los mutados cuyo radio auditivo alcance el sonido. Devuelve cantidad alertada.
	_refresh_environment_perception()
	var hearing_mult: float = float(_env_perception.get("hearing_mult", 1.0))
	return MutantPerceptionLogic.apply_noise(records, archetypes, hostility_enabled, origin, radius, source_id, hearing_mult)


func step_all(
	delta: float,
	observer_pos: Vector3,
	targets: Array[Dictionary],
	los_checker: Callable = Callable(),
	sensor_map: Dictionary = {}
) -> Array[Dictionary]:
	## Actualiza LODs, grilla espacial, IA y movimiento de MID/FAR; devuelve ataques completados.
	var t_start_usec: int = Time.get_ticks_usec()
	_refresh_environment_perception()
	_barrier_noise_cooldown = maxf(0.0, _barrier_noise_cooldown - delta)
	var completed_attacks: Array[Dictionary] = []
	var near_recs: Array[MutantRecord] = []
	var near_dists_sq: PackedFloat32Array = PackedFloat32Array()

	for rec: MutantRecord in records.values():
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
			near_recs.append(rec)
			near_dists_sq.append(d_sq)
		else:
			rec.last_sensor = {}

	if near_recs.size() > max_near_active:
		var near_indices: Array[int] = []
		near_indices.resize(near_recs.size())
		for idx: int in near_recs.size():
			near_indices[idx] = idx
		near_indices.sort_custom(func(a: int, b: int) -> bool:
			return near_dists_sq[a] < near_dists_sq[b]
		)
		for i: int in range(max_near_active, near_indices.size()):
			var demoted: MutantRecord = near_recs[near_indices[i]]
			demoted.lod_tier = SimLod.Tier.MID
			demoted.last_sensor = {}

	spatial_grid.rebuild(records, config.grid_cell_size)

	# Sincronizar sensores NEAR antes de calcular cupos y presión por celda de contacto
	if not sensor_map.is_empty():
		for rec: MutantRecord in near_recs:
			if rec.lod_tier == SimLod.Tier.NEAR and sensor_map.has(rec.mutant_id):
				rec.last_sensor = sensor_map[rec.mutant_id] as Dictionary

	var pile_reports: Array[Dictionary] = []
	if nav_graph.has_data():
		var common_arch: MutantArchetypeData = get_archetype(&"common")
		var ref_spd: float = common_arch.chase_speed if common_arch != null else 3.85
		nav_graph.update_target_fields(targets, ref_spd, config.ref_barrier_break_dps)
		if hostility_enabled and nav_graph.has_edges():
			pile_reports = barrier_pressure.step_barriers(delta, records, nav_graph, archetypes, config)
		else:
			barrier_pressure.clear()
	else:
		barrier_pressure.clear()
	_step_piles(delta, pile_reports)

	var is_night: bool = (env_phase_id == MutantPerceptionLogic.PHASE_NIGHT)
	for rec: MutantRecord in records.values():
		if rec.is_dead:
			continue
		var arch: MutantArchetypeData = get_archetype(rec.archetype_id)
		match rec.lod_tier:
			SimLod.Tier.NEAR:
				var ev: Dictionary = MutantAiLogic.step_mutant(
					rec, arch, delta, targets, false, los_checker,
					records, spatial_grid, aim_focuses, config, _rng,
					hostility_enabled, safe_zone_center, safe_zone_radius, move_blocker, _env_perception, nav_graph, is_night, traversal
				)
				if not ev.is_empty():
					_dispatch_step_event(ev, completed_attacks)
			SimLod.Tier.MID:
				rec.mid_accum += delta
				if rec.mid_accum >= MID_TICK_INTERVAL:
					var step_dt: float = rec.mid_accum
					rec.mid_accum = 0.0
					var ev_mid: Dictionary = MutantAiLogic.step_mutant(
						rec, arch, step_dt, targets, true, los_checker,
						records, spatial_grid, aim_focuses, config, _rng,
						hostility_enabled, safe_zone_center, safe_zone_radius, move_blocker, _env_perception, nav_graph, is_night, traversal
					)
					if not ev_mid.is_empty():
						_dispatch_step_event(ev_mid, completed_attacks)
			SimLod.Tier.FAR:
				rec.far_accum += delta
				if rec.far_accum >= FAR_TICK_INTERVAL:
					var far_dt: float = rec.far_accum
					rec.far_accum = 0.0
					var ev_far: Dictionary = MutantAiLogic.step_mutant(
						rec, arch, far_dt, targets, true, los_checker,
						records, spatial_grid, aim_focuses, config, _rng,
						hostility_enabled, safe_zone_center, safe_zone_radius, move_blocker, _env_perception, nav_graph, is_night, traversal
					)
					if not ev_far.is_empty():
						_dispatch_step_event(ev_far, completed_attacks)

	grabs.validate(records)
	last_step_ai_usec = Time.get_ticks_usec() - t_start_usec
	return completed_attacks


func _step_piles(delta: float, base_reports: Array[Dictionary]) -> void:
	var reports: Array[Dictionary] = base_reports
	reports.append_array(MutantPileLogic.collect_world_requests(records))
	for ev: Dictionary in piles.step(delta, records, archetypes, config, reports):
		match ev["event"]:
			MutantPileLogic.EVENT_CLIMB, MutantPileLogic.EVENT_FALL:
				_queue_barrier_impact(ev["position"] as Vector3, EntityTags.OBSTACLE_KIND_FENCE)
			MutantPileLogic.EVENT_FALL_DEATH:
				fall_deaths.append({"mutant_id": ev["mutant_id"], "position": ev["position"]})


func _dispatch_step_event(ev: Dictionary, completed_attacks: Array[Dictionary]) -> void:
	match ev.get("event", &""):
		MutantGrabLogic.EVENT_RELEASED:
			grabs.release(records.get(ev["mutant_id"], null) as MutantRecord, false)
		MutantAiLogic.EVENT_ATTACK:
			# Un ataque que conecta puede convertirse en agarre + primer mordisco si el objetivo no está ya agarrado
			# y no está esquivando (invulnerable).
			if bool(ev.get("grab", false)) and not bool(ev.get("target_invulnerable", false)):
				var biter: MutantRecord = records.get(ev["mutant_id"], null) as MutantRecord
				if biter != null:
					grabs.try_start(biter, get_archetype(biter.archetype_id), ev["target_id"], ev.get("target_pos", biter.target_pos) as Vector3)
			completed_attacks.append({
				"mutant_id": ev["mutant_id"],
				"target_id": ev["target_id"],
				"damage": ev["damage"],
				"position": ev["position"],
			})
		MutantAiLogic.EVENT_FALL_DEATH:
			fall_deaths.append({
				"mutant_id": ev["mutant_id"],
				"position": ev["position"],
			})
		MutantAiLogic.EVENT_BARRIER_IMPACT:
			_queue_barrier_impact(ev["position"] as Vector3, ev["kind"] as StringName)


func find_mid_ray_hit(
	ray_origin: Vector3,
	ray_dir: Vector3,
	max_range: float,
	excluded_mutant_ids: Array[StringName] = []
) -> Dictionary:
	## Permite impactar mutados en nivel MID (sin collider físico) con armas de largo alcance.
	return MutantDamageLogic.find_mid_ray_hit(records, archetypes, ray_origin, ray_dir, max_range, excluded_mutant_ids)


func get_counts_by_tier() -> Dictionary:
	var near_c: int = 0
	var mid_c: int = 0
	var far_c: int = 0
	var dead_c: int = 0
	for rec: MutantRecord in records.values():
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


func _queue_barrier_impact(pos: Vector3, kind: StringName) -> void:
	if _barrier_noise_cooldown > 0.0:
		return
	var radius: float = MutantVaultLogic.barrier_noise_radius(kind, config)
	if radius <= 0.0:
		return
	_barrier_noise_cooldown = maxf(0.0, config.barrier_noise_cooldown)
	barrier_events.append({"origin": pos, "radius": radius, "kind": kind})


func to_dict(include_dead: bool = false) -> Dictionary:
	var rec_out: Dictionary = {}
	for z_id: StringName in records.keys():
		var rec: MutantRecord = records[z_id] as MutantRecord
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
		"env_phase_id": String(env_phase_id),
		"env_weather_id": String(env_weather_id),
		"env_visibility_factor": env_visibility_factor,
		"world_day": world_day,
		"player_level": player_level,
		"max_player_level": max_player_level,
		"records": rec_out,
	}


func from_dict(data: Dictionary) -> void:
	records.clear()
	grabs.clear()
	piles.clear()
	near_radius = maxf(5.0, float(data.get("near_radius", DEFAULT_NEAR_RADIUS)))
	mid_radius = maxf(near_radius + 5.0, float(data.get("mid_radius", DEFAULT_MID_RADIUS)))
	max_near_active = maxi(1, int(data.get("max_near_active", DEFAULT_MAX_NEAR_ACTIVE)))
	hostility_enabled = bool(data.get("hostility_enabled", true))
	safe_zone_radius = maxf(0.0, float(data.get("safe_zone_radius", 0.0)))
	set_threat_context(
		int(data.get("world_day", 1)),
		int(data.get("player_level", 1)),
		int(data.get("max_player_level", 30))
	)
	set_environment_perception(
		StringName(str(data.get("env_phase_id", "day"))),
		StringName(str(data.get("env_weather_id", "clear_haze"))),
		float(data.get("env_visibility_factor", 1.0))
	)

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
			if str(entry.get("mutant_id", "")).is_empty():
				entry = entry.duplicate()
				entry["mutant_id"] = str(k)
			var rec: MutantRecord = MutantRecord.from_dict(entry)
			if rec.mutant_id != &"":
				records[rec.mutant_id] = rec
	elif raw_records is Array:
		for item: Variant in (raw_records as Array):
			if not (item is Dictionary):
				continue
			var rec: MutantRecord = MutantRecord.from_dict(item as Dictionary)
			if rec.mutant_id != &"":
				records[rec.mutant_id] = rec
