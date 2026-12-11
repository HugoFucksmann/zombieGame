class_name MutantService
extends Node

## Servicio de escena para gestión de mutados (200+ mutados en 3 niveles SimLod):
## - NEAR: pool de nodos MutantActor3D con física Jolt y colisiones.
## - MID:  MutantMultiMeshRenderer sin nodos ni físicas.
## - FAR:  simulación pura en MutantSimLogic sin render.

const MAX_POOL_SIZE: int = 72
const CORPSE_POOL_BUFFER: int = 24
const MULTIMESH_UPDATE_INTERVAL: float = 0.05
const CLEANUP_DEAD_INTERVAL: float = 0.50
const HORDE_PROXIMITY_INTERVAL: float = 0.20

var sim: MutantSimLogic = MutantSimLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var _last_observer_pos: Vector3 = Vector3.ZERO

var _common_variants: Array[MutantVariantData] = []
var _all_variants: Array[MutantVariantData] = []
var _variants_by_archetype: Dictionary = {} # StringName -> Array[MutantVariantData]
var _variant_indices_by_archetype: Dictionary = {} # StringName -> Array[int]

var _near_pool: MutantNearPool
var _multimesh_renderer: MutantMultiMeshRenderer
var _obstacle_sensor: MutantObstacleSensor = MutantObstacleSensor.new()
var combat: MutantCombatEventHandler
var chunk_director: MutantChunkDirectorLogic = MutantChunkDirectorLogic.new()
var _total_world_hours: float = 0.0
var _world_day: int = 1
var _active_char_id: StringName = &""
var _player_levels: Dictionary = {} # char_id -> int
var _max_player_level: int = 30
var _env_phase_id: StringName = &"day"
var _env_weather_id: StringName = &"clear_haze"
var _env_visibility_factor: float = 1.0
var _bound_events: Array[Array] = []
var _traversal_feed: TraversalLinkFeed = TraversalLinkFeed.new()
var _last_horde_intensity: float = -1.0
var _multimesh_accum: float = 0.0
var _multimesh_dirty: bool = false
var _cleanup_accum: float = 0.0
var _horde_prox_accum: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _bus_safe_zone_synced: bool = false
var _bus_safe_zone_center: Vector3 = Vector3.ZERO
var _bus_safe_zone_radius: float = 0.0


func _init() -> void:
	combat = MutantCombatEventHandler.new(self)


