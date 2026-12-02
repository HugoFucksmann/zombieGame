class_name CharacterClassData
extends Resource

## Definición de clase de superviviente editable en el Inspector.
## Restringe las armas a distancia por categoría (slot primario de especialidad + secundario pistola).

const CATEGORY_LABELS: Dictionary = {
	RangedWeaponData.WeaponCategory.SHOTGUN: "Escopetas",
	RangedWeaponData.WeaponCategory.SNIPER: "Francotiradores",
	RangedWeaponData.WeaponCategory.PISTOL: "Pistolas",
	RangedWeaponData.WeaponCategory.BOW_CROSSBOW: "Arcos / Ballestas",
	RangedWeaponData.WeaponCategory.ASSAULT_RIFLE: "Rifles de Asalto",
	RangedWeaponData.WeaponCategory.SMG: "Subfusiles",
}

@export var class_id: StringName = &"soldier"
@export var display_name: String = "Soldado"
@export var specialty_label: String = "Rifle de Asalto"
@export_multiline var description: String = "Especialista en fusiles de asalto y combate versátil."
@export var preferred_weapon_id: StringName = &"assault_rifle"
@export var starting_secondary_id: StringName = &"pistol"
@export var allowed_primary_categories: Array[int] = [RangedWeaponData.WeaponCategory.ASSAULT_RIFLE]
@export var allowed_secondary_categories: Array[int] = [RangedWeaponData.WeaponCategory.PISTOL]
@export var starting_melee_id: StringName = &"combat_knife"
@export var starting_equipment_ids: Array[StringName] = []
@export var starting_medicines: Dictionary = {"med_bandage": 2, "med_painkiller": 1}
@export var starting_ammo: Dictionary = {"ammo_rifle": 90, "ammo_pistol": 30}
@export var skill_nodes: Array[SkillNodeData] = []


func allows_primary_category(category: int) -> bool:
	return allowed_primary_categories.has(category)


func allows_secondary_category(category: int) -> bool:
	return allowed_secondary_categories.has(category)


func allows_ranged_category(category: int) -> bool:
	return allows_primary_category(category) or allows_secondary_category(category)


func format_allowed_categories() -> String:
	var seen: Array[int] = []
	var labels: Array[String] = []
	for c: int in allowed_primary_categories:
		if not seen.has(c):
			seen.append(c)
			labels.append(str(CATEGORY_LABELS.get(c, str(c))))
	for c: int in allowed_secondary_categories:
		if not seen.has(c):
			seen.append(c)
			labels.append(str(CATEGORY_LABELS.get(c, str(c))))
	return ", ".join(labels)
