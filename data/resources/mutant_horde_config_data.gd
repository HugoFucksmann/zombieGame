class_name MutantHordeConfigData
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
@export var vault_crowd_radius: float = 2.35
## Duración total del vuelco sobre un obstáculo: choque, remonte, vuelco y caída.
@export var vault_duration: float = 1.05
## Espera pegado al obstáculo antes de volcarse solo (obstáculos medios); baja con la multitud detrás.
@export var hop_hesitation_sec: float = 0.30
## Alcance extra de los mutados ágiles (`agile_dodger`) al trepar solos.
@export var agile_climb_bonus: float = 0.45
## Espera pegado al obstáculo antes de trepar uno alto (los medios usan `hop_hesitation_sec`).
@export var climb_hold_sec: float = 0.55
## Un obstáculo alto alarga el vuelco hasta este múltiplo de `vault_duration`.
@export var climb_duration_scale_max: float = 1.4
## Caídas desde más de esta altura (m) siempre derriban y tardan más en levantarse.
@export var hard_fall_height: float = 1.3
## Mutados pesados (`steps_over_obstacles`): si un obstáculo se prolonga menos que esto (m) por algún lado, lo rodean.
@export var step_around_max_extent: float = 4.5
## Pasar por encima es más lento que el vuelco: multiplica `vault_duration`.
@export var step_over_duration_scale: float = 1.6
## Daño por cada metro de caída por encima de `hard_fall_height` (una caída muy alta puede matar).
@export var fall_damage_per_meter: float = 25.0
## Ruido (radio en m) del choque contra un obstáculo, según su `obstacle_kind`: alerta a otros mutados.
@export var barrier_noise_fence: float = 14.0
@export var barrier_noise_barricade: float = 11.0
@export var barrier_noise_vehicle: float = 9.0
@export var barrier_noise_default: float = 10.0
## Tiempo mínimo entre dos ruidos de choque (evita inundar el bus con una horda saltando).
@export var barrier_noise_cooldown: float = 0.5
@export_range(0.0, 1.0, 0.05) var vault_stumble_knockdown_chance: float = 0.85
@export var vault_stumble_duration: float = 1.15
@export var vault_cooldown_sec: float = 1.60
## Máximo de mutados atacando simultáneamente por cada celda de contacto de una barrera.
@export_range(1, 8, 1) var max_attackers_per_barrier_cell: int = 2
## Umbral base de presión (U_reja a altura 2.0 m). Para altura h: U(h) = U_reja * (h / 2)^2.
@export var pressure_threshold_fence_2m: float = 3.0
## Histéresis: la pila se deshace si la presión cae por debajo de esta fracción de U(h).
@export_range(0.1, 0.9, 0.05) var pressure_collapse_ratio: float = 0.5
@export_group("Pila física contra muros")
## Altura que suma cada cuerpo tumbado a la pila y altura máxima de la pila (sin contar el ancla).
@export var pile_body_height: float = 0.4
@export var pile_max_height: float = 2.8
## Alcance de los brazos del ancla por encima de su cabeza (m) y extra de alcance de los trepadores sobre la pila.
@export var pile_anchor_arm_reach: float = 0.5
@export var pile_climber_bonus: float = 0.6
## Ritmos (s): incorporar un mutado más a la pila y lanzar al siguiente trepador.
@export var pile_join_interval_sec: float = 0.45
@export var pile_climb_interval_sec: float = 0.9
## Sin nadie esperando ni trepando este tiempo (s), la pila se deshace.
@export var pile_dissolve_sec: float = 4.0
## Tiempo (s) que queda caído en el suelo un mutado tras completar el estado CROSSING.
@export var crossing_knockdown_sec: float = 2.0
## DPS de referencia usado para estimar el tiempo de rotura de cada arista en el mapa de rutas.
@export var ref_barrier_break_dps: float = 18.0

@export_group("Presupuesto de Rendimiento")
@export_range(1, 72, 1) var max_sensor_probes_per_frame: int = 18

@export_group("Población y Reciclaje por Chunks")
@export var chunk_population_enabled: bool = true
@export_range(16, 512, 8) var chunk_max_total_mutants: int = 220
@export_range(0, 24, 1) var chunk_base_mutant_count: int = 2
@export_range(0, 12, 1) var chunk_mutants_per_danger_tier: int = 2
@export_range(0.0, 0.5, 0.01) var chunk_tank_ratio_base: float = 0.02
@export_range(0.0, 0.1, 0.005) var chunk_tank_ratio_per_tier: float = 0.025
@export_range(0.0, 0.5, 0.01) var chunk_crawler_ratio_base: float = 0.06
@export_range(0.0, 0.1, 0.005) var chunk_crawler_ratio_per_tier: float = 0.025
@export_range(0.0, 0.5, 0.01) var chunk_long_ratio_base: float = 0.08
@export_range(0.0, 0.1, 0.005) var chunk_long_ratio_per_tier: float = 0.030
@export var chunk_respawn_hours: float = 12.0
@export var chunk_spawn_edge_margin_m: float = 4.0

@export_group("Percepción Ambiental (Clima y Día/Noche)")
@export var env_perception_enabled: bool = true
@export_range(0.2, 1.5, 0.02) var day_sight_mult: float = 1.0
@export_range(0.2, 1.5, 0.02) var twilight_sight_mult: float = 0.85
@export_range(0.2, 1.5, 0.02) var night_sight_mult: float = 0.62
@export_range(0.5, 1.6, 0.02) var night_hearing_mult: float = 1.18
@export_range(0.5, 1.6, 0.02) var twilight_hearing_mult: float = 1.06
@export_range(0.5, 1.6, 0.02) var heavy_fog_hearing_mult: float = 0.88
@export_range(0.0, 1.0, 0.05) var flashlight_darkness_negation: float = 0.75
@export_range(0.2, 1.0, 0.02) var min_env_sight_mult: float = 0.35

@export_group("Escalado Dinámico de Amenaza")
@export var threat_scaling_enabled: bool = true
@export var threat_day_half_life: float = 14.0
@export var threat_day_max_contrib: float = 1.45
@export_range(0.0, 1.0, 0.05) var threat_day_weight: float = 0.50
@export_range(0.0, 1.0, 0.05) var threat_level_weight: float = 0.50
@export var threat_hp_scale: float = 1.85
@export var threat_hp_exponent: float = 1.15
@export var threat_dmg_scale: float = 1.15
@export var threat_dmg_exponent: float = 1.05
@export var threat_spd_scale: float = 0.16
@export var threat_spd_max_mult: float = 1.28
@export var night_hp_mult: float = 1.12
@export var night_dmg_mult: float = 1.15
@export var night_spd_mult: float = 1.08
@export_range(0.0, 1.5, 0.05) var threat_special_ratio_boost: float = 0.55
