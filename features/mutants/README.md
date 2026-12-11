# features/mutants/

Simulación de mutados y hordas en 3 niveles (`SimLod.Tier`) para 200+ entidades simultáneas, con comportamiento táctico y superación de obstáculos.

## Capas

- `logic/`:
  - `MutantStateMachine`: estados `IDLE`, `WANDER`, `INVESTIGATE`, `CHASE`, `ATTACK`, `KNOCKED_DOWN`, `GETTING_UP`, `DEAD`, `VAULTING`, `CROSSING`, `PIT_TRAPPED`, `PILED`, `ANCHORED` (estos dos, "sostenidos" por la pila: `is_held`) y `BITING` (agarrado a su víctima mordiéndola).
  - `MutantGrabLogic`: mordidas. Un ataque que conecta puede ser un agarre (`grab_chance` del arquetipo, nunca a quien esquiva, un mordedor por objetivo): el mutado se arrima, mira a la víctima y muerde `bite_damage_per_sec` en mordiscos cada `bite_tick_sec` hasta que la víctima se zafa (sale despedido y cae), lo derriban o matan, se separan (> 2.4 m) o pasan `grab_max_sec`. Tras soltar no reagarra en 2.5 s. La mordida no se guarda (al cargar vuelve a perseguir). El tanque (`can_grab = false`) solo golpea.
  - `MutantRecord`: estado puro persistible (posición, vida, desmembramiento, LOD, rol táctico, agilidad, rol en barrera, foso y trayectoria).
  - `MutantSpatialGridLogic`: grilla hash 2D `O(N)` para separación (`NEAR`/`MID`) y presión grupal detrás de obstáculos.
  - `MutantBarrierPressureLogic`: asigna máx. `2` atacantes por celda de contacto, encola extras, calcula presión ponderada (`common=1`, `tank=3`), umbral cuadrático `U(h) = U_reja × (h/2)²`, histéresis (`< 50%`). Con la pila activa informa la cara (`MutantWallFace`) y su cola a `MutantPileLogic`; los apilados siguen sumando presión.
  - `MutantPileLogic` / `MutantWallFace`: pila física de cuerpos contra un muro (ver "Pila contra muros").
  - `MutantTacticsLogic`: reparto de objetivos por roles (frente, flancos, retaguardia) y quiebres de flanqueo.
  - `MutantSteeringLogic`: navegación táctica, rodeo de muros, detector de atasco y respeto de zona segura en `WANDER`.
  - `MutantVaultLogic`: superación de `GROUP_CLIMBABLE_OBSTACLE` del mundo (`VAULTING`) y trayectoria de cruce sobre barreras de base/medio muro (`CROSSING` sin colisión y caída de `2.0 s` al aterrizar salvo inmunes).
  - `MutantDamageLogic`: daño zonal (`HitZone`: cabeza/cuerpo/piernas, sin penalización de piernas en perfil `crawler`), bonificaciones a enemigos sin alertar o con salud máxima, resultados cuerpo a cuerpo (desmembramiento, derribo, muerte instantánea), retroceso, raycast en `MID` y transición a muerte.
  - `MutantPerceptionLogic`: detección visual (con altura de ojos escalada por arquetipo y postura `crawler`) y por proximidad modulada por clima (`visibility_factor`), fase día/noche y estado de linterna, selección de objetivo por menor costo de ruta (`BaseNavGraphLogic`), confirmación gradual (`awareness`), grito de horda (`SHOUT_RADIUS = 14 m`), ruido, foco de apuntado y alcance real de ataque (con filtro vertical para actores sobre andamio).
  - `MutantThreatLogic`: cálculo compartido de amenaza híbrida (día de mundo + nivel del superviviente activo + noche) para escalar vida, daño, velocidad y proporción de arquetipos especiales en tiempo real y en el simulador de balance.
  - `MutantAiLogic`: paso individual por estado (`VAULTING`, `CROSSING`, `PIT_TRAPPED`, `KNOCKED_DOWN`, `GETTING_UP`, `ATTACK`, `CHASE`, `INVESTIGATE`, `WANDER`), cruce inmediato por `Medio muro` con desgaste, rutas del grafo compartido, escalado dinámico de velocidad/daño y movimiento ligero `MID`/`FAR` con rodeo de muros (`resolve_light_move`).
  - `MutantClipLogic`: mapeo puro del estado del mutado a claves de clip de animación.
  - `MutantSimLogic`: coordinador LOD (`NEAR`/`MID`/`FAR`), registro de arquetipos, grilla espacial, grafo compartido (`nav_graph` con bordes y fosos), presión en barreras, contexto de amenaza, cálculo de cercanía de horda, colas de eventos y serialización (`to_dict`/`from_dict`).
  - `MutantBallisticsTracker`: estado puro de stats/categorías de tiradores, multiplicadores de headshot (incluyendo objetivo a vida llena) y daño contra enemigos sin alertar, además del registro acotado de mutados `MID` perforados.
  - `MutantChunkDirectorLogic`: población determinista por chunk/peligro y amenaza activa, exclusión temporal de spawn inicial independiente de `safe_zone_radius`, nunca aparece dentro de las zonas ocupadas del chunk (edificios, coches, troncos, obstáculos: `world_chunk_profile_published`), escala la población del chunk con el multiplicador de su distrito (`set_chunk_profile`), altura de aparición de `WorldGround`, cuotas persistentes con enfriamiento de repoblación y reciclaje seguro de mutados no alertados al descargarse un chunk.
