class_name ShotTracer
extends Node3D

## Trazador visual breve para disparos e impactos de arma de fuego.

var _material: StandardMaterial3D
var _beam_mesh: MeshInstance3D
var _beam_box: BoxMesh
var _spark_mesh: MeshInstance3D
var _life: float = 0.0
var _max_life: float = 0.075


func _ready() -> void:
	add_to_group(CombatVfxService.TRANSIENT_FX_GROUP)


static func spawn(parent: Node, start_pos: Vector3, end_pos: Vector3, hit: bool) -> ShotTracer:
	if parent == null:
		return null
	var tracer := ShotTracer.new()
	parent.add_child(tracer)
	tracer._setup(start_pos, end_pos, hit)
	return tracer


func _setup(start_pos: Vector3, end_pos: Vector3, hit: bool) -> void:
	_beam_mesh = MeshInstance3D.new()
	_beam_box = BoxMesh.new()
	_beam_mesh.mesh = _beam_box

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mesh.material_override = _material
	add_child(_beam_mesh)

	_spark_mesh = MeshInstance3D.new()
	var spark_sphere := SphereMesh.new()
	spark_sphere.radius = 0.055
	spark_sphere.height = 0.11
	_spark_mesh.mesh = spark_sphere
	_spark_mesh.material_override = _material
	add_child(_spark_mesh)

	_life = _max_life
	update_beam(start_pos, end_pos, hit)


func update_beam(start_pos: Vector3, end_pos: Vector3, hit: bool) -> void:
	var dist: float = start_pos.distance_to(end_pos)
	if dist < 0.05:
		queue_free()
		return
	if _beam_box != null:
		_beam_box.size = Vector3(0.012, 0.012, dist)
	if _material != null:
		_material.albedo_color = Color(0.95, 0.68, 0.34, 0.58) if hit else Color(0.78, 0.78, 0.72, 0.35)
	if _spark_mesh != null:
		_spark_mesh.visible = hit
		_spark_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
	global_position = (start_pos + end_pos) * 0.5
	var dir: Vector3 = (end_pos - start_pos).normalized()
	var up: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.99 else Vector3.UP
	look_at(end_pos, up)


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _material != null:
		_material.albedo_color.a = clampf(_life / _max_life, 0.0, 1.0)
