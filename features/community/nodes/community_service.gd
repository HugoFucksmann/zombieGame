class_name CommunityService
extends Node

## Servicio de comunidad en escena:
## - Administra la comunidad (6–8 miembros, clases repetibles, muerte permanente).
## - Administra el almacén propio (CharacterInventoryLogic) de cada personaje.
## - Restringe el cambio de control a personajes cercanos al jugador activo (<= 25m o juntos en base).
## - Gestiona curación en base por Médico y fabricación de munición por Mecánico.

signal roster_changed()

const MAX_SWITCH_DISTANCE: float = 25.0
const BASE_ZONE_RADIUS: float = 22.0
const BASE_HEAL_TICK_INTERVAL: float = 5.0

var roster: CommunityRosterLogic = CommunityRosterLogic.new()
var id_gen: IdGenerator = IdGenerator.new()
var base_position: Vector3 = Vector3.ZERO

var inventories: Dictionary = {} # char_id -> CharacterInventoryLogic
var _class_catalog: Dictionary = {} # class_id -> CharacterClassData
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _stats_cache: Dictionary = {} # char_id -> Dictionary

var _companion_nodes: Dictionary = {} # char_id -> CompanionFollower3D
var _companion_container: Node3D
var _player_node: Node3D
var _base_heal_timer: float = BASE_HEAL_TICK_INTERVAL


func _ready() -> void:
	_load_data_catalogs()

	_companion_container = Node3D.new()
	_companion_container.name = "ExpeditionCompanions"
	add_child(_companion_container)

	EventBus.character_switch_requested.connect(switch_to_character)
	EventBus.quick_switch_companion_requested.connect(quick_switch_companion)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.character_effective_stats_updated.connect(_on_character_stats_updated)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_ammo_sync.connect(_on_character_ammo_sync)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.medkit_use_requested.connect(_on_medkit_use_requested)
	EventBus.loot_collected.connect(_on_loot_collected)


func _load_data_catalogs() -> void:
	var class_paths: Array[String] = [
		"res://data/classes/breacher.tres",
		"res://data/classes/sniper.tres",
		"res://data/classes/gunslinger.tres",
		"res://data/classes/hunter.tres",
		"res://data/classes/soldier.tres",
		"res://data/classes/raider.tres",
		"res://data/classes/medic.tres",
		"res://data/classes/mechanic.tres",
	]
	for p: String in class_paths:
		var cls := load(p) as CharacterClassData
		if cls != null:
			_class_catalog[cls.class_id] = cls

	var ranged_paths: Array[String] = [
		"res://data/weapons/shotgun.tres",
		"res://data/weapons/sniper.tres",
		"res://data/weapons/pistol.tres",
		"res://data/weapons/crossbow.tres",
		"res://data/weapons/assault_rifle.tres",
		"res://data/weapons/smg.tres",
	]
	for p: String in ranged_paths:
		var rw := load(p) as RangedWeaponData
		if rw != null:
			_ranged_catalog[rw.weapon_id] = rw

	var melee_paths: Array[String] = [
		"res://data/weapons/crowbar.tres",
		"res://data/weapons/combat_knife.tres",
		"res://data/weapons/spiked_bat.tres",
		"res://data/weapons/machete.tres",
		"res://data/weapons/fire_axe.tres",
	]
	for p: String in melee_paths:
		var mw := load(p) as MeleeWeaponData
		if mw != null:
			_melee_catalog[mw.weapon_id] = mw


func _physics_process(delta: float) -> void:
	_base_heal_timer -= delta
	if _base_heal_timer <= 0.0:
		_base_heal_timer = BASE_HEAL_TICK_INTERVAL
		_tick_passive_medic_base_heal()


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node
	_sync_companions_3d()


func recruit_survivor(display_name: String, class_id: StringName, rolled_stats: Dictionary, tint_color: Color) -> StringName:
	var char_id: StringName = id_gen.next_id(&"char")
	if not roster.recruit_member(char_id, display_name, class_id, rolled_stats, tint_color):
		return &""

	var cls: CharacterClassData = _class_catalog.get(class_id, null) as CharacterClassData
	var inv := CharacterInventoryLogic.new(char_id, cls, _ranged_catalog)
	inventories[char_id] = inv

	EventBus.character_recruited.emit(char_id, roster.community_id, class_id)
	EventBus.character_loadout_updated.emit(char_id, inv.to_snapshot())
	if roster.active_char_id == char_id:
		EventBus.character_switched.emit(char_id, &"")
	roster_changed.emit()
	return char_id


