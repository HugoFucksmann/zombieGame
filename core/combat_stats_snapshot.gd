class_name CombatStatsSnapshot
extends RefCounted

## Snapshot unificado de multiplicadores y bonos de combate/movilidad derivados de
## `EventBus.character_effective_stats_updated`. Fuente única para jugador y acompañantes.

const MAX_EFFECTIVE_DR: float = 0.70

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
var fire_rate_mult: float = 1.0
var ranged_category_fire_rate_mult: Dictionary = {}
var magazine_size_mult: float = 1.0
var ranged_category_magazine_mult: Dictionary = {}
var max_range_mult: float = 1.0
var ranged_category_range_mult: Dictionary = {}
var ranged_category_pellets_bonus: Dictionary = {}
var headshot_damage_mult: float = 1.0
var ranged_category_headshot_mult: Dictionary = {}
var body_damage_mult: float = 1.0
var ranged_category_body_mult: Dictionary = {}
var ranged_pierce_count: int = 0
var ranged_category_pierce_count: Dictionary = {}

var stamina_on_own_kill: float = 0.0
var stationary_damage_mult: float = 0.0
var close_range_damage_mult: float = 0.0
var point_blank_damage_mult: float = 0.0
var on_kill_mobility_boost: float = 0.0
var not_sprinting_dr_pct: float = 0.0
var sprint_dodge_dr_pct: float = 0.0
var melee_incoming_dr_pct: float = 0.0
var interruption_resistance: float = 0.0
var spread_mult: float = 1.0
var ranged_category_spread_mult: Dictionary = {}
var recoil_mult: float = 1.0
var noise_mult: float = 1.0
var dismember_bonus: float = 0.0
var knockdown_bonus: float = 0.0
var instant_kill_bonus: float = 0.0
var heal_speed_mult: float = 1.0
var post_reload_damage_mult: float = 0.0
var post_reload_empower_shots: int = 0
var post_dodge_damage_mult: float = 0.0
var post_dodge_empower_shots: int = 0
var low_mag_damage_mult: float = 0.0
var unalerted_damage_mult: float = 0.0
var full_hp_target_headshot_mult: float = 0.0


func apply(stats: Dictionary) -> void:
	mobility_mult = float(stats.get("mobility_mult", 1.0))
	dodge_cooldown = float(stats.get("dodge_cooldown", 2.4))
	damage_reduction = float(stats.get("damage_reduction", 0.0))
	melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	melee_arc_mult = float(stats.get("melee_arc_mult", 1.0))
	melee_stamina_cost_mult = float(stats.get("melee_stamina_cost_mult", 1.0))

	ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	ranged_category_damage_mult = _dup_dict(stats.get("ranged_category_damage_mult", {}))
	reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	ranged_category_reload_mult = _dup_dict(stats.get("ranged_category_reload_mult", {}))
	fire_rate_mult = float(stats.get("fire_rate_mult", 1.0))
	ranged_category_fire_rate_mult = _dup_dict(stats.get("ranged_category_fire_rate_mult", {}))
	magazine_size_mult = float(stats.get("magazine_size_mult", 1.0))
	ranged_category_magazine_mult = _dup_dict(stats.get("ranged_category_magazine_mult", {}))
	max_range_mult = float(stats.get("max_range_mult", 1.0))
	ranged_category_range_mult = _dup_dict(stats.get("ranged_category_range_mult", {}))
	ranged_category_pellets_bonus = _dup_dict(stats.get("ranged_category_pellets_bonus", {}))
	headshot_damage_mult = float(stats.get("headshot_damage_mult", 1.0))
	ranged_category_headshot_mult = _dup_dict(stats.get("ranged_category_headshot_mult", {}))
	body_damage_mult = float(stats.get("body_damage_mult", 1.0))
	ranged_category_body_mult = _dup_dict(stats.get("ranged_category_body_mult", {}))
	ranged_pierce_count = int(stats.get("ranged_pierce_count", 0))
	ranged_category_pierce_count = _dup_dict(stats.get("ranged_category_pierce_count", {}))

	stamina_on_own_kill = maxf(0.0, float(stats.get("stamina_on_own_kill", 0.0)))
	stationary_damage_mult = maxf(0.0, float(stats.get("stationary_damage_mult", 0.0)))
	close_range_damage_mult = maxf(0.0, float(stats.get("close_range_damage_mult", 0.0)))
	point_blank_damage_mult = maxf(0.0, float(stats.get("point_blank_damage_mult", 0.0)))
	on_kill_mobility_boost = maxf(0.0, float(stats.get("on_kill_mobility_boost", 0.0)))
	not_sprinting_dr_pct = clampf(float(stats.get("not_sprinting_dr_pct", 0.0)), 0.0, 0.70)
	sprint_dodge_dr_pct = clampf(float(stats.get("sprint_dodge_dr_pct", 0.0)), 0.0, 0.70)
	melee_incoming_dr_pct = clampf(float(stats.get("melee_incoming_dr_pct", 0.0)), 0.0, 0.70)
	interruption_resistance = clampf(float(stats.get("interruption_resistance", 0.0)), 0.0, 1.0)
	spread_mult = float(stats.get("spread_mult", 1.0))
	ranged_category_spread_mult = _dup_dict(stats.get("ranged_category_spread_mult", {}))
	recoil_mult = float(stats.get("recoil_mult", 1.0))
	noise_mult = float(stats.get("noise_mult", 1.0))
	dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))
	heal_speed_mult = maxf(0.25, float(stats.get("heal_speed_mult", 1.0)))
	post_reload_damage_mult = maxf(0.0, float(stats.get("post_reload_damage_mult", 0.0)))
	post_reload_empower_shots = maxi(0, int(stats.get("post_reload_empower_shots", 0)))
	post_dodge_damage_mult = maxf(0.0, float(stats.get("post_dodge_damage_mult", 0.0)))
	post_dodge_empower_shots = maxi(0, int(stats.get("post_dodge_empower_shots", 0)))
	low_mag_damage_mult = maxf(0.0, float(stats.get("low_mag_damage_mult", 0.0)))
	unalerted_damage_mult = maxf(0.0, float(stats.get("unalerted_damage_mult", 0.0)))
	full_hp_target_headshot_mult = maxf(0.0, float(stats.get("full_hp_target_headshot_mult", 0.0)))


