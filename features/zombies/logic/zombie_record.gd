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


func to_dict() -> Dictionary:
	return {
		"zombie_id": String(zombie_id),
		"archetype_id": String(archetype_id),
		"variant_index": variant_index,
		"position": _vec3_to_array(position),
		"yaw": yaw,
		"desired_velocity": _vec3_to_array(desired_velocity),
		"knockback_velocity": _vec3_to_array(knockback_velocity),
		"hp": hp,
		"max_hp": max_hp,
		"is_dead": is_dead,
		"is_dismembered": is_dismembered,
		"lod_tier": int(lod_tier),
		"ai_state": int(ai_state),
		"state_timer": state_timer,
		"attack_cooldown_timer": attack_cooldown_timer,
		"attack_windup_timer": attack_windup_timer,
		"attack_pending": attack_pending,
		"alert_timer": alert_timer,
		"wander_target": _vec3_to_array(wander_target),
		"wander_timer": wander_timer,
		"investigate_pos": _vec3_to_array(investigate_pos),
		"investigate_timer": investigate_timer,
		"target_id": String(target_id),
		"target_pos": _vec3_to_array(target_pos),
		"mid_accum": mid_accum,
		"far_accum": far_accum,
		"dead_cleanup_timer": dead_cleanup_timer,
	}


static func from_dict(data: Dictionary) -> ZombieRecord:
	var rec := ZombieRecord.new()
	rec.zombie_id = StringName(str(data.get("zombie_id", "")))
	var arch_str: String = str(data.get("archetype_id", "common"))
	rec.archetype_id = StringName(arch_str if not arch_str.is_empty() else "common")
	rec.variant_index = maxi(0, int(data.get("variant_index", 0)))

	rec.position = _array_to_vec3(data.get("position", []))
	rec.yaw = float(data.get("yaw", 0.0))
	rec.desired_velocity = _array_to_vec3(data.get("desired_velocity", []))
	rec.knockback_velocity = _array_to_vec3(data.get("knockback_velocity", []))

	rec.max_hp = maxf(1.0, float(data.get("max_hp", 100.0)))
	rec.is_dead = bool(data.get("is_dead", false))
	rec.hp = 0.0 if rec.is_dead else clampf(float(data.get("hp", rec.max_hp)), 0.0, rec.max_hp)
	if rec.hp <= 0.0:
		rec.is_dead = true
	rec.is_dismembered = bool(data.get("is_dismembered", false))

	var tier_int: int = clampi(int(data.get("lod_tier", int(SimLod.Tier.FAR))), int(SimLod.Tier.NEAR), int(SimLod.Tier.FAR))
	rec.lod_tier = tier_int as SimLod.Tier
	var state_int: int = clampi(int(data.get("ai_state", int(ZombieStateMachine.AiState.WANDER))), int(ZombieStateMachine.AiState.IDLE), int(ZombieStateMachine.AiState.DEAD))
	rec.ai_state = ZombieStateMachine.AiState.DEAD if rec.is_dead else (state_int as ZombieStateMachine.AiState)

	rec.state_timer = maxf(0.0, float(data.get("state_timer", 0.0)))
	rec.attack_cooldown_timer = maxf(0.0, float(data.get("attack_cooldown_timer", 0.0)))
	rec.attack_windup_timer = maxf(0.0, float(data.get("attack_windup_timer", 0.0)))
	rec.attack_pending = bool(data.get("attack_pending", false)) and not rec.is_dead
	rec.alert_timer = maxf(0.0, float(data.get("alert_timer", 0.0)))

	rec.wander_target = _array_to_vec3(data.get("wander_target", []))
	rec.wander_timer = maxf(0.0, float(data.get("wander_timer", 0.0)))
	rec.investigate_pos = _array_to_vec3(data.get("investigate_pos", []))
	rec.investigate_timer = maxf(0.0, float(data.get("investigate_timer", 0.0)))

	rec.target_id = StringName(str(data.get("target_id", "")))
	rec.target_pos = _array_to_vec3(data.get("target_pos", []))

	rec.mid_accum = maxf(0.0, float(data.get("mid_accum", 0.0)))
	rec.far_accum = maxf(0.0, float(data.get("far_accum", 0.0)))
	rec.dead_cleanup_timer = maxf(0.0, float(data.get("dead_cleanup_timer", 0.0)))
	return rec


static func _vec3_to_array(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _array_to_vec3(raw: Variant) -> Vector3:
	if raw is Array and (raw as Array).size() >= 3:
		var a := raw as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO

