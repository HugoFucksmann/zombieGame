class_name CompanionFollower3D
extends CharacterBody3D

## Acompañante independiente de expedición (máx. 2):
## - Tiene salud propia y puede morir permanentemente en combate.
## - Usa sus propios stats, su arma permitida por clase, su cargador/reserva y su arma melee.
## - Pelea contra zombis cercanos o sigue en formación al jugador activo.

var char_id: StringName = &""
var formation_offset: Vector3 = Vector3(-1.8, 0.0, 2.0)
var base_move_speed: float = 5.2
var gravity_strength: float = 24.0

var max_hp: float = 100.0
var current_hp: float = 100.0
var is_dead: bool = false

const THREAT_SCAN_INTERVAL: float = 0.2
var _threat_scan_timer: float = 0.0
var _cached_threat: Node3D

var _walk_speed_mult: float = 1.0
var _sprint_speed_mult: float = 1.0
var _damage_reduction: float = 0.0
var _melee_damage_mult: float = 1.0
var _ranged_damage_mult: float = 1.0
var _pistol_damage_mult: float = 1.0
var _reload_speed_mult: float = 1.0
var _dismember_bonus: float = 0.0
var _knockdown_bonus: float = 0.0
var _instant_kill_bonus: float = 0.0

var _ranged_data: RangedWeaponData
var _melee_data: MeleeWeaponData
var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _active_mods: Dictionary = {}
var _eff_damage: float = 20.0
var _eff_fire_rate: float = 3.0
var _eff_spread_deg: float = 2.0
var _eff_noise_radius: float = 35.0
var _eff_mag_size: int = 12
var _eff_reload_time: float = 1.6
var _eff_max_range: float = 45.0

var _mag_ammo: int = 12
var _reserve_ammo: int = 40
var _medkits: int = 1

var _fire_cooldown: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false
var _melee_cooldown: float = 0.0
var _medkit_cooldown: float = 0.0
var _melee_anim_timer: float = 0.0
var _anim_phase: float = 0.0
var _engaged_ranged: bool = false
var _flash_timer: float = 0.0

var _rig: Dictionary = {}
var _hand_mount: Node3D
var _back_mount: Node3D
var _weapon_meshes: Dictionary = {}
var _built_ranged_id: StringName = &""
var _built_melee_id: StringName = &""
var _base_tint: Color = Color(0.3, 0.5, 0.4, 1.0)
var _name_label: Label3D
var _visual_root: Node3D
var _muzzle_marker: Marker3D
var _leader_node: Node3D
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(EntityTags.GROUP_COMPANION)
	collision_layer = 2
	collision_mask = 1 | 4
	_rng.randomize()
	_ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	_melee_catalog = GameDataCatalog.load_melee_weapon_map()
	_build_visuals()

	EventBus.damage_requested.connect(_on_damage_requested)
	EventBus.character_healed.connect(_on_character_healed)
	EventBus.character_effective_stats_updated.connect(_on_effective_stats_updated)
	EventBus.character_loadout_updated.connect(_on_loadout_updated)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_rig = HumanoidRigBuilder.build_survivor_rig(_visual_root, _base_tint)
	_hand_mount = _rig["hand_mount"] as Node3D
	_back_mount = _rig["back_mount"] as Node3D
	_muzzle_marker = _rig["muzzle"] as Marker3D

	_name_label = Label3D.new()
	_name_label.position = Vector3(0.0, 2.08, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 28
	_name_label.outline_size = 6
	add_child(_name_label)


func configure(
	p_char_id: StringName,
	display_name: String,
	tint: Color,
	slot_index: int,
	p_hp: float,
	p_max_hp: float,
	eff_stats: Dictionary,
	loadout: Dictionary,
	ranged_data: RangedWeaponData,
	melee_data: MeleeWeaponData
) -> void:
	char_id = p_char_id
	set_meta(EntityTags.META_ENTITY_ID, char_id)
	_base_tint = tint
	HumanoidRigBuilder.set_rig_tint(_rig, tint)
	formation_offset = Vector3(-2.1, 0.0, 2.2) if slot_index == 0 else Vector3(2.1, 0.0, 2.4)

	max_hp = maxf(1.0, p_max_hp)
	current_hp = clampf(p_hp, 1.0, max_hp)
	is_dead = false

	_apply_stats(eff_stats)
	_ranged_data = ranged_data
	_melee_data = melee_data
	_apply_loadout(loadout)
	_rebuild_weapon_meshes()
	_update_label(display_name)


func _rebuild_weapon_meshes(force_rebuild: bool = false) -> void:
	var r_id: StringName = _ranged_data.weapon_id if _ranged_data != null else &"pistol"
	var m_id: StringName = _melee_data.weapon_id if _melee_data != null else &"combat_knife"
	if force_rebuild or r_id != _built_ranged_id or m_id != _built_melee_id or _weapon_meshes.is_empty():
		_built_ranged_id = r_id
		_built_melee_id = m_id
		_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
			_hand_mount,
			_back_mount,
			_muzzle_marker,
			r_id,
			m_id,
			_weapon_meshes,
			_active_mods
		)
	_sync_weapon_visibility()


func _sync_weapon_visibility() -> void:
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, _engaged_ranged or _is_reloading)


func set_leader(leader: Node3D) -> void:
	_leader_node = leader


func _update_label(display_name: String = "") -> void:
	if _name_label == null:
		return
	var base_n: String = display_name if display_name != "" else _name_label.text.split(" ·")[0]
	_name_label.text = "%s · %.0f/%.0f HP" % [base_n, current_hp, max_hp]


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			HumanoidRigBuilder.set_rig_tint(_rig, _base_tint)

	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	_medkit_cooldown = maxf(0.0, _medkit_cooldown - delta)
	var swing_t: float = 0.0
	if _melee_anim_timer > 0.0:
		_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)
		swing_t = _melee_anim_timer / 0.18

	var was_reloading: bool = _is_reloading
	if _is_reloading:
		_reload_timer -= delta * _reload_speed_mult
		if _reload_timer <= 0.0 and _ranged_data != null:
			_is_reloading = false
			var need: int = maxi(0, _eff_mag_size - _mag_ammo)
			var loaded: int = mini(need, _reserve_ammo)
			_mag_ammo += loaded
			_reserve_ammo -= loaded
			EventBus.character_ammo_sync.emit(char_id, _ranged_data.weapon_id, _mag_ammo, _reserve_ammo)

	# Auto-curación si está herido (<45% HP), respetando cooldown para no quemar botiquines en frames seguidos
	if current_hp < max_hp * 0.45 and _medkits > 0 and _medkit_cooldown <= 0.0:
		_medkit_cooldown = 4.0
		EventBus.medkit_use_requested.emit(char_id, 0.0)

	if _leader_node == null:
		var players: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER)
		if not players.is_empty():
			_leader_node = players[0] as Node3D
		return

	_threat_scan_timer -= delta
	if _threat_scan_timer <= 0.0 or not _is_threat_valid(_cached_threat):
		_threat_scan_timer = THREAT_SCAN_INTERVAL
		_cached_threat = _find_nearest_zombie(19.0)
	var threat: Node3D = _cached_threat
	var engaged: bool = false
	var prev_engaged_ranged: bool = _engaged_ranged
	_engaged_ranged = false

	if threat != null:
		var to_z: Vector3 = threat.global_position - global_position
		to_z.y = 0.0
		var dist: float = to_z.length()
		var dir: Vector3 = (to_z / dist) if dist > 0.01 else Vector3.FORWARD
		var look_yaw: float = atan2(-dir.x, -dir.z)

		var melee_range: float = _melee_data.attack_range if _melee_data != null else 2.1
		if dist <= melee_range + 0.35:
			engaged = true
			_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, look_yaw, 14.0, delta)
			if _melee_cooldown <= 0.0:
				_perform_melee(threat, dir)
		elif _ranged_data != null and dist <= minf(_eff_max_range, 19.0) and _has_los(threat):
			engaged = true
			_engaged_ranged = true
			_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, look_yaw, 14.0, delta)
			if _mag_ammo > 0 and not _is_reloading and _fire_cooldown <= 0.0:
				_perform_shot(threat)
			elif _mag_ammo <= 0 and not _is_reloading and _reserve_ammo > 0:
				_is_reloading = true
				_reload_timer = _eff_reload_time

	if prev_engaged_ranged != _engaged_ranged or was_reloading != _is_reloading:
		_sync_weapon_visibility()

	var target_pos: Vector3 = _leader_node.global_position + (_leader_node.global_basis * formation_offset)
	var to_target: Vector3 = target_pos - global_position
	to_target.y = 0.0
	var dist_sq: float = to_target.length_squared()

	if dist_sq > 324.0:
		global_position = target_pos
		velocity = Vector3.ZERO
	elif dist_sq > (2.6 if engaged else 1.2):
		var move_dir: Vector3 = to_target.normalized()
		var speed_scale: float = (_sprint_speed_mult * 1.28) if dist_sq > 25.0 else _walk_speed_mult
		velocity.x = MathUtils.damp_float(velocity.x, move_dir.x * base_move_speed * speed_scale, 10.0, delta)
		velocity.z = MathUtils.damp_float(velocity.z, move_dir.z * base_move_speed * speed_scale, 10.0, delta)
		if not engaged:
			var yaw: float = atan2(-move_dir.x, -move_dir.z)
			_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, yaw, 10.0, delta)
	else:
		velocity.x = MathUtils.damp_float(velocity.x, 0.0, 12.0, delta)
		velocity.z = MathUtils.damp_float(velocity.z, 0.0, 12.0, delta)

	if not is_on_floor():
		velocity.y -= gravity_strength * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	_anim_phase = HumanoidRigBuilder.animate_rig(_rig, delta, _anim_phase, flat_spd, _engaged_ranged, swing_t)


