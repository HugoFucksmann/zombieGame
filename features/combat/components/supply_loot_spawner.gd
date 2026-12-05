class_name SupplyLootSpawner
extends Node

## Genera suministros físicos en el suelo al morir zombis:
## munición, 3 tipos de medicina (venda, analgésico, botiquín) y equipo/mods ocasionales (sin chatarra).

const MAX_ACTIVE_PICKUPS: int = 48
const PICKUP_LIFETIME_SEC: float = 180.0

const RARE_LOOT_POOL: Array[StringName] = [
	&"mod_red_dot",
	&"mod_suppressor",
	&"mod_grip_vertical",
	&"mod_mag_extended",
	&"eq_body_vest",
	&"eq_head_riot",
	&"eq_feet_boots",
]


class PickupNode extends Node3D:
	var pickup_id: StringName = &""
	var pickup_type: StringName = &"ammo"
	var amount: int = 8
	var lifetime_remaining: float = PICKUP_LIFETIME_SEC
	var _spin: float = 0.0
	var _retry_cooldown: float = 0.0
	var _pending_resolve: bool = false

	func _ready() -> void:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.36, 0.24, 0.36)
		mesh.mesh = box
		var mat := StandardMaterial3D.new()
		var p_str: String = String(pickup_type)
		if p_str.begins_with("med_"):
			mat.albedo_color = Color(0.88, 0.24, 0.24, 1.0)
		elif p_str.begins_with("mod_") or p_str.begins_with("eq_"):
			mat.albedo_color = Color(0.86, 0.68, 0.24, 1.0)
		else:
			mat.albedo_color = Color(0.28, 0.72, 0.38, 1.0)
		mat.emission_enabled = true
		mat.emission = mat.albedo_color * 0.35
		mesh.material_override = mat
		mesh.position.y = 0.22
		add_child(mesh)

	func mark_resolved_remaining(remaining: int) -> void:
		_pending_resolve = false
		amount = remaining
		_retry_cooldown = 1.6

	func _physics_process(delta: float) -> void:
		if is_queued_for_deletion():
			return
		_spin += delta * 2.2
		rotation.y = _spin
		if _retry_cooldown > 0.0:
			_retry_cooldown = maxf(0.0, _retry_cooldown - delta)

		lifetime_remaining -= delta
		if lifetime_remaining <= 0.0:
			queue_free()
			return

		var players: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER)
		if players.is_empty():
			return
		var p := players[0] as Node3D
		if p == null or not p.has_meta(EntityTags.META_ENTITY_ID):
			return

		var dist_sq: float = SimLod.flat_distance_sq(global_position, p.global_position)
		if dist_sq > 6.25:
			# Permite reintento inmediato si el jugador se alejó y volvió tras hacer espacio en la mochila
			_retry_cooldown = minf(_retry_cooldown, 0.15)
			return
		if dist_sq <= 4.0 and not _pending_resolve and _retry_cooldown <= 0.0:
			var pid: StringName = p.get_meta(EntityTags.META_ENTITY_ID)
			_pending_resolve = true
			_retry_cooldown = 1.6
			EventBus.loot_pickup_requested.emit(pickup_id, pid, pickup_type, amount)


var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _id_gen: IdGenerator = IdGenerator.new()
var _pickups_by_id: Dictionary = {} # pickup_id -> PickupNode
var _pickup_order: Array[StringName] = []


func _ready() -> void:
	_rng.randomize()
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.loot_pickup_resolved.connect(_on_loot_pickup_resolved)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.disconnect(_on_entity_died)
	if EventBus.loot_pickup_resolved.is_connected(_on_loot_pickup_resolved):
		EventBus.loot_pickup_resolved.disconnect(_on_loot_pickup_resolved)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


func _on_world_state_reset() -> void:
	for raw_node: Variant in _pickups_by_id.values():
		if is_instance_valid(raw_node):
			var node := raw_node as PickupNode
			if node != null and not node.is_queued_for_deletion():
				node.set_physics_process(false)
				node.visible = false
				node.queue_free()
	_pickups_by_id.clear()
	_pickup_order.clear()
	_id_gen.reset()


## Devuelve el pickup o null. Un pickup se libera solo al vencer su vida útil, así que el
## diccionario puede guardar un objeto ya liberado: hay que validarlo ANTES del cast
## (castear un objeto liberado lanza "Trying to cast a freed object").
func _get_pickup(pickup_id: StringName) -> PickupNode:
	var raw: Variant = _pickups_by_id.get(pickup_id, null)
	if not is_instance_valid(raw):
		return null
	return raw as PickupNode


func _on_loot_pickup_resolved(pickup_id: StringName, remaining_amount: int) -> void:
	var node: PickupNode = _get_pickup(pickup_id)
	if node == null:
		_pickups_by_id.erase(pickup_id)
		_pickup_order.erase(pickup_id)
		return
	if remaining_amount <= 0:
		_pickups_by_id.erase(pickup_id)
		_pickup_order.erase(pickup_id)
		node.queue_free()
	else:
		node.mark_resolved_remaining(remaining_amount)


func _prune_expired_pickups() -> void:
	var clean_order: Array[StringName] = []
	for pid: StringName in _pickup_order:
		var node: PickupNode = _get_pickup(pid)
		if node != null and not node.is_queued_for_deletion():
			clean_order.append(pid)
		else:
			_pickups_by_id.erase(pid)
	_pickup_order = clean_order

	while _pickup_order.size() >= MAX_ACTIVE_PICKUPS:
		var oldest_id: StringName = _pickup_order.pop_front()
		var old_node: PickupNode = _get_pickup(oldest_id)
		_pickups_by_id.erase(oldest_id)
		if old_node != null:
			old_node.queue_free()


func _on_entity_died(_entity_id: StringName, entity_type: StringName, position: Vector3) -> void:
	if entity_type != EntityTags.TYPE_ZOMBIE_COMMON and entity_type != EntityTags.TYPE_ZOMBIE_TANK:
		return
	var is_tank: bool = (entity_type == EntityTags.TYPE_ZOMBIE_TANK)
	if not is_tank and _rng.randf() > 0.38:
		return

	var roll: float = _rng.randf()
	var p_type: StringName = &"ammo"
	var amt: int = 10
	if is_tank:
		if roll < 0.45:
			p_type = &"med_medkit"
			amt = 1
		else:
			p_type = RARE_LOOT_POOL[_rng.randi_range(0, RARE_LOOT_POOL.size() - 1)]
			amt = 1
	elif roll < 0.56:
		p_type = &"ammo"
		amt = _rng.randi_range(6, 14)
	elif roll < 0.78:
		p_type = &"med_bandage"
		amt = 1
	elif roll < 0.92:
		p_type = &"med_painkiller"
		amt = 1
	else:
		p_type = &"med_medkit"
		amt = 1

	_prune_expired_pickups()
	var pid: StringName = _id_gen.next_id(&"loot")
	var node := PickupNode.new()
	node.pickup_id = pid
	node.pickup_type = p_type
	node.amount = amt
	_pickups_by_id[pid] = node
	_pickup_order.append(pid)
	get_parent().add_child(node)
	node.global_position = Vector3(position.x, 0.05, position.z)
