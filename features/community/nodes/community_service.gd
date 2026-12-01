class_name CommunityService
extends Node

## Servicio de comunidad en escena:
## - Administra la comunidad (6–8 miembros, clases repetibles, muerte permanente).
## - Instancia los 1–2 acompañantes en 3D y maneja el intercambio de posición al cambiar de personaje.

signal roster_changed()

var roster: CommunityRosterLogic = CommunityRosterLogic.new()
var id_gen: IdGenerator = IdGenerator.new()

var _companion_nodes: Dictionary = {} # char_id -> CompanionFollower3D
var _companion_container: Node3D
var _player_node: Node3D


func _ready() -> void:
	_companion_container = Node3D.new()
	_companion_container.name = "ExpeditionCompanions"
	add_child(_companion_container)

	EventBus.character_switch_requested.connect(switch_to_character)
	EventBus.quick_switch_companion_requested.connect(quick_switch_companion)
	EventBus.entity_died.connect(_on_entity_died)


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node
	_sync_companions_3d()


func recruit_survivor(display_name: String, class_id: StringName, rolled_stats: Dictionary, tint_color: Color) -> StringName:
	var char_id: StringName = id_gen.next_id(&"char")
	if not roster.recruit_member(char_id, display_name, class_id, rolled_stats, tint_color):
		return &""
	EventBus.character_recruited.emit(char_id, roster.community_id, class_id)
	if roster.active_char_id == char_id:
		EventBus.character_switched.emit(char_id, &"")
	roster_changed.emit()
	return char_id


func toggle_companion(char_id: StringName) -> bool:
	if not roster.toggle_companion(char_id):
		return false
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func switch_to_character(target_char_id: StringName) -> bool:
	var old_pos: Vector3 = _player_node.global_position if _player_node != null else Vector3.ZERO
	var target_companion_pos: Vector3 = old_pos
	var had_companion_node: bool = _companion_nodes.has(target_char_id)
	if had_companion_node:
		target_companion_pos = (_companion_nodes[target_char_id] as Node3D).global_position

	var res: Dictionary = roster.switch_active(target_char_id)
	if not res["changed"]:
		return false

	var prev_id: StringName = res["previous"]
	var new_id: StringName = res["current"]

	# Si el nuevo personaje estaba en 3D como acompañante, tomamos su posición real
	if _player_node != null and had_companion_node:
		_player_node.global_position = target_companion_pos

	EventBus.character_switched.emit(new_id, prev_id)
	_sync_companions_3d(prev_id, old_pos)
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func quick_switch_companion() -> void:
	if not roster.companion_ids.is_empty():
		switch_to_character(roster.companion_ids[0])


func kill_member_permanently(char_id: StringName) -> void:
	var res: Dictionary = roster.mark_dead_permanently(char_id)
	if not res["died"]:
		return
	EventBus.character_died_permanently.emit(char_id, roster.community_id)
	var new_active: StringName = res["new_active"]
	if new_active != &"" and new_active != char_id:
		if _player_node != null and _companion_nodes.has(new_active):
			_player_node.global_position = (_companion_nodes[new_active] as Node3D).global_position
		EventBus.character_switched.emit(new_active, char_id)
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _sync_companions_3d(swapped_prev_id: StringName = &"", swapped_prev_pos: Vector3 = Vector3.ZERO) -> void:
	# Elimina los que ya no son acompañantes
	for existing_id: StringName in _companion_nodes.keys():
		if not roster.companion_ids.has(existing_id):
			var node: Node = _companion_nodes[existing_id]
			_companion_nodes.erase(existing_id)
			node.queue_free()

	# Crea o actualiza los 1–2 acompañantes actuales
	for i: int in roster.companion_ids.size():
		var cid: StringName = roster.companion_ids[i]
		var rec: Dictionary = roster.members[cid]
		var comp_node: CompanionFollower3D
		if _companion_nodes.has(cid):
			comp_node = _companion_nodes[cid]
		else:
			comp_node = CompanionFollower3D.new()
			comp_node.name = "Companion_%s" % String(cid)
			_companion_container.add_child(comp_node)
			_companion_nodes[cid] = comp_node
			if cid == swapped_prev_id and swapped_prev_pos != Vector3.ZERO:
				comp_node.global_position = swapped_prev_pos
			elif _player_node != null:
				comp_node.global_position = _player_node.global_position + Vector3(-2.0 + float(i) * 4.0, 0.0, 2.2)

		comp_node.configure(cid, str(rec["name"]), rec["tint_color"], i)
		comp_node.set_leader(_player_node)


func _on_entity_died(entity_id: StringName, _entity_type: StringName, _position: Vector3) -> void:
	if roster.is_alive(entity_id):
		kill_member_permanently(entity_id)
