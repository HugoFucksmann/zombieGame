class_name MutantCombatEventHandler
extends RefCounted

## Traduce eventos de combate de `EventBus` (melee, daño, disparos, proyectiles, puntería y estadísticas del tirador)
## en daño sobre `MutantSimLogic`, incluidos los impactos sobre mutados MID sin colisionador físico.
## Es dueño del estado de combate (catálogos de armas, ataques melee recientes, tiradores apuntando y balística).

var melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var ballistics: MutantBallisticsTracker = MutantBallisticsTracker.new()

var _svc: MutantService
var _recent_melee_attacks: Dictionary = {} # attacker_id -> {"dir": Vector3, "knockback": float}
var _aiming_shooters: Dictionary = {} # shooter_id -> true


func _init(p_service: MutantService) -> void:
	_svc = p_service


## Limpia el estado volátil al vaciar la simulación (sin tocar estadísticas de tiradores).
func clear_runtime() -> void:
	_recent_melee_attacks.clear()
	_aiming_shooters.clear()
	ballistics.clear_projectiles()


func clear_all() -> void:
	ballistics.clear_all()


func on_melee_attack_performed(attacker_id: StringName, _origin: Vector3, direction: Vector3, weapon_id: StringName) -> void:
	var mw: MeleeWeaponData = melee_catalog.get(weapon_id, null) as MeleeWeaponData
	var kb: float = mw.knockback if mw != null else 4.0
	if weapon_id == MeleeSwingClips.SHOVE_WEAPON_ID:
		kb = MeleeSwingClips.SHOVE_KNOCKBACK
	_recent_melee_attacks[attacker_id] = {
		"dir": MathUtils.flat_direction(direction),
		"knockback": kb,
	}


func on_melee_outcome_triggered(target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_pos: Vector3, attacker_id: StringName = &"") -> void:
	var rec: MutantRecord = _svc.sim.records.get(target_id, null) as MutantRecord
	if rec == null or rec.is_dead:
		return
	var res: Dictionary = _svc.sim.apply_melee_outcome(target_id, dismembered, knocked_down, instant_kill)
	var killed_now: bool = bool(res["killed"])
	var dism_now: bool = bool(res["dismembered"])
	var kd_now: bool = bool(res["knocked_down"])
	if killed_now or dism_now or kd_now:
		EventBus.melee_outcome_confirmed.emit(attacker_id, target_id, dism_now, kd_now, killed_now, hit_pos)
	if killed_now:
		_svc.chunk_director.on_mutant_died(rec, _svc.get_total_world_hours())
		var arch: MutantArchetypeData = _svc.sim.get_archetype(rec.archetype_id)
		_svc.trigger_hit_flash(target_id)
		EventBus.hit_confirmed.emit(target_id, rec.max_hp, true, hit_pos)
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)
		if attacker_id != &"":
			EventBus.kill_confirmed.emit(attacker_id, target_id, arch.entity_type, rec.position)


func on_damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool, weapon_id: StringName = &"") -> void:
	var rec: MutantRecord = _svc.sim.records.get(target_id, null) as MutantRecord
	if rec == null or rec.is_dead or amount <= 0.0:
		return
	var arch: MutantArchetypeData = _svc.sim.get_archetype(rec.archetype_id)
	var unalerted_mult: float = ballistics.get_unalerted_damage_mult(source_id)
	var applied_dmg: float = amount
	var killed: bool = false
	if is_melee:
		if unalerted_mult > 1.0 and not rec.is_alerted():
			applied_dmg = amount * unalerted_mult
		killed = _svc.sim.apply_damage(target_id, amount, source_id, hit_position, unalerted_mult)
		if not killed and _recent_melee_attacks.has(source_id):
			var atk: Dictionary = _recent_melee_attacks[source_id]
			_svc.sim.apply_knockback(target_id, atk["dir"], float(atk["knockback"]))
	else:
		var hit_zone: MutantDamageLogic.HitZone = MutantDamageLogic.resolve_hit_zone_from_height(
			hit_position,
			rec.position,
			arch.body_height,
			rec.is_dismembered,
			arch.clip_profile == &"crawler"
		)
		var hs_mult: float = get_shooter_headshot_mult(source_id, weapon_id)
		var body_mult: float = get_shooter_body_mult(source_id, weapon_id)
		var full_hp_hs_mult: float = ballistics.get_full_hp_headshot_mult(source_id)
		var z_res: Dictionary = _svc.sim.apply_zonal_damage(
			target_id, amount, hit_zone, source_id, hit_position, hs_mult, unalerted_mult, full_hp_hs_mult, body_mult
		)
		applied_dmg = float(z_res["damage_applied"])
		killed = bool(z_res["killed"])
		if hit_zone == MutantDamageLogic.HitZone.HEAD and applied_dmg > 0.0:
			EventBus.headshot_confirmed.emit(source_id, target_id, hit_position)

	_svc.trigger_hit_flash(target_id)
	EventBus.hit_confirmed.emit(target_id, applied_dmg, killed, hit_position)
	if killed:
		_svc.chunk_director.on_mutant_died(rec, _svc.get_total_world_hours())
		EventBus.entity_died.emit(target_id, arch.entity_type, rec.position)
		if not EntityTags.is_environment_source(source_id):
			EventBus.kill_confirmed.emit(source_id, target_id, arch.entity_type, rec.position)


