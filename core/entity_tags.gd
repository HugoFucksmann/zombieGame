class_name EntityTags
extends RefCounted

## Contrato compartido entre módulos para identificar entidades sin referenciar sus scripts:
## - Grupos de escena y claves de metadato (`META_*`).
## - Propiedades de contrato esperadas en actores aliados (`GROUP_PLAYER` / `GROUP_COMPANION`):
##   `is_dead: bool`, `stealth_visibility_mult: float`, `aim_forward_dir: Vector3`.
## - Tipos de entidad que viajan en `EventBus.entity_died` (TYPE_MUTANT_* coincide con MutantArchetypeData).

# Grupos de escena
const GROUP_PLAYER: StringName = &"player"
const GROUP_MUTANT: StringName = &"mutant"
const GROUP_COMPANION: StringName = &"companion_actor"
## Obstáculo que los mutados/compañeros pueden superar (vallas, barricadas, vehículos).
## La ALTURA no se declara: la sonda (`ObstacleProbeUtils`) la mide. Ver `core/README.md`.
const GROUP_CLIMBABLE_OBSTACLE: StringName = &"climbable_obstacle"
## Legado: equivale a `GROUP_CLIMBABLE_OBSTACLE`. Se mantiene para no romper escenas existentes.
const GROUP_VAULTABLE_OBSTACLE: StringName = &"vaultable_obstacle"
const GROUP_HIGH_OBSTACLE: StringName = &"high_obstacle"
## Edificio fijo de la ciudad autorada: sólido y permanente (no se poda al colocar una base).
const GROUP_CITY_STRUCTURE: StringName = &"city_structure"
const GROUP_BASE_STRUCTURE: StringName = &"base_structure"
const GROUP_HAZARD_TRAP: StringName = &"hazard_trap"
const GROUP_TRANSIENT_FX: StringName = &"combat_transient_fx"

# Capas/máscaras físicas compartidas (1=Suelo/Muros, 2=Aliados, 4=Mutados, 8=Blancos, 16=Reja pasante a tiros/LOS)
const LAYER_WORLD_SOLID: int = 1
const LAYER_ALLY: int = 2
const LAYER_MUTANT: int = 4
const LAYER_TARGET_DUMMY: int = 8
const LAYER_BALLISTIC_TRANSPARENT: int = 16
const MASK_SOLID_ENV: int = LAYER_WORLD_SOLID
const MASK_ACTOR_MOVE_ENV: int = LAYER_WORLD_SOLID | LAYER_BALLISTIC_TRANSPARENT

# Metadato con el ID de la entidad (set_meta / get_meta / has_meta)
const META_ENTITY_ID: StringName = &"entity_id"
# Metadato auxiliar de referencia de estructura para puntería de construcción (ej. marco de puerta abierta) sin recibir disparos.
const META_STRUCTURE_REF: StringName = &"structure_id_ref"
# Metadato (bool) de un actor mutado: true si ya está alerta (investiga, persigue o ataca). Lo publica el
# módulo de mutados y lo leen otros módulos (p. ej. acompañantes) para no disparar a mutados que no los notaron.
const META_ALERTED: StringName = &"alerted"
# Metadato (bool) de un actor mutado: true si está en pleno ataque (ventana de golpe o recién golpeando).
const META_ATTACKING: StringName = &"attacking"
# Metadato (StringName) de un acompañante: ID del mutado que tiene fijado como objetivo (evita que todos disparen al mismo).
const META_THREAT_ID: StringName = &"threat_id"
# Metadato opcional de un obstáculo (StaticBody3D): su tipo, para sonido y reacciones al chocar.
const META_OBSTACLE_KIND: StringName = &"obstacle_kind"
# Metadatos de trampa de peligro ambiental para evasión de acompañantes.
const META_HAZARD_RADIUS: StringName = &"hazard_radius"
const META_HAZARD_HALF_EXTENT: StringName = &"hazard_half_extent"

# Tipos de obstáculo (valor de META_OBSTACLE_KIND)
const OBSTACLE_KIND_FENCE: StringName = &"fence"
const OBSTACLE_KIND_BARRICADE: StringName = &"barricade"
const OBSTACLE_KIND_VEHICLE: StringName = &"vehicle"
const OBSTACLE_KIND_WALL: StringName = &"wall"

# Tipos de entidad (entity_died)
const TYPE_PLAYER: StringName = &"player"
const TYPE_SURVIVOR: StringName = &"survivor"
const TYPE_COMPANION: StringName = &"companion"
const TYPE_TARGET_DUMMY: StringName = &"target_dummy"
const TYPE_MUTANT_COMMON: StringName = &"mutant_common"
const TYPE_MUTANT_TANK: StringName = &"mutant_tank"
const TYPE_MUTANT_CRAWLER: StringName = &"mutant_crawler"
const TYPE_MUTANT_LONG: StringName = &"mutant_long"
const TYPE_BASE_STRUCTURE: StringName = &"base_structure"
const SOURCE_HIGH_WALL_COLLAPSE: StringName = &"high_wall_collapse"

