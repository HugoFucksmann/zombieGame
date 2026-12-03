# Animaciones (Mixamo)

- `mixamo/<pack>/*.fbx`: clips originales sin skin (esqueleto `mixamorig:*`). `basic_shooter/X Bot.fbx` es el maniquí de referencia (único; los duplicados se eliminaron).
  Packs: `pro_rifle` (49), `pro_longbow` (39), `pistol` (20), `basic_shooter` (16), `scary_zombie` (12), `creature` (19), `loose` (8 sueltos).
- Cada FBX se importa con `mixamo_bonemap.tres` (BoneMap humanoide) → los tracks quedan con nombres Godot (`%GeneralSkeleton:Hips`, `LeftUpperArm`…).
- Los modelos propios rigueados (p. ej. `models_v3/characters/breacher_rigged.glb`) se importan con `humanoid_identity_bonemap.tres`
  (nodo `Skeleton/Skeleton3D`) para que el rest-fixer los normalice y los clips se apliquen directo.
- `libs/<pack>.res`: `AnimationLibrary` por pack (loop en locomoción/idle). Regenerar: `godot --headless --path . -s tools/build_anim_libraries.gd`; BoneMaps: `tools/make_bonemap.gd`.
- Previsualizar: `scenes/dev/anim_preview.tscn` (`-- --lib=pro_rifle --clips=walk_forward --out=DIR`).

Prioridad sugerida por estado: jugador con rifle → `pro_rifle`; pistola → `pistol`; arco/ballesta → `pro_longbow`;
fusil sin apuntar/recarga/granada/golpe → `basic_shooter`; zombis comunes → `scary_zombie`; tank/élite → `creature`.
Faltan (no hay en los packs): melee con arma, agacharse con pistola corriendo, trepar.
