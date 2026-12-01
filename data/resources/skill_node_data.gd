class_name SkillNodeData
extends Resource

## Nodo del árbol de habilidades por clase estilo Path of Exile / Diablo 2 (puntos fijos no reasignables).

enum NodeType {
	NORMAL = 0,
	NOTABLE = 1,
	KEYSTONE = 2,
}

@export var skill_id: StringName = &""
@export var display_name: String = ""
@export var branch_name: String = "General"
@export_multiline var description: String = ""
@export var tier: int = 1
@export var max_rank: int = 3
@export var node_type: NodeType = NodeType.NORMAL
@export var grid_pos: Vector2i = Vector2i(0, 0) # col (0..4), row (0..3)
@export var prerequisite_ids: Array[StringName] = []
## Diccionario de bonos por rango, p. ej. {"ranged_damage_mult": 0.08, "max_hp_mult": 0.10}
@export var bonuses_per_rank: Dictionary = {}
## Planos de base o utilidades exclusivas desbloqueadas al invertir al menos 1 rango (ej. Mecánico).
@export var unlocked_blueprints: Array[StringName] = []
