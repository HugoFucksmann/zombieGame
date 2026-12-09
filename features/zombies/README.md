# features/zombies/

Simulación de zombis y hordas en 3 niveles (`SimLod.Tier`) para 200+ entidades simultáneas, con comportamiento táctico y superación de obstáculos.

## Capas

- `logic/`:
  - `ZombieStateMachine`: estados `IDLE`, `WANDER`, `INVESTIGATE`, `CHASE`, `ATTACK`, `KNOCKED_DOWN`, `GETTING_UP`, `DEAD`, `VAULTING`, `CROSSING`, `PIT_TRAPPED`.
  - `ZombieRecord`: estado puro persistible (posición, vida, desmembramiento, LOD, rol táctico, agilidad, rol en barrera, foso y trayectoria).
  - `ZombieSpatialGridLogic`: grilla hash 2D `O(N)` para separación (`NEAR`/`MID`) y presión grupal detrás de obstáculos.
  - `ZombieBarrierPressureLogic`: asigna máx. `2` atacantes por celda de contacto, encola extras, calcula presión ponderada (`common=1`, `tank=3`), umbral cuadrático `U(h) = U_reja × (h/2)²`, histéresis (`< 50%`) y cruce periódico a `CROSSING`.
  - `ZombieTacticsLogic`: reparto de objetivos por roles (frente, flancos, retaguardia) y quiebres de flanqueo.
  - `ZombieSteeringLogic`: navegación táctica, rodeo de muros, detector de atasco y respeto de zona segura en `WANDER`.
  - `ZombieVaultLogic`: superación de `GROUP_CLIMBABLE_OBSTACLE` del mundo (`VAULTING`) y trayectoria de cruce sobre barreras de base/medio muro (`CROSSING` sin colisión y caída de `2.0 s` al aterrizar salvo inmunes).
  - `ZombieDamageLogic`: daño zonal (`HitZone`: cabeza/cuerpo/piernas, sin penalización de piernas en perfil `crawler`), bonificaciones a enemigos sin alertar o con salud máxima, resultados cuerpo a cuerpo (desmembramiento, derribo, muerte instantánea), retroceso, raycast en `MID` y transición a muerte.
  - `ZombiePerceptionLogic`: detección visual (con altura de ojos escalada por arquetipo y postura `crawler`) y por proximidad modulada por clima (`visibility_factor`), fase día/noche y estado de linterna, selección de objetivo por menor costo de ruta (`BaseNavGraphLogic`), confirmación gradual (`awareness`), grito de horda (`SHOUT_RADIUS = 14 m`), ruido, foco de apuntado y alcance real de ataque (con filtro vertical para actores sobre andamio).
  - `ZombieThreatLogic`: cálculo compartido de amenaza híbrida (día de mundo + nivel del superviviente activo + noche) para escalar vida, daño, velocidad y proporción de arquetipos especiales en tiempo real y en el simulador de balance.
  - `ZombieAiLogic`: paso individual por estado (`VAULTING`, `CROSSING`, `PIT_TRAPPED`, `KNOCKED_DOWN`, `GETTING_UP`, `ATTACK`, `CHASE`, `INVESTIGATE`, `WANDER`), cruce inmediato por `Medio muro` con desgaste, rutas del grafo compartido, escalado dinámico de velocidad/daño y movimiento ligero `MID`/`FAR` con rodeo de muros (`resolve_light_move`).
  - `ZombieClipLogic`: mapeo puro del estado del zombi a claves de clip de animación.
  - `ZombieSimLogic`: coordinador LOD (`NEAR`/`MID`/`FAR`), registro de arquetipos, grilla espacial, grafo compartido (`nav_graph` con bordes y fosos), presión en barreras, contexto de amenaza, cálculo de cercanía de horda, colas de eventos y serialización (`to_dict`/`from_dict`).
  - `ZombieBallisticsTracker`: estado puro de stats/categorías de tiradores, multiplicadores de headshot (incluyendo objetivo a vida llena) y daño contra enemigos sin alertar, además del registro acotado de zombis `MID` perforados.
  - `ZombieChunkDirectorLogic`: población determinista por chunk/peligro y amenaza activa, exclusión temporal de spawn inicial independiente de `safe_zone_radius`, cuotas persistentes con enfriamiento de repoblación y reciclaje seguro de zombis no alertados al descargarse un chunk.
