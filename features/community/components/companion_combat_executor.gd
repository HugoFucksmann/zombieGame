class_name CompanionCombatExecutor
extends RefCounted

## Adaptador de combate, inventario táctico y equipamiento visual del acompañante:
## - Reutiliza `CombatStatsSnapshot`, `RangedWeaponRuntime`, `MeleeCombatUtils`,
##   `LoadoutSnapshotUtils` y `CombatBallisticsUtils` (`core/`) sin duplicar reglas de combate.

const COMPANION_RANGED_DAMAGE_SCALE: float = 0.85

var ranged_data: RangedWeaponData = null:
	set(v):
		var changed: bool = (ranged_data != v)
		ranged_data = v
		if ranged_data != null and changed:
			ranged_runtime.configure(ranged_data.to_runtime_base_stats(), {}, false)
			_sync_ranged_character_multipliers()

var melee_data: MeleeWeaponData
var ranged_catalog: Dictionary = {}
var melee_catalog: Dictionary = {}
var active_mods: Dictionary = {}

var stats: CombatStatsSnapshot = CombatStatsSnapshot.new()
var ranged_runtime: RangedWeaponRuntime = RangedWeaponRuntime.new()

var mobility_mult: float:
	get:
		return stats.mobility_mult
	set(v):
		stats.mobility_mult = v

var damage_reduction: float:
	get:
		return stats.damage_reduction
	set(v):
		stats.damage_reduction = v

var spread_mult: float:
	get:
		return stats.spread_mult
	set(v):
		stats.spread_mult = v

var noise_mult: float:
	get:
		return stats.noise_mult
	set(v):
		stats.noise_mult = v

var melee_speed_mult: float:
	get:
		return stats.melee_speed_mult
	set(v):
		stats.melee_speed_mult = v

var eff_noise_radius: float:
	get:
		return ranged_runtime.effective_noise_radius
	set(v):
		ranged_runtime.effective_noise_radius = maxf(1.0, v)

var eff_max_range: float:
	get:
		return ranged_runtime.effective_max_range
	set(v):
		ranged_runtime.effective_max_range = maxf(5.0, v)

var mag_ammo: int:
	get:
		return ranged_runtime.current_ammo
	set(v):
		ranged_runtime.current_ammo = maxi(0, v)

var is_reloading: bool:
	get:
		return ranged_runtime.is_reloading
	set(v):
		ranged_runtime.is_reloading = v

var reserve_ammo: int = 40
var medkits: int = 1

var melee_cooldown: float = 0.0
var medkit_cooldown: float = 0.0
var melee_anim_timer: float = 0.0

var weapon_meshes: Dictionary = {}
var built_ranged_id: StringName = &""
var built_melee_id: StringName = &""
var _has_synced_ranged_mag: bool = false


func _init() -> void:
	ranged_runtime.current_ammo = 12


func load_catalogs() -> void:
	ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	melee_catalog = GameDataCatalog.load_melee_weapon_map()


func tick_timers(_char_id: StringName, delta: float) -> float:
	melee_cooldown = maxf(0.0, melee_cooldown - delta)
	medkit_cooldown = maxf(0.0, medkit_cooldown - delta)
	var swing_t: float = 0.0
	if melee_anim_timer > 0.0:
		melee_anim_timer = maxf(0.0, melee_anim_timer - delta)
		swing_t = melee_anim_timer / 0.18

	var cat_idx: int = get_ranged_category()
	var eff_reload_mult: float = stats.get_reload_speed_mult(cat_idx)
	if ranged_data != null:
		ranged_runtime.step_with_reserve(
			delta, eff_reload_mult, ranged_runtime.effective_magazine_size, stats.get_resolved_post_reload_shots()
		)

	return swing_t


func try_auto_medkit(char_id: StringName, current_hp: float, max_hp: float, config: CompanionAiConfigData) -> void:
	if current_hp < max_hp * config.auto_medkit_hp_ratio and medkits > 0 and medkit_cooldown <= 0.0:
		medkit_cooldown = stats.get_scaled_heal_interval(config.auto_medkit_cooldown)
		EventBus.medkit_use_requested.emit(char_id)


func try_start_reload() -> bool:
	if ranged_data == null or ranged_runtime.current_ammo >= ranged_runtime.effective_magazine_size:
		return false
	return ranged_runtime.start_reload(-1)


func get_melee_range() -> float:
	return melee_data.attack_range if melee_data != null else 2.1


