class_name BaseGhostPreview3D
extends Node3D

## Previsualización translúcida de colocación en grilla (celdas y bordes) durante el modo construcción.
## Muestra la silueta exacta de la pieza seleccionada en verde/cian si es válida o rojo si está bloqueada.

var _mat: StandardMaterial3D
var _meshes: Dictionary = {} # StringName -> MeshInstance3D
var _active_key: StringName = &""
var _valid_tint_state: int = -1


func _ready() -> void:
	visible = false
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.24, 0.85, 0.56, 0.36)
	_mat.emission_enabled = true
	_mat.emission = Color(0.14, 0.65, 0.42, 1.0)
	_mat.emission_energy_multiplier = 0.7
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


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
			(_meshes[k] as MeshInstance3D).visible = (k == shape_key)
		_active_key = shape_key

	var next_valid_state: int = 1 if is_valid else 0
	if _mat != null and _valid_tint_state != next_valid_state:
		_valid_tint_state = next_valid_state
		if is_valid:
			_mat.albedo_color = Color(0.24, 0.85, 0.56, 0.36)
			_mat.emission = Color(0.14, 0.65, 0.42, 1.0)
		else:
			_mat.albedo_color = Color(0.88, 0.24, 0.22, 0.40)
			_mat.emission = Color(0.75, 0.14, 0.12, 1.0)


func _resolve_shape_key(piece: BasePieceData) -> StringName:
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
	var mi := MeshInstance3D.new()
	mi.material_override = _mat

	match shape_key:
		&"pit":
			var pm := BoxMesh.new()
			pm.size = Vector3(cs * 0.94, 0.24, cs * 0.94)
			mi.mesh = pm
			mi.position = Vector3(0.0, 0.04, 0.0)
		&"fire_trap":
			var ftm := CylinderMesh.new()
			ftm.top_radius = cs * 0.38
			ftm.bottom_radius = cs * 0.44
			ftm.height = 0.26
			ftm.radial_segments = 12
			mi.mesh = ftm
			mi.position = Vector3(0.0, 0.13, 0.0)
		&"trap":
			var tm := BoxMesh.new()
			tm.size = Vector3(cs * 0.90, 0.34, cs * 0.90)
			mi.mesh = tm
			mi.position = Vector3(0.0, 0.17, 0.0)
		&"half_wall":
			var hwm := BoxMesh.new()
			hwm.size = Vector3(cs, h, edge_t)
			mi.mesh = hwm
			mi.position = Vector3(0.0, h * 0.5, 0.0)
		&"fence":
			var fm := BoxMesh.new()
			fm.size = Vector3(cs, h, 0.24)
			mi.mesh = fm
			mi.position = Vector3(0.0, h * 0.5, 0.0)
		&"door":
			var dm := BoxMesh.new()
			dm.size = Vector3(cs, h, edge_t)
			mi.mesh = dm
			mi.position = Vector3(0.0, h * 0.5, 0.0)
		&"high_wall":
			var wm_high := BoxMesh.new()
			wm_high.size = Vector3(cs, h, edge_t)
			mi.mesh = wm_high
			mi.position = Vector3(0.0, h * 0.5, 0.0)

			var deck_m := MeshInstance3D.new()
			var dbm := BoxMesh.new()
			dbm.size = Vector3(cs, 0.14, 1.30)
			deck_m.mesh = dbm
			var deck_y: float = piece.scaffold_deck_y if piece != null else 2.75
			deck_m.position = Vector3(0.0, deck_y - h * 0.5 - 0.07, 0.85)
			deck_m.material_override = _mat
			mi.add_child(deck_m)
		_:
			var wm := BoxMesh.new()
			wm.size = Vector3(cs, h, edge_t)
			mi.mesh = wm
			mi.position = Vector3(0.0, h * 0.5, 0.0)

	add_child(mi)
	_meshes[shape_key] = mi