func on_shot_fired(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	max_range: float,
	damage: float,
	remaining_hits: int = 1
) -> void:
	# Armas con proyectil físico se resuelven en _on_projectile_segment_stepped
	var rw: RangedWeaponData = ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if (rw != null and rw.uses_projectile) or max_range <= 0.0 or remaining_hits <= 0:
		return
	var dir_n: Vector3 = direction.normalized()
	if dir_n.length_squared() <= 0.0001:
		return
	record_shooter_weapon(shooter_id, weapon_id)
	# Soporta disparos a larga distancia y perforación contra mutados MID (sin collider físico)
	var hits_left: int = remaining_hits
	var excluded_mid: Array[StringName] = []
	var space_state: PhysicsDirectSpaceState3D = _svc.get_physics_space()
	var los_origin: Vector3 = origin

	while hits_left > 0:
		var mid_hit: Dictionary = _svc.sim.find_mid_ray_hit(origin, dir_n, max_range, excluded_mid)
		if mid_hit.is_empty():
			break
		var mid_id: StringName = mid_hit["mutant_id"] as StringName
		var hit_pos: Vector3 = mid_hit["position"] as Vector3
		if space_state != null and not ObstacleProbeUtils.has_line_of_sight(space_state, los_origin, hit_pos, [], 1 | 4 | 8):
			break
		var mid_dmg: float = damage * (CombatBallisticsUtils.range_falloff_mult(origin.distance_to(hit_pos), rw.get_falloff()) if rw != null else 1.0)
		if not _apply_mid_mutant_hit(mid_id, shooter_id, hit_pos, mid_dmg, weapon_id):
			excluded_mid.append(mid_id)
			continue
		EventBus.mid_shot_hit.emit(shooter_id, hit_pos)
		excluded_mid.append(mid_id)
		los_origin = hit_pos
		hits_left -= 1


