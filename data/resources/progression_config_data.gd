class_name ProgressionConfigData
extends Resource

## Configuración centralizada de progresión, curva de XP, límites de atributos y filas de carga.
## Fuente única compartida de reglas y topes en `data/`.

@export_group("Niveles y Puntos")
@export var default_class_id: StringName = &"soldier"
@export var max_level: int = 25
@export var skill_points_per_level: int = 1
@export var stat_points_per_level: int = 2

@export_group("Curva de XP")
@export var xp_base: int = 100
@export var xp_step_per_level: int = 40
@export var xp_by_entity_type: Dictionary = {
	&"zombie_common": 30,
	&"zombie_tank": 130,
}

@export_group("Atributos y Fórmulas")
@export var stat_roll_min: int = 3
@export var stat_roll_max: int = 18
@export var stat_roll_neutral: int = 10
@export var base_max_hp: float = 110.0
@export var hp_per_roll_point: float = 2.5
@export var base_max_stamina: float = 105.0
@export var stamina_per_roll_point: float = 2.5
@export var base_stamina_regen: float = 24.0
@export var stamina_regen_per_roll_point: float = 0.6
@export var mobility_per_roll_point: float = 0.02
@export var min_mobility_mult: float = 0.55
@export var max_mobility_mult: float = 1.95
@export var min_equipment_mobility_factor: float = 0.55
@export var dodge_per_roll_point: float = 0.025
@export var min_dodge_roll_factor: float = 0.5
@export var min_equipment_dodge_factor: float = 0.55
@export var min_dodge_stat_skill_factor: float = 0.25
@export var min_dodge_cooldown: float = 0.65
@export var max_dodge_cooldown: float = 4.0
@export var default_stat_max_points: int = 10
@export var stat_max_points_overrides: Dictionary = {
	&"carry_capacity": 9,
}
@export var stat_point_bonuses: Dictionary = {
	&"max_hp": 0.05,
	&"max_stamina": 0.05,
	&"stamina_regen": 0.05,
	&"mobility": 0.02,
	&"dodge_cooldown": 0.03,
	&"damage_reduction": 0.04,
}
@export var max_damage_reduction: float = 0.70
@export var base_dodge_cooldown: float = 2.40

@export_group("Límites de Combate y Modificadores")
@export var min_melee_stamina_cost_mult: float = 0.35
@export var max_melee_stamina_cost_mult: float = 1.0
@export var min_spread_mult: float = 0.25
@export var max_spread_mult: float = 1.4
@export var min_recoil_mult: float = 0.25
@export var max_recoil_mult: float = 1.0
@export var min_noise_mult: float = 0.25
@export var max_noise_mult: float = 1.2
@export var min_equipment_noise_factor: float = 0.40

@export_group("Capacidad de Carga (Filas)")
@export var base_grid_rows: int = 4
@export var max_grid_rows: int = 13
@export var carry_roll_bonus_threshold: int = 14
@export var carry_points_per_row: int = 3
@export var max_carry_skill_rows: int = 2
@export var max_carry_equipment_rows: int = 3


func get_xp_for_level(p_level: int) -> int:
	return xp_base + xp_step_per_level * maxi(0, p_level - 1)


func get_stat_max_points(stat_id: StringName) -> int:
	return int(stat_max_points_overrides.get(stat_id, default_stat_max_points))


func get_stat_point_bonus(stat_id: StringName) -> float:
	return float(stat_point_bonuses.get(stat_id, 0.0))


func get_xp_reward(entity_type: StringName) -> int:
	return maxi(0, int(xp_by_entity_type.get(entity_type, 0)))
