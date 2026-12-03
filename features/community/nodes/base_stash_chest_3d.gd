class_name BaseStashChest3D
extends StaticBody3D

## Baúl físico compartido en el campamento base.
## Al acercarse muestra el indicador [E] para abrir Mochila + Baúl (10x8) en vivo.

signal player_proximity_changed(in_range: bool)

const INTERACT_RADIUS: float = 2.8

var _prompt_label: Label3D
var _in_range: bool = false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_build_visuals()


func _process(_delta: float) -> void:
	var now_in_range: bool = _compute_player_in_range()
	if now_in_range != _in_range:
		_in_range = now_in_range
		if _prompt_label != null:
			_prompt_label.visible = _in_range
		player_proximity_changed.emit(_in_range)


func is_player_in_range() -> bool:
	return _in_range


func _compute_player_in_range() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var r_sq: float = INTERACT_RADIUS * INTERACT_RADIUS
	for node: Node in tree.get_nodes_in_group(EntityTags.GROUP_PLAYER):
		var p3 := node as Node3D
		if p3 == null:
			continue
		if SimLod.flat_distance_sq(p3.global_position, global_position) <= r_sq:
			return true
	return false


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.25, 0.70, 0.76)
	col.shape = box
	col.position = Vector3(0.0, 0.35, 0.0)
	add_child(col)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	body_mat.albedo_color = Color(0.28, 0.32, 0.27, 1.0)
	body_mat.roughness = 0.84

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	metal_mat.albedo_color = Color(0.32, 0.35, 0.39, 1.0)
	metal_mat.metallic = 0.65
	metal_mat.roughness = 0.48

	var latch_mat := StandardMaterial3D.new()
	latch_mat.albedo_color = Color(0.76, 0.62, 0.30, 1.0)
	latch_mat.metallic = 0.80
	latch_mat.roughness = 0.35
	latch_mat.emission_enabled = true
	latch_mat.emission = Color(0.45, 0.34, 0.14, 1.0)
	latch_mat.emission_energy_multiplier = 0.45

	var base_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.18, 0.46, 0.68)
	base_mesh.mesh = bm
	base_mesh.position = Vector3(0.0, 0.23, 0.0)
	base_mesh.material_override = body_mat
	add_child(base_mesh)

	var lid_mesh := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.24, 0.16, 0.74)
	lid_mesh.mesh = lm
	lid_mesh.position = Vector3(0.0, 0.54, 0.0)
	lid_mesh.material_override = metal_mat
	add_child(lid_mesh)

	for band_x: float in [-0.46, 0.46]:
		var band := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(0.08, 0.63, 0.76)
		band.mesh = b_box
		band.position = Vector3(band_x, 0.315, 0.0)
		band.material_override = metal_mat
		add_child(band)

	var latch := MeshInstance3D.new()
	var l_box := BoxMesh.new()
	l_box.size = Vector3(0.14, 0.14, 0.06)
	latch.mesh = l_box
	latch.position = Vector3(0.0, 0.44, 0.37)
	latch.material_override = latch_mat
	add_child(latch)

	_prompt_label = Label3D.new()
	_prompt_label.text = "[E]"
	_prompt_label.position = Vector3(0.0, 1.08, 0.0)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.font_size = 38
	_prompt_label.outline_size = 8
	_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
	_prompt_label.visible = false
	add_child(_prompt_label)