func get_inventory(char_id: StringName) -> CharacterInventoryLogic:
	return inventories.get(char_id, null) as CharacterInventoryLogic


func is_player_in_base() -> bool:
	if _player_node == null:
		return true
	return SimLod.flat_distance_sq(_player_node.global_position, base_position) <= BASE_ZONE_RADIUS * BASE_ZONE_RADIUS


func can_switch_to(target_char_id: StringName) -> Dictionary:
	## Solo permite cambiar a un personaje que esté cerca del jugador activo o ambos en la base.
	if target_char_id == roster.active_char_id or not roster.is_alive(target_char_id):
		return {"allowed": false, "reason": "No disponible"}
	if _player_node == null:
		return {"allowed": true, "reason": ""}

	if _companion_nodes.has(target_char_id):
		var comp: Node3D = _companion_nodes[target_char_id] as Node3D
		var dist: float = _player_node.global_position.distance_to(comp.global_position)
		if dist <= MAX_SWITCH_DISTANCE:
			return {"allowed": true, "reason": ""}
		return {"allowed": false, "reason": "Demasiado lejos (%.0fm)" % dist}

	# El personaje está en la base: solo se puede tomar su control si el jugador también está en la base
	if is_player_in_base():
		return {"allowed": true, "reason": ""}
	return {"allowed": false, "reason": "Volvé a la base para cambiar"}


func toggle_companion(char_id: StringName) -> bool:
	if not roster.companion_ids.has(char_id) and not is_player_in_base():
		EventBus.system_notification.emit("Debés estar en la base para sumar acompañantes")
		return false
	if not roster.toggle_companion(char_id):
		return false
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func switch_to_character(target_char_id: StringName) -> bool:
	var check: Dictionary = can_switch_to(target_char_id)
	if not bool(check["allowed"]):
		if str(check["reason"]) != "":
			EventBus.system_notification.emit("Cambio bloqueado: %s" % str(check["reason"]))
		return false

	var old_pos: Vector3 = _player_node.global_position if _player_node != null else Vector3.ZERO
	var target_companion_pos: Vector3 = old_pos
	var had_companion_node: bool = _companion_nodes.has(target_char_id)
	if had_companion_node:
		target_companion_pos = (_companion_nodes[target_char_id] as Node3D).global_position

	var res: Dictionary = roster.switch_active(target_char_id)
	if not res["changed"]:
		return false

	var prev_id: StringName = res["previous"]
	var new_id: StringName = res["current"]

	if _player_node != null and had_companion_node:
		_player_node.global_position = target_companion_pos

	var new_inv: CharacterInventoryLogic = get_inventory(new_id)
	if new_inv != null:
		EventBus.character_loadout_updated.emit(new_id, new_inv.to_snapshot())

	var new_rec: Dictionary = roster.members.get(new_id, {})
	if not new_rec.is_empty():
		EventBus.character_vitals_updated.emit(new_id, float(new_rec["hp"]), float(new_rec["max_hp"]))

	EventBus.character_switched.emit(new_id, prev_id)
	_sync_companions_3d(prev_id, old_pos)
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()
	return true


func quick_switch_companion() -> void:
	if roster.companion_ids.is_empty():
		EventBus.system_notification.emit("No tenés acompañantes en expedición")
		return
	var best_id: StringName = &""
	var best_dist: float = INF
	for cid: StringName in roster.companion_ids:
		if _companion_nodes.has(cid) and _player_node != null:
			var d: float = _player_node.global_position.distance_to((_companion_nodes[cid] as Node3D).global_position)
			if d <= MAX_SWITCH_DISTANCE and d < best_dist:
				best_dist = d
				best_id = cid
		elif _player_node == null:
			best_id = cid
			break
	if best_id != &"":
		switch_to_character(best_id)
	else:
		EventBus.system_notification.emit("Ningún acompañante cerca (máx. %.0fm)" % MAX_SWITCH_DISTANCE)


func get_best_medic_in_base_or_community(prefer_base: bool = true) -> StringName:
	var best_id: StringName = &""
	var best_power: float = -1.0
	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		if rec.get("class_id", &"") != &"medic":
			continue
		if prefer_base and not roster.is_in_base(cid):
			continue
		var power: float = float(_stats_cache.get(cid, {}).get("base_heal_power", 28.0))
		if power > best_power:
			best_power = power
			best_id = cid
	if best_id == &"" and prefer_base:
		return get_best_medic_in_base_or_community(false)
	return best_id


