class_name MutantPileLogic
extends RefCounted

## Pila física de mutados contra un muro que no pueden saltar solos. Cada cara de muro (`MutantWallFace`) acumula:
## - cuerpos (`PILED`, rol "Cuerpo"): se tumban contra el muro y forman una rampa que crece con cada uno;
## - escalones (`PILED`, rol "Escalón", p. ej. el tanque): se plantan contra el muro y valen mucha altura;
## - un ancla (`ANCHORED`, rol "Ancla", p. ej. el largo): si alcanza el borde se agarra y los demás trepan por él
##   como por una escalera (y caen si lo matan);
## - trepadores (rol "Trepador", p. ej. el rastrero): nunca se apilan y son los primeros en trepar.
## Mientras haya mutados esperando: si alguno ya alcanza el borde, trepa (uno cada `pile_climb_interval_sec`); si no,
## se suma uno más a la pila. Sin nadie esperando, la pila se desmonta trepando de arriba abajo y lo que queda se
## deshace. Puro: decide estados y posiciones de los `MutantRecord`; la presentación solo los dibuja.

const EVENT_CLIMB: StringName = &"pile_climb"
const EVENT_FALL: StringName = &"pile_fall"
const EVENT_FALL_DEATH: StringName = &"pile_fall_death"
## Escalones como máximo por cara.
const MAX_BRACES: int = 2
## Velocidad (m/s) a la que un miembro se recoloca en su hueco de la pila.
const PLACE_SPEED: float = 3.0
## Separación de filas de cuerpos desde el muro y entre columnas.
const ROW_START_M: float = 0.45
const ROW_STEP_M: float = 0.55
const COLUMN_STEP_M: float = 0.8
const BRACE_DIST_M: float = 0.55
const ANCHOR_DIST_M: float = 0.3
## Sin progreso posible (nadie trepa ni se suma) durante este múltiplo de `pile_dissolve_sec`: se deshace.
const STALL_DISSOLVE_MULT: float = 2.0


class Pile:
	extends RefCounted
	var face: MutantWallFace
	var bodies: Array[StringName] = []
	var braces: Array[StringName] = []
	var anchor: StringName = &""
	var climbers: Array[StringName] = []
	var waiting: Array[StringName] = []
	var join_timer: float = 0.0
	var climb_timer: float = 0.0
	var idle_time: float = 0.0
	var stall_time: float = 0.0

	func is_empty() -> bool:
		return bodies.is_empty() and braces.is_empty() and anchor == &"" and climbers.is_empty()


var piles: Dictionary = {} # key -> Pile


func clear() -> void:
	piles.clear()


## Resumen de una pila (para pruebas y depuración).
func snapshot(key: String, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData) -> Dictionary:
	var pile: Pile = piles.get(key, null) as Pile
	if pile == null:
		return {}
	return {
		"bodies": pile.bodies.duplicate(), "braces": pile.braces.duplicate(), "anchor": pile.anchor,
		"climbers": pile.climbers.duplicate(), "top": pile_top(pile, records, archetypes, config),
	}


## Avanza todas las pilas. `reports`: caras con mutados empujando este tick, `{face: MutantWallFace, contributors:
## Array[StringName]}` (en orden de prioridad). Devuelve eventos (`EVENT_*`) con `mutant_id` y `position`.
func step(dt: float, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData, reports: Array[Dictionary]) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var reported: Dictionary = {}
	for report: Dictionary in reports:
		var face: MutantWallFace = report["face"] as MutantWallFace
		var pile: Pile = piles.get(face.key, null) as Pile
		if pile == null:
			pile = Pile.new()
			piles[face.key] = pile
		pile.face = face
		pile.waiting = _eligible(report["contributors"] as Array, records, archetypes)
		reported[face.key] = true
	for key: Variant in piles.keys():
		var pile: Pile = piles[key] as Pile
		if not reported.has(key):
			pile.waiting.clear()
		_prune(pile, records, config, events)
		_decide(pile, dt, records, archetypes, config, events)
		if pile.is_empty() and pile.waiting.is_empty():
			piles.erase(key)
		else:
			_place(pile, dt, records, archetypes, config)
	_release_orphans(records, archetypes)
	return events


