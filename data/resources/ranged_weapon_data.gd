class_name RangedWeaponData
extends Resource

## Definición de arma de fuego editable en el Inspector.
## Define tanto su comportamiento balístico como su mira y perfil de zoom al apuntar.

enum ReticleType {
	CARBINE_CROSS = 0,
	SHOTGUN_CIRCLE = 1,
	PISTOL_COMPACT = 2,
	SNIPER_SCOPE = 3,
}

@export var weapon_id: StringName = &"carbine"
@export var display_name: String = "Carabina"
@export var reticle_type: ReticleType = ReticleType.CARBINE_CROSS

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

@export_group("Cámara al apuntar")
@export var aim_fov: float = 44.0
@export var aim_distance: float = 2.05
@export var aim_lateral_offset: float = 0.85
@export var aim_height_offset: float = 1.55
