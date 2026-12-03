# data/

Definiciones basadas en `Resource` personalizados (`.gd`) e instancias editables en el Inspector (`.tres`).

## Recursos (`resources/`)

- `ranged_weapon_data.gd` (`RangedWeaponData`): 6 familias de armas a distancia, miras y perfil de cámara.
- `melee_weapon_data.gd` (`MeleeWeaponData`): armas cuerpo a cuerpo y probabilidades de desmembrar, derribar o muerte instantánea.
- `character_class_data.gd` (`CharacterClassData`), `skill_node_data.gd` (`SkillNodeData`), `skill_tree_section_data.gd` (`SkillTreeSectionData`), `skill_tree_layout_config.gd` (`SkillTreeLayoutConfig`) y `skill_tree_data.gd` (`SkillTreeData`): clases, nodos, secciones editables y árbol compartido de 174 nodos.
- `stat_definition_data.gd` (`StatDefinitionData`): los 7 atributos del personaje (6 base tirados con `4d6` descartando el menor + `damage_reduction` iniciando en `0%`, con `mobility` unificada).
- `progression_config_data.gd` (`ProgressionConfigData`): fuente única de verdad para nivel máximo (`25`), puntos por nivel, curva de XP (`100 + 40 × (nivel − 1)`), recompensas por tipo de zombi, factores de tirada, clamps de combate/movilidad, topes de stats (`9` en carga, `10` en el resto) y filas base/máximas de mochila (`4..13`).
- `equipment_data.gd` (`EquipmentData`): piezas de equipo por zona (`HEAD`, `BODY`, `FEET`), bonos de stats (`mobility_mult_bonus`, etc.) y filas extra de mochila.
- `weapon_mod_data.gd` (`WeaponModData`): accesorios acoplables por ranura (`MUZZLE`, `OPTIC`, `MAGAZINE`, `UNDERBARREL`) y armas compatibles.
- `medicine_data.gd` (`MedicineData`) y `ammo_type_data.gd` (`AmmoTypeData`): consumibles apilables de curación y munición.
- `zombie_archetype_data.gd` (`ZombieArchetypeData`), `zombie_horde_config_data.gd` (`ZombieHordeConfigData`) y `zombie_variant_data.gd` (`ZombieVariantData`): arquetipos, parámetros tácticos de horda y variantes visuales.
- `companion_ai_config_data.gd` (`CompanionAiConfigData`): bandas de combate, histéresis, fuego amigo y salto de acompañantes.
- `world_atmosphere_config_data.gd` (`WorldAtmosphereConfigData`): duración del ciclo día/noche, perfiles climáticos de niebla por altura y parámetros de la capa rasante.
- `game_data_catalog.gd` (`GameDataCatalog`): catálogo centralizado de rutas `.tres`, mapa unificado de ítems y nombres legibles (armas y planos).

## Instancias (`.tres`)

- `progression/`: `progression_config.tres`, `tree_layout_config.tres`, `shared_skill_tree.tres` (ensambla 14 secciones) y `sections/*.tres` (fuente de verdad por sección: `center_hex1`, `outer_hex2`, 6 sectores de clase y 6 zonas de utilidad).
  - *Nota conocida*: `zone_dist_3` en `sections/zone_distancia.tres` conserva `"pistol_damage_mult"` con `weapon_category = -1` (legacy equivalente a `weapon_category = PISTOL` + `"ranged_damage_mult"`).
- `classes/`: **6 clases jugables** (`breacher`, `gunslinger`, `hunter`, `raider`, `sniper`, `soldier`).
- `weapons/`: **6** armas a distancia y **5** armas melee.
- `equipment/`: **12** piezas de armadura/ropa (3 por cada zona corporal).
- `mods/`: **11** mods de arma.
- `items/`: **3** medicinas (`med_bandage`, `med_painkiller`, `med_medkit`) y **6** tipos de munición.
- `zombies/`: `common_zombie.tres`, `tank_zombie.tres`, `horde_config.tres` y **6** variantes en `zombies/variants/`.
- `companion_ai_config.tres`: configuración por defecto de IA de acompañantes.
