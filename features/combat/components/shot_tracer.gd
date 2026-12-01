class_name ShotTracer
extends Node3D

## Trazador visual breve para disparos e impactos de arma de fuego.

var _material: StandardMaterial3D
var _life: float = 0.0
var _max_life: float = 0.075


static func spawn(parent: Node, start_pos: Vector3, end_pos: Vector3, hit: bool) -> void:
	if parent == null:
		return
	var tracer := ShotTracer.new()
	parent.add_child(tracer)
	tracer._setup(start_pos, end_pos, hit)


func _setup(start_pos: Vector3, end_pos: Vector3, hit: bool) -> void:
	var dist: float = start_pos.distance_to(end_pos)
	if dist < 0.05:
		queue_free()
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.012, dist)
	mesh_inst.mesh = box

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(0.95, 0.68, 0.34, 0.58) if hit else Color(0.78, 0.78, 0.72, 0.35)
	mesh_inst.material_override = _material
	add_child(mesh_inst)

	if hit:
		var spark := MeshInstance3D.new()
		var spark_sphere := SphereMesh.new()
		spark_sphere.radius = 0.055
		spark_sphere.height = 0.11
		spark.mesh = spark_sphere
		spark.material_override = _material
		spark.position = Vector3(0.0, 0.0, -dist * 0.5)
		add_child(spark)

	global_position = (start_pos + end_pos) * 0.5
	look_at(end_pos, Vector3.UP)
	_life = _max_life


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _material != null:
		_material.albedo_color.a = clampf(_life / _max_life, 0.0, 1.0)
