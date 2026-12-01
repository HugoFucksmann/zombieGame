class_name CharacterClassData
extends Resource

## Definición de clase de superviviente editable en el Inspector.
## Cada clase solo puede usar su arma de especialidad + pistola (Médico/Mecánico solo pistola).

@export var class_id: StringName = &"soldier"
@export var display_name: String = "Soldado"
@export var specialty_label: String = "Rifle de Asalto"
@export_multiline var description: String = "Especialista en fusiles de asalto y combate versátil."
@export var preferred_weapon_id: StringName = &"assault_rifle"
@export var allowed_ranged_ids: Array[StringName] = [&"assault_rifle", &"pistol"]
@export var starting_melee_id: StringName = &"combat_knife"
@export var starting_medkits: int = 2
@export var starting_scrap: int = 10
@export var starting_ammo_reserve: Dictionary = {"assault_rifle": 120, "pistol": 45}
@export var skill_nodes: Array[SkillNodeData] = []
