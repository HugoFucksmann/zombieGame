class_name PlayerCombatStatsLogic
extends RefCounted

## Multiplicadores y bonos de combate del personaje activo, derivados del snapshot de stats efectivos
## (`EventBus.character_effective_stats_updated`). Lógica pura, sin dependencias de escena.

var mobility_mult: float = 1.0
var dodge_cooldown: float = 2.4
var melee_damage_mult: float = 1.0
var melee_speed_mult: float = 1.0
var melee_arc_mult: float = 1.0
var melee_stamina_cost_mult: float = 1.0
var ranged_damage_mult: float = 1.0
var pistol_damage_mult: float = 1.0
var ranged_category_damage_mult: Dictionary = {}
var reload_speed_mult: float = 1.0
var ranged_category_reload_mult: Dictionary = {}
var headshot_damage_mult: float = 1.0
var ranged_pierce_count: int = 0
var stamina_on_own_kill: float = 0.0
var spread_mult: float = 1.0
var recoil_mult: float = 1.0
var noise_mult: float = 1.0
var dismember_bonus: float = 0.0
var knockdown_bonus: float = 0.0
var instant_kill_bonus: float = 0.0
var field_medic_aura_radius: float = 0.0


func apply(stats: Dictionary) -> void:
	mobility_mult = float(stats.get("mobility_mult", 1.0))
	dodge_cooldown = float(stats.get("dodge_cooldown", 2.4))
	melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	melee_arc_mult = float(stats.get("melee_arc_mult", 1.0))
	melee_stamina_cost_mult = float(stats.get("melee_stamina_cost_mult", 1.0))
	ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	pistol_damage_mult = float(stats.get("pistol_damage_mult", 1.0))
	var raw_cat_dmg: Variant = stats.get("ranged_category_damage_mult", {})
	ranged_category_damage_mult = (raw_cat_dmg as Dictionary).duplicate() if raw_cat_dmg is Dictionary else {}
	reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	var raw_cat_rel: Variant = stats.get("ranged_category_reload_mult", {})
	ranged_category_reload_mult = (raw_cat_rel as Dictionary).duplicate() if raw_cat_rel is Dictionary else {}
	headshot_damage_mult = float(stats.get("headshot_damage_mult", 1.0))
	ranged_pierce_count = int(stats.get("ranged_pierce_count", 0))
	stamina_on_own_kill = float(stats.get("stamina_on_own_kill", 0.0))
	spread_mult = float(stats.get("spread_mult", 1.0))
	recoil_mult = float(stats.get("recoil_mult", 1.0))
	noise_mult = float(stats.get("noise_mult", 1.0))
	dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))
	field_medic_aura_radius = float(stats.get("field_medic_aura_radius", 0.0))


func get_ranged_damage_mult(category: int) -> float:
	if ranged_category_damage_mult.has(category):
		return float(ranged_category_damage_mult[category])
	if category == int(RangedWeaponData.WeaponCategory.PISTOL):
		return pistol_damage_mult
	return ranged_damage_mult


func get_reload_speed_mult(category: int) -> float:
	if ranged_category_reload_mult.has(category):
		return float(ranged_category_reload_mult[category])
	return reload_speed_mult
