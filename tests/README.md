# tests/

Pruebas automáticas headless de la lógica pura (`core/` y `features/*/logic/`) y scripts de verificación física con Jolt.

## Suite unitaria headless (`test_case_base.gd`)

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

Si agregás/movés scripts con `class_name`, corré antes `godot --headless --path . --import` para regenerar la caché de clases.
Las lambdas de GDScript capturan enteros por valor: usá un `Dictionary`/`Array` como contador en los tests.
Un error de script a mitad de un test salta su `_unmount_root` y deja servicios conectados al `EventBus` (puede causar recursión en tests siguientes).

Cobertura en `tests/unit/`:
- `test_core.gd`
- `test_animation_clips.gd`
- `test_combat_logic.gd`
- `test_progression_and_community.gd`
- `test_companion_ai.gd`
- `test_mutants.gd`
- `test_save_and_serialization.gd`
- `test_world_cycle.gd`
- `test_world_chunks.gd`
- `test_services_integration.gd`
- `test_phase1/2/3_regressions.gd`, `test_audio_logic.gd`, `test_weapon_model_fit.gd`, `test_asset_test_catalog.gd`
- `test_base.gd`, `test_base_bloque_c.gd` y `test_base_nav_and_pressure.gd` (construcción, cofre desplegable, navegación y presión sobre barreras)

## Verificación con física real

Requieren simulación de frames físicos en Jolt (fuera de `run_tests.gd`):

- `tests/physics/obstacle_probe_check.gd`: valida `ObstacleProbeUtils` contra `StaticBody3D` reales.
- `tests/physics/mid_move_check.gd`: valida que mutados `MID`/`FAR` crucen vallas escalables, rodeen muros cortos y respeten muros largos.

```bash
godot --headless --script res://tests/physics/obstacle_probe_check.gd
godot --headless --script res://tests/physics/mid_move_check.gd
```
