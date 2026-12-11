# core/

Única capa compartida permitida entre todos los módulos de `res://features/`.

## Reglas

- `core/` **no** depende de `features/`. De `data/` solo lee el catálogo de armas (`GameDataCatalog`, `RangedWeaponData`, `WeaponModelSpec`) en `HumanoidRigBuilder` y el modelo por defecto en `HumanoidActorVisual3D`; no añadir más dependencias de `data/`.
- La comunicación entre módulos ocurre mediante señales en `EventBus` e IDs (`StringName`).
- La lectura de controles está aislada en `InputActions` -> `PlayerInputFrame`.

## Contrato de actores

Los nodos de jugador, acompañantes y mutados se leen desde otros módulos solo con los lectores de `EntityTags` (`is_actor_dead`, `is_actor_invulnerable`, `get_actor_current_hp`, `get_actor_aim_forward`, `get_actor_stealth_visibility`, `is_actor_flashlight_on`). Cada actor expone esas propiedades planas: `is_dead`, `is_invulnerable`, `current_hp`, `aim_forward_dir`, `stealth_visibility_mult`, `flashlight_on` (si falta una, el lector devuelve un valor neutro). Nadie fuera del módulo dueño entra a sus componentes internos (p. ej. `health_component`).

Otros acuerdos de escena por grupo: `GROUP_SELF_INTERACTABLE` (objeto con su propia interacción `[E]`; la base no elige una puerta al apuntarlo) y `GROUP_QUALITY_SCALED_VIEWPORT` (viewports que siguen el ajuste de calidad). El esquive del jugador se publica en `EventBus.dodge_performed(entity_id, position, direction)`. Mordidas: `mutant_grab_started` / `mutant_grab_ended` (mutados → víctima) y `grab_break_requested` (víctima → mutados); `headshot_confirmed` para la marca del HUD. `MeleeSwingClips` (clips `pro_melee`, ventanas de golpe, combo y empujón) lo comparten el jugador y `ClipMotionDriver`, que reproduce el golpe solo en el tren superior (salvo la patada) y la pose de forcejeo (`HumanoidActorVisual3D.set_grabbed`).

## Contrato de obstáculos

Mutados y compañeros evalúan obstáculos mediante `ObstacleProbeUtils`. El escenario solo declara el **tipo**; la **altura la mide la sonda**.

- Todo obstáculo sólido es un `StaticBody3D` en capa `EntityTags.LAYER_WORLD_SOLID` (`1`); las rejas atravesables por disparos/LOS usan `EntityTags.LAYER_BALLISTIC_TRANSPARENT` (`16`).
- **Escalable**: añadir al grupo `EntityTags.GROUP_CLIMBABLE_OBSTACLE` (vallas, barricadas, vehículos). Los muros sin ese grupo nunca se superan.
- **Metadato opcional**: `EntityTags.META_OBSTACLE_KIND` (`fence`, `barricade`, `vehicle`, `wall`) para sonido y reacciones.
- **Requisitos geométricos**: espesor ~`0,15–0,8 m`, espacio libre encima y zona de caída detrás (~`1,2 m`); altura medible hasta `2,4 m` (por encima reporta `TOO_TALL_HEIGHT` y no se supera).
- **Salida de la sonda**: bloqueos, `climbable`, `barrier_height`, `obstacle_kind`, `landing_pos`, `vault_landing_ok`, `landing_free`, `is_vaultable` (compatibilidad) y extensión lateral (`extent_left` / `extent_right`).
- **Verificación física**: `godot --headless --script res://tests/physics/obstacle_probe_check.gd`.

## Archivos

