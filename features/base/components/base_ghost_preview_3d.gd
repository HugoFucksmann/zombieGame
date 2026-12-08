class_name BaseGhostPreview3D
extends Node3D

## Previsualización translúcida de colocación en grilla (celdas y bordes) durante el modo construcción.
## Muestra la silueta exacta de la pieza seleccionada e indicadores geométricos mínimos (sin texto)
## para footprint de celda/borde, frente exterior (-Z), puerta y andamio trasero (+Z).

var _mat: StandardMaterial3D
var _accent_mat: StandardMaterial3D
var _meshes: Dictionary = {} # StringName -> Node3D
var _active_key: StringName = &""
var _valid_tint_state: int = -1


func _ready() -> void:
	visible = false
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.24, 0.85, 0.56, 0.34)
	_mat.emission_enabled = true
	_mat.emission = Color(0.14, 0.65, 0.42, 1.0)
	_mat.emission_energy_multiplier = 0.65
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_accent_mat.albedo_color = Color(0.32, 0.96, 0.66, 0.72)
	_accent_mat.emission_enabled = true
	_accent_mat.emission = Color(0.22, 0.82, 0.54, 1.0)
	_accent_mat.emission_energy_multiplier = 1.15
	_accent_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func update_preview(
	show_preview: bool,
	piece: BasePieceData,
	config: BaseConfigData,
	world_pos: Vector3,
	rot_steps: int,
	is_valid: bool
) -> void:
	if not show_preview or piece == null:
		visible = false
		return

	visible = true
	position = world_pos
	rotation.y = BasePlacementRulesLogic.rot_steps_to_yaw(rot_steps)

	var shape_key: StringName = _resolve_shape_key(piece)
	if _active_key != shape_key:
		_ensure_shape_mesh(shape_key, piece, config)
		for k: Variant in _meshes.keys():
			(_meshes[k] as Node3D).visible = (k == shape_key)
		_active_key = shape_key

	var next_valid_state: int = 1 if is_valid else 0
	if _mat != null and _valid_tint_state != next_valid_state:
		_valid_tint_state = next_valid_state
		if is_valid:
			_mat.albedo_color = Color(0.24, 0.85, 0.56, 0.34)
			_mat.emission = Color(0.14, 0.65, 0.42, 1.0)
			if _accent_mat != null:
				_accent_mat.albedo_color = Color(0.32, 0.96, 0.66, 0.72)
				_accent_mat.emission = Color(0.22, 0.82, 0.54, 1.0)
		else:
			_mat.albedo_color = Color(0.88, 0.24, 0.22, 0.38)
			_mat.emission = Color(0.75, 0.14, 0.12, 1.0)
			if _accent_mat != null:
				_accent_mat.albedo_color = Color(0.98, 0.34, 0.30, 0.76)
				_accent_mat.emission = Color(0.88, 0.20, 0.16, 1.0)


func _resolve_shape_key(piece: BasePieceData) -> StringName:
	if piece.is_chest:
		return &"chest"
	if piece.is_pit:
		return &"pit"
	if piece.is_fire_trap:
		return &"fire_trap"
	if piece.is_trap:
		return &"trap"
	if piece.is_door:
		return &"door"
	if piece.is_fence:
		return &"fence"
	if piece.is_half_wall:
		return &"half_wall"
	if piece.scaffold_enabled or piece.height_m >= 3.2:
		return &"high_wall"
	return &"wall"