func get_best_mechanic_id() -> StringName:
	var best_id: StringName = &""
	var best_bonus: float = -1.0
	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		if rec.get("class_id", &"") != &"mechanic":
			continue
		var bonus: float = float(_stats_cache.get(cid, {}).get("craft_ammo_bonus", 0.2))
		if bonus > best_bonus:
			best_bonus = bonus
			best_id = cid
	return best_id


func heal_base_with_medic() -> int:
	var medic_id: StringName = get_best_medic_in_base_or_community(true)
	if medic_id == &"":
		EventBus.system_notification.emit("No hay ningún Médico vivo en la comunidad")
		return 0
	var power: float = float(_stats_cache.get(medic_id, {}).get("base_heal_power", 28.0))
	var healed: int = roster.heal_base_members(power)
	if healed > 0:
		for cid: StringName in roster.get_alive_ids():
			if roster.is_in_base(cid):
				var rec: Dictionary = roster.members[cid]
				EventBus.character_vitals_updated.emit(cid, float(rec["hp"]), float(rec["max_hp"]))
		EventBus.system_notification.emit("Médico asistió la base: %d heridos curados (+%.0f HP)" % [healed, power])
	else:
		EventBus.system_notification.emit("No hay heridos descansando en la base")
	roster_changed.emit()
	return healed


func craft_ammo_for_member(target_char_id: StringName) -> int:
	var mech_id: StringName = get_best_mechanic_id()
	if mech_id == &"":
		EventBus.system_notification.emit("Necesitás un Mecánico vivo para fabricar munición")
		return 0
	var inv: CharacterInventoryLogic = get_inventory(target_char_id)
	if inv == null:
		return 0
	var w_id: StringName = inv.equipped_ranged_id
	var base_rounds: int = 12
	if w_id == &"shotgun" or w_id == &"crossbow":
		base_rounds = 6
	elif w_id == &"sniper":
		base_rounds = 5
	var bonus: float = float(_stats_cache.get(mech_id, {}).get("craft_ammo_bonus", 0.2))
	var crafted: int = inv.craft_ammo_from_scrap(w_id, 5, base_rounds, bonus)
	if crafted <= 0:
		EventBus.system_notification.emit("Chatarra insuficiente (requiere 5 chatarra)")
		return 0
	EventBus.character_loadout_updated.emit(target_char_id, inv.to_snapshot())
	EventBus.system_notification.emit("Mecánico fabricó +%d munición de %s" % [crafted, String(w_id)])
	roster_changed.emit()
	return crafted


func _tick_passive_medic_base_heal() -> void:
	var medic_id: StringName = get_best_medic_in_base_or_community(true)
	if medic_id == &"" or not roster.is_in_base(medic_id):
		return
	var power: float = float(_stats_cache.get(medic_id, {}).get("base_heal_power", 28.0)) * 0.25
	if roster.heal_base_members(power) > 0:
		for cid: StringName in roster.get_alive_ids():
			if roster.is_in_base(cid):
				var rec: Dictionary = roster.members[cid]
				EventBus.character_vitals_updated.emit(cid, float(rec["hp"]), float(rec["max_hp"]))
		roster_changed.emit()


func kill_member_permanently(char_id: StringName) -> void:
	var res: Dictionary = roster.mark_dead_permanently(char_id)
	if not res["died"]:
		return
	inventories.erase(char_id)
	EventBus.character_died_permanently.emit(char_id, roster.community_id)
	var new_active: StringName = res["new_active"]
	if new_active != &"" and new_active != char_id:
		if _player_node != null and _companion_nodes.has(new_active):
			_player_node.global_position = (_companion_nodes[new_active] as Node3D).global_position
		var new_inv: CharacterInventoryLogic = get_inventory(new_active)
		if new_inv != null:
			EventBus.character_loadout_updated.emit(new_active, new_inv.to_snapshot())
		EventBus.character_switched.emit(new_active, char_id)
	_sync_companions_3d()
	EventBus.expedition_squad_changed.emit(roster.community_id, roster.active_char_id, roster.companion_ids)
	roster_changed.emit()