## Tipos de entidad aliada o neutral: su muerte no otorga XP.
const NON_XP_TYPES: Array[StringName] = [TYPE_PLAYER, TYPE_SURVIVOR, TYPE_COMPANION, TYPE_TARGET_DUMMY, TYPE_BASE_STRUCTURE]

# Órdenes tácticas de acompañantes (contrato compartido para UI / EventBus / IA)
const ORDER_FOLLOW: StringName = &"follow"
const ORDER_HOLD: StringName = &"hold"
const ORDER_STEALTH: StringName = &"stealth"
const ORDER_CYCLE: Array[StringName] = [ORDER_FOLLOW, ORDER_HOLD, ORDER_STEALTH]

# Métricas compartidas de sigilo, ruido de pasos y agachado (jugador y acompañantes)
const CAPSULE_CROUCH_HEIGHT: float = 1.18
const FOOTSTEP_NOISE_SPRINT: float = 11.0
const FOOTSTEP_NOISE_WALK: float = 4.2
const FOOTSTEP_NOISE_CROUCH: float = 1.4
const STEALTH_VIS_CROUCH: float = 0.55
const STEALTH_VIS_CROUCH_FLASHLIGHT: float = 0.78
const STEALTH_VIS_ALERT: float = 1.12


static func is_valid_companion_order(order_id: StringName) -> bool:
	return order_id == ORDER_FOLLOW or order_id == ORDER_HOLD or order_id == ORDER_STEALTH


static func get_companion_order_label(order_id: StringName) -> String:
	match order_id:
		ORDER_HOLD:
			return "Mantener"
		ORDER_STEALTH:
			return "Sigilo"
		_:
			return "Seguir"


static func compute_stealth_visibility(is_crouching: bool, is_sprinting: bool, flashlight_on: bool = false) -> float:
	if is_crouching:
		return STEALTH_VIS_CROUCH_FLASHLIGHT if flashlight_on else STEALTH_VIS_CROUCH
	return STEALTH_VIS_ALERT if (is_sprinting or flashlight_on) else 1.0


static func compute_footstep_noise_radius(is_crouching: bool, is_sprinting: bool) -> float:
	if is_sprinting:
		return FOOTSTEP_NOISE_SPRINT
	return FOOTSTEP_NOISE_CROUCH if is_crouching else FOOTSTEP_NOISE_WALK


static func is_actor_dead(node: Node) -> bool:
	if node == null:
		return false
	var dead_val: Variant = node.get(&"is_dead")
	return bool(dead_val) if dead_val is bool else false


static func get_actor_stealth_visibility(node: Node) -> float:
	if node == null:
		return 1.0
	var vis_val: Variant = node.get(&"stealth_visibility_mult")
	return float(vis_val) if (vis_val is float or vis_val is int) else 1.0


static func is_actor_flashlight_on(node: Node) -> bool:
	if node == null:
		return false
	var light_val: Variant = node.get(&"flashlight_on")
	return bool(light_val) if light_val is bool else false


static func is_actor_invulnerable(node: Node) -> bool:
	if node == null:
		return false
	var inv_val: Variant = node.get(&"is_invulnerable")
	if inv_val is bool and bool(inv_val):
		return true
	var hc: Variant = node.get(&"health_component")
	if hc is Object:
		var logic_val: Variant = (hc as Object).get(&"logic")
		if logic_val is Object:
			var logic_inv: Variant = (logic_val as Object).get(&"invulnerable")
			if logic_inv is bool:
				return bool(logic_inv)
	return false


static func find_actor_by_id(
	tree: SceneTree,
	entity_id: StringName,
	groups: Array[StringName] = [GROUP_PLAYER, GROUP_COMPANION]
) -> Node3D:
	if tree == null or entity_id == &"":
		return null
	for group_name: StringName in groups:
		for node: Node in tree.get_nodes_in_group(group_name):
			var node_3d := node as Node3D
			if node_3d != null and is_instance_valid(node_3d) and node_3d.get_meta(META_ENTITY_ID, &"") == entity_id:
				return node_3d
	return null


static func is_allied_actor_id(tree: SceneTree, entity_id: StringName) -> bool:
	return find_actor_by_id(tree, entity_id) != null


static func get_actor_aim_forward(node: Node3D) -> Vector3:
	if node == null:
		return Vector3.FORWARD
	var dir_val: Variant = node.get(&"aim_forward_dir")
	if dir_val is Vector3:
		return dir_val as Vector3
	var basis_ref: Basis = node.global_basis if node.is_inside_tree() else node.basis
	return -basis_ref.z


static func get_actor_current_hp(node: Node) -> float:
	if node == null:
		return 0.0
	var hc: Variant = node.get(&"health_component")
	if hc is Object:
		var logic_val: Variant = (hc as Object).get(&"logic")
		if logic_val is Object:
			var cur_val: Variant = (logic_val as Object).get(&"current_hp")
			if cur_val is float or cur_val is int:
				return maxf(0.0, float(cur_val))
	var direct_hp: Variant = node.get(&"current_hp")
	if direct_hp is float or direct_hp is int:
		return maxf(0.0, float(direct_hp))
	return 0.0


static func reset_actor_velocity(node: Node) -> void:
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO

