class_name SkillTreePalette
extends RefCounted

## Paleta editorial de alto contraste estilo astrolabio táctico 360° para el árbol de habilidades.
## Separa la estética visual (marfil / pizarra / cobre cálido) de los recursos de datos.

# Fondo atmosférico carbón / pizarra azulada
const BG_TOP_COLOR := Color(0.112, 0.132, 0.165, 1.0)
const BG_EDGE_COLOR := Color(0.056, 0.068, 0.088, 1.0)
const WATERMARK_COLOR := Color(0.040, 0.050, 0.068, 0.42)

# Guías radiales y títulos flotantes
const GUIDE_HEX_RING_COLOR := Color(0.68, 0.74, 0.84, 0.11)
const GUIDE_OUTER_RING_COLOR := Color(0.46, 0.52, 0.62, 0.075)
const GUIDE_ARM_COLOR := Color(0.54, 0.60, 0.70, 0.085)
const GUIDE_ACCENT_COLOR := Color(0.80, 0.62, 0.46, 0.14)
const SECTION_LABEL_COLOR := Color(0.84, 0.86, 0.88, 0.82)
const SECTION_SUB_LINE_COLOR := Color(0.68, 0.72, 0.78, 0.28)

# Sub-arcos de cluster (arquitectónicos, sin manchas de color)
const CLUSTER_ARC_IDLE_COLOR := Color(0.42, 0.48, 0.58, 0.20)
const CLUSTER_ARC_BUYABLE_COLOR := Color(0.76, 0.68, 0.52, 0.34)
const CLUSTER_ARC_OWNED_COLOR := Color(0.82, 0.85, 0.90, 0.42)
const SUB_RING_ARC_IDLE_COLOR := Color(0.40, 0.46, 0.56, 0.13)
const SUB_RING_ARC_BUYABLE_COLOR := Color(0.74, 0.66, 0.50, 0.24)
const SUB_RING_ARC_OWNED_COLOR := Color(0.80, 0.84, 0.90, 0.32)

# Conexiones entre nodos (piedra dormida en rutas bloqueadas, marfil en rutas activas)
const EDGE_DEFAULT_COLOR := Color(0.22, 0.225, 0.24, 0.64)
const EDGE_OWNED_COLOR := Color(0.90, 0.92, 0.96, 0.96)
const EDGE_BUYABLE_COLOR := Color(0.86, 0.76, 0.56, 0.92)
const EDGE_BLOCKED_ACTIVE_COLOR := Color(0.56, 0.30, 0.30, 0.74)
const EDGE_BLOCKED_COLOR := Color(0.32, 0.22, 0.24, 0.58)
const EDGE_KEYSTONE_COLOR := Color(0.46, 0.44, 0.42, 0.74)
const EDGE_SHADOW_COLOR := Color(0.032, 0.040, 0.052, 0.94)

# Medallones de nodos (piedra tallada dormida vs metal iluminado al activar)
const NODE_OWNED_FILL := Color(0.88, 0.90, 0.94, 1.0)
const NODE_OWNED_RIM := Color(0.98, 0.99, 1.0, 1.0)
const NODE_OWNED_ICON := Color(0.08, 0.10, 0.14, 1.0)
const NODE_OWNED_HALO := Color(0.86, 0.90, 0.98, 0.20)

const NODE_BUYABLE_FILL := Color(0.125, 0.145, 0.185, 0.98)
const NODE_BUYABLE_RIM := Color(0.92, 0.82, 0.60, 0.98)
const NODE_BUYABLE_ICON := Color(0.94, 0.88, 0.76, 0.96)
const NODE_BUYABLE_HALO := Color(0.90, 0.74, 0.46, 0.22)

const NODE_WARN_FILL := Color(0.135, 0.138, 0.160, 0.98)
const NODE_WARN_RIM := Color(0.88, 0.64, 0.36, 0.96)
const NODE_WARN_ICON := Color(0.92, 0.74, 0.48, 0.94)
const NODE_WARN_HALO := Color(0.88, 0.56, 0.24, 0.18)

const NODE_LOCKED_FILL := Color(0.155, 0.158, 0.168, 0.98)
const NODE_LOCKED_RIM := Color(0.225, 0.230, 0.245, 0.94)
const NODE_LOCKED_ICON := Color(0.31, 0.315, 0.335, 0.64)
const NODE_LOCKED_STONE_HIGHLIGHT := Color(0.28, 0.285, 0.30, 0.58)
const NODE_LOCKED_STONE_SHADOW := Color(0.052, 0.055, 0.064, 0.92)
const NODE_LOCKED_STONE_RECESS := Color(0.095, 0.098, 0.108, 0.75)
const NODE_LOCKED_STONE_CRACK := Color(0.085, 0.088, 0.096, 0.42)
const NODE_PENDING_LOCKED_RIM := Color(0.70, 0.52, 0.28, 0.82)

const NODE_START_IDLE_FILL := Color(0.105, 0.130, 0.172, 0.96)
const NODE_START_IDLE_RIM := Color(0.48, 0.60, 0.76, 0.88)
const NODE_START_IDLE_ICON := Color(0.62, 0.74, 0.88, 0.86)

