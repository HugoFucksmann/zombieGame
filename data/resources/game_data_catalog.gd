class_name GameDataCatalog
extends RefCounted

## Catálogo centralizado de rutas de Resources (.tres) y metadatos compartidos.
## Incluye armas, equipamiento por zona, mods de armas, medicinas, munición y aspectos de superviviente.

const PROGRESSION_CONFIG_PATH: String = "res://data/progression/progression_config.tres"
const SHARED_SKILL_TREE_PATH: String = "res://data/progression/shared_skill_tree.tres"
const TREE_LAYOUT_CONFIG_PATH: String = "res://data/progression/tree_layout_config.tres"
const BASE_CONFIG_PATH: String = "res://data/base/base_config.tres"

const BASE_PIECE_PATHS: Array[String] = [
	"res://data/base/base_half_wall.tres",
	"res://data/base/base_wall.tres",
	"res://data/base/base_door.tres",
	"res://data/base/base_fence.tres",
	"res://data/base/base_spikes.tres",
	"res://data/base/base_pit.tres",
	"res://data/base/base_high_wall.tres",
	"res://data/base/base_fire_trap.tres",
	"res://data/base/base_stash_chest.tres",
]

const RANGED_WEAPON_PATHS: Array[String] = [
	"res://data/weapons/shotgun.tres",
	"res://data/weapons/sniper.tres",
	"res://data/weapons/pistol.tres",
	"res://data/weapons/crossbow.tres",
	"res://data/weapons/assault_rifle.tres",
	"res://data/weapons/smg.tres",
]

const MELEE_WEAPON_PATHS: Array[String] = [
	"res://data/weapons/crowbar.tres",
	"res://data/weapons/combat_knife.tres",
	"res://data/weapons/spiked_bat.tres",
	"res://data/weapons/machete.tres",
	"res://data/weapons/fire_axe.tres",
]

const EQUIPMENT_PATHS: Array[String] = [
	"res://data/equipment/eq_head_cap.tres",
	"res://data/equipment/eq_head_riot.tres",
	"res://data/equipment/eq_head_ballistic.tres",
	"res://data/equipment/eq_body_jacket.tres",
	"res://data/equipment/eq_body_vest.tres",
	"res://data/equipment/eq_body_heavy.tres",
	"res://data/equipment/eq_legs_jeans.tres",
	"res://data/equipment/eq_legs_cargo.tres",
	"res://data/equipment/eq_legs_riot.tres",
	"res://data/equipment/eq_feet_sneakers.tres",
	"res://data/equipment/eq_feet_boots.tres",
	"res://data/equipment/eq_feet_stealth.tres",
]

const WEAPON_MOD_PATHS: Array[String] = [
	"res://data/mods/mod_suppressor.tres",
	"res://data/mods/mod_compensator.tres",
	"res://data/mods/mod_choke.tres",
	"res://data/mods/mod_red_dot.tres",
	"res://data/mods/mod_scope_4x.tres",
	"res://data/mods/mod_mag_extended.tres",
	"res://data/mods/mod_mag_fast.tres",
	"res://data/mods/mod_string_reinforced.tres",
	"res://data/mods/mod_grip_vertical.tres",
	"res://data/mods/mod_bipod.tres",
	"res://data/mods/mod_laser_light.tres",
]

const MEDICINE_PATHS: Array[String] = [
	"res://data/items/med_bandage.tres",
	"res://data/items/med_painkiller.tres",
	"res://data/items/med_medkit.tres",
]

const AMMO_PATHS: Array[String] = [
	"res://data/items/ammo_shotgun.tres",
	"res://data/items/ammo_sniper.tres",
	"res://data/items/ammo_pistol.tres",
	"res://data/items/ammo_bolt.tres",
	"res://data/items/ammo_rifle.tres",
	"res://data/items/ammo_smg.tres",
]

const MATERIAL_PATHS: Array[String] = [
	"res://data/items/mat_scrap.tres",
	"res://data/items/mat_alloy.tres",
]

const BASE_STASH_CHEST_ITEM_ID: StringName = &"base_stash_chest"

const DEPLOYABLE_PATHS: Array[String] = [
	"res://data/items/base_stash_chest.tres",
]

const MUTANT_ARCHETYPE_PATHS: Array[String] = [
	"res://data/mutants/common_mutant.tres",
	"res://data/mutants/tank_mutant.tres",
	"res://data/mutants/crawler_mutant.tres",
	"res://data/mutants/long_mutant.tres",
]

const WEAPON_DISPLAY_NAMES: Dictionary = {
	&"shotgun": "Escopeta",
	&"sniper": "Rifle Francotirador",
	&"pistol": "Pistola 9mm",
	&"crossbow": "Ballesta",
	&"assault_rifle": "Rifle de Asalto",
	&"smg": "Subfusil",
	&"crowbar": "Palanca",
	&"combat_knife": "Cuchillo de Combate",
	&"spiked_bat": "Bate con Clavos",
	&"machete": "Machete",
	&"fire_axe": "Hacha de Bombero",
}

