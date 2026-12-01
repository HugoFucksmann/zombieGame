class_name SkillNodeData
extends Resource

## Nodo del árbol de habilidades por clase estilo Diablo 2 (puntos fijos no reasignables).

@export var skill_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var tier: int = 1
@export var max_rank: int = 3
@export var prerequisite_ids: Array[StringName] = []
## Diccionario de bonos por rango, p. ej. {"ranged_damage_mult": 0.08, "max_hp_mult": 0.10}
@export var bonuses_per_rank: Dictionary = {}
