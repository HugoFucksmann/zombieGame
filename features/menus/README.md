# features/menus/

Orquestador agnóstico de ventanas y menús del juego, aislado según `CLAUDE.md`.

## Reglas de aislamiento

- Solo importa utilidades de `res://core/` (`UiPalette`, `UiShaders`, `UiIcons`, `UiChrome`, `UiTabStrip`, `UiTacticalSlider`, `DarkThemeFactory`, `GameSettings`, `InputActions`).
- **Nunca** importa scripts o nodos de `community/`, `progression/`, `combat/`, `save/` o `mutants/`.
- Las escenas raíz (`scenes/`) registran ventanas concretas por `window_id: StringName` y `MenuRouter.WindowKind`.

## Capas y archivos

- `menu_router.gd` (`MenuRouter`): `CanvasLayer` con `PROCESS_MODE_ALWAYS` que gestiona apertura/cierre exclusivo por tipo:
  - `LIVE_OVERLAY`: ventana flotante sobre el juego vivo (sin pausar ni congelar mutados; libera ratón).
  - `FULLSCREEN_SAFE`: panel estratégico a pantalla completa sujeto a `safety_check` (sin pausa).
  - `PAUSE_MODAL`: modal de pausa (`get_tree().paused = true`).
- `menu_backdrop_3d.gd` (`MenuBackdrop3D`): escena 3D nocturna en vivo con niebla baja intensificada, capas de bruma deslizante y paralaje sutil de cámara para los menús.
- `main_menu_panel.gd` (`MainMenuPanel`): pantalla inicial PC a pantalla completa con fondo 3D vivo, gradiente ahumado suave y acciones limpias (`CONTINUAR`, `CARGAR PARTIDA`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
- `options_menu_panel.gd` (`OptionsMenuPanel`): pantalla completa PC con barra horizontal `[Q/E]` (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`), inspector contextual derecho, persistencia vía `GameSettings` y restauración `[R]`.
- `options_form_builder.gd` (`OptionsFormBuilder`): constructor desacoplado de pestañas, filas planas con barra vertical carmesí, `< VALOR >`, deslizadores tácticos `UiTacticalSlider` y notificaciones al inspector.
- `save_slots_modal.gd` (`SaveSlotsModal`): selector modal agnóstico en modos `LOAD` y `SAVE` para `AUTOGUARDADO`, `GUARDADO RÁPIDO` y `RANURA 1..3`, con metadatos, respaldo y borrado.
- `confirm_dialog_modal.gd` (`ConfirmDialogModal`): modal compacto con niebla, tarjeta obsidiana y acento superior carmesí (`CONFIRMAR`, `CANCELAR [ESC]`).
- `pause_menu_panel.gd` (`PauseMenuPanel`): columna ahumada de pausa sobre niebla densa (`REANUDAR`, `GUARDADO RÁPIDO`, `CARGA RÁPIDA`, `GUARDAR PARTIDA...`, `CARGAR PARTIDA...`, `OPCIONES`, `REINICIAR`, `MENÚ PRINCIPAL`, `SALIR`).
- `game_over_panel.gd` (`GameOverPanel`): pantalla de extinción de comunidad con niebla carmesí, resumen de supervivencia, carga del último guardado, selector de ranuras o retorno al menú principal.