func _is_threat_valid(node: Node3D) -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree() and node.visible


func _find_nearest_zombie(max_dist: float) -> Node3D:
	var zombies: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_ZOMBIE)
	var best: Node3D = null
	var best_sq: float = max_dist * max_dist
	for n: Node in zombies:
		var z := n as Node3D
		if z == null or not z.visible or not z.has_meta(EntityTags.META_ENTITY_ID):
			continue
		var d_sq: float = SimLod.flat_distance_sq(global_position, z.global_position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = z
	return best


func _has_los(target: Node3D) -> bool:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var eye_origin: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var q := PhysicsRayQueryParameters3D.create(eye_origin, target.global_position + Vector3(0.0, 1.1, 0.0))
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return space_state.intersect_ray(q).is_empty()


func _perform_melee(target: Node3D, dir: Vector3) -> void:
	if _melee_data == null or not target.has_meta(EntityTags.META_ENTITY_ID):
		return
	_melee_cooldown = maxf(0.25, _melee_data.cooldown)
	_melee_anim_timer = 0.18
	var target_id: StringName = target.get_meta(EntityTags.META_ENTITY_ID)
	var dism: bool = _rng.randf() < clampf(_melee_data.dismember_chance + _dismember_bonus, 0.0, 0.95)
	var kd: bool = _rng.randf() < clampf(_melee_data.knockdown_chance + _knockdown_bonus, 0.0, 0.95)
	var ik: bool = _rng.randf() < clampf(_melee_data.instant_kill_chance + _instant_kill_bonus, 0.0, 0.95)
	var dmg: float = _melee_data.damage * _melee_damage_mult
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	EventBus.melee_attack_performed.emit(char_id, global_position + Vector3(0.0, 1.0, 0.0), dir, _melee_data.weapon_id)
	EventBus.melee_outcome_triggered.emit(target_id, dism, kd, ik, hit_pos)
	EventBus.damage_requested.emit(target_id, dmg, char_id, hit_pos, true)
	EventBus.noise_emitted.emit(global_position, 5.5, char_id, &"melee")


func _perform_shot(target: Node3D) -> void:
	if _ranged_data == null or _mag_ammo <= 0:
		return
	_mag_ammo -= 1
	_fire_cooldown = maxf(0.18, 1.0 / maxf(0.5, _eff_fire_rate))
	EventBus.character_ammo_sync.emit(char_id, _ranged_data.weapon_id, _mag_ammo, _reserve_ammo)
	EventBus.noise_emitted.emit(global_position, _eff_noise_radius, char_id, &"gunshot")

	var origin: Vector3 = _muzzle_marker.global_position
	var aim_pt: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	var dir: Vector3 = (aim_pt - origin).normalized()
	var is_pistol: bool = (_ranged_data.category == RangedWeaponData.WeaponCategory.PISTOL)
	var dmg: float = _eff_damage * (_pistol_damage_mult if is_pistol else _ranged_damage_mult) * 0.85

	if _ranged_data.category == RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
		EventBus.shot_fired.emit(char_id, origin, dir, _ranged_data.weapon_id, _eff_max_range, dmg)
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var spread_jit: float = maxf(0.012, tan(deg_to_rad(_eff_spread_deg)) * 1.4)
	for _p: int in _ranged_data.pellets:
		var spread_dir: Vector3 = (dir + Vector3(
			_rng.randf_range(-spread_jit, spread_jit),
			_rng.randf_range(-spread_jit * 0.5, spread_jit * 0.5),
			_rng.randf_range(-spread_jit, spread_jit)
		)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + spread_dir * _eff_max_range)
		q.exclude = [get_rid()]
		q.collision_mask = 1 | 4 | 8
		var hit: Dictionary = space_state.intersect_ray(q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta(EntityTags.META_ENTITY_ID):
				var tid: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
				if tid != char_id:
					EventBus.damage_requested.emit(tid, dmg, char_id, hit_pos, false)
			EventBus.shot_visual_requested.emit(char_id, origin, hit_pos, true, _ranged_data.weapon_id, true)
		else:
			EventBus.shot_fired.emit(char_id, origin, spread_dir, _ranged_data.weapon_id, _eff_max_range, dmg)


func _on_damage_requested(target_id: StringName, amount: float, _source_id: StringName, hit_pos: Vector3, _is_melee: bool) -> void:
	if target_id != char_id or is_dead or amount <= 0.0:
		return
	var mitigated: float = amount * (1.0 - clampf(_damage_reduction, 0.0, 0.70))
	current_hp = maxf(0.0, current_hp - mitigated)
	_flash_timer = 0.16
	HumanoidRigBuilder.set_rig_tint(_rig, Color(0.95, 0.25, 0.22, 1.0))
	_update_label()
	EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)
	EventBus.hit_confirmed.emit(char_id, mitigated, current_hp <= 0.0, hit_pos)
	if current_hp <= 0.0:
		is_dead = true
		EventBus.entity_died.emit(char_id, EntityTags.TYPE_COMPANION, global_position)


func _on_character_healed(target_id: StringName, heal_amount: float, aura_radius: float) -> void:
	if is_dead:
		return
	var should_heal: bool = (target_id == char_id)
	if not should_heal and aura_radius > 0.0 and _leader_node != null:
		if global_position.distance_to(_leader_node.global_position) <= aura_radius:
			should_heal = true
	if should_heal:
		current_hp = minf(max_hp, current_hp + heal_amount)
		_update_label()
		EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)