func _ready() -> void:
	_rng.seed = 202611
	_load_defaults()
	sim.move_blocker = Callable(self, "_block_light_move")

	_near_pool = MutantNearPool.new()
	_near_pool.name = "NearMutantPool"
	add_child(_near_pool)

	_multimesh_renderer = MutantMultiMeshRenderer.new()
	_multimesh_renderer.name = "MidMutantMultiMesh"
	add_child(_multimesh_renderer)

	_near_pool.prewarm(MAX_POOL_SIZE + CORPSE_POOL_BUFFER, _build_prewarm_variant_specs())

	_traversal_feed.bind(sim.traversal, false) # sin enlaces solo para supervivientes (escaleras de base, bloques)
	_bound_events = SignalBinder.bind([
		[EventBus.noise_emitted, _on_noise_emitted],
		[EventBus.melee_attack_performed, combat.on_melee_attack_performed],
		[EventBus.melee_outcome_triggered, combat.on_melee_outcome_triggered],
		[EventBus.damage_requested, combat.on_damage_requested],
		[EventBus.entity_slow_requested, _on_entity_slow_requested],
		[EventBus.mid_hitscan_requested, combat.on_shot_fired],
		[EventBus.projectile_segment_stepped, combat.on_projectile_segment_stepped],
		[EventBus.aim_state_changed, combat.on_aim_state_changed],
		[EventBus.character_effective_stats_updated, combat.on_character_effective_stats_updated],
		[EventBus.character_weapons_sync, combat.on_character_weapons_sync],
		[EventBus.character_loadout_updated, combat.on_character_loadout_updated],
		[EventBus.character_switched, _on_character_switched],
		[EventBus.character_progressed, _on_character_progressed],
		[EventBus.character_died_permanently, _on_character_died_permanently],
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.weather_changed, _on_weather_changed],
		[EventBus.world_chunk_profile_published, _on_world_chunk_profile_published],
		[EventBus.world_chunk_loaded, _on_world_chunk_loaded],
		[EventBus.world_chunk_lod_changed, _on_world_chunk_lod_changed],
		[EventBus.world_chunk_unloaded, _on_world_chunk_unloaded],
		[EventBus.world_state_reset, _on_world_state_reset],
		[EventBus.base_nav_edges_synced, _on_base_nav_edges_synced],
		[EventBus.base_nav_cells_synced, _on_base_nav_cells_synced],
		[EventBus.base_zone_changed, _on_base_zone_changed],
		[EventBus.pit_trap_triggered, _on_pit_trap_triggered],
		[EventBus.grab_break_requested, _on_grab_break_requested],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()
	_traversal_feed.unbind()


func _load_defaults() -> void:
	MutantClipDriver.preload_shared_libraries()
	combat.melee_catalog = GameDataCatalog.load_melee_weapon_map()
	combat.ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var horde_cfg := load("res://data/mutants/horde_config.tres") as MutantHordeConfigData
	if horde_cfg != null:
		sim.config = horde_cfg
	var prog_cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	if prog_cfg != null:
		_max_player_level = maxi(2, prog_cfg.max_level)
	_sync_sim_threat_context()

	_common_variants.clear()
	_all_variants.clear()
	_variants_by_archetype.clear()
	_variant_indices_by_archetype.clear()

	var variant_idx_by_id: Dictionary = {}
	for arch: MutantArchetypeData in GameDataCatalog.load_mutant_archetypes():
		sim.register_archetype(arch)
		var arch_variants: Array[MutantVariantData] = []
		var arch_indices: Array[int] = []
		for v: MutantVariantData in arch.variants:
			if v == null:
				continue
			var idx: int
			if variant_idx_by_id.has(v.variant_id):
				idx = int(variant_idx_by_id[v.variant_id])
			else:
				idx = _all_variants.size()
				_all_variants.append(v)
				variant_idx_by_id[v.variant_id] = idx
				MutantActor3D.preload_variant_scene(v.model_path)
			arch_variants.append(v)
			arch_indices.append(idx)
			if arch.archetype_id == &"common":
				_common_variants.append(v)
		_variants_by_archetype[arch.archetype_id] = arch_variants
		_variant_indices_by_archetype[arch.archetype_id] = arch_indices


func _build_prewarm_variant_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var weights: Dictionary = {
		&"common": 3,
		&"long": 2,
		&"crawler": 2,
		&"tank": 1,
	}
	for arch_id_var: Variant in sim.archetypes.keys():
		var arch_id: StringName = arch_id_var as StringName
		var arch: MutantArchetypeData = sim.archetypes[arch_id] as MutantArchetypeData
		if arch == null:
			continue
		var list: Array = _variants_by_archetype.get(arch_id, []) as Array
		var slots: int = maxi(1, int(weights.get(arch_id, 1)))
		for v_var: Variant in list:
			var v := v_var as MutantVariantData
			if v != null and not v.model_path.is_empty():
				for _s: int in slots:
					specs.append({"path": v.model_path, "clip_profile": arch.clip_profile})
	return specs


func set_hostility_enabled(enabled: bool) -> void:
	sim.hostility_enabled = enabled


func set_initial_spawn_exclusion(center: Vector3, radius_m: float) -> void:
	chunk_director.set_spawn_exclusion(center, radius_m)


func clear_initial_spawn_exclusion() -> void:
	chunk_director.clear_spawn_exclusion()


func _pick_variant_index_for_archetype(archetype_id: StringName) -> int:
	if _variant_indices_by_archetype.has(archetype_id):
		var indices: Array = _variant_indices_by_archetype[archetype_id] as Array
		if not indices.is_empty():
			return int(indices[_rng.randi_range(0, indices.size() - 1)])
	if archetype_id == &"common" and not _common_variants.is_empty():
		var picked: MutantVariantData = _common_variants[_rng.randi_range(0, _common_variants.size() - 1)]
		var found: int = _all_variants.find(picked)
		return found if found >= 0 else 0
	return 0 if not _all_variants.is_empty() else -1


func spawn_mutant(archetype_id: StringName, pos: Vector3, spawn_chunk_key: String = "") -> StringName:
	var z_id: StringName = id_gen.next_id(&"mutant")
	var var_idx: int = _pick_variant_index_for_archetype(archetype_id)
	var rec: MutantRecord = sim.spawn_mutant(z_id, archetype_id, pos, maxi(0, var_idx), spawn_chunk_key)
	if var_idx >= 0 and var_idx < _all_variants.size():
		rec.variant_id = _all_variants[var_idx].variant_id
	_multimesh_dirty = true
	return z_id


func get_total_world_hours() -> float:
	return _total_world_hours


func mark_multimesh_dirty() -> void:
	_multimesh_dirty = true


func trigger_hit_flash(mutant_id: StringName) -> void:
	if _near_pool != null:
		_near_pool.trigger_hit_flash(mutant_id)


## Espacio físico del mundo de la piscina NEAR, o `null` si aún no está en el árbol.
func get_physics_space() -> PhysicsDirectSpaceState3D:
	if _near_pool == null or not _near_pool.is_inside_tree():
		return null
	return _near_pool.get_world_3d().direct_space_state


func _physics_process(delta: float) -> void:
	var targets: Array[Dictionary] = _collect_targets()
	# Sin objetivos vivos se conserva la última posición del observador (no el origen del mundo)
	if not targets.is_empty():
		_last_observer_pos = targets[0]["pos"]
	var observer_pos: Vector3 = _last_observer_pos
	combat.refresh_aim_focuses(get_tree())

	var space_state: PhysicsDirectSpaceState3D = _near_pool.get_world_3d().direct_space_state
	var sensor_map: Dictionary = _obstacle_sensor.sample_batch(
		space_state,
		_near_pool.active_actors,
		sim.records,
		sim.config.max_sensor_probes_per_frame,
		Callable(sim, "get_archetype")
	)

	var los_cb := Callable(self, "_check_line_of_sight")
	var attacks: Array[Dictionary] = sim.step_all(delta, observer_pos, targets, los_cb, sensor_map)
	# El choque contra una valla hace ruido y alerta a otros mutados (sin source_id: no señala a nadie)
	for impact: Dictionary in sim.drain_barrier_events():
		EventBus.noise_emitted.emit(impact["origin"], float(impact["radius"]), &"", &"barrier_impact")
	for fd: Dictionary in sim.drain_fall_deaths():
		var fall_rec: MutantRecord = sim.records.get(fd["mutant_id"], null) as MutantRecord
		if fall_rec != null:
			chunk_director.on_mutant_died(fall_rec, _total_world_hours)
			var fall_arch: MutantArchetypeData = sim.get_archetype(fall_rec.archetype_id)
			EventBus.entity_died.emit(fd["mutant_id"], fall_arch.entity_type, fd["position"])
	_publish_grab_events()
	for atk: Dictionary in attacks:
		EventBus.damage_requested.emit(
			atk["target_id"],
			float(atk["damage"]),
			atk["mutant_id"],
			atk["position"],
			true,
			&""
		)

	_near_pool.sync_with_sim(delta, sim, _all_variants)

	_multimesh_accum += delta
	if _multimesh_dirty or _multimesh_accum >= MULTIMESH_UPDATE_INTERVAL:
		_multimesh_accum = 0.0
		_multimesh_dirty = false
		_multimesh_renderer.update_batches(sim.records, _all_variants)

	_cleanup_accum += delta
	if _cleanup_accum >= CLEANUP_DEAD_INTERVAL:
		_cleanup_accum = 0.0
		_near_pool.cleanup_dead_records(sim)

	if targets.is_empty():
		_horde_prox_accum = 0.0
		if _last_horde_intensity != 0.0:
			_last_horde_intensity = 0.0
			EventBus.horde_proximity_updated.emit(0.0)
	else:
		_horde_prox_accum += delta
		if _horde_prox_accum >= HORDE_PROXIMITY_INTERVAL:
			_horde_prox_accum = 0.0
			var h_int: float = sim.compute_horde_proximity_intensity(observer_pos)
			if absf(h_int - _last_horde_intensity) > 0.02:
				_last_horde_intensity = h_int
				EventBus.horde_proximity_updated.emit(h_int)


func _collect_targets() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for group_name: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		var nodes: Array[Node] = get_tree().get_nodes_in_group(group_name)
		for node: Node in nodes:
			var n3: Node3D = node as Node3D
			if n3 == null or not n3.has_meta(EntityTags.META_ENTITY_ID):
				continue
			if EntityTags.is_actor_dead(n3):
				continue
			result.append({
				"id": n3.get_meta(EntityTags.META_ENTITY_ID) as StringName,
				"pos": n3.global_position,
				"invulnerable": EntityTags.is_actor_invulnerable(n3),
				"visibility_mult": EntityTags.get_actor_stealth_visibility(n3),
				"flashlight_on": EntityTags.is_actor_flashlight_on(n3),
			})
	return result


## Publica en `EventBus` los agarres que empezaron o terminaron (los consumen el jugador y los acompañantes).
func _publish_grab_events() -> void:
	for ev: Dictionary in sim.grabs.drain_events():
		if ev["event"] == MutantGrabLogic.EVENT_STARTED:
			EventBus.mutant_grab_started.emit(ev["mutant_id"], ev["target_id"], ev["position"])
		else:
			EventBus.mutant_grab_ended.emit(ev["mutant_id"], ev["target_id"], bool(ev["broken"]))


func _on_grab_break_requested(target_id: StringName, push_dir: Vector3) -> void:
	sim.break_grab(target_id, push_dir)
	_publish_grab_events()


func _block_light_move(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	if _near_pool == null or not _near_pool.is_inside_tree():
		return to_pos
	return MutantLightMoveBlocker.resolve(_near_pool.get_world_3d().direct_space_state, from_pos, to_pos)


func _check_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = _near_pool.get_world_3d().direct_space_state
	return ObstacleProbeUtils.has_line_of_sight(space_state, from_pos, to_pos)


func _on_noise_emitted(origin: Vector3, radius: float, source_id: StringName, _noise_type: StringName) -> void:
	sim.apply_noise(origin, radius, source_id)


func _on_entity_slow_requested(entity_id: StringName, slow_factor: float, duration_sec: float) -> void:
	sim.apply_slow(entity_id, slow_factor, duration_sec)


func _clear_all_mutants() -> void:
	if _near_pool != null:
		_near_pool.release_all()
	combat.clear_runtime()
	chunk_director.reset()
	sim.aim_focuses.clear()
	sim.fall_deaths.clear()
	sim.barrier_events.clear()
	sim.barrier_pressure.clear()
	sim.piles.clear()
	sim.records.clear()
	_publish_grab_events()
	sim.grabs.clear()
	_last_horde_intensity = -1.0
	_multimesh_accum = 0.0
	_multimesh_dirty = false
	_cleanup_accum = 0.0
	_horde_prox_accum = 0.0
	if _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)


func _sync_sim_threat_context() -> void:
	var active_lvl: int = int(_player_levels.get(_active_char_id, 1))
	sim.set_threat_context(_world_day, active_lvl, _max_player_level)


func _on_character_switched(new_active_id: StringName, previous_active_id: StringName) -> void:
	if previous_active_id != &"" and previous_active_id != new_active_id:
		combat.clear_shooter_aim(previous_active_id)
	_active_char_id = new_active_id
	_sync_sim_threat_context()


func _on_character_progressed(char_id: StringName, level: int, _skill_points: int, _stat_points: int) -> void:
	if char_id == &"":
		return
	_player_levels[char_id] = maxi(1, level)
	if _active_char_id == &"" or char_id == _active_char_id:
		_sync_sim_threat_context()


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	combat.clear_shooter_aim(dead_id)
	_player_levels.erase(dead_id)
	if _active_char_id == dead_id:
		_active_char_id = &""
		_sync_sim_threat_context()


func _on_world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int) -> void:
	_total_world_hours = float(maxi(0, day_count - 1)) * 24.0 + fposmod(time_of_day_hours, 24.0)
	_world_day = maxi(1, day_count)
	_env_phase_id = phase_id if phase_id != &"" else &"day"
	_sync_sim_threat_context()
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)


