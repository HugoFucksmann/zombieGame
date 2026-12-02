# tests/

Pruebas unitarias automáticas de la lógica pura (`core/` y `features/*/logic/`).

## Ejecución headless

```bash
godot --headless --script res://tests/run_tests.gd
```

Los archivos en `tests/unit/` siguen convenciones limpias compatibles con GUT o gdUnit4 cuando se añada el plugin en `addons/`.

## Verificación con física real

`tests/physics/obstacle_probe_check.gd` comprueba `ObstacleProbeUtils` con cuerpos estáticos reales (necesita frames de física, por eso no está en `run_tests.gd`):

```
godot --headless --script res://tests/physics/obstacle_probe_check.gd
```

`tests/physics/mid_move_check.gd` comprueba con física real que los zombis MID/FAR cruzan vallas salteables, rodean muros cortos y no atraviesan muros largos:

```
godot --headless --script res://tests/physics/mid_move_check.gd
```
