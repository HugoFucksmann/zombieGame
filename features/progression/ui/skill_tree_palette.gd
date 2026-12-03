class_name SkillTreePalette
extends RefCounted

## Paleta, radios, etiquetas de tema e ítems de leyenda para la UI del árbol de habilidades.
## Separa las constantes visuales de los recursos de datos (`SkillNodeData`).

const BG_TOP_COLOR := Color(0.095, 0.104, 0.118, 1.0)
const BG_EDGE_COLOR := Color(0.042, 0.046, 0.054, 1.0)
const CANVAS_BORDER_COLOR := Color(0.21, 0.23, 0.26, 0.95)

const GUIDE_HEX_RING_COLOR := Color(0.56, 0.60, 0.66, 0.14)
const GUIDE_OUTER_RING_COLOR := Color(0.32, 0.36, 0.42, 0.10)
const GUIDE_ARM_COLOR := Color(0.36, 0.39, 0.44, 0.12)
const SECTION_LABEL_COLOR := Color(0.76, 0.80, 0.85, 0.72)

const EDGE_DEFAULT_COLOR := Color(0.30, 0.34, 0.40, 0.72)
const EDGE_CLUSTER_LERP_COLOR := Color(0.28, 0.32, 0.38, 1.0)
const EDGE_OWNED_COLOR := Color(0.38, 0.86, 0.52, 0.96)
const EDGE_BUYABLE_COLOR := Color(0.92, 0.76, 0.32, 0.94)
const EDGE_BLOCKED_ACTIVE_COLOR := Color(0.76, 0.32, 0.28, 0.90)
const EDGE_BLOCKED_COLOR := Color(0.60, 0.28, 0.28, 0.84)
const EDGE_KEYSTONE_COLOR := Color(0.84, 0.52, 0.24, 0.80)
const EDGE_SHADOW_COLOR := Color(0.02, 0.024, 0.03, 0.90)

const NODE_BASE_FILL := Color(0.110, 0.120, 0.136, 0.98)
const NODE_DEFAULT_TINT := Color(0.46, 0.50, 0.56, 0.92)
const NODE_OWNED_TINT := Color(0.52, 0.92, 0.62, 1.0)
const NODE_OWNED_HALO := Color(0.32, 0.86, 0.48, 0.26)
const NODE_BLOCKED_TINT := Color(0.74, 0.34, 0.34, 0.88)
const NODE_BLOCKED_HALO := Color(0.68, 0.22, 0.22, 0.16)
const NODE_WARN_TINT := Color(0.96, 0.74, 0.36, 1.0)
const NODE_WARN_HALO := Color(0.92, 0.58, 0.18, 0.24)
const NODE_BUYABLE_TINT := Color(0.96, 0.84, 0.44, 1.0)
const NODE_BUYABLE_HALO := Color(0.94, 0.76, 0.26, 0.24)
const NODE_OTHER_START_TINT := Color(0.48, 0.64, 0.82, 0.90)
const NODE_KEYSTONE_TINT := Color(0.76, 0.60, 0.42, 0.95)

const RING_KEYSTONE_OUTER := Color(0.96, 0.56, 0.18, 0.98)
const RING_KEYSTONE_BLOCKED := Color(0.84, 0.38, 0.22, 0.86)
const RING_KEYSTONE_INNER_ACTIVE := Color(0.98, 0.78, 0.36, 0.94)
const RING_KEYSTONE_INNER_IDLE := Color(0.84, 0.50, 0.20, 0.78)
const RING_CENTER_COLOR := Color(0.92, 0.84, 0.48, 0.88)
const RING_OWN_START_COLOR := Color(0.42, 0.94, 0.58, 0.95)
const RING_OTHER_START_COLOR := Color(0.45, 0.66, 0.90, 0.72)
const RING_HOVER_COLOR := Color(0.92, 0.94, 0.96, 0.82)
const RING_SELECTED_COLOR := Color(0.98, 0.98, 1.0, 0.98)

const CROSS_BLOCKED_COLOR := Color(0.92, 0.34, 0.32, 0.92)
const BADGE_WARN_BG := Color(0.92, 0.56, 0.16, 0.96)
const BADGE_WARN_TEXT := Color(0.08, 0.05, 0.02, 1.0)

const CAPTION_BG_COLOR := Color(0.055, 0.062, 0.072, 0.92)
const TAG_BG_COLOR := Color(0.055, 0.062, 0.072, 0.88)
const LEGEND_BORDER_COLOR := Color(0.22, 0.24, 0.28, 0.85)

const INSPECTOR_COLOR_EMPTY := Color(0.78, 0.81, 0.85, 1.0)
const INSPECTOR_COLOR_BLOCKED := Color(0.95, 0.60, 0.56, 1.0)
const INSPECTOR_COLOR_WARN := Color(0.96, 0.78, 0.44, 1.0)
const INSPECTOR_COLOR_OWNED := Color(0.72, 0.94, 0.78, 1.0)
const INSPECTOR_COLOR_DEFAULT := Color(0.88, 0.90, 0.93, 1.0)

const STATE_LEGEND_ITEMS: Array[Dictionary] = [
	{"col": Color(0.38, 0.88, 0.52, 0.98), "txt": "Activo"},
	{"col": Color(0.96, 0.76, 0.24, 0.98), "txt": "Comprable"},
	{"col": Color(0.92, 0.56, 0.16, 0.98), "txt": "Pend.(!)"},
	{"col": Color(0.76, 0.30, 0.30, 0.95), "txt": "Bloq."},
	{"col": Color(0.98, 0.54, 0.14, 0.98), "txt": "Keystone"},
]

const THEME_LEGEND_ORDER: Array[int] = [
	SkillNodeData.ClusterTheme.DAMAGE,
	SkillNodeData.ClusterTheme.DEFENSE,
	SkillNodeData.ClusterTheme.MOBILITY,
	SkillNodeData.ClusterTheme.UTILITY,
]


static func get_cluster_theme_label(theme: SkillNodeData.ClusterTheme) -> String:
	match theme:
		SkillNodeData.ClusterTheme.DAMAGE: return "Daño"
		SkillNodeData.ClusterTheme.DEFENSE: return "Defensa"
		SkillNodeData.ClusterTheme.MOBILITY: return "Movilidad"
		SkillNodeData.ClusterTheme.UTILITY: return "Utilidad"
	return "General"


static func get_cluster_theme_color(theme: SkillNodeData.ClusterTheme) -> Color:
	match theme:
		SkillNodeData.ClusterTheme.DAMAGE: return Color(0.92, 0.34, 0.36, 1.0)
		SkillNodeData.ClusterTheme.DEFENSE: return Color(0.36, 0.66, 0.96, 1.0)
		SkillNodeData.ClusterTheme.MOBILITY: return Color(0.24, 0.86, 0.78, 1.0)
		SkillNodeData.ClusterTheme.UTILITY: return Color(0.72, 0.50, 0.96, 1.0)
	return Color(0.68, 0.70, 0.74, 1.0)


static func get_node_world_radius(node: SkillNodeData) -> float:
	if node == null:
		return 12.5
	match node.node_type:
		SkillNodeData.NodeType.CENTER:
			return 27.0
		SkillNodeData.NodeType.KEYSTONE:
			return 32.0
		SkillNodeData.NodeType.START:
			return 24.0
		SkillNodeData.NodeType.NOTABLE:
			return 22.5 if node.cluster_id != &"" else 19.5
		_:
			return 14.5 if node.cluster_id != &"" else 12.5
