class_name SkillTreePalette
extends RefCounted

## Paleta Dark Horror cohesiva de 3 tonos (obsidiana / hueso gastado / carmesí seco)
## alineada con `UiPalette` para el lienzo 360°, inspector y HUD del árbol.

# Fondo obsidiana con neblina carmesí muy tenue en el centro
const BG_OBSIDIAN := Color(0.022, 0.024, 0.029, 1.0)
const BG_VIGNETTE_CORE := Color(0.044, 0.036, 0.040, 0.65)
const BG_BLOOD_MIST := Color(0.22, 0.032, 0.036, 0.14)

# Guías radiales y títulos de sección
const GUIDE_HEX_RING_COLOR := Color(0.46, 0.45, 0.47, 0.09)
const GUIDE_OUTER_RING_COLOR := Color(0.38, 0.37, 0.39, 0.055)
const GUIDE_ARM_COLOR := Color(0.42, 0.41, 0.43, 0.065)
const GUIDE_ACCENT_COLOR := Color(0.72, 0.18, 0.19, 0.24)
const SECTION_LABEL_COLOR := Color(0.76, 0.73, 0.70, 0.74)
const SECTION_SUB_LINE_COLOR := Color(0.44, 0.42, 0.44, 0.22)

# Sub-arcos de cluster (cohesivos en hierro frío y carmesí apagado)
const CLUSTER_ARC_IDLE_COLOR := Color(0.32, 0.31, 0.34, 0.15)
const CLUSTER_ARC_BUYABLE_COLOR := Color(0.48, 0.19, 0.20, 0.20)
const CLUSTER_ARC_OWNED_COLOR := Color(0.76, 0.19, 0.20, 0.36)
const SUB_RING_ARC_IDLE_COLOR := Color(0.28, 0.27, 0.30, 0.11)
const SUB_RING_ARC_BUYABLE_COLOR := Color(0.44, 0.18, 0.19, 0.16)
const SUB_RING_ARC_OWNED_COLOR := Color(0.72, 0.19, 0.20, 0.26)

# Conexiones entre nodos (dormidas en hierro oscuro, comprables apagadas, activas en carmesí)
const EDGE_DEFAULT_COLOR := Color(0.155, 0.158, 0.172, 0.56)
const EDGE_OWNED_COLOR := Color(0.78, 0.19, 0.20, 0.92)
const EDGE_BUYABLE_COLOR := Color(0.36, 0.16, 0.17, 0.62)
const EDGE_BLOCKED_ACTIVE_COLOR := Color(0.36, 0.16, 0.17, 0.52)
const EDGE_BLOCKED_COLOR := Color(0.20, 0.13, 0.14, 0.42)
const EDGE_KEYSTONE_COLOR := Color(0.30, 0.28, 0.30, 0.65)
const EDGE_SHADOW_COLOR := Color(0.014, 0.015, 0.018, 0.92)

# Medallones de nodos (obsidiana mate bloqueada, disponibles discretos, adquiridos en hueso)
const NODE_OWNED_FILL := Color(0.84, 0.81, 0.77, 1.0)
const NODE_OWNED_RIM := Color(0.95, 0.92, 0.88, 1.0)
const NODE_OWNED_ICON := Color(0.06, 0.055, 0.06, 1.0)
const NODE_OWNED_HALO := Color(0.76, 0.17, 0.18, 0.18)

const NODE_BUYABLE_FILL := Color(0.070, 0.066, 0.074, 0.96)
const NODE_BUYABLE_RIM := Color(0.44, 0.21, 0.21, 0.76)
const NODE_BUYABLE_ICON := Color(0.58, 0.54, 0.52, 0.76)
const NODE_BUYABLE_HALO := Color(0.0, 0.0, 0.0, 0.0)

const NODE_WARN_FILL := Color(0.075, 0.068, 0.064, 0.96)
const NODE_WARN_RIM := Color(0.58, 0.38, 0.22, 0.84)
const NODE_WARN_ICON := Color(0.68, 0.52, 0.36, 0.84)
const NODE_WARN_HALO := Color(0.0, 0.0, 0.0, 0.0)