func _on_effective_stats_updated(p_char_id: StringName, stats: Dictionary) -> void:
	if p_char_id == char_id:
		_apply_stats(stats)
		_update_label()


func _on_loadout_updated(p_char_id: StringName, loadout: Dictionary) -> void:
	if p_char_id == char_id:
		_apply_loadout(loadout)


func _apply_stats(stats: Dictionary) -> void:
	if stats.is_empty():
		return
	var prev_max: float = max_hp
	max_hp = maxf(1.0, float(stats.get("max_hp", max_hp)))
	if max_hp > prev_max:
		current_hp = minf(max_hp, current_hp + (max_hp - prev_max))
	_walk_speed_mult = float(stats.get("walk_speed_mult", stats.get("move_speed_mult", 1.0)))
	_sprint_speed_mult = float(stats.get("sprint_speed_mult", _walk_speed_mult))
	_damage_reduction = float(stats.get("damage_reduction", 0.0))
	_melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	_ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	_pistol_damage_mult = float(stats.get("pistol_damage_mult", 1.0))
	_reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	_dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	_knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	_instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))


func _apply_effective_weapon_stats(eff: Dictionary) -> void:
	if _ranged_data == null:
		return
	_eff_damage = float(eff.get("damage", _ranged_data.damage))
	_eff_fire_rate = maxf(0.2, float(eff.get("fire_rate", _ranged_data.fire_rate)))
	_eff_spread_deg = maxf(0.03, float(eff.get("spread_deg", _ranged_data.spread_deg)))
	_eff_noise_radius = maxf(2.0, float(eff.get("noise_radius", _ranged_data.noise_radius)))
	_eff_mag_size = maxi(1, int(eff.get("magazine_size", _ranged_data.magazine_size)))
	_eff_reload_time = maxf(0.2, float(eff.get("reload_time", _ranged_data.reload_time)))
	_eff_max_range = maxf(5.0, float(eff.get("max_range", _ranged_data.max_range)))