## Agrupa por cara las peticiones de pila del mundo (`MutantRecord.pile_request`) y las consume.
static func collect_world_requests(records: Dictionary) -> Array[Dictionary]:
	var by_key: Dictionary = {}
	for rec_var: Variant in records.values():
		var rec: MutantRecord = rec_var as MutantRecord
		if rec == null or rec.pile_request == null:
			continue
		var face: MutantWallFace = rec.pile_request
		rec.pile_request = null
		if rec.is_dead:
			continue
		if not by_key.has(face.key):
			var ids: Array[StringName] = []
			by_key[face.key] = {"face": face, "contributors": ids}
		((by_key[face.key] as Dictionary)["contributors"] as Array).append(rec.mutant_id)
	var out: Array[Dictionary] = []
	for v: Variant in by_key.values():
		out.append(v as Dictionary)
	return out


static func pile_top(pile: Pile, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData) -> float:
	var h: float = float(pile.bodies.size()) * config.pile_body_height
	for bid: StringName in pile.braces:
		var rec: MutantRecord = records.get(bid, null) as MutantRecord
		var arch: MutantArchetypeData = _arch(rec, archetypes)
		h += arch.pile_brace_height if arch != null else 1.0
	return minf(config.pile_max_height, h)


## Alcance de un trepador sobre la pila (además de la altura de la pila).
static func climb_reach(rec: MutantRecord, arch: MutantArchetypeData, config: MutantHordeConfigData) -> float:
	var reach: float = arch.max_hop_height
	if rec.agile_dodger:
		reach += config.agile_climb_bonus
	if _role(arch) == MutantRecord.PileRole.CLIMBER:
		reach += config.pile_climber_bonus
	return reach


static func can_climb(pile: Pile, rec: MutantRecord, arch: MutantArchetypeData, top: float, config: MutantHordeConfigData) -> bool:
	if arch == null or not arch.can_vault or rec.is_dismembered or rec.vault_cooldown_timer > 0.0:
		return false
	return pile.anchor != &"" or top + climb_reach(rec, arch, config) >= pile.face.height() - 0.01


static func can_anchor(arch: MutantArchetypeData, top: float, face: MutantWallFace, config: MutantHordeConfigData) -> bool:
	return arch != null and _role(arch) == MutantRecord.PileRole.ANCHOR and top + arch.body_height + config.pile_anchor_arm_reach >= face.height()


func _decide(pile: Pile, dt: float, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData, events: Array[Dictionary]) -> void:
	var top: float = pile_top(pile, records, archetypes, config)
	if not pile.waiting.is_empty():
		pile.idle_time = 0.0
		# Un ancla que alcanza el borde se agarra en vez de pasar solo si deja atrás a otros que no pueden trepar.
		if pile.anchor == &"" and _anchor_helps(pile, records, archetypes, top, config):
			pile.stall_time = 0.0
			return
		var climber_id: StringName = _best_climber(pile, pile.waiting, records, archetypes, top, config)
		if climber_id != &"":
			pile.stall_time = 0.0
			pile.join_timer = 0.0
			pile.climb_timer += dt
			if pile.climb_timer >= config.pile_climb_interval_sec:
				pile.climb_timer = 0.0
				_start_climb(pile, climber_id, records, archetypes, config, events)
			return
		pile.climb_timer = 0.0
		pile.join_timer += dt
		if pile.join_timer >= config.pile_join_interval_sec:
			pile.join_timer = 0.0
			if _recruit(pile, records, archetypes, top, config):
				pile.stall_time = 0.0
				return
		pile.stall_time += dt
		if pile.stall_time >= config.pile_dissolve_sec * STALL_DISSOLVE_MULT:
			_dissolve(pile, records, archetypes)
		return
	# Nadie esperando: se desmonta trepando de arriba abajo; lo que ya no puede pasar se deshace.
	pile.idle_time += dt
	pile.climb_timer += dt
	if pile.climb_timer >= config.pile_climb_interval_sec:
		pile.climb_timer = 0.0
		if _cascade_one(pile, records, archetypes, config, events):
			pile.idle_time = 0.0
			return
	if pile.idle_time >= config.pile_dissolve_sec and pile.climbers.is_empty():
		_dissolve(pile, records, archetypes)


