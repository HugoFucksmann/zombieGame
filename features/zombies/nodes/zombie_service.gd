class_name ZombieService
extends Node

## Servicio de escena para gestión de zombis (200+ zombis en 3 niveles SimLod):
## - NEAR: pool de nodos ZombieActor3D con física Jolt y colisiones.
## - MID:  ZombieMultiMeshRenderer sin nodos ni físicas.
## - FAR:  simulación pura en ZombieSimLogic sin render.

const MAX_POOL_SIZE: int = 72
const CORPSE_POOL_BUFFER: int = 24
const MAX_TRACKED_PIERCING_PROJECTILES: int = 64

var sim: ZombieSimLogic = ZombieSimLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var _last_observer_pos: Vector3 = Vector3.ZERO

var _common_variants: Array[ZombieVariantData] = []
var _tank_variant: ZombieVariantData
var _all_variants: Array[ZombieVariantData] = []

var _actor_container: Node3D
var _multimesh_renderer: ZombieMultiMeshRenderer
var _free_actors: Array[ZombieActor3D] = []
var _active_actors: Dictionary = {} # zombie_id -> ZombieActor3D
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _recent_melee_attacks: Dictionary = {} # attacker_id -> {"dir": Vector3, "knockback": float}
var _obstacle_sensor: ZombieObstacleSensor = ZombieObstacleSensor.new()
var _aiming_shooters: Dictionary = {} # shooter_id -> true
var _shooter_stats: Dictionary = {} # char_id -> CombatStatsSnapshot
var _shooter_weapon_category: Dictionary = {} # char_id -> int (RangedWeaponData.WeaponCategory)
var _pierced_mid_by_projectile: Dictionary = {} # projectile_id: int -> Array[StringName]
var _pierced_mid_order: Array[int] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 202611
	_load_defaults()
	sim.move_blocker = Callable(self, "_block_light_move")

	_actor_container = Node3D.new()
	_actor_container.name = "NearZombiePool"
	add_child(_actor_container)

	_multimesh_renderer = ZombieMultiMeshRenderer.new()
	_multimesh_renderer.name = "MidZombieMultiMesh"
	add_child(_multimesh_renderer)

	_prewarm_pool(MAX_POOL_SIZE + CORPSE_POOL_BUFFER)

	EventBus.noise_emitted.connect(_on_noise_emitted)
	EventBus.melee_attack_performed.connect(_on_melee_attack_performed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.damage_requested.connect(_on_damage_requested)
	EventBus.shot_fired.connect(_on_shot_fired)
	EventBus.projectile_segment_stepped.connect(_on_projectile_segment_stepped)
	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.character_effective_stats_updated.connect(_on_character_effective_stats_updated)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _load_defaults() -> void:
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

	_tank_variant = load("res://data/zombies/variants/variant_tank.tres") as ZombieVariantData
	if _tank_variant == null:
		_tank_variant = ZombieVariantData.new()
	_all_variants.append(_tank_variant)


func _prewarm_pool(count: int) -> void:
	for i: int in count:
		var actor := ZombieActor3D.new()
		actor.name = "ZombiePool_%02d" % i
		_actor_container.add_child(actor)
		_free_actors.append(actor)


func set_hostility_enabled(enabled: bool) -> void:
	sim.hostility_enabled = enabled


func spawn_zombie(archetype_id: StringName, pos: Vector3) -> StringName:
	var z_id: StringName = id_gen.next_id(&"zombie")
	var var_idx: int = _all_variants.size() - 1
	if archetype_id != &"tank" and not _common_variants.is_empty():
		var_idx = _rng.randi_range(0, _common_variants.size() - 1)
	sim.spawn_zombie(z_id, archetype_id, pos, var_idx)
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

	var space_state: PhysicsDirectSpaceState3D = _actor_container.get_world_3d().direct_space_state
	var sensor_map: Dictionary = _obstacle_sensor.sample_batch(
		space_state,
		_active_actors,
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

	_sync_near_pool(delta)
	_multimesh_renderer.update_batches(sim.records, _all_variants)
	_cleanup_dead_records()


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
			})
	return result


