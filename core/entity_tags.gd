class_name EntityTags
extends RefCounted

## Contrato compartido entre módulos para identificar entidades sin referenciar sus scripts:
## grupos de escena, clave de metadato con el ID y tipos de entidad que viajan en `EventBus.entity_died`.
## Los valores de TYPE_ZOMBIE_* deben coincidir con `entity_type` de los ZombieArchetypeData (data/zombies/).

# Grupos de escena
const GROUP_PLAYER: StringName = &"player"
const GROUP_ZOMBIE: StringName = &"zombie"
const GROUP_COMPANION: StringName = &"companion_actor"
const GROUP_VAULTABLE_OBSTACLE: StringName = &"vaultable_obstacle"
const GROUP_HIGH_OBSTACLE: StringName = &"high_obstacle"

# Metadato con el ID de la entidad (set_meta / get_meta / has_meta)
const META_ENTITY_ID: StringName = &"entity_id"

# Tipos de entidad (entity_died)
const TYPE_PLAYER: StringName = &"player"
const TYPE_SURVIVOR: StringName = &"survivor"
const TYPE_COMPANION: StringName = &"companion"
const TYPE_TARGET_DUMMY: StringName = &"target_dummy"
const TYPE_ZOMBIE_COMMON: StringName = &"zombie_common"
const TYPE_ZOMBIE_TANK: StringName = &"zombie_tank"

## Tipos de entidad aliada o neutral: su muerte no otorga XP.
const NON_XP_TYPES: Array[StringName] = [TYPE_PLAYER, TYPE_SURVIVOR, TYPE_COMPANION, TYPE_TARGET_DUMMY]

# Órdenes tácticas de acompañantes (contrato compartido para UI / EventBus / IA)
const ORDER_FOLLOW: StringName = &"follow"
const ORDER_HOLD: StringName = &"hold"
const ORDER_STEALTH: StringName = &"stealth"
const ORDER_CYCLE: Array[StringName] = [ORDER_FOLLOW, ORDER_HOLD, ORDER_STEALTH]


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
