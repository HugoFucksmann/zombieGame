class_name ZombieService
extends Node

## Servicio de escena para gestión de zombis (200+ zombis en 3 niveles SimLod):
## - NEAR: pool de nodos ZombieActor3D con física Jolt y colisiones.
## - MID:  ZombieMultiMeshRenderer sin nodos ni físicas.
## - FAR:  simulación pura en ZombieSimLogic sin render.

const MAX_POOL_SIZE: int = 72
const CORPSE_POOL_BUFFER: int = 24
const MULTIMESH_UPDATE_INTERVAL: float = 0.05
const CLEANUP_DEAD_INTERVAL: float = 0.50
const HORDE_PROXIMITY_INTERVAL: float = 0.20

var sim: ZombieSimLogic = ZombieSimLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var _last_observer_pos: Vector3 = Vector3.ZERO

var _common_variants: Array[ZombieVariantData] = []
var _tank_variant: ZombieVariantData
var _all_variants: Array[ZombieVariantData] = []

var _near_pool: ZombieNearPool
var _multimesh_renderer: ZombieMultiMeshRenderer
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _recent_melee_attacks: Dictionary = {} # attacker_id -> {"dir": Vector3, "knockback": float}
var _last_melee_attacker_id: StringName = &""
var _obstacle_sensor: ZombieObstacleSensor = ZombieObstacleSensor.new()
var _aiming_shooters: Dictionary = {} # shooter_id -> true
var _ballistics: ZombieBallisticsTracker = ZombieBallisticsTracker.new()
var chunk_director: ZombieChunkDirectorLogic = ZombieChunkDirectorLogic.new()
var _total_world_hours: float = 0.0
var _env_phase_id: StringName = &"day"
var _env_weather_id: StringName = &"clear_haze"
var _env_visibility_factor: float = 1.0
var _bound_events: Array[Array] = []
var _last_horde_intensity: float = -1.0
var _multimesh_accum: float = 0.0
var _multimesh_dirty: bool = false
var _cleanup_accum: float = 0.0
var _horde_prox_accum: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _bus_safe_zone_synced: bool = false
var _bus_safe_zone_center: Vector3 = Vector3.ZERO
var _bus_safe_zone_radius: float = 0.0


