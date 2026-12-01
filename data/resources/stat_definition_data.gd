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

const STAT_ORDER: Array[StringName] = [
	STAT_MAX_HP,
	STAT_MAX_STAMINA,
	STAT_STAMINA_REGEN,
	STAT_MOVE_SPEED,
	STAT_MELEE_POWER,
	STAT_WEAPON_HANDLING,
]

const STAT_LABELS: Dictionary = {
	&"max_hp": "Vida",
	&"max_stamina": "Stamina",
	&"stamina_regen": "Recuperación",
	&"move_speed": "Velocidad",
	&"melee_power": "Fuerza (Melee)",
	&"weapon_handling": "Manejo de Armas",
}

@export var stat_id: StringName = STAT_MAX_HP
@export var display_name: String = "Vida"
@export var roll_min: int = 8
@export var roll_max: int = 18
@export var pct_bonus_per_stat_point: float = 0.05


static func get_stat_label(p_stat_id: StringName) -> String:
	return str(STAT_LABELS.get(p_stat_id, String(p_stat_id)))


static func roll_4d6_drop_lowest(rng: RandomNumberGenerator = null) -> int:
	var dice: Array[int] = []
	for _i: int in 4:
		dice.append(rng.randi_range(1, 6) if rng != null else randi_range(1, 6))
	dice.sort()
	return dice[1] + dice[2] + dice[3]


static func roll_all_4d6(rng: RandomNumberGenerator = null) -> Dictionary:
	var rolled: Dictionary = {}
	for sid: StringName in STAT_ORDER:
		rolled[sid] = roll_4d6_drop_lowest(rng)
	return rolled
