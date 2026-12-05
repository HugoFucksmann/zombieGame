class_name StatDefinitionData
extends Resource

## Definición de los 7 stats del personaje:
## - 6 stats base tirados con 3d6 + impulso raro (3..20).
## - Reducción de daño % arranca en 0 (no se tira; sube por equipo, puntos y habilidades).

const STAT_MAX_HP: StringName = &"max_hp"
const STAT_MAX_STAMINA: StringName = &"max_stamina"
const STAT_STAMINA_REGEN: StringName = &"stamina_regen"
const STAT_MOBILITY: StringName = &"mobility"
const STAT_CARRY_CAPACITY: StringName = &"carry_capacity"
const STAT_DODGE_COOLDOWN: StringName = &"dodge_cooldown"
const STAT_DAMAGE_REDUCTION: StringName = &"damage_reduction"

const ROLLED_STAT_ORDER: Array[StringName] = [
	STAT_MAX_HP,
	STAT_MAX_STAMINA,
	STAT_STAMINA_REGEN,
	STAT_MOBILITY,
	STAT_CARRY_CAPACITY,
	STAT_DODGE_COOLDOWN,
]

const STAT_ORDER: Array[StringName] = [
	STAT_MAX_HP,
	STAT_MAX_STAMINA,
	STAT_STAMINA_REGEN,
	STAT_MOBILITY,
	STAT_CARRY_CAPACITY,
	STAT_DODGE_COOLDOWN,
	STAT_DAMAGE_REDUCTION,
]

const STAT_LABELS: Dictionary = {
	&"max_hp": "Vida",
	&"max_stamina": "Stamina",
	&"stamina_regen": "Recuperación",
	&"mobility": "Movilidad",
	&"carry_capacity": "Capacidad de carga",
	&"dodge_cooldown": "Cooldown esquive",
	&"damage_reduction": "Reducción de daño %",
}

@export var stat_id: StringName = STAT_MAX_HP
@export var display_name: String = "Vida"


static func get_stat_label(p_stat_id: StringName) -> String:
	return str(STAT_LABELS.get(p_stat_id, String(p_stat_id)))


static func is_rolled_stat(p_stat_id: StringName) -> bool:
	return ROLLED_STAT_ORDER.has(p_stat_id)


static func roll_4d6_drop_lowest(rng: RandomNumberGenerator = null) -> int:
	var dice: Array[int] = []
	for _i: int in 4:
		dice.append(rng.randi_range(1, 6) if rng != null else randi_range(1, 6))
	dice.sort()
	return dice[1] + dice[2] + dice[3]


static func roll_3d6_rare_20(rng: RandomNumberGenerator = null) -> int:
	## 3d6 (3..18) con impulso raro en tiradas altas (>=15) para alcanzar 19..20.
	var s: int = 0
	for _i: int in 3:
		s += rng.randi_range(1, 6) if rng != null else randi_range(1, 6)
	var r1: float = rng.randf() if rng != null else randf()
	if s >= 15 and r1 < 0.30:
		s += 1
		var r2: float = rng.randf() if rng != null else randf()
		if s >= 17 and r2 < 0.25:
			s += 1
			var r3: float = rng.randf() if rng != null else randf()
			if s >= 19 and r3 < 0.20:
				s += 1
	return clampi(s, 3, 20)


static func roll_all_4d6(rng: RandomNumberGenerator = null) -> Dictionary:
	var rolled: Dictionary = {}
	for sid: StringName in ROLLED_STAT_ORDER:
		rolled[sid] = roll_4d6_drop_lowest(rng)
	return rolled


static func roll_all_3d6_rare_20(rng: RandomNumberGenerator = null) -> Dictionary:
	var rolled: Dictionary = {}
	for sid: StringName in ROLLED_STAT_ORDER:
		rolled[sid] = roll_3d6_rare_20(rng)
	return rolled
