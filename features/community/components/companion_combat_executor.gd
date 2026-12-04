class_name CompanionCombatExecutor
extends RefCounted

## Ejecutor de combate, inventario táctico y equipamiento visual del acompañante:
## - Gestiona stats efectivos, armas equipadas, cargador/reserva, recarga y botiquines.
## - Emite ataques melee, disparos balísticos/proyectiles y sincroniza mallas en el rig.

var ranged_data: RangedWeaponData
var melee_data: MeleeWeaponData
var ranged_catalog: Dictionary = {}
var melee_catalog: Dictionary = {}
var active_mods: Dictionary = {}

var mobility_mult: float = 1.0
var damage_reduction: float = 0.0
var melee_damage_mult: float = 1.0
var ranged_damage_mult: float = 1.0
var pistol_damage_mult: float = 1.0
var ranged_category_damage_mult: Dictionary = {}
var reload_speed_mult: float = 1.0
var ranged_category_reload_mult: Dictionary = {}
var spread_mult: float = 1.0
var noise_mult: float = 1.0
var melee_speed_mult: float = 1.0
var dismember_bonus: float = 0.0
var knockdown_bonus: float = 0.0
var instant_kill_bonus: float = 0.0

var eff_damage: float = 20.0
var eff_fire_rate: float = 3.0
var eff_spread_deg: float = 2.0
var eff_noise_radius: float = 35.0
var eff_mag_size: int = 12
var eff_reload_time: float = 1.6
var eff_max_range: float = 45.0

var mag_ammo: int = 12
var reserve_ammo: int = 40
var medkits: int = 1

var fire_cooldown: float = 0.0
var reload_timer: float = 0.0
var is_reloading: bool = false
var melee_cooldown: float = 0.0
var medkit_cooldown: float = 0.0
var melee_anim_timer: float = 0.0

var weapon_meshes: Dictionary = {}
var built_ranged_id: StringName = &""
var built_melee_id: StringName = &""


func load_catalogs() -> void:
	ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	melee_catalog = GameDataCatalog.load_melee_weapon_map()


func tick_timers(char_id: StringName, delta: float) -> float:
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	melee_cooldown = maxf(0.0, melee_cooldown - delta)
	medkit_cooldown = maxf(0.0, medkit_cooldown - delta)
	var swing_t: float = 0.0
	if melee_anim_timer > 0.0:
		melee_anim_timer = maxf(0.0, melee_anim_timer - delta)
		swing_t = melee_anim_timer / 0.18

	if is_reloading:
		var eff_reload_mult: float = reload_speed_mult
		if ranged_data != null and ranged_category_reload_mult.has(int(ranged_data.category)):
			eff_reload_mult = float(ranged_category_reload_mult[int(ranged_data.category)])
		reload_timer -= delta * maxf(0.25, eff_reload_mult)
		if reload_timer <= 0.0 and ranged_data != null:
			is_reloading = false
			var need: int = maxi(0, eff_mag_size - mag_ammo)
			var loaded: int = mini(need, reserve_ammo)
			mag_ammo += loaded
			reserve_ammo -= loaded
			EventBus.character_ammo_sync.emit(char_id, ranged_data.weapon_id, mag_ammo, reserve_ammo)

	return swing_t


func try_auto_medkit(char_id: StringName, current_hp: float, max_hp: float, config: CompanionAiConfigData) -> void:
	if current_hp < max_hp * config.auto_medkit_hp_ratio and medkits > 0 and medkit_cooldown <= 0.0:
		medkit_cooldown = config.auto_medkit_cooldown
		EventBus.medkit_use_requested.emit(char_id, 0.0)


func try_start_reload() -> bool:
	if ranged_data == null or is_reloading or mag_ammo > 0 or reserve_ammo <= 0:
		return false
	is_reloading = true
	reload_timer = eff_reload_time
	return true


func get_melee_range() -> float:
	return melee_data.attack_range if melee_data != null else 2.1


func get_ranged_category() -> int:
	return ranged_data.category if ranged_data != null else RangedWeaponData.WeaponCategory.ASSAULT_RIFLE


func is_quiet_weapon(noise_threshold: float = 15.0) -> bool:
	if ranged_data == null:
		return false
	if ranged_data.is_silent:
		return true
	return (eff_noise_radius * maxf(0.05, noise_mult)) <= noise_threshold


