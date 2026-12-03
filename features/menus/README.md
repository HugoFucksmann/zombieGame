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
- `main_menu_panel.gd` (`MainMenuPanel`): pantalla inicial del juego (`CONTINUAR`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
- `options_menu_panel.gd` (`OptionsMenuPanel`): modal de opciones por pestañas (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`) con restauración de valores por defecto.
- `confirm_dialog_modal.gd` (`ConfirmDialogModal`): modal compacto de confirmación (`CONFIRMAR`, `CANCELAR [ESC]`).
- `pause_menu_panel.gd` (`PauseMenuPanel`): menú modal de pausa (`REANUDAR`, `GUARDAR`, `CARGAR`, `OPCIONES`, `MENÚ PRINCIPAL`, `SALIR`).
- `game_over_panel.gd` (`GameOverPanel`): pantalla modal de extinción de comunidad con carga rápida, reinicio o retorno al menú principal.