func _on_weather_changed(weather_id: StringName, visibility_factor: float) -> void:
	_env_weather_id = weather_id if weather_id != &"" else &"clear_haze"
	_env_visibility_factor = visibility_factor
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)


func _on_world_chunk_profile_published(chunk_coord: Vector2i, blockers: PackedVector3Array, population_mult: float) -> void:
	chunk_director.set_chunk_profile(chunk_coord, blockers, population_mult)


func _on_world_chunk_loaded(
	chunk_coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int,
	_is_first_visit: bool
) -> void:
	var spawns: Array[Dictionary] = chunk_director.on_chunk_loaded(
		chunk_coord,
		world_origin,
		chunk_size_m,
		zone_id,
		danger_tier,
		chunk_seed,
		_total_world_hours,
		sim.config,
		sim,
		sim.get_current_threat()
	)
	for sp: Dictionary in spawns:
		spawn_mutant(
			sp["archetype_id"] as StringName,
			sp["pos"] as Vector3,
			str(sp["chunk_key"])
		)


func _on_world_chunk_lod_changed(chunk_coord: Vector2i, lod_tier: int) -> void:
	chunk_director.on_chunk_lod_changed(chunk_coord, lod_tier)


func _on_world_chunk_unloaded(chunk_coord: Vector2i) -> void:
	var near_active: Dictionary = _near_pool.active_actors if _near_pool != null else {}
	var recycled_ids: Array[StringName] = chunk_director.on_chunk_unloaded(chunk_coord, sim, near_active)
	for z_id: StringName in recycled_ids:
		sim.remove_mutant(z_id)
	if not recycled_ids.is_empty() and _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)


