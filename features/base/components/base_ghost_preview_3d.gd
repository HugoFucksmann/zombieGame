class_name BaseGhostPreview3D
extends Node3D

## Previsualización translúcida de colocación en grilla (celdas y bordes) durante el modo construcción.
## Muestra la silueta exacta de la pieza seleccionada en verde/cian si es válida o rojo si está bloqueada.

var _mat: StandardMaterial3D
var _meshes: Dictionary = {} # StringName -> MeshInstance3D
var _active_key: StringName = &""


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
	_ensure_shape_mesh(shape_key, piece, config)
	for k: Variant in _meshes.keys():
		(_meshes[k] as MeshInstance3D).visible = (k == shape_key)
	_active_key = shape_key

	if _mat != null:
		if is_valid:
			_mat.albedo_color = Color(0.24, 0.85, 0.56, 0.36)
			_mat.emission = Color(0.14, 0.65, 0.42, 1.0)
		else:
			_mat.albedo_color = Color(0.88, 0.24, 0.22, 0.40)
			_mat.emission = Color(0.75, 0.14, 0.12, 1.0)


func _resolve_shape_key(piece: BasePieceData) -> StringName:
	if piece.is_ramp:
		return &"ramp"
	if piece.is_trap:
		return &"trap"
	if piece.is_door:
		return &"door"
	if piece.is_fence:
		return &"fence"
	if piece.is_half_wall:
		return &"half_wall"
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
		&"ramp":
			var hw: float = cs * 0.5
			var hd: float = cs * 0.5
			var v_bsl := Vector3(-hw, 0.0, hd)
			var v_bsr := Vector3(hw, 0.0, hd)
			var v_bnl := Vector3(-hw, 0.0, -hd)
			var v_bnr := Vector3(hw, 0.0, -hd)
			var v_tnl := Vector3(-hw, lh, -hd)
			var v_tnr := Vector3(hw, lh, -hd)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			BaseStructure3D._add_quad(st, v_bsl, v_bsr, v_tnr, v_tnl)
			BaseStructure3D._add_quad(st, v_bnr, v_bnl, v_tnl, v_tnr)
			BaseStructure3D._add_quad(st, v_bnl, v_bnr, v_bsr, v_bsl)
			BaseStructure3D._add_tri(st, v_bsl, v_tnl, v_bnl)
			BaseStructure3D._add_tri(st, v_bsr, v_bnr, v_tnr)
			st.generate_normals()
			mi.mesh = st.commit()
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
		_:
			var wm := BoxMesh.new()
			wm.size = Vector3(cs, h, edge_t)
			mi.mesh = wm
			mi.position = Vector3(0.0, h * 0.5, 0.0)

	add_child(mi)
	_meshes[shape_key] = mi
