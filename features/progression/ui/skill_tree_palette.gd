class_name SkillTreePalette
extends RefCounted

## Paleta Dark Horror táctica de alto contraste (obsidiana profunda / acero bruñido / marfil / acento carmesí):
## - Líneas activas en blanco marfil nítido; rutas disponibles en acero plateado discreto.
## - Medallones con profundidad de socket, bisel superior especular y aro metálico limpio.

# Fondo obsidiana profundo con foco radial frío y tenue bruma carmesí central
const BG_OBSIDIAN := Color(0.022, 0.025, 0.032, 1.0)
const BG_SPOTLIGHT := Color(0.072, 0.080, 0.098, 1.0)
const BG_CRIMSON_GLOW := Color(0.24, 0.038, 0.042, 0.085)

# Guías radiales y títulos de sección
const GUIDE_HEX_RING_COLOR := Color(0.58, 0.62, 0.70, 0.11)
const GUIDE_OUTER_RING_COLOR := Color(0.46, 0.50, 0.58, 0.065)
const GUIDE_ARM_COLOR := Color(0.52, 0.56, 0.64, 0.075)
const GUIDE_ACCENT_COLOR := Color(0.84, 0.22, 0.22, 0.36)
const SECTION_LABEL_COLOR := Color(0.84, 0.85, 0.88, 0.84)
const SECTION_SUB_LINE_COLOR := Color(0.58, 0.60, 0.66, 0.28)

# Sub-arcos de cluster
const CLUSTER_ARC_IDLE_COLOR := Color(0.42, 0.45, 0.52, 0.18)
const CLUSTER_ARC_BUYABLE_COLOR := Color(0.68, 0.70, 0.76, 0.28)
const CLUSTER_ARC_OWNED_COLOR := Color(0.90, 0.91, 0.94, 0.44)
const SUB_RING_ARC_IDLE_COLOR := Color(0.38, 0.40, 0.48, 0.13)
const SUB_RING_ARC_BUYABLE_COLOR := Color(0.64, 0.66, 0.72, 0.22)
const SUB_RING_ARC_OWNED_COLOR := Color(0.88, 0.90, 0.94, 0.34)

# Conexiones entre nodos (blanco marfil en activas, acero discreto en comprables)
const EDGE_DEFAULT_COLOR := Color(0.22, 0.235, 0.275, 0.68)
const EDGE_OWNED_COLOR := Color(0.93, 0.94, 0.97, 0.96)
const EDGE_BUYABLE_COLOR := Color(0.56, 0.58, 0.64, 0.74)
const EDGE_BLOCKED_ACTIVE_COLOR := Color(0.54, 0.24, 0.24, 0.72)
const EDGE_BLOCKED_COLOR := Color(0.30, 0.18, 0.19, 0.56)
const EDGE_KEYSTONE_COLOR := Color(0.44, 0.45, 0.50, 0.78)
const EDGE_SHADOW_COLOR := Color(0.012, 0.014, 0.018, 0.92)

# Profundidad y brillo metálico de medallones
const NODE_SOCKET_SHADOW := Color(0.008, 0.010, 0.014, 0.88)
const NODE_INNER_RECESS := Color(0.015, 0.018, 0.025, 0.56)
const NODE_SPECULAR_SHEEN := Color(1.0, 1.0, 1.0, 0.28)
const NODE_OWNED_SHEEN := Color(1.0, 1.0, 1.0, 0.58)
const NODE_ICON_SHADOW := Color(0.0, 0.0, 0.0, 0.45)

# Medallones de nodos
const NODE_OWNED_FILL := Color(0.88, 0.89, 0.92, 1.0)
const NODE_OWNED_RIM := Color(0.99, 0.99, 1.0, 1.0)
const NODE_OWNED_ICON := Color(0.07, 0.08, 0.11, 1.0)
const NODE_OWNED_HALO := Color(0.86, 0.90, 0.98, 0.20)

const NODE_BUYABLE_FILL := Color(0.115, 0.125, 0.148, 0.98)
const NODE_BUYABLE_RIM := Color(0.66, 0.68, 0.74, 0.90)
const NODE_BUYABLE_ICON := Color(0.80, 0.82, 0.86, 0.90)
const NODE_BUYABLE_HALO := Color(0.70, 0.74, 0.82, 0.09)

const NODE_WARN_FILL := Color(0.125, 0.118, 0.120, 0.98)
const NODE_WARN_RIM := Color(0.78, 0.54, 0.30, 0.92)
const NODE_WARN_ICON := Color(0.88, 0.68, 0.42, 0.92)
const NODE_WARN_HALO := Color(0.78, 0.50, 0.24, 0.10)

const NODE_LOCKED_FILL := Color(0.082, 0.088, 0.104, 0.98)
const NODE_LOCKED_RIM := Color(0.245, 0.262, 0.300, 0.92)
const NODE_LOCKED_ICON := Color(0.42, 0.45, 0.50, 0.78)
const NODE_PENDING_LOCKED_RIM := Color(0.56, 0.40, 0.24, 0.80)