func perform_melee(char_id: StringName, attacker_pos: Vector3, target: Node3D, dir: Vector3, rng: RandomNumberGenerator) -> void:
	if melee_data == null or melee_cooldown > 0.0 or not target.has_meta(EntityTags.META_ENTITY_ID):
		return
	melee_cooldown = maxf(0.15, melee_data.cooldown / maxf(0.4, melee_speed_mult))
	melee_anim_timer = 0.18
	var target_id: StringName = target.get_meta(EntityTags.META_ENTITY_ID)
	var dism: bool = rng.randf() < clampf(melee_data.dismember_chance + dismember_bonus, 0.0, 0.95)
	var kd: bool = rng.randf() < clampf(melee_data.knockdown_chance + knockdown_bonus, 0.0, 0.95)
	var ik: bool = rng.randf() < clampf(melee_data.instant_kill_chance + instant_kill_bonus, 0.0, 0.95)
	var dmg: float = melee_data.damage * melee_damage_mult
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	EventBus.melee_attack_performed.emit(char_id, attacker_pos + Vector3(0.0, 1.0, 0.0), dir, melee_data.weapon_id)
	EventBus.melee_outcome_triggered.emit(target_id, dism, kd, ik, hit_pos)
	EventBus.damage_requested.emit(target_id, dmg, char_id, hit_pos, true)
	EventBus.noise_emitted.emit(attacker_pos, 5.5 * maxf(0.05, noise_mult), char_id, &"melee")


func perform_shot(
	char_id: StringName,
	shooter_pos: Vector3,
	muzzle_pos: Vector3,
	target: Node3D,
	space_state: PhysicsDirectSpaceState3D,
	exclude_rid: RID,
	rng: RandomNumberGenerator
) -> bool:
	if ranged_data == null or mag_ammo <= 0 or is_reloading or fire_cooldown > 0.0:
		return false
	mag_ammo -= 1
	fire_cooldown = maxf(0.18, 1.0 / maxf(0.5, eff_fire_rate))
	EventBus.character_ammo_sync.emit(char_id, ranged_data.weapon_id, mag_ammo, reserve_ammo)
	EventBus.noise_emitted.emit(shooter_pos, eff_noise_radius * maxf(0.05, noise_mult), char_id, &"gunshot")

	var aim_pt: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	var chest_pos: Vector3 = shooter_pos + Vector3(0.0, 1.25, 0.0)
	var raw_dir: Vector3 = (aim_pt - chest_pos).normalized()
	var fire_origin: Vector3 = muzzle_pos
	# En primeros frames al entrar en combate el brazo aún puede estar bajo: evita disparar al suelo
	if fire_origin.y < shooter_pos.y + 0.75 or (fire_origin - chest_pos).dot(raw_dir) <= 0.05:
		fire_origin = chest_pos + raw_dir * 0.45

	var dir: Vector3 = (aim_pt - fire_origin).normalized()
	var eff_spread: float = maxf(0.03, eff_spread_deg * maxf(0.15, spread_mult))
	var cat_idx: int = int(ranged_data.category)
	var dmg_mult: float = ranged_damage_mult
	if ranged_category_damage_mult.has(cat_idx):
		dmg_mult = float(ranged_category_damage_mult[cat_idx])
	elif cat_idx == int(RangedWeaponData.WeaponCategory.PISTOL):
		dmg_mult = pistol_damage_mult
	var dmg: float = eff_damage * dmg_mult * 0.85

	if ranged_data.category == RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
		var target_dist: float = fire_origin.distance_to(aim_pt)
		var flight_t: float = target_dist / 68.0
		var compensated_pt: Vector3 = aim_pt + Vector3(0.0, 0.5 * 3.4 * flight_t * flight_t, 0.0)
		var bolt_dir: Vector3 = (compensated_pt - fire_origin).normalized()
		var bolt_jit: float = maxf(0.003, tan(deg_to_rad(eff_spread)) * 0.8)
		bolt_dir = (bolt_dir + Vector3(
			rng.randf_range(-bolt_jit, bolt_jit),
			rng.randf_range(-bolt_jit * 0.5, bolt_jit * 0.5),
			rng.randf_range(-bolt_jit, bolt_jit)
		)).normalized()
		EventBus.projectile_spawn_requested.emit(
			char_id,
			fire_origin,
			bolt_dir,
			ranged_data.weapon_id,
			dmg,
			eff_max_range,
			[exclude_rid]
		)
		return true

	var spread_jit: float = maxf(0.008, tan(deg_to_rad(eff_spread)) * 1.4)
	for _p: int in ranged_data.pellets:
		var spread_dir: Vector3 = (dir + Vector3(
			rng.randf_range(-spread_jit, spread_jit),
			rng.randf_range(-spread_jit * 0.5, spread_jit * 0.5),
			rng.randf_range(-spread_jit, spread_jit)
		)).normalized()
		var fire_end: Vector3 = fire_origin + spread_dir * eff_max_range
		var q := PhysicsRayQueryParameters3D.create(fire_origin, fire_end)
		q.exclude = [exclude_rid]
		q.collision_mask = 1 | 4 | 8
		var hit: Dictionary = space_state.intersect_ray(q)
		var hit_any: bool = not hit.is_empty()
		var hit_entity: bool = false
		var impact_pos: Vector3 = fire_end
		var effective_mid_range: float = eff_max_range
		if hit_any:
			impact_pos = hit["position"]
			effective_mid_range = fire_origin.distance_to(impact_pos)
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta(EntityTags.META_ENTITY_ID):
				hit_entity = true
				var tid: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
				if tid != char_id:
					EventBus.damage_requested.emit(tid, dmg, char_id, impact_pos, false)
		var visual_end: Vector3 = impact_pos if hit_any else (fire_origin + spread_dir * minf(eff_max_range, 48.0))
		EventBus.shot_visual_requested.emit(char_id, fire_origin, visual_end, hit_any, ranged_data.weapon_id, true)
		if not hit_entity:
			EventBus.shot_fired.emit(char_id, fire_origin, spread_dir, ranged_data.weapon_id, effective_mid_range, dmg)
	return true


