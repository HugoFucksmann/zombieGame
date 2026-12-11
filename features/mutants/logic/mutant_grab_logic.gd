class_name MutantGrabLogic
extends RefCounted

## Mordidas: un mutado que conecta un ataque puede agarrar a su objetivo y morderlo, quitando vida a ritmo constante
## (`bite_damage_per_sec` cada `bite_tick_sec`) hasta que la víctima se zafa, el mutado cae o muere, o la víctima
## se aleja. Un objetivo solo puede tener un mordedor a la vez; los demás mutados siguen atacando normal.
## Lógica pura: lleva quién muerde a quién y una cola de eventos que `MutantService` publica en `EventBus`.

const EVENT_STARTED: StringName = &"grab_started"
const EVENT_ENDED: StringName = &"grab_ended"
## Evento de paso de IA: el mordedor suelta por su cuenta (objetivo perdido, lejos o mordida agotada).
const EVENT_RELEASED: StringName = &"grab_released"

## Distancia a la que el mordedor se pega a la víctima y a la que la suelta si se separan (teletransporte, empujón).
const LATCH_DISTANCE_M: float = 0.82
## Velocidad (m/s) a la que el mordedor se arrima a la víctima al agarrarla.
const LATCH_SPEED_MPS: float = 5.0
const LOSE_DISTANCE_M: float = 2.4
## Tras soltar o ser empujado, el mutado no vuelve a agarrar durante este tiempo.
const REGRAB_COOLDOWN_SEC: float = 2.5
## Al zafarse, el mordedor sale despedido y cae.
const BREAK_KNOCKBACK: float = 6.5

var by_target: Dictionary = {} # target_id -> mutant_id
var _events: Array[Dictionary] = []


func is_target_grabbed(target_id: StringName) -> bool:
	return by_target.has(target_id)


func biter_of(target_id: StringName) -> StringName:
	return by_target.get(target_id, &"") as StringName


## Empieza una mordida si el objetivo está libre. Pone al mutado en `BITING`.
func try_start(rec: MutantRecord, arch: MutantArchetypeData, target_id: StringName, target_pos: Vector3) -> bool:
	if rec == null or arch == null or rec.is_dead or not arch.can_grab or target_id == &"":
		return false
	if by_target.has(target_id) or rec.grab_cooldown_timer > 0.0:
		return false
	by_target[target_id] = rec.mutant_id
	rec.ai_state = MutantStateMachine.AiState.BITING
	rec.grab_target_id = target_id
	rec.grab_elapsed = 0.0
	rec.bite_tick_timer = arch.bite_tick_sec * 0.5
	rec.attack_pending = false
	rec.desired_velocity = Vector3.ZERO
	rec.knockback_velocity = Vector3.ZERO
	_events.append({"event": EVENT_STARTED, "mutant_id": rec.mutant_id, "target_id": target_id, "position": rec.position})
	_face(rec, target_pos)
	return true


## Suelta la mordida de `rec` (si mordía). `broken` = la víctima se zafó o alguien tumbó al mordedor.
func release(rec: MutantRecord, broken: bool) -> void:
	if rec == null or rec.grab_target_id == &"":
		return
	var target_id: StringName = rec.grab_target_id
	if by_target.get(target_id, &"") == rec.mutant_id:
		by_target.erase(target_id)
	rec.grab_target_id = &""
	rec.grab_elapsed = 0.0
	rec.grab_cooldown_timer = REGRAB_COOLDOWN_SEC
	if rec.ai_state == MutantStateMachine.AiState.BITING:
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.attack_cooldown_timer = maxf(rec.attack_cooldown_timer, 0.9)
	_events.append({"event": EVENT_ENDED, "mutant_id": rec.mutant_id, "target_id": target_id, "broken": broken})


