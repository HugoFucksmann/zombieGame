class_name SupplyLootSpawner
extends Node

## Genera suministros físicos en el suelo al morir zombis:
## munición, 3 tipos de medicina (venda, analgésico, botiquín) y equipo/mods ocasionales (sin chatarra).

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
	var pickup_type: StringName = &"ammo"
	var amount: int = 8
	var _spin: float = 0.0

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

	func _physics_process(delta: float) -> void:
		_spin += delta * 2.2
		rotation.y = _spin
		var players: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER)
		if players.is_empty():
			return
		var p := players[0] as Node3D
		if p != null and p.has_meta(EntityTags.META_ENTITY_ID):
			if SimLod.flat_distance_sq(global_position, p.global_position) <= 4.0:
				var pid: StringName = p.get_meta(EntityTags.META_ENTITY_ID)
				EventBus.loot_collected.emit(pid, pickup_type, amount)
				queue_free()


var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	EventBus.entity_died.connect(_on_entity_died)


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

	var node := PickupNode.new()
	node.pickup_type = p_type
	node.amount = amt
	get_parent().add_child(node)
	node.global_position = Vector3(position.x, 0.05, position.z)
