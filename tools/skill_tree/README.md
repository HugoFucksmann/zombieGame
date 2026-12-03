# tools/skill_tree/

Herramientas fuera del runtime del juego para la migración inicial y validación del árbol compartido.

## Regla de fuente de verdad

- Los archivos `res://data/progression/sections/*.tres` (`SkillTreeSectionData`) son la **fuente de verdad** del árbol de habilidades, editables directamente desde el Inspector de Godot.
- `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`) ensambla las 14 secciones junto con `res://data/progression/tree_layout_config.tres`.
- Los scripts de esta carpeta **no regeneran** las secciones automáticamente sobre datos editados; se utilizan para la migración inicial ya ejecutada y para validar integridad estructural y paridad.

## Contenido

- `templates/`: plantillas estructurales y validadores de invariantes (`cluster_template.gd`, `sector_template.gd`, `zone_template.gd`, `ring_template.gd`).
- `golden_skill_tree_snapshot.json`: snapshot de referencia de los 174 nodos extraído previo a la modularización.
- `migrate_skill_tree_to_sections.py`: script usado una única vez para partir el `.tres` monolítico en 14 secciones.
- `validate_skill_tree.py`: validador offline (no requiere Godot) que verifica las 14 secciones, simetría, conteos y paridad 1:1 contra `golden_skill_tree_snapshot.json`.
- `validate_skill_tree.gd`: validador headless en Godot (`godot --headless --script res://tools/skill_tree/validate_skill_tree.gd`).

## Nota conocida (legacy sin alterar)

- El nodo `zone_dist_3` en `data/progression/sections/zone_distancia.tres` define `"pistol_damage_mult"` en `bonuses_per_rank` con `weapon_category = -1`, mientras que el sector Pistolero utiliza `weapon_category = 2` (`PISTOL`) con `"ranged_damage_mult"`. Se mantiene documentado sin modificar el balance.