func _on_base_nav_edges_synced(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	edges: Array
) -> void:
	sim.sync_base_nav_edges(p_base_center, p_cell_size_m, p_build_radius_m, edges)


func _on_base_nav_cells_synced(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	cells: Array
) -> void:
	sim.sync_base_nav_cells(p_base_center, p_cell_size_m, p_build_radius_m, cells)


func _on_pit_trap_triggered(
	pit_id: StringName,
	actor_id: StringName,
	pit_center: Vector3,
	trap_sec: float,
	tank_trap_sec: float,
	_player_damage: float
) -> void:
	sim.trap_mutant_in_pit(actor_id, pit_id, pit_center, trap_sec, tank_trap_sec)


func _on_base_zone_changed(placed: bool, p_base_pos: Vector3, safe_radius_m: float) -> void:
	_bus_safe_zone_synced = true
	_bus_safe_zone_center = p_base_pos if placed else Vector3.ZERO
	_bus_safe_zone_radius = maxf(0.0, safe_radius_m) if placed else 0.0
	sim.safe_zone_center = _bus_safe_zone_center
	sim.safe_zone_radius = _bus_safe_zone_radius


func _on_world_state_reset() -> void:
	combat.clear_all()
	_total_world_hours = 0.0
	_world_day = 1
	_active_char_id = &""
	_player_levels.clear()
	_env_phase_id = &"day"
	_env_weather_id = &"clear_haze"
	_env_visibility_factor = 1.0
	_bus_safe_zone_synced = false
	_bus_safe_zone_center = Vector3.ZERO
	_bus_safe_zone_radius = 0.0
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 0.0
	_sync_sim_threat_context()
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)
	_clear_all_mutants()


