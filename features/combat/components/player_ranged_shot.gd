class_name PlayerRangedShot
extends RefCounted

## Resolución de un disparo a distancia del jugador: hitscan por pellet (con tracer y ruido de impacto)
## o proyectil físico para ballesta. Sin estado propio; el retroceso, el ruido del disparo y la
## sincronización de munición los gestiona el controlador.


static func fire(
	body: CharacterBody3D,
	camera_rig: CombatCameraRig,
	muzzle_marker: Marker3D,
	facing_forward: Vector3,
	weapon: RangedWeaponLogic,
	shooter_id: StringName,
	stats: PlayerCombatStatsLogic
) -> void:
	var space_state: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var scene_root: Node = body.get_tree().current_scene
	var muzzle_pos: Vector3 = muzzle_marker.global_position
	var chest_pos: Vector3 = body.global_position + Vector3(0.0, 1.35, 0.0)
	var spread_rad: float = weapon.get_spread_rad(stats.spread_mult)
	var is_pistol: bool = (weapon.data.category == RangedWeaponData.WeaponCategory.PISTOL)
	var dmg_mult: float = stats.pistol_damage_mult if is_pistol else stats.ranged_damage_mult
	var shot_damage: float = weapon.effective_damage * dmg_mult
	var max_range: float = weapon.effective_max_range

	if weapon.data.category == RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
		var cam_ray: Dictionary = camera_rig.get_aim_ray(spread_rad, chest_pos)
		var cam_origin: Vector3 = cam_ray["origin"]
		var cam_dir: Vector3 = cam_ray["direction"]
		var cam_end: Vector3 = cam_origin + cam_dir * max_range
		var aim_target: Vector3 = _raycast_point(space_state, cam_origin, cam_end, body, 1 | 4 | 8)
		var spawn_pos: Vector3 = muzzle_pos if (aim_target - muzzle_pos).dot(cam_dir) > 0.1 else chest_pos
		var bolt_dir: Vector3 = (aim_target - spawn_pos).normalized()
		CrossbowBoltProjectile.spawn(scene_root, spawn_pos, bolt_dir, shooter_id, shot_damage, max_range, [body.get_rid()])
		return

	CombatImpactVfx.spawn_muzzle_flash(scene_root, muzzle_pos, facing_forward)

	for _p: int in weapon.data.pellets:
		var ray_info: Dictionary = camera_rig.get_aim_ray(spread_rad, chest_pos)
		var cam_origin: Vector3 = ray_info["origin"]
		var cam_dir: Vector3 = ray_info["direction"]
		var cam_end: Vector3 = cam_origin + cam_dir * max_range
		var aim_target: Vector3 = _raycast_point(space_state, cam_origin, cam_end, body, 1 | 4 | 8)

		var fire_origin: Vector3 = muzzle_pos if (aim_target - muzzle_pos).dot(cam_dir) > 0.1 else chest_pos
		var fire_dir: Vector3 = (aim_target - fire_origin).normalized()
		var fire_end: Vector3 = fire_origin + fire_dir * max_range

		var muzzle_query := PhysicsRayQueryParameters3D.create(fire_origin, fire_end)
		muzzle_query.exclude = [body.get_rid()]
		muzzle_query.collision_mask = 1 | 4 | 8
		var hit: Dictionary = space_state.intersect_ray(muzzle_query)

		var impact_pos: Vector3 = fire_end
		var hit_any: bool = false
		var hit_entity: bool = false
		var effective_mid_range: float = max_range
		if not hit.is_empty():
			impact_pos = hit["position"]
			hit_any = true
			effective_mid_range = fire_origin.distance_to(impact_pos)
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta(EntityTags.META_ENTITY_ID):
				hit_entity = true
				var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
				EventBus.damage_requested.emit(target_id, shot_damage, shooter_id, impact_pos, false)

		var tracer: ShotTracer = ShotTracer.spawn(scene_root, muzzle_pos, impact_pos, hit_any)
		if not hit_entity:
			var mid_cb := func(hit_shooter_id: StringName, mid_pos: Vector3) -> void:
				if hit_shooter_id == shooter_id and tracer != null and is_instance_valid(tracer):
					tracer.update_beam(muzzle_pos, mid_pos, true)
			EventBus.mid_shot_hit.connect(mid_cb)
			EventBus.shot_fired.emit(shooter_id, fire_origin, fire_dir, weapon.data.weapon_id, effective_mid_range, shot_damage)
			EventBus.mid_shot_hit.disconnect(mid_cb)


static func _raycast_point(space_state: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, body: CharacterBody3D, mask: int) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [body.get_rid()]
	query.collision_mask = mask
	var hit: Dictionary = space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else to
