class_name UiPalette
extends RefCounted

## Paleta centralizada de UI oscura mate (carbón / obsidiana / acero).
## Fuente única de tokens visuales para paneles, botones, grillas, HUD y árbol.

# Superficies y fondos
const BG_OBSIDIAN := Color(0.047, 0.051, 0.059, 1.0)
const BG_SPOTLIGHT := Color(0.133, 0.145, 0.161, 1.0)
const BG_CRIMSON_TOP := Color(0.135, 0.052, 0.052, 0.98)
const BG_CRIMSON_EDGE := Color(0.045, 0.025, 0.028, 0.99)

const PANEL_SUB_BG := Color(0.104, 0.114, 0.127, 0.96)
const PANEL_RECESSED_BG := Color(0.070, 0.077, 0.086, 0.97)
const PANEL_SELECTED_BG := Color(0.138, 0.152, 0.170, 0.98)

const SLOT_BG := Color(0.125, 0.137, 0.153, 0.96)
const SLOT_HOVER_BG := Color(0.162, 0.178, 0.198, 0.98)

const SLOT_SMOKY_OCCUPIED_BG := Color(0.118, 0.128, 0.144, 0.72)
const SLOT_SMOKY_SELECTED_BG := Color(0.168, 0.182, 0.204, 0.86)
const SLOT_SMOKY_BORDER_ACTIVE := Color(0.86, 0.89, 0.94, 0.95)

const ALERT_DANGER_BG := Color(0.24, 0.085, 0.085, 0.95)
const ALERT_WARN_BG := Color(0.19, 0.145, 0.075, 0.94)

# Bordes finos (1px)
const BORDER_MAIN := Color(0.245, 0.268, 0.298, 0.98)
const BORDER_SUB := Color(0.188, 0.206, 0.232, 0.96)
const BORDER_RECESSED := Color(0.150, 0.165, 0.186, 0.94)
const BORDER_SLOT := Color(0.235, 0.258, 0.290, 0.95)
const BORDER_FOCUS := Color(0.76, 0.80, 0.86, 0.96)
const BORDER_SELECTED := Color(0.84, 0.87, 0.92, 0.98)

# Botones tácticos
const BTN_NORMAL_BG := Color(0.116, 0.127, 0.142, 0.96)
const BTN_NORMAL_BORDER := Color(0.230, 0.252, 0.284, 0.96)
const BTN_HOVER_BG := Color(0.162, 0.176, 0.196, 0.98)
const BTN_HOVER_BORDER := Color(0.44, 0.48, 0.54, 0.98)
const BTN_PRESSED_BG := Color(0.086, 0.094, 0.106, 0.98)
const BTN_PRESSED_BORDER := Color(0.62, 0.66, 0.72, 0.98)
const BTN_DISABLED_BG := Color(0.078, 0.085, 0.094, 0.65)
const BTN_DISABLED_BORDER := Color(0.145, 0.158, 0.176, 0.58)

const BTN_ACCENT_BG := Color(0.175, 0.196, 0.224, 0.98)
const BTN_ACCENT_BORDER := Color(0.68, 0.73, 0.80, 0.98)
const BTN_ACCENT_HOVER_BG := Color(0.225, 0.250, 0.284, 0.99)
const BTN_ACCENT_HOVER_BORDER := Color(0.86, 0.90, 0.95, 1.0)
const BTN_ACCENT_PRESSED_BG := Color(0.138, 0.155, 0.178, 0.99)

# Tipografía
const TEXT_TITLE := Color(0.92, 0.94, 0.96, 1.0)
const TEXT_SECTION := Color(0.82, 0.85, 0.89, 1.0)
const TEXT_PRIMARY := Color(0.86, 0.88, 0.91, 1.0)
const TEXT_SECONDARY := Color(0.62, 0.66, 0.71, 1.0)
const TEXT_MUTED := Color(0.46, 0.50, 0.55, 1.0)
const TEXT_DISABLED := Color(0.38, 0.41, 0.45, 0.72)