func _anchor_helps(pile: Pile, records: Dictionary, archetypes: Dictionary, top: float, config: MutantHordeConfigData) -> bool:
	var anchor_id: StringName = &""
	for id: StringName in pile.waiting:
		var rec: MutantRecord = records[id] as MutantRecord
		if can_anchor(_arch(rec, archetypes), top, pile.face, config):
			anchor_id = id
			break
	if anchor_id == &"":
		return false
	for id: StringName in pile.waiting:
		var other: MutantRecord = records[id] as MutantRecord
		if id != anchor_id and not can_climb(pile, other, _arch(other, archetypes), top, config):
			pile.anchor = anchor_id
			_hold(pile, records[anchor_id] as MutantRecord, MutantStateMachine.AiState.ANCHORED, MutantRecord.PileRole.ANCHOR)
			return true
	return false


## Primero los trepadores, luego el resto; solo quien ya alcanza el borde con la pila actual.
func _best_climber(pile: Pile, ids: Array[StringName], records: Dictionary, archetypes: Dictionary, top: float, config: MutantHordeConfigData) -> StringName:
	var fallback: StringName = &""
	for id: StringName in ids:
		var rec: MutantRecord = records[id] as MutantRecord
		var arch: MutantArchetypeData = _arch(rec, archetypes)
		if not can_climb(pile, rec, arch, top, config):
			continue
		if _role(arch) == MutantRecord.PileRole.CLIMBER:
			return id
		if fallback == &"":
			fallback = id
	return fallback


## Suma un mutado a la pila según lo que falta: ancla si ya alcanza el borde, escalón, o un cuerpo más.
func _recruit(pile: Pile, records: Dictionary, archetypes: Dictionary, top: float, config: MutantHordeConfigData) -> bool:
	if pile.anchor == &"":
		for id: StringName in pile.waiting:
			var rec: MutantRecord = records[id] as MutantRecord
			if can_anchor(_arch(rec, archetypes), top, pile.face, config):
				pile.anchor = id
				_hold(pile, rec, MutantStateMachine.AiState.ANCHORED, MutantRecord.PileRole.ANCHOR)
				return true
	if top >= config.pile_max_height - 0.001:
		return false
	if pile.braces.size() < MAX_BRACES:
		for id: StringName in pile.waiting:
			var rec: MutantRecord = records[id] as MutantRecord
			if _role(_arch(rec, archetypes)) == MutantRecord.PileRole.BRACE:
				pile.braces.append(id)
				_hold(pile, rec, MutantStateMachine.AiState.PILED, MutantRecord.PileRole.BRACE)
				return true
	if top + config.pile_body_height > config.pile_max_height + 0.001:
		return false
	# Cuerpo: los comunes primero; un escalón sobrante también sirve de cuerpo. Anclas y trepadores esperan su turno.
	for pass_i: int in 2:
		for id: StringName in pile.waiting:
			var rec: MutantRecord = records[id] as MutantRecord
			var role: int = _role(_arch(rec, archetypes))
			if role == MutantRecord.PileRole.BODY or (pass_i == 1 and role == MutantRecord.PileRole.BRACE):
				pile.bodies.append(id)
				_hold(pile, rec, MutantStateMachine.AiState.PILED, MutantRecord.PileRole.BODY)
				return true
	return false


