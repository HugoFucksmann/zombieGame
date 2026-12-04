class_name SkillNodeData
extends Resource

## Nodo del árbol compartido de habilidades (grafo radial tipo Path of Exile).
## Soporta conexiones bidireccionales, nodos de inicio libres,
## bonos específicos por categoría de arma y estado pendiente configurable.

enum NodeType {
	NORMAL = 0,
	NOTABLE = 1,
	KEYSTONE = 2,
	START = 3,
	CENTER = 4,
}

enum NodeScope {
	COMMON = 0,
	SPECIAL = 1,
}

enum ClusterTheme {
	NONE = 0,
	DAMAGE = 1,
	DEFENSE = 2,
	MOBILITY = 3,
	UTILITY = 4,
}

@export var skill_id: StringName = &""
@export var display_name: String = ""
@export var branch_name: String = "General"
@export_multiline var description: String = ""
@export var tier: int = 1
@export var max_rank: int = 1
@export var node_type: NodeType = NodeType.NORMAL
@export var node_scope: NodeScope = NodeScope.COMMON
@export var graph_pos: Vector2 = Vector2.ZERO
@export var neighbor_ids: Array[StringName] = []

@export_group("Cluster (PoE)")
@export var cluster_id: StringName = &""
@export var cluster_theme: ClusterTheme = ClusterTheme.NONE
@export var cluster_center: Vector2 = Vector2.ZERO
@export var cluster_radius: float = 0.0

@export_group("Origen y Arma")
@export var is_starting_node: bool = false
## Categoría de arma a distancia (RangedWeaponData.WeaponCategory) o -1 si aplica a todas/general.
@export var weapon_category: int = -1

@export_group("Estado Pendiente")
@export var is_pending: bool = false
@export var pending_blocks_purchase: bool = false
@export var pending_note: String = ""

@export_group("Bonos")
## Diccionario de bonos por rango, p. ej. {"ranged_damage_mult": 0.08, "max_hp_mult": 0.06}.
@export var bonuses_per_rank: Dictionary = {}
## Planos de base o utilidades exclusivas desbloqueadas al activar el nodo.
@export var unlocked_blueprints: Array[StringName] = []
