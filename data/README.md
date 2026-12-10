# data/

Definiciones basadas en `Resource` personalizados (`.gd`) e instancias editables en el Inspector (`.tres`).

## Recursos (`resources/`)

- `ranged_weapon_data.gd` (`RangedWeaponData`): 6 familias de armas a distancia, miras y perfil de cámara.
- `weapon_model_spec.gd` (`WeaponModelSpec`): modelo `.glb` de un arma (ruta, largo, punto de agarre, `flip`, `heavy_forward`, `auto_orient`); lo referencian `RangedWeaponData` y `MeleeWeaponData` vía `model_spec` y, si falta, se usa el arma procedural de cajas.
- `melee_weapon_data.gd` (`MeleeWeaponData`): armas cuerpo a cuerpo y probabilidades de desmembrar, derribar o muerte instantánea.
- `skill_node_data.gd` (`SkillNodeData`), `skill_tree_section_data.gd` (`SkillTreeSectionData`), `skill_tree_layout_config.gd` (`SkillTreeLayoutConfig`) y `skill_tree_data.gd` (`SkillTreeData`): nodos, secciones editables y árbol compartido de 318 nodos (Centro → Afuera en 3 anillos).
- `stat_definition_data.gd` (`StatDefinitionData`): los 7 atributos del personaje (6 base tirados según `ProgressionConfigData` con `2d4+5` + overdrive `7..15` y `damage_reduction` iniciando en `0%`, con `mobility` unificada).
- `progression_config_data.gd` (`ProgressionConfigData`): fuente única de verdad para nivel máximo (`30`), puntos por nivel, curva cuadrática de XP (`220 + 130×d + 30×d²`), recompensas por tipo de mutado, parámetros/umbrales/etiquetas de tirada (`7..15`), factores de escalado, clamps de combate/movilidad/recarga (`0.50..2.25`), topes de stats (`9` en carga, `10` en el resto) y filas base/máximas de mochila (`4..13`).
- `equipment_data.gd` (`EquipmentData`): piezas de equipo por zona (`HEAD`, `BODY`, `FEET`), bonos de stats (`mobility_mult_bonus`, etc.) y filas extra de mochila.
- `weapon_mod_data.gd` (`WeaponModData`): accesorios acoplables por ranura (`MUZZLE`, `OPTIC`, `MAGAZINE`, `UNDERBARREL`) y armas compatibles.
- `medicine_data.gd` (`MedicineData`), `ammo_type_data.gd` (`AmmoTypeData`) y `material_item_data.gd` (`MaterialItemData`): consumibles apilables de curación, munición y materiales de construcción.
- `base_config_data.gd` (`BaseConfigData`) y `base_piece_data.gd` (`BasePieceData`): parámetros de grilla de construcción de `2.0 m` y definición de piezas por celda o borde (`tier`, `height_m`, costos duales, puertas, rejas, medio muro, muro alto con andamio, fosos, trampas de fuego y planos).
- `mutant_archetype_data.gd` (`MutantArchetypeData`), `mutant_horde_config_data.gd` (`MutantHordeConfigData`) y `mutant_variant_data.gd` (`MutantVariantData`): arquetipos (`clip_profile`, `visual_scale`, lista `variants`, `pressure_weight`, `immune_to_fall_knockdown`), parámetros tácticos/apilamiento de horda y proporciones de spawn por chunk (`tank`, `crawler`, `long`).
- `companion_ai_config_data.gd` (`CompanionAiConfigData`): bandas de combate, histéresis, fuego amigo y salto de acompañantes.
- `world_atmosphere_config_data.gd` (`WorldAtmosphereConfigData`): duración del ciclo día/noche, perfiles climáticos de niebla por altura y parámetros de la capa rasante.
- `world_stream_config_data.gd` (`WorldStreamConfigData`): semilla del mundo, tamaño de chunk, radios NEAR/MID, histéresis de bordes, zonas de peligro y tiempos de repoblación.
- `game_data_catalog.gd` (`GameDataCatalog`): catálogo centralizado de rutas `.tres`, mapa unificado de ítems y nombres legibles (armas y planos).

## Instancias (`.tres`)

- `progression/`: `progression_config.tres`, `tree_layout_config.tres`, `shared_skill_tree.tres` (ensambla 15 secciones) y `sections/*.tres` (fuente de verdad por sección: `center_hex1`, `outer_hex2`, `outer_hex3`, 6 ramas de especialización por arma y 6 zonas de utilidad).
- `weapons/`: **6** armas a distancia y **5** armas melee.
- `equipment/`: **12** piezas de armadura/ropa (3 por cada zona corporal).
- `mods/`: **11** mods de arma.
- `items/`: **3** medicinas (`med_bandage`, `med_painkiller`, `med_medkit`), **6** tipos de munición y **2** materiales (`mat_scrap`, `mat_alloy`).
- `base/`: `base_config.tres` (`2.0 m`) y **9** piezas (`base_half_wall`, `base_wall`, `base_door`, `base_fence`, `base_spikes`, `base_pit`, `base_high_wall`, `base_fire_trap`, `base_stash_chest`).
- `mutants/`: **4** arquetipos (`common_mutant.tres`, `tank_mutant.tres`, `crawler_mutant.tres`, `long_mutant.tres`), `horde_config.tres` y **12** variantes de mutados en `mutants/variants/` asignadas por arquetipo (`common`: 4, `tank`: 2, `crawler`: 1, `long`: 5).
- `companion_ai_config.tres`: configuración por defecto de IA de acompañantes.
- `world_stream_config.tres`: configuración por defecto de streaming por chunks.