## Nombres legibles para piezas bloqueadas por plano (`BasePieceData.required_blueprint_id`).
## Se puebla cuando existan piezas en `data/base/` que requieran desbloqueo por plano.
const BLUEPRINT_DISPLAY_NAMES: Dictionary = {}

const DEFAULT_SURVIVOR_TINT: Color = Color(0.24, 0.36, 0.52, 1.0)
const DEFAULT_SKIN_ID: StringName = &"survivor_01"
const DEFAULT_CHARACTER_MODEL_PATH: String = "res://assets/models_v3/characters/breacher_rigged.glb"

const STARTER_RANGED_ID: StringName = &"pistol"
const STARTER_MELEE_ID: StringName = &"combat_knife"
const COMPANION_STARTER_MELEE_ID: StringName = &"crowbar"
const STARTER_AMMO: Dictionary = {
	&"ammo_pistol": 45,
}
const STARTER_MEDICINES: Dictionary = {
	&"med_bandage": 2,
	&"med_painkiller": 1,
}

const SURVIVOR_SKINS: Array[Dictionary] = [
	{
		"id": &"survivor_01",
		"label": "Azul Acero",
		"tint": Color(0.24, 0.36, 0.52, 1.0),
		"model": "res://assets/models_v3/characters/breacher_rigged.glb",
	},
	{
		"id": &"survivor_02",
		"label": "Óxido",
		"tint": Color(0.55, 0.32, 0.24, 1.0),
		"model": "res://assets/models_v3/characters/man_rigged.glb",
	},
	{
		"id": &"survivor_03",
		"label": "Pizarra",
		"tint": Color(0.38, 0.34, 0.52, 1.0),
		"model": "res://assets/models_v3/characters/man_rigged.glb",
	},
	{
		"id": &"survivor_04",
		"label": "Musgo",
		"tint": Color(0.28, 0.45, 0.28, 1.0),
		"model": "res://assets/models_v3/characters/man_rigged.glb",
	},
	{
		"id": &"survivor_05",
		"label": "Ocre",
		"tint": Color(0.52, 0.44, 0.22, 1.0),
		"model": "res://assets/models_v3/characters/breacher_rigged.glb",
	},
	{
		"id": &"survivor_06",
		"label": "Petróleo",
		"tint": Color(0.24, 0.44, 0.48, 1.0),
		"model": "res://assets/models_v3/characters/woman_rigged.glb",
	},
	# Personajes MPFB texturizados (versión `_opt` ~17-21k tris; el tinte solo afecta al maniquí del diorama).
	{
		"id": &"survivor_07",
		"label": "Fortachón",
		"tint": Color(0.20, 0.20, 0.18, 1.0),
		"model": "res://assets/models_v3/characters/survivor_male_strong_opt.glb",
	},
	{
		"id": &"survivor_08",
		"label": "Flaco",
		"tint": Color(0.42, 0.40, 0.34, 1.0),
		"model": "res://assets/models_v3/characters/survivor_male_ragged_opt.glb",
	},
	{
		"id": &"survivor_09",
		"label": "Barbudo",
		"tint": Color(0.55, 0.46, 0.20, 1.0),
		"model": "res://assets/models_v3/characters/survivor_male_fat_opt.glb",
	},
	{
		"id": &"survivor_10",
		"label": "Mostaza",
		"tint": Color(0.50, 0.38, 0.14, 1.0),
		"model": "res://assets/models_v3/characters/survivor_female_a_opt.glb",
	},
	{
		"id": &"survivor_11",
		"label": "Medianoche",
		"tint": Color(0.16, 0.22, 0.30, 1.0),
		"model": "res://assets/models_v3/characters/survivor_female_b_opt.glb",
	},
	{
		"id": &"survivor_12",
		"label": "Castaña",
		"tint": Color(0.40, 0.14, 0.12, 1.0),
		"model": "res://assets/models_v3/characters/survivor_female_c_opt.glb",
	},
]


static func load_progression_config() -> ProgressionConfigData:
	var cfg := load(PROGRESSION_CONFIG_PATH) as ProgressionConfigData
	return cfg if cfg != null else ProgressionConfigData.new()


static func load_skill_tree() -> SkillTreeData:
	var tree := load(SHARED_SKILL_TREE_PATH) as SkillTreeData
	return tree if tree != null else SkillTreeData.new()


static func load_tree_layout_config() -> SkillTreeLayoutConfig:
	var cfg := load(TREE_LAYOUT_CONFIG_PATH) as SkillTreeLayoutConfig
	return cfg if cfg != null else SkillTreeLayoutConfig.new()


