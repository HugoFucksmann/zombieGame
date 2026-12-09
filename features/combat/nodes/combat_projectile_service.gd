class_name CombatProjectileService
extends Node

## Servicio de combate responsable de instanciar proyectiles físicos (p. ej. virotes de ballesta)
## desacoplado de los efectos puramente visuales (`CombatVfxService`) y de `community/`.

var _shooter_stats: Dictionary = {} # char_id -> CombatStatsSnapshot
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _bound_events: Array[Array] = []


func _ready() -> void:
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	_bound_events = CombatEventBinder.bind([
		[EventBus.projectile_spawn_requested, _on_projectile_spawn_requested],
		[EventBus.character_effective_stats_updated, _on_character_effective_stats_updated],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	CombatEventBinder.unbind(_bound_events)
	_bound_events.clear()


func _on_character_effective_stats_updated(char_id: StringName, stats_snapshot: Dictionary) -> void:
	var snap: CombatStatsSnapshot = _shooter_stats.get(char_id, null) as CombatStatsSnapshot
	if snap == null:
		snap = CombatStatsSnapshot.new()
		_shooter_stats[char_id] = snap
	snap.apply(stats_snapshot)


func _on_world_state_reset() -> void:
	_shooter_stats.clear()


func _on_projectile_spawn_requested(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	damage: float,
	max_range: float,
	exclude_rids: Array[RID]
) -> void:
	var tree: SceneTree = get_tree()
	var scene_root: Node = tree.current_scene if tree != null and tree.current_scene != null else get_parent()
	if scene_root == null:
		return
	var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
	var is_projectile: bool = (rw != null and rw.uses_projectile) or weapon_id == &""
	if not is_projectile:
		return
	var resolved_excludes: Array[RID] = exclude_rids.duplicate()
	if resolved_excludes.is_empty() and shooter_id != &"":
		resolved_excludes = _find_shooter_exclude_rids(shooter_id)
	var snap: CombatStatsSnapshot = _shooter_stats.get(shooter_id, null) as CombatStatsSnapshot
	var cat: int = int(rw.category) if rw != null else int(RangedWeaponData.WeaponCategory.BOW_CROSSBOW)
	var pierce: int = snap.get_pierce_count(cat) if snap != null else 0
	var close_mult: float = snap.close_range_damage_mult if snap != null else 0.0
	var pb_mult: float = snap.point_blank_damage_mult if snap != null else 0.0
	CrossbowBoltProjectile.spawn(
		scene_root,
		origin,
		direction,
		shooter_id,
		damage,
		max_range,
		resolved_excludes,
		pierce,
		weapon_id,
		close_mult,
		pb_mult
	)


func _find_shooter_exclude_rids(shooter_id: StringName) -> Array[RID]:
	var rids: Array[RID] = []
	var co := CombatSceneUtils.find_actor_by_id(
		get_tree(), shooter_id, [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]
	) as CollisionObject3D
	if co != null:
		rids.append(co.get_rid())
	return rids
