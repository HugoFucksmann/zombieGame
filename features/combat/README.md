# features/combat/

Combate y cámara en 3.ª persona cercana: movimiento, esquive, sigilo, melee, apuntado con zoom sobre el hombro, HUD y botín.

## Controles y flujo

- **Exploración / Melee (por defecto)**: **Clic izquierdo** ejecuta golpe cuerpo a cuerpo (`MeleeWeaponData`, probabilidades de desmembrar, derribar y muerte instantánea). **V** alterna entre armas melee disponibles; **Espacio** esquiva; **Ctrl** agacha; **T** linterna; **Q / Clic central** abre la rueda radial táctica multi-anillo.
- **Apuntar / Disparo (mantener Clic derecho)**: Zoom sobre el hombro con mira por arma y disparo consumiendo cargador (**R** recarga desde reserva personal). **1–6** / **Tab** alternan entre las armas a distancia equipadas en las ranuras primaria y secundaria. La ballesta lanza un proyectil físico (`CrossbowBoltProjectile`) vía `CombatProjectileService`.
- **Curación**: **H** solicita consumir una medicina de la mochila del personaje activo.

## Capas

- `logic/`: `HealthLogic` (soporta daño directo sin mitigación por colapso de muro alto), `StaminaLogic`, `DodgeLogic`, `RangedWeaponLogic`, `MeleeWeaponLogic`, `CombatCameraLogic`, `CombatEventBinder` (registro y desconexión segura de `EventBus`), `HudFeedbackLogic` (estado de viñeta por daño/baja vida/proximidad de horda y ventanas de confirmación/retroceso), `HudRadialMenuLogic` (construcción de ítems y clasificación de comandos radiales), `PlayerActionRulesLogic` (intención primaria, bloqueo por dodge y cancelación de recarga por melee), `PlayerArsenalLogic`, `PlayerHudEmitterLogic` (`evaluate_updates` / `evaluate_player_snapshot`), `PlayerLocomotionLogic`, `PlayerRosterStateLogic`, `PlayerCombatSaveLogic` (y `CombatStatsSnapshot` de `core/`).
- `components/`: `PlayerCombatController` (`export_state`/`import_state`, señales locales `dodge_performed`, `stance_updated`, `hud_updated`), `PlayerWeaponCoordinator`, `PlayerVisualRig` (extiende `HumanoidActorVisual3D`), `CombatCameraRig`, `CombatSceneUtils` (consultas de actores por ID en escena), `HealthComponent`, `PlayerMeleeStrike`, `PlayerRangedShot`, `ShotTracer`, `MeleeSlashVfx`, `CrossbowBoltProjectile`, `CombatImpactVfx`, `SupplyLootSpawner`, `CombatTargetDummy`.
- `nodes/`: `CombatVfxService` (`bind_player`), `CombatProjectileService`.
- `ui/`: `CombatHudFactory` (fábrica compartida de etiquetas con contorno e íconos HUD), `WeaponReticleHud` (`bind_player`, orquestador del HUD y `sync_settings()` con `GameSettings`), `HudWorldClockLabel` (reloj día/hora/fase/clima), `HudRadialBridge` (puente entre rueda radial, captura de ratón y despacho de acciones), `HudReticleCanvas` (solo visible al apuntar con clic derecho, arco de progreso de recarga, bloom por retroceso y confirmación de baja), `HudCompassBar`, `SquadPortraitRow` (retratos fijos en esquina inferior izquierda con badge vectorial de orden y pulso crítico + stamina), `HudLoadoutPanel` (bloque inferior derecho sin cajas con munición, silueta y micro-barra de recarga), `HudRadialWheel` (rueda multi-anillo expandible accesible con ratón y teclado vía `Q` / `Clic central`), `HudBannerOverlay` (cola FIFO con fade suave).
- `scenes/`: `combat_test_range.tscn` / `combat_test_range.gd` (campo de tiro aislado con blancos y coberturas).

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_effective_stats_updated`, `character_loadout_updated`, `character_vitals_updated`, `character_healed`, `character_died_permanently`, `kill_confirmed`, `projectile_spawn_requested`, `projectile_mid_hit`, `world_state_reset` (controlador / proyectiles / servicios); `aim_state_changed`, `shot_fired`, `damage_requested`, `mid_shot_hit`, `hit_confirmed`, `melee_attack_performed`, `melee_outcome_triggered`, `melee_outcome_confirmed`, `system_notification`, `world_time_updated`, `weather_changed`, `horde_proximity_updated` y eventos de escuadrón en `WeaponReticleHud`, `CombatVfxService`, `CombatTargetDummy` y `SupplyLootSpawner`.
- **Emite**: `aim_state_changed`, `melee_attack_performed`, `melee_outcome_triggered`, `melee_outcome_confirmed` (blanco de práctica), `shot_fired`, `mid_shot_hit`, `projectile_spawn_requested`, `projectile_segment_stepped`, `damage_requested`, `hit_confirmed`, `entity_died`, `noise_emitted`, `character_ammo_sync`, `character_weapons_sync`, `character_vitals_updated`, `medkit_use_requested`, `loot_pickup_requested`, `system_notification`.