static func load_ranged_weapons() -> Array[RangedWeaponData]:
	var result: Array[RangedWeaponData] = []
	for path: String in RANGED_WEAPON_PATHS:
		var rw := load(path) as RangedWeaponData
		if rw != null:
			result.append(rw)
	return result


static func load_ranged_weapon_map() -> Dictionary:
	var result: Dictionary = {}
	for rw: RangedWeaponData in load_ranged_weapons():
		result[rw.weapon_id] = rw
	return result


static func load_melee_weapons() -> Array[MeleeWeaponData]:
	var result: Array[MeleeWeaponData] = []
	for path: String in MELEE_WEAPON_PATHS:
		var mw := load(path) as MeleeWeaponData
		if mw != null:
			result.append(mw)
	return result


static func load_melee_weapon_map() -> Dictionary:
	var result: Dictionary = {}
	for mw: MeleeWeaponData in load_melee_weapons():
		result[mw.weapon_id] = mw
	return result


static func load_equipment() -> Array[EquipmentData]:
	var result: Array[EquipmentData] = []
	for path: String in EQUIPMENT_PATHS:
		var eq := load(path) as EquipmentData
		if eq != null:
			result.append(eq)
	return result


static func load_equipment_map() -> Dictionary:
	var result: Dictionary = {}
	for eq: EquipmentData in load_equipment():
		result[eq.item_id] = eq
	return result


static func load_weapon_mods() -> Array[WeaponModData]:
	var result: Array[WeaponModData] = []
	for path: String in WEAPON_MOD_PATHS:
		var mod := load(path) as WeaponModData
		if mod != null:
			result.append(mod)
	return result


static func load_weapon_mod_map() -> Dictionary:
	var result: Dictionary = {}
	for mod: WeaponModData in load_weapon_mods():
		result[mod.item_id] = mod
	return result


static func load_medicines() -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	for path: String in MEDICINE_PATHS:
		var med := load(path) as MedicineData
		if med != null:
			result.append(med)
	return result


static func load_medicine_map() -> Dictionary:
	var result: Dictionary = {}
	for med: MedicineData in load_medicines():
		result[med.item_id] = med
	return result


static func load_ammo_types() -> Array[AmmoTypeData]:
	var result: Array[AmmoTypeData] = []
	for path: String in AMMO_PATHS:
		var am := load(path) as AmmoTypeData
		if am != null:
			result.append(am)
	return result


static func load_ammo_map() -> Dictionary:
	var result: Dictionary = {}
	for am: AmmoTypeData in load_ammo_types():
		result[am.item_id] = am
	return result


static func load_materials() -> Array[MaterialItemData]:
	var result: Array[MaterialItemData] = []
	for path: String in MATERIAL_PATHS:
		var mat := load(path) as MaterialItemData
		if mat != null:
			result.append(mat)
	return result


static func load_material_map() -> Dictionary:
	var result: Dictionary = {}
	for mat: MaterialItemData in load_materials():
		result[mat.item_id] = mat
	return result


static func load_deployables() -> Array[DeployableItemData]:
	var result: Array[DeployableItemData] = []
	for path: String in DEPLOYABLE_PATHS:
		var dep := load(path) as DeployableItemData
		if dep != null:
			result.append(dep)
	return result


static func load_base_config() -> BaseConfigData:
	var cfg := load(BASE_CONFIG_PATH) as BaseConfigData
	return cfg if cfg != null else BaseConfigData.new()


static func load_base_pieces() -> Array[BasePieceData]:
	var result: Array[BasePieceData] = []
	for path: String in BASE_PIECE_PATHS:
		var bp := load(path) as BasePieceData
		if bp != null:
			result.append(bp)
	return result


static func load_base_piece_map() -> Dictionary:
	var result: Dictionary = {}
	for bp: BasePieceData in load_base_pieces():
		result[bp.piece_id] = bp
	return result


static func load_mutant_archetypes() -> Array[MutantArchetypeData]:
	var result: Array[MutantArchetypeData] = []
	for path: String in MUTANT_ARCHETYPE_PATHS:
		var arch := load(path) as MutantArchetypeData
		if arch != null:
			result.append(arch)
	return result


static func load_mutant_archetype_map() -> Dictionary:
	var result: Dictionary = {}
	for arch: MutantArchetypeData in load_mutant_archetypes():
		result[arch.archetype_id] = arch
	return result


static func load_mutant_xp_by_entity_type() -> Dictionary:
	var result: Dictionary = {}
	for arch: MutantArchetypeData in load_mutant_archetypes():
		if arch.entity_type != &"":
			result[arch.entity_type] = maxi(0, arch.xp_reward)
	return result


