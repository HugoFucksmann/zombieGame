# features/menus/

Orquestador agnóstico de ventanas y menús del juego, aislado según `CLAUDE.md`.

## Reglas de aislamiento

- Solo importa utilidades de `res://core/` (`UiPalette`, `UiChrome`, `DarkThemeFactory`, `InputActions`).
- **Nunca** importa scripts o nodos de `community/`, `progression/`, `combat/`, `save/` o `zombies/`.
- Las escenas raíz (`scenes/`) registran ventanas concretas por `window_id: StringName` y `MenuRouter.WindowKind`.

## Capas y archivos

- `menu_router.gd` (`MenuRouter`): `CanvasLayer` con `PROCESS_MODE_ALWAYS` que gestiona apertura/cierre exclusivo por tipo:
  - `LIVE_OVERLAY`: ventana flotante sobre el juego vivo (sin pausar ni congelar zombis; libera ratón).
  - `FULLSCREEN_SAFE`: panel estratégico a pantalla completa sujeto a `safety_check` (sin pausa).
  - `PAUSE_MODAL`: modal de pausa (`get_tree().paused = true`).
- `pause_menu_panel.gd` (`PauseMenuPanel`): menú modal mínimo de pausa (`REANUDAR`, `GUARDAR`, `CARGAR`, `REINICIAR`).
- `game_over_panel.gd` (`GameOverPanel`): pantalla modal de extinción de comunidad con carga rápida o reinicio.
