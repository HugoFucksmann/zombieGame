class_name ShotTracer
extends Node3D

## Trazador visual de disparos: un destello corto y cálido que viaja de la boca al impacto
## (no un haz que cruza toda la distancia) y una chispa al golpear algo.

## Grosor y largo pensados para la cámara alta (unos 30 px por metro a distancia de juego).
const MAX_LIFE: float = 0.11
const STREAK_LENGTH: float = 3.2  # largo del destello en metros
const MIN_DISTANCE: float = 0.4   # tramos más cortos no se dibujan
const THICKNESS: float = 0.055

var _material: StandardMaterial3D
var _streak: MeshInstance3D
var _streak_box: BoxMesh
var _spark: MeshInstance3D
var _start: Vector3 = Vector3.ZERO
var _end: Vector3 = Vector3.ZERO
var _dist: float = 0.0
var _life: float = 0.0
var _base_alpha: float = 0.6


func _ready() -> void:
	add_to_group(EntityTags.GROUP_TRANSIENT_FX)


static func spawn(parent: Node, start_pos: Vector3, end_pos: Vector3, hit: bool) -> ShotTracer:
	if parent == null or start_pos.distance_to(end_pos) < MIN_DISTANCE:
		return null
	var tracer := ShotTracer.new()
	parent.add_child(tracer)
	tracer._setup(start_pos, end_pos, hit)
	return tracer


func _setup(start_pos: Vector3, end_pos: Vector3, hit: bool) -> void:
	_start = start_pos
	_end = end_pos
	_dist = start_pos.distance_to(end_pos)
	_life = MAX_LIFE
	_base_alpha = 0.95 if hit else 0.6

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = Color(1.6, 1.15, 0.6, _base_alpha)

	_streak_box = BoxMesh.new()
	_streak = MeshInstance3D.new()
	_streak.mesh = _streak_box
	_streak.material_override = _material
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_streak)

	if hit:
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		_spark = MeshInstance3D.new()
		_spark.mesh = sphere
		_spark.material_override = _material
		_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spark.top_level = true
		_spark.visible = false
		add_child(_spark)

	var dir: Vector3 = (end_pos - start_pos).normalized()
	var up: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.99 else Vector3.UP
	global_position = start_pos
	look_at(end_pos, up)
	_update_streak(0.0)


func _update_streak(progress: float) -> void:
	var head: float = _dist * progress
	var tail: float = maxf(0.0, head - STREAK_LENGTH)
	var length: float = maxf(head - tail, 0.01)
	_streak_box.size = Vector3(THICKNESS, THICKNESS, length)
	_streak.position = Vector3(0.0, 0.0, -(tail + length * 0.5))
	if _spark != null:
		_spark.visible = progress >= 1.0
		_spark.global_position = _end


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var progress: float = clampf(1.0 - _life / MAX_LIFE, 0.0, 1.0) * 1.6
	_update_streak(minf(progress, 1.0))
	if progress > 1.0:
		_material.albedo_color.a = _base_alpha * clampf(1.0 - (progress - 1.0) / 0.6, 0.0, 1.0)