func _apply_loadout(loadout: Dictionary) -> void:
	if loadout.is_empty():
		return
	_medkits = int(loadout.get("total_medicines", loadout.get("medkits", _medkits)))
	if loadout.has("equipped_armor_ids") and not _rig.is_empty():
		HumanoidRigBuilder.apply_equipped_armor(_rig, loadout["equipped_armor_ids"] as Dictionary)

	var prev_ranged_id: StringName = _ranged_data.weapon_id if _ranged_data != null else &""
	var next_ranged_id: StringName = StringName(str(loadout.get("equipped_ranged_id", prev_ranged_id)))
	if next_ranged_id != &"" and _ranged_catalog.has(next_ranged_id):
		_ranged_data = _ranged_catalog[next_ranged_id] as RangedWeaponData
	elif next_ranged_id == &"":
		_ranged_data = null

	var prev_melee_id: StringName = _melee_data.weapon_id if _melee_data != null else &""
	var next_melee_id: StringName = StringName(str(loadout.get("equipped_melee_id", prev_melee_id)))
	if next_melee_id != &"" and _melee_catalog.has(next_melee_id):
		_melee_data = _melee_catalog[next_melee_id] as MeleeWeaponData
	elif next_melee_id == &"":
		_melee_data = null

	if next_ranged_id != prev_ranged_id:
		_is_reloading = false
		_reload_timer = 0.0

	var slot_weapons: Array = loadout.get("ranged_slot_weapon_ids", [])
	var slot_indices: Array = loadout.get("ranged_slot_indices", [])
	var slot_eff_stats: Array = loadout.get("slot_effective_stats", [])
	var slot_mags: Array = loadout.get("slot_mag_ammo", [])
	var active_inv_slot: int = int(loadout.get("active_ranged_slot", 0))

	var list_idx: int = -1
	for i: int in slot_indices.size():
		if int(slot_indices[i]) == active_inv_slot:
			list_idx = i
			break
	if list_idx < 0 and _ranged_data != null:
		for i: int in slot_weapons.size():
			if StringName(str(slot_weapons[i])) == _ranged_data.weapon_id:
				list_idx = i
				active_inv_slot = int(slot_indices[i]) if i < slot_indices.size() else i
				break

	var mods_by_slot: Dictionary = loadout.get("equipped_mod_ids_by_slot", {})
	var next_mods: Dictionary = {}
	if mods_by_slot.has(active_inv_slot):
		next_mods = (mods_by_slot[active_inv_slot] as Dictionary).duplicate(true)
	elif list_idx >= 0 and mods_by_slot.has(list_idx):
		next_mods = (mods_by_slot[list_idx] as Dictionary).duplicate(true)
	var mods_changed: bool = (next_mods != _active_mods)
	_active_mods = next_mods

	var eff: Dictionary = {}
	if list_idx >= 0 and list_idx < slot_eff_stats.size() and slot_eff_stats[list_idx] is Dictionary:
		eff = slot_eff_stats[list_idx] as Dictionary
	_apply_effective_weapon_stats(eff)

	if _ranged_data != null:
		var mags: Dictionary = loadout.get("mag_ammo", {})
		var res: Dictionary = loadout.get("reserve_ammo", {})
		if list_idx >= 0 and list_idx < slot_mags.size():
			_mag_ammo = clampi(int(slot_mags[list_idx]), 0, _eff_mag_size)
		elif mags.has(_ranged_data.weapon_id):
			_mag_ammo = clampi(int(mags[_ranged_data.weapon_id]), 0, _eff_mag_size)
		else:
			_mag_ammo = clampi(_mag_ammo, 0, _eff_mag_size)
		_reserve_ammo = int(res.get(_ranged_data.weapon_id, _reserve_ammo))
	else:
		_mag_ammo = 0
		_reserve_ammo = 0

	var cur_r_id: StringName = _ranged_data.weapon_id if _ranged_data != null else &""
	var cur_m_id: StringName = _melee_data.weapon_id if _melee_data != null else &""
	if mods_changed or cur_r_id != _built_ranged_id or cur_m_id != _built_melee_id:
		_rebuild_weapon_meshes(mods_changed)
