class_name StatUpgradeLogic
extends RefCounted

## Gestión de tirada inicial 4d6 (fusiona el antiguo StatRollerLogic) y mejora de los 7 stats comunes.

static var STAT_ORDER: Array[StringName] = StatDefinitionData.ROLLED_STAT_ORDER
static var ALL_STAT_ORDER: Array[StringName] = StatDefinitionData.STAT_ORDER
static var STAT_LABELS: Dictionary = StatDefinitionData.STAT_LABELS

var config: ProgressionConfigData
var rolled_base_stats: Dictionary = {} # StringName -> int (3..18 para los 6 tirados)
var stat_upgrade_levels: Dictionary = {} # StringName -> int


func _init(p_config: ProgressionConfigData = null, p_rolled_stats: Dictionary = {}) -> void:
	config = p_config if p_config != null else GameDataCatalog.load_progression_config()
	rolled_base_stats = p_rolled_stats.duplicate() if not p_rolled_stats.is_empty() else roll_all_stats()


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


func get_stat_max_points(stat_id: StringName) -> int:
	return config.get_stat_max_points(stat_id)


func get_rolled_stat(stat_id: StringName) -> int:
	return int(rolled_base_stats.get(stat_id, config.stat_roll_neutral))


func get_clamped_upgrade_level(stat_id: StringName) -> int:
	return clampi(int(stat_upgrade_levels.get(stat_id, 0)), 0, config.get_stat_max_points(stat_id))


func can_invest(stat_id: StringName, available_stat_points: int) -> bool:
	if available_stat_points <= 0 or not StatDefinitionData.STAT_ORDER.has(stat_id):
		return false
	return int(stat_upgrade_levels.get(stat_id, 0)) < config.get_stat_max_points(stat_id)


func invest(stat_id: StringName, xp_logic: XpLevelLogic) -> bool:
	if xp_logic == null or not can_invest(stat_id, xp_logic.available_stat_points):
		return false
	if not xp_logic.spend_stat_point():
		return false
	stat_upgrade_levels[stat_id] = int(stat_upgrade_levels.get(stat_id, 0)) + 1
	return true


func get_stat_upgrade_bonus(stat_id: StringName) -> float:
	return float(get_clamped_upgrade_level(stat_id)) * config.get_stat_point_bonus(stat_id)


func get_stat_upgrade_multiplier(stat_id: StringName) -> float:
	return 1.0 + get_stat_upgrade_bonus(stat_id)
