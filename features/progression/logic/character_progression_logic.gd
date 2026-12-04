class_name CharacterProgressionLogic
extends RefCounted

## Fachada de progresión de un superviviente:
## Compone módulos especializados manteniendo la API pública intacta:
## - `XpLevelLogic`: nivel, XP y puntos disponibles.
## - `StatUpgradeLogic`: tirada 4d6 y mejora de los 7 atributos comunes.
## - `SkillTreeGraphLogic`: grafo compartido de 174 nodos, adyacencia y nodos pendientes.
## - `EffectiveStatsCalculator`: cálculo combinado de stats efectivos.
## - `ProgressionSerializer`: serialización y saneado (`to_dict`/`from_dict`).

var char_id: StringName
var skin_id: StringName = GameDataCatalog.DEFAULT_SKIN_ID
var class_data: CharacterClassData
var config: ProgressionConfigData
var skill_tree: SkillTreeData
var equipment_bonuses: Dictionary = {} # StringName -> float (de CharacterInventoryLogic.get_equipment_modifiers)

var _xp_logic: XpLevelLogic
var _stat_logic: StatUpgradeLogic
var _graph_logic: SkillTreeGraphLogic

var level: int:
	get: return _xp_logic.level
	set(value): _xp_logic.level = value

var xp: int:
	get: return _xp_logic.xp
	set(value): _xp_logic.xp = value

var xp_to_next: int:
	get: return _xp_logic.xp_to_next
	set(value): _xp_logic.xp_to_next = value

var available_skill_points: int:
	get: return _xp_logic.available_skill_points
	set(value): _xp_logic.available_skill_points = value

var available_stat_points: int:
	get: return _xp_logic.available_stat_points
	set(value): _xp_logic.available_stat_points = value

var rolled_base_stats: Dictionary:
	get: return _stat_logic.rolled_base_stats
	set(value): _stat_logic.rolled_base_stats = value

var skill_ranks: Dictionary:
	get: return _graph_logic.skill_ranks
	set(value): _graph_logic.skill_ranks = value

var stat_upgrade_levels: Dictionary:
	get: return _stat_logic.stat_upgrade_levels
	set(value): _stat_logic.stat_upgrade_levels = value


func _init(
	p_char_id: StringName,
	p_class_data: CharacterClassData = null,
	p_rolled_stats: Dictionary = {},
	p_config: ProgressionConfigData = null,
	p_skill_tree: SkillTreeData = null,
	p_skin_id: StringName = &""
) -> void:
	char_id = p_char_id
	class_data = p_class_data
	if p_skin_id != &"":
		skin_id = p_skin_id
	elif p_class_data != null and p_class_data.class_id != &"":
		skin_id = p_class_data.class_id
	else:
		skin_id = GameDataCatalog.DEFAULT_SKIN_ID
	config = p_config if p_config != null else GameDataCatalog.load_progression_config()
	skill_tree = p_skill_tree if p_skill_tree != null else GameDataCatalog.load_skill_tree()
	_xp_logic = XpLevelLogic.new(config)
	_stat_logic = StatUpgradeLogic.new(config, p_rolled_stats)
	_graph_logic = SkillTreeGraphLogic.new(skill_tree, class_data)


func get_xp_logic() -> XpLevelLogic:
	return _xp_logic


func get_stat_logic() -> StatUpgradeLogic:
	return _stat_logic


func get_graph_logic() -> SkillTreeGraphLogic:
	return _graph_logic


func get_max_level() -> int:
	return _xp_logic.get_max_level()


func get_stat_max_points(stat_id: StringName) -> int:
	return _stat_logic.get_stat_max_points(stat_id)


func set_equipment_bonuses(bonuses: Dictionary) -> void:
	equipment_bonuses = bonuses.duplicate()


func add_xp(amount: int) -> bool:
	return _xp_logic.add_xp(amount)


func get_all_skill_nodes() -> Array[SkillNodeData]:
	return _graph_logic.get_all_nodes()


func get_starting_skill_id() -> StringName:
	return _graph_logic.get_starting_skill_id()


func find_skill_node(skill_id: StringName) -> SkillNodeData:
	return _graph_logic.find_node(skill_id)


func is_node_pending_blocked(node: SkillNodeData) -> bool:
	return _graph_logic.is_node_pending_blocked(node)


func get_skill_status(skill_id: StringName) -> Dictionary:
	return _graph_logic.get_skill_status(skill_id, _xp_logic.available_skill_points)


func can_invest_skill(skill_id: StringName) -> bool:
	return _graph_logic.can_invest(skill_id, _xp_logic.available_skill_points)


func invest_skill(skill_id: StringName) -> bool:
	return _graph_logic.invest(skill_id, _xp_logic)


func can_invest_stat(stat_id: StringName) -> bool:
	return _stat_logic.can_invest(stat_id, _xp_logic.available_stat_points)


func invest_stat(stat_id: StringName) -> bool:
	return _stat_logic.invest(stat_id, _xp_logic)


func get_stat_upgrade_bonus(stat_id: StringName) -> float:
	return _stat_logic.get_stat_upgrade_bonus(stat_id)


func get_stat_upgrade_multiplier(stat_id: StringName) -> float:
	return _stat_logic.get_stat_upgrade_multiplier(stat_id)


func compute_effective_stats() -> Dictionary:
	return EffectiveStatsCalculator.compute(class_data, config, _stat_logic, _graph_logic, equipment_bonuses)


func to_dict() -> Dictionary:
	return ProgressionSerializer.to_dict(self)


static func from_dict(
	data: Dictionary,
	p_class_data: CharacterClassData,
	p_config: ProgressionConfigData = null,
	p_skill_tree: SkillTreeData = null
) -> CharacterProgressionLogic:
	return ProgressionSerializer.from_dict(data, p_class_data, p_config, p_skill_tree)