func _sync_companions_3d(swapped_prev_id: StringName = &"", swapped_prev_pos: Vector3 = Vector3.ZERO) -> void:
	for existing_id: StringName in _companion_nodes.keys():
		if not roster.companion_ids.has(existing_id):
			var node: Node = _companion_nodes[existing_id]
			_companion_nodes.erase(existing_id)
			node.queue_free()

	for i: int in roster.companion_ids.size():
		var cid: StringName = roster.companion_ids[i]
		var rec: Dictionary = roster.members[cid]
		var inv: CharacterInventoryLogic = get_inventory(cid)
		var loadout: Dictionary = inv.to_snapshot() if inv != null else {}
		var r_id: StringName = inv.equipped_ranged_id if inv != null else &"pistol"
		var m_id: StringName = inv.equipped_melee_id if inv != null else &"combat_knife"
		var r_data: RangedWeaponData = _ranged_catalog.get(r_id, null) as RangedWeaponData
		var m_data: MeleeWeaponData = _melee_catalog.get(m_id, null) as MeleeWeaponData

		var comp_node: CompanionFollower3D
		if _companion_nodes.has(cid):
			comp_node = _companion_nodes[cid] as CompanionFollower3D
		else:
			comp_node = CompanionFollower3D.new()
			comp_node.name = "Companion_%s" % String(cid)
			_companion_container.add_child(comp_node)
			_companion_nodes[cid] = comp_node
			if cid == swapped_prev_id and swapped_prev_pos != Vector3.ZERO:
				comp_node.global_position = swapped_prev_pos
			elif _player_node != null:
				comp_node.global_position = _player_node.global_position + Vector3(-2.1 + float(i) * 4.2, 0.0, 2.2)

		comp_node.configure(
			cid,
			str(rec["name"]),
			rec["tint_color"],
			i,
			float(rec["hp"]),
			float(rec["max_hp"]),
			_stats_cache.get(cid, {}),
			loadout,
			r_data,
			m_data
		)
		comp_node.set_leader(_player_node)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_stats_cache[char_id] = stats
	if not roster.members.has(char_id):
		return
	var new_max: float = float(stats.get("max_hp", 100.0))
	var old_hp: float = float(roster.members[char_id]["hp"])
	var old_max: float = float(roster.members[char_id]["max_hp"])
	var next_hp: float = new_max if old_max == 100.0 and old_hp == 100.0 else clampf(old_hp + maxf(0.0, new_max - old_max), 1.0, new_max)
	roster.set_member_vitals(char_id, next_hp, new_max)


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	roster.set_member_vitals(char_id, current_hp, max_hp)


func _on_character_ammo_sync(char_id: StringName, weapon_id: StringName, mag_ammo: int, reserve_ammo: int) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv != null:
		inv.sync_ammo(weapon_id, mag_ammo, reserve_ammo)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv != null:
		inv.equip_ranged(ranged_id)
		inv.equip_melee(melee_id)


func _on_medkit_use_requested(char_id: StringName, heal_amount: float, aura_radius: float) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null or not inv.use_medkit():
		EventBus.system_notification.emit("Sin botiquines en el almacén de este personaje")
		return
	EventBus.character_loadout_updated.emit(char_id, inv.to_snapshot())
	EventBus.character_healed.emit(char_id, heal_amount, aura_radius)
	EventBus.system_notification.emit("Botiquín usado (+%.0f HP)" % heal_amount)


func _on_loot_collected(char_id: StringName, pickup_type: StringName, amount: int) -> void:
	var inv: CharacterInventoryLogic = get_inventory(char_id)
	if inv == null:
		return
	if pickup_type == &"medkit":
		inv.add_medkit(amount)
		EventBus.system_notification.emit("+%d Botiquín al almacén personal" % amount)
	elif pickup_type == &"scrap":
		inv.add_scrap(amount)
		EventBus.system_notification.emit("+%d Chatarra al almacén personal" % amount)
	elif pickup_type == &"ammo":
		var ammo_mult: float = float(_stats_cache.get(char_id, {}).get("extra_ammo_mult", 1.0))
		var final_amt: int = maxi(1, int(roundf(float(amount) * ammo_mult)))
		inv.add_ammo(inv.equipped_ranged_id, final_amt)
		EventBus.system_notification.emit("+%d Munición (%s)" % [final_amt, String(inv.equipped_ranged_id)])
	EventBus.character_loadout_updated.emit(char_id, inv.to_snapshot())


func _on_entity_died(entity_id: StringName, _entity_type: StringName, _position: Vector3) -> void:
	if roster.is_alive(entity_id):
		kill_member_permanently(entity_id)