- `event_bus.gd` (Autoload `EventBus`): bus global de señales entre módulos (incluye `base_zone_changed`, `base_nav_edges_synced`, `base_nav_cells_synced`, `pit_trap_triggered`, `horde_proximity_updated`, `world_region_changed` y `world_chunk_profile_published`: zonas ocupadas de un chunk como `(x, z, radio)` y multiplicador de población del distrito, emitidos justo antes de `world_chunk_loaded`).
- `signal_binder.gd` (`SignalBinder`): utilidad compartida para conectar/desconectar lotes de señales (`[Signal, Callable]`) de forma segura.
- `entity_tags.gd` (`EntityTags`): capas/máscaras compartidas (`LAYER_WORLD_SOLID`, `LAYER_BALLISTIC_TRANSPARENT`, `MASK_ACTOR_MOVE_ENV`), grupos de escena (`GROUP_TRANSIENT_FX`, `GROUP_HAZARD_TRAP`, obstáculos, actores), metadatos (`entity_id`, `structure_id_ref`, `alerted`, `attacking`, `threat_id`, `obstacle_kind`, `hazard_radius`, `hazard_half_extent`), consulta unificada en escena (`find_actor_by_id` / `is_allied_actor_id`), fuente `SOURCE_HIGH_WALL_COLLAPSE`, lectores tipados del contrato de actores, tipos en `entity_died`, órdenes de acompañantes y métricas compartidas de postura/sigilo/pasos.
- `id_generator.gd` (`IdGenerator`): generador de IDs únicos por prefijo con serialización para guardado.
- `world_ground.gd` (`WorldGround`): punto único de altura del suelo del mundo (`sample_y`, hoy plano). Lo usan el generador de chunks y la aparición de mutados; al añadir relieve solo cambia esto y el suelo de `features/world/`.
- `sim_lod.gd` (`SimLod`): clasificación de simulación en 3 niveles (`NEAR`, `MID`, `FAR`) con histéresis y distancias planas (`flat_distance`, `flat_distance_sq`).
- `player_input_frame.gd` (`PlayerInputFrame`): instantánea de entrada desacoplada de `Input` y serializable.
- `input_actions.gd` (`InputActions`): acciones de entrada (combate, inventario `[I]`, interacción `[E]`, mando `[C]`, pausa `[ESC]`, slots `1-8`), registro en `InputMap` y lectura a `PlayerInputFrame`.
- `math_utils.gd` (`MathUtils`): suavizado independiente de FPS, utilidades vectoriales planas y serialización `Vector3` <-> `Array`.
- `steering_nav_utils.gd` (`SteeringNavUtils`): rodeo de muros, evasión de trampas (`compute_hazard_avoid_steer`), desempate determinista por ID (`hash_turn_dir`), detección de atasco, separación y trayectorias de vuelco/zancada.
- `base_nav_graph_logic.gd` (`BaseNavGraphLogic`): grafo de navegación 2D compartido sobre celdas de `2.0 m` y bordes/aristas con costo (Dijkstra inverso por objetivo vivo, penalización a medias de celdas de foso, salida óptima de foso, mapeo de actores elevados a celda inferior y consultas de cruce/cola).
- `obstacle_probe_utils.gd` (`ObstacleProbeUtils`): sondas físicas calibradas (`DEFAULT_WAIST_Y = 0.30`), obstáculos escalables (`is_climbable_collider`), línea de visión (`has_line_of_sight`), raycasts unificados (`cast_ray` / `cast_env_ray`) y rayo al centro de cámara (`get_camera_center_ray` / `cast_camera_center_ray`).
- `ui_palette.gd` (`UiPalette`): paleta centralizada oscura mate (carbón/obsidiana/acero), tokens ahumados horror y ranuras transparentes.
- `ui_fonts.gd` (`UiFonts`): jerarquía tipográfica PC (`Display`, `Header`, `Body`, `Numeric`) con `SystemFont` condensado y `FontVariation`.
- `ui_shaders.gd` (`UiShaders`): fábrica cacheada de shaders nativos 2D (`canvas_item`) para paneles ahumados, viñeta/niebla horror, viñeta reactiva de daño/baja vida/proximidad de horda y fondos vivos.
- `ui_icons.gd` (`UiIcons`): librería nativa de íconos vectoriales SVG cacheados a `ImageTexture` con transparencia alpha y mapeo compartido de órdenes (`get_order_icon_id`).
- `ui_chrome.gd` (`UiChrome`): cabeceras editoriales con línea, divisores horizontales (`make_divider_rule`), badges keycap y chips ícono+tecla (`make_icon_key_chip`), botones de cierre/ícono, capas ahumadas/atmosféricas y ranuras tácticas (`draw_tactical_slot`).
- `ui_segmented_stat_bar.gd` (`UiSegmentedStatBar`): barra graduada segmentada nativa.
- `ui_horror_menu_button.gd` (`UiHorrorMenuButton`): botón de menú con gradiente lateral y barra de acento.
- `ui_tab_strip.gd` (`UiTabStrip`): barra horizontal de pestañas con atajos `[Q/E]` y acento carmesí activo.
- `ui_tactical_slider.gd` (`UiTacticalSlider`): deslizador minimalista con soporte de ratón, rueda y teclado.
- `weapon_model_registry.gd` (`WeaponModelRegistry`): construye y ajusta los `.glb` de armas (ruta, largo, punto de agarre, `heavy_forward`, `flip`) a partir del `model_spec` (`WeaponModelSpec`) de cada arma en `data/weapons/`; los overrides por `weapon_id` (`set_override`, rack de armas de dev) tienen prioridad sobre el spec; con `auto_orient` endereza modelos guardados con rotación arbitraria.
- `weapon_model_fit_logic.gd` (`WeaponModelFitLogic`): lógica pura que calcula la transformación para llevar un modelo de orientación/escala arbitrarias a la convención del rig (cañón/hoja hacia -Z, empuñadura en el origen) y `principal_axes` (PCA) para enderezar modelos rotados.
- `ui_portrait_ring.gd` (`UiPortraitRing`): marco circular vectorial nativo con aro radial horario de vida opcional.
- `game_settings.gd` (`GameSettings`): persistencia (`user://settings.cfg`), registro idempotente de buses (`ensure_audio_buses` para `Master`/`SFX`/`Ambient`/`Music`/`UI`) y aplicación en runtime de ajustes de vídeo, audio, sensibilidad, inversión de eje Y, sacudida de cámara y atajos HUD.
- `dark_theme_factory.gd` (`DarkThemeFactory`): tema visual nativo (`StyleBoxFlat` + fondos oscuros atmosféricos) y carga segura de retratos, íconos, miniaturas y texturas de entorno 3D.
- `humanoid_rig_builder.gd` (`HumanoidRigBuilder`): constructor procedural compartido de supervivientes, armadura y armas 3D.
- `humanoid_actor_visual_3d.gd` (`HumanoidActorVisual3D`): nodo visual compartido para jugador y acompañantes (`.glb` con `Skeleton3D` + clips Mixamo o fallback procedural, anclaje de armas y eventos de pisada).
- `humanoid_motion_driver.gd` (`HumanoidMotionDriver`): animación procedural sobre rig de pivotes.
- `skeleton_pose_driver.gd` (`SkeletonPoseDriver`): cálculo de poses procedurales sobre `Skeleton3D` humanoide (usado en `scenes/dev/character_preview.gd`).
- `skeletal_character_rig.gd` (`SkeletalCharacterRig`): cargador de modelos `.glb` con `Skeleton3D` y puntos de anclaje (`hand_mount`, `back_mount`, `flashlight_mount`, `muzzle`).
- `skinned_bounds.gd` (`SkinnedBounds`): mide el punto más bajo (`lowest_y`) de una malla ya deformada por el esqueleto, para apoyar modelos en el suelo con la pose de animación.
- `clip_selection_logic.gd` (`ClipSelectionLogic`): mapeo puro de velocidad, postura y dirección a nombres de clips de animación Mixamo.
- `clip_motion_driver.gd` (`ClipMotionDriver`): reproducción manual de clips Mixamo sobre `Skeleton3D` (locomoción, recarga, melee, esquive y eventos de pisada).
- `combat_stats_snapshot.gd` (`CombatStatsSnapshot`): parser unificado de `character_effective_stats_updated`, multiplicadores por categoría de arma (`fire_rate_mult`, `magazine_size_mult`, `max_range_mult`, `pellets_bonus`, `headshot_damage_mult`, `ranged_pierce_count`), perks situacionales/velocidad de curación y delta de vida máxima.
- `combat_ballistics_utils.gd` (`CombatBallisticsUtils`): preparación compartida de parámetros de disparo (`prepare_ranged_shot_params`), despacho unificado de proyectiles/hitscan (`dispatch_projectile_shot`, `fire_hitscan_pellet`), resolución de raycasts hitscan con perforación (`pierce_count`), puente a `mid_hitscan_requested`/`mid_shot_hit`, dispersión y constantes/compensación de proyectiles.
- `ranged_weapon_runtime.gd` (`RangedWeaponRuntime`): estado puro de cargador, cadencia, recarga con reserva, seguimiento de disparos post-recarga/bajo cargador, multiplicadores de árbol por categoría y stats efectivos de arma a distancia (sin depender de `data/`).
- `melee_combat_utils.gd` (`MeleeCombatUtils`): funciones puras de arco, costo de stamina, enfriamiento y tiradas especiales cuerpo a cuerpo.
- `loadout_snapshot_utils.gd` (`LoadoutSnapshotUtils`): interpretación unificada del diccionario `character_loadout_updated` (ranuras, mods, cargador, reserva y medicinas).