func _ready() -> void:
	_rng.seed = 202611
	_load_defaults()
	sim.move_blocker = Callable(self, "_block_light_move")

	_near_pool = ZombieNearPool.new()
	_near_pool.name = "NearZombiePool"
	add_child(_near_pool)

	_multimesh_renderer = ZombieMultiMeshRenderer.new()
	_multimesh_renderer.name = "MidZombieMultiMesh"
	add_child(_multimesh_renderer)

	_near_pool.prewarm(MAX_POOL_SIZE + CORPSE_POOL_BUFFER, _build_prewarm_variant_specs())

	_bound_events = SignalBinder.bind([
		[EventBus.noise_emitted, _on_noise_emitted],
		[EventBus.melee_attack_performed, _on_melee_attack_performed],
		[EventBus.melee_outcome_triggered, _on_melee_outcome_triggered],
		[EventBus.damage_requested, _on_damage_requested],
		[EventBus.entity_slow_requested, _on_entity_slow_requested],
		[EventBus.shot_fired, _on_shot_fired],
		[EventBus.projectile_segment_stepped, _on_projectile_segment_stepped],
		[EventBus.aim_state_changed, _on_aim_state_changed],
		[EventBus.character_effective_stats_updated, _on_character_effective_stats_updated],
		[EventBus.character_weapons_sync, _on_character_weapons_sync],
		[EventBus.character_loadout_updated, _on_character_loadout_updated],
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.weather_changed, _on_weather_changed],
		[EventBus.world_chunk_loaded, _on_world_chunk_loaded],
		[EventBus.world_chunk_lod_changed, _on_world_chunk_lod_changed],
		[EventBus.world_chunk_unloaded, _on_world_chunk_unloaded],
		[EventBus.world_state_reset, _on_world_state_reset],
		[EventBus.base_nav_edges_synced, _on_base_nav_edges_synced],
		[EventBus.base_nav_cells_synced, _on_base_nav_cells_synced],
		[EventBus.base_zone_changed, _on_base_zone_changed],
		[EventBus.pit_trap_triggered, _on_pit_trap_triggered],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _load_defaults() -> void:
	ZombieClipDriver.preload_shared_libraries()
	_melee_catalog = GameDataCatalog.load_melee_weapon_map()
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var horde_cfg := load("res://data/zombies/horde_config.tres") as ZombieHordeConfigData
	if horde_cfg != null:
		sim.config = horde_cfg
	var common := load("res://data/zombies/common_zombie.tres") as ZombieArchetypeData
	var tank := load("res://data/zombies/tank_zombie.tres") as ZombieArchetypeData
	if common != null:
		sim.register_archetype(common)
	if tank != null:
		sim.register_archetype(tank)

	var v_paths: Array[String] = [
		"res://data/zombies/variants/variant_civilian.tres",
		"res://data/zombies/variants/variant_worker.tres",
		"res://data/zombies/variants/variant_hiker.tres",
		"res://data/zombies/variants/variant_urban.tres",
		"res://data/zombies/variants/variant_office.tres",
	]
	for path: String in v_paths:
		var v := load(path) as ZombieVariantData
		if v != null:
			_common_variants.append(v)
			_all_variants.append(v)
			ZombieActor3D.preload_variant_scene(v.model_path)

	_tank_variant = load("res://data/zombies/variants/variant_tank.tres") as ZombieVariantData
	if _tank_variant == null:
		_tank_variant = ZombieVariantData.new()
	_all_variants.append(_tank_variant)
	ZombieActor3D.preload_variant_scene(_tank_variant.model_path)


func _build_prewarm_variant_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	for cv: ZombieVariantData in _common_variants:
		if not cv.model_path.is_empty():
			# 2 entradas por variante común + 1 tanque cada ~11 slots (~9% tanques)
			specs.append({"path": cv.model_path, "is_tank": false})
			specs.append({"path": cv.model_path, "is_tank": false})
	if _tank_variant != null and not _tank_variant.model_path.is_empty():
		specs.append({"path": _tank_variant.model_path, "is_tank": true})
	return specs


func set_hostility_enabled(enabled: bool) -> void:
	sim.hostility_enabled = enabled


func set_initial_spawn_exclusion(center: Vector3, radius_m: float) -> void:
	chunk_director.set_spawn_exclusion(center, radius_m)


func clear_initial_spawn_exclusion() -> void:
	chunk_director.clear_spawn_exclusion()


func spawn_zombie(archetype_id: StringName, pos: Vector3, spawn_chunk_key: String = "") -> StringName:
	var z_id: StringName = id_gen.next_id(&"zombie")
	var var_idx: int = _all_variants.size() - 1
	if archetype_id != &"tank" and not _common_variants.is_empty():
		var_idx = _rng.randi_range(0, _common_variants.size() - 1)
	sim.spawn_zombie(z_id, archetype_id, pos, var_idx, spawn_chunk_key)
	_multimesh_dirty = true
	return z_id


func spawn_test_population(
	total_count: int = 200,
	center: Vector3 = Vector3.ZERO,
	min_safe_radius: float = 20.0,
	max_radius: float = 140.0,
	tank_ratio: float = 0.07
) -> void:
	## Distribuye 200+ zombis entre bandas NEAR, MID y FAR dejando zona inicial segura.
	for i: int in total_count:
		var angle: float = _rng.randf_range(0.0, TAU)
		var t: float = float(i) / float(maxi(1, total_count - 1))
		var dist: float = lerpf(min_safe_radius, max_radius, pow(t, 0.85))
		var pos := center + Vector3(cos(angle) * dist, 0.05, sin(angle) * dist)
		var is_tank: bool = (_rng.randf() < tank_ratio)
		spawn_zombie(&"tank" if is_tank else &"common", pos)


func get_tier_summary() -> Dictionary:
	return sim.get_counts_by_tier()


func get_last_ai_step_usec() -> int:
	return sim.last_step_ai_usec


func _physics_process(delta: float) -> void:
	var targets: Array[Dictionary] = _collect_targets()
	# Sin objetivos vivos se conserva la última posición del observador (no el origen del mundo)
	if not targets.is_empty():
		_last_observer_pos = targets[0]["pos"]
	var observer_pos: Vector3 = _last_observer_pos
	_refresh_aim_focuses()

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
	# El choque contra una valla hace ruido y alerta a otros zombis (sin source_id: no señala a nadie)
	for impact: Dictionary in sim.drain_barrier_events():
		EventBus.noise_emitted.emit(impact["origin"], float(impact["radius"]), &"", &"barrier_impact")
	for fd: Dictionary in sim.drain_fall_deaths():
		var fall_rec: ZombieRecord = sim.records.get(fd["zombie_id"], null) as ZombieRecord
		if fall_rec != null:
			chunk_director.on_zombie_died(fall_rec, _total_world_hours)
			var fall_arch: ZombieArchetypeData = sim.get_archetype(fall_rec.archetype_id)
			EventBus.entity_died.emit(fd["zombie_id"], fall_arch.entity_type, fd["position"])
	for atk: Dictionary in attacks:
		EventBus.damage_requested.emit(
			atk["target_id"],
			float(atk["damage"]),
			atk["zombie_id"],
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
				"visibility_mult": EntityTags.get_actor_stealth_visibility(n3),
				"flashlight_on": EntityTags.is_actor_flashlight_on(n3),
			})
	return result


