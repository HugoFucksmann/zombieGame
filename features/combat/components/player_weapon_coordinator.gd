class_name PlayerWeaponCoordinator
extends RefCounted

## Coordinador de armas y acciones de combate del jugador en escena (`features/combat/components/`).
## Encapsula cambio/ciclo de armas, recarga con reserva, apuntado, disparo a distancia,
## golpe cuerpo a cuerpo, consumo de botiquines y sincronización visual con PlayerVisualRig/CombatCameraRig.

const BASE_MEDKIT_COOLDOWN: float = 2.4

var is_aiming: bool = false

var _body: CharacterBody3D
var _arsenal: PlayerArsenalLogic
var _mods: CombatStatsSnapshot
var _stamina: StaminaLogic
var _health_component: HealthComponent
var _camera_rig: CombatCameraRig
var _visual_rig: PlayerVisualRig
var _locomotion: PlayerLocomotionLogic

var _melee_shape: SphereShape3D = SphereShape3D.new()
var _melee_anim_timer: float = 0.0
var _melee_attack_yaw: float = 0.0
var _no_ammo_hint_cooldown: float = 0.0
var _medkit_cooldown: float = 0.0


func setup(
	p_body: CharacterBody3D,
	p_arsenal: PlayerArsenalLogic,
	p_mods: CombatStatsSnapshot,
	p_stamina: StaminaLogic,
	p_health_component: HealthComponent,
	p_camera_rig: CombatCameraRig,
	p_visual_rig: PlayerVisualRig,
	p_locomotion: PlayerLocomotionLogic = null
) -> void:
	_body = p_body
	_arsenal = p_arsenal
	_mods = p_mods
	_stamina = p_stamina
	_health_component = p_health_component
	_camera_rig = p_camera_rig
	_visual_rig = p_visual_rig
	_locomotion = p_locomotion
	sync_melee_shape()
	rebuild_weapon_visuals()


func active_ranged() -> RangedWeaponLogic:
	return _arsenal.active_ranged() if _arsenal != null else null


func active_melee() -> MeleeWeaponLogic:
	return _arsenal.active_melee() if _arsenal != null else null


func is_reloading() -> bool:
	var w: RangedWeaponLogic = active_ranged()
	return w != null and w.is_reloading


func is_melee_swinging() -> bool:
	return _melee_anim_timer > 0.0


func get_melee_attack_yaw() -> float:
	return _melee_attack_yaw


func step_prepare_and_aim(frame: PlayerInputFrame, delta: float, entity_id: StringName) -> bool:
	if _no_ammo_hint_cooldown > 0.0:
		_no_ammo_hint_cooldown = maxf(0.0, _no_ammo_hint_cooldown - delta)
	if _medkit_cooldown > 0.0:
		_medkit_cooldown = maxf(0.0, _medkit_cooldown - delta)

	_handle_weapon_switch(frame, entity_id)
	if frame.use_medkit_pressed:
		_try_use_medkit(entity_id)

	var weapon: RangedWeaponLogic = active_ranged()
	var melee: MeleeWeaponLogic = active_melee()
	if melee != null:
		melee.step(delta)

	var was_reloading: bool = weapon.is_reloading if weapon != null else false
	var res_ammo: int = _arsenal.get_reserve(weapon.data.weapon_id) if weapon != null else 0
	if weapon != null:
		var cat_reload_mult: float = _mods.get_reload_speed_mult(int(weapon.data.category))
		var loaded: int = weapon.step_with_reserve(
			delta, cat_reload_mult, res_ammo, _mods.get_resolved_post_reload_shots()
		)
		if loaded >= 0:
			_arsenal.set_reserve(weapon.data.weapon_id, res_ammo - loaded)
			EventBus.character_ammo_sync.emit(
				entity_id, weapon.data.weapon_id, weapon.current_ammo, _arsenal.get_reserve(weapon.data.weapon_id)
			)

		if frame.reload_pressed:
			if res_ammo <= 0 and weapon.current_ammo < weapon.effective_magazine_size:
				_notify_no_ammo()
			else:
				weapon.start_reload(res_ammo)
	elif frame.reload_pressed and _no_ammo_hint_cooldown <= 0.0:
		_no_ammo_hint_cooldown = 1.5
		EventBus.system_notification.emit("Sin arma a distancia equipada")

	var wants_aim: bool = frame.aim and weapon != null and not weapon.is_reloading
	var aim_changed: bool = (wants_aim != is_aiming)
	if aim_changed:
		is_aiming = wants_aim
		if _camera_rig != null:
			_camera_rig.set_aiming(is_aiming)
		var w_id: StringName = weapon.data.weapon_id if weapon != null else &""
		var w_ret: int = weapon.data.reticle_type if weapon != null else 0
		EventBus.aim_state_changed.emit(entity_id, is_aiming, w_id, w_ret)

	var is_reloading_now: bool = weapon.is_reloading if weapon != null else false
	if aim_changed or is_reloading_now != was_reloading:
		sync_equipped_visuals()

	return is_reloading_now


