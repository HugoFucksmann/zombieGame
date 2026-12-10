class_name MeleeSlashVfx
extends Node3D

## Estela breve en arco para golpes cuerpo a cuerpo: una media luna que se desvanece (más ancha al final del barrido).

const ARC_SEGMENTS: int = 14
const ARC_SPAN: float = 2.0  # radianes de barrido (~115°)

var _material: StandardMaterial3D
var _life: float = 0.0
var _max_life: float = 0.16


func _ready() -> void:
	add_to_group(EntityTags.GROUP_TRANSIENT_FX)


static func spawn(parent: Node, origin: Vector3, yaw: float, radius: float) -> void:
	if parent == null:
		return
	var vfx := MeleeSlashVfx.new()
	parent.add_child(vfx)
	vfx._setup(origin, yaw, radius)


func _setup(origin: Vector3, yaw: float, radius: float) -> void:
	global_position = origin
	rotation.y = yaw

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _build_arc(maxf(radius, 0.6) * 0.8)
	mesh_inst.position = Vector3(0.0, 1.05, 0.0)
	mesh_inst.rotation.z = -0.18
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.albedo_color = Color(0.9, 0.85, 0.75, 0.5)
	mesh_inst.material_override = _material
	add_child(mesh_inst)
	_life = _max_life


## Cinta curva alrededor del origen: transparente en el inicio del barrido y más visible al final.
static func _build_arc(radius: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i: int in ARC_SEGMENTS + 1:
		var t: float = float(i) / float(ARC_SEGMENTS)
		var angle: float = lerpf(-ARC_SPAN * 0.5, ARC_SPAN * 0.5, t)
		var width: float = lerpf(0.02, 0.16, t)
		var dir := Vector3(sin(angle), 0.0, -cos(angle))
		verts.append(dir * (radius - width))
		verts.append(dir * radius)
		var a: float = t * t
		colors.append(Color(1.0, 1.0, 1.0, 0.0))
		colors.append(Color(1.0, 1.0, 1.0, a))
		if i < ARC_SEGMENTS:
			var k: int = i * 2
			indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var t: float = clampf(_life / _max_life, 0.0, 1.0)
	_material.albedo_color.a = t * 0.85