func _hold(pile: Pile, rec: MutantRecord, state: MutantStateMachine.AiState, role: int) -> void:
	pile.waiting.erase(rec.mutant_id)
	rec.ai_state = state
	rec.pile_key = pile.face.key
	rec.pile_role = role
	rec.desired_velocity = Vector3.ZERO
	rec.knockback_velocity = Vector3.ZERO
	rec.attack_pending = false
	rec.barrier_target_id = &""
	rec.barrier_role = MutantRecord.BarrierRole.NONE
	rec.barrier_pressure_timer = 0.0
	MutantDetourLogic.cancel(rec)


func _start_climb(pile: Pile, id: StringName, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData, events: Array[Dictionary]) -> void:
	var rec: MutantRecord = records[id] as MutantRecord
	var arch: MutantArchetypeData = _arch(rec, archetypes)
	var face: MutantWallFace = pile.face
	pile.waiting.erase(id)
	pile.climbers.append(id)
	MutantDetourLogic.cancel(rec)
	var anchor_rec: MutantRecord = records.get(pile.anchor, null) as MutantRecord
	if anchor_rec != null:
		# Por el ancla: trepa por su cuerpo como por una escalera hasta el borde y se deja caer del otro lado.
		var along: float = (anchor_rec.position - face.foot).dot(face.tangent)
		var foot := Vector3(anchor_rec.position.x, face.ground_y, anchor_rec.position.z) + face.normal * 0.25
		var top_pt: Vector3 = face.top_point(along) - face.normal * 0.2
		rec.ai_state = MutantStateMachine.AiState.CROSSING
		rec.crossing_knockdown_sec = 0.0
		rec.position = foot
		rec.traversal.begin(TraversalMotion.Style.LADDER, foot, top_pt, face.top_y,
			TraversalState.LADDER_MOUNT_SEC * 0.6 + face.height() / (TraversalState.LADDER_SPEED_MPS * 1.3))
		rec.pending_drop_pos = face.landing
		rec.desired_velocity = Vector3.ZERO
		rec.attack_pending = false
		rec.barrier_target_id = &""
	else:
		# Por encima de la pila: remonta sobre los cuerpos y vuelca al otro lado.
		MutantVaultLogic.start_crossing(rec, arch, face.landing, face.top_y + 0.15, config, 1.0 + 0.3 * face.height())
	rec.yaw = atan2(face.normal.x, face.normal.z)
	rec.pile_key = face.key
	rec.pile_role = MutantRecord.PileRole.CLIMBER
	events.append({"event": EVENT_CLIMB, "mutant_id": id, "position": rec.position, "face_key": face.key})


## Sin nadie esperando: el cuerpo de más arriba trepa si le alcanza lo que queda; el ancla, cuando ya no hay pila.
func _cascade_one(pile: Pile, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData, events: Array[Dictionary]) -> bool:
	if not pile.bodies.is_empty():
		var id: StringName = pile.bodies.back()
		var rec: MutantRecord = records[id] as MutantRecord
		pile.bodies.pop_back()
		var top_without: float = pile_top(pile, records, archetypes, config)
		if can_climb(pile, rec, _arch(rec, archetypes), top_without, config):
			rec.position.y = pile.face.ground_y + top_without
			_start_climb(pile, id, records, archetypes, config, events)
			return true
		pile.bodies.append(id)
		return false
	if pile.anchor != &"" and pile.braces.is_empty():
		var a_rec: MutantRecord = records[pile.anchor] as MutantRecord
		pile.anchor = &""
		MutantVaultLogic.start_crossing(a_rec, _arch(a_rec, archetypes), pile.face.landing, pile.face.top_y + 0.1, config, 1.0)
		pile.climbers.append(a_rec.mutant_id)
		a_rec.pile_key = pile.face.key
		a_rec.pile_role = MutantRecord.PileRole.CLIMBER
		events.append({"event": EVENT_CLIMB, "mutant_id": a_rec.mutant_id, "position": a_rec.position, "face_key": pile.face.key})
		return true
	return false


