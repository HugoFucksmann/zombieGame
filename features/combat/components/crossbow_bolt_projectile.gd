class_name CrossbowBoltProjectile
extends Node3D

## Virote físico de ballesta/arco con caída balística leve y detección continua por raycast.

var shooter_id: StringName = &""
var damage: float = 78.0
var speed: float = 68.0
var gravity: float = 3.4
var max_range: float = 90.0
var exclude_rids: Array[RID] = []

var _velocity: Vector3 = Vector3.ZERO
var _traveled: float = 0.0
var _stuck: bool = false
var _life_timer: float = 1.6


static func spawn(
	parent: Node,
	origin: Vector3,
	direction: Vector3,
	p_shooter_id: StringName,
	p_damage: float,
	p_max_range: float,
	p_exclude: Array[RID] = []
) -> CrossbowBoltProjectile:
	if parent == null:
		return null
	var bolt := CrossbowBoltProjectile.new()
	bolt.shooter_id = p_shooter_id
	bolt.damage = p_damage
	bolt.max_range = p_max_range
	bolt.exclude_rids = p_exclude
	bolt._velocity = direction.normalized() * bolt.speed
	parent.add_child(bolt)
	bolt.global_position = origin
	bolt.look_at(origin + direction.normalized(), Vector3.UP)
	return bolt


func _ready() -> void:
	var shaft := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.03, 0.45)
	shaft.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.72, 0.34, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.35, 0.12, 1.0)
	shaft.material_override = mat
	add_child(shaft)


func _physics_process(delta: float) -> void:
	_life_timer -= delta
	if _life_timer <= 0.0:
		queue_free()
		return
	if _stuck:
		return

	_velocity.y -= gravity * delta
	var prev_pos: Vector3 = global_position
	var step_vec: Vector3 = _velocity * delta
	var next_pos: Vector3 = prev_pos + step_vec

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
	q.exclude = exclude_rids
	q.collision_mask = 1 | 4 | 8
	var hit: Dictionary = space_state.intersect_ray(q)

	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		global_position = hit_pos
		_stuck = true
		_life_timer = 0.75
		var collider: Object = hit["collider"]
		if collider != null and collider.has_meta(EntityTags.META_ENTITY_ID):
			var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
			EventBus.damage_requested.emit(target_id, damage, shooter_id, hit_pos, false)
		return

	global_position = next_pos
	if _velocity.length_squared() > 0.1:
		look_at(next_pos + _velocity.normalized(), Vector3.UP)
	_traveled += step_vec.length()
	if _traveled >= max_range:
		queue_free()
