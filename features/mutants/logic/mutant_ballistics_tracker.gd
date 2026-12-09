class_name MutantBallisticsTracker
extends RefCounted

## Estado puro de tiradores y proyectiles perforantes en nivel MID para MutantService:
## - Cachea `CombatStatsSnapshot` y última categoría de arma equipada por tirador.
## - Resuelve multiplicadores de headshot por `weapon_id` (evitando carreras al cambiar de arma).
## - Lleva registro acotado de mutados MID ya perforados por cada `projectile_id`.

const MAX_TRACKED_PIERCING_PROJECTILES: int = 64

var shooter_stats: Dictionary = {} # char_id -> CombatStatsSnapshot
var shooter_weapon_category: Dictionary = {} # char_id -> int (RangedWeaponData.WeaponCategory)
var pierced_mid_by_projectile: Dictionary = {} # projectile_id: int -> Array[StringName]
var pierced_mid_order: Array[int] = []


func update_shooter_stats(char_id: StringName, stats_snapshot: Dictionary) -> void:
	var snap: CombatStatsSnapshot = shooter_stats.get(char_id, null) as CombatStatsSnapshot
	if snap == null:
		snap = CombatStatsSnapshot.new()
		shooter_stats[char_id] = snap
	snap.apply(stats_snapshot)


func record_shooter_weapon(char_id: StringName, weapon_id: StringName, ranged_catalog: Dictionary) -> void:
	if char_id == &"" or weapon_id == &"":
		return
	var rw: RangedWeaponData = ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if rw != null:
		shooter_weapon_category[char_id] = int(rw.category)


func get_headshot_mult(shooter_id: StringName, weapon_id: StringName, ranged_catalog: Dictionary) -> float:
	var snap: CombatStatsSnapshot = shooter_stats.get(shooter_id, null) as CombatStatsSnapshot
	if snap == null:
		return 1.0
	if weapon_id != &"":
		var rw: RangedWeaponData = ranged_catalog.get(weapon_id, null) as RangedWeaponData
		if rw != null:
			return snap.get_headshot_damage_mult(int(rw.category))
	var cat: int = int(shooter_weapon_category.get(shooter_id, -1))
	if cat >= 0:
		return snap.get_headshot_damage_mult(cat)
	return snap.headshot_damage_mult


func get_body_mult(shooter_id: StringName, weapon_id: StringName, ranged_catalog: Dictionary) -> float:
	var snap: CombatStatsSnapshot = shooter_stats.get(shooter_id, null) as CombatStatsSnapshot
	if snap == null:
		return 1.0
	if weapon_id != &"":
		var rw: RangedWeaponData = ranged_catalog.get(weapon_id, null) as RangedWeaponData
		if rw != null:
			return snap.get_body_damage_mult(int(rw.category))
	var cat: int = int(shooter_weapon_category.get(shooter_id, -1))
	if cat >= 0:
		return snap.get_body_damage_mult(cat)
	return snap.body_damage_mult


func get_unalerted_damage_mult(attacker_id: StringName) -> float:
	var snap: CombatStatsSnapshot = shooter_stats.get(attacker_id, null) as CombatStatsSnapshot
	if snap == null or snap.unalerted_damage_mult <= 0.0:
		return 1.0
	return 1.0 + snap.unalerted_damage_mult


func get_full_hp_headshot_mult(shooter_id: StringName) -> float:
	var snap: CombatStatsSnapshot = shooter_stats.get(shooter_id, null) as CombatStatsSnapshot
	if snap == null or snap.full_hp_target_headshot_mult <= 0.0:
		return 1.0
	return 1.0 + snap.full_hp_target_headshot_mult


func get_pierced_mid(projectile_id: int) -> Array[StringName]:
	if pierced_mid_by_projectile.has(projectile_id):
		return pierced_mid_by_projectile[projectile_id] as Array[StringName]
	var empty: Array[StringName] = []
	return empty


func record_pierced_mid(projectile_id: int, mutant_id: StringName) -> void:
	if not pierced_mid_by_projectile.has(projectile_id):
		if pierced_mid_order.size() >= MAX_TRACKED_PIERCING_PROJECTILES:
			var oldest_id: int = pierced_mid_order.pop_front()
			pierced_mid_by_projectile.erase(oldest_id)
		var arr: Array[StringName] = [mutant_id]
		pierced_mid_by_projectile[projectile_id] = arr
		pierced_mid_order.append(projectile_id)
		return
	var existing: Array[StringName] = pierced_mid_by_projectile[projectile_id] as Array[StringName]
	if not existing.has(mutant_id):
		existing.append(mutant_id)


func clear_projectiles() -> void:
	pierced_mid_by_projectile.clear()
	pierced_mid_order.clear()


func clear_all() -> void:
	shooter_stats.clear()
	shooter_weapon_category.clear()
	clear_projectiles()
