class_name EquipmentData
extends Resource

## Definición de pieza de equipamiento por zona corporal (Cabeza, Cuerpo, Piernas, Pies).
## Aplica restricción estricta de qué stats puede modificar según el slot que ocupa.

enum EquipSlot {
	HEAD = 0,
	BODY = 1,
	LEGS = 2,
	FEET = 3,
}

const SLOT_LABELS: Dictionary = {
	EquipSlot.HEAD: "Cabeza",
	EquipSlot.BODY: "Cuerpo",
	EquipSlot.LEGS: "Piernas",
	EquipSlot.FEET: "Pies",
}

const ALLOWED_STATS_BY_SLOT: Dictionary = {
	EquipSlot.HEAD: [&"damage_reduction_pct", &"noise_mult_bonus"],
	EquipSlot.BODY: [&"damage_reduction_pct", &"max_hp_bonus", &"carry_grid_rows_bonus", &"sprint_speed_mult_bonus", &"dodge_cooldown_mult_bonus", &"noise_mult_bonus"],
	EquipSlot.LEGS: [&"damage_reduction_pct", &"max_stamina_bonus", &"stamina_regen_bonus", &"carry_grid_rows_bonus", &"dodge_cooldown_mult_bonus"],
	EquipSlot.FEET: [&"damage_reduction_pct", &"walk_speed_mult_bonus", &"sprint_speed_mult_bonus", &"dodge_cooldown_mult_bonus", &"noise_mult_bonus"],
}

@export var item_id: StringName = &"vest_tactical"
@export var display_name: String = "Chaleco Táctico"
@export_multiline var description: String = "Protección ligera para el torso."
@export var slot: EquipSlot = EquipSlot.BODY
@export var grid_size: Vector2i = Vector2i(2, 2)
@export var tier: int = 1

@export_group("Modificadores por zona")
@export_range(0.0, 0.45, 0.01) var damage_reduction_pct: float = 0.0
@export var max_hp_bonus: float = 0.0
@export var max_stamina_bonus: float = 0.0
@export var stamina_regen_bonus: float = 0.0
@export var walk_speed_mult_bonus: float = 0.0
@export var sprint_speed_mult_bonus: float = 0.0
@export var dodge_cooldown_mult_bonus: float = 0.0
@export var carry_grid_rows_bonus: int = 0
@export var noise_mult_bonus: float = 0.0


static func get_slot_label(p_slot: EquipSlot) -> String:
	return str(SLOT_LABELS.get(p_slot, "Equipo"))


static func is_stat_allowed_for_slot(p_slot: EquipSlot, stat_key: StringName) -> bool:
	var allowed: Array = ALLOWED_STATS_BY_SLOT.get(p_slot, [])
	return allowed.has(stat_key)


func get_sanitized_modifiers() -> Dictionary:
	var raw: Dictionary = {
		&"damage_reduction_pct": clampf(damage_reduction_pct, 0.0, 0.45),
		&"max_hp_bonus": max_hp_bonus,
		&"max_stamina_bonus": max_stamina_bonus,
		&"stamina_regen_bonus": stamina_regen_bonus,
		&"walk_speed_mult_bonus": walk_speed_mult_bonus,
		&"sprint_speed_mult_bonus": sprint_speed_mult_bonus,
		&"dodge_cooldown_mult_bonus": dodge_cooldown_mult_bonus,
		&"carry_grid_rows_bonus": float(carry_grid_rows_bonus),
		&"noise_mult_bonus": noise_mult_bonus,
	}
	var clean: Dictionary = {}
	for k: StringName in raw.keys():
		if is_stat_allowed_for_slot(slot, k):
			clean[k] = float(raw[k])
		else:
			clean[k] = 0.0
	return clean
