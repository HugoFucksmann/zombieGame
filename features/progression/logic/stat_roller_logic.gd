class_name StatRollerLogic
extends RefCounted

## Generador de stats iniciales aleatorios estilo Baldur's Gate (4d6 descartando el dado menor).
## Cubre los 6 stats básicos del juego (sin sigilo).

const STAT_ORDER: Array[StringName] = [
	StatDefinitionData.STAT_MAX_HP,
	StatDefinitionData.STAT_MAX_STAMINA,
	StatDefinitionData.STAT_STAMINA_REGEN,
	StatDefinitionData.STAT_MOVE_SPEED,
	StatDefinitionData.STAT_MELEE_POWER,
	StatDefinitionData.STAT_WEAPON_HANDLING,
]

const STAT_LABELS: Dictionary = {
	&"max_hp": "Vida",
	&"max_stamina": "Stamina",
	&"stamina_regen": "Recuperación",
	&"move_speed": "Velocidad",
	&"melee_power": "Fuerza (Melee)",
	&"weapon_handling": "Manejo de Armas",
}


static func roll_all_stats(rng: RandomNumberGenerator = null) -> Dictionary:
	var rolled: Dictionary = {}
	for stat_id: StringName in STAT_ORDER:
		rolled[stat_id] = roll_single_stat(rng)
	return rolled


static func roll_single_stat(rng: RandomNumberGenerator = null) -> int:
	## 4d6 descartando el menor (rango 3..18, media ~12.2, clásico Baldur's Gate).
	var dice: Array[int] = []
	for _i: int in 4:
		var d: int = rng.randi_range(1, 6) if rng != null else randi_range(1, 6)
		dice.append(d)
	dice.sort()
	return dice[1] + dice[2] + dice[3]


static func get_total_score(rolled_stats: Dictionary) -> int:
	var total: int = 0
	for stat_id: StringName in STAT_ORDER:
		total += int(rolled_stats.get(stat_id, 10))
	return total


static func get_stat_label(stat_id: StringName) -> String:
	return str(STAT_LABELS.get(stat_id, String(stat_id)))
