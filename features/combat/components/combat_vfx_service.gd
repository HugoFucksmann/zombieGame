class_name CombatVfxService
extends Node

## Escucha eventos de combate de acompañantes u otros actores para dibujar trazadores y tajos VFX sin acoplamiento.

var active_player_id: StringName = &""


func _ready() -> void:
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.shot_fired.connect(_on_shot_fired)
	EventBus.melee_attack_performed.connect(_on_melee_attack_performed)


func _on_character_switched(new_active_id: StringName, _prev_id: StringName) -> void:
	active_player_id = new_active_id


func _on_shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, _weapon_id: StringName, max_range: float, _damage: float) -> void:
	if shooter_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		ShotTracer.spawn(scene_root, origin, origin + direction.normalized() * minf(max_range, 22.0), false)


func _on_melee_attack_performed(attacker_id: StringName, origin: Vector3, direction: Vector3, _weapon_id: StringName) -> void:
	if attacker_id == active_player_id:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		var yaw: float = atan2(-direction.x, -direction.z)
		MeleeSlashVfx.spawn(scene_root, origin - Vector3(0.0, 1.0, 0.0), yaw, 2.0)
