# features/combat/

Sistema completo de combate y cámara en 3.ª persona estilo *State of Decay 2/3* (cámara más cercana).

## Mecánica de controles

- **Exploración / Melee (por defecto)**:
  - Cámara cercana en 3.ª persona.
  - **Clic izquierdo**: golpe cuerpo a cuerpo con probabilidad de **desmembrar**, **derribar** y **muerte instantánea** según el arma (`MeleeWeaponData`, tecla `V` para alternar entre las 5 armas melee).
- **Apuntar / Equipar arma a distancia (mantener clic derecho)**:
  - Equipa/alza las armas permitidas por la clase (su arma principal + pistola; Médico/Mecánico/Pistolero solo pistola), hace zoom sobre el hombro y muestra la mira propia (`1–6` o `Tab`).
  - **Clic izquierdo** (mientras se apunta): dispara consumiendo cargador y generando ruido; la ballesta dispara un virote físico (`CrossbowBoltProjectile`). **R** recarga desde la reserva personal; **H** usa botiquín propio.

## Capas

- `logic/`: `HealthLogic`, `StaminaLogic`, `DodgeLogic`, `RangedWeaponLogic`, `MeleeWeaponLogic`, `CombatCameraLogic`, `PlayerCombatStatsLogic`, `PlayerArsenalLogic`, `PlayerHudEmitterLogic`.
- `components/`: `HealthComponent`, `CombatCameraRig`, `WeaponReticleHud` (con `HudReticleCanvas`, `HudCompassBar`, `SquadPortraitRow`), `PlayerCombatController`, `PlayerVisualRig`, `PlayerMeleeStrike`, `PlayerRangedShot`, `ShotTracer`, `MeleeSlashVfx`, `CrossbowBoltProjectile`, `CombatVfxService`, `SupplyLootSpawner`, `CombatTargetDummy`.
- `scenes/`: `combat_test_range.tscn` / `combat_test_range.gd`.
