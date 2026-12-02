class_name RangedWeaponData
extends Resource

## Definición de arma a distancia editable en el Inspector.
## Cubre las 6 familias del juego: escopeta, sniper, pistola, arco/ballesta, rifle de asalto y subfusil.

enum WeaponCategory {
	SHOTGUN = 0,
	SNIPER = 1,
	PISTOL = 2,
	BOW_CROSSBOW = 3,
	ASSAULT_RIFLE = 4,
	SMG = 5,
}

enum ReticleType {
	CARBINE_CROSS = 0,
	SHOTGUN_CIRCLE = 1,
	PISTOL_COMPACT = 2,
	SNIPER_SCOPE = 3,
	BOW_CROSSHAIR = 4,
	SMG_COMPACT_CROSS = 5,
}

static func get_category_label(cat: WeaponCategory) -> String:
	match cat:
		WeaponCategory.SHOTGUN: return "Escopeta"
		WeaponCategory.SNIPER: return "Sniper"
		WeaponCategory.PISTOL: return "Pistola"
		WeaponCategory.BOW_CROSSBOW: return "Arco/Ballesta"
		WeaponCategory.ASSAULT_RIFLE: return "Rifle de asalto"
		WeaponCategory.SMG: return "Subfusil"
	return "Desconocida"

@export var weapon_id: StringName = &"assault_rifle"
@export var display_name: String = "Rifle de Asalto"
@export var category: WeaponCategory = WeaponCategory.ASSAULT_RIFLE
@export var reticle_type: ReticleType = ReticleType.CARBINE_CROSS
@export var is_silent: bool = false
@export var noise_radius: float = 45.0

@export_group("Balística")
@export var damage: float = 34.0
@export var fire_rate: float = 8.0
@export var is_automatic: bool = true
@export var pellets: int = 1
@export var max_range: float = 120.0
@export var spread_deg: float = 0.6
@export var magazine_size: int = 30
@export var reload_time: float = 1.5
@export var recoil_kick: float = 0.65

@export_group("Inventario y Modificadores")
@export var grid_size: Vector2i = Vector2i(4, 2)
@export var ammo_item_id: StringName = &"ammo_rifle"
@export var supported_mod_slots: Array[int] = [0, 1, 2, 3]

@export_group("Cámara al apuntar")
@export var aim_fov: float = 44.0
@export var aim_distance: float = 2.05
@export var aim_lateral_offset: float = 0.85
@export var aim_height_offset: float = 1.55
