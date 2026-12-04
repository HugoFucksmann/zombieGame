class_name CombatProjectileService
extends Node

## Servicio de combate responsable de instanciar proyectiles físicos (p. ej. virotes de ballesta)
## desacoplado de los efectos puramente visuales (`CombatVfxService`) y de `community/`.


func _ready() -> void:
	EventBus.projectile_spawn_requested.connect(_on_projectile_spawn_requested)


func _on_projectile_spawn_requested(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	damage: float,
	max_range: float,
	exclude_rids: Array[RID]
) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var resolved_excludes: Array[RID] = exclude_rids.duplicate()
	if resolved_excludes.is_empty() and shooter_id != &"":
		resolved_excludes = _find_shooter_exclude_rids(shooter_id)
	if weapon_id == &"crossbow" or weapon_id == &"":
		CrossbowBoltProjectile.spawn(
			scene_root,
			origin,
			direction,
			shooter_id,
			damage,
			max_range,
			resolved_excludes
		)


func _find_shooter_exclude_rids(shooter_id: StringName) -> Array[RID]:
	var rids: Array[RID] = []
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for n: Node in get_tree().get_nodes_in_group(grp):
			var co := n as CollisionObject3D
			if co != null and co.has_meta(EntityTags.META_ENTITY_ID) and co.get_meta(EntityTags.META_ENTITY_ID) == shooter_id:
				rids.append(co.get_rid())
				return rids
	return rids
