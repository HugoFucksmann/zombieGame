class_name ProgressionService
extends Node

## Servicio de progresión desacoplado:
## - Mantiene CharacterProgressionLogic por char_id.
## - Otorga XP únicamente al personaje controlado actualmente por el usuario.

var config: ProgressionConfigData
var skill_tree: SkillTreeData
var profiles: Dictionary = {} # char_id -> CharacterProgressionLogic
var active_char_id: StringName = &""
var _zombie_xp_by_entity_type: Dictionary = {}


func _ready() -> void:
	config = _get_config()
	skill_tree = _get_skill_tree()
	_zombie_xp_by_entity_type = GameDataCatalog.load_zombie_xp_by_entity_type()
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.character_switched.is_connected(_on_character_switched):
		EventBus.character_switched.disconnect(_on_character_switched)
	if EventBus.character_died_permanently.is_connected(_on_character_died_permanently):
		EventBus.character_died_permanently.disconnect(_on_character_died_permanently)
	if EventBus.character_loadout_updated.is_connected(_on_character_loadout_updated):
		EventBus.character_loadout_updated.disconnect(_on_character_loadout_updated)
	if EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.disconnect(_on_entity_died)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


func _get_config() -> ProgressionConfigData:
	if config == null:
		config = GameDataCatalog.load_progression_config()
	return config


func _get_skill_tree() -> SkillTreeData:
	if skill_tree == null:
		skill_tree = GameDataCatalog.load_skill_tree()
	return skill_tree


func register_character(char_id: StringName, rolled_stats: Dictionary = {}) -> CharacterProgressionLogic:
	var prog := CharacterProgressionLogic.new(char_id, rolled_stats, _get_config(), _get_skill_tree())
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


func get_xp_reward_for_entity(entity_type: StringName) -> int:
	if _zombie_xp_by_entity_type.is_empty():
		_zombie_xp_by_entity_type = GameDataCatalog.load_zombie_xp_by_entity_type()
	if _zombie_xp_by_entity_type.has(entity_type):
		return int(_zombie_xp_by_entity_type[entity_type])
	return _get_config().get_xp_reward(entity_type)


func grant_xp_to_active(amount: int) -> void:
	## Regla del juego: progresa solo el personaje que maneja el usuario.
	if active_char_id == &"" or not profiles.has(active_char_id):
		return
	var prog: CharacterProgressionLogic = profiles[active_char_id]
	var prev_level: int = prog.level
	var leveled_up: bool = prog.add_xp(amount)
	_broadcast_profile(active_char_id)
	if leveled_up:
		var levels_gained: int = maxi(1, prog.level - prev_level)
		var gained_sk: int = levels_gained * prog.config.skill_points_per_level
		var gained_st: int = levels_gained * prog.config.stat_points_per_level
		EventBus.system_notification.emit(
			"¡SUBISTE A NIVEL %d! (+%d árbol · +%d stats)" % [prog.level, gained_sk, gained_st]
		)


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
	if entity_type in EntityTags.NON_XP_TYPES or entity_id == active_char_id:
		return
	var xp_amount: int = get_xp_reward_for_entity(entity_type)
	if xp_amount <= 0:
		return
	grant_xp_to_active(xp_amount)


func _on_world_state_reset() -> void:
	profiles.clear()
	_equipment_cache.clear()
	active_char_id = &""


func export_state() -> Dictionary:
	var profiles_out: Dictionary = {}
	for cid: StringName in profiles.keys():
		var prog: CharacterProgressionLogic = profiles[cid] as CharacterProgressionLogic
		if prog != null:
			profiles_out[String(cid)] = prog.to_dict()
	return {
		"active_char_id": String(active_char_id),
		"profiles": profiles_out,
	}


func import_state(data: Dictionary) -> void:
	profiles.clear()
	active_char_id = StringName(str(data.get("active_char_id", "")))

	var raw_profiles: Variant = data.get("profiles", {})
	if not (raw_profiles is Dictionary):
		return
	var profiles_dict := raw_profiles as Dictionary
	for k: Variant in profiles_dict.keys():
		var entry: Variant = profiles_dict[k]
		if not (entry is Dictionary):
			continue
		var p_dict := entry as Dictionary
		if str(p_dict.get("char_id", "")).is_empty():
			p_dict = p_dict.duplicate()
			p_dict["char_id"] = str(k)
		var prog: CharacterProgressionLogic = CharacterProgressionLogic.from_dict(p_dict, _get_config(), _get_skill_tree())
		if prog != null and prog.char_id != &"":
			if _equipment_cache.has(prog.char_id):
				prog.set_equipment_bonuses(_equipment_cache[prog.char_id])
			profiles[prog.char_id] = prog

	for cid: StringName in profiles.keys():
		if cid != active_char_id:
			_broadcast_profile(cid)
	if active_char_id != &"":
		_broadcast_profile(active_char_id)