func apply_stats(stats: Dictionary, current_hp: float, max_hp: float) -> Dictionary:
	if stats.is_empty():
		return {"current_hp": current_hp, "max_hp": max_hp}
	var prev_max: float = max_hp
	var next_max: float = maxf(1.0, float(stats.get("max_hp", max_hp)))
	var next_hp: float = current_hp
	if next_max > prev_max:
		next_hp = minf(next_max, current_hp + (next_max - prev_max))
	mobility_mult = float(stats.get("mobility_mult", 1.0))
	damage_reduction = float(stats.get("damage_reduction", 0.0))
	melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	pistol_damage_mult = float(stats.get("pistol_damage_mult", 1.0))
	var raw_cat_dmg: Variant = stats.get("ranged_category_damage_mult", {})
	ranged_category_damage_mult = (raw_cat_dmg as Dictionary).duplicate() if raw_cat_dmg is Dictionary else {}
	reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	var raw_cat_rel: Variant = stats.get("ranged_category_reload_mult", {})
	ranged_category_reload_mult = (raw_cat_rel as Dictionary).duplicate() if raw_cat_rel is Dictionary else {}
	spread_mult = float(stats.get("spread_mult", 1.0))
	noise_mult = float(stats.get("noise_mult", 1.0))
	melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))
	return {"current_hp": next_hp, "max_hp": next_max}


