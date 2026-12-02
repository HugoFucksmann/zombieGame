class_name WeaponModData
extends Resource

## Modificador acoplable libremente desde el inventario a armas a distancia compatibles.
## Las armas cuerpo a cuerpo no aceptan modificadores.

enum ModSlotType {
	MUZZLE = 0,
	OPTIC = 1,
	MAGAZINE = 2,
	UNDERBARREL = 3,
}

const SLOT_LABELS: Dictionary = {
	ModSlotType.MUZZLE: "Boca de cañón",
	ModSlotType.OPTIC: "Mira / Óptica",
	ModSlotType.MAGAZINE: "Cargador / Tensión",
	ModSlotType.UNDERBARREL: "Bajo cañón",
}

@export var item_id: StringName = &"mod_suppressor"
@export var display_name: String = "Silenciador"
@export_multiline var description: String = "Reduce el ruido de disparo."
@export var slot_type: ModSlotType = ModSlotType.MUZZLE
@export var grid_size: Vector2i = Vector2i(1, 1)
@export var compatible_categories: Array[int] = [
	RangedWeaponData.WeaponCategory.PISTOL,
	RangedWeaponData.WeaponCategory.SMG,
	RangedWeaponData.WeaponCategory.ASSAULT_RIFLE,
	RangedWeaponData.WeaponCategory.SNIPER,
]

@export_group("Modificadores balísticos")
@export var damage_mult_bonus: float = 0.0
@export var fire_rate_mult_bonus: float = 0.0
@export var spread_mult_bonus: float = 0.0
@export var recoil_mult_bonus: float = 0.0
@export var noise_mult_bonus: float = 0.0
@export var magazine_size_bonus: int = 0
@export var reload_time_mult_bonus: float = 0.0
@export var max_range_bonus: float = 0.0
@export var aim_fov_delta: float = 0.0

@export_group("Especiales (Bípode / Táctico)")
@export var stationary_spread_mult_bonus: float = 0.0
@export var stationary_recoil_mult_bonus: float = 0.0
@export var enables_flashlight: bool = false


static func get_slot_label(p_slot: ModSlotType) -> String:
	return str(SLOT_LABELS.get(p_slot, "Modificador"))


func is_compatible_with(weapon_data: RangedWeaponData) -> bool:
	if weapon_data == null:
		return false
	if not weapon_data.supported_mod_slots.has(int(slot_type)):
		return false
	return compatible_categories.has(int(weapon_data.category))
