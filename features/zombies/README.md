# features/zombies/

Módulo de zombis y hordas con simulación escalable en 3 niveles (`SimLod.Tier`) para soportar 200+ entidades simultáneas, comportamiento táctico grupal y desborde sobre barricadas bajas.

## Capas

- `logic/`:
  - `ZombieStateMachine` (`IDLE`, `WANDER`, `INVESTIGATE`, `CHASE`, `ATTACK`, `KNOCKED_DOWN`, `GETTING_UP`, `DEAD`, `VAULTING`).
  - `ZombieRecord`: estado puro persistible en memoria (posición, vida, desmembramiento, nivel LOD, rol táctico, agilidad, detección de atasco y trayectoria de salto).
  - `ZombieSpatialGridLogic`: grilla hash 2D `O(N)` para separación anti-aglomeración (`NEAR`/`MID`) y conteo de presión colectiva detrás del frente.
  - `ZombieTacticsLogic`: asignación equilibrada por `target_id` (frente, flancos, retaguardia), reasignación ante muerte/cambio de objetivo y quiebres laterales para ágiles.
  - `ZombieSteeringLogic`: dirección táctica, rodeo de muros con ventana de compromiso, detector de atasco y preservación estricta de zona segura en `WANDER`.
  - `ZombieVaultLogic`: vuelco sobre obstáculos escalables (`GROUP_CLIMBABLE_OBSTACLE`): choque, remonte hasta el borde, vuelco y caída (`SteeringNavUtils.compute_tumble_position`, sin salto balístico). Si la altura medida por la sonda es `<= max_hop_height` del arquetipo (obstáculo medio) el zombi lo cruza solo tras `hop_hesitation_sec` (menos si hay multitud detrás) y ni siquiera los flanqueadores lo esquivan; entre esa altura y el techo duro `max_climb_height` solo trepa si su alcance llega al borde (`max_hop_height` + `agile_climb_bonus` si es ágil + `pile_height_per_zombie` por cada zombi apilado detrás, hasta `pile_max_count`); más alto que el techo, o un muro sin el grupo `climbable`, nunca se cruza. Los altos alargan el vuelco (`climb_duration_scale_max`) y las caídas desde más de `hard_fall_height` siempre derriban y cuestan más levantarse. Al iniciar el vuelco se encola un choque (`drain_barrier_events`) que `ZombieService` publica como `noise_emitted` (tipo `barrier_impact`, sin `source_id`) con radio según `obstacle_kind` (`barrier_noise_*`) y enfriamiento global; alerta a otros zombis hacia el obstáculo. Los zombis que presionan contra un obstáculo que van a superar se abalanzan con los brazos arriba. Termina casi siempre derribado (`vault_stumble_knockdown_chance`) y se levanta.
  - `ZombieSimLogic`: coordinador puro de LODs, detección, daño zonal, ruido y paso táctico de la horda.
    - Detección gradual: un avistamiento nuevo sube `awareness` (0.35–1.2 s según distancia y sigilo; instantáneo dentro del rango de proximidad). Mientras tanto el zombi investiga con cautela. Ruido o daño lo alertan al instante.
    - Búsqueda: al llegar a un punto de investigación sin hallar a nadie, el zombi gira sobre sí mismo `SEARCH_DURATION` (2,5 s) antes de volver a vagar.
    - Caídas: un vuelco desde más de `hard_fall_height` hace `fall_damage_per_meter` por metro sobrante; si muere, el servicio emite `entity_died` (`drain_fall_deaths`).
    - MID/FAR sin colisión física: `ZombieSimLogic.move_blocker` (inyectado por `ZombieService`, rayo a 0,9 m) los frena contra muros y los deja cruzar vallas/barricadas.
    - Zombis pesados (`steps_over_obstacles`, p. ej. el tanque): no se vuelcan. Si el obstáculo se prolonga menos de `step_around_max_extent` (4,5 m) por algún lado lo rodean; si es largo lo pasan por encima a zancadas (`compute_step_over_position`, `vault_graceful`), sin derribo, ruido ni daño. Los zombis MID/FAR que chocan de frente contra un muro se desvían hacia un lado comprometido (`LIGHT_DETOUR_COMMIT`).
    - Metadatos publicados en el actor NEAR: `alerted` y `attacking` (los usan los compañeros para elegir objetivos).
    - Grito de horda: al confirmar un avistamiento, los zombis a menos de `SHOUT_RADIUS` (14 m) que no están en combate van a investigar esa posición.
    - Sin contacto visual el zombi va a la última posición vista (no sigue la posición real); si caduca la alerta o llega, investiga y se rinde. NEAR, MID y FAR respetan la línea de visión.
- `components/`:
  - `ZombieObstacleSensor`: sondas escalonadas con presupuesto configurable por frame en rango `NEAR` para distinguir muros altos vs rejas salteables y validar aterrizaje libre.
  - `ZombieActor3D`: `CharacterBody3D` pooled para nivel `NEAR` con variantes visuales, poses de arrastre/derribo/salto y caída al suelo si muere en el aire.
  - `ZombieMultiMeshRenderer`: renderizado por lotes `MultiMeshInstance3D` para nivel `MID` sin nodos ni colisiones.
- `nodes/`:
  - `ZombieService`: carga `horde_config.tres`, coordina el pool `NEAR`, el lote `MID`, raycasts a distancia `MID`, foco de apuntado y comunicación por `EventBus`.

## Eventos

- **Escucha**: `EventBus.noise_emitted`, `EventBus.melee_attack_performed`, `EventBus.melee_outcome_triggered`, `EventBus.damage_requested`, `EventBus.shot_fired`, `EventBus.aim_state_changed`, `EventBus.world_state_reset`.
- **Emite**: `EventBus.damage_requested` (ataques cuerpo a cuerpo de zombis), `EventBus.hit_confirmed`, `EventBus.entity_died` y `EventBus.zombie_state_changed`.