func _block_light_move(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	if _near_pool == null or not _near_pool.is_inside_tree():
		return to_pos
	return ZombieLightMoveBlocker.resolve(_near_pool.get_world_3d().direct_space_state, from_pos, to_pos)


func _check_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = _near_pool.get_world_3d().direct_space_state
	var start: Vector3 = from_pos + Vector3(0.0, 1.35, 0.0)
	var finish: Vector3 = to_pos + Vector3(0.0, 1.35, 0.0)
	return ObstacleProbeUtils.has_line_of_sight(space_state, start, finish)


func _on_noise_emitted(origin: Vector3, radius: float, source_id: StringName, _noise_type: StringName) -> void:
	sim.apply_noise(origin, radius, source_id)


func _on_melee_attack_performed(attacker_id: StringName, _origin: Vector3, direction: Vector3, weapon_id: StringName) -> void:
	_last_melee_attacker_id = attacker_id
	var mw: MeleeWeaponData = _melee_catalog.get(weapon_id, null) as MeleeWeaponData
	var kb: float = mw.knockback if mw != null else 4.0
	_recent_melee_attacks[attacker_id] = {
		"dir": MathUtils.flat_direction(direction),
		"knockback": kb,
	}


func _on_melee_outcome_triggered(target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_pos: Vector3) -> void:
	var rec: ZombieRecord = sim.records.get(target_id, null) as ZombieRecord
	if rec == null or rec.is_dead:
		return
	var res: Dictionary = sim.apply_melee_outcome(target_id, dismembered, knocked_down, instant_kill)
	var killed_now: bool = bool(res["killed"])
	var dism_now: bool = bool(res["dismembered"])
	var kd_now: bool = bool(res["knocked_down"])
	if res["changed"]:
		EventBus.zombie_state_changed.emit(target_id, rec.ai_state, rec.is_dismembered)
	if killed_now or dism_now or kd_now:
		EventBus.melee_outcome_confirmed.emit(_last_melee_attacker_id, target_id, dism_now, kd_now, killed_now, hit_pos)
	if killed_now:
		chunk_director.on_zombie_died(rec, _total_world_hours)
		var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
		if _near_pool != null:
			_near_pool.trigger_hit_flash(target_id)
		EventBus.hit_confirmed.emit(target_id, rec.max_hp, true, hit_pos)
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)
		if _last_melee_attacker_id != &"":
			EventBus.kill_confirmed.emit(_last_melee_attacker_id, target_id, arch.entity_type, rec.position)


