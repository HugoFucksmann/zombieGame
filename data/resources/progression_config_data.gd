class_name ProgressionConfigData
extends Resource

## Configuración centralizada de progresión, curva de XP, límites de atributos y filas de carga.
## Fuente única compartida de reglas y topes en `data/`.

@export_group("Niveles y Puntos")
@export var max_level: int = 30
@export var skill_points_per_level: int = 1
@export var stat_points_per_level: int = 2

@export_group("Curva de XP")
@export var xp_base: int = 220
@export var xp_step_per_level: int = 130
@export var xp_quad_per_level: int = 30
@export var xp_by_entity_type: Dictionary = {
	&"mutant_common": 30,
	&"mutant_crawler": 35,
	&"mutant_long": 50,
	&"mutant_tank": 130,
}

@export_group("Atributos y Fórmulas")
@export var stat_roll_min: int = 7
@export var stat_roll_max: int = 15
@export var stat_roll_neutral: int = 10
@export var stat_roll_dice_count: int = 2
@export var stat_roll_dice_sides: int = 4
@export var stat_roll_dice_offset: int = 5
@export var stat_roll_overdrive_threshold: int = 12
@export var stat_roll_overdrive_chance: float = 0.25
@export var stat_roll_overdrive_max_steps: int = 2
@export var stat_roll_high_threshold: int = 12
@export var stat_roll_low_threshold: int = 8
@export var stat_roll_tier_veteran_total: int = 64
@export var stat_roll_tier_elite_total: int = 69
@export var base_max_hp: float = 110.0
@export var hp_per_roll_point: float = 2.0
@export var base_max_stamina: float = 105.0
@export var stamina_per_roll_point: float = 2.0
@export var base_stamina_regen: float = 24.0
@export var stamina_regen_per_roll_point: float = 0.5
@export var mobility_per_roll_point: float = 0.015
@export var min_mobility_mult: float = 0.55
@export var max_mobility_mult: float = 2.05
@export var min_equipment_mobility_factor: float = 0.55
@export var dodge_per_roll_point: float = 0.015
@export var min_dodge_roll_factor: float = 0.5
@export var min_equipment_dodge_factor: float = 0.55
@export var min_dodge_stat_skill_factor: float = 0.25
@export var min_dodge_cooldown: float = 0.60
@export var max_dodge_cooldown: float = 4.0
@export var default_stat_max_points: int = 10
@export var stat_max_points_overrides: Dictionary = {
	&"carry_capacity": 9,
}
@export var stat_point_bonuses: Dictionary = {
	&"max_hp": 0.055,
	&"max_stamina": 0.055,
	&"stamina_regen": 0.06,
	&"mobility": 0.025,
	&"dodge_cooldown": 0.035,
	&"damage_reduction": 0.045,
}
@export var max_damage_reduction: float = 0.70
@export var base_dodge_cooldown: float = 2.40

@export_group("Límites de Combate y Modificadores")
@export var min_melee_stamina_cost_mult: float = 0.35
@export var max_melee_stamina_cost_mult: float = 1.0
@export var min_reload_mult: float = 0.50
@export var max_reload_mult: float = 2.25
@export var min_spread_mult: float = 0.25
@export var max_spread_mult: float = 1.4
@export var min_recoil_mult: float = 0.25
@export var max_recoil_mult: float = 1.0
@export var min_noise_mult: float = 0.25
@export var max_noise_mult: float = 1.2
@export var min_equipment_noise_factor: float = 0.40
@export var min_fire_rate_mult: float = 0.50
@export var max_fire_rate_mult: float = 2.00
@export var min_magazine_mult: float = 0.50
@export var max_magazine_mult: float = 2.00
@export var min_range_mult: float = 0.50
@export var max_range_mult: float = 2.00
@export var max_pellets_bonus: int = 6
@export var max_pierce_count: int = 5

## Filas de mochila que aporta el personaje (tirada, puntos y árbol). La base, el máximo
## y el tope por equipo son de la mochila (`CharacterInventoryLogic` / `InventoryArmorLogic`).
@export_group("Capacidad de Carga (Filas)")
@export var carry_roll_bonus_threshold: int = 13
@export var carry_roll_bonus_threshold_2: int = 17
@export var carry_points_per_row: int = 3
@export var max_carry_skill_rows: int = 2


func get_xp_for_level(p_level: int) -> int:
	var d: int = maxi(0, p_level - 1)
	return maxi(1, xp_base + xp_step_per_level * d + xp_quad_per_level * d * d)


func get_roll_formula_label() -> String:
	if stat_roll_dice_offset > 0:
		return "%dd%d+%d" % [stat_roll_dice_count, stat_roll_dice_sides, stat_roll_dice_offset]
	if stat_roll_dice_offset < 0:
		return "%dd%d-%d" % [stat_roll_dice_count, stat_roll_dice_sides, absi(stat_roll_dice_offset)]
	return "%dd%d" % [stat_roll_dice_count, stat_roll_dice_sides]


func get_roll_tier_id(total: int) -> String:
	if total >= stat_roll_tier_elite_total:
		return "Élite"
	if total >= stat_roll_tier_veteran_total:
		return "Veterano"
	return "Superviviente"


func get_stat_max_points(stat_id: StringName) -> int:
	return int(stat_max_points_overrides.get(stat_id, default_stat_max_points))


func get_stat_point_bonus(stat_id: StringName) -> float:
	return float(stat_point_bonuses.get(stat_id, 0.0))


func get_xp_reward(entity_type: StringName) -> int:
	return maxi(0, int(xp_by_entity_type.get(entity_type, 0)))


func get_carry_roll_bonus_rows(effective_roll: int) -> int:
	return (1 if effective_roll >= carry_roll_bonus_threshold else 0) + (1 if effective_roll >= carry_roll_bonus_threshold_2 else 0)


func get_carry_points_bonus_rows(points_invested: int) -> int:
	return maxi(0, points_invested) / maxi(1, carry_points_per_row)
