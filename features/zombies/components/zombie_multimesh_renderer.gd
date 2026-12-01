class_name ZombieMultiMeshRenderer
extends Node3D

## Renderizado por lotes (MultiMeshInstance3D) para zombis a media distancia (SimLod.Tier.MID).
## Sin colisiones, sin AnimationPlayer y con colores por variante.

const MAX_COMMON_INSTANCES: int = 256
const MAX_TANK_INSTANCES: int = 48

var _common_mm_node: MultiMeshInstance3D
var _tank_mm_node: MultiMeshInstance3D
var _common_mm: MultiMesh
var _tank_mm: MultiMesh


func _ready() -> void:
	_common_mm = _create_multimesh(Vector3(0.56, 1.65, 0.38), MAX_COMMON_INSTANCES)
	_common_mm_node = MultiMeshInstance3D.new()
	_common_mm_node.name = "CommonMidBatch"
	_common_mm_node.multimesh = _common_mm
	add_child(_common_mm_node)

	_tank_mm = _create_multimesh(Vector3(0.92, 2.15, 0.60), MAX_TANK_INSTANCES)
	_tank_mm_node = MultiMeshInstance3D.new()
	_tank_mm_node.name = "TankMidBatch"
	_tank_mm_node.multimesh = _tank_mm
	add_child(_tank_mm_node)


func _create_multimesh(box_size: Vector3, max_count: int) -> MultiMesh:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mesh.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = max_count
	mm.visible_instance_count = 0
	mm.mesh = mesh
	return mm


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
		var col: Color = v.torso_color if v != null else Color(0.4, 0.48, 0.36, 1.0)
		var base_h: float = 2.15 if is_tank else 1.65

		var basis := Basis(Vector3.UP, rec.yaw)
		var y_pos: float = base_h * 0.5
		if rec.is_dismembered or rec.ai_state == ZombieStateMachine.AiState.KNOCKED_DOWN:
			basis = basis * Basis(Vector3.RIGHT, -1.25)
			y_pos = 0.30
		elif v != null:
			basis = basis.scaled(Vector3(v.scale_width, v.scale_height, v.scale_width))
			y_pos *= v.scale_height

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