func _dissolve(pile: Pile, records: Dictionary, archetypes: Dictionary) -> void:
	var members: Array[StringName] = []
	members.append_array(pile.bodies)
	members.append_array(pile.braces)
	if pile.anchor != &"":
		members.append(pile.anchor)
	for id: StringName in members:
		var rec: MutantRecord = records.get(id, null) as MutantRecord
		if rec != null:
			_release(rec, _arch(rec, archetypes), pile.face.ground_y)
	pile.bodies.clear()
	pile.braces.clear()
	pile.anchor = &""
	pile.stall_time = 0.0


static func _release(rec: MutantRecord, arch: MutantArchetypeData, ground_y: float) -> void:
	rec.pile_key = ""
	rec.pile_role = MutantRecord.PileRole.NONE
	if rec.is_dead or not MutantStateMachine.is_held(rec.ai_state):
		return
	rec.position.y = ground_y
	rec.ai_state = MutantStateMachine.AiState.GETTING_UP
	rec.state_timer = (arch.getup_duration if arch != null else 1.0) * 0.6


func _prune(pile: Pile, records: Dictionary, config: MutantHordeConfigData, events: Array[Dictionary]) -> void:
	for list: Array[StringName] in [pile.bodies, pile.braces]:
		for i: int in range(list.size() - 1, -1, -1):
			if not _is_member(records.get(list[i], null) as MutantRecord, pile, MutantStateMachine.AiState.PILED):
				_forget(records.get(list[i], null) as MutantRecord, pile)
				list.remove_at(i)
	if pile.anchor != &"" and not _is_member(records.get(pile.anchor, null) as MutantRecord, pile, MutantStateMachine.AiState.ANCHORED):
		_forget(records.get(pile.anchor, null) as MutantRecord, pile)
		pile.anchor = &""
		_drop_ladder_climbers(pile, records, config, events)
	for i: int in range(pile.climbers.size() - 1, -1, -1):
		if not _is_member(records.get(pile.climbers[i], null) as MutantRecord, pile, MutantStateMachine.AiState.CROSSING):
			pile.climbers.remove_at(i)


## El ancla cayó (muerto, derribado): quien trepaba por él cae al pie del muro.
func _drop_ladder_climbers(pile: Pile, records: Dictionary, config: MutantHordeConfigData, events: Array[Dictionary]) -> void:
	for i: int in range(pile.climbers.size() - 1, -1, -1):
		var rec: MutantRecord = records.get(pile.climbers[i], null) as MutantRecord
		if rec == null or rec.traversal.style != TraversalMotion.Style.LADDER or rec.ai_state != MutantStateMachine.AiState.CROSSING:
			continue
		pile.climbers.remove_at(i)
		var fall_h: float = rec.position.y - pile.face.ground_y
		rec.traversal.clear()
		rec.pending_drop_pos = Vector3.INF
		rec.pile_key = ""
		rec.pile_role = MutantRecord.PileRole.NONE
		rec.position.y = pile.face.ground_y
		rec.hp = maxf(0.0, rec.hp - MutantVaultLogic.fall_damage(fall_h, config))
		if rec.hp <= 0.0:
			MutantDamageLogic.mark_dead(rec)
			events.append({"event": EVENT_FALL_DEATH, "mutant_id": rec.mutant_id, "position": rec.position})
			continue
		rec.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
		rec.state_timer = config.vault_stumble_duration * 1.5
		events.append({"event": EVENT_FALL, "mutant_id": rec.mutant_id, "position": rec.position})


