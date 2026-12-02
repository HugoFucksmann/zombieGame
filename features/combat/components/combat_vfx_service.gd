class_name CombatVfxService
extends Node

## Escucha eventos de combate para dibujar trazadores, fogonazos, tajos y estallidos de impacto/sangre.

var active_player_id: StringName = &""


func _ready() -> void:
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.shot_fired.connect(_on_shot_fired)
	EventBus.melee_attack_performed.connect(_on_melee_attack_performed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.dodge_performed.connect(_on_dodge_performed)
	EventBus.noise_emitted.connect(_on_noise_emitted)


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


func _on_noise_emitted(origin: Vector3, _radius: float, _source_id: StringName, noise_type: StringName) -> void:
	if noise_type != &"footstep":
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		CombatImpactVfx.spawn_dust_puff(scene_root, origin, 0.85)


func _on_shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, _damage: float) -> void:
	if shooter_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	if weapon_id != &"crossbow":
		CombatImpactVfx.spawn_muzzle_flash(scene_root, origin, direction)
	ShotTracer.spawn(scene_root, origin, origin + direction.normalized() * minf(max_range, 22.0), false)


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