func _ensure_shape_mesh(shape_key: StringName, piece: BasePieceData, config: BaseConfigData) -> void:
	if _meshes.has(shape_key):
		return
	var cs: float = config.cell_size_m if config != null else 2.0
	var lh: float = config.level_height_m if config != null else 2.0
	var h: float = piece.height_m if (piece != null and piece.height_m > 0.0) else lh
	var edge_t: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var shape_root := Node3D.new()

	match shape_key:
		&"chest":
			shape_root.add_child(_make_box_part(Vector3(1.18, 0.46, 0.68), Vector3(0.0, 0.23, 0.0), _mat))
			shape_root.add_child(_make_box_part(Vector3(1.24, 0.16, 0.74), Vector3(0.0, 0.54, 0.0), _accent_mat))
			shape_root.add_child(_make_box_part(Vector3(0.16, 0.14, 0.06), Vector3(0.0, 0.44, 0.37), _accent_mat))
			_add_cell_footprint(shape_root, cs)
		&"pit":
			shape_root.add_child(_make_box_part(Vector3(cs * 0.94, 0.20, cs * 0.94), Vector3(0.0, 0.04, 0.0), _mat))
			_add_cell_footprint(shape_root, cs)
		&"fire_trap":
			var ftm := CylinderMesh.new()
			ftm.top_radius = cs * 0.38
			ftm.bottom_radius = cs * 0.44
			ftm.height = 0.26
			ftm.radial_segments = 12
			var fmi := MeshInstance3D.new()
			fmi.mesh = ftm
			fmi.position = Vector3(0.0, 0.13, 0.0)
			fmi.material_override = _mat
			shape_root.add_child(fmi)
			_add_cell_footprint(shape_root, cs)
		&"trap":
			shape_root.add_child(_make_box_part(Vector3(cs * 0.90, 0.30, cs * 0.90), Vector3(0.0, 0.15, 0.0), _mat))
			_add_cell_footprint(shape_root, cs)
		&"half_wall":
			shape_root.add_child(_make_box_part(Vector3(cs, h, edge_t), Vector3(0.0, h * 0.5, 0.0), _mat))
			_add_edge_facing_indicator(shape_root, cs)
		&"fence":
			shape_root.add_child(_make_box_part(Vector3(cs, h, 0.24), Vector3(0.0, h * 0.5, 0.0), _mat))
			_add_edge_facing_indicator(shape_root, cs)
		&"door":
			var jamb_w: float = 0.42
			var open_w: float = maxf(0.6, cs - jamb_w * 2.0)
			var lintel_h: float = 0.28
			var leaf_h: float = maxf(0.8, h - lintel_h)
			shape_root.add_child(_make_box_part(Vector3(jamb_w, h, edge_t), Vector3(-cs * 0.5 + jamb_w * 0.5, h * 0.5, 0.0), _mat))
			shape_root.add_child(_make_box_part(Vector3(jamb_w, h, edge_t), Vector3(cs * 0.5 - jamb_w * 0.5, h * 0.5, 0.0), _mat))
			shape_root.add_child(_make_box_part(Vector3(open_w, lintel_h, edge_t), Vector3(0.0, h - lintel_h * 0.5, 0.0), _mat))
			shape_root.add_child(_make_box_part(Vector3(open_w - 0.06, leaf_h - 0.04, 0.09), Vector3(0.0, leaf_h * 0.5, 0.0), _accent_mat))
			_add_edge_facing_indicator(shape_root, cs)
		&"high_wall":
			shape_root.add_child(_make_box_part(Vector3(cs, h, edge_t), Vector3(0.0, h * 0.5, 0.0), _mat))
			var deck_y: float = piece.scaffold_deck_y if piece != null else 1.80
			shape_root.add_child(_make_box_part(Vector3(cs, 0.14, 1.30), Vector3(0.0, deck_y - 0.07, 0.85), _mat))
			shape_root.add_child(_make_box_part(Vector3(0.54, deck_y, 0.08), Vector3(0.0, deck_y * 0.5, 1.49), _accent_mat))
			_add_edge_facing_indicator(shape_root, cs)
		_:
			shape_root.add_child(_make_box_part(Vector3(cs, h, edge_t), Vector3(0.0, h * 0.5, 0.0), _mat))
			_add_edge_facing_indicator(shape_root, cs)

	add_child(shape_root)
	_meshes[shape_key] = shape_root


func _make_box_part(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi


func _add_cell_footprint(parent_node: Node3D, cs: float) -> void:
	var span: float = cs * 0.96
	var bar_w: float = 0.055
	var bar_h: float = 0.02
	var half_s: float = span * 0.5 - bar_w * 0.5
	for sz: float in [-1.0, 1.0]:
		parent_node.add_child(_make_box_part(Vector3(span, bar_h, bar_w), Vector3(0.0, 0.015, sz * half_s), _accent_mat))
	for sx: float in [-1.0, 1.0]:
		parent_node.add_child(_make_box_part(Vector3(bar_w, bar_h, span - bar_w * 2.0), Vector3(sx * half_s, 0.015, 0.0), _accent_mat))


func _add_edge_facing_indicator(parent_node: Node3D, cs: float) -> void:
	parent_node.add_child(_make_box_part(Vector3(cs, 0.025, 0.06), Vector3(0.0, 0.015, 0.0), _accent_mat))
	parent_node.add_child(_make_box_part(Vector3(0.36, 0.025, 0.14), Vector3(0.0, 0.015, -0.32), _accent_mat))
	parent_node.add_child(_make_box_part(Vector3(0.16, 0.025, 0.10), Vector3(0.0, 0.015, -0.44), _accent_mat))