func _on_entity_slow_requested(entity_id: StringName, slow_factor: float, duration_sec: float) -> void:
	sim.apply_slow(entity_id, slow_factor, duration_sec)


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool, weapon_id: StringName = &"") -> void:
	var rec: ZombieRecord = sim.records.get(target_id, null) as ZombieRecord
	if rec == null or rec.is_dead or amount <= 0.0:
		return
	var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
	var unalerted_mult: float = _ballistics.get_unalerted_damage_mult(source_id)
	var applied_dmg: float = amount
	var killed: bool = false
	if is_melee:
		if unalerted_mult > 1.0 and not rec.is_alerted():
			applied_dmg = amount * unalerted_mult
		killed = sim.apply_damage(target_id, amount, source_id, hit_position, unalerted_mult)
		if not killed and _recent_melee_attacks.has(source_id):
			var atk: Dictionary = _recent_melee_attacks[source_id]
			sim.apply_knockback(target_id, atk["dir"], float(atk["knockback"]))
	else:
		var hit_zone: ZombieDamageLogic.HitZone = ZombieDamageLogic.resolve_hit_zone_from_height(
			hit_position,
			rec.position,
			arch.body_height,
			rec.is_dismembered
		)
		var hs_mult: float = _get_shooter_headshot_mult(source_id, weapon_id)
		var body_mult: float = _get_shooter_body_mult(source_id, weapon_id)
		var full_hp_hs_mult: float = _ballistics.get_full_hp_headshot_mult(source_id)
		var z_res: Dictionary = sim.apply_zonal_damage(
			target_id, amount, hit_zone, source_id, hit_position, hs_mult, unalerted_mult, full_hp_hs_mult, body_mult
		)
		applied_dmg = float(z_res["damage_applied"])
		killed = bool(z_res["killed"])
		if bool(z_res["dismembered"]) or bool(z_res["knocked_down"]):
			EventBus.zombie_state_changed.emit(target_id, rec.ai_state, rec.is_dismembered)

	if _near_pool != null:
		_near_pool.trigger_hit_flash(target_id)
	EventBus.hit_confirmed.emit(target_id, applied_dmg, killed, hit_position)
	if killed:
		chunk_director.on_zombie_died(rec, _total_world_hours)
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)
		if source_id != &"":
			EventBus.kill_confirmed.emit(source_id, target_id, arch.entity_type, rec.position)


func _on_shot_fired(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	max_range: float,
	damage: float,
	remaining_hits: int = 1
) -> void:
	# Armas con proyectil físico se resuelven en _on_projectile_segment_stepped
	var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if (rw != null and rw.uses_projectile) or max_range <= 0.0 or remaining_hits <= 0:
		return
	var dir_n: Vector3 = direction.normalized()
	if dir_n.length_squared() <= 0.0001:
		return
	_record_shooter_weapon(shooter_id, weapon_id)
	# Soporta disparos a larga distancia y perforación contra zombis MID (sin collider físico)
	var hits_left: int = remaining_hits
	var excluded_mid: Array[StringName] = []
	var space_state: PhysicsDirectSpaceState3D = null
	if _near_pool != null and _near_pool.is_inside_tree():
		space_state = _near_pool.get_world_3d().direct_space_state
	var los_origin: Vector3 = origin

	while hits_left > 0:
		var mid_hit: Dictionary = sim.find_mid_ray_hit(origin, dir_n, max_range, excluded_mid)
		if mid_hit.is_empty():
			break
		var mid_id: StringName = mid_hit["zombie_id"] as StringName
		var hit_pos: Vector3 = mid_hit["position"] as Vector3
		if space_state != null and not ObstacleProbeUtils.has_line_of_sight(space_state, los_origin, hit_pos, [], 1 | 4 | 8):
			break
		if not _apply_mid_zombie_hit(mid_id, shooter_id, hit_pos, damage, weapon_id):
			excluded_mid.append(mid_id)
			continue
		EventBus.mid_shot_hit.emit(shooter_id, hit_pos)
		excluded_mid.append(mid_id)
		los_origin = hit_pos
		hits_left -= 1