func _dup_dict(raw: Variant) -> Dictionary:
	return (raw as Dictionary).duplicate() if raw is Dictionary else {}


func get_ranged_damage_mult(category: int, is_stationary: bool = false) -> float:
	var base: float = float(ranged_category_damage_mult[category]) if ranged_category_damage_mult.has(category) else ranged_damage_mult
	if is_stationary and stationary_damage_mult > 0.0:
		return base * (1.0 + stationary_damage_mult)
	return base


func get_stagger_scale() -> float:
	return clampf(1.0 - interruption_resistance, 0.0, 1.0)


func compute_effective_damage_reduction(is_sprinting_or_dodging: bool, is_melee: bool) -> float:
	var base_dr: float = clampf(damage_reduction, 0.0, MAX_EFFECTIVE_DR)
	var situational_dr: float = sprint_dodge_dr_pct if is_sprinting_or_dodging else not_sprinting_dr_pct
	var melee_dr: float = melee_incoming_dr_pct if is_melee else 0.0
	var total_dr: float = 1.0 - (1.0 - base_dr) * (1.0 - situational_dr) * (1.0 - melee_dr)
	return clampf(total_dr, 0.0, MAX_EFFECTIVE_DR)


func compute_mitigated_damage(amount: float, is_sprinting_or_dodging: bool, is_melee: bool) -> float:
	if amount <= 0.0:
		return 0.0
	return amount * (1.0 - compute_effective_damage_reduction(is_sprinting_or_dodging, is_melee))


func get_reload_speed_mult(category: int) -> float:
	if ranged_category_reload_mult.has(category):
		return float(ranged_category_reload_mult[category])
	return reload_speed_mult


func get_fire_rate_mult(category: int) -> float:
	if ranged_category_fire_rate_mult.has(category):
		return float(ranged_category_fire_rate_mult[category])
	return fire_rate_mult


func get_magazine_size_mult(category: int) -> float:
	if ranged_category_magazine_mult.has(category):
		return float(ranged_category_magazine_mult[category])
	return magazine_size_mult


func get_max_range_mult(category: int) -> float:
	if ranged_category_range_mult.has(category):
		return float(ranged_category_range_mult[category])
	return max_range_mult


func get_pellets_bonus(category: int) -> int:
	return maxi(0, int(ranged_category_pellets_bonus.get(category, 0)))


func get_headshot_damage_mult(category: int) -> float:
	if ranged_category_headshot_mult.has(category):
		return float(ranged_category_headshot_mult[category])
	return headshot_damage_mult


func get_body_damage_mult(category: int) -> float:
	if ranged_category_body_mult.has(category):
		return float(ranged_category_body_mult[category])
	return body_damage_mult


func get_spread_mult(category: int) -> float:
	if ranged_category_spread_mult.has(category):
		return float(ranged_category_spread_mult[category])
	return spread_mult


func get_pierce_count(category: int) -> int:
	if ranged_category_pierce_count.has(category):
		return maxi(0, int(ranged_category_pierce_count[category]))
	return maxi(0, ranged_pierce_count)


func get_effective_noise_mult() -> float:
	return maxf(0.05, noise_mult)


func get_scaled_heal_interval(base_interval: float) -> float:
	return maxf(0.25, base_interval / maxf(0.25, heal_speed_mult))


func get_resolved_post_reload_shots() -> int:
	if post_reload_damage_mult <= 0.0:
		return 0
	return post_reload_empower_shots if post_reload_empower_shots > 0 else 1


func get_resolved_post_dodge_shots() -> int:
	if post_dodge_damage_mult <= 0.0:
		return 0
	return post_dodge_empower_shots if post_dodge_empower_shots > 0 else 1


static func apply_max_hp_delta(next_max_hp: float, current_hp: float, prev_max_hp: float) -> Dictionary:
	var clamped_max: float = maxf(1.0, next_max_hp)
	var next_hp: float = current_hp
	if clamped_max > prev_max_hp:
		next_hp = minf(clamped_max, current_hp + (clamped_max - prev_max_hp))
	else:
		next_hp = minf(clamped_max, current_hp)
	return {"current_hp": next_hp, "max_hp": clamped_max}
