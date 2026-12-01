class_name CharacterClassData
extends Resource

## Definición de clase de superviviente editable en el Inspector.
## Las clases pueden repetirse en la misma comunidad.

@export var class_id: StringName = &"soldier"
@export var display_name: String = "Soldado"
@export var specialty_label: String = "Rifle de Asalto"
@export_multiline var description: String = "Especialista en fusiles de asalto y combate versátil."
@export var preferred_weapon_id: StringName = &"assault_rifle"
@export var starting_melee_id: StringName = &"combat_knife"
@export var skill_nodes: Array[SkillNodeData] = []