const NODE_START_IDLE_FILL := Color(0.100, 0.108, 0.128, 0.98)
const NODE_START_IDLE_RIM := Color(0.58, 0.60, 0.66, 0.88)
const NODE_START_IDLE_ICON := Color(0.78, 0.80, 0.84, 0.88)

const NODE_BLOCKED_FILL := Color(0.088, 0.062, 0.068, 0.96)
const NODE_BLOCKED_RIM := Color(0.42, 0.21, 0.22, 0.80)
const NODE_BLOCKED_ICON := Color(0.48, 0.28, 0.30, 0.68)

# Aros externos de jerarquía, nodos especiales y selección
const RING_KEYSTONE_OUTER := Color(0.68, 0.70, 0.76, 0.88)
const RING_KEYSTONE_ACTIVE := Color(0.96, 0.97, 1.0, 0.98)
const RING_KEYSTONE_BLOCKED := Color(0.48, 0.22, 0.23, 0.72)
const RING_SPECIAL_IDLE := Color(0.66, 0.58, 0.48, 0.84)
const RING_SPECIAL_ACTIVE := Color(0.94, 0.86, 0.68, 0.96)
const RING_SPECIAL_HALO := Color(0.76, 0.66, 0.50, 0.12)
const RING_CENTER_COLOR := Color(0.80, 0.78, 0.74, 0.82)
const RING_START_OWNED_COLOR := Color(0.96, 0.97, 1.0, 0.98)
const RING_START_BUYABLE_COLOR := Color(0.72, 0.74, 0.80, 0.88)
const RING_START_IDLE_COLOR := Color(0.52, 0.55, 0.62, 0.72)
const RING_HOVER_COLOR := Color(0.88, 0.91, 0.96, 0.86)
const RING_SELECTED_COLOR := Color(0.97, 0.98, 1.0, 1.0)
const RING_SELECTED_ACCENT := Color(0.86, 0.19, 0.20, 0.94)
const RING_GAP_BG := Color(0.022, 0.025, 0.032, 0.96)

# Efectos de avance al desbloquear un nodo (destello blanco plata)
const FX_EDGE_SURGE_COLOR := Color(0.94, 0.95, 0.98, 0.95)
const FX_EDGE_CORE_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const FX_RING_PULSE_COLOR := Color(0.92, 0.94, 0.98, 0.92)
const FX_AWAKEN_COLOR := Color(0.72, 0.76, 0.84, 0.65)

const BADGE_WARN_BG := Color(0.78, 0.52, 0.26, 0.96)
const BADGE_WARN_RIM := Color(0.04, 0.04, 0.05, 0.95)
const CAPTION_BG_COLOR := Color(0.026, 0.029, 0.037, 0.95)
const CAPTION_BORDER_COLOR := Color(0.52, 0.55, 0.62, 0.60)
const CAPTION_ACCENT_COLOR := Color(0.86, 0.19, 0.20, 0.96)

# Colores del inspector flotante y HUD inferior
const INSPECTOR_TITLE_COLOR := Color(0.95, 0.96, 0.98, 1.0)
const INSPECTOR_COST_BUYABLE := Color(0.88, 0.26, 0.26, 1.0)
const INSPECTOR_COST_OWNED := Color(0.88, 0.91, 0.95, 0.96)
const INSPECTOR_COST_WARN := Color(0.86, 0.60, 0.32, 1.0)
const INSPECTOR_COST_BLOCKED := Color(0.72, 0.30, 0.30, 1.0)
const INSPECTOR_COST_LOCKED := Color(0.54, 0.57, 0.64, 0.92)
const INSPECTOR_META_MUTED := Color(0.58, 0.61, 0.68, 0.92)
const INSPECTOR_DESC_COLOR := Color(0.82, 0.84, 0.88, 0.95)

const POINTS_ACCENT_CRIMSON := Color(0.86, 0.19, 0.20, 1.0)
const POINTS_SUB_LABEL := Color(0.68, 0.71, 0.76, 0.92)


static func get_cluster_accent_color(_theme: int, active: bool) -> Color:
	return Color(0.90, 0.86, 0.74, 0.92) if active else Color(0.56, 0.54, 0.52, 0.62)


static func get_cluster_arc_color(_theme: int, owned_cnt: int, has_buyable: bool) -> Color:
	if owned_cnt > 0:
		return CLUSTER_ARC_OWNED_COLOR
	if has_buyable:
		return CLUSTER_ARC_BUYABLE_COLOR
	return CLUSTER_ARC_IDLE_COLOR


static func get_node_world_radius(node: SkillNodeData) -> float:
	if node == null:
		return 15.0
	var is_special: bool = (node.node_scope == SkillNodeData.NodeScope.SPECIAL or node.cluster_id != &"")
	var is_standalone_special: bool = (node.node_scope == SkillNodeData.NodeScope.SPECIAL and node.cluster_id == &"")
	match node.node_type:
		SkillNodeData.NodeType.CENTER:
			return 26.0
		SkillNodeData.NodeType.KEYSTONE:
			return 32.0
		SkillNodeData.NodeType.START:
			return 26.0
		SkillNodeData.NodeType.NOTABLE:
			if is_standalone_special:
				return 25.0
			return 23.5 if is_special else 21.0
		_:
			return 17.0 if is_special else 15.0
