class_name SkillTreeLayoutConfig
extends Resource

## Configuración geométrica y visual del lienzo radial del árbol compartido.
## Centraliza radios guía, brazos y encuadre de inicio para evitar constantes hardcodeadas en UI.

@export var ring_radii: Array[float] = [185.0, 415.0, 525.0, 650.0, 795.0, 895.0, 958.0, 1072.0, 1255.0, 1425.0]
@export var hex_ring_radii: Array[float] = [185.0, 525.0, 1072.0]
@export var arm_count: int = 6
@export var arm_start_deg: float = -90.0
@export var arm_radius: float = 1465.0
@export var start_focus_height_ref: float = 1440.0
@export var start_focus_world_scale: float = 0.64
@export var min_label_zoom: float = 0.14

static var _default_instance: SkillTreeLayoutConfig


static func get_default() -> SkillTreeLayoutConfig:
	if _default_instance == null:
		_default_instance = SkillTreeLayoutConfig.new()
	return _default_instance


func get_outer_hex_radius() -> float:
	return float(hex_ring_radii[hex_ring_radii.size() - 1]) if not hex_ring_radii.is_empty() else arm_radius
