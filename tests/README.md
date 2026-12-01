# tests/

Pruebas unitarias automáticas de la lógica pura (`core/` y `features/*/logic/`).

## Ejecución headless

```bash
godot --headless --script res://tests/run_tests.gd
```

Los archivos en `tests/unit/` siguen convenciones limpias compatibles con GUT o gdUnit4 cuando se añada el plugin en `addons/`.
