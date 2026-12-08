class_name HealthComponent
extends Node

## Componente reutilizable de salud para cualquier entidad con ID.
## Conecta la lógica pura HealthLogic con el EventBus global.

signal health_changed(current_hp: float, max_hp: float)
signal died(source_id: StringName)

@export var max_hp: float = 100.0
@export var entity_type: StringName = &"actor"

var entity_id: StringName = &""
var logic: HealthLogic
var _bound_events: Array[Array] = []


func setup(p_entity_id: StringName, p_max_hp: float = -1.0) -> void:
	entity_id = p_entity_id
	if p_max_hp > 0.0:
		max_hp = p_max_hp
	logic = HealthLogic.new(max_hp)
	logic.changed.connect(_on_logic_changed)
	logic.died.connect(_on_logic_died)

	var parent_node: Node = get_parent()
	if parent_node != null:
		parent_node.set_meta(EntityTags.META_ENTITY_ID, entity_id)


func _ready() -> void:
	if logic == null:
		setup(entity_id if entity_id != &"" else StringName(get_parent().name), max_hp)
	_bound_events = CombatEventBinder.bind([
		[EventBus.damage_requested, _on_damage_requested],
	])


func _exit_tree() -> void:
	CombatEventBinder.unbind(_bound_events)
	_bound_events.clear()


func reset_full() -> void:
	if logic != null:
		logic.reset_full()


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool, _weapon_id: StringName = &"") -> void:
	if target_id != entity_id or logic == null or logic.is_dead:
		return
	var bypass: bool = (source_id == EntityTags.SOURCE_HIGH_WALL_COLLAPSE)
	var applied: float = logic.apply_damage(amount, source_id, is_melee, bypass)
	if applied > 0.0:
		EventBus.hit_confirmed.emit(entity_id, applied, logic.is_dead, hit_position)


func _on_logic_changed(current_hp: float, p_max_hp: float) -> void:
	health_changed.emit(current_hp, p_max_hp)


func _on_logic_died(source_id: StringName) -> void:
	var pos: Vector3 = Vector3.ZERO
	var parent_3d: Node3D = get_parent() as Node3D
	if parent_3d != null:
		pos = parent_3d.global_position
	died.emit(source_id)
	EventBus.entity_died.emit(entity_id, entity_type, pos)