func apply_loadout(loadout: Dictionary, rig: Dictionary) -> bool:
	if loadout.is_empty():
		return false
	medkits = int(loadout.get("total_medicines", loadout.get("medkits", medkits)))
	if loadout.has("equipped_armor_ids") and not rig.is_empty():
		HumanoidRigBuilder.apply_equipped_armor(rig, loadout["equipped_armor_ids"] as Dictionary)

	var prev_ranged_id: StringName = ranged_data.weapon_id if ranged_data != null else &""
	var next_ranged_id: StringName = StringName(str(loadout.get("equipped_ranged_id", prev_ranged_id)))
	if next_ranged_id != &"" and ranged_catalog.has(next_ranged_id):
		ranged_data = ranged_catalog[next_ranged_id] as RangedWeaponData
	elif next_ranged_id == &"":
		ranged_data = null

	var prev_melee_id: StringName = melee_data.weapon_id if melee_data != null else &""
	var next_melee_id: StringName = StringName(str(loadout.get("equipped_melee_id", prev_melee_id)))
	if next_melee_id != &"" and melee_catalog.has(next_melee_id):
		melee_data = melee_catalog[next_melee_id] as MeleeWeaponData
	elif next_melee_id == &"":
		melee_data = null

	if next_ranged_id != prev_ranged_id:
		is_reloading = false
		reload_timer = 0.0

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
	if list_idx < 0 and ranged_data != null:
		for i: int in slot_weapons.size():
			if StringName(str(slot_weapons[i])) == ranged_data.weapon_id:
				list_idx = i
				active_inv_slot = int(slot_indices[i]) if i < slot_indices.size() else i
				break

	var mods_by_slot: Dictionary = loadout.get("equipped_mod_ids_by_slot", {})
	var next_mods: Dictionary = {}
	if mods_by_slot.has(active_inv_slot):
		next_mods = (mods_by_slot[active_inv_slot] as Dictionary).duplicate(true)
	elif list_idx >= 0 and mods_by_slot.has(list_idx):
		next_mods = (mods_by_slot[list_idx] as Dictionary).duplicate(true)
	var mods_changed: bool = (next_mods != active_mods)
	active_mods = next_mods

	var eff: Dictionary = {}
	if list_idx >= 0 and list_idx < slot_eff_stats.size() and slot_eff_stats[list_idx] is Dictionary:
		eff = slot_eff_stats[list_idx] as Dictionary
	_apply_effective_weapon_stats(eff)

	if ranged_data != null:
		var mags: Dictionary = loadout.get("mag_ammo", {})
		var res: Dictionary = loadout.get("reserve_ammo", {})
		if list_idx >= 0 and list_idx < slot_mags.size():
			mag_ammo = clampi(int(slot_mags[list_idx]), 0, eff_mag_size)
		elif mags.has(ranged_data.weapon_id):
			mag_ammo = clampi(int(mags[ranged_data.weapon_id]), 0, eff_mag_size)
		else:
			mag_ammo = clampi(mag_ammo, 0, eff_mag_size)
		reserve_ammo = int(res.get(ranged_data.weapon_id, reserve_ammo))
	else:
		mag_ammo = 0
		reserve_ammo = 0

	var cur_r_id: StringName = ranged_data.weapon_id if ranged_data != null else &""
	var cur_m_id: StringName = melee_data.weapon_id if melee_data != null else &""
	return mods_changed or cur_r_id != built_ranged_id or cur_m_id != built_melee_id


func rebuild_weapon_meshes(
	hand_mount: Node3D,
	back_mount: Node3D,
	muzzle_marker: Marker3D,
	show_ranged: bool,
	force_rebuild: bool = false,
	skeletal: bool = false
) -> void:
	var r_id: StringName = ranged_data.weapon_id if ranged_data != null else &""
	var m_id: StringName = melee_data.weapon_id if melee_data != null else &"combat_knife"
	if force_rebuild or r_id != built_ranged_id or m_id != built_melee_id or weapon_meshes.is_empty():
		built_ranged_id = r_id
		built_melee_id = m_id
		weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
			hand_mount,
			back_mount,
			muzzle_marker,
			r_id,
			m_id,
			weapon_meshes,
			active_mods,
			skeletal
		)
	sync_weapon_visibility(show_ranged)


func sync_weapon_visibility(show_ranged: bool) -> void:
	HumanoidRigBuilder.sync_weapon_visibility(weapon_meshes, show_ranged)


func _apply_effective_weapon_stats(eff: Dictionary) -> void:
	if ranged_data == null:
		return
	eff_damage = float(eff.get("damage", ranged_data.damage))
	eff_fire_rate = maxf(0.2, float(eff.get("fire_rate", ranged_data.fire_rate)))
	eff_spread_deg = maxf(0.03, float(eff.get("spread_deg", ranged_data.spread_deg)))
	eff_noise_radius = maxf(2.0, float(eff.get("noise_radius", ranged_data.noise_radius)))
	eff_mag_size = maxi(1, int(eff.get("magazine_size", ranged_data.magazine_size)))
	eff_reload_time = maxf(0.2, float(eff.get("reload_time", ranged_data.reload_time)))
	eff_max_range = maxf(5.0, float(eff.get("max_range", ranged_data.max_range)))
