# Animaciones (Mixamo)

Estructura ordenada por dominio:

- `fbx/`: clips `.fbx` originales sin skin (esqueleto `mixamorig:*`):
  - `survivors/`: `pro_rifle/` (49), `pro_longbow/` (39), `pistol/` (20), `basic_shooter/` (15), `pro_melee/` (11, del "Pro Melee Axe Pack": golpes `melee_horizontal`/`backhand`/`downward`/`low`/`run_attack`, `melee_kick`, `block_idle`, `block_react`, `react_gut`/`left`/`right`; importados con retarget e inyectados con `tools/inject_anim_clips.gd` en `libs/survivors/pro_melee.res`; ventanas de golpe medidas en `core/melee_swing_clips.gd`) y `dodge_fall/` (`caer_simple`, `caer_y_rodar`, `rodar_esquive`, clips extra listos para integrar).
  - `zombies/`: `scary_zombie/` (12), `creature/` (19) y `extra/` (`Zombie_Agonizing`, `zombie_kill_back`, clips extra listos para integrar).
  - `shared/`: `loose/` (8 clips compartidos: `Idle*`, `Neutral Idle`, `Push Up To Idle`, `Zombie Reaction Hit`, `Zombie Stumbling`).
  - `reference/`: `X Bot.fbx` (maniquí de referencia único).
- `bonemaps/`:
  - `mixamo_bonemap.tres` (`mixamorig` → perfil humanoide Godot: `%GeneralSkeleton:Hips`, `LeftUpperArm`…).
  - `humanoid_identity_bonemap.tres` para modelos propios rigueados (`Skeleton/Skeleton3D`).
- `libs/`: `AnimationLibrary` compiladas para runtime por dominio (`survivors/`, `zombies/`, `shared/`), resueltas vía `ClipMotionDriver.load_library(name)`.
  - Regenerar librerías: `godot --headless --path . -s tools/build_anim_libraries.gd`
  - Regenerar BoneMaps: `godot --headless --path . -s scenes/dev/make_bonemap.gd`
  - Previsualizar: `scenes/dev/anim_preview.tscn` (`-- --lib=pro_rifle --clips=walk_forward --out=DIR`)

Prioridad sugerida por estado: jugador con rifle → `pro_rifle`; pistola → `pistol`; arco/ballesta → `pro_longbow`; fusil sin apuntar/recarga/granada/golpe → `basic_shooter`; zombis comunes → `scary_zombie`; tank/élite → `creature`.
Estado completo de clips integrados, sin integrar y faltantes: `ANIMACIONES_FALTANTES.md` (raíz del proyecto).

## Clips de traversal (mutados)
`mutant_jump_wall`, `mutant_jump_wall2`, `zombie_fall_land` (en `fbx/zombies/creature/`) y `Climbing Ladder` (en `fbx/shared/loose/`) se importan con el retarget Mixamo (`retarget/bone_map` = `bonemaps/mixamo_bonemap.tres`, ruta `PATH:Skeleton3D`) y `tools/build_anim_libraries.gd` les quita el desplazamiento de raíz (`TRAVERSAL_INPLACE`). **Ojo:** los `.fbx.import` antiguos no llevan retarget y regenerar *todas* las librerías con ese script las deja con huesos `Skeleton3D:mixamorig_*` en vez de `%GeneralSkeleton:*`; los clips nuevos se inyectaron en las librerías `creature` y `loose` existentes sin reconstruirlas.