const NODE_LOCKED_FILL := Color(0.048, 0.050, 0.058, 0.96)
const NODE_LOCKED_RIM := Color(0.165, 0.172, 0.190, 0.86)
const NODE_LOCKED_ICON := Color(0.28, 0.29, 0.32, 0.56)
const NODE_PENDING_LOCKED_RIM := Color(0.42, 0.30, 0.20, 0.72)

const NODE_START_IDLE_FILL := Color(0.065, 0.064, 0.072, 0.96)
const NODE_START_IDLE_RIM := Color(0.48, 0.44, 0.42, 0.80)
const NODE_START_IDLE_ICON := Color(0.64, 0.60, 0.56, 0.82)

const NODE_BLOCKED_FILL := Color(0.058, 0.042, 0.046, 0.94)
const NODE_BLOCKED_RIM := Color(0.32, 0.15, 0.16, 0.72)
const NODE_BLOCKED_ICON := Color(0.38, 0.22, 0.23, 0.58)

# Aros externos de jerarquía, nodos especiales y selección
const RING_KEYSTONE_OUTER := Color(0.52, 0.49, 0.48, 0.80)
const RING_KEYSTONE_ACTIVE := Color(0.88, 0.22, 0.22, 0.96)
const RING_KEYSTONE_BLOCKED := Color(0.38, 0.16, 0.17, 0.65)
const RING_SPECIAL_IDLE := Color(0.54, 0.48, 0.44, 0.74)
const RING_SPECIAL_ACTIVE := Color(0.86, 0.24, 0.24, 0.94)
const RING_SPECIAL_HALO := Color(0.45, 0.12, 0.13, 0.08)
const RING_CENTER_COLOR := Color(0.62, 0.58, 0.54, 0.72)
const RING_START_OWNED_COLOR := Color(0.92, 0.89, 0.85, 0.96)
const RING_START_BUYABLE_COLOR := Color(0.56, 0.24, 0.24, 0.78)
const RING_START_IDLE_COLOR := Color(0.44, 0.42, 0.40, 0.60)
const RING_HOVER_COLOR := Color(0.82, 0.78, 0.74, 0.74)
const RING_SELECTED_COLOR := Color(0.95, 0.92, 0.88, 0.98)
const RING_GAP_BG := Color(0.025, 0.026, 0.032, 0.96)

# Efectos de avance al desbloquear un nodo (pulso carmesí)
const FX_EDGE_SURGE_COLOR := Color(0.86, 0.20, 0.21, 0.94)
const FX_EDGE_CORE_COLOR := Color(0.96, 0.88, 0.86, 0.98)
const FX_RING_PULSE_COLOR := Color(0.84, 0.22, 0.22, 0.90)
const FX_AWAKEN_COLOR := Color(0.58, 0.22, 0.22, 0.58)

const BADGE_WARN_BG := Color(0.68, 0.44, 0.22, 0.96)
const BADGE_WARN_RIM := Color(0.04, 0.04, 0.05, 0.95)
const CAPTION_BG_COLOR := Color(0.028, 0.030, 0.038, 0.92)
const CAPTION_BORDER_COLOR := Color(0.76, 0.18, 0.19, 0.70)

# Colores del inspector flotante y contador inferior
const INSPECTOR_TITLE_COLOR := Color(0.94, 0.92, 0.89, 1.0)
const INSPECTOR_COST_BUYABLE := Color(0.86, 0.24, 0.24, 1.0)
const INSPECTOR_COST_OWNED := Color(0.86, 0.84, 0.80, 0.95)
const INSPECTOR_COST_WARN := Color(0.76, 0.50, 0.26, 1.0)
const INSPECTOR_COST_BLOCKED := Color(0.64, 0.26, 0.26, 1.0)
const INSPECTOR_COST_LOCKED := Color(0.48, 0.50, 0.56, 0.92)
const INSPECTOR_META_MUTED := Color(0.52, 0.53, 0.58, 0.90)
const INSPECTOR_DESC_COLOR := Color(0.78, 0.78, 0.80, 0.94)

const POINTS_ACCENT_CRIMSON := Color(0.86, 0.19, 0.20, 1.0)
const POINTS_SUB_LABEL := Color(0.58, 0.58, 0.62, 0.90)


static func get_cluster_accent_color(_theme: int, active: bool) -> Color:
	return Color(0.82, 0.22, 0.22, 0.88) if active else Color(0.48, 0.45, 0.43, 0.56)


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