func _block_light_move(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	if _actor_container == null or not _actor_container.is_inside_tree():
		return to_pos
	return ZombieLightMoveBlocker.resolve(_actor_container.get_world_3d().direct_space_state, from_pos, to_pos)


func _check_line_of_sight(from_pos: Vector3, to_pos: Vector3) -> bool:
	var space_state: PhysicsDirectSpaceState3D = _actor_container.get_world_3d().direct_space_state
	var start: Vector3 = from_pos + Vector3(0.0, 1.35, 0.0)
	var finish: Vector3 = to_pos + Vector3(0.0, 1.35, 0.0)
	return ObstacleProbeUtils.has_line_of_sight(space_state, start, finish)


func _sync_near_pool(delta: float) -> void:
	# Liberar actores que pasaron a MID/FAR o terminaron su animación de muerte
	for z_id: StringName in _active_actors.keys():
		var actor: ZombieActor3D = _active_actors[z_id] as ZombieActor3D
		var rec: ZombieRecord = sim.records.get(z_id, null) as ZombieRecord
		var should_release: bool = (rec == null)
		if rec != null:
			if rec.is_dead and rec.dead_cleanup_timer >= 2.4:
				should_release = true
			elif not rec.is_dead and rec.lod_tier != SimLod.Tier.NEAR:
				should_release = true
		if should_release:
			actor.deactivate()
			_active_actors.erase(z_id)
			_free_actors.append(actor)

	# Activar nodos para zombis NEAR que aún no tienen cuerpo físico
	for rec: ZombieRecord in sim.records.values():
		if rec.is_dead or rec.lod_tier != SimLod.Tier.NEAR:
			continue
		if _active_actors.has(rec.zombie_id):
			continue
		if _free_actors.is_empty():
			_reclaim_oldest_dead_actor()
		if _free_actors.is_empty():
			# Red de seguridad: si todos los actores del pool están ocupados por zombis vivos,
			# degradamos el excedente a MID para que siga renderizándose y pueda recibir impactos.
			rec.lod_tier = SimLod.Tier.MID
			rec.last_sensor = {}
			continue
		var actor: ZombieActor3D = _free_actors.pop_back()
		var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
		var v_idx: int = posmod(rec.variant_index, _all_variants.size()) if not _all_variants.is_empty() else 0
		var variant: ZombieVariantData = _all_variants[v_idx] if not _all_variants.is_empty() else ZombieVariantData.new()
		actor.activate(rec, arch, variant)
		_active_actors[rec.zombie_id] = actor

	for actor: ZombieActor3D in _active_actors.values():
		actor.step_physics(delta)


func _reclaim_oldest_dead_actor() -> void:
	var best_id: StringName = &""
	var best_timer: float = -1.0
	for z_id: StringName in _active_actors.keys():
		var rec: ZombieRecord = sim.records.get(z_id, null) as ZombieRecord
		if rec == null or rec.is_dead:
			var t: float = rec.dead_cleanup_timer if rec != null else INF
			if t > best_timer:
				best_timer = t
				best_id = z_id
	if best_id != &"":
		var actor: ZombieActor3D = _active_actors[best_id] as ZombieActor3D
		_active_actors.erase(best_id)
		if actor != null:
			actor.deactivate()
			_free_actors.append(actor)


func _cleanup_dead_records() -> void:
	var to_remove: Array[StringName] = []
	for z_id: StringName in sim.records.keys():
		var rec: ZombieRecord = sim.records[z_id] as ZombieRecord
		if rec.is_dead and rec.dead_cleanup_timer >= 2.8 and not _active_actors.has(z_id):
			to_remove.append(z_id)
	for z_id: StringName in to_remove:
		sim.remove_zombie(z_id)


func _on_noise_emitted(origin: Vector3, radius: float, source_id: StringName, _noise_type: StringName) -> void:
	sim.apply_noise(origin, radius, source_id)


func _on_melee_attack_performed(attacker_id: StringName, _origin: Vector3, direction: Vector3, weapon_id: StringName) -> void:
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
	if res["changed"]:
		EventBus.zombie_state_changed.emit(target_id, rec.ai_state, rec.is_dismembered)
	if bool(res["killed"]):
		var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
		if _active_actors.has(target_id):
			(_active_actors[target_id] as ZombieActor3D).trigger_hit_flash()
		EventBus.hit_confirmed.emit(target_id, rec.max_hp, true, hit_pos)
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool, weapon_id: StringName = &"") -> void:
	var rec: ZombieRecord = sim.records.get(target_id, null) as ZombieRecord
	if rec == null or rec.is_dead or amount <= 0.0:
		return
	var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
	var applied_dmg: float = amount
	var killed: bool = false
	if is_melee:
		killed = sim.apply_damage(target_id, amount, source_id, hit_position)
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
		var z_res: Dictionary = sim.apply_zonal_damage(target_id, amount, hit_zone, source_id, hit_position, hs_mult)
		applied_dmg = float(z_res["damage_applied"])
		killed = bool(z_res["killed"])
		if bool(z_res["dismembered"]) or bool(z_res["knocked_down"]):
			EventBus.zombie_state_changed.emit(target_id, rec.ai_state, rec.is_dismembered)

	if _active_actors.has(target_id):
		(_active_actors[target_id] as ZombieActor3D).trigger_hit_flash()
	EventBus.hit_confirmed.emit(target_id, applied_dmg, killed, hit_position)
	if killed:
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)


