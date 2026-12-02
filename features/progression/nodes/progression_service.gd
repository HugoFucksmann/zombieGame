class_name ProgressionService
extends Node

## Servicio de progresión desacoplado:
## - Mantiene CharacterProgressionLogic por char_id.
## - Otorga XP únicamente al personaje controlado actualmente por el usuario.

var catalog: ClassCatalog = ClassCatalog.new()
var profiles: Dictionary = {} # char_id -> CharacterProgressionLogic
var active_char_id: StringName = &""


func _ready() -> void:
	catalog.load_defaults()
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.xp_awarded.connect(_on_xp_awarded)


func register_character(char_id: StringName, class_id: StringName, rolled_stats: Dictionary = {}) -> CharacterProgressionLogic:
	var cls: CharacterClassData = catalog.get_by_id(class_id)
	var prog := CharacterProgressionLogic.new(char_id, cls, rolled_stats)
	if _equipment_cache.has(char_id):
		prog.set_equipment_bonuses(_equipment_cache[char_id])
	profiles[char_id] = prog
	_broadcast_profile(char_id)
	return prog


var _equipment_cache: Dictionary = {} # char_id -> Dictionary


func get_effective_stats(char_id: StringName) -> Dictionary:
	var prog: CharacterProgressionLogic = get_profile(char_id)
	return prog.compute_effective_stats() if prog != null else {}


func remove_character(char_id: StringName) -> void:
	profiles.erase(char_id)
	_equipment_cache.erase(char_id)


func get_profile(char_id: StringName) -> CharacterProgressionLogic:
	return profiles.get(char_id, null) as CharacterProgressionLogic


func invest_skill(char_id: StringName, skill_id: StringName) -> bool:
	var prog: CharacterProgressionLogic = get_profile(char_id)
	if prog == null or not prog.invest_skill(skill_id):
		return false
	var rank: int = int(prog.skill_ranks.get(skill_id, 0))
	EventBus.skill_unlocked.emit(char_id, skill_id, rank)
	_broadcast_profile(char_id)
	return true


func invest_stat(char_id: StringName, stat_id: StringName) -> bool:
	var prog: CharacterProgressionLogic = get_profile(char_id)
	if prog == null or not prog.invest_stat(stat_id):
		return false
	var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
	EventBus.stat_upgraded.emit(char_id, stat_id, lvl)
	_broadcast_profile(char_id)
	return true


func grant_xp_to_active(amount: int) -> void:
	## Regla del juego: progresa solo el personaje que maneja el usuario.
	if active_char_id == &"" or not profiles.has(active_char_id):
		return
	var prog: CharacterProgressionLogic = profiles[active_char_id]
	prog.add_xp(amount)
	_broadcast_profile(active_char_id)


func _broadcast_profile(char_id: StringName) -> void:
	var prog: CharacterProgressionLogic = get_profile(char_id)
	if prog == null:
		return
	EventBus.character_progressed.emit(char_id, prog.level, prog.available_skill_points, prog.available_stat_points)
	EventBus.character_effective_stats_updated.emit(char_id, prog.compute_effective_stats())


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	var eq_mods: Dictionary = loadout.get("equipment_modifiers", {})
	_equipment_cache[char_id] = eq_mods
	var prog: CharacterProgressionLogic = get_profile(char_id)
	if prog != null:
		prog.set_equipment_bonuses(eq_mods)
		_broadcast_profile(char_id)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	active_char_id = new_active_id
	_broadcast_profile(active_char_id)


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	remove_character(dead_id)


func _on_entity_died(entity_id: StringName, entity_type: StringName, _position: Vector3) -> void:
	if entity_type in [&"player", &"survivor", &"companion", &"target_dummy"] or entity_id == active_char_id:
		return
	var xp_amount: int = 40
	if entity_type == &"zombie_tank":
		xp_amount = 130
	elif entity_type == &"zombie_common":
		xp_amount = 30
	grant_xp_to_active(xp_amount)


func _on_xp_awarded(_char_id: StringName, amount: int) -> void:
	grant_xp_to_active(amount)