const NODE_BLOCKED_FILL := Color(0.115, 0.102, 0.115, 0.94)
const NODE_BLOCKED_RIM := Color(0.46, 0.25, 0.27, 0.80)
const NODE_BLOCKED_ICON := Color(0.50, 0.32, 0.34, 0.68)

# Aros externos de jerarquía, nodos especiales y selección
const RING_KEYSTONE_OUTER := Color(0.78, 0.80, 0.86, 0.88)
const RING_KEYSTONE_ACTIVE := Color(0.96, 0.97, 1.0, 0.98)
const RING_KEYSTONE_BLOCKED := Color(0.54, 0.28, 0.28, 0.72)
const RING_SPECIAL_IDLE := Color(0.84, 0.64, 0.38, 0.82)
const RING_SPECIAL_ACTIVE := Color(0.98, 0.82, 0.48, 0.98)
const RING_SPECIAL_HALO := Color(0.86, 0.62, 0.30, 0.12)
const RING_CENTER_COLOR := Color(0.76, 0.70, 0.56, 0.76)
const RING_START_OWNED_COLOR := Color(0.94, 0.96, 1.0, 0.96)
const RING_START_BUYABLE_COLOR := Color(0.90, 0.78, 0.54, 0.90)
const RING_START_IDLE_COLOR := Color(0.46, 0.58, 0.74, 0.65)
const RING_HOVER_COLOR := Color(0.90, 0.93, 0.98, 0.78)
const RING_SELECTED_COLOR := Color(0.99, 0.99, 1.0, 1.0)
const RING_GAP_BG := Color(0.06, 0.075, 0.10, 0.96)

# Efectos de avance al desbloquear un nodo
const FX_EDGE_SURGE_COLOR := Color(0.98, 0.86, 0.54, 0.96)
const FX_EDGE_CORE_COLOR := Color(1.0, 0.98, 0.92, 1.0)
const FX_RING_PULSE_COLOR := Color(0.96, 0.84, 0.52, 0.92)
const FX_AWAKEN_COLOR := Color(0.92, 0.76, 0.44, 0.72)

const BADGE_WARN_BG := Color(0.88, 0.62, 0.32, 0.98)
const BADGE_WARN_RIM := Color(0.08, 0.10, 0.14, 0.95)
const CAPTION_BG_COLOR := Color(0.055, 0.068, 0.088, 0.86)

# Colores editoriales del inspector flotante y contador inferior
const INSPECTOR_TITLE_COLOR := Color(0.94, 0.95, 0.97, 1.0)
const INSPECTOR_COST_BUYABLE := Color(0.84, 0.58, 0.42, 1.0)
const INSPECTOR_COST_OWNED := Color(0.86, 0.90, 0.94, 0.94)
const INSPECTOR_COST_WARN := Color(0.90, 0.68, 0.38, 1.0)
const INSPECTOR_COST_BLOCKED := Color(0.82, 0.42, 0.40, 1.0)
const INSPECTOR_COST_LOCKED := Color(0.56, 0.60, 0.68, 0.94)
const INSPECTOR_META_MUTED := Color(0.56, 0.60, 0.66, 0.90)
const INSPECTOR_DESC_COLOR := Color(0.80, 0.83, 0.87, 0.94)

const POINTS_ACCENT_COPPER := Color(0.84, 0.58, 0.42, 1.0)
const POINTS_SUB_LABEL := Color(0.62, 0.65, 0.70, 0.92)


static func get_cluster_accent_color(theme: int, active: bool) -> Color:
	var base: Color
	match theme:
		SkillNodeData.ClusterTheme.DAMAGE:
			base = Color(0.84, 0.48, 0.42, 1.0)
		SkillNodeData.ClusterTheme.DEFENSE:
			base = Color(0.46, 0.70, 0.82, 1.0)
		SkillNodeData.ClusterTheme.MOBILITY:
			base = Color(0.86, 0.74, 0.44, 1.0)
		SkillNodeData.ClusterTheme.UTILITY:
			base = Color(0.54, 0.76, 0.62, 1.0)
		_:
			base = RING_SPECIAL_IDLE
	return Color(base.r, base.g, base.b, 0.90 if active else 0.54)


static func get_cluster_arc_color(theme: int, owned_cnt: int, has_buyable: bool) -> Color:
	var base: Color
	match theme:
		SkillNodeData.ClusterTheme.DAMAGE:
			base = Color(0.76, 0.44, 0.40, 1.0)
		SkillNodeData.ClusterTheme.DEFENSE:
			base = Color(0.44, 0.64, 0.74, 1.0)
		SkillNodeData.ClusterTheme.MOBILITY:
			base = Color(0.78, 0.68, 0.42, 1.0)
		SkillNodeData.ClusterTheme.UTILITY:
			base = Color(0.50, 0.68, 0.58, 1.0)
		_:
			return CLUSTER_ARC_OWNED_COLOR if owned_cnt > 0 else (CLUSTER_ARC_BUYABLE_COLOR if has_buyable else CLUSTER_ARC_IDLE_COLOR)
	var alpha: float = 0.48 if owned_cnt > 0 else (0.36 if has_buyable else 0.24)
	return Color(base.r, base.g, base.b, alpha)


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