func _on_shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float) -> void:
	# Armas con proyectil físico se resuelven en _on_projectile_segment_stepped
	var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if (rw != null and rw.uses_projectile) or max_range <= 0.0:
		return
	_record_shooter_weapon(shooter_id, weapon_id)
	# Soporta disparos a larga distancia contra zombis MID (sin collider físico)
	var mid_hit: Dictionary = sim.find_mid_ray_hit(origin, direction, max_range)
	if mid_hit.is_empty():
		return
	var hit_pos: Vector3 = mid_hit["position"]
	var space_state: PhysicsDirectSpaceState3D = _actor_container.get_world_3d().direct_space_state
	if not ObstacleProbeUtils.has_line_of_sight(space_state, origin, hit_pos, [], 1 | 4 | 8):
		return

	if _apply_mid_zombie_hit(mid_hit["zombie_id"] as StringName, shooter_id, hit_pos, damage, weapon_id):
		EventBus.mid_shot_hit.emit(shooter_id, hit_pos)


func _on_projectile_segment_stepped(projectile_id: int, shooter_id: StringName, from_pos: Vector3, to_pos: Vector3, damage: float, weapon_id: StringName = &"") -> void:
	var seg: Vector3 = to_pos - from_pos
	var seg_len: float = seg.length()
	if seg_len <= 0.0001 or damage <= 0.0:
		return
	var dir: Vector3 = seg / seg_len
	var excluded: Array[StringName] = _get_pierced_mid_for_projectile(projectile_id)
	var mid_hit: Dictionary = sim.find_mid_ray_hit(from_pos, dir, seg_len, excluded)
	if mid_hit.is_empty():
		return
	var mid_id: StringName = mid_hit["zombie_id"] as StringName
	var hit_pos: Vector3 = mid_hit["position"]
	if _apply_mid_zombie_hit(mid_id, shooter_id, hit_pos, damage, weapon_id):
		_record_pierced_mid(projectile_id, mid_id)
		EventBus.projectile_mid_hit.emit(projectile_id, hit_pos)


