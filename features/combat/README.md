# features/combat/

Sistema completo de combate y cámara en 3.ª persona estilo *State of Decay 2/3* (cámara más cercana).

## Mecánica de controles

- **Exploración / Melee (por defecto)**:
  - Cámara cercana en 3.ª persona.
  - **Clic izquierdo**: golpe cuerpo a cuerpo con probabilidad de **desmembrar**, **derribar** y **muerte instantánea** según el arma (`MeleeWeaponData`, tecla `V` para alternar entre las 5 armas melee).
- **Apuntar / Equipar arma a distancia (mantener clic derecho)**:
  - Equipa/alza el arma activa, hace zoom sobre el hombro y muestra la mira propia de cada una de las 6 familias (`1–6` o `Tab` para cambiar: Escopeta, Sniper, Pistola, Ballesta, Rifle de Asalto, Subfusil).
  - **Clic izquierdo** (mientras se apunta): dispara; **R** recarga.

## Capas

- `logic/`: `HealthLogic`, `StaminaLogic`, `RangedWeaponLogic`, `MeleeWeaponLogic`, `CombatCameraLogic`.
- `components/`: `HealthComponent`, `CombatCameraRig`, `WeaponReticleHud`, `PlayerCombatController`, `ShotTracer`, `MeleeSlashVfx`, `CombatTargetDummy`.
- `scenes/`: `combat_test_range.tscn` / `combat_test_range.gd`.