func on_projectile_segment_stepped(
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
	record_shooter_weapon(shooter_id, weapon_id)
	var hits_left: int = remaining_hits
	var excluded: Array[StringName] = ballistics.get_pierced_mid(projectile_id).duplicate()
	while hits_left > 0:
		var mid_hit: Dictionary = _svc.sim.find_mid_ray_hit(from_pos, dir, seg_len, excluded)
		if mid_hit.is_empty():
			break
		var mid_id: StringName = mid_hit["mutant_id"] as StringName
		var hit_pos: Vector3 = mid_hit["position"] as Vector3
		if not _apply_mid_mutant_hit(mid_id, shooter_id, hit_pos, damage, weapon_id):
			excluded.append(mid_id)
			continue
		ballistics.record_pierced_mid(projectile_id, mid_id)
		EventBus.projectile_mid_hit.emit(projectile_id, hit_pos)
		excluded.append(mid_id)
		hits_left -= 1


func _apply_mid_mutant_hit(z_id: StringName, shooter_id: StringName, hit_pos: Vector3, damage: float, weapon_id: StringName = &"") -> bool:
	var rec: MutantRecord = _svc.sim.records.get(z_id, null) as MutantRecord
	if rec == null or rec.is_dead:
		return false
	var arch: MutantArchetypeData = _svc.sim.get_archetype(rec.archetype_id)
	var hit_zone: MutantDamageLogic.HitZone = MutantDamageLogic.resolve_hit_zone_from_height(
		hit_pos,
		rec.position,
		arch.body_height,
		rec.is_dismembered,
		arch.clip_profile == &"crawler"
	)
	var hs_mult: float = get_shooter_headshot_mult(shooter_id, weapon_id)
	var body_mult: float = get_shooter_body_mult(shooter_id, weapon_id)
	var unalerted_mult: float = ballistics.get_unalerted_damage_mult(shooter_id)
	var full_hp_hs_mult: float = ballistics.get_full_hp_headshot_mult(shooter_id)
	var z_res: Dictionary = _svc.sim.apply_zonal_damage(
		z_id, damage, hit_zone, shooter_id, hit_pos, hs_mult, unalerted_mult, full_hp_hs_mult, body_mult
	)
	var applied_dmg: float = float(z_res["damage_applied"])
	var killed: bool = bool(z_res["killed"])
	if hit_zone == MutantDamageLogic.HitZone.HEAD and applied_dmg > 0.0:
		EventBus.headshot_confirmed.emit(shooter_id, z_id, hit_pos)
	if bool(z_res["dismembered"]) or bool(z_res["knocked_down"]):
		_svc.mark_multimesh_dirty()
	EventBus.hit_confirmed.emit(z_id, applied_dmg, killed, hit_pos)
	if killed:
		_svc.mark_multimesh_dirty()
		_svc.chunk_director.on_mutant_died(rec, _svc.get_total_world_hours())
		EventBus.entity_died.emit(z_id, arch.entity_type, rec.position)
		if shooter_id != &"":
			EventBus.kill_confirmed.emit(shooter_id, z_id, arch.entity_type, rec.position)
	return true


func on_aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, _reticle_type: int) -> void:
	record_shooter_weapon(entity_id, weapon_id)
	if is_aiming:
		_aiming_shooters[entity_id] = true
	else:
		_aiming_shooters.erase(entity_id)
		_svc.sim.clear_aim_focus(entity_id)


func on_character_effective_stats_updated(char_id: StringName, stats_snapshot: Dictionary) -> void:
	ballistics.update_shooter_stats(char_id, stats_snapshot)


func on_character_weapons_sync(char_id: StringName, ranged_id: StringName, _melee_id: StringName, _slot_idx: int) -> void:
	record_shooter_weapon(char_id, ranged_id)


func on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	if loadout.has("equipped_ranged_id"):
		record_shooter_weapon(char_id, StringName(str(loadout["equipped_ranged_id"])))


func record_shooter_weapon(char_id: StringName, weapon_id: StringName) -> void:
	ballistics.record_shooter_weapon(char_id, weapon_id, ranged_catalog)


func get_shooter_headshot_mult(shooter_id: StringName, weapon_id: StringName = &"") -> float:
	return ballistics.get_headshot_mult(shooter_id, weapon_id, ranged_catalog)


func get_shooter_body_mult(shooter_id: StringName, weapon_id: StringName = &"") -> float:
	return ballistics.get_body_mult(shooter_id, weapon_id, ranged_catalog)


func clear_shooter_aim(entity_id: StringName) -> void:
	if entity_id == &"":
		return
	_aiming_shooters.erase(entity_id)
	if _svc != null and _svc.sim != null:
		_svc.sim.clear_aim_focus(entity_id)


func refresh_aim_focuses(tree: SceneTree) -> void:
	if _aiming_shooters.is_empty():
		return
	for group_name: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(group_name):
			var n3 := node as Node3D
			if n3 == null or not n3.has_meta(EntityTags.META_ENTITY_ID):
				continue
			var sid: StringName = n3.get_meta(EntityTags.META_ENTITY_ID) as StringName
			if not _aiming_shooters.has(sid):
				continue
			if EntityTags.is_actor_dead(n3):
				clear_shooter_aim(sid)
				continue
			_svc.sim.set_aim_focus(sid, n3.global_position, EntityTags.get_actor_aim_forward(n3))