func export_state() -> Dictionary:
	return {
		"id_counters": id_gen.export_counters(),
		"sim": sim.to_dict(false),
		"chunk_director": chunk_director.to_dict(),
	}


## Resuelve `variant_index` desde el `variant_id` guardado; un id desconocido cae a una variante
## común (o a la de tanque) para que cambiar la lista de variantes no invalide partidas.
func _resolve_variant_indices() -> void:
	for rec: MutantRecord in sim.records.values():
		var idx: int = -1
		for i: int in _all_variants.size():
			if _all_variants[i].variant_id == rec.variant_id:
				idx = i
				break
		if idx < 0:
			var arch_indices: Array = _variant_indices_by_archetype.get(rec.archetype_id, []) as Array
			idx = int(arch_indices[0]) if not arch_indices.is_empty() else 0
			rec.variant_id = _all_variants[idx].variant_id if idx < _all_variants.size() else &""
		rec.variant_index = maxi(0, idx)


func import_state(data: Dictionary) -> void:
	_clear_all_mutants()

	var counters_raw: Variant = data.get("id_counters", {})
	if counters_raw is Dictionary:
		id_gen.import_counters(counters_raw as Dictionary)
	else:
		id_gen.reset()

	var sim_raw: Variant = data.get("sim", {})
	if sim_raw is Dictionary:
		sim.from_dict(sim_raw as Dictionary)
	if _bus_safe_zone_synced:
		sim.safe_zone_center = _bus_safe_zone_center
		sim.safe_zone_radius = _bus_safe_zone_radius
	_env_phase_id = sim.env_phase_id
	_env_weather_id = sim.env_weather_id
	_env_visibility_factor = sim.env_visibility_factor
	if not _player_levels.is_empty():
		var active_lvl: int = int(_player_levels.get(_active_char_id, sim.player_level))
		sim.set_threat_context(maxi(_world_day, sim.world_day), active_lvl, _max_player_level)
	_world_day = sim.world_day
	_resolve_variant_indices()

	var cd_raw: Variant = data.get("chunk_director", {})
	if cd_raw is Dictionary:
		chunk_director.from_dict(cd_raw as Dictionary)

	if _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)
