class_name MutantArchetypeData
extends Resource

## Definición de arquetipo de mutado editable en el Inspector (común, tanque, etc.).

@export var archetype_id: StringName = &"common"
@export var display_name: String = "Mutado Común"
@export var entity_type: StringName = &"mutant_common"

@export_group("Salud y Movimiento")
@export var max_hp: float = 100.0
@export var walk_speed: float = 1.45
@export var chase_speed: float = 3.85
@export var crawl_speed_mult: float = 0.34

@export_group("Combate y Sentidos")
@export var attack_damage: float = 14.0
@export var attack_range: float = 1.75
@export var attack_cooldown: float = 1.15
@export var sight_range: float = 16.0
@export var proximity_sense_range: float = 4.0
@export var hearing_sensitivity: float = 1.0

@export_group("Estados y Resistencias")
@export var knockdown_duration: float = 1.75
@export var getup_duration: float = 0.85
@export_range(0.0, 1.0, 0.05) var knockdown_resistance: float = 0.0
@export_range(0.0, 1.0, 0.05) var dismember_resistance: float = 0.0
@export_range(0.0, 1.0, 0.05) var instant_kill_resistance: float = 0.0

@export_group("Comportamiento Táctico")
@export var can_flank: bool = true
@export var can_sidestep: bool = true
@export var can_vault: bool = true
## Altura máxima (m) de obstáculo escalable que cruza SOLO, sin ayuda de la horda (obstáculos medios).
@export var max_hop_height: float = 1.15
## Techo duro (m): un obstáculo más alto que esto no se supera nunca, ni siquiera con pila de mutados.
@export var max_climb_height: float = 2.1
## Mutado pesado: no se vuelca sobre los obstáculos. Rodea los cortos y pasa por encima, sin caerse, los largos
## (hasta `max_climb_height`). Requiere `can_vault = false` para no usar el vuelco.
@export var steps_over_obstacles: bool = false
## Distancia (m) a la que la sonda ve los obstáculos de frente. Los pesados miran más lejos para empezar a esquivar a tiempo.
@export var obstacle_lookahead: float = 1.55
## Peso de presión al apilarse contra barreras (el tanque pesa 3).
@export var pressure_weight: float = 1.0
## True si es inmune al derribo de 2 s al aterrizar tras cruzar un obstáculo/medio muro.
@export var immune_to_fall_knockdown: bool = false

@export_group("Física y Recompensa")
@export var body_radius: float = 0.36
@export var body_height: float = 1.75
@export var xp_reward: int = 30
@export var base_color: Color = Color(0.42, 0.50, 0.36, 1.0)

@export_group("Presentación y Variantes")
@export var clip_profile: StringName = &"common"
@export var visual_scale: float = 1.0
@export var variants: Array[MutantVariantData] = []

