class_name MutantRecord
extends RefCounted

## Registro de estado en memoria para un mutado individual (sin dependencia de nodos).

enum TacticalRole {
	FRONT = 0,
	FLANK_LEFT = 1,
	FLANK_RIGHT = 2,
	ENCIRCLE = 3,
}

enum BarrierRole {
	NONE = 0,
	ATTACKER = 1,
	QUEUED = 2,
}

var mutant_id: StringName = &""
var archetype_id: StringName = &"common"
## Id persistido de la variante visual; `variant_index` es solo el índice resuelto en runtime.
var variant_id: StringName = &""
var variant_index: int = 0
var spawn_chunk_key: String = ""

var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var desired_velocity: Vector3 = Vector3.ZERO
var knockback_velocity: Vector3 = Vector3.ZERO

var hp: float = 100.0
var max_hp: float = 100.0
var threat_dmg_mult: float = 1.0
var threat_spd_mult: float = 1.0
var is_dead: bool = false
var is_dismembered: bool = false

var lod_tier: SimLod.Tier = SimLod.Tier.FAR
var ai_state: MutantStateMachine.AiState = MutantStateMachine.AiState.WANDER

var state_timer: float = 0.0
var attack_cooldown_timer: float = 0.0
var attack_windup_timer: float = 0.0
var attack_pending: bool = false
# Mordida en curso (no se guarda: al cargar el mutado vuelve a perseguir)
var grab_target_id: StringName = &""
var grab_elapsed: float = 0.0
var bite_tick_timer: float = 0.0
var grab_cooldown_timer: float = 0.0
var alert_timer: float = 0.0
var awareness: float = 0.0 # 0..1: confirmación gradual de un avistamiento

var wander_target: Vector3 = Vector3.ZERO
var wander_timer: float = 0.0
var investigate_pos: Vector3 = Vector3.ZERO
var investigate_timer: float = 0.0

var target_id: StringName = &""
var target_pos: Vector3 = Vector3.ZERO

# Táctica, evasión, atasco y salto sobre barricadas
var tactical_role: TacticalRole = TacticalRole.FRONT
var agile_dodger: bool = false
var last_assigned_target_id: StringName = &""

var avoid_turn_dir: float = 0.0
var avoid_commit_timer: float = 0.0

var sidestep_timer: float = 0.0
var sidestep_cooldown: float = 0.0
var sidestep_dir: float = 1.0

var stuck_anchor_pos: Vector3 = Vector3.ZERO
var stuck_timer: float = 0.0
var stuck_escape_timer: float = 0.0

## Rodeo de obstáculos anchos (seguimiento de pared, `MutantDetourLogic`). Transitorio: no se guarda.
## `wall_normal`: normal en planta del muro que frena al mutado (NEAR: contactos del cuerpo; MID/FAR: estimada por
## `MutantAiLogic.resolve_light_move`); cero si no toca ninguno.
var wall_normal: Vector3 = Vector3.ZERO
## Lado de rodeo: +1 = muro a la izquierda (gira a la derecha), -1 = al revés, 0 = sin rodeo.
var detour_side: float = 0.0
var detour_timer: float = 0.0
var detour_free_time: float = 0.0
var detour_stalls: int = 0
## Último muro tocado durante el rodeo (para doblar sus esquinas y saber si el objetivo sigue detrás).
var detour_last_normal: Vector3 = Vector3.ZERO
## Memoria del último lado usado: al chocar otra cara del mismo obstáculo sigue por el mismo lado.
var detour_memory_timer: float = 0.0

## Pila contra un muro (`MutantPileLogic`). Transitorio: no se guarda (al cargar, la pila se rehace).
enum PileRole { NONE = 0, BODY = 1, BRACE = 2, ANCHOR = 3, CLIMBER = 4 }
## Clave de la cara de muro de la pila en la que participa ("" = ninguna).
var pile_key: String = ""
var pile_role: int = PileRole.NONE
## Al terminar el cruce en curso, se deja caer hasta aquí (subida por un ancla: escalera y luego caída).
var pending_drop_pos: Vector3 = Vector3.INF
## Cara de un obstáculo del mundo contra la que empuja este tick sin poder trepar solo (la recoge la simulación).
var pile_request: MutantWallFace = null
## Alcance para trepar solo (último tick): con algo escalable más alto y nadie para apilarse, se rodea.
var solo_climb_reach: float = 0.0