func _on_projectile_segment_stepped(
	projectile_id: int,
	shooter_id: StringName,
	from_pos: Vector3,
	to_pos: Vector3,
	damage: float,
	weapon_id: StringName = &"",
	remaining_hits: int = 1
) -> void:
	if remaining_hits <= 0 or damage <= 0.0:
		return
	var seg: Vector3 = to_pos - from_pos
	var seg_len: float = seg.length()
	if seg_len <= 0.0001:
		return
	var dir: Vector3 = seg / seg_len
	_record_shooter_weapon(shooter_id, weapon_id)
	var hits_left: int = remaining_hits
	var excluded: Array[StringName] = _ballistics.get_pierced_mid(projectile_id).duplicate()
	while hits_left > 0:
		var mid_hit: Dictionary = sim.find_mid_ray_hit(from_pos, dir, seg_len, excluded)
		if mid_hit.is_empty():
			break
		var mid_id: StringName = mid_hit["zombie_id"] as StringName
		var hit_pos: Vector3 = mid_hit["position"] as Vector3
		if not _apply_mid_zombie_hit(mid_id, shooter_id, hit_pos, damage, weapon_id):
			excluded.append(mid_id)
			continue
		_ballistics.record_pierced_mid(projectile_id, mid_id)
		EventBus.projectile_mid_hit.emit(projectile_id, hit_pos)
		excluded.append(mid_id)
		hits_left -= 1


func _apply_mid_zombie_hit(z_id: StringName, shooter_id: StringName, hit_pos: Vector3, damage: float, weapon_id: StringName = &"") -> bool:
	var rec: ZombieRecord = sim.records.get(z_id, null) as ZombieRecord
	if rec == null or rec.is_dead:
		return false
	var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
	var hit_zone: ZombieDamageLogic.HitZone = ZombieDamageLogic.resolve_hit_zone_from_height(
		hit_pos,
		rec.position,
		arch.body_height,
		rec.is_dismembered
	)
	var hs_mult: float = _get_shooter_headshot_mult(shooter_id, weapon_id)
	var body_mult: float = _get_shooter_body_mult(shooter_id, weapon_id)
	var unalerted_mult: float = _ballistics.get_unalerted_damage_mult(shooter_id)
	var full_hp_hs_mult: float = _ballistics.get_full_hp_headshot_mult(shooter_id)
	var z_res: Dictionary = sim.apply_zonal_damage(
		z_id, damage, hit_zone, shooter_id, hit_pos, hs_mult, unalerted_mult, full_hp_hs_mult, body_mult
	)
	var applied_dmg: float = float(z_res["damage_applied"])
	var killed: bool = bool(z_res["killed"])
	if bool(z_res["dismembered"]) or bool(z_res["knocked_down"]):
		_multimesh_dirty = true
		EventBus.zombie_state_changed.emit(z_id, rec.ai_state, rec.is_dismembered)
	EventBus.hit_confirmed.emit(z_id, applied_dmg, killed, hit_pos)
	if killed:
		_multimesh_dirty = true
		chunk_director.on_zombie_died(rec, _total_world_hours)
		EventBus.entity_died.emit(z_id, arch.entity_type, rec.position)
		if shooter_id != &"":
			EventBus.kill_confirmed.emit(shooter_id, z_id, arch.entity_type, rec.position)
	return true


func _clear_all_zombies() -> void:
	if _near_pool != null:
		_near_pool.release_all()
	_recent_melee_attacks.clear()
	_last_melee_attacker_id = &""
	_aiming_shooters.clear()
	_ballistics.clear_projectiles()
	chunk_director.reset()
	sim.aim_focuses.clear()
	sim.fall_deaths.clear()
	sim.barrier_events.clear()
	sim.barrier_pressure.clear()
	sim.records.clear()
	_last_horde_intensity = -1.0
	_multimesh_accum = 0.0
	_multimesh_dirty = false
	_cleanup_accum = 0.0
	_horde_prox_accum = 0.0
	if _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)


