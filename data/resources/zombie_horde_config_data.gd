class_name ZombieHordeConfigData
extends Resource

## Parámetros globales de IA táctica, separación espacial, evasión y salto de barricadas.
## Editable en el Inspector sin modificar lógica de simulación.

@export_group("Separación Espacial")
@export var grid_cell_size: float = 2.2
@export var separation_radius: float = 1.35
@export var near_separation_weight: float = 2.6
@export var mid_separation_weight: float = 1.35
@export var mid_separation_max_speed_mult: float = 0.75

@export_group("Roles y Rodeo Multi-Objetivo")
@export_range(0.0, 1.0, 0.05) var front_ratio: float = 0.30
@export_range(0.0, 1.0, 0.05) var flank_ratio: float = 0.45
@export_range(0.0, 1.0, 0.05) var encircle_ratio: float = 0.25
@export var flank_angle_deg: float = 78.0
@export var encircle_angle_deg: float = 148.0
@export var flank_orbit_max_offset: float = 4.6
@export var encircle_orbit_max_offset: float = 5.8
@export var close_collapse_distance: float = 2.8

@export_group("Evasión de Obstáculos y Atasco")
@export var avoid_commit_duration: float = 0.68
@export var avoid_steer_weight: float = 1.65
@export var stuck_timeout_sec: float = 1.10
@export var stuck_min_progress: float = 0.35
@export var stuck_escape_duration: float = 0.90

@export_group("Paso Lateral (Ágiles)")
@export_range(0.0, 1.0, 0.05) var agile_dodger_ratio: float = 0.32
@export var sidestep_duration: float = 0.36
@export var sidestep_cooldown: float = 2.60
@export var sidestep_trigger_min_dist: float = 2.8
@export var sidestep_trigger_max_dist: float = 9.5
@export var sidestep_speed_mult: float = 1.18
@export var sidestep_lateral_weight: float = 0.88

@export_group("Barricadas Salteables y Presión")
@export_range(1, 12, 1) var vault_crowd_threshold: int = 3
@export var vault_crowd_radius: float = 2.35
@export var vault_pressure_hold_sec: float = 0.35
## Duración total del vuelco sobre un obstáculo: choque, remonte, vuelco y caída.
@export var vault_duration: float = 1.05
@export var vault_arc_height: float = 0.55 # Legado: el vuelco de zombis ya no usa arco balístico
## Espera pegado al obstáculo antes de volcarse solo (obstáculos medios); baja con la multitud detrás.
@export var hop_hesitation_sec: float = 0.30
@export_range(0.0, 1.0, 0.05) var vault_stumble_knockdown_chance: float = 0.85
@export var vault_stumble_duration: float = 1.15
@export var vault_cooldown_sec: float = 1.60

@export_group("Presupuesto de Rendimiento")
@export_range(1, 72, 1) var max_sensor_probes_per_frame: int = 18
@export var ai_budget_ms_target: float = 2.0