## Cruce cinemático en curso (vault / paso / vuelco). `traversal.is_graceful()`: paso erguido de un pesado.
var traversal: TraversalState = TraversalState.new()
var vault_cooldown_timer: float = 0.0
var barrier_pressure_timer: float = 0.0
var crossing_knockdown_sec: float = 2.0

# Ralentización, foso y ataque a estructuras bloqueantes de base
var slow_factor: float = 1.0
var slow_timer: float = 0.0
var barrier_target_id: StringName = &""
var barrier_attack_pos: Vector3 = Vector3.ZERO
var pit_exit_pos: Vector3 = Vector3.ZERO
var pit_id: StringName = &""
var pit_cooldown_timer: float = 0.0

# Lecturas efímeras del tick (no requieren persistencia)
var last_sensor: Dictionary = {}
var last_crowd_behind: int = 0
var barrier_role: int = BarrierRole.NONE
var barrier_queue_structure_id: StringName = &""
var barrier_queue_face_pos: Vector3 = Vector3.ZERO
var barrier_queue_hold_pos: Vector3 = Vector3.ZERO
var los_cache: Dictionary = {} # target_id -> {"ok": bool, "timer": float}

var mid_accum: float = 0.0
var far_accum: float = 0.0
var dead_cleanup_timer: float = 0.0


## True si el mutado ya notó a alguien: investiga, persigue, ataca o conserva un objetivo.
func is_alerted() -> bool:
	if is_dead:
		return false
	return (
		ai_state == MutantStateMachine.AiState.INVESTIGATE
		or ai_state == MutantStateMachine.AiState.CHASE
		or ai_state == MutantStateMachine.AiState.ATTACK
		or ai_state == MutantStateMachine.AiState.BITING
		or target_id != &""
	)


## True si está atacando de verdad (golpe en curso o en pleno combate cuerpo a cuerpo).
func is_attacking() -> bool:
	return not is_dead and (ai_state == MutantStateMachine.AiState.ATTACK or attack_pending)


func to_dict() -> Dictionary:
	var out: Dictionary = _core_dict()
	out.merge(traversal.to_dict())
	return out


