class_name MeleeWeaponData
extends Resource

## Definición de arma cuerpo a cuerpo editable en el Inspector.
## Incluye probabilidades reales de desmembrar, tirar/derribar y muerte instantánea.

@export var weapon_id: StringName = &"crowbar"
@export var display_name: String = "Palanca"
@export var model_spec: WeaponModelSpec  ## Modelo 3D; si es null se usa el arma procedural de cajas.
@export var grid_size: Vector2i = Vector2i(1, 2)

@export_group("Combate")
@export var damage: float = 42.0
@export var attack_range: float = 2.2
@export var arc_degrees: float = 95.0
@export var cooldown: float = 0.52
@export var stamina_cost: float = 16.0
@export var knockback: float = 4.5

@export_group("Efectos especiales (0.0 a 1.0)")
@export_range(0.0, 1.0, 0.01) var dismember_chance: float = 0.05
@export_range(0.0, 1.0, 0.01) var knockdown_chance: float = 0.35
@export_range(0.0, 1.0, 0.01) var instant_kill_chance: float = 0.06
