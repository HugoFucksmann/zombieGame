class_name CombatTargetDummy
extends StaticBody3D

## Blanco de práctica reutilizable para probar melee, dispersión de escopeta y precisión.
## Usa HealthComponent y reaparece automáticamente tras caer.

@export var dummy_id: StringName = &"dummy_01"
@export var max_hp: float = 120.0
@export var respawn_delay: float = 2.5

var health_component: HealthComponent
var _body_mesh: MeshInstance3D
var _material: StandardMaterial3D
var _flash_timer: float = 0.0
var _respawn_timer: float = 0.0
var _base_color: Color = Color(0.55, 0.38, 0.28, 1.0)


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

	_body_mesh = MeshInstance3D.new()
	var cap_mesh := CapsuleMesh.new()
	cap_mesh.radius = 0.36
	cap_mesh.height = 1.72
	_body_mesh.mesh = cap_mesh
	_body_mesh.position = Vector3(0.0, 0.86, 0.0)

	_material = StandardMaterial3D.new()
	_material.albedo_color = _base_color
	_material.roughness = 0.88
	_body_mesh.material_override = _material
	add_child(_body_mesh)

	health_component = HealthComponent.new()
	health_component.entity_type = &"target_dummy"
	add_child(health_component)
	health_component.setup(dummy_id, max_hp)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0 and not health_component.logic.is_dead:
			_material.albedo_color = _base_color
	if _respawn_timer > 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			health_component.reset_full()
			visible = true
			collision_layer = 8
			_material.albedo_color = _base_color


func _on_health_changed(current_hp: float, p_max_hp: float) -> void:
	if current_hp < p_max_hp:
		_flash_timer = 0.14
		_material.albedo_color = Color(0.95, 0.28, 0.22, 1.0)


func _on_died(_source_id: StringName) -> void:
	visible = false
	collision_layer = 0
	_respawn_timer = respawn_delay
