class_name CompanionFollower3D
extends CharacterBody3D

## Representación 3D de un acompañante de expedición que sigue al jugador en formación.

var char_id: StringName = &""
var formation_offset: Vector3 = Vector3(-1.8, 0.0, 2.0)
var move_speed: float = 5.4
var gravity_strength: float = 24.0

var _body_mat: StandardMaterial3D
var _name_label: Label3D
var _visual_root: Node3D
var _leader_node: Node3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_body_mat = StandardMaterial3D.new()
	_body_mat.roughness = 0.88

	var body := MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.31
	cap_mesh.height = 1.40
	body.mesh = cap_mesh
	body.position = Vector3(0.0, 0.78, 0.0)
	body.material_override = _body_mat
	_visual_root.add_child(body)

	var head := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.32, 0.32, 0.32)
	head.mesh = box
	head.position = Vector3(0.0, 1.58, 0.0)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.82, 0.70, 0.58, 1.0)
	head.material_override = skin
	_visual_root.add_child(head)

	var pack := MeshInstance3D.new()
	var pack_box := BoxMesh.new()
	pack_box.size = Vector3(0.36, 0.44, 0.20)
	pack.mesh = pack_box
	pack.position = Vector3(0.0, 1.05, 0.25)
	var pack_mat := StandardMaterial3D.new()
	pack_mat.albedo_color = Color(0.28, 0.26, 0.20, 1.0)
	pack.material_override = pack_mat
	_visual_root.add_child(pack)

	_name_label = Label3D.new()
	_name_label.position = Vector3(0.0, 2.08, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 32
	_name_label.outline_size = 6
	add_child(_name_label)


func configure(p_char_id: StringName, display_name: String, tint: Color, slot_index: int) -> void:
	char_id = p_char_id
	set_meta(&"entity_id", char_id)
	if _body_mat != null:
		_body_mat.albedo_color = tint
	if _name_label != null:
		_name_label.text = display_name
	formation_offset = Vector3(-1.9, 0.0, 2.1) if slot_index == 0 else Vector3(1.9, 0.0, 2.3)


func set_leader(leader: Node3D) -> void:
	_leader_node = leader


func _physics_process(delta: float) -> void:
	if _leader_node == null:
		var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
		if not players.is_empty():
			_leader_node = players[0] as Node3D
		return

	var target_pos: Vector3 = _leader_node.global_position + (_leader_node.global_basis * formation_offset)
	var to_target: Vector3 = target_pos - global_position
	to_target.y = 0.0
	var dist_sq: float = to_target.length_squared()

	if dist_sq > 256.0:
		# Teletransporte de seguridad si queda muy atrás
		global_position = target_pos
		velocity = Vector3.ZERO
	elif dist_sq > 1.1:
		var dir: Vector3 = to_target.normalized()
		var speed_scale: float = 1.25 if dist_sq > 25.0 else 1.0
		velocity.x = MathUtils.damp_float(velocity.x, dir.x * move_speed * speed_scale, 10.0, delta)
		velocity.z = MathUtils.damp_float(velocity.z, dir.z * move_speed * speed_scale, 10.0, delta)
		var yaw: float = atan2(-dir.x, -dir.z)
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, yaw, 10.0, delta)
	else:
		velocity.x = MathUtils.damp_float(velocity.x, 0.0, 12.0, delta)
		velocity.z = MathUtils.damp_float(velocity.z, 0.0, 12.0, delta)

	if not is_on_floor():
		velocity.y -= gravity_strength * delta
	else:
		velocity.y = 0.0
	move_and_slide()