## `traversal/` — cruces cinemáticos compartidos
- `TraversalMotion`: curvas puras (arco, paso erguido, vuelco) `(inicio, fin, altura, progreso) -> posición`.
- `TraversalState`: estado de un cruce en curso (inicio/fin/progreso/duración/estilo) con guardado; lo llevan mutados (`MutantRecord.traversal`) y acompañantes. Base para trepa, escaleras verticales y enlaces de traversal.
- `TraversalLinkFeed`: mantiene un `TraversalRegistry` al día escuchando `EventBus` (`traversal_changed`, descarga de chunks, reinicio) (mutados y jugador usan uno cada uno).
- `TraversalInteractionLogic`: qué enlace tiene al alcance un actor controlado a mano y qué `[E]` mostrar. El jugador lo usa en `PlayerCombatController` (`interact_pressed` en `PlayerInputFrame`, aviso por `EventBus.interact_prompt_changed`); el cruce va animado (`ClipSelectionLogic.traversal_clip`) y sin física.
- `TraversalLink` (rampa, vault, izado, escalera, caída) y `TraversalSurface` (superficie caminable elevada: rectángulo orientado a una altura), publicados juntos por `EventBus.traversal_changed`. Un enlace `survivors_only` (escalera del andamio, bloques de la ciudad) solo lo usan supervivientes (`TraversalAbility.is_survivor`).
- `TraversalBlockLinks`: izado desde el suelo y caída desde arriba por cada cara libre de un bloque macizo (uno cada 1,5 m), según su altura (escalón < 0,45 m, izado ≤ 2,6 m, caída ≤ 4 m) y si cabe alguien arriba.
- `TraversalRegistry`: enlaces y superficies por chunk, índice espacial (rejilla de `CELL_M` para enlaces, superficies y rampas), `surface_at` y `support_height` (altura de apoyo para la simulación sin física) y la caché de rutas.
- `TraversalRouter`: ruta de varios saltos sobre el grafo (nodos = extremos de enlace; aristas = el enlace o caminar dentro del mismo nivel, que es la misma superficie o franja de altura). Campo de distancias por objetivo (Dijkstra inverso) cacheado y compartido por todos los que persiguen a ese objetivo; fuera de `ROUTE_RADIUS_M` se va en plano.
- `TraversalPlanner.plan`: traduce el siguiente paso de la ruta a una acción (`link` = cruzar ya, `waypoint` = ir allí); vallas a nivel en el camino se cruzan al llegar.
- `TraversalMotion.mantle`: izado (agarre, subida pegada al borde, avance encima). Un cruce por enlace es siempre "controlado" (sin vuelco ni derribo).
- `TraversalAbility`: lo que un actor sabe usar (borde máximo de vault/izado, escaleras, caída máxima); `TraversalPlanner.plan` lo recibe. Curvas nuevas: `ladder` (sube en vertical con vaivén por peldaño) y `drop` (salto hacia fuera y caída libre).