## La víctima se zafó: el mordedor sale despedido hacia `push_dir` y cae. Devuelve el id del mordedor (o vacío).
func break_free(
	records: Dictionary,
	archetypes: Dictionary,
	target_id: StringName,
	push_dir: Vector3,
	rng: RandomNumberGenerator
) -> StringName:
	var mutant_id: StringName = biter_of(target_id)
	if mutant_id == &"":
		return &""
	var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
	if rec == null:
		by_target.erase(target_id)
		_events.append({"event": EVENT_ENDED, "mutant_id": mutant_id, "target_id": target_id, "broken": true})
		return mutant_id
	release(rec, true)
	var arch: MutantArchetypeData = archetypes.get(rec.archetype_id, null) as MutantArchetypeData
	if arch != null and not rec.is_dead:
		MutantDamageLogic.apply_knockback(rec, arch, push_dir, BREAK_KNOCKBACK)
		MutantDamageLogic.apply_melee_outcome(rec, arch, false, true, false, rng)
	return mutant_id


## Suelta mordidas cuyo mordedor ya no existe, murió o dejó de morder (derribado, empujado a otro estado).
func validate(records: Dictionary) -> void:
	for target_id: StringName in by_target.keys():
		var mutant_id: StringName = by_target[target_id]
		var rec: MutantRecord = records.get(mutant_id, null) as MutantRecord
		if rec == null:
			by_target.erase(target_id)
			_events.append({"event": EVENT_ENDED, "mutant_id": mutant_id, "target_id": target_id, "broken": true})
		elif rec.is_dead or rec.ai_state != MutantStateMachine.AiState.BITING:
			if rec.ai_state == MutantStateMachine.AiState.BITING:
				rec.ai_state = MutantStateMachine.AiState.CHASE
			release(rec, true)


func drain_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = _events
	_events = []
	return out


func clear() -> void:
	by_target.clear()
	_events.clear()


## Paso de un mutado que muerde: se pega a la víctima, la mira y devuelve un ataque por mordisco cada
## `bite_tick_sec`, o `EVENT_RELEASED` si debe soltar. `dmg_scale` = escalado de amenaza/noche del daño.
static func step_biting(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dt: float,
	targets: Array[Dictionary],
	dmg_scale: float
) -> Dictionary:
	rec.desired_velocity = Vector3.ZERO
	rec.knockback_velocity = Vector3.ZERO
	rec.attack_pending = false
	rec.alert_timer = maxf(rec.alert_timer, 3.0)
	var target_pos: Variant = null
	for t: Dictionary in targets:
		if t.get("id", &"") == rec.grab_target_id:
			target_pos = t["pos"]
			break
	rec.grab_elapsed += dt
	if target_pos == null:
		return {"event": EVENT_RELEASED, "mutant_id": rec.mutant_id, "reason": &"target_lost"}
	if rec.grab_elapsed >= arch.grab_max_sec:
		return {"event": EVENT_RELEASED, "mutant_id": rec.mutant_id, "reason": &"timeout"}
	var tpos: Vector3 = target_pos as Vector3
	var away: Vector3 = Vector3(rec.position.x - tpos.x, 0.0, rec.position.z - tpos.z)
	if away.length() > LOSE_DISTANCE_M:
		return {"event": EVENT_RELEASED, "mutant_id": rec.mutant_id, "reason": &"too_far"}
	if away.length_squared() < 0.0001:
		away = Vector3(sin(rec.yaw), 0.0, cos(rec.yaw))
	var latch: Vector3 = tpos + away.normalized() * LATCH_DISTANCE_M
	rec.position = rec.position.move_toward(Vector3(latch.x, tpos.y, latch.z), LATCH_SPEED_MPS * dt)
	rec.target_pos = tpos
	_face(rec, tpos)
	rec.bite_tick_timer -= dt
	if rec.bite_tick_timer > 0.0:
		return {}
	rec.bite_tick_timer += arch.bite_tick_sec
	return {
		"event": MutantAiLogic.EVENT_ATTACK,
		"mutant_id": rec.mutant_id,
		"target_id": rec.grab_target_id,
		"damage": arch.bite_damage_per_sec * arch.bite_tick_sec * maxf(0.5, dmg_scale),
		"position": tpos + Vector3(0.0, 1.45, 0.0),
		"bite": true,
	}


static func _face(rec: MutantRecord, target_pos: Vector3) -> void:
	var to_t: Vector3 = target_pos - rec.position
	to_t.y = 0.0
	if to_t.length_squared() > 0.0001:
		rec.yaw = atan2(-to_t.x, -to_t.z)