func _get_pierced_mid_for_projectile(projectile_id: int) -> Array[StringName]:
	if _pierced_mid_by_projectile.has(projectile_id):
		return _pierced_mid_by_projectile[projectile_id] as Array[StringName]
	var empty: Array[StringName] = []
	return empty


func _record_pierced_mid(projectile_id: int, zombie_id: StringName) -> void:
	if not _pierced_mid_by_projectile.has(projectile_id):
		if _pierced_mid_order.size() >= MAX_TRACKED_PIERCING_PROJECTILES:
			var oldest_id: int = _pierced_mid_order.pop_front()
			_pierced_mid_by_projectile.erase(oldest_id)
		var arr: Array[StringName] = [zombie_id]
		_pierced_mid_by_projectile[projectile_id] = arr
		_pierced_mid_order.append(projectile_id)
		return
	var existing: Array[StringName] = _pierced_mid_by_projectile[projectile_id] as Array[StringName]
	if not existing.has(zombie_id):
		existing.append(zombie_id)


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
	var z_res: Dictionary = sim.apply_zonal_damage(z_id, damage, hit_zone, shooter_id, hit_pos, hs_mult)
	var applied_dmg: float = float(z_res["damage_applied"])
	var killed: bool = bool(z_res["killed"])
	if bool(z_res["dismembered"]) or bool(z_res["knocked_down"]):
		EventBus.zombie_state_changed.emit(z_id, rec.ai_state, rec.is_dismembered)
	EventBus.hit_confirmed.emit(z_id, applied_dmg, killed, hit_pos)
	if killed:
		EventBus.entity_died.emit(z_id, arch.entity_type, rec.position)
	return true


func _clear_all_zombies() -> void:
	for z_id: StringName in _active_actors.keys():
		var actor: ZombieActor3D = _active_actors[z_id] as ZombieActor3D
		if actor != null:
			actor.deactivate()
			_free_actors.append(actor)
	_active_actors.clear()
	_recent_melee_attacks.clear()
	_aiming_shooters.clear()
	_pierced_mid_by_projectile.clear()
	_pierced_mid_order.clear()
	sim.aim_focuses.clear()
	sim.fall_deaths.clear()
	sim.barrier_events.clear()
	sim.records.clear()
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
	var snap: CombatStatsSnapshot = _shooter_stats.get(char_id, null) as CombatStatsSnapshot
	if snap == null:
		snap = CombatStatsSnapshot.new()
		_shooter_stats[char_id] = snap
	snap.apply(stats_snapshot)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, _melee_id: StringName, _slot_idx: int) -> void:
	_record_shooter_weapon(char_id, ranged_id)


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	if loadout.has("equipped_ranged_id"):
		_record_shooter_weapon(char_id, StringName(str(loadout["equipped_ranged_id"])))


func _record_shooter_weapon(char_id: StringName, weapon_id: StringName) -> void:
	if char_id == &"" or weapon_id == &"":
		return
	var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if rw != null:
		_shooter_weapon_category[char_id] = int(rw.category)


func _get_shooter_headshot_mult(shooter_id: StringName, weapon_id: StringName = &"") -> float:
	var snap: CombatStatsSnapshot = _shooter_stats.get(shooter_id, null) as CombatStatsSnapshot
	if snap == null:
		return 1.0
	if weapon_id != &"":
		var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
		if rw != null:
			return snap.get_headshot_damage_mult(int(rw.category))
	var cat: int = int(_shooter_weapon_category.get(shooter_id, -1))
	if cat >= 0:
		return snap.get_headshot_damage_mult(cat)
	return snap.headshot_damage_mult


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


func _on_world_state_reset() -> void:
	_shooter_stats.clear()
	_shooter_weapon_category.clear()
	_clear_all_zombies()


func export_state() -> Dictionary:
	return {
		"id_counters": id_gen.export_counters(),
		"sim": sim.to_dict(false),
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

	if _multimesh_renderer != null:
		_multimesh_renderer.update_batches(sim.records, _all_variants)