- `components/`:
  - `MutantObstacleSensor`: sondas físicas escalonadas en `NEAR` con altura de cintura/pecho ajustada al arquetipo.
  - `MutantLightMoveBlocker`: corrector de movimiento `MID`/`FAR` contra muros sin colisión física.
  - `MutantNearPool`: administración de pool de instancias `MutantActor3D` en `NEAR` y destellos de impacto.
  - `MutantActor3D`: `CharacterBody3D` en pool para `NEAR` (publica `alerted` y `attacking`).
  - `MutantClipDriver`: adaptador de reproducción de clips esqueléticos sobre `AnimationPlayer` a partir de `MutantClipLogic`.
  - `MutantCombatEventHandler`: traduce eventos de combate (melee con `attacker_id`, `damage_requested`, disparos, proyectiles que perforan mutados `MID`, puntería y limpieza por cambio/muerte con `clear_shooter_aim` y stats del tirador) en daño sobre `MutantSimLogic`; es dueño del catálogo de armas, ataques melee recientes y `MutantBallisticsTracker`.
  - `MutantMultiMeshRenderer`: render por lotes `MultiMeshInstance3D` para `MID` con siluetas por arquetipo (`common`, `tank`, `crawler`, `long`).
  - `MutantSurfaceSetup`: acabado de materiales de los mutados (GLB de `tools/blender/build_mutant_pustule.py`): SSS y clearcoat en piel, color por vértice y brillo en granos/ojos/dientes. Se aplica al instanciar el modelo en `MutantActor3D`. También cubre los mutados dermatológicos (`tools/blender/build_mutant_derm.py --build thin|fat|long|crawler|ghoul|grinner`); una malla `MutantEyesGlow` (necrófago) recibe emisión naranja.
- `nodes/`: `MutantService` (carga `horde_config.tres` y los 4 arquetipos desde `GameDataCatalog`, orquesta `MutantNearPool`, `MutantMultiMeshRenderer`, `MutantCombatEventHandler` (`combat`), `MutantChunkDirectorLogic`, simulación por tiers, zona segura/navegación de base y `export_state`/`import_state`).

## Eventos (`EventBus`)

- **Escucha**: `noise_emitted`, `melee_attack_performed`, `melee_outcome_triggered`, `damage_requested`, `mid_hitscan_requested`, `projectile_segment_stepped`, `aim_state_changed`, `character_switched`, `character_progressed`, `character_died_permanently`, `world_time_updated`, `weather_changed`, `world_chunk_profile_published`, `world_chunk_loaded`, `world_chunk_lod_changed`, `world_chunk_unloaded`, `traversal_changed`, `base_nav_edges_synced`, `base_nav_cells_synced`, `base_zone_changed`, `pit_trap_triggered`, `grab_break_requested`, `world_state_reset`.
- **Emite**: `mutant_grab_started`, `mutant_grab_ended` (mordidas), `headshot_confirmed` (disparo en la cabeza; el daño de `MID` también aplica la caída por distancia del arma), `damage_requested` (ataques melee y desgaste sobre estructuras de base), `hit_confirmed`, `melee_outcome_confirmed`, `mid_shot_hit`, `projectile_mid_hit`, `entity_died`, `kill_confirmed`, `horde_proximity_updated`, `noise_emitted` (`barrier_impact`).