func step_fire_or_melee(
	frame: PlayerInputFrame,
	entity_id: StringName,
	is_dodging: bool = false,
	is_stationary: bool = false
) -> void:
	var weapon: RangedWeaponLogic = active_ranged()
	var melee: MeleeWeaponLogic = active_melee()
	var reloading_now: bool = weapon != null and weapon.is_reloading
	var resolved: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(
		is_dodging,
		is_aiming,
		reloading_now,
		frame.aim,
		weapon != null,
		melee != null,
		frame.primary_pressed
	)
	if bool(resolved["cancel_reload"]) and weapon != null:
		weapon.cancel_reload()
		sync_equipped_visuals()

	match int(resolved["intent"]):
		PlayerActionRulesLogic.PrimaryIntent.RANGED:
			var res_ammo: int = _arsenal.get_reserve(weapon.data.weapon_id)
			if frame.primary_pressed and weapon.current_ammo <= 0:
				if res_ammo > 0:
					weapon.start_reload(res_ammo)
				else:
					_notify_no_ammo()
			elif weapon.try_fire(frame.primary_pressed, frame.primary_held):
				_execute_ranged_shot(weapon, entity_id, is_stationary)
		PlayerActionRulesLogic.PrimaryIntent.MELEE:
			_execute_melee_attack(melee, entity_id)


func step_swing_t(delta: float) -> float:
	if _melee_anim_timer <= 0.0:
		return 0.0
	_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)
	return _melee_anim_timer / 0.18


func apply_loadout(loadout: Dictionary, entity_id: StringName) -> void:
	var result: Dictionary = _arsenal.apply_loadout(loadout, entity_id)
	var rig_rebuilt: bool = false
	if _visual_rig != null:
		var has_tint: bool = loadout.has("tint_color") and loadout["tint_color"] is Color
		var tint_col: Color = (loadout["tint_color"] as Color) if has_tint else GameDataCatalog.DEFAULT_SURVIVOR_TINT
		if loadout.has("skin_id"):
			var sid := StringName(str(loadout["skin_id"]))
			if not has_tint:
				tint_col = GameDataCatalog.get_skin_tint(sid)
			rig_rebuilt = _visual_rig.configure_model(GameDataCatalog.get_skin_model_path(sid), tint_col)
		elif has_tint:
			_visual_rig.apply_tint(tint_col)
	if (bool(result["armor_changed"]) or rig_rebuilt) and _visual_rig != null:
		_visual_rig.apply_armor(_arsenal.equipped_armor_ids)
	sync_melee_shape()
	if bool(result["refresh_weapons"]) or rig_rebuilt:
		var aw: RangedWeaponLogic = active_ranged()
		if aw != null:
			aw.cancel_reload()
			if _camera_rig != null:
				_camera_rig.set_weapon_profile(aw.data, aw.effective_aim_fov)
		else:
			if is_aiming:
				is_aiming = false
				if _camera_rig != null:
					_camera_rig.set_aiming(false)
				EventBus.aim_state_changed.emit(entity_id, false, &"", 0)
			if _camera_rig != null:
				_camera_rig.set_weapon_profile(null)
		rebuild_weapon_visuals()


func on_character_switched(previous_entity_id: StringName = &"") -> void:
	_medkit_cooldown = 0.0
	_clear_active_combat_state(previous_entity_id)


