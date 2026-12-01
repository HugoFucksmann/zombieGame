# features/zombies/

Módulo de zombis y hordas con simulación escalable en 3 niveles (`SimLod.Tier`) para soportar 200+ entidades simultáneas.

## Capas

- `logic/`:
  - `ZombieStateMachine` (`IDLE`, `WANDER`, `INVESTIGATE`, `CHASE`, `ATTACK`, `KNOCKED_DOWN`, `GETTING_UP`, `DEAD`).
  - `ZombieRecord`: estado puro en memoria (posición, vida, desmembramiento, nivel LOD).
  - `ZombieSimLogic`: simulación pura de detección (distancia, visión y ruido), desmembramiento (arrastrarse lento), derribo (caer y levantarse) y actualización por LOD (`NEAR`, `MID`, `FAR`).
- `components/`:
  - `ZombieActor3D`: `CharacterBody3D` pooled para nivel `NEAR` con variantes visuales y poses de arrastre/derribo.
  - `ZombieMultiMeshRenderer`: renderizado por lotes `MultiMeshInstance3D` para nivel `MID` sin nodos ni colisiones.
- `nodes/`:
  - `ZombieService`: coordina el pool de `NEAR`, el lote `MID`, raycasts a distancia `MID`, daño `O(1)` y comunicación por `EventBus`.

## Eventos

- **Escucha**: `EventBus.noise_emitted`, `EventBus.melee_outcome_triggered`, `EventBus.damage_requested`, `EventBus.shot_fired`.
- **Emite**: `EventBus.damage_requested` (ataques cuerpo a cuerpo de zombis), `EventBus.hit_confirmed`, `EventBus.entity_died` y `EventBus.zombie_state_changed`.
