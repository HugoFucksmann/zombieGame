# CLAUDE.md

Guía de arquitectura y trabajo para **mutantGame** (Godot 4.7+, PC, Jolt Physics).

## Principios de arquitectura

1. **Módulos desacoplados**: Cada sistema vive completo en `res://features/<modulo>/`.
2. **Regla de dependencias**: Un módulo solo puede importar/usar `res://core/` y `res://data/`. **Nunca** referenciar scripts o nodos de otro módulo directamente.
3. **Comunicación por eventos**: Toda interacción entre módulos pasa por `EventBus` (`res://core/event_bus.gd`).
4. **Referencias por ID**: Personajes, mutados, comunidades, facciones y bases se identifican por `StringName` / `String` ID (`IdGenerator`), nunca guardando referencias directas a nodos entre sistemas.
5. **Tres capas separadas por módulo**:
   - `data/` (`Resource` personalizados editables en el Inspector).
   - `logic/` (clases puras `RefCounted`, sin dependencias de escena/UI, probables en headless).
   - `components/` / `nodes/` / `scenes/` (presentación: nodos 3D, física, audio y UI).
6. **Composición sobre herencia**: Entidades armadas con componentes reutilizables; evitar jerarquías de herencia profundas.

## Convenciones de código

- GDScript estrictamente tipado en variables, parámetros y retornos.
- `class_name` en todas las clases reutilizables (excepto scripts registrados como Autoload cuyo nombre coincide con el singleton).
- Archivos pequeños y con una sola responsabilidad.
- Un `README.md` breve por módulo explicando qué hace, qué eventos emite/escucha y sus capas.
- Pruebas automáticas de la capa `logic/` en `res://tests/`.

## Simulación y rendimiento (hordas y mundo)

- **3 niveles de detalle de simulación (`SimLod.Tier`)**:
  - `NEAR`: nodos físicos reales (`CharacterBody3D` en pool), IA cada frame.
  - `MID`: solo datos + `MultiMeshInstance3D`, IA a menor frecuencia, sin física ni `AnimationPlayer`.
  - `FAR`: solo datos en memoria con actualización muy espaciada; no se renderiza.
- **Mundo abierto por chunks**: el terreno se carga/descarga por coordenadas de chunk alrededor del jugador.
- **Multijugador futuro**: separar siempre la lectura de input del jugador de la lógica de simulación para mantener autoridad en servidor.
