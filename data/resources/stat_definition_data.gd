class_name StatDefinitionData
extends Resource

## Definición de los 6 stats básicos compartidos entre todas las clases (sin sigilo).
## Incluye rangos para tirada aleatoria estilo Baldur's Gate y mejora porcentual por punto.

const STAT_MAX_HP: StringName = &"max_hp"
const STAT_MAX_STAMINA: StringName = &"max_stamina"
const STAT_STAMINA_REGEN: StringName = &"stamina_regen"
const STAT_MOVE_SPEED: StringName = &"move_speed"
const STAT_MELEE_POWER: StringName = &"melee_power"
const STAT_WEAPON_HANDLING: StringName = &"weapon_handling"

@export var stat_id: StringName = STAT_MAX_HP
@export var display_name: String = "Vida"
@export var roll_min: int = 8
@export var roll_max: int = 18
@export var pct_bonus_per_stat_point: float = 0.05
