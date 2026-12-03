class_name CombatVfxService
extends Node

## Escucha eventos de combate para dibujar trazadores, fogonazos, tajos y estallidos de impacto/sangre.

const TRANSIENT_FX_GROUP: StringName = &"combat_transient_fx"

var active_player_id: StringName = &""
var _last_muzzle_frame_by_shooter: Dictionary = {} # shooter_id -> int (physics frame)
var _pending_mid_tracers: Dictionary = {} # shooter_id -> {"tracer": ShotTracer, "origin": Vector3, "frame": int}


func _ready() -> void:
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.shot_fired.connect(_on_shot_fired)
	EventBus.shot_visual_requested.connect(_on_shot_visual_requested)
	EventBus.mid_shot_hit.connect(_on_mid_shot_hit)
	EventBus.melee_attack_performed.connect(_on_melee_attack_performed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.dodge_performed.connect(_on_dodge_performed)
	EventBus.noise_emitted.connect(_on_noise_emitted)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _on_world_state_reset() -> void:
	active_player_id = &""
	_last_muzzle_frame_by_shooter.clear()
	_pending_mid_tracers.clear()
	if is_inside_tree():
		for fx_node: Node in get_tree().get_nodes_in_group(TRANSIENT_FX_GROUP):
			if is_instance_valid(fx_node) and not fx_node.is_queued_for_deletion():
				fx_node.set_process(false)
				fx_node.set_physics_process(false)
				var fx_3d := fx_node as Node3D
				if fx_3d != null:
					fx_3d.visible = false
				fx_node.queue_free()


func _on_character_switched(new_active_id: StringName, _prev_id: StringName) -> void:
	active_player_id = new_active_id


func _on_dodge_performed(entity_id: StringName, _direction: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	for n: Node in get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER):
		var n3 := n as Node3D
		if n3 != null and n3.has_meta(EntityTags.META_ENTITY_ID) and n3.get_meta(EntityTags.META_ENTITY_ID) == entity_id:
			CombatImpactVfx.spawn_dust_puff(scene_root, n3.global_position, 1.45)
			return


func _on_noise_emitted(origin: Vector3, radius: float, _source_id: StringName, noise_type: StringName) -> void:
	if noise_type != &"footstep" or radius < 2.5:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		CombatImpactVfx.spawn_dust_puff(scene_root, origin, 0.85)


func _spawn_companion_muzzle_once(scene_root: Node, shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName) -> void:
	if weapon_id == &"crossbow":
		return
	var frame: int = Engine.get_physics_frames()
	if int(_last_muzzle_frame_by_shooter.get(shooter_id, -1)) == frame:
		return
	_last_muzzle_frame_by_shooter[shooter_id] = frame
	CombatImpactVfx.spawn_muzzle_flash(scene_root, origin, direction)


func _find_shooter_exclude_rids(shooter_id: StringName) -> Array[RID]:
	var rids: Array[RID] = []
	for n: Node in get_tree().get_nodes_in_group(EntityTags.GROUP_COMPANION):
		var co := n as CollisionObject3D
		if co != null and co.has_meta(EntityTags.META_ENTITY_ID) and co.get_meta(EntityTags.META_ENTITY_ID) == shooter_id:
			rids.append(co.get_rid())
			break
	return rids


func _on_shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float) -> void:
	if shooter_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	if weapon_id == &"crossbow":
		var excludes: Array[RID] = _find_shooter_exclude_rids(shooter_id)
		CrossbowBoltProjectile.spawn(scene_root, origin, direction, shooter_id, damage, max_range, excludes)
		return
	var frame: int = Engine.get_physics_frames()
	if _pending_mid_tracers.has(shooter_id):
		var pending: Dictionary = _pending_mid_tracers[shooter_id] as Dictionary
		var pending_tracer := pending.get("tracer", null) as ShotTracer
		if (
			int(pending.get("frame", -1)) == frame
			and (pending.get("origin", Vector3.INF) as Vector3).is_equal_approx(origin)
			and pending_tracer != null
			and is_instance_valid(pending_tracer)
		):
			return
	_spawn_companion_muzzle_once(scene_root, shooter_id, origin, direction, weapon_id)
	var end_pos: Vector3 = origin + direction.normalized() * minf(max_range, 48.0)
	var tracer: ShotTracer = ShotTracer.spawn(scene_root, origin, end_pos, false)
	if tracer != null:
		_pending_mid_tracers[shooter_id] = {
			"tracer": tracer,
			"origin": origin,
			"frame": frame,
		}


func _on_shot_visual_requested(shooter_id: StringName, origin: Vector3, end_pos: Vector3, hit_any: bool, weapon_id: StringName, show_muzzle: bool) -> void:
	if shooter_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	if show_muzzle:
		var dir: Vector3 = (end_pos - origin).normalized()
		_spawn_companion_muzzle_once(scene_root, shooter_id, origin, dir, weapon_id)
	var tracer: ShotTracer = ShotTracer.spawn(scene_root, origin, end_pos, hit_any)
	if tracer != null:
		_pending_mid_tracers[shooter_id] = {
			"tracer": tracer,
			"origin": origin,
			"frame": Engine.get_physics_frames(),
		}


func _on_mid_shot_hit(shooter_id: StringName, hit_pos: Vector3) -> void:
	if shooter_id == active_player_id or not _pending_mid_tracers.has(shooter_id):
		return
	var entry: Dictionary = _pending_mid_tracers[shooter_id]
	if int(entry.get("frame", -1)) != Engine.get_physics_frames():
		return
	var tracer := entry.get("tracer", null) as ShotTracer
	if tracer != null and is_instance_valid(tracer):
		tracer.update_beam(entry["origin"] as Vector3, hit_pos, true)
	_pending_mid_tracers.erase(shooter_id)


func _on_melee_attack_performed(attacker_id: StringName, origin: Vector3, direction: Vector3, _weapon_id: StringName) -> void:
	if attacker_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		var yaw: float = atan2(-direction.x, -direction.z)
		MeleeSlashVfx.spawn(scene_root, origin - Vector3(0.0, 1.0, 0.0), yaw, 2.0)


func _on_hit_confirmed(target_id: StringName, _amount: float, killed: bool, hit_pos: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var is_flesh: bool = not String(target_id).begins_with("dummy")
	CombatImpactVfx.spawn_hit_burst(scene_root, hit_pos, is_flesh, killed)


func _on_melee_outcome_triggered(_target_id: StringName, dismembered: bool, _knocked_down: bool, instant_kill: bool, hit_pos: Vector3) -> void:
	if not dismembered and not instant_kill:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		CombatImpactVfx.spawn_hit_burst(scene_root, hit_pos, true, true)