- `components/`:
  - `ZombieObstacleSensor`: sondas físicas escalonadas en `NEAR` con altura de cintura/pecho ajustada al arquetipo.
  - `ZombieLightMoveBlocker`: corrector de movimiento `MID`/`FAR` contra muros sin colisión física.
  - `ZombieNearPool`: administración de pool de instancias `ZombieActor3D` en `NEAR` y destellos de impacto.
  - `ZombieActor3D`: `CharacterBody3D` en pool para `NEAR` (publica `alerted` y `attacking`).
  - `ZombieClipDriver`: adaptador de reproducción de clips esqueléticos sobre `AnimationPlayer` a partir de `ZombieClipLogic`.
  - `ZombieCombatEventHandler`: traduce eventos de combate (melee con `attacker_id`, `damage_requested`, disparos, proyectiles que perforan zombis `MID`, puntería y limpieza por cambio/muerte con `clear_shooter_aim` y stats del tirador) en daño sobre `ZombieSimLogic`; es dueño del catálogo de armas, ataques melee recientes y `ZombieBallisticsTracker`.
  - `ZombieMultiMeshRenderer`: render por lotes `MultiMeshInstance3D` para `MID` con siluetas por arquetipo (`common`, `tank`, `crawler`, `long`).
  - `MutantSurfaceSetup`: acabado de materiales de los mutados (GLB de `tools/blender/build_mutant_pustule.py`): SSS y clearcoat en piel, color por vértice y brillo en granos/ojos/dientes. Se aplica al instanciar el modelo en `ZombieActor3D`. También cubre los mutados dermatológicos (`tools/blender/build_mutant_derm.py --build thin|fat|long|crawler|ghoul|grinner`); una malla `MutantEyesGlow` (necrófago) recibe emisión naranja.
- `nodes/`: `ZombieService` (carga `horde_config.tres` y los 4 arquetipos desde `GameDataCatalog`, orquesta `ZombieNearPool`, `ZombieMultiMeshRenderer`, `ZombieCombatEventHandler` (`combat`), `ZombieChunkDirectorLogic`, simulación por tiers, zona segura/navegación de base y `export_state`/`import_state`).

## Eventos (`EventBus`)

- **Escucha**: `noise_emitted`, `melee_attack_performed`, `melee_outcome_triggered`, `damage_requested`, `mid_hitscan_requested`, `projectile_segment_stepped`, `aim_state_changed`, `character_switched`, `character_progressed`, `character_died_permanently`, `world_time_updated`, `weather_changed`, `world_chunk_loaded`, `world_chunk_lod_changed`, `world_chunk_unloaded`, `base_nav_edges_synced`, `base_nav_cells_synced`, `base_zone_changed`, `pit_trap_triggered`, `world_state_reset`.
- **Emite**: `damage_requested` (ataques melee y desgaste sobre estructuras de base), `hit_confirmed`, `melee_outcome_confirmed`, `mid_shot_hit`, `projectile_mid_hit`, `entity_died`, `kill_confirmed`, `horde_proximity_updated`, `noise_emitted` (`barrier_impact`).

## Modelos esqueléticos (NEAR)
- Los 4 arquetipos (`common`, `tank`, `crawler`, `long`) declaran su lista `variants` y su `clip_profile`/`visual_scale` directamente en `data/zombies/*.tres`:
  - `common` (4): `mutant_thin`, `mutant_derm_thin`, `mutant_derm_ghoul`, `mutant_v2_host`.
  - `tank` (2): `mutant_derm_fat`, `mutant_fat`.
  - `crawler` (1, extensible agregando `.tres` al array `variants`): `mutant_derm_crawler`.
  - `long` (5): `mutant_long`, `mutant_long_nude`, `mutant_long_boil`, `mutant_derm_long`, `mutant_derm_grinner`.
  La variante se guarda por `ZombieRecord.variant_id`; `variant_index` es solo el índice resuelto en runtime al importar, y un id desconocido cae a una variante válida del mismo arquetipo.
- Los pies se apoyan en el suelo midiendo la malla deformada con `SkinnedBounds.lowest_y` (pose de reposo `idle` del perfil).
- `ZombieVariantData.model_path` apunta a un `.glb` rigueado (`assets/models_v3/zombies/mutant_*.glb`, generados con los scripts `tools/blender/build_mutant_*.py`).
  Si está vacío se usa el cuerpo de cajas. `ZombieActor3D` instancia el modelo de su variante al activarse (cache por actor).
- `ZombieClipDriver` elige el clip (librerías `scary_zombie`, `creature` para el tank, `loose`, `pro_rifle`) según `ZombieRecord.ai_state`,
  `clip_profile`, velocidad, desmembrado y presión contra obstáculos. Los niveles MID siguen usando MultiMesh de cajas por arquetipo.
