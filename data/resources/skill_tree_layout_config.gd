class_name SkillTreeLayoutConfig
extends Resource

## Configuración geométrica y visual del lienzo radial del árbol compartido.
## Centraliza radios guía y encuadre de inicio para evitar constantes hardcodeadas en UI.

@export var ring_radii: Array[float] = [212.8, 603.8, 886.0, 1208.0, 1679.0]
@export var hex_ring_radii: Array[float] = [212.8, 603.8, 1208.0]
@export var arm_radius: float = 1742.3
@export var start_focus_height_ref: float = 1656.0

static var _default_instance: SkillTreeLayoutConfig


static func get_default() -> SkillTreeLayoutConfig:
	if _default_instance == null:
		_default_instance = SkillTreeLayoutConfig.new()
	return _default_instance
