class_name StatRollerLogic
extends RefCounted

## Generador de stats iniciales aleatorios estilo Baldur's Gate (4d6 descartando el dado menor).
## Tira los 6 stats activos; Reducción de daño % arranca en 0 fuera de la tirada.

static var STAT_ORDER: Array[StringName] = StatDefinitionData.ROLLED_STAT_ORDER
static var ALL_STAT_ORDER: Array[StringName] = StatDefinitionData.STAT_ORDER
static var STAT_LABELS: Dictionary = StatDefinitionData.STAT_LABELS


static func roll_all_stats(rng: RandomNumberGenerator = null) -> Dictionary:
	return StatDefinitionData.roll_all_4d6(rng)


static func roll_single_stat(rng: RandomNumberGenerator = null) -> int:
	## 4d6 descartando el menor (rango 3..18, media ~12.2, clásico Baldur's Gate).
	return StatDefinitionData.roll_4d6_drop_lowest(rng)


static func get_total_score(rolled_stats: Dictionary) -> int:
	var total: int = 0
	for stat_id: StringName in STAT_ORDER:
		total += int(rolled_stats.get(stat_id, 10))
	return total


static func get_stat_label(stat_id: StringName) -> String:
	return StatDefinitionData.get_stat_label(stat_id)
