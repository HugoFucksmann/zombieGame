# features/combat/

Sistema completo de combate y cámara en 3.ª persona estilo *State of Decay 2/3* (cámara más cercana).

## Mecánica de controles

- **Exploración / Melee (por defecto)**:
  - Cámara cercana en 3.ª persona.
  - **Clic izquierdo**: golpe cuerpo a cuerpo (melee) con consumo de stamina.
- **Apuntar / Equipar arma de fuego (mantener clic derecho)**:
  - Equipa/alza el arma de fuego activa.
  - La cámara hace zoom sobre el hombro con desplazamiento lateral según el arma (`RangedWeaponData`).
  - Aparece la mira específica del tipo de arma (`CARBINE_CROSS`, `SHOTGUN_CIRCLE`, `PISTOL_COMPACT`, `SNIPER_SCOPE`).
  - **Clic izquierdo** (mientras se apunta): dispara el arma equipada.

## Capas

- `logic/`: `HealthLogic`, `StaminaLogic`, `RangedWeaponLogic`, `MeleeWeaponLogic`, `CombatCameraLogic` (clases puras `RefCounted`, probables sin escena).
- `components/`: `HealthComponent`, `CombatCameraRig`, `WeaponReticleHud`, `PlayerCombatController`, `ShotTracer`, `MeleeSlashVfx`, `CombatTargetDummy`.
- `scenes/`: `combat_test_range.tscn` / `combat_test_range.gd`.

## Eventos (`EventBus`)

- **Emite**: `aim_state_changed`, `melee_attack_performed`, `shot_fired`, `damage_requested`, `hit_confirmed`, `entity_died`, `combat_hud_updated`.
- **Escucha**: `damage_requested`, `hit_confirmed`, `aim_state_changed`, `combat_hud_updated`.