## Modelos esqueléticos (NEAR)
- Los 4 arquetipos (`common`, `tank`, `crawler`, `long`) declaran su lista `variants` y su `clip_profile`/`visual_scale` directamente en `data/mutants/*.tres`:
  - `common` (4): `mutant_thin`, `mutant_derm_thin`, `mutant_derm_ghoul`, `mutant_v2_host`.
  - `tank` (2): `mutant_derm_fat`, `mutant_fat`.
  - `crawler` (1, extensible agregando `.tres` al array `variants`): `mutant_derm_crawler`.
  - `long` (5): `mutant_long`, `mutant_long_nude`, `mutant_long_boil`, `mutant_derm_long`, `mutant_derm_grinner`.
  La variante se guarda por `MutantRecord.variant_id`; `variant_index` es solo el índice resuelto en runtime al importar, y un id desconocido cae a una variante válida del mismo arquetipo.
- Los pies se apoyan en el suelo midiendo la malla deformada con `SkinnedBounds.lowest_y` (pose de reposo `idle` del perfil).
- `MutantVariantData.model_path` apunta a un `.glb` rigueado (`assets/models_v3/zombies/mutant_*.glb`, generados con los scripts `tools/blender/build_mutant_*.py`).
  Si está vacío se usa el cuerpo de cajas. `MutantActor3D` instancia el modelo de su variante al activarse (cache por actor).
- `MutantClipDriver` elige el clip (librerías `scary_zombie`, `creature` para el tank, `loose`, `pro_rifle`) según `MutantRecord.ai_state`,
  `clip_profile`, velocidad, desmembrado y presión contra obstáculos. Los niveles MID siguen usando MultiMesh de cajas por arquetipo.

## Objetivos en altura (pasarelas y rampas)
- **Contacto:** si el objetivo está más de 1,85 m sobre el mutado, la línea de visión mira a su vertical a la altura del mutado (`MutantPerceptionLogic.los_target_point`); el piso de la plataforma ya no corta la persecución.
- **Enlaces y superficies:** el mundo y la base publican por `traversal_changed` sus `TraversalLink` y `TraversalSurface` (`core/traversal`). En CHASE e INVESTIGATE, `TraversalPlanner` sobre el `TraversalRegistry` (`MutantSimLogic.traversal`) da el siguiente paso de la ruta de varios saltos (`TraversalRouter`): ir a la entrada del siguiente enlace o iniciar el cruce animado. Aplica en todos los LOD (en MID/FAR con un margen de alcance mayor, `LIGHT_LOD_REACH_BONUS_M`).
- La IA sigue siendo plana: no hay navegación vertical, solo estos waypoints.
- **Cruces por enlace (vault / izado):** en persecución, `TraversalPlanner.plan` puede ordenar iniciar un cruce (`MutantVaultLogic.start_link_traversal`, estado `VAULTING` con `TraversalState`) si el objetivo queda del otro lado y el borde no supera `MutantArchetypeData.link_max_edge_height_m` (0 = no los usa: tanque; reptador 0,9; común 2,2; largo 2,6). La animación fina (clips de izado) está pendiente: hoy reutiliza la pose de paso y la curva cinemática.
- **Escaleras verticales y caídas:** `MutantArchetypeData.can_use_ladders` y `max_drop_height_m` (común: escalera y 3 m; largo: escalera y 4 m; reptador: 1,5 m; tanque: solo caída de 3 m). La escalera se monta pegado a su pie (`TraversalPlanner.LADDER_START_DIST_M`) y dura ~0,9 s + altura/1,4 m/s. Una caída por encima de `hard_fall_height` hace daño y derriba. Pose de trepa en `MutantActor3D` (provisional; sin clips).

## Pila contra muros

