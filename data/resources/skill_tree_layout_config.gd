class_name SkillTreeLayoutConfig
extends Resource

## Configuración geométrica y visual del lienzo radial del árbol compartido.
## Centraliza radios guía, brazos y encuadre de inicio para evitar constantes hardcodeadas en UI.

@export var ring_radii: Array[float] = [150.0, 810.0, 1230.0, 1670.0]
@export var hex_ring_radii: Array[float] = [150.0, 810.0]
@export var arm_count: int = 6
@export var arm_start_deg: float = -90.0
@export var arm_radius: float = 1690.0
@export var start_focus_height_ref: float = 1480.0
@export var start_focus_world_scale: float = 0.72
@export var min_label_zoom: float = 0.15