func get_ranged_category() -> int:
	return ranged_data.category if ranged_data != null else RangedWeaponData.WeaponCategory.ASSAULT_RIFLE


func is_quiet_weapon(noise_threshold: float = 15.0) -> bool:
	if ranged_data == null:
		return false
	return ranged_data.is_silent or ranged_runtime.is_quiet(stats.noise_mult, noise_threshold)


func perform_melee(char_id: StringName, attacker_pos: Vector3, target: Node3D, dir: Vector3, rng: RandomNumberGenerator) -> void:
	if melee_data == null or melee_cooldown > 0.0 or not target.has_meta(EntityTags.META_ENTITY_ID):
		return
	melee_cooldown = MeleeCombatUtils.compute_swing_cooldown(melee_data.cooldown, stats.melee_speed_mult, 0.15)
	melee_anim_timer = 0.18
	var target_id: StringName = target.get_meta(EntityTags.META_ENTITY_ID)
	var outcomes: Dictionary = MeleeCombatUtils.roll_special_outcomes(
		melee_data.dismember_chance,
		melee_data.knockdown_chance,
		melee_data.instant_kill_chance,
		stats.dismember_bonus,
		stats.knockdown_bonus,
		stats.instant_kill_bonus,
		rng
	)
	var dmg: float = melee_data.damage * stats.melee_damage_mult
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	EventBus.melee_attack_performed.emit(char_id, attacker_pos + Vector3(0.0, 1.0, 0.0), dir, melee_data.weapon_id)
	EventBus.melee_outcome_triggered.emit(
		target_id,
		bool(outcomes["dismembered"]),
		bool(outcomes["knocked_down"]),
		bool(outcomes["instant_kill"]),
		hit_pos,
		char_id
	)
	EventBus.damage_requested.emit(target_id, dmg, char_id, hit_pos, true, melee_data.weapon_id)
	EventBus.noise_emitted.emit(attacker_pos, 5.5 * stats.get_effective_noise_mult(), char_id, &"melee")


func perform_shot(
	char_id: StringName,
	shooter_pos: Vector3,
	muzzle_pos: Vector3,
	target: Node3D,
	space_state: PhysicsDirectSpaceState3D,
	exclude_rid: RID,
	rng: RandomNumberGenerator,
	is_stationary: bool = false
) -> bool:
	if ranged_data == null or not ranged_runtime.try_fire(true, true, 0.18, 0.5):
		return false

	EventBus.noise_emitted.emit(
		shooter_pos,
		ranged_runtime.effective_noise_radius * stats.get_effective_noise_mult(),
		char_id,
		&"gunshot"
	)

	var aim_pt: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0)
	var chest_pos: Vector3 = shooter_pos + Vector3(0.0, 1.25, 0.0)
	var raw_dir: Vector3 = (aim_pt - chest_pos).normalized()
	var fire_origin: Vector3 = muzzle_pos
	# En primeros frames al entrar en combate el brazo aún puede estar bajo: evita disparar al suelo
	if fire_origin.y < shooter_pos.y + 0.75 or (fire_origin - chest_pos).dot(raw_dir) <= 0.05:
		fire_origin = chest_pos + raw_dir * 0.45

	var cat: int = int(ranged_data.category)
	var dir: Vector3 = (aim_pt - fire_origin).normalized()
	var spread_rad: float = ranged_runtime.get_spread_rad(stats.get_spread_mult(cat), 0.03, is_stationary)
	var extra_ranged_bonus: float = 0.0
	if stats.post_reload_damage_mult > 0.0 and ranged_runtime.consume_post_reload_empower():
		extra_ranged_bonus += stats.post_reload_damage_mult
	if stats.low_mag_damage_mult > 0.0 and ranged_runtime.is_low_mag_before_fired():
		extra_ranged_bonus += stats.low_mag_damage_mult
	var dmg: float = ranged_runtime.effective_damage * stats.get_ranged_damage_mult(cat, is_stationary) * (1.0 + extra_ranged_bonus) * COMPANION_RANGED_DAMAGE_SCALE
	var max_range: float = ranged_runtime.effective_max_range
	var pellet_count: int = maxi(1, ranged_data.pellets + stats.get_pellets_bonus(cat))
	var pierce_count: int = stats.get_pierce_count(cat)
	var exclude_rids: Array[RID] = [exclude_rid]

	if ranged_data.uses_projectile:
		var bolt_dir: Vector3 = CombatBallisticsUtils.compute_gravity_compensated_direction(fire_origin, aim_pt)
		bolt_dir = CombatBallisticsUtils.add_spread_jitter(bolt_dir, spread_rad, 0.8, 0.003, 0.5, rng)
		EventBus.shot_fired.emit(
			char_id,
			fire_origin,
			bolt_dir,
			ranged_data.weapon_id,
			max_range,
			dmg,
			1 + pierce_count
		)
		EventBus.projectile_spawn_requested.emit(
			char_id,
			fire_origin,
			bolt_dir,
			ranged_data.weapon_id,
			dmg,
			max_range,
			exclude_rids
		)
		return true

	EventBus.shot_fired.emit(
		char_id,
		fire_origin,
		dir,
		ranged_data.weapon_id,
		max_range,
		dmg,
		1 + pierce_count
	)

	for _p: int in pellet_count:
		var spread_dir: Vector3 = CombatBallisticsUtils.add_spread_jitter(dir, spread_rad, 1.4, 0.008, 0.5, rng)
		var ray_res: Dictionary = CombatBallisticsUtils.resolve_hitscan_ray(
			space_state,
			fire_origin,
			spread_dir,
			max_range,
			exclude_rids,
			char_id,
			ranged_data.weapon_id,
			dmg,
			true,
			pierce_count,
			stats.close_range_damage_mult,
			stats.point_blank_damage_mult
		)
		var hit_any: bool = bool(ray_res["hit_any"])
		var impact_pos: Vector3 = ray_res["impact_pos"] as Vector3
		var visual_end: Vector3 = impact_pos if hit_any else (fire_origin + spread_dir * minf(max_range, 48.0))
		EventBus.shot_visual_requested.emit(char_id, fire_origin, visual_end, hit_any, ranged_data.weapon_id, true)
	return true