Cuando la horda no puede pasar un muro, se amontona y trepa (`MutantPileLogic`, pura, paso en `MutantSimLogic._step_piles`).
- **Quién la pide.** En la base, `MutantBarrierPressureLogic` cuando la presión de una cara supera su umbral. En el mundo, cada mutado NEAR que empuja un obstáculo escalable más alto que su alcance solo (`MutantVaultLogic.world_pile_face`, hasta 2,4 m medidos); los que empujan el mismo tramo comparten cara.
- **Roles** (`MutantArchetypeData.pile_role`):
  - Cuerpo (común): se tumba contra el muro; suma `pile_body_height` (0,4 m). Las filas forman una rampa más alta junto al muro.
  - Escalón (tanque): se planta contra el muro y suma `pile_brace_height` (1,1 m); máx. 2.
  - Ancla (largo): si desde la cima de la pila alcanza el borde, se cuelga de él. Los demás suben por él como por una escalera (`LADDER`) y caen del otro lado. Prefiere anclarse a pasar solo cuando deja atrás a otros que no pueden trepar.
  - Trepador (reptador): +`pile_climber_bonus` de alcance; trepa primero y nunca se tumba.
- **Cuándo se trepa.** Con ancla, o si cima + salto del mutado ≥ altura del muro. La cima tiene techo `pile_max_height` (2,8 m): un muro de 4 m necesita tanque o largo.
- **Fin.** Sin nadie esperando, la pila se desarma de arriba abajo (cada uno trepa si puede) y el ancla pasa la última. Sin poder trepar se disuelve tras `pile_dissolve_sec`.
- **Daño.** Matar un cuerpo baja la pila; matar el ancla tira a los que suben por ella (derribo y daño de caída: eventos `pile_fall` / `pile_fall_death`). Escalar la pila genera ruido de impacto.
- **Guardado.** La pila no se guarda: un apilado se guarda persiguiendo y en el suelo.
- **NEAR.** El actor es cinemático mientras está sostenido. Clips: `pile` (cuerpo, gateo), `press` (escalón), `brace` (ancla, clip de escalera).
- **Prueba.** Estación 5 de `scenes/dev/traversal_range.tscn`, tecla H (horda mixta) o L (largo).

## Rodeo de obstáculos anchos

`MutantDetourLogic` (pura): seguimiento de pared estilo "bug" para coches, esquinas de edificio, muros largos y entrantes.
- **Cuándo empieza.** En NEAR, cuando el detector de atasco ve que el mutado no avanza y el cuerpo toca un muro. La normal la escribe `MutantActor3D` desde sus contactos en `MutantRecord.wall_normal`. No empieza si el atasco es entre mutados, ni ante rejas cruzables o estructuras de base, donde empujar es a propósito. Ante algo escalable sí rodea si no hay dónde caer del otro lado (un coche de costado) o si está fuera de su alcance y no tiene a nadie para apilarse. En MID/FAR empieza cuando `MutantAiLogic.resolve_light_move` choca; ahí la normal se estima con lo que el bloqueador anuló del avance.
- **Cómo rodea.** Camina a lo largo del muro siempre por el mismo lado y dobla sus esquinas curvándose hacia el último muro tocado. Solo cambia de lado tras varios atascos seguidos (esquina cerrada) y recuerda el lado unos segundos por si choca otra cara.
- **Cuándo termina.** Al perder el contacto, si el objetivo ya no queda detrás de ese muro, o al agotar su tiempo.
- **Límite.** No es búsqueda de caminos: un fondo de saco profundo se resuelve, pero lento.

## Altura en MID/FAR

Los registros sin cuerpo físico se asientan en su apoyo con `MutantAiLogic.settle_light_move`: la altura sale de `TraversalRegistry.support_height` (suelo, rampas publicadas y superficies elevadas a como mucho `STEP_UP_M` por encima). Así un mutado lejano sube la rampa de la pasarela y camina por su cubierta. Si en el destino no hay apoyo a su nivel (borde de la cubierta, estructura sin superficie publicada), no avanza: baja solo por un enlace. Al pasar de NEAR a MID/FAR un registro elevado (`y > PERCH_MIN_Y`) conserva su altura; uno a ras de suelo se asienta en `SIM_GROUND_Y`.
