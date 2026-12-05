class_name CombatVfxService
extends Node

## Escucha eventos de combate para dibujar trazadores, fogonazos, tajos y estallidos de impacto/sangre.

var active_player_id: StringName = &""
var _last_muzzle_frame_by_shooter: Dictionary = {} # shooter_id -> int (physics frame)
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData


func _ready() -> void:
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.shot_visual_requested.connect(_on_shot_visual_requested)
	EventBus.melee_attack_performed.connect(_on_melee_attack_performed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.noise_emitted.connect(_on_noise_emitted)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.character_switched.is_connected(_on_character_switched):
		EventBus.character_switched.disconnect(_on_character_switched)
	if EventBus.shot_visual_requested.is_connected(_on_shot_visual_requested):
		EventBus.shot_visual_requested.disconnect(_on_shot_visual_requested)
	if EventBus.melee_attack_performed.is_connected(_on_melee_attack_performed):
		EventBus.melee_attack_performed.disconnect(_on_melee_attack_performed)
	if EventBus.hit_confirmed.is_connected(_on_hit_confirmed):
		EventBus.hit_confirmed.disconnect(_on_hit_confirmed)
	if EventBus.melee_outcome_triggered.is_connected(_on_melee_outcome_triggered):
		EventBus.melee_outcome_triggered.disconnect(_on_melee_outcome_triggered)
	if EventBus.noise_emitted.is_connected(_on_noise_emitted):
		EventBus.noise_emitted.disconnect(_on_noise_emitted)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


func bind_player(player: PlayerCombatController) -> void:
	if player == null:
		return
	if not player.dodge_performed.is_connected(_on_dodge_performed):
		player.dodge_performed.connect(_on_dodge_performed)


func _on_world_state_reset() -> void:
	active_player_id = &""
	_last_muzzle_frame_by_shooter.clear()
	if is_inside_tree():
		for fx_node: Node in get_tree().get_nodes_in_group(EntityTags.GROUP_TRANSIENT_FX):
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
	var rw: RangedWeaponData = _ranged_catalog.get(weapon_id, null) as RangedWeaponData
	if rw != null and rw.uses_projectile:
		return
	var frame: int = Engine.get_physics_frames()
	if int(_last_muzzle_frame_by_shooter.get(shooter_id, -1)) == frame:
		return
	_last_muzzle_frame_by_shooter[shooter_id] = frame
	CombatImpactVfx.spawn_muzzle_flash(scene_root, origin, direction)


func _on_shot_visual_requested(shooter_id: StringName, origin: Vector3, end_pos: Vector3, hit_any: bool, weapon_id: StringName, show_muzzle: bool) -> void:
	if shooter_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	if show_muzzle:
		var dir: Vector3 = (end_pos - origin).normalized()
		_spawn_companion_muzzle_once(scene_root, shooter_id, origin, dir, weapon_id)
	ShotTracer.spawn(scene_root, origin, end_pos, hit_any)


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
