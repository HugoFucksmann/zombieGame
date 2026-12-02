class_name PlayerMeleeStrike
extends RefCounted

## Resolución física de un golpe melee del jugador: consulta de esfera, arco, línea de visión y
## emisión de eventos de daño/desenlace por EventBus. Sin estado propio.


static func resolve_hits(
	body: CharacterBody3D,
	melee: MeleeWeaponLogic,
	hit_shape: SphereShape3D,
	attacker_id: StringName,
	forward: Vector3,
	origin: Vector3,
	stats: PlayerCombatStatsLogic
) -> void:
	var space_state: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = hit_shape
	params.transform = Transform3D(Basis.IDENTITY, origin)
	params.exclude = [body.get_rid()]
	params.collision_mask = 4 | 8

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 12)
	for hit_entry: Dictionary in hits:
		var collider: Object = hit_entry["collider"]
		if collider == null or not collider.has_meta(EntityTags.META_ENTITY_ID):
			continue
		var target_node: Node3D = collider as Node3D
		if target_node == null:
			continue
		if not melee.is_target_in_arc(body.global_position, forward, target_node.global_position):
			continue

		var hit_pos: Vector3 = target_node.global_position + Vector3(0.0, 1.0, 0.0)
		var wall_q := PhysicsRayQueryParameters3D.create(origin, hit_pos)
		wall_q.exclude = [body.get_rid()]
		wall_q.collision_mask = 1
		if not space_state.intersect_ray(wall_q).is_empty():
			continue

		var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
		var outcomes: Dictionary = melee.roll_special_outcomes(stats.dismember_bonus, stats.knockdown_bonus, stats.instant_kill_bonus)
		var dmg: float = melee.data.damage * stats.melee_damage_mult

		EventBus.melee_outcome_triggered.emit(
			target_id,
			outcomes["dismembered"],
			outcomes["knocked_down"],
			outcomes["instant_kill"],
			hit_pos
		)
		EventBus.damage_requested.emit(target_id, dmg, attacker_id, hit_pos, true)