func clear_aiming_for_death(dead_entity_id: StringName) -> void:
	var was_aiming: bool = is_aiming
	is_aiming = false
	var cur_w: RangedWeaponLogic = active_ranged()
	if cur_w != null:
		cur_w.cancel_reload()
	if _camera_rig != null:
		_camera_rig.set_aiming(false)
	sync_equipped_visuals()
	if was_aiming and dead_entity_id != &"":
		EventBus.aim_state_changed.emit(dead_entity_id, false, &"", 0)


func reset(previous_entity_id: StringName = &"") -> void:
	_melee_anim_timer = 0.0
	_no_ammo_hint_cooldown = 0.0
	_medkit_cooldown = 0.0
	_clear_active_combat_state(previous_entity_id)


func _clear_active_combat_state(previous_entity_id: StringName = &"") -> void:
	var was_aiming: bool = is_aiming
	var cur_w: RangedWeaponLogic = active_ranged()
	if cur_w != null:
		cur_w.cancel_reload()
	_arsenal.invalidate_loadout()
	is_aiming = false
	if _camera_rig != null:
		_camera_rig.set_aiming(false)
	sync_equipped_visuals()
	if was_aiming and previous_entity_id != &"":
		EventBus.aim_state_changed.emit(previous_entity_id, false, &"", 0)


func sync_melee_shape() -> void:
	var m: MeleeWeaponLogic = active_melee()
	if _melee_shape != null and m != null:
		_melee_shape.radius = m.data.attack_range


func rebuild_weapon_visuals() -> void:
	if _visual_rig == null:
		return
	var w: RangedWeaponLogic = active_ranged()
	var m: MeleeWeaponLogic = active_melee()
	_visual_rig.rebuild_weapons(
		w.data.weapon_id if w != null else &"",
		m.data.weapon_id if m != null else &"combat_knife",
		_arsenal.get_active_mods(),
		is_holding_ranged()
	)


func sync_equipped_visuals() -> void:
	if _visual_rig != null:
		_visual_rig.sync_weapon_visibility(is_holding_ranged())


func is_holding_ranged() -> bool:
	var w: RangedWeaponLogic = active_ranged()
	return w != null and (is_aiming or w.is_reloading)


func current_weapon_stance() -> String:
	var w: RangedWeaponLogic = active_ranged()
	var r_id: StringName = w.data.weapon_id if (w != null and w.data != null) else &""
	return HumanoidActorVisual3D.resolve_weapon_stance(is_holding_ranged(), r_id, active_melee() != null)


func _try_use_medkit(entity_id: StringName) -> void:
	if _medkit_cooldown > 0.0:
		EventBus.system_notification.emit("Curación en enfriamiento (%.1fs)" % _medkit_cooldown)
		return
	if _arsenal.medkits <= 0:
		EventBus.system_notification.emit("Sin medicinas en la mochila de este personaje")
		return
	var needs_heal: bool = _health_component.logic.current_hp < _health_component.logic.max_hp
	if not needs_heal:
		EventBus.system_notification.emit("Salud ya al máximo")
		return
	_medkit_cooldown = _mods.get_scaled_heal_interval(BASE_MEDKIT_COOLDOWN)
	EventBus.medkit_use_requested.emit(entity_id)


func _notify_no_ammo() -> void:
	var w: RangedWeaponLogic = active_ranged()
	if w == null:
		return
	if _no_ammo_hint_cooldown <= 0.0:
		_no_ammo_hint_cooldown = 1.5
		EventBus.system_notification.emit("Sin munición de reserva para %s" % w.data.display_name)


