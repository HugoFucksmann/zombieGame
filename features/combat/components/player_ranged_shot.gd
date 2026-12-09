class_name PlayerRangedShot
extends RefCounted

## Resolución de un disparo a distancia del jugador: hitscan compartido vía `CombatBallisticsUtils`
## (con tracer y detección de zombis MID) o proyectil físico para ballesta.


static func fire(
	body: CharacterBody3D,
	camera_rig: CombatCameraRig,
	muzzle_marker: Marker3D,
	facing_forward: Vector3,
	weapon: RangedWeaponLogic,
	shooter_id: StringName,
	stats: CombatStatsSnapshot,
	is_stationary: bool = false,
	extra_damage_mult: float = 1.0
) -> void:
	var space_state: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var scene_root: Node = body.get_tree().current_scene
	var muzzle_pos: Vector3 = muzzle_marker.global_position
	var chest_pos: Vector3 = body.global_position + Vector3(0.0, 1.35, 0.0)
	var cat: int = int(weapon.data.category)
	var spread_rad: float = weapon.get_spread_rad(stats.get_spread_mult(cat), is_stationary)
	var dmg_mult: float = stats.get_ranged_damage_mult(cat, is_stationary) * maxf(0.1, extra_damage_mult)
	var shot_damage: float = weapon.effective_damage * dmg_mult
	var max_range: float = weapon.effective_max_range
	var pellet_count: int = maxi(1, weapon.data.pellets + stats.get_pellets_bonus(cat))
	var pierce_count: int = stats.get_pierce_count(cat)
	var exclude_rids: Array[RID] = [body.get_rid()]

	if weapon.data.uses_projectile:
		var seg: Dictionary = _resolve_aim_segment(
			space_state, camera_rig, spread_rad, chest_pos, muzzle_pos, max_range, exclude_rids
		)
		var bolt_origin: Vector3 = seg["origin"] as Vector3
		var bolt_dir: Vector3 = seg["direction"] as Vector3
		EventBus.shot_fired.emit(
			shooter_id,
			bolt_origin,
			bolt_dir,
			weapon.data.weapon_id,
			max_range,
			shot_damage,
			1 + pierce_count
		)
		EventBus.projectile_spawn_requested.emit(
			shooter_id,
			bolt_origin,
			bolt_dir,
			weapon.data.weapon_id,
			shot_damage,
			max_range,
			exclude_rids
		)
		return

	CombatImpactVfx.spawn_muzzle_flash(scene_root, muzzle_pos, facing_forward)

	for p_idx: int in pellet_count:
		var seg: Dictionary = _resolve_aim_segment(
			space_state, camera_rig, spread_rad, chest_pos, muzzle_pos, max_range, exclude_rids
		)
		var seg_origin: Vector3 = seg["origin"] as Vector3
		var seg_dir: Vector3 = seg["direction"] as Vector3
		if p_idx == 0:
			EventBus.shot_fired.emit(
				shooter_id,
				seg_origin,
				seg_dir,
				weapon.data.weapon_id,
				max_range,
				shot_damage,
				1 + pierce_count
			)
		var ray_res: Dictionary = CombatBallisticsUtils.resolve_hitscan_ray(
			space_state,
			seg_origin,
			seg_dir,
			max_range,
			exclude_rids,
			shooter_id,
			weapon.data.weapon_id,
			shot_damage,
			true,
			pierce_count,
			stats.close_range_damage_mult,
			stats.point_blank_damage_mult
		)
		ShotTracer.spawn(
			scene_root,
			muzzle_pos,
			ray_res["impact_pos"] as Vector3,
			bool(ray_res["hit_any"])
		)


static func _resolve_aim_segment(
	space_state: PhysicsDirectSpaceState3D,
	camera_rig: CombatCameraRig,
	spread_rad: float,
	chest_pos: Vector3,
	muzzle_pos: Vector3,
	max_range: float,
	exclude_rids: Array[RID]
) -> Dictionary:
	var cam_ray: Dictionary = camera_rig.get_aim_ray(spread_rad, chest_pos)
	var cam_origin: Vector3 = cam_ray["origin"] as Vector3
	var cam_dir: Vector3 = cam_ray["direction"] as Vector3
	var cam_end: Vector3 = cam_origin + cam_dir * max_range
	var aim_target: Vector3 = _raycast_point(space_state, cam_origin, cam_end, exclude_rids)
	var fire_origin: Vector3 = muzzle_pos if (aim_target - muzzle_pos).dot(cam_dir) > 0.1 else chest_pos
	var fire_dir: Vector3 = (aim_target - fire_origin).normalized()
	return {"origin": fire_origin, "direction": fire_dir}


static func _raycast_point(
	space_state: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	exclude_rids: Array[RID]
) -> Vector3:
	var hit: Dictionary = ObstacleProbeUtils.cast_ray(
		space_state, from, to, exclude_rids, CombatBallisticsUtils.HITSCAN_COLLISION_MASK
	)
	return hit["position"] if not hit.is_empty() else to