func _core_dict() -> Dictionary:
	return {
		"mutant_id": String(mutant_id),
		"archetype_id": String(archetype_id),
		"variant_id": String(variant_id),
		"spawn_chunk_key": spawn_chunk_key,
		# En una pila está elevado sobre otros cuerpos: se guarda a ras de suelo (al cargar la pila no existe).
		"position": _vec3_to_array(Vector3(position.x, 0.0, position.z) if MutantStateMachine.is_held(ai_state) else position),
		"yaw": yaw,
		"desired_velocity": _vec3_to_array(desired_velocity),
		"knockback_velocity": _vec3_to_array(knockback_velocity),
		"hp": hp,
		"max_hp": max_hp,
		"threat_dmg_mult": threat_dmg_mult,
		"threat_spd_mult": threat_spd_mult,
		"is_dead": is_dead,
		"is_dismembered": is_dismembered,
		"lod_tier": int(lod_tier),
		"ai_state": int(MutantStateMachine.AiState.CHASE) if (MutantStateMachine.is_held(ai_state) or ai_state == MutantStateMachine.AiState.BITING) else int(ai_state),
		"state_timer": state_timer,
		"attack_cooldown_timer": attack_cooldown_timer,
		"attack_windup_timer": attack_windup_timer,
		"attack_pending": attack_pending,
		"alert_timer": alert_timer,
		"awareness": awareness,
		"wander_target": _vec3_to_array(wander_target),
		"wander_timer": wander_timer,
		"investigate_pos": _vec3_to_array(investigate_pos),
		"investigate_timer": investigate_timer,
		"target_id": String(target_id),
		"target_pos": _vec3_to_array(target_pos),
		"tactical_role": int(tactical_role),
		"agile_dodger": agile_dodger,
		"last_assigned_target_id": String(last_assigned_target_id),
		"avoid_turn_dir": avoid_turn_dir,
		"avoid_commit_timer": avoid_commit_timer,
		"sidestep_timer": sidestep_timer,
		"sidestep_cooldown": sidestep_cooldown,
		"sidestep_dir": sidestep_dir,
		"stuck_anchor_pos": _vec3_to_array(stuck_anchor_pos),
		"stuck_timer": stuck_timer,
		"stuck_escape_timer": stuck_escape_timer,
		"vault_cooldown_timer": vault_cooldown_timer,
		"barrier_pressure_timer": barrier_pressure_timer,
		"crossing_knockdown_sec": crossing_knockdown_sec,
		"slow_factor": slow_factor,
		"slow_timer": slow_timer,
		"pit_exit_pos": _vec3_to_array(pit_exit_pos),
		"pit_id": String(pit_id),
		"pit_cooldown_timer": pit_cooldown_timer,
		"mid_accum": mid_accum,
		"far_accum": far_accum,
		"dead_cleanup_timer": dead_cleanup_timer,
	}