func _on_aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, _reticle_type: int) -> void:
	_record_shooter_weapon(entity_id, weapon_id)
	if is_aiming:
		_aiming_shooters[entity_id] = true
	else:
		_aiming_shooters.erase(entity_id)
		sim.clear_aim_focus(entity_id)


func _on_character_effective_stats_updated(char_id: StringName, stats_snapshot: Dictionary) -> void:
	_ballistics.update_shooter_stats(char_id, stats_snapshot)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, _melee_id: StringName, _slot_idx: int) -> void:
	_record_shooter_weapon(char_id, ranged_id)


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	if loadout.has("equipped_ranged_id"):
		_record_shooter_weapon(char_id, StringName(str(loadout["equipped_ranged_id"])))


func _record_shooter_weapon(char_id: StringName, weapon_id: StringName) -> void:
	_ballistics.record_shooter_weapon(char_id, weapon_id, _ranged_catalog)


func _get_shooter_headshot_mult(shooter_id: StringName, weapon_id: StringName = &"") -> float:
	return _ballistics.get_headshot_mult(shooter_id, weapon_id, _ranged_catalog)


func _get_shooter_body_mult(shooter_id: StringName, weapon_id: StringName = &"") -> float:
	return _ballistics.get_body_mult(shooter_id, weapon_id, _ranged_catalog)


func _refresh_aim_focuses() -> void:
	if _aiming_shooters.is_empty():
		return
	for group_name: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			var n3 := node as Node3D
			if n3 == null or not n3.has_meta(EntityTags.META_ENTITY_ID):
				continue
			var sid: StringName = n3.get_meta(EntityTags.META_ENTITY_ID) as StringName
			if not _aiming_shooters.has(sid):
				continue
			sim.set_aim_focus(sid, n3.global_position, EntityTags.get_actor_aim_forward(n3))


func _on_world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int) -> void:
	_total_world_hours = float(maxi(0, day_count - 1)) * 24.0 + fposmod(time_of_day_hours, 24.0)
	_env_phase_id = phase_id if phase_id != &"" else &"day"
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)


func _on_weather_changed(weather_id: StringName, visibility_factor: float) -> void:
	_env_weather_id = weather_id if weather_id != &"" else &"clear_haze"
	_env_visibility_factor = visibility_factor
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)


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
		sim
	)
	for sp: Dictionary in spawns:
		spawn_zombie(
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
		sim.remove_zombie(z_id)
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
	sim.trap_zombie_in_pit(actor_id, pit_id, pit_center, trap_sec, tank_trap_sec)


func _on_base_zone_changed(placed: bool, p_base_pos: Vector3, safe_radius_m: float) -> void:
	_bus_safe_zone_synced = true
	_bus_safe_zone_center = p_base_pos if placed else Vector3.ZERO
	_bus_safe_zone_radius = maxf(0.0, safe_radius_m) if placed else 0.0
	sim.safe_zone_center = _bus_safe_zone_center
	sim.safe_zone_radius = _bus_safe_zone_radius


func _on_world_state_reset() -> void:
	_ballistics.clear_all()
	_total_world_hours = 0.0
	_env_phase_id = &"day"
	_env_weather_id = &"clear_haze"
	_env_visibility_factor = 1.0
	_bus_safe_zone_synced = false
	_bus_safe_zone_center = Vector3.ZERO
	_bus_safe_zone_radius = 0.0
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 0.0
	sim.set_environment_perception(_env_phase_id, _env_weather_id, _env_visibility_factor)
	_clear_all_zombies()


func export_state() -> Dictionary:
	return {
		"id_counters": id_gen.export_counters(),
		"sim": sim.to_dict(false),
		"chunk_director": chunk_director.to_dict(),
	}


func import_state(data: Dictionary) -> void:
	_clear_all_zombies()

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

	var cd_raw: Variant = data.get("chunk_director", {})
	if cd_raw is Dictionary:
		chunk_director.from_dict(cd_raw as Dictionary)

	if _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)
