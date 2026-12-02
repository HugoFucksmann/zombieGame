# data/

Definiciones basadas en `Resource` personalizados, editables en el Inspector sin tocar código.

## Recursos y catálogos

- `resources/ranged_weapon_data.gd` (`RangedWeaponData`): las 6 familias de armas a distancia, sus miras y perfil de cámara.
- `resources/melee_weapon_data.gd` (`MeleeWeaponData`): armas cuerpo a cuerpo con probabilidades de desmembrar, tirar/derribar y muerte instantánea.
- `resources/character_class_data.gd` (`CharacterClassData`) y `skill_node_data.gd` (`SkillNodeData`): clases y árboles de habilidades estilo *Diablo 2*.
- `resources/stat_definition_data.gd` (`StatDefinitionData`): los 6 stats básicos compartidos (Vida, Stamina, Recuperación, Velocidad, Fuerza, Manejo de armas; sin sigilo) y helpers de tirada 4d6.
- `resources/game_data_catalog.gd` (`GameDataCatalog`): catálogo centralizado de rutas `.tres` y nombres legibles de armas y planos.
- `resources/zombie_archetype_data.gd` (`ZombieArchetypeData`), `zombie_horde_config_data.gd` (`ZombieHordeConfigData`) y `zombie_variant_data.gd` (`ZombieVariantData`): arquetipos, parámetros tácticos de horda y variantes visuales low-poly.
- `resources/companion_ai_config_data.gd` (`CompanionAiConfigData`): configuración táctica de acompañantes (bandas por arma, histéresis, fuego amigo y salto).
- `weapons/`: 6 armas a distancia y 5 armas melee `.tres`.
- `classes/`: las 8 clases `.tres` con sus árboles de habilidades propios.
- `zombies/`: arquetipos `common_zombie.tres`, `tank_zombie.tres`, configuración de horda `horde_config.tres` y variantes en `zombies/variants/`.
- `companion_ai_config.tres`: instancia por defecto de `CompanionAiConfigData`.
