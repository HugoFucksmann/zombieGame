# tests/

Pruebas automáticas headless de la lógica pura (`core/` y `features/*/logic/`) y scripts de verificación física con Jolt.

## Suite unitaria headless (`test_case_base.gd`)

```bash
godot --headless --script res://tests/run_tests.gd
```

Cobertura en `tests/unit/`:
- `test_core.gd`
- `test_animation_clips.gd`
- `test_combat_logic.gd`
- `test_progression_and_community.gd`
- `test_companion_ai.gd`
- `test_zombies.gd`
- `test_save_and_serialization.gd`
- `test_world_cycle.gd`
- `test_world_chunks.gd`
- `test_services_integration.gd`

## Verificación con física real

Requieren simulación de frames físicos en Jolt (fuera de `run_tests.gd`):

- `tests/physics/obstacle_probe_check.gd`: valida `ObstacleProbeUtils` contra `StaticBody3D` reales.
- `tests/physics/mid_move_check.gd`: valida que zombis `MID`/`FAR` crucen vallas escalables, rodeen muros cortos y respeten muros largos.

```bash
godot --headless --script res://tests/physics/obstacle_probe_check.gd
godot --headless --script res://tests/physics/mid_move_check.gd
```
