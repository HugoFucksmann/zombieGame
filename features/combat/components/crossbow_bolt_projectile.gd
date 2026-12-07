class_name CrossbowBoltProjectile
extends Node3D

## Virote físico de ballesta/arco con caída balística leve, perforación opcional y detección continua por raycast.

var shooter_id: StringName = &""
var weapon_id: StringName = &""
var damage: float = 78.0
var speed: float = CombatBallisticsUtils.CROSSBOW_BOLT_SPEED
var gravity: float = CombatBallisticsUtils.CROSSBOW_BOLT_GRAVITY
var max_range: float = 90.0
var pierce_count: int = 0
var close_range_damage_mult: float = 0.0
var point_blank_damage_mult: float = 0.0
var exclude_rids: Array[RID] = []

var _velocity: Vector3 = Vector3.ZERO
var _traveled: float = 0.0
var _stuck: bool = false
var _hits_remaining: int = 1
var _life_timer: float = CombatBallisticsUtils.CROSSBOW_BOLT_MAX_LIFE
var _mid_hit_count: int = 0
var _mid_hit_pos: Vector3 = Vector3.ZERO
var _bound_events: Array[Array] = []


static func spawn(
	parent: Node,
	origin: Vector3,
	direction: Vector3,
	p_shooter_id: StringName,
	p_damage: float,
	p_max_range: float,
	p_exclude: Array[RID] = [],
	p_pierce_count: int = 0,
	p_weapon_id: StringName = &"",
	p_close_range_damage_mult: float = 0.0,
	p_point_blank_damage_mult: float = 0.0
) -> CrossbowBoltProjectile:
	if parent == null:
		return null
	var bolt := CrossbowBoltProjectile.new()
	bolt.shooter_id = p_shooter_id
	bolt.weapon_id = p_weapon_id
	bolt.damage = p_damage
	bolt.max_range = p_max_range
	bolt.pierce_count = maxi(0, p_pierce_count)
	bolt.close_range_damage_mult = maxf(0.0, p_close_range_damage_mult)
	bolt.point_blank_damage_mult = maxf(0.0, p_point_blank_damage_mult)
	bolt._hits_remaining = 1 + bolt.pierce_count
	bolt.exclude_rids = p_exclude.duplicate()
	bolt._velocity = direction.normalized() * bolt.speed
	parent.add_child(bolt)
	bolt.global_position = origin
	bolt.look_at(origin + direction.normalized(), Vector3.UP)
	return bolt


func _ready() -> void:
	add_to_group(EntityTags.GROUP_TRANSIENT_FX)
	_bound_events = CombatEventBinder.bind([
		[EventBus.projectile_mid_hit, _on_projectile_mid_hit],
	])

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


func _exit_tree() -> void:
	CombatEventBinder.unbind(_bound_events)
	_bound_events.clear()


func _on_projectile_mid_hit(projectile_id: int, hit_pos: Vector3) -> void:
	if projectile_id != get_instance_id():
		return
	_mid_hit_count += 1
	_mid_hit_pos = hit_pos


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_life_timer -= delta
	if _life_timer <= 0.0:
		queue_free()
		return
	if _stuck:
		return

	_velocity.y -= gravity * delta
	var prev_pos: Vector3 = global_position
	var step_vec: Vector3 = _velocity * delta
	var step_len: float = step_vec.length()
	var next_pos: Vector3 = prev_pos + step_vec
	var dir_n: Vector3 = step_vec / step_len if step_len > 0.00001 else Vector3.FORWARD

	var cur_pos: Vector3 = prev_pos
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var substeps: int = 0

	while _hits_remaining > 0 and substeps < 8:
		substeps += 1
		var hit: Dictionary = ObstacleProbeUtils.cast_ray(
			space_state, cur_pos, next_pos, exclude_rids, CombatBallisticsUtils.HITSCAN_COLLISION_MASK
		)

		var hit_any: bool = not hit.is_empty()
		var hit_entity: bool = false
		var seg_end: Vector3 = next_pos
		if hit_any:
			seg_end = hit["position"]
			var collider: Object = hit["collider"]
			var is_base_struct: bool = (collider is Node) and (collider as Node).is_in_group(EntityTags.GROUP_BASE_STRUCTURE)
			if collider != null and not is_base_struct and collider.has_meta(EntityTags.META_ENTITY_ID):
				hit_entity = true

		_mid_hit_count = 0
		_mid_hit_pos = Vector3.ZERO
		EventBus.projectile_segment_stepped.emit(
			get_instance_id(), shooter_id, cur_pos, seg_end, damage, weapon_id, _hits_remaining
		)
		if _mid_hit_count > 0:
			_hits_remaining -= _mid_hit_count
			if _hits_remaining <= 0:
				global_position = _mid_hit_pos
				_stuck = true
				set_physics_process(false)
				queue_free()
				return

		if not hit_any:
			break

		if not hit_entity:
			global_position = seg_end
			_stuck = true
			_life_timer = CombatBallisticsUtils.CROSSBOW_BOLT_STICK_LIFE
			return

		var collider_ent: Object = hit["collider"]
		var target_id: StringName = collider_ent.get_meta(EntityTags.META_ENTITY_ID)
		if target_id != shooter_id:
			var hit_dist: float = _traveled + prev_pos.distance_to(seg_end)
			var applied_dmg: float = damage * CombatBallisticsUtils.compute_distance_damage_mult(
				hit_dist, close_range_damage_mult, point_blank_damage_mult
			)
			EventBus.damage_requested.emit(target_id, applied_dmg, shooter_id, seg_end, false, weapon_id)
			_hits_remaining -= 1

		var hit_rid_var: Variant = hit.get("rid", null)
		if hit_rid_var is RID:
			var hit_rid: RID = hit_rid_var as RID
			if not exclude_rids.has(hit_rid):
				exclude_rids.append(hit_rid)
		elif collider_ent is CollisionObject3D:
			var co_rid: RID = (collider_ent as CollisionObject3D).get_rid()
			if not exclude_rids.has(co_rid):
				exclude_rids.append(co_rid)

		if _hits_remaining <= 0:
			global_position = seg_end
			_stuck = true
			_life_timer = CombatBallisticsUtils.CROSSBOW_BOLT_STICK_LIFE
			return

		cur_pos = seg_end + dir_n * 0.08
		if (cur_pos - prev_pos).dot(dir_n) >= step_len - 0.0001:
			break

	global_position = next_pos
	if _velocity.length_squared() > 0.1:
		look_at(next_pos + _velocity.normalized(), Vector3.UP)
	_traveled += step_len
	if _traveled >= max_range:
		queue_free()
