class_name CombatProjectileService
extends Node

## Servicio de combate responsable de instanciar proyectiles físicos (p. ej. virotes de ballesta)
## desacoplado de los efectos puramente visuales (`CombatVfxService`) y de `community/`.

var _shooter_stats: Dictionary = {} # char_id -> CombatStatsSnapshot
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData


func _ready() -> void:
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	EventBus.projectile_spawn_requested.connect(_on_projectile_spawn_requested)
	EventBus.character_effective_stats_updated.connect(_on_character_effective_stats_updated)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.projectile_spawn_requested.is_connected(_on_projectile_spawn_requested):
		EventBus.projectile_spawn_requested.disconnect(_on_projectile_spawn_requested)
	if EventBus.character_effective_stats_updated.is_connected(_on_character_effective_stats_updated):
		EventBus.character_effective_stats_updated.disconnect(_on_character_effective_stats_updated)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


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
	var scene_root: Node = get_tree().current_scene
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
	CrossbowBoltProjectile.spawn(
		scene_root,
		origin,
		direction,
		shooter_id,
		damage,
		max_range,
		resolved_excludes,
		pierce,
		weapon_id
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