static func from_dict(data: Dictionary) -> MutantRecord:
	var rec := MutantRecord.new()
	rec.mutant_id = StringName(str(data.get("mutant_id", "")))
	var arch_str: String = str(data.get("archetype_id", "common"))
	rec.archetype_id = StringName(arch_str if not arch_str.is_empty() else "common")
	rec.variant_id = StringName(str(data.get("variant_id", "")))
	rec.spawn_chunk_key = str(data.get("spawn_chunk_key", ""))

	rec.position = _array_to_vec3(data.get("position", []))
	rec.yaw = float(data.get("yaw", 0.0))
	rec.desired_velocity = _array_to_vec3(data.get("desired_velocity", []))
	rec.knockback_velocity = _array_to_vec3(data.get("knockback_velocity", []))

	rec.max_hp = maxf(1.0, float(data.get("max_hp", 100.0)))
	rec.threat_dmg_mult = clampf(float(data.get("threat_dmg_mult", 1.0)), 0.5, 4.0)
	rec.threat_spd_mult = clampf(float(data.get("threat_spd_mult", 1.0)), 0.5, 2.0)
	rec.is_dead = bool(data.get("is_dead", false))
	rec.hp = 0.0 if rec.is_dead else clampf(float(data.get("hp", rec.max_hp)), 0.0, rec.max_hp)
	if rec.hp <= 0.0:
		rec.is_dead = true
	rec.is_dismembered = bool(data.get("is_dismembered", false))

	var tier_int: int = clampi(int(data.get("lod_tier", int(SimLod.Tier.FAR))), int(SimLod.Tier.NEAR), int(SimLod.Tier.FAR))
	rec.lod_tier = tier_int as SimLod.Tier
	var state_int: int = clampi(
		int(data.get("ai_state", int(MutantStateMachine.AiState.WANDER))),
		int(MutantStateMachine.AiState.IDLE),
		int(MutantStateMachine.AiState.PIT_TRAPPED)
	)
	rec.ai_state = MutantStateMachine.AiState.DEAD if rec.is_dead else (state_int as MutantStateMachine.AiState)

	rec.state_timer = maxf(0.0, float(data.get("state_timer", 0.0)))
	rec.attack_cooldown_timer = maxf(0.0, float(data.get("attack_cooldown_timer", 0.0)))
	rec.attack_windup_timer = maxf(0.0, float(data.get("attack_windup_timer", 0.0)))
	rec.attack_pending = bool(data.get("attack_pending", false)) and not rec.is_dead
	rec.alert_timer = maxf(0.0, float(data.get("alert_timer", 0.0)))
	rec.awareness = clampf(float(data.get("awareness", 0.0)), 0.0, 1.0)

	rec.wander_target = _array_to_vec3(data.get("wander_target", []))
	rec.wander_timer = maxf(0.0, float(data.get("wander_timer", 0.0)))
	rec.investigate_pos = _array_to_vec3(data.get("investigate_pos", []))
	rec.investigate_timer = maxf(0.0, float(data.get("investigate_timer", 0.0)))

	rec.target_id = StringName(str(data.get("target_id", "")))
	rec.target_pos = _array_to_vec3(data.get("target_pos", []))

	var role_int: int = clampi(int(data.get("tactical_role", int(TacticalRole.FRONT))), int(TacticalRole.FRONT), int(TacticalRole.ENCIRCLE))
	rec.tactical_role = role_int as TacticalRole
	rec.agile_dodger = bool(data.get("agile_dodger", false))
	rec.last_assigned_target_id = StringName(str(data.get("last_assigned_target_id", "")))

	rec.avoid_turn_dir = clampf(float(data.get("avoid_turn_dir", 0.0)), -1.0, 1.0)
	rec.avoid_commit_timer = maxf(0.0, float(data.get("avoid_commit_timer", 0.0)))

	rec.sidestep_timer = maxf(0.0, float(data.get("sidestep_timer", 0.0)))
	rec.sidestep_cooldown = maxf(0.0, float(data.get("sidestep_cooldown", 0.0)))
	var sd: float = float(data.get("sidestep_dir", 1.0))
	rec.sidestep_dir = -1.0 if sd < 0.0 else 1.0

	rec.stuck_anchor_pos = _array_to_vec3(data.get("stuck_anchor_pos", [rec.position.x, rec.position.y, rec.position.z]))
	rec.stuck_timer = maxf(0.0, float(data.get("stuck_timer", 0.0)))
	rec.stuck_escape_timer = maxf(0.0, float(data.get("stuck_escape_timer", 0.0)))

	rec.traversal.from_dict(data, rec.position.y)
	rec.vault_cooldown_timer = maxf(0.0, float(data.get("vault_cooldown_timer", 0.0)))
	rec.barrier_pressure_timer = maxf(0.0, float(data.get("barrier_pressure_timer", 0.0)))
	rec.crossing_knockdown_sec = maxf(0.0, float(data.get("crossing_knockdown_sec", 2.0)))
	rec.slow_factor = clampf(float(data.get("slow_factor", 1.0)), 0.15, 1.0)
	rec.slow_timer = maxf(0.0, float(data.get("slow_timer", 0.0)))
	if rec.slow_timer <= 0.0:
		rec.slow_factor = 1.0
	rec.barrier_target_id = &""
	rec.barrier_attack_pos = Vector3.ZERO
	rec.pit_exit_pos = _array_to_vec3(data.get("pit_exit_pos", []))
	rec.pit_id = StringName(str(data.get("pit_id", "")))
	rec.pit_cooldown_timer = maxf(0.0, float(data.get("pit_cooldown_timer", 0.0)))

	# Recuperación segura si se cargó un guardado en medio de VAULTING/CROSSING/PIT_TRAPPED sin estado válido
	if MutantStateMachine.is_in_air_crossing(rec.ai_state):
		if rec.traversal.duration <= 0.05 or rec.traversal.start.distance_squared_to(rec.traversal.end) < 0.04:
			rec.ai_state = MutantStateMachine.AiState.CHASE if rec.target_id != &"" else MutantStateMachine.AiState.WANDER
			rec.traversal.clear()
			rec.position.y = maxf(0.05, rec.position.y)
	elif rec.ai_state == MutantStateMachine.AiState.PIT_TRAPPED and rec.pit_id == &"":
		rec.ai_state = MutantStateMachine.AiState.CHASE if rec.target_id != &"" else MutantStateMachine.AiState.WANDER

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
