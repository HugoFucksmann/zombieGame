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

@export_group("Mordida")
## Si puede agarrar y morder a su objetivo (si no, solo golpea).
@export var can_grab: bool = true
## Probabilidad de que un ataque que conecta sea un agarre con mordida en vez de un golpe.
@export_range(0.0, 1.0, 0.05) var grab_chance: float = 0.35
## Vida que quita por segundo mientras muerde, en mordiscos cada `bite_tick_sec`.
@export var bite_damage_per_sec: float = 8.0
@export var bite_tick_sec: float = 0.5
## Si nadie lo suelta, deja de morder tras este tiempo.
@export var grab_max_sec: float = 7.0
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
## Papel en una pila contra un muro demasiado alto (`MutantPileLogic`): cuerpo (se tumba y hace rampa), escalón
## (se planta contra el muro y vale `pile_brace_height` de pila), ancla (se agarra del borde y los demás trepan por
## él) o trepador (nunca se apila: es el primero en trepar).
@export_enum("Cuerpo", "Escalón", "Ancla", "Trepador") var pile_role: int = 0
## Altura de pila que aporta como escalón.
@export var pile_brace_height: float = 1.1
## True si es inmune al derribo de 2 s al aterrizar tras cruzar un obstáculo/medio muro.
@export var immune_to_fall_knockdown: bool = false

@export_group("Física y Recompensa")
@export var body_radius: float = 0.36
@export var body_height: float = 1.75
## Borde más alto (m) que sabe salvar con un enlace de traversal (vault/izado). 0 = no los usa.
@export var link_max_edge_height_m: float = 0.0
## Puede usar escaleras verticales.
@export var can_use_ladders: bool = false
## Caída controlada máxima (m) que se atreve a hacer por un enlace de caída. 0 = no se tira.
@export var max_drop_height_m: float = 0.0
@export var xp_reward: int = 30
@export var base_color: Color = Color(0.42, 0.50, 0.36, 1.0)

@export_group("Presentación y Variantes")
@export var clip_profile: StringName = &"common"
@export var visual_scale: float = 1.0
@export var variants: Array[MutantVariantData] = []



var _ability: TraversalAbility = null


## Capacidades de traversal derivadas de estos datos (se reconstruye si se editan los valores).
func traversal_ability() -> TraversalAbility:
	if _ability == null or _ability.max_edge_height_m != link_max_edge_height_m or _ability.can_ladder != can_use_ladders or _ability.max_drop_m != max_drop_height_m:
		_ability = TraversalAbility.make(link_max_edge_height_m, can_use_ladders, max_drop_height_m)
	return _ability
