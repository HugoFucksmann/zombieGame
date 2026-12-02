class_name PlayerCombatStatsLogic
extends RefCounted

## Multiplicadores y bonos de combate del personaje activo, derivados del snapshot de stats efectivos
## (`EventBus.character_effective_stats_updated`). Lógica pura, sin dependencias de escena.

var walk_speed_mult: float = 1.0
var sprint_speed_mult: float = 1.0
var dodge_cooldown: float = 2.4
var melee_damage_mult: float = 1.0
var melee_speed_mult: float = 1.0
var melee_stamina_cost_mult: float = 1.0
var ranged_damage_mult: float = 1.0
var pistol_damage_mult: float = 1.0
var reload_speed_mult: float = 1.0
var spread_mult: float = 1.0
var recoil_mult: float = 1.0
var noise_mult: float = 1.0
var dismember_bonus: float = 0.0
var knockdown_bonus: float = 0.0
var instant_kill_bonus: float = 0.0
var field_medic_aura_radius: float = 0.0


func apply(stats: Dictionary) -> void:
	walk_speed_mult = float(stats.get("walk_speed_mult", stats.get("move_speed_mult", 1.0)))
	sprint_speed_mult = float(stats.get("sprint_speed_mult", walk_speed_mult))
	dodge_cooldown = float(stats.get("dodge_cooldown", 2.4))
	melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	melee_stamina_cost_mult = float(stats.get("melee_stamina_cost_mult", 1.0))
	ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	pistol_damage_mult = float(stats.get("pistol_damage_mult", 1.0))
	reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	spread_mult = float(stats.get("spread_mult", 1.0))
	recoil_mult = float(stats.get("recoil_mult", 1.0))
	noise_mult = float(stats.get("noise_mult", 1.0))
	dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))
	field_medic_aura_radius = float(stats.get("field_medic_aura_radius", 0.0))
