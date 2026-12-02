# data/

Definiciones basadas en `Resource` personalizados (`.gd`) e instancias editables en el Inspector (`.tres`).

## Recursos (`resources/`)

- `ranged_weapon_data.gd` (`RangedWeaponData`): 6 familias de armas a distancia, miras y perfil de cámara.
- `melee_weapon_data.gd` (`MeleeWeaponData`): armas cuerpo a cuerpo y probabilidades de desmembrar, derribar o muerte instantánea.
- `character_class_data.gd` (`CharacterClassData`) y `skill_node_data.gd` (`SkillNodeData`): clases, restricciones de arma y árboles de habilidades.
- `stat_definition_data.gd` (`StatDefinitionData`): los 8 atributos del personaje (7 base tirados con `4d6` descartando el menor + `damage_reduction` iniciando en `0%`).
- `equipment_data.gd` (`EquipmentData`): piezas de equipo por zona (`HEAD`, `BODY`, `LEGS`, `FEET`), bonos de stats y filas extra de mochila.
- `weapon_mod_data.gd` (`WeaponModData`): accesorios acoplables por ranura (`MUZZLE`, `OPTIC`, `MAGAZINE`, `UNDERBARREL`) y armas compatibles.
- `medicine_data.gd` (`MedicineData`) y `ammo_type_data.gd` (`AmmoTypeData`): consumibles apilables de curación y munición.
- `zombie_archetype_data.gd` (`ZombieArchetypeData`), `zombie_horde_config_data.gd` (`ZombieHordeConfigData`) y `zombie_variant_data.gd` (`ZombieVariantData`): arquetipos, parámetros tácticos de horda y variantes visuales.
- `companion_ai_config_data.gd` (`CompanionAiConfigData`): bandas de combate, histéresis, fuego amigo y salto de acompañantes.
- `game_data_catalog.gd` (`GameDataCatalog`): catálogo centralizado de rutas `.tres`, mapa unificado de ítems y nombres legibles (armas y planos).

## Instancias (`.tres`)

- `classes/`: **6 clases jugables** (`breacher`, `gunslinger`, `hunter`, `raider`, `sniper`, `soldier`), cada una con 13 nodos de habilidad.
- `weapons/`: **6** armas a distancia y **5** armas melee.
- `equipment/`: **12** piezas de armadura/ropa (3 por cada zona corporal).
- `mods/`: **11** mods de arma.
- `items/`: **3** medicinas (`med_bandage`, `med_painkiller`, `med_medkit`) y **6** tipos de munición.
- `zombies/`: `common_zombie.tres`, `tank_zombie.tres`, `horde_config.tres` y **6** variantes en `zombies/variants/`.
- `companion_ai_config.tres`: configuración por defecto de IA de acompañantes.
