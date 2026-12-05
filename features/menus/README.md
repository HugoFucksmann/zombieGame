# features/menus/

Orquestador agnóstico de ventanas y menús del juego, aislado según `CLAUDE.md`.

## Reglas de aislamiento

- Solo importa utilidades de `res://core/` (`UiPalette`, `UiShaders`, `UiIcons`, `UiChrome`, `DarkThemeFactory`, `GameSettings`, `InputActions`).
- **Nunca** importa scripts o nodos de `community/`, `progression/`, `combat/`, `save/` o `zombies/`.
- Las escenas raíz (`scenes/`) registran ventanas concretas por `window_id: StringName` y `MenuRouter.WindowKind`.

## Capas y archivos

- `menu_router.gd` (`MenuRouter`): `CanvasLayer` con `PROCESS_MODE_ALWAYS` que gestiona apertura/cierre exclusivo por tipo:
  - `LIVE_OVERLAY`: ventana flotante sobre el juego vivo (sin pausar ni congelar zombis; libera ratón).
  - `FULLSCREEN_SAFE`: panel estratégico a pantalla completa sujeto a `safety_check` (sin pausa).
  - `PAUSE_MODAL`: modal de pausa (`get_tree().paused = true`).
- `main_menu_panel.gd` (`MainMenuPanel`): pantalla inicial horror AA a pantalla completa con fondo atmosférico vivo, panel izquierdo ahumado y acciones (`CONTINUAR`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
- `options_menu_panel.gd` (`OptionsMenuPanel`): modal de opciones con rail vertical icónico (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`), persistencia vía `GameSettings` y restauración de valores por defecto.
- `options_form_builder.gd` (`OptionsFormBuilder`): constructor desacoplado de pestañas, filas cíclicas, interruptores y deslizadores tácticos consumido por `OptionsMenuPanel`.
- `confirm_dialog_modal.gd` (`ConfirmDialogModal`): modal compacto de confirmación con estética horror glass (`CONFIRMAR`, `CANCELAR [ESC]`).
- `pause_menu_panel.gd` (`PauseMenuPanel`): columna ahumada de pausa (`REANUDAR`, `GUARDAR`, `CARGAR`, `OPCIONES`, `REINICIAR`, `MENÚ PRINCIPAL`, `SALIR`).
- `game_over_panel.gd` (`GameOverPanel`): pantalla modal de extinción de comunidad con atmósfera carmesí, resumen de supervivencia, carga del último guardado o retorno al menú principal.