func _handle_weapon_switch(frame: PlayerInputFrame, entity_id: StringName) -> void:
	var changed: bool = false
	if frame.melee_cycle_pressed and _arsenal.cycle_melee():
		sync_melee_shape()
		changed = true

	if _arsenal.ranged_slots.is_empty():
		if frame.weapon_slot_requested >= 0 or frame.weapon_cycle_delta != 0:
			EventBus.system_notification.emit("Sin arma a distancia equipada")
	else:
		if frame.weapon_slot_requested >= _arsenal.ranged_slots.size():
			EventBus.system_notification.emit("No hay arma equipada en esa ranura")
		var new_index: int = _arsenal.resolve_ranged_switch(frame.weapon_slot_requested, frame.weapon_cycle_delta)
		if new_index != _arsenal.active_ranged_index:
			var prev_w: RangedWeaponLogic = active_ranged()
			if prev_w != null:
				prev_w.cancel_reload()
			_arsenal.active_ranged_index = new_index
			var active: RangedWeaponLogic = active_ranged()
			if _camera_rig != null:
				_camera_rig.set_weapon_profile(active.data, active.effective_aim_fov)
			if is_aiming:
				EventBus.aim_state_changed.emit(entity_id, true, active.data.weapon_id, active.data.reticle_type)
			changed = true

	if changed:
		rebuild_weapon_visuals()
		var r_w: RangedWeaponLogic = active_ranged()
		var m_w: MeleeWeaponLogic = active_melee()
		var r_id: StringName = r_w.data.weapon_id if r_w != null else &""
		var m_id: StringName = m_w.data.weapon_id if m_w != null else &""
		EventBus.character_weapons_sync.emit(entity_id, r_id, m_id, _arsenal.get_active_inventory_slot())


func _execute_melee_attack(melee: MeleeWeaponLogic, entity_id: StringName) -> void:
	if not melee.try_swing(_stamina, _mods.melee_speed_mult, _mods.melee_stamina_cost_mult):
		return

	_melee_anim_timer = 0.18
	var atk_forward: Vector3 = _camera_rig.get_forward_flat() if _camera_rig != null else _visual_rig.get_forward_dir()
	if atk_forward.length_squared() <= 0.0001:
		atk_forward = _visual_rig.get_forward_dir()
	_melee_attack_yaw = atan2(-atk_forward.x, -atk_forward.z)
	if _visual_rig != null:
		_visual_rig.set_yaw(_melee_attack_yaw)
	var atk_origin: Vector3 = _body.global_position + Vector3(0.0, 1.0, 0.0)

	MeleeSlashVfx.spawn(_body.get_tree().current_scene, _body.global_position, _melee_attack_yaw, melee.data.attack_range)
	EventBus.melee_attack_performed.emit(entity_id, atk_origin, atk_forward, melee.data.weapon_id)
	EventBus.noise_emitted.emit(_body.global_position, 5.5 * _mods.noise_mult, entity_id, &"melee")

	var extra_melee_mult: float = 1.0
	if _locomotion != null and _mods.post_dodge_damage_mult > 0.0 and _locomotion.consume_post_dodge_empower():
		extra_melee_mult += _mods.post_dodge_damage_mult

	PlayerMeleeStrike.resolve_hits(_body, melee, _melee_shape, entity_id, atk_forward, atk_origin, _mods, extra_melee_mult)


func _execute_ranged_shot(weapon: RangedWeaponLogic, entity_id: StringName, is_stationary: bool = false) -> void:
	var recoil_kick: float = weapon.get_effective_recoil_kick(_mods.recoil_mult, is_stationary)
	if _camera_rig != null:
		_camera_rig.add_recoil(recoil_kick)
	if _visual_rig != null:
		_visual_rig.trigger_shot_recoil(clampf(recoil_kick * 0.45, 0.4, 1.8))
	EventBus.noise_emitted.emit(_body.global_position, weapon.effective_noise_radius * _mods.noise_mult, entity_id, &"gunshot")
	EventBus.character_ammo_sync.emit(
		entity_id, weapon.data.weapon_id, weapon.current_ammo, _arsenal.get_reserve(weapon.data.weapon_id)
	)

	var extra_ranged_bonus: float = 0.0
	if _mods.post_reload_damage_mult > 0.0 and weapon.consume_post_reload_empower():
		extra_ranged_bonus += _mods.post_reload_damage_mult
	if _locomotion != null and _mods.post_dodge_damage_mult > 0.0 and _locomotion.consume_post_dodge_empower():
		extra_ranged_bonus += _mods.post_dodge_damage_mult
	if _mods.low_mag_damage_mult > 0.0 and weapon.is_low_mag_before_fired():
		extra_ranged_bonus += _mods.low_mag_damage_mult

	PlayerRangedShot.fire(
		_body, _camera_rig, _visual_rig.get_muzzle_marker(), _visual_rig.get_forward_dir(),
		weapon, entity_id, _mods, is_stationary, 1.0 + extra_ranged_bonus
	)
