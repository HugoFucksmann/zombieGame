class_name XpLevelLogic
extends RefCounted

## Gestión pura de nivel, experiencia acumulada y puntos disponibles de árbol/atributos.

var config: ProgressionConfigData
var level: int = 1
var xp: int = 0
var xp_to_next: int = 100
var available_skill_points: int = 1
var available_stat_points: int = 2


func _init(p_config: ProgressionConfigData = null) -> void:
	config = p_config if p_config != null else GameDataCatalog.load_progression_config()
	xp_to_next = config.get_xp_for_level(level)
	available_skill_points = config.skill_points_per_level
	available_stat_points = config.stat_points_per_level


func get_max_level() -> int:
	return config.max_level


func add_xp(amount: int) -> bool:
	## Suma experiencia y devuelve true si subió de nivel (respetando config.max_level).
	if amount <= 0 or level >= config.max_level:
		return false
	xp += amount
	var leveled_up: bool = false
	while xp >= xp_to_next and level < config.max_level:
		xp -= xp_to_next
		level += 1
		xp_to_next = config.get_xp_for_level(level)
		available_skill_points += config.skill_points_per_level
		available_stat_points += config.stat_points_per_level
		leveled_up = true
	if level >= config.max_level:
		xp = mini(xp, maxi(0, xp_to_next - 1))
	return leveled_up


func spend_skill_point() -> bool:
	if available_skill_points <= 0:
		return false
	available_skill_points -= 1
	return true


func spend_stat_point() -> bool:
	if available_stat_points <= 0:
		return false
	available_stat_points -= 1
	return true
