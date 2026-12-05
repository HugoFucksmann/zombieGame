class_name UiPalette
extends RefCounted

## Paleta centralizada de UI oscura mate (carbón / obsidiana / acero).
## Fuente única de tokens visuales para paneles, botones, grillas, HUD y árbol.

# Superficies y fondos
const BG_OBSIDIAN := Color(0.024, 0.027, 0.033, 1.0)
const BG_SPOTLIGHT := Color(0.078, 0.086, 0.102, 1.0)
const BG_CRIMSON_TOP := Color(0.110, 0.034, 0.036, 0.98)
const BG_CRIMSON_EDGE := Color(0.024, 0.014, 0.016, 0.99)

const PANEL_SUB_BG := Color(0.068, 0.075, 0.086, 0.96)
const PANEL_RECESSED_BG := Color(0.044, 0.049, 0.058, 0.97)
const PANEL_SELECTED_BG := Color(0.118, 0.130, 0.148, 0.98)

const SLOT_BG := Color(0.088, 0.096, 0.110, 0.95)
const SLOT_HOVER_BG := Color(0.138, 0.150, 0.170, 0.98)

const SLOT_SMOKY_OCCUPIED_BG := Color(0.082, 0.090, 0.104, 0.72)
const SLOT_SMOKY_SELECTED_BG := Color(0.142, 0.156, 0.178, 0.88)
const SLOT_SMOKY_BORDER_ACTIVE := Color(0.92, 0.94, 0.97, 0.96)

const ALERT_DANGER_BG := Color(0.20, 0.055, 0.058, 0.95)
const ALERT_WARN_BG := Color(0.17, 0.125, 0.055, 0.94)

# Bordes finos (1px)
const BORDER_MAIN := Color(0.220, 0.240, 0.270, 0.95)
const BORDER_SUB := Color(0.165, 0.180, 0.205, 0.90)
const BORDER_RECESSED := Color(0.125, 0.138, 0.158, 0.90)
const BORDER_SLOT := Color(0.215, 0.235, 0.265, 0.92)
const BORDER_FOCUS := Color(0.84, 0.87, 0.92, 0.96)
const BORDER_SELECTED := Color(0.92, 0.94, 0.97, 0.98)

# Botones tácticos
const BTN_NORMAL_BG := Color(0.082, 0.090, 0.104, 0.95)
const BTN_NORMAL_BORDER := Color(0.210, 0.228, 0.256, 0.92)
const BTN_HOVER_BG := Color(0.135, 0.148, 0.168, 0.98)
const BTN_HOVER_BORDER := Color(0.52, 0.56, 0.62, 0.98)
const BTN_PRESSED_BG := Color(0.060, 0.066, 0.076, 0.98)
const BTN_PRESSED_BORDER := Color(0.72, 0.76, 0.82, 0.98)
const BTN_DISABLED_BG := Color(0.055, 0.060, 0.068, 0.62)
const BTN_DISABLED_BORDER := Color(0.125, 0.136, 0.152, 0.52)

const BTN_ACCENT_BG := Color(0.140, 0.154, 0.176, 0.98)
const BTN_ACCENT_BORDER := Color(0.76, 0.80, 0.86, 0.98)
const BTN_ACCENT_HOVER_BG := Color(0.195, 0.215, 0.245, 0.99)
const BTN_ACCENT_HOVER_BORDER := Color(0.94, 0.96, 0.98, 1.0)
const BTN_ACCENT_PRESSED_BG := Color(0.110, 0.122, 0.140, 0.99)

# Tipografía
const TEXT_TITLE := Color(0.96, 0.97, 0.98, 1.0)
const TEXT_SECTION := Color(0.78, 0.81, 0.85, 1.0)
const TEXT_PRIMARY := Color(0.88, 0.90, 0.93, 1.0)
const TEXT_SECONDARY := Color(0.58, 0.61, 0.66, 1.0)
const TEXT_MUTED := Color(0.42, 0.45, 0.50, 1.0)
const TEXT_DISABLED := Color(0.34, 0.37, 0.41, 0.70)

