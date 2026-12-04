class_name CommunityRosterLogic
extends RefCounted

## Lógica pura de la comunidad del jugador:
## - Hasta 8 miembros vivos (sin clases fijas; aspecto cosmético opcional).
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
	skin_id: StringName,
	rolled_stats: Dictionary,
	tint_color: Color
) -> bool:
	if get_alive_count() >= MAX_ALIVE_MEMBERS or members.has(char_id):
		return false

	members[char_id] = {
		"id": char_id,
		"name": display_name,
		"skin_id": skin_id if skin_id != &"" else GameDataCatalog.DEFAULT_SKIN_ID,
		"rolled_stats": rolled_stats.duplicate(),
		"tint_color": tint_color,
		"alive": true,
		"hp": 100.0,
		"max_hp": 100.0,
		"vitals_initialized": false,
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


func is_vitals_initialized(char_id: StringName) -> bool:
	return members.has(char_id) and bool(members[char_id].get("vitals_initialized", false))


func mark_vitals_initialized(char_id: StringName) -> void:
	if members.has(char_id):
		members[char_id]["vitals_initialized"] = true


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
	return heal_base_members_list(amount).size()


func heal_base_members_list(amount: float) -> Array[StringName]:
	## Cura a los miembros heridos en base y devuelve sus IDs para notificar al HUD/servicios.
	var healed_ids: Array[StringName] = []
	if amount <= 0.0:
		return healed_ids
	for cid: StringName in ordered_ids:
		if is_in_base(cid):
			if heal_member(cid, amount) > 0.1:
				healed_ids.append(cid)
	return healed_ids


func to_dict() -> Dictionary:
	var members_out: Dictionary = {}
	for cid: StringName in ordered_ids:
		if not members.has(cid):
			continue
		var rec: Dictionary = members[cid]
		var col: Color = rec.get("tint_color", Color.WHITE) as Color
		var rolled_out: Dictionary = {}
		var rolled_raw: Dictionary = rec.get("rolled_stats", {}) as Dictionary
		for rk: Variant in rolled_raw.keys():
			rolled_out[str(rk)] = int(rolled_raw[rk])
		members_out[String(cid)] = {
			"id": String(cid),
			"name": str(rec.get("name", "")),
			"skin_id": String(rec.get("skin_id", rec.get("class_id", String(GameDataCatalog.DEFAULT_SKIN_ID)))),
			"rolled_stats": rolled_out,
			"tint_color": [col.r, col.g, col.b, col.a],
			"alive": bool(rec.get("alive", true)),
			"hp": float(rec.get("hp", 100.0)),
			"max_hp": float(rec.get("max_hp", 100.0)),
			"vitals_initialized": bool(rec.get("vitals_initialized", true)),
		}
	var order_out: Array[String] = []
	for cid: StringName in ordered_ids:
		order_out.append(String(cid))
	var comp_out: Array[String] = []
	for cid: StringName in companion_ids:
		comp_out.append(String(cid))
	return {
		"community_id": String(community_id),
		"ordered_ids": order_out,
		"active_char_id": String(active_char_id),
		"companion_ids": comp_out,
		"members": members_out,
	}


static func from_dict(data: Dictionary) -> CommunityRosterLogic:
	var cid := StringName(str(data.get("community_id", "player_community")))
	var roster := CommunityRosterLogic.new(cid if cid != &"" else &"player_community")

	var raw_members_var: Variant = data.get("members", {})
	if not (raw_members_var is Dictionary):
		return roster
	var raw_members := raw_members_var as Dictionary

	var order_keys: Array[StringName] = []
	var raw_order_var: Variant = data.get("ordered_ids", [])
	if raw_order_var is Array:
		for v: Variant in raw_order_var as Array:
			var sn := StringName(str(v))
			if sn != &"" and not order_keys.has(sn) and raw_members.has(str(sn)):
				order_keys.append(sn)
	for k: Variant in raw_members.keys():
		var sn := StringName(str(k))
		if sn != &"" and not order_keys.has(sn):
			order_keys.append(sn)

	for m_id: StringName in order_keys:
		var m_raw_var: Variant = raw_members.get(String(m_id), null)
		if not (m_raw_var is Dictionary):
			continue
		var m_raw := m_raw_var as Dictionary
		var rolled: Dictionary = {}
		var r_raw_var: Variant = m_raw.get("rolled_stats", {})
		if r_raw_var is Dictionary:
			for rk: Variant in (r_raw_var as Dictionary).keys():
				rolled[StringName(str(rk))] = int((r_raw_var as Dictionary)[rk])
		var col := Color.WHITE
		var c_raw: Variant = m_raw.get("tint_color", null)
		if c_raw is Array and (c_raw as Array).size() >= 4:
			var ca := c_raw as Array
			col = Color(float(ca[0]), float(ca[1]), float(ca[2]), float(ca[3]))
		elif c_raw is Color:
			col = c_raw as Color
		var m_hp: float = maxf(1.0, float(m_raw.get("max_hp", 100.0)))
		var alive: bool = bool(m_raw.get("alive", true))
		var cur_hp: float = clampf(float(m_raw.get("hp", m_hp)), 0.0 if not alive else 1.0, m_hp)
		roster.members[m_id] = {
			"id": m_id,
			"name": str(m_raw.get("name", String(m_id))),
			"skin_id": StringName(str(m_raw.get("skin_id", m_raw.get("class_id", String(GameDataCatalog.DEFAULT_SKIN_ID))))),
			"rolled_stats": rolled,
			"tint_color": col,
			"alive": alive,
			"hp": cur_hp,
			"max_hp": m_hp,
			"vitals_initialized": bool(m_raw.get("vitals_initialized", true)),
		}
		roster.ordered_ids.append(m_id)

	var wanted_active := StringName(str(data.get("active_char_id", "")))
	if wanted_active != &"" and roster.is_alive(wanted_active):
		roster.active_char_id = wanted_active
	else:
		roster.active_char_id = roster._find_first_alive_id()

	var comp_raw_var: Variant = data.get("companion_ids", [])
	if comp_raw_var is Array:
		for cv: Variant in comp_raw_var as Array:
			var comp_id := StringName(str(cv))
			if comp_id != roster.active_char_id and roster.is_alive(comp_id) and not roster.companion_ids.has(comp_id):
				if roster.companion_ids.size() < MAX_COMPANIONS:
					roster.companion_ids.append(comp_id)

	return roster


func _find_first_alive_id() -> StringName:
	for cid: StringName in ordered_ids:
		if bool(members[cid]["alive"]):
			return cid
	return &""
