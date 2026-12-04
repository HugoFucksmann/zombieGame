class_name CombatStatsSnapshot
extends RefCounted

## Snapshot unificado de multiplicadores y bonos de combate/movilidad derivados de
## `EventBus.character_effective_stats_updated`. Fuente única para jugador y acompañantes.

var mobility_mult: float = 1.0
var dodge_cooldown: float = 2.4
var damage_reduction: float = 0.0
var melee_damage_mult: float = 1.0
var melee_speed_mult: float = 1.0
var melee_arc_mult: float = 1.0
var melee_stamina_cost_mult: float = 1.0
var ranged_damage_mult: float = 1.0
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


func apply(stats: Dictionary) -> void:
	mobility_mult = float(stats.get("mobility_mult", 1.0))
	dodge_cooldown = float(stats.get("dodge_cooldown", 2.4))
	damage_reduction = float(stats.get("damage_reduction", 0.0))
	melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	melee_arc_mult = float(stats.get("melee_arc_mult", 1.0))
	melee_stamina_cost_mult = float(stats.get("melee_stamina_cost_mult", 1.0))
	ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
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


func get_ranged_damage_mult(category: int) -> float:
	if ranged_category_damage_mult.has(category):
		return float(ranged_category_damage_mult[category])
	return ranged_damage_mult


func get_reload_speed_mult(category: int) -> float:
	if ranged_category_reload_mult.has(category):
		return float(ranged_category_reload_mult[category])
	return reload_speed_mult


func get_effective_noise_mult() -> float:
	return maxf(0.05, noise_mult)


static func apply_max_hp_delta(next_max_hp: float, current_hp: float, prev_max_hp: float) -> Dictionary:
	var clamped_max: float = maxf(1.0, next_max_hp)
	var next_hp: float = current_hp
	if clamped_max > prev_max_hp:
		next_hp = minf(clamped_max, current_hp + (clamped_max - prev_max_hp))
	else:
		next_hp = minf(clamped_max, current_hp)
	return {"current_hp": next_hp, "max_hp": clamped_max}