# Estados semánticos sobrios
const STATUS_OK := Color(0.46, 0.80, 0.56, 1.0)
const STATUS_WARN := Color(0.88, 0.68, 0.32, 1.0)
const STATUS_DANGER := Color(0.88, 0.28, 0.28, 1.0)
const XP_BAR_FILL := Color(0.78, 0.62, 0.28, 0.96)
const STAMINA_BAR_FILL := Color(0.84, 0.64, 0.28, 0.96)

# Detalles de profundidad, líneas editoriales, keycaps y retículas
const BORDER_BEVEL_LIGHT := Color(1.0, 1.0, 1.0, 0.06)
const SLOT_INNER_SHADOW := Color(0.0, 0.0, 0.0, 0.44)
const SECTION_LINE := Color(0.28, 0.31, 0.35, 0.48)
const KEYCAP_BG := Color(0.072, 0.078, 0.088, 0.96)
const KEYCAP_BORDER := Color(0.30, 0.33, 0.38, 0.90)
const TAB_DIVIDER := Color(0.22, 0.24, 0.28, 0.44)
const BRACKET_ACCENT := Color(0.62, 0.68, 0.76, 0.50)
const BAR_TICK := Color(0.02, 0.024, 0.030, 0.56)
const PANEL_DARK_GLASS := Color(0.045, 0.050, 0.058, 0.82)

# Geometría común
const CORNER_RADIUS_PANEL := 2
const CORNER_RADIUS_BTN := 2
const BORDER_THICKNESS := 1

# Estética AA Horror / Paneles ahumados / Rail icónico / Inventario transparente
const SMOKY_PANEL_DARK := Color(0.026, 0.030, 0.036, 0.92)
const SMOKY_PANEL_TINT := Color(0.078, 0.096, 0.118, 1.0)
const HORROR_FOG_COLD := Color(0.14, 0.17, 0.21, 0.12)
const HORROR_EMBER := Color(0.94, 0.46, 0.16, 1.0)
const HORROR_BLOOD := Color(0.80, 0.16, 0.16, 1.0)

const RAIL_BG := Color(0.024, 0.028, 0.034, 0.90)
const RAIL_ACTIVE_BAR := Color(0.94, 0.96, 0.98, 0.98)
const RAIL_ALERT_BG := Color(0.80, 0.16, 0.15, 0.96)

const SLOT_GLASS_BG := Color(0.042, 0.048, 0.058, 0.42)
const SLOT_GLASS_HOVER := Color(0.095, 0.110, 0.130, 0.62)
const SLOT_GLASS_BORDER := Color(0.30, 0.33, 0.38, 0.45)

const ICON_IDLE := Color(0.66, 0.70, 0.76, 0.86)
const ICON_ACTIVE := Color(0.96, 0.98, 1.0, 1.0)
const ICON_GHOST := Color(0.55, 0.60, 0.66, 0.28)

# Tokens AAA PC (cabeceras limpias, filas sin caja, pestañas [Q/E], sliders y niebla densa)
const ACCENT_CRIMSON := Color(0.86, 0.17, 0.19, 1.0)
const ACCENT_CRIMSON_SOFT := Color(0.86, 0.17, 0.19, 0.34)
const ROW_IDLE_BG := Color(0.048, 0.053, 0.062, 0.56)
const ROW_HOT_BG := Color(0.105, 0.115, 0.132, 0.88)
const ROW_DIVIDER := Color(1.0, 1.0, 1.0, 0.075)
const TAB_ACTIVE_BG := Color(0.135, 0.148, 0.168, 0.86)
const TAB_UNDERLINE := Color(0.92, 0.94, 0.97, 0.98)
const SLIDER_TRACK_BG := Color(0.15, 0.165, 0.19, 0.88)
const SLIDER_FILL_BG := Color(0.62, 0.65, 0.70, 0.95)
const FOG_MIST_TINT := Color(0.24, 0.27, 0.31, 1.0)