static func load_all_item_templates() -> Dictionary:
	## Devuelve diccionario unificado item_id -> Resource (armas, equipo, mods, medicinas, munición, materiales y desplegables).
	var result: Dictionary = {}
	for rw: RangedWeaponData in load_ranged_weapons():
		result[rw.weapon_id] = rw
	for mw: MeleeWeaponData in load_melee_weapons():
		result[mw.weapon_id] = mw
	for eq: EquipmentData in load_equipment():
		result[eq.item_id] = eq
	for mod: WeaponModData in load_weapon_mods():
		result[mod.item_id] = mod
	for med: MedicineData in load_medicines():
		result[med.item_id] = med
	for am: AmmoTypeData in load_ammo_types():
		result[am.item_id] = am
	for mat: MaterialItemData in load_materials():
		result[mat.item_id] = mat
	for dep: DeployableItemData in load_deployables():
		result[dep.item_id] = dep
	return result


static func get_item_grid_size(template: Resource) -> Vector2i:
	if template == null:
		return Vector2i.ONE
	if template is RangedWeaponData:
		return (template as RangedWeaponData).grid_size
	if template is MeleeWeaponData:
		return (template as MeleeWeaponData).grid_size
	if template is EquipmentData:
		return (template as EquipmentData).grid_size
	if template is WeaponModData:
		return (template as WeaponModData).grid_size
	if template is MedicineData:
		return (template as MedicineData).grid_size
	if template is AmmoTypeData:
		return (template as AmmoTypeData).grid_size
	if template is MaterialItemData:
		return (template as MaterialItemData).grid_size
	if template is DeployableItemData:
		return (template as DeployableItemData).grid_size
	return Vector2i.ONE


static func get_item_max_stack(template: Resource) -> int:
	if template is MedicineData:
		return maxi(1, (template as MedicineData).max_stack)
	if template is AmmoTypeData:
		return maxi(1, (template as AmmoTypeData).max_stack)
	if template is MaterialItemData:
		return maxi(1, (template as MaterialItemData).max_stack)
	if template is DeployableItemData:
		return maxi(1, (template as DeployableItemData).max_stack)
	return 1


static func is_item_droppable(template: Resource) -> bool:
	if template is DeployableItemData:
		return (template as DeployableItemData).can_drop
	return true


static func is_item_sellable(template: Resource) -> bool:
	if template is DeployableItemData:
		return (template as DeployableItemData).can_sell
	return true


static func can_store_item_in_stash(template: Resource) -> bool:
	if template is DeployableItemData:
		return (template as DeployableItemData).can_store_in_stash
	return true


static func get_item_display_name(item_id: StringName, templates: Dictionary = {}) -> String:
	var tmpl: Resource = templates.get(item_id, null) as Resource
	if tmpl != null:
		var dn: Variant = tmpl.get("display_name")
		if dn != null and not str(dn).is_empty():
			return str(dn)
	if WEAPON_DISPLAY_NAMES.has(item_id):
		return str(WEAPON_DISPLAY_NAMES[item_id])
	return String(item_id)


static func get_weapon_display_name(weapon_id: StringName) -> String:
	return str(WEAPON_DISPLAY_NAMES.get(weapon_id, String(weapon_id)))


static func get_blueprint_display_name(bp_id: StringName) -> String:
	return str(BLUEPRINT_DISPLAY_NAMES.get(bp_id, String(bp_id)))


static func get_skin_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in SURVIVOR_SKINS:
		ids.append(entry["id"] as StringName)
	return ids


static func get_skin_tint(skin_id: StringName) -> Color:
	for entry: Dictionary in SURVIVOR_SKINS:
		if entry["id"] == skin_id:
			return entry["tint"] as Color
	return DEFAULT_SURVIVOR_TINT


static func get_skin_model_path(skin_id: StringName) -> String:
	for entry: Dictionary in SURVIVOR_SKINS:
		if entry["id"] == skin_id:
			return str(entry.get("model", DEFAULT_CHARACTER_MODEL_PATH))
	return DEFAULT_CHARACTER_MODEL_PATH


static func resolve_skin_id(raw_skin: Variant) -> StringName:
	var sid := StringName(str(raw_skin))
	return sid if sid != &"" else DEFAULT_SKIN_ID


static func pick_random_skin_id(exclude_id: StringName = &"") -> StringName:
	var pool: Array[StringName] = []
	for sid: StringName in get_skin_ids():
		if sid != exclude_id:
			pool.append(sid)
	if pool.is_empty():
		return DEFAULT_SKIN_ID
	return pool[randi() % pool.size()]


static func format_blueprint_list(bp_ids: Array) -> String:
	var names: Array[String] = []
	for bp_var: Variant in bp_ids:
		names.append(get_blueprint_display_name(StringName(str(bp_var))))
	return ", ".join(names)
