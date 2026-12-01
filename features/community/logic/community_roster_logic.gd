class_name CommunityRosterLogic
extends RefCounted

## Lógica pura de la comunidad del jugador:
## - Entre 6 y 8 miembros vivos (clases repetibles).
## - 1 personaje activo + hasta 2 acompañantes de expedición; el resto queda en base.
## - Muerte permanente e intercambio de personaje activo.

const MAX_ALIVE_MEMBERS: int = 8
const MAX_COMPANIONS: int = 2

var community_id: StringName
var members: Dictionary = {} # char_id -> Dictionary
var ordered_ids: Array[StringName] = []
var active_char_id: StringName = &""
var companion_ids: Array[StringName] = []


func _init(p_community_id: StringName = &"player_community") -> void:
	community_id = p_community_id


func recruit_member(
	char_id: StringName,
	display_name: String,
	class_id: StringName,
	rolled_stats: Dictionary,
	tint_color: Color
) -> bool:
	if get_alive_count() >= MAX_ALIVE_MEMBERS or members.has(char_id):
		return false

	members[char_id] = {
		"id": char_id,
		"name": display_name,
		"class_id": class_id,
		"rolled_stats": rolled_stats.duplicate(),
		"tint_color": tint_color,
		"alive": true,
		"hp": 100.0,
		"max_hp": 100.0,
	}
	ordered_ids.append(char_id)
	if active_char_id == &"":
		active_char_id = char_id
	return true


func set_companions(new_companions: Array[StringName]) -> bool:
	if new_companions.size() > MAX_COMPANIONS:
		return false
	var unique: Array[StringName] = []
	for cid: StringName in new_companions:
		if cid == active_char_id or not is_alive(cid) or unique.has(cid):
			return false
		unique.append(cid)
	companion_ids = unique
	return true


func toggle_companion(char_id: StringName) -> bool:
	if char_id == active_char_id or not is_alive(char_id):
		return false
	if companion_ids.has(char_id):
		companion_ids.erase(char_id)
		return true
	if companion_ids.size() >= MAX_COMPANIONS:
		return false
	companion_ids.append(char_id)
	return true


func switch_active(target_char_id: StringName) -> Dictionary:
	## Cambia el control al personaje indicado. Si estaba en base o de acompañante,
	## intercambia su puesto para respetar el límite de 2 acompañantes.
	if target_char_id == active_char_id or not is_alive(target_char_id):
		return {"changed": false, "previous": active_char_id, "current": active_char_id}

	var prev: StringName = active_char_id
	var was_companion: bool = companion_ids.has(target_char_id)
	if was_companion:
		var idx: int = companion_ids.find(target_char_id)
		if prev != &"" and is_alive(prev):
			companion_ids[idx] = prev
		else:
			companion_ids.remove_at(idx)
	elif prev != &"" and is_alive(prev) and companion_ids.size() < MAX_COMPANIONS:
		companion_ids.append(prev)

	active_char_id = target_char_id
	return {"changed": true, "previous": prev, "current": active_char_id}


func quick_cycle_companion() -> Dictionary:
	if companion_ids.is_empty():
		return {"changed": false, "previous": active_char_id, "current": active_char_id}
	return switch_active(companion_ids[0])


func mark_dead_permanently(char_id: StringName) -> Dictionary:
	if not is_alive(char_id):
		return {"died": false, "new_active": active_char_id}

	members[char_id]["alive"] = false
	companion_ids.erase(char_id)

	var switched_to: StringName = active_char_id
	if active_char_id == char_id:
		if not companion_ids.is_empty():
			var next_id: StringName = companion_ids[0]
			companion_ids.remove_at(0)
			active_char_id = next_id
		else:
			active_char_id = _find_first_alive_id()
		switched_to = active_char_id

	return {"died": true, "new_active": switched_to}


func is_alive(char_id: StringName) -> bool:
	return members.has(char_id) and bool(members[char_id]["alive"])


func is_in_base(char_id: StringName) -> bool:
	return is_alive(char_id) and char_id != active_char_id and not companion_ids.has(char_id)


func get_alive_count() -> int:
	var count: int = 0
	for cid: StringName in ordered_ids:
		if bool(members[cid]["alive"]):
			count += 1
	return count


func get_alive_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for cid: StringName in ordered_ids:
		if bool(members[cid]["alive"]):
			out.append(cid)
	return out


func get_dead_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for cid: StringName in ordered_ids:
		if not bool(members[cid]["alive"]):
			out.append(cid)
	return out


func set_member_vitals(char_id: StringName, hp: float, max_hp: float) -> void:
	if not members.has(char_id):
		return
	var m_hp: float = maxf(1.0, max_hp)
	members[char_id]["max_hp"] = m_hp
	members[char_id]["hp"] = clampf(hp, 0.0, m_hp)


func heal_member(char_id: StringName, amount: float) -> float:
	if not is_alive(char_id) or amount <= 0.0:
		return 0.0
	var cur: float = float(members[char_id]["hp"])
	var max_hp: float = float(members[char_id]["max_hp"])
	var next_hp: float = minf(max_hp, cur + amount)
	members[char_id]["hp"] = next_hp
	return next_hp - cur


func heal_base_members(amount: float) -> int:
	## Cura a todos los miembros heridos que están descansando en la base. Devuelve cantidad curada.
	if amount <= 0.0:
		return 0
	var healed_count: int = 0
	for cid: StringName in ordered_ids:
		if is_in_base(cid):
			if heal_member(cid, amount) > 0.1:
				healed_count += 1
	return healed_count


func _find_first_alive_id() -> StringName:
	for cid: StringName in ordered_ids:
		if bool(members[cid]["alive"]):
			return cid
	return &""
