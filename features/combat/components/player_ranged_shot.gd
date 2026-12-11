class_name PlayerRangedShot
extends RefCounted

## Resolución de un disparo a distancia del jugador: hitscan compartido vía `CombatBallisticsUtils`
## (con tracer y detección de mutados MID) o proyectil físico para ballesta.


static func fire(
	body: CharacterBody3D,
	camera_rig: CombatCameraRig,
	muzzle_marker: Marker3D,
	facing_forward: Vector3,
	weapon: RangedWeaponLogic,
	shooter_id: StringName,
	stats: CombatStatsSnapshot,
	is_stationary: bool = false,
	extra_damage_bonus: float = 0.0
) -> void:
	var space_state: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var scene_root: Node = body.get_tree().current_scene
	var muzzle_pos: Vector3 = muzzle_marker.global_position
	var chest_pos: Vector3 = body.global_position + Vector3(0.0, 1.35, 0.0)
	var shot_params: Dictionary = CombatBallisticsUtils.prepare_ranged_shot_params(
		weapon.runtime,
		stats,
		int(weapon.data.category),
		weapon.data.pellets,
		is_stationary,
		1.0,
		extra_damage_bonus,
		0.02
	)
	shot_params["falloff"] = weapon.data.get_falloff()
	var spread_rad: float = float(shot_params["spread_rad"])
	var shot_damage: float = float(shot_params["damage"])
	var max_range: float = float(shot_params["max_range"])
	var pellet_count: int = int(shot_params["pellet_count"])
	var pierce_count: int = int(shot_params["pierce_count"])
	var exclude_rids: Array[RID] = [body.get_rid()]

	if weapon.data.uses_projectile:
		var seg: Dictionary = _resolve_aim_segment(
			space_state, camera_rig, spread_rad, chest_pos, muzzle_pos, max_range, exclude_rids
		)
		CombatBallisticsUtils.dispatch_projectile_shot(
			shooter_id,
			seg["origin"] as Vector3,
			seg["direction"] as Vector3,
			weapon.data.weapon_id,
			shot_damage,
			max_range,
			pierce_count,
			exclude_rids
		)
		return

	CombatImpactVfx.spawn_muzzle_flash(scene_root, muzzle_pos, facing_forward)

	for p_idx: int in pellet_count:
		var seg: Dictionary = _resolve_aim_segment(
			space_state, camera_rig, spread_rad, chest_pos, muzzle_pos, max_range, exclude_rids
		)
		var ray_res: Dictionary = CombatBallisticsUtils.fire_hitscan_pellet(
			space_state,
			seg["origin"] as Vector3,
			seg["direction"] as Vector3,
			shot_params,
			exclude_rids,
			shooter_id,
			weapon.data.weapon_id,
			stats,
			p_idx == 0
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
