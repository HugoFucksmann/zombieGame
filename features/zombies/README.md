# features/zombies/

Simulación de zombis y hordas en 3 niveles (`SimLod.Tier`) para 200+ entidades simultáneas, con comportamiento táctico y superación de obstáculos.

## Capas

- `logic/`:
  - `ZombieStateMachine`: estados `IDLE`, `WANDER`, `INVESTIGATE`, `CHASE`, `ATTACK`, `KNOCKED_DOWN`, `GETTING_UP`, `DEAD`, `VAULTING`.
  - `ZombieRecord`: estado puro persistible (posición, vida, desmembramiento, LOD, rol táctico, agilidad y trayectoria).
  - `ZombieSpatialGridLogic`: grilla hash 2D `O(N)` para separación (`NEAR`/`MID`) y presión grupal detrás de obstáculos.
  - `ZombieTacticsLogic`: reparto de objetivos por roles (frente, flancos, retaguardia) y quiebres de flanqueo.
  - `ZombieSteeringLogic`: navegación táctica, rodeo de muros, detector de atasco y respeto de zona segura en `WANDER`.
  - `ZombieVaultLogic`: superación de `GROUP_CLIMBABLE_OBSTACLE` según altura medida (salto directo, trepada por agilidad o presión de multitud, con ruido `barrier_impact`, posible derribo y daño por caída sobre `hard_fall_height`); los pesados (`steps_over_obstacles`) rodean obstáculos cortos o pasan a zancadas sin derribo ni ruido.
  - `ZombieSimLogic`: coordinador LOD, detección gradual (`awareness`), búsqueda al perder LOS, grito de horda (`SHOUT_RADIUS = 14 m`), daño zonal (cabeza/cuerpo/piernas), ruido y movimiento `MID`/`FAR` con bloqueo opcional inyectado (`move_blocker`).
- `components/`:
  - `ZombieObstacleSensor`: sondas físicas escalonadas en `NEAR`.
  - `ZombieLightMoveBlocker`: corrector de movimiento `MID`/`FAR` contra muros sin colisión física.
  - `ZombieActor3D`: `CharacterBody3D` en pool para `NEAR` (publica `alerted` y `attacking`).
  - `ZombieMultiMeshRenderer`: render por lotes `MultiMeshInstance3D` para `MID`.
- `nodes/`: `ZombieService` (carga `horde_config.tres`, gestiona pools `NEAR`/`MID`, raycasts a distancia, foco de apuntado y `export_state`/`import_state`).

## Eventos (`EventBus`)

- **Escucha**: `noise_emitted`, `melee_attack_performed`, `melee_outcome_triggered`, `damage_requested`, `shot_fired`, `aim_state_changed`, `world_state_reset`.
- **Emite**: `damage_requested` (ataques melee de zombis), `hit_confirmed`, `mid_shot_hit`, `entity_died`, `zombie_state_changed`, `noise_emitted` (`barrier_impact`).

## Modelos esqueléticos (NEAR)
- `ZombieVariantData.model_path` apunta a un `.glb` rigueado (`assets/models_v3/zombies/simple_zombie_*_rigged.glb`, generado con `tools/blender/rig_auto.py`).
  Si está vacío se usa el cuerpo de cajas. `ZombieActor3D` instancia el modelo de su variante al activarse (cache por actor).
- `ZombieClipDriver` elige el clip (librerías `scary_zombie`, `creature` para el tank, `loose`) según `ZombieRecord.ai_state`,
  velocidad, desmembrado y presión contra obstáculos. Los niveles MID/FAR siguen usando MultiMesh de cajas.
