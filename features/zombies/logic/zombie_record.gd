class_name ZombieRecord
extends RefCounted

## Registro de estado en memoria para un zombi individual (sin dependencia de nodos).

var zombie_id: StringName = &""
var archetype_id: StringName = &"common"
var variant_index: int = 0

var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var desired_velocity: Vector3 = Vector3.ZERO
var knockback_velocity: Vector3 = Vector3.ZERO

var hp: float = 100.0
var max_hp: float = 100.0
var is_dead: bool = false
var is_dismembered: bool = false

var lod_tier: SimLod.Tier = SimLod.Tier.FAR
var ai_state: ZombieStateMachine.AiState = ZombieStateMachine.AiState.WANDER

var state_timer: float = 0.0
var attack_cooldown_timer: float = 0.0
var attack_windup_timer: float = 0.0
var attack_pending: bool = false
var alert_timer: float = 0.0

var wander_target: Vector3 = Vector3.ZERO
var wander_timer: float = 0.0
var investigate_pos: Vector3 = Vector3.ZERO
var investigate_timer: float = 0.0

var target_id: StringName = &""
var target_pos: Vector3 = Vector3.ZERO

var mid_accum: float = 0.0
var far_accum: float = 0.0
var dead_cleanup_timer: float = 0.0
