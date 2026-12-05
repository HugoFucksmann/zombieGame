# tools/skill_tree/

Herramientas fuera del runtime del juego para validar el árbol compartido modularizado.

## Regla de fuente de verdad

- Los archivos `res://data/progression/sections/*.tres` (`SkillTreeSectionData`) son la **fuente de verdad** del árbol de habilidades (318 nodos Centro → Afuera en 3 anillos), editables directamente desde el Inspector de Godot.
- `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`) ensambla las 15 secciones junto con `res://data/progression/tree_layout_config.tres`.
- Los scripts de esta carpeta **no sobrescriben** las secciones editadas manualmente; validan integridad estructural, presupuesto y paridad.

## Contenido

- `templates/`: plantillas estructurales y validadores de invariantes (`cluster_template.gd`, `sector_template.gd`, `zone_template.gd`, `ring_template.gd`).
- `golden_skill_tree_snapshot.json`: snapshot dorado de referencia de los 318 nodos del árbol rediseñado Centro → Afuera en 3 anillos.
- `migrate_skill_tree_to_sections.py`: script histórico usado en la modularización inicial de 174 nodos.
- `validate_skill_tree.py`: validador offline (no requiere Godot) que verifica las 15 secciones, los 318 nodos, 18 clusters, simetría 100%, presupuesto (`16` pts por final / `>= 25 > 24` cualquier doble final de arma), distancia mínima (`>= 84 px`), claves implementadas y paridad 1:1 contra `golden_skill_tree_snapshot.json`.
- `validate_skill_tree.gd`: validador headless en Godot (`godot --headless --script res://tools/skill_tree/validate_skill_tree.gd`).
