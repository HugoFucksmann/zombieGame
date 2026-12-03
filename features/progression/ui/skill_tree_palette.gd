class_name SkillTreePalette
extends RefCounted

## Paleta, radios, etiquetas de tema e ítems de leyenda para la UI del árbol de habilidades.
## Separa las constantes visuales de los recursos de datos (`SkillNodeData`).

const BG_FALLBACK_COLOR := Color(0.05, 0.056, 0.068, 0.98)
const BG_TEX_TINT := Color(0.62, 0.65, 0.70, 0.96)
const BG_OVERLAY_COLOR := Color(0.02, 0.024, 0.032, 0.56)
const CANVAS_BORDER_COLOR := Color(0.36, 0.31, 0.22, 0.90)

const GUIDE_HEX_RING_COLOR := Color(0.72, 0.58, 0.30, 0.18)
const GUIDE_OUTER_RING_COLOR := Color(0.32, 0.36, 0.42, 0.10)
const GUIDE_ARM_COLOR := Color(0.36, 0.33, 0.26, 0.12)
const SECTION_LABEL_COLOR := Color(0.84, 0.76, 0.54, 0.68)

const EDGE_DEFAULT_COLOR := Color(0.34, 0.38, 0.46, 0.72)
const EDGE_CLUSTER_LERP_COLOR := Color(0.32, 0.36, 0.44, 1.0)
const EDGE_OWNED_COLOR := Color(0.38, 0.88, 0.52, 0.96)
const EDGE_BUYABLE_COLOR := Color(0.95, 0.74, 0.24, 0.94)
const EDGE_BLOCKED_ACTIVE_COLOR := Color(0.76, 0.32, 0.28, 0.90)
const EDGE_BLOCKED_COLOR := Color(0.60, 0.28, 0.28, 0.84)
const EDGE_KEYSTONE_COLOR := Color(0.82, 0.48, 0.20, 0.78)
const EDGE_SHADOW_COLOR := Color(0.02, 0.024, 0.03, 0.90)

const NODE_BASE_FILL := Color(0.12, 0.14, 0.18, 0.96)
const NODE_DEFAULT_TINT := Color(0.46, 0.49, 0.54, 0.90)
const NODE_OWNED_TINT := Color(0.76, 1.06, 0.80, 1.0)
const NODE_OWNED_HALO := Color(0.32, 0.90, 0.48, 0.30)
const NODE_BLOCKED_TINT := Color(0.68, 0.34, 0.34, 0.86)
const NODE_BLOCKED_HALO := Color(0.68, 0.22, 0.22, 0.16)
const NODE_WARN_TINT := Color(1.04, 0.78, 0.42, 1.0)
const NODE_WARN_HALO := Color(0.95, 0.58, 0.18, 0.28)
const NODE_BUYABLE_TINT := Color(1.05, 0.90, 0.56, 1.0)
const NODE_BUYABLE_HALO := Color(0.96, 0.76, 0.22, 0.28)
const NODE_OTHER_START_TINT := Color(0.46, 0.60, 0.78, 0.88)
const NODE_KEYSTONE_TINT := Color(0.64, 0.52, 0.40, 0.94)

const RING_KEYSTONE_OUTER := Color(0.98, 0.54, 0.14, 0.98)
const RING_KEYSTONE_BLOCKED := Color(0.84, 0.38, 0.20, 0.86)
const RING_KEYSTONE_INNER_ACTIVE := Color(1.0, 0.76, 0.32, 0.94)
const RING_KEYSTONE_INNER_IDLE := Color(0.88, 0.48, 0.16, 0.78)
const RING_CENTER_COLOR := Color(0.96, 0.82, 0.40, 0.85)
const RING_OWN_START_COLOR := Color(0.42, 0.95, 0.58, 0.95)
const RING_OTHER_START_COLOR := Color(0.45, 0.66, 0.90, 0.70)
const RING_HOVER_COLOR := Color(0.96, 0.90, 0.68, 0.78)
const RING_SELECTED_COLOR := Color(1.0, 0.96, 0.80, 0.98)

const CROSS_BLOCKED_COLOR := Color(0.92, 0.34, 0.32, 0.92)
const BADGE_WARN_BG := Color(0.92, 0.56, 0.16, 0.96)
const BADGE_WARN_TEXT := Color(0.08, 0.05, 0.02, 1.0)

const CAPTION_BG_COLOR := Color(0.03, 0.035, 0.045, 0.90)
const TAG_BG_COLOR := Color(0.03, 0.035, 0.045, 0.84)
const LEGEND_BORDER_COLOR := Color(0.32, 0.28, 0.20, 0.75)

const INSPECTOR_CARD_TINT := Color(0.84, 0.85, 0.88, 0.98)
const INSPECTOR_COLOR_EMPTY := Color(0.88, 0.88, 0.84, 1.0)
const INSPECTOR_COLOR_BLOCKED := Color(0.95, 0.62, 0.58, 1.0)
const INSPECTOR_COLOR_WARN := Color(0.98, 0.80, 0.48, 1.0)
const INSPECTOR_COLOR_OWNED := Color(0.76, 0.96, 0.80, 1.0)
const INSPECTOR_COLOR_DEFAULT := Color(0.92, 0.92, 0.88, 1.0)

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
