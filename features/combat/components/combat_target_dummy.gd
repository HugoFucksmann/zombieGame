class_name CombatTargetDummy
extends StaticBody3D

## Blanco de práctica reutilizable para probar melee (desmembrar, derribar, muerte instantánea) y armas a distancia.

@export var dummy_id: StringName = &"dummy_01"
@export var max_hp: float = 140.0
@export var respawn_delay: float = 2.5

var health_component: HealthComponent
var _visual_pivot: Node3D
var _body_mesh: MeshInstance3D
var _arm_mesh: MeshInstance3D
var _material: StandardMaterial3D
var _flash_timer: float = 0.0
var _knockdown_timer: float = 0.0
var _respawn_timer: float = 0.0
var _base_color: Color = Color(0.55, 0.38, 0.28, 1.0)
var _last_melee_attacker_id: StringName = &""
var _bound_events: Array[Array] = []


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_visual_pivot = Node3D.new()
	add_child(_visual_pivot)

	_material = StandardMaterial3D.new()
	_material.albedo_color = _base_color
	_material.roughness = 0.88

	_body_mesh = MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.36
	cap_mesh.height = 1.72
	_body_mesh.mesh = cap_mesh
	_body_mesh.position = Vector3(0.0, 0.86, 0.0)
	_body_mesh.material_override = _material
	_visual_pivot.add_child(_body_mesh)

	_arm_mesh = MeshInstance3D.new()
	var arm_box := BoxMesh.new()
	arm_box.size = Vector3(0.16, 0.55, 0.16)
	_arm_mesh.mesh = arm_box
	_arm_mesh.position = Vector3(0.42, 1.15, 0.0)
	_arm_mesh.material_override = _material
	_visual_pivot.add_child(_arm_mesh)

	health_component = HealthComponent.new()
	health_component.entity_id = dummy_id
	health_component.max_hp = max_hp
	health_component.entity_type = EntityTags.TYPE_TARGET_DUMMY
	add_child(health_component)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	_bound_events = CombatEventBinder.bind([
		[EventBus.melee_attack_performed, _on_melee_attack_performed],
		[EventBus.melee_outcome_triggered, _on_melee_outcome],
	])


func _exit_tree() -> void:
	CombatEventBinder.unbind(_bound_events)
	_bound_events.clear()


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0 and not health_component.logic.is_dead:
			_material.albedo_color = _base_color

	if _knockdown_timer > 0.0:
		_knockdown_timer -= delta
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -1.35, 16.0, delta)
	else:
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, 0.0, 10.0, delta)

	if _respawn_timer > 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			health_component.reset_full()
			visible = true
			collision_layer = 8
			_arm_mesh.visible = true
			_knockdown_timer = 0.0
			_visual_pivot.rotation.x = 0.0
			_material.albedo_color = _base_color


func _on_melee_attack_performed(attacker_id: StringName, _origin: Vector3, _direction: Vector3, _weapon_id: StringName) -> void:
	_last_melee_attacker_id = attacker_id


func _on_melee_outcome(target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_pos: Vector3) -> void:
	if target_id != dummy_id or health_component == null or health_component.logic.is_dead:
		return
	if instant_kill:
		health_component.logic.apply_damage(99999.0, &"melee_instakill", true)
		EventBus.melee_outcome_confirmed.emit(_last_melee_attacker_id, dummy_id, dismembered, false, true, hit_pos)
		return
	var applied_dism: bool = dismembered and _arm_mesh.visible
	if applied_dism:
		_arm_mesh.visible = false
	if knocked_down:
		_knockdown_timer = 1.4
	if applied_dism or knocked_down:
		EventBus.melee_outcome_confirmed.emit(_last_melee_attacker_id, dummy_id, applied_dism, knocked_down, false, hit_pos)


func _on_health_changed(current_hp: float, p_max_hp: float) -> void:
	if current_hp < p_max_hp:
		_flash_timer = 0.14
		_material.albedo_color = Color(0.95, 0.28, 0.22, 1.0)


func _on_died(_source_id: StringName) -> void:
	visible = false
	collision_layer = 0
	_respawn_timer = respawn_delay
