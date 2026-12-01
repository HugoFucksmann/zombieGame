class_name ZombieMultiMeshRenderer
extends Node3D

## Renderizado por lotes (MultiMeshInstance3D) para zombis a media distancia (SimLod.Tier.MID).
## Usa una silueta humanoide combinada en un solo ArrayMesh para evitar rectángulos planos en la niebla.

const MAX_COMMON_INSTANCES: int = 256
const MAX_TANK_INSTANCES: int = 48

var _common_mm_node: MultiMeshInstance3D
var _tank_mm_node: MultiMeshInstance3D
var _common_mm: MultiMesh
var _tank_mm: MultiMesh


func _ready() -> void:
	_common_mm = _create_multimesh(false, MAX_COMMON_INSTANCES)
	_common_mm_node = MultiMeshInstance3D.new()
	_common_mm_node.name = "CommonMidBatch"
	_common_mm_node.multimesh = _common_mm
	add_child(_common_mm_node)

	_tank_mm = _create_multimesh(true, MAX_TANK_INSTANCES)
	_tank_mm_node = MultiMeshInstance3D.new()
	_tank_mm_node.name = "TankMidBatch"
	_tank_mm_node.multimesh = _tank_mm
	add_child(_tank_mm_node)


func _create_multimesh(is_tank: bool, max_count: int) -> MultiMesh:
	var mesh: ArrayMesh = _build_silhouette_mesh(is_tank)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mesh.surface_set_material(0, mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = max_count
	mm.visible_instance_count = 0
	mm.mesh = mesh
	return mm


func _build_silhouette_mesh(is_tank: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var w: float = 1.38 if is_tank else 1.0
	var h: float = 1.22 if is_tank else 1.0
	# Piernas, torso, cabeza inclinada y brazos hacia adelante (origen en pies y=0)
	_append_box(st, Vector3(0.17 * w, 0.72 * h, 0.19 * w), Vector3(-0.14 * w, 0.36 * h, 0.0))
	_append_box(st, Vector3(0.17 * w, 0.72 * h, 0.19 * w), Vector3(0.14 * w, 0.36 * h, 0.0))
	_append_box(st, Vector3(0.48 * w, 0.68 * h, 0.28 * w), Vector3(0.0, 1.06 * h, 0.0))
	_append_box(st, Vector3(0.30 * w, 0.32 * h, 0.30 * w), Vector3(0.0, 1.56 * h, -0.06 * w))
	_append_box(st, Vector3(0.13 * w, 0.14 * h, 0.48 * w), Vector3(-0.32 * w, 1.22 * h, -0.22 * w))
	_append_box(st, Vector3(0.13 * w, 0.14 * h, 0.48 * w), Vector3(0.32 * w, 1.22 * h, -0.22 * w))
	if is_tank:
		_append_box(st, Vector3(0.24 * w, 0.24 * h, 0.32 * w), Vector3(-0.36 * w, 1.36 * h, 0.0))
		_append_box(st, Vector3(0.24 * w, 0.24 * h, 0.32 * w), Vector3(0.36 * w, 1.36 * h, 0.0))

	st.generate_normals()
	return st.commit()


func _append_box(st: SurfaceTool, size_vec: Vector3, center: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = size_vec
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, center))


func update_batches(records: Dictionary, variants: Array[ZombieVariantData]) -> void:
	if _common_mm == null or _tank_mm == null:
		return

	var common_idx: int = 0
	var tank_idx: int = 0

	for rec: ZombieRecord in records.values():
		if rec.is_dead or rec.lod_tier != SimLod.Tier.MID:
			continue

		var is_tank: bool = (rec.archetype_id == &"tank")
		var v_idx: int = posmod(rec.variant_index, variants.size()) if not variants.is_empty() else 0
		var v: ZombieVariantData = variants[v_idx] if not variants.is_empty() else null
		var col: Color = (v.torso_color.darkened(0.25)) if v != null else Color(0.28, 0.32, 0.26, 1.0)

		var basis := Basis(Vector3.UP, rec.yaw)
		var y_pos: float = 0.0
		if rec.is_dismembered or rec.ai_state == ZombieStateMachine.AiState.KNOCKED_DOWN:
			basis = basis * Basis(Vector3.RIGHT, -1.25)
			y_pos = 0.22
		elif v != null:
			basis = basis.scaled(Vector3(v.scale_width, v.scale_height, v.scale_width))

		var xform := Transform3D(basis, rec.position + Vector3(0.0, y_pos, 0.0))

		if is_tank and tank_idx < MAX_TANK_INSTANCES:
			_tank_mm.set_instance_transform(tank_idx, xform)
			_tank_mm.set_instance_color(tank_idx, col)
			tank_idx += 1
		elif not is_tank and common_idx < MAX_COMMON_INSTANCES:
			_common_mm.set_instance_transform(common_idx, xform)
			_common_mm.set_instance_color(common_idx, col)
			common_idx += 1

	_common_mm.visible_instance_count = common_idx
	_tank_mm.visible_instance_count = tank_idx