func apply_stats(eff_stats: Dictionary, current_hp: float, max_hp: float) -> Dictionary:
	if eff_stats.is_empty():
		return {"current_hp": current_hp, "max_hp": max_hp}
	stats.apply(eff_stats)
	_sync_ranged_character_multipliers()
	return CombatStatsSnapshot.apply_max_hp_delta(
		float(eff_stats.get("max_hp", max_hp)), current_hp, max_hp
	)


func _sync_ranged_character_multipliers() -> void:
	if ranged_data == null:
		return
	var cat: int = int(ranged_data.category)
	ranged_runtime.apply_character_multipliers(
		stats.get_fire_rate_mult(cat),
		stats.get_magazine_size_mult(cat),
		stats.get_max_range_mult(cat)
	)


func apply_loadout(loadout: Dictionary, rig: Dictionary) -> bool:
	if loadout.is_empty():
		return false
	medkits = LoadoutSnapshotUtils.resolve_total_medicines(loadout, medkits)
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

	var weapon_changed: bool = (next_ranged_id != prev_ranged_id)
	if weapon_changed:
		ranged_runtime.cancel_reload()
		_has_synced_ranged_mag = false

	var sel: Dictionary = LoadoutSnapshotUtils.resolve_active_ranged_selection(
		loadout, ranged_data.weapon_id if ranged_data != null else &""
	)
	var list_idx: int = int(sel["list_idx"])
	var next_mods: Dictionary = sel["mods"] as Dictionary
	var mods_changed: bool = (next_mods != active_mods)
	active_mods = next_mods

	if ranged_data != null:
		if weapon_changed or not _has_synced_ranged_mag:
			ranged_runtime.configure(
				ranged_data.to_runtime_base_stats(),
				sel["effective_stats"] as Dictionary,
				false
			)
			_sync_ranged_character_multipliers()
			var loaded_mag: int = LoadoutSnapshotUtils.resolve_slot_mag_ammo(
				loadout, list_idx, ranged_data.weapon_id, ranged_runtime.effective_magazine_size
			)
			ranged_runtime.current_ammo = clampi(loaded_mag, 0, ranged_runtime.effective_magazine_size)
			_has_synced_ranged_mag = true
		else:
			ranged_runtime.apply_effective_stats(sel["effective_stats"] as Dictionary)
			_sync_ranged_character_multipliers()
		var res_map: Dictionary = LoadoutSnapshotUtils.resolve_reserve_map(loadout)
		reserve_ammo = int(res_map.get(ranged_data.weapon_id, reserve_ammo))
	else:
		_has_synced_ranged_mag = false
		ranged_runtime.cancel_reload()
		ranged_runtime.current_ammo = 0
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