# Estados semánticos sobrios
const STATUS_OK := Color(0.46, 0.78, 0.54, 1.0)
const STATUS_WARN := Color(0.86, 0.68, 0.34, 1.0)
const STATUS_DANGER := Color(0.86, 0.32, 0.30, 1.0)
const XP_BAR_FILL := Color(0.76, 0.62, 0.30, 0.96)
const STAMINA_BAR_FILL := Color(0.82, 0.64, 0.28, 0.96)

# Detalles de profundidad, líneas editoriales, keycaps y retículas
const BORDER_BEVEL_LIGHT := Color(1.0, 1.0, 1.0, 0.055)
const SLOT_INNER_SHADOW := Color(0.0, 0.0, 0.0, 0.36)
const SECTION_LINE := Color(0.28, 0.31, 0.36, 0.58)
const KEYCAP_BG := Color(0.095, 0.105, 0.120, 0.96)
const KEYCAP_BORDER := Color(0.34, 0.37, 0.43, 0.92)
const TAB_DIVIDER := Color(0.24, 0.27, 0.31, 0.48)
const BRACKET_ACCENT := Color(0.62, 0.68, 0.76, 0.50)
const BAR_TICK := Color(0.03, 0.035, 0.042, 0.52)
const PANEL_DARK_GLASS := Color(0.068, 0.075, 0.086, 0.78)

# Geometría común
const CORNER_RADIUS_PANEL := 2
const CORNER_RADIUS_BTN := 2
const BORDER_THICKNESS := 1

# Estética AA Horror / Paneles ahumados / Rail icónico / Inventario transparente
const SMOKY_PANEL_DARK := Color(0.044, 0.058, 0.072, 0.90)
const SMOKY_PANEL_TINT := Color(0.110, 0.155, 0.195, 1.0)
const HORROR_FOG_COLD := Color(0.14, 0.21, 0.25, 0.14)
const HORROR_EMBER := Color(0.92, 0.48, 0.18, 1.0)
const HORROR_BLOOD := Color(0.76, 0.18, 0.16, 1.0)

const RAIL_BG := Color(0.032, 0.038, 0.046, 0.88)
const RAIL_ACTIVE_BAR := Color(0.92, 0.94, 0.98, 0.96)
const RAIL_ALERT_BG := Color(0.78, 0.16, 0.14, 0.96)

const SLOT_GLASS_BG := Color(0.055, 0.068, 0.082, 0.36)
const SLOT_GLASS_HOVER := Color(0.110, 0.135, 0.162, 0.56)
const SLOT_GLASS_BORDER := Color(0.32, 0.36, 0.42, 0.48)

const ICON_IDLE := Color(0.68, 0.72, 0.78, 0.84)
const ICON_ACTIVE := Color(0.95, 0.97, 0.99, 1.0)
const ICON_GHOST := Color(0.55, 0.62, 0.68, 0.28)

# Tokens AAA PC (cabeceras limpias, filas sin caja, pestañas [Q/E], sliders y niebla densa)
const ACCENT_CRIMSON := Color(0.84, 0.18, 0.20, 1.0)
const ACCENT_CRIMSON_SOFT := Color(0.84, 0.18, 0.20, 0.34)
const ROW_IDLE_BG := Color(0.062, 0.068, 0.078, 0.52)
const ROW_HOT_BG := Color(0.112, 0.124, 0.142, 0.86)
const ROW_DIVIDER := Color(1.0, 1.0, 1.0, 0.065)
const TAB_ACTIVE_BG := Color(0.145, 0.160, 0.184, 0.82)
const TAB_UNDERLINE := Color(0.84, 0.18, 0.20, 0.96)
const SLIDER_TRACK_BG := Color(0.16, 0.175, 0.20, 0.85)
const SLIDER_FILL_BG := Color(0.56, 0.59, 0.64, 0.92)
const FOG_MIST_TINT := Color(0.28, 0.33, 0.38, 1.0)

