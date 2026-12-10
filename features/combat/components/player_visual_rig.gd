class_name PlayerVisualRig
extends HumanoidActorVisual3D

## Presentación 3D del superviviente activo (especialización de HumanoidActorVisual3D):
## - Usa el modelo `.glb` el modelo por defecto del catálogo con fallback al rig procedural.
## - Añade y controla el haz de linterna (`SpotLight3D`) anclado al pecho.

const SKELETAL_MODEL_PATH: String = GameDataCatalog.DEFAULT_CHARACTER_MODEL_PATH

var _flashlight: SpotLight3D


func _init() -> void:
	_model_path = SKELETAL_MODEL_PATH


func _on_rig_rebuilt() -> void:
	if _flashlight != null and is_instance_valid(_flashlight) and not _flashlight.is_queued_for_deletion():
		_flashlight.queue_free()
	_flashlight = _make_flashlight()
	var mount: Node3D = get_flashlight_mount()
	if mount != null:
		if not is_skeletal():
			_flashlight.position = Vector3(-0.22, 0.46, -0.18)
		mount.add_child(_flashlight)
	else:
		add_child(_flashlight)


func _make_flashlight() -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = Color(0.98, 0.94, 0.84, 1.0)
	light.light_energy = 1.65
	light.spot_range = 28.0
	light.spot_angle = 34.0
	light.spot_attenuation = 1.15
	light.shadow_enabled = false
	return light


func update_flashlight(flashlight_on: bool, is_aiming: bool, has_laser: bool) -> void:
	ensure_built()
	if _flashlight == null:
		return
	_flashlight.visible = flashlight_on
	_flashlight.light_energy = (2.8 if is_aiming else 1.95) if has_laser else (2.4 if is_aiming else 1.45)
	_flashlight.spot_range = 38.0 if has_laser else 28.0
	_flashlight.spot_angle = 28.0 if has_laser else 34.0
	_flashlight.light_color = Color(1.0, 0.96, 0.88, 1.0) if has_laser else Color(0.98, 0.94, 0.84, 1.0)
