class_name MeleeSlashVfx
extends Node3D

## Efecto breve de barrido frontal para golpes cuerpo a cuerpo.

var _material: StandardMaterial3D
var _life: float = 0.0
var _max_life: float = 0.14


func _ready() -> void:
	add_to_group(CombatVfxService.TRANSIENT_FX_GROUP)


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
	var box := BoxMesh.new()
	box.size = Vector3(radius * 0.95, 0.025, 0.22)
	mesh_inst.mesh = box
	mesh_inst.position = Vector3(0.0, 1.12, -radius * 0.54)
	mesh_inst.rotation.z = -0.22

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(0.72, 0.74, 0.76, 0.45)
	mesh_inst.material_override = _material
	add_child(mesh_inst)
	_life = _max_life


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	rotation.y += delta * 6.5
	if _material != null:
		_material.albedo_color.a = clampf(_life / _max_life, 0.0, 1.0) * 0.78