func _place(pile: Pile, dt: float, records: Dictionary, archetypes: Dictionary, config: MutantHordeConfigData) -> void:
	var face: MutantWallFace = pile.face
	var facing: float = atan2(face.normal.x, face.normal.z)
	var step: float = PLACE_SPEED * dt
	var brace_offsets: Array[float] = [0.0, 0.75, -0.75]
	for i: int in pile.braces.size():
		var b_rec: MutantRecord = records[pile.braces[i]] as MutantRecord
		_move(b_rec, face.foot + face.normal * BRACE_DIST_M + face.tangent * brace_offsets[i % 3], step, facing)
	var top: float = pile_top(pile, records, archetypes, config)
	var count: int = pile.bodies.size()
	var rows: int = maxi(1, ceili(float(count) / 2.0))
	for k: int in count:
		var row: int = k / 2
		var col_off: float = 0.0 if (count % 2 == 1 and k == count - 1) else (float(k % 2) - 0.5) * COLUMN_STEP_M
		var lift: float = maxf(0.0, top - config.pile_body_height) * (1.0 - float(row) / float(rows))
		var slot: Vector3 = face.foot + face.normal * (ROW_START_M + float(row) * ROW_STEP_M) + face.tangent * col_off
		slot.y = face.ground_y + lift
		_move(records[pile.bodies[k]] as MutantRecord, slot, step, facing)
	if pile.anchor != &"":
		var a_rec: MutantRecord = records[pile.anchor] as MutantRecord
		var a_arch: MutantArchetypeData = _arch(a_rec, archetypes)
		var body_h: float = a_arch.body_height if a_arch != null else 2.0
		var a_slot: Vector3 = face.foot + face.normal * ANCHOR_DIST_M
		# Cuelga con las manos en el borde (y nunca por debajo de lo alto de la pila).
		a_slot.y = clampf(face.top_y - body_h - config.pile_anchor_arm_reach, face.ground_y + top * 0.5, face.top_y)
		_move(a_rec, a_slot, step, facing)


static func _move(rec: MutantRecord, slot: Vector3, step: float, facing: float) -> void:
	rec.position = rec.position.move_toward(slot, step)
	rec.yaw = facing
	rec.desired_velocity = Vector3.ZERO


## Mutados en una pila que ya no existe (guardado cargado, pila borrada): se levantan y siguen.
func _release_orphans(records: Dictionary, archetypes: Dictionary) -> void:
	for rec_var: Variant in records.values():
		var rec: MutantRecord = rec_var as MutantRecord
		if rec == null or not MutantStateMachine.is_held(rec.ai_state):
			continue
		if rec.pile_key == "" or not piles.has(rec.pile_key):
			_release(rec, _arch(rec, archetypes), 0.0)


static func _eligible(ids: Array, records: Dictionary, archetypes: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for id_var: Variant in ids:
		var rec: MutantRecord = records.get(id_var, null) as MutantRecord
		if rec == null or rec.is_dead or rec.is_dismembered or _arch(rec, archetypes) == null:
			continue
		if rec.ai_state != MutantStateMachine.AiState.CHASE and rec.ai_state != MutantStateMachine.AiState.ATTACK:
			continue
		out.append(rec.mutant_id)
	return out


static func _is_member(rec: MutantRecord, pile: Pile, state: MutantStateMachine.AiState) -> bool:
	return rec != null and not rec.is_dead and rec.ai_state == state and rec.pile_key == pile.face.key


## Sale de la pila (muerto, derribado por un golpe): cae al pie del muro.
static func _forget(rec: MutantRecord, pile: Pile) -> void:
	if rec != null and rec.pile_key == pile.face.key:
		rec.pile_key = ""
		rec.pile_role = MutantRecord.PileRole.NONE
		if rec.ai_state != MutantStateMachine.AiState.CROSSING:
			rec.position.y = pile.face.ground_y


## Rol del arquetipo como `MutantRecord.PileRole` (el export va de 0 = Cuerpo a 3 = Trepador).
static func _role(arch: MutantArchetypeData) -> int:
	return (arch.pile_role + 1) if arch != null else MutantRecord.PileRole.BODY


static func _arch(rec: MutantRecord, archetypes: Dictionary) -> MutantArchetypeData:
	if rec == null:
		return null
	return archetypes.get(rec.archetype_id, null) as MutantArchetypeData
