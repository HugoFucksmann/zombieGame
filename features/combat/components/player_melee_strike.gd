class_name PlayerMeleeStrike
extends RefCounted

## Resolución física de un golpe melee del jugador: consulta de esfera, arco, línea de visión y
## emisión de eventos de daño/desenlace por EventBus. Sin estado propio.
## Un golpe atraviesa como mucho `MAX_CLEAVE_TARGETS` (el más cercano primero) y pierde fuerza con cada uno.

const MAX_CLEAVE_TARGETS: int = 3
const CLEAVE_DAMAGE_FALLOFF: Array[float] = [1.0, 0.7, 0.5]
## Empujón: radio de la consulta, arco y daño simbólico (el daño es lo que dispara el retroceso en los mutados).
const SHOVE_RANGE_M: float = 1.7
const SHOVE_ARC_DEG: float = 120.0
const SHOVE_DAMAGE: float = 4.0
const SHOVE_KNOCKDOWN_CHANCE: float = 0.3


## Devuelve cuántos blancos alcanzó el golpe.
static func resolve_hits(
	body: CharacterBody3D,
	melee: MeleeWeaponLogic,
	hit_shape: SphereShape3D,
	attacker_id: StringName,
	forward: Vector3,
	origin: Vector3,
	stats: CombatStatsSnapshot,
	extra_damage_mult: float = 1.0,
	extra_knockdown_bonus: float = 0.0
) -> int:
	var targets: Array[Dictionary] = _collect_targets(body, hit_shape, origin, func(target_pos: Vector3) -> bool:
		return melee.is_target_in_arc(body.global_position, forward, target_pos, stats.melee_arc_mult)
	)
	var hit_count: int = 0
	for entry: Dictionary in targets:
		if hit_count >= MAX_CLEAVE_TARGETS:
			break
		var target_id: StringName = entry["id"]
		var hit_pos: Vector3 = entry["hit_pos"]
		var outcomes: Dictionary = melee.roll_special_outcomes(
			stats.dismember_bonus, stats.knockdown_bonus + extra_knockdown_bonus, stats.instant_kill_bonus
		)
		var falloff: float = CLEAVE_DAMAGE_FALLOFF[mini(hit_count, CLEAVE_DAMAGE_FALLOFF.size() - 1)]
		var dmg: float = melee.data.damage * stats.melee_damage_mult * maxf(0.1, extra_damage_mult) * falloff
		EventBus.melee_outcome_triggered.emit(
			target_id,
			outcomes["dismembered"],
			outcomes["knocked_down"],
			outcomes["instant_kill"],
			hit_pos,
			attacker_id
		)
		EventBus.damage_requested.emit(target_id, dmg, attacker_id, hit_pos, true, melee.data.weapon_id)
		hit_count += 1
	return hit_count


## Empujón: aparta (retroceso fuerte) a los mutados de delante y puede derribarlos. Devuelve cuántos alcanzó.
static func resolve_shove(
	body: CharacterBody3D,
	attacker_id: StringName,
	forward: Vector3,
	rng: RandomNumberGenerator = null
) -> int:
	var shape := SphereShape3D.new()
	shape.radius = SHOVE_RANGE_M
	var origin: Vector3 = body.global_position + Vector3(0.0, 1.0, 0.0)
	var targets: Array[Dictionary] = _collect_targets(body, shape, origin, func(target_pos: Vector3) -> bool:
		return MeleeCombatUtils.is_target_in_arc(body.global_position, forward, target_pos, SHOVE_RANGE_M + 0.4, SHOVE_ARC_DEG)
	)
	EventBus.melee_attack_performed.emit(attacker_id, origin, forward, MeleeSwingClips.SHOVE_WEAPON_ID)
	var count: int = 0
	for entry: Dictionary in targets:
		var roll: float = rng.randf() if rng != null else randf()
		var knocked: bool = roll < SHOVE_KNOCKDOWN_CHANCE
		var target_id: StringName = entry["id"]
		if knocked:
			EventBus.melee_outcome_triggered.emit(target_id, false, true, false, entry["hit_pos"], attacker_id)
		EventBus.damage_requested.emit(target_id, SHOVE_DAMAGE, attacker_id, entry["hit_pos"], true, MeleeSwingClips.SHOVE_WEAPON_ID)
		count += 1
	return count


## Blancos con id dentro de la esfera que pasan `in_arc` y tienen línea de visión, del más cercano al más lejano.
static func _collect_targets(
	body: CharacterBody3D,
	hit_shape: SphereShape3D,
	origin: Vector3,
	in_arc: Callable
) -> Array[Dictionary]:
	var space_state: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = hit_shape
	params.transform = Transform3D(Basis.IDENTITY, origin)
	params.exclude = [body.get_rid()]
	params.collision_mask = EntityTags.LAYER_MUTANT | EntityTags.LAYER_TARGET_DUMMY

	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for hit_entry: Dictionary in space_state.intersect_shape(params, 16):
		var collider: Object = hit_entry["collider"]
		if collider == null or not collider.has_meta(EntityTags.META_ENTITY_ID):
			continue
		if collider is Node and (collider as Node).is_in_group(EntityTags.GROUP_BASE_STRUCTURE):
			continue
		var target_node: Node3D = collider as Node3D
		if target_node == null:
			continue
		var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
		if seen.has(target_id):
			continue
		if not bool(in_arc.call(target_node.global_position)):
			continue
		var hit_pos: Vector3 = target_node.global_position + Vector3(0.0, 1.0, 0.0)
		if not ObstacleProbeUtils.has_line_of_sight(space_state, origin, hit_pos, [body.get_rid()]):
			continue
		seen[target_id] = true
		out.append({
			"id": target_id,
			"hit_pos": hit_pos,
			"dist_sq": SimLod.flat_distance_sq(body.global_position, target_node.global_position),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist_sq"]) < float(b["dist_sq"]))
	return out
