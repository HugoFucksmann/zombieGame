class_name PlayerCombatController
extends CharacterBody3D

## Controlador coordinador del superviviente activo en escena:
## - Delega locomoción/sigilo/ruido a PlayerLocomotionLogic, estado multimiembro a
##   PlayerRosterStateLogic, armamento a PlayerArsenalLogic, HUD a PlayerHudEmitterLogic
##   y serialización a PlayerCombatSaveLogic.
## - Orquesta entrada de combate, disparo/melee, PlayerVisualRig, CombatCameraRig y EventBus.

@export var ranged_weapons: Array[RangedWeaponData] = []
@export var melee_weapons: Array[MeleeWeaponData] = []
@export var base_walk_speed: float = 5.2
@export var base_sprint_speed: float = 8.0
@export var base_aim_walk_speed: float = 3.2
@export var base_crouch_speed: float = 2.8
@export var acceleration: float = 16.0
@export var gravity_strength: float = 24.0

var entity_id: StringName = &"player_00001"
var health_component: HealthComponent
var stamina: StaminaLogic = StaminaLogic.new(100.0)
var dodge: DodgeLogic = DodgeLogic.new()
var _arsenal: PlayerArsenalLogic = PlayerArsenalLogic.new()
var _mods: PlayerCombatStatsLogic = PlayerCombatStatsLogic.new()
var _locomotion: PlayerLocomotionLogic = PlayerLocomotionLogic.new()
var _roster_state: PlayerRosterStateLogic = PlayerRosterStateLogic.new()
var _hud_emitter: PlayerHudEmitterLogic = PlayerHudEmitterLogic.new()

var _camera_rig: CombatCameraRig
var _visual_rig: PlayerVisualRig

var _is_aiming: bool = false
var is_crouching: bool = false
## Expuesto para consumidores externos (p. ej. selección de objetivos de zombis).
var is_dead: bool:
	get:
		return health_component != null and health_component.logic.is_dead
var flashlight_on: bool = true
var stealth_visibility_mult: float = 1.0
var aim_forward_dir: Vector3 = Vector3.FORWARD
var _melee_anim_timer: float = 0.0
var _capsule_col: CollisionShape3D
var _capsule_shape: CapsuleShape3D
var _no_ammo_hint_cooldown: float = 0.0
var _melee_shape: SphereShape3D
var _last_flat_speed: float = 0.0
var _last_sprinting: bool = false


func _ready() -> void:
	add_to_group(EntityTags.GROUP_PLAYER)
	collision_layer = 2
	collision_mask = 1 | 4

	_load_default_weapons()

	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	health_component.entity_id = entity_id
	health_component.max_hp = 100.0
	health_component.entity_type = EntityTags.TYPE_PLAYER
	add_child(health_component)
	health_component.health_changed.connect(_on_health_changed)

	_build_visuals_and_collision()

	_camera_rig = CombatCameraRig.new()
	_camera_rig.name = "CombatCameraRig"
	add_child(_camera_rig)
	var init_weapon: RangedWeaponLogic = _active_weapon()
	_camera_rig.set_weapon_profile(init_weapon.data if init_weapon != null else null)

	_melee_shape = SphereShape3D.new()
	_sync_melee_shape()

	EventBus.character_switched.connect(_on_character_switched)
	EventBus.character_effective_stats_updated.connect(_on_character_stats_updated)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_healed.connect(_on_character_healed)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.world_state_reset.connect(_on_world_state_reset)

	_sync_equipped_visuals()
	_emit_hud_snapshot()


func _load_default_weapons() -> void:
	if melee_weapons.is_empty():
		melee_weapons = GameDataCatalog.load_melee_weapons()
	if ranged_weapons.is_empty():
		ranged_weapons = GameDataCatalog.load_ranged_weapons()
	_arsenal.setup(ranged_weapons, melee_weapons)


func _build_visuals_and_collision() -> void:
	_capsule_col = CollisionShape3D.new()
	_capsule_shape = CapsuleShape3D.new()
	_capsule_shape.radius = 0.36
	_capsule_shape.height = PlayerLocomotionLogic.STAND_CAPSULE_HEIGHT
	_capsule_col.shape = _capsule_shape
	_capsule_col.position = Vector3(0.0, PlayerLocomotionLogic.STAND_CAPSULE_HEIGHT * 0.5, 0.0)
	add_child(_capsule_col)

	_visual_rig = PlayerVisualRig.new()
	_visual_rig.name = "VisualRoot"
	add_child(_visual_rig)
	_rebuild_weapon_visuals()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_camera_rig.add_look_input(motion.relative)


func _physics_process(delta: float) -> void:
	if health_component != null and health_component.logic.is_dead:
		return
	var allow_combat: bool = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var frame: PlayerInputFrame = InputActions.read_local_frame(_camera_rig.yaw, _camera_rig.pitch, allow_combat)
	apply_input_frame(frame, delta)


func apply_input_frame(frame: PlayerInputFrame, delta: float) -> void:
	if health_component != null and health_component.logic.is_dead:
		return
	if _no_ammo_hint_cooldown > 0.0:
		_no_ammo_hint_cooldown = maxf(0.0, _no_ammo_hint_cooldown - delta)
	dodge.step(delta)
	health_component.logic.invulnerable = dodge.is_evading_damage()

	_handle_weapon_switch(frame)
	if frame.use_medkit_pressed:
		_try_use_medkit()

	var is_reloading_now: bool = _step_weapons_and_aim(frame, delta)
	var move_res: Dictionary = _step_movement_and_noise(frame, delta)
	_step_visual_rig(
		frame,
		delta,
		move_res["wish_dir"] as Vector3,
		bool(move_res["can_sprint"]),
		is_reloading_now
	)
	_emit_hud_snapshot(delta)


func _step_weapons_and_aim(frame: PlayerInputFrame, delta: float) -> bool:
	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	if melee != null:
		melee.step(delta)

	var was_reloading: bool = weapon.is_reloading if weapon != null else false
	var res_ammo: int = _arsenal.get_reserve(weapon.data.weapon_id) if weapon != null else 0
	if weapon != null:
		var cat_reload_mult: float = _mods.get_reload_speed_mult(int(weapon.data.category))
		var loaded: int = weapon.step_with_reserve(delta, cat_reload_mult, res_ammo)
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
	var aim_changed: bool = (wants_aim != _is_aiming)
	if aim_changed:
		_is_aiming = wants_aim
		_camera_rig.set_aiming(_is_aiming)
		var w_id: StringName = weapon.data.weapon_id if weapon != null else &""
		var w_ret: int = weapon.data.reticle_type if weapon != null else 0
		EventBus.aim_state_changed.emit(entity_id, _is_aiming, w_id, w_ret)

	var is_reloading_now: bool = weapon.is_reloading if weapon != null else false
	if aim_changed or is_reloading_now != was_reloading:
		_sync_equipped_visuals()

	if frame.crouch_pressed:
		is_crouching = not is_crouching
	if frame.flashlight_pressed:
		flashlight_on = not flashlight_on

	_camera_rig.update_rig(delta, is_crouching, _last_flat_speed, _last_sprinting)

	if _is_aiming and weapon != null:
		if frame.primary_pressed and weapon.current_ammo <= 0 and not weapon.is_reloading:
			if res_ammo > 0:
				weapon.start_reload(res_ammo)
			else:
				_notify_no_ammo()
		elif weapon.try_fire(frame.primary_pressed, frame.primary_held):
			_execute_ranged_shot(weapon)
	elif frame.primary_pressed and melee != null:
		_execute_melee_attack(melee)

	return is_reloading_now


func _step_movement_and_noise(frame: PlayerInputFrame, delta: float) -> Dictionary:
	var cam_fwd: Vector3 = _camera_rig.get_forward_flat()
	aim_forward_dir = cam_fwd
	var wish_dir: Vector3 = PlayerLocomotionLogic.compute_wish_dir(
		cam_fwd, _camera_rig.get_right_flat(), frame.move_axes
	)

	if frame.dodge_pressed:
		if dodge.try_start_dodge(wish_dir, _visual_rig.get_forward_dir(), _mods.dodge_cooldown):
			is_crouching = false
			EventBus.dodge_performed.emit(entity_id, dodge.dodge_direction)
			health_component.logic.invulnerable = true

	if frame.sprint and not _is_aiming and not dodge.is_dodging() and wish_dir.length_squared() > 0.01:
		is_crouching = false

	var trying_sprint: bool = frame.sprint and not _is_aiming and not is_crouching and not dodge.is_dodging() and wish_dir.length_squared() > 0.01
	var can_sprint: bool = stamina.step(delta, trying_sprint)

	if _capsule_shape != null and _capsule_col != null:
		var target_h: float = PlayerLocomotionLogic.CROUCH_CAPSULE_HEIGHT if is_crouching else PlayerLocomotionLogic.STAND_CAPSULE_HEIGHT
		_capsule_shape.height = MathUtils.damp_float(_capsule_shape.height, target_h, 12.0, delta)
		_capsule_col.position.y = _capsule_shape.height * 0.5

	if dodge.is_dodging():
		velocity.x = dodge.dodge_direction.x * dodge.dodge_speed
		velocity.z = dodge.dodge_direction.z * dodge.dodge_speed
	else:
		var target_vel: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
			wish_dir,
			is_crouching,
			_is_aiming,
			can_sprint,
			base_walk_speed,
			base_crouch_speed,
			base_aim_walk_speed,
			base_sprint_speed,
			_mods.mobility_mult
		)
		velocity.x = MathUtils.damp_float(velocity.x, target_vel.x, acceleration, delta)
		velocity.z = MathUtils.damp_float(velocity.z, target_vel.z, acceleration, delta)

	if not is_on_floor():
		velocity.y -= gravity_strength * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	_last_flat_speed = flat_spd
	_last_sprinting = can_sprint

	var noise_radius: float = _locomotion.step_footstep_noise(
		delta, can_sprint, flat_spd, dodge.is_dodging(), is_crouching, _mods.noise_mult
	)
	if noise_radius > 0.0:
		EventBus.noise_emitted.emit(global_position, noise_radius, entity_id, &"footstep")

	stealth_visibility_mult = PlayerLocomotionLogic.compute_stealth_visibility(
		is_crouching, can_sprint, flashlight_on
	)
	return {"wish_dir": wish_dir, "can_sprint": can_sprint}


func _step_visual_rig(
	frame: PlayerInputFrame,
	delta: float,
	wish_dir: Vector3,
	can_sprint: bool,
	is_reloading_now: bool
) -> void:
	if _is_aiming:
		_visual_rig.damp_yaw(frame.look_yaw, 18.0, delta)
	elif wish_dir.length_squared() > 0.02:
		var move_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
		_visual_rig.damp_yaw(move_yaw, 12.0, delta)

	var swing_t: float = 0.0
	if _melee_anim_timer > 0.0:
		_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)
		swing_t = _melee_anim_timer / 0.18

	_visual_rig.step_motion(
		delta,
		Vector3(velocity.x, 0.0, velocity.z),
		_is_aiming,
		is_crouching,
		can_sprint,
		dodge.is_dodging(),
		is_reloading_now,
		swing_t,
		_current_weapon_stance()
	)
	_visual_rig.update_flashlight(
		flashlight_on,
		_is_aiming,
		_arsenal.active_slot_has_mod(&"mod_laser_light")
	)


func _try_use_medkit() -> void:
	if _arsenal.medkits <= 0:
		EventBus.system_notification.emit("Sin medicinas en la mochila de este personaje")
		return
	var needs_heal: bool = health_component.logic.current_hp < health_component.logic.max_hp
	if not needs_heal and _mods.field_medic_aura_radius <= 0.0:
		EventBus.system_notification.emit("Salud ya al máximo")
		return
	EventBus.medkit_use_requested.emit(entity_id, _mods.field_medic_aura_radius)


func _notify_no_ammo() -> void:
	var w: RangedWeaponLogic = _active_weapon()
	if w == null:
		return
	if _no_ammo_hint_cooldown <= 0.0:
		_no_ammo_hint_cooldown = 1.5
		EventBus.system_notification.emit("Sin munición de reserva para %s" % w.data.display_name)


func _handle_weapon_switch(frame: PlayerInputFrame) -> void:
	var changed: bool = false
	if frame.melee_cycle_pressed and _arsenal.cycle_melee():
		_sync_melee_shape()
		changed = true

	if _arsenal.ranged_slots.is_empty():
		if frame.weapon_slot_requested >= 0 or frame.weapon_cycle_delta != 0:
			EventBus.system_notification.emit("Sin arma a distancia equipada")
	else:
		if frame.weapon_slot_requested >= _arsenal.ranged_slots.size():
			EventBus.system_notification.emit("Esta clase solo usa sus armas permitidas + pistola")
		var new_index: int = _arsenal.resolve_ranged_switch(frame.weapon_slot_requested, frame.weapon_cycle_delta)
		if new_index != _arsenal.active_ranged_index:
			var prev_w: RangedWeaponLogic = _active_weapon()
			if prev_w != null:
				prev_w.cancel_reload()
			_arsenal.active_ranged_index = new_index
			var active: RangedWeaponLogic = _active_weapon()
			_camera_rig.set_weapon_profile(active.data)
			if _is_aiming:
				EventBus.aim_state_changed.emit(entity_id, true, active.data.weapon_id, active.data.reticle_type)
			changed = true

	if changed:
		_rebuild_weapon_visuals()
		var r_w: RangedWeaponLogic = _active_weapon()
		var m_w: MeleeWeaponLogic = _active_melee()
		var r_id: StringName = r_w.data.weapon_id if r_w != null else &""
		var m_id: StringName = m_w.data.weapon_id if m_w != null else &""
		EventBus.character_weapons_sync.emit(entity_id, r_id, m_id, _arsenal.get_active_inventory_slot())


func _execute_melee_attack(melee: MeleeWeaponLogic) -> void:
	if not melee.try_swing(stamina, _mods.melee_speed_mult, _mods.melee_stamina_cost_mult):
		return

	_melee_anim_timer = 0.18
	var atk_forward: Vector3 = _visual_rig.get_forward_dir()
	var atk_origin: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)

	MeleeSlashVfx.spawn(get_tree().current_scene, global_position, _visual_rig.get_yaw(), melee.data.attack_range)
	EventBus.melee_attack_performed.emit(entity_id, atk_origin, atk_forward, melee.data.weapon_id)
	EventBus.noise_emitted.emit(global_position, 5.5 * _mods.noise_mult, entity_id, &"melee")

	PlayerMeleeStrike.resolve_hits(self, melee, _melee_shape, entity_id, atk_forward, atk_origin, _mods)


func _execute_ranged_shot(weapon: RangedWeaponLogic) -> void:
	_camera_rig.add_recoil(weapon.effective_recoil_kick * _mods.recoil_mult)
	_visual_rig.trigger_shot_recoil(clampf(weapon.effective_recoil_kick * 0.45, 0.4, 1.8))
	EventBus.noise_emitted.emit(global_position, weapon.effective_noise_radius * _mods.noise_mult, entity_id, &"gunshot")
	EventBus.character_ammo_sync.emit(
		entity_id, weapon.data.weapon_id, weapon.current_ammo, _arsenal.get_reserve(weapon.data.weapon_id)
	)

	PlayerRangedShot.fire(
		self, _camera_rig, _visual_rig.get_muzzle_marker(), _visual_rig.get_forward_dir(), weapon, entity_id, _mods
	)


func _on_health_changed(current_hp: float, p_max_hp: float) -> void:
	if current_hp < _roster_state.prev_hp - 0.5 and _visual_rig != null:
		_visual_rig.trigger_stagger(1.0)
	_roster_state.prev_hp = current_hp
	EventBus.character_vitals_updated.emit(entity_id, current_hp, p_max_hp)


func _on_character_vitals_updated(char_id: StringName, current_hp: float, _max_hp: float) -> void:
	_roster_state.record_vitals_if_inactive(entity_id, char_id, current_hp)


func _on_character_healed(target_id: StringName, heal_amount: float, _aura_radius: float) -> void:
	if target_id == entity_id and not health_component.logic.is_dead:
		health_component.logic.heal(heal_amount)


func _on_character_switched(new_active_id: StringName, previous_active_id: StringName) -> void:
	_roster_state.save_before_switch(previous_active_id, health_component.logic, stamina)

	entity_id = new_active_id
	var cur_w: RangedWeaponLogic = _active_weapon()
	if cur_w != null:
		cur_w.cancel_reload()
	_arsenal.invalidate_loadout()
	dodge.active_timer = 0.0
	velocity = Vector3.ZERO
	set_meta(EntityTags.META_ENTITY_ID, entity_id)
	health_component.entity_id = entity_id
	health_component.logic.is_dead = false
	health_component.logic.invulnerable = false
	_is_aiming = false
	is_crouching = false
	_camera_rig.set_aiming(false)
	_sync_equipped_visuals()

	if _roster_state.loadout_cache.has(entity_id):
		_apply_loadout(_roster_state.loadout_cache[entity_id])
	if _roster_state.stats_cache.has(entity_id):
		_on_character_stats_updated(entity_id, _roster_state.stats_cache[entity_id])
	else:
		health_component.logic.reset_full()
	_roster_state.prev_hp = health_component.logic.current_hp


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_roster_state.erase_member(dead_id)


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	_roster_state.loadout_cache[char_id] = loadout
	if char_id == entity_id:
		_apply_loadout(loadout)


func _apply_loadout(loadout: Dictionary) -> void:
	var result: Dictionary = _arsenal.apply_loadout(loadout, entity_id)
	if bool(result["armor_changed"]) and _visual_rig != null:
		_visual_rig.apply_armor(_arsenal.equipped_armor_ids)
	if loadout.has("tint_color") and loadout["tint_color"] is Color and _visual_rig != null:
		_visual_rig.apply_tint(loadout["tint_color"] as Color)
	_sync_melee_shape()
	if bool(result["refresh_weapons"]):
		var aw: RangedWeaponLogic = _active_weapon()
		if aw != null:
			aw.cancel_reload()
			_camera_rig.set_weapon_profile(aw.data)
		else:
			if _is_aiming:
				_is_aiming = false
				_camera_rig.set_aiming(false)
				EventBus.aim_state_changed.emit(entity_id, false, &"", 0)
			_camera_rig.set_weapon_profile(null)
		_rebuild_weapon_visuals()


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_roster_state.stats_cache[char_id] = stats
	if char_id != entity_id:
		return

	_roster_state.apply_effective_stats_for_active(
		char_id, stats, health_component.logic, stamina, _mods, dodge
	)
	EventBus.character_vitals_updated.emit(
		entity_id, health_component.logic.current_hp, health_component.logic.max_hp
	)
	if stats.has("tint_color") and _visual_rig != null:
		_visual_rig.apply_tint(stats["tint_color"] as Color)


func _rebuild_weapon_visuals() -> void:
	if _visual_rig == null:
		return
	var w: RangedWeaponLogic = _active_weapon()
	var m: MeleeWeaponLogic = _active_melee()
	_visual_rig.rebuild_weapons(
		w.data.weapon_id if w != null else &"",
		m.data.weapon_id if m != null else &"combat_knife",
		_arsenal.get_active_mods(),
		_is_holding_ranged()
	)


func _sync_melee_shape() -> void:
	var m: MeleeWeaponLogic = _active_melee()
	if _melee_shape != null and m != null:
		_melee_shape.radius = m.data.attack_range


func _is_holding_ranged() -> bool:
	var w: RangedWeaponLogic = _active_weapon()
	return w != null and (_is_aiming or w.is_reloading)


func _current_weapon_stance() -> String:
	if _is_holding_ranged():
		var w: RangedWeaponLogic = _active_weapon()
		if w != null and w.data != null:
			if w.data.weapon_id == &"pistol":
				return "pistol"
			if w.data.weapon_id == &"sniper":
				return "sniper"
		return "rifle"
	if _active_melee() != null:
		return "melee"
	return "unarmed"


func _sync_equipped_visuals() -> void:
	if _visual_rig != null:
		_visual_rig.sync_weapon_visibility(_is_holding_ranged())


func _active_weapon() -> RangedWeaponLogic:
	return _arsenal.active_ranged()


func _active_melee() -> MeleeWeaponLogic:
	return _arsenal.active_melee()


func _emit_hud_snapshot(delta: float = 0.0) -> void:
	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	var ammo_cnt: int = weapon.current_ammo if weapon != null else 0
	var max_ammo_cnt: int = weapon.effective_magazine_size if weapon != null else 0
	var res: int = _arsenal.get_reserve(weapon.data.weapon_id) if weapon != null else 0
	var reloading_now: bool = weapon.is_reloading if weapon != null else false
	var reticle_val: int = weapon.data.reticle_type if weapon != null else 0
	var ranged_name_val: String = weapon.data.display_name if weapon != null else ""
	var melee_name_val: String = melee.data.display_name if melee != null else ""

	var hud_key: Array = [
		entity_id,
		health_component.logic.current_hp,
		health_component.logic.max_hp,
		snappedf(stamina.current_stamina, 0.5),
		stamina.max_stamina,
		ammo_cnt,
		max_ammo_cnt,
		res,
		_arsenal.medkits,
		_arsenal.ranged_slots.size(),
		reloading_now,
		_is_aiming and weapon != null,
		reticle_val,
		ranged_name_val,
		melee_name_val,
	]
	var dodge_ready_ratio: float = PlayerLocomotionLogic.compute_dodge_ready_ratio(dodge)
	var stance_key: Array = [entity_id, is_crouching, flashlight_on, int(roundf(dodge_ready_ratio * 100.0))]

	var eval: Dictionary = _hud_emitter.evaluate_updates(hud_key, stance_key, delta)
	if bool(eval["emit_hud"]):
		EventBus.combat_hud_updated.emit(
			entity_id,
			health_component.logic.current_hp,
			health_component.logic.max_hp,
			stamina.current_stamina,
			stamina.max_stamina,
			ammo_cnt,
			max_ammo_cnt,
			res,
			_arsenal.medkits,
			_arsenal.ranged_slots.size(),
			reloading_now,
			_is_aiming and weapon != null,
			reticle_val,
			ranged_name_val,
			melee_name_val
		)
	if bool(eval["emit_stance"]):
		EventBus.player_stance_updated.emit(entity_id, is_crouching, flashlight_on, dodge_ready_ratio)


func _on_world_state_reset() -> void:
	var cur_w: RangedWeaponLogic = _active_weapon()
	if cur_w != null:
		cur_w.cancel_reload()
	_roster_state.reset()
	_locomotion.reset()
	_arsenal.invalidate_loadout()
	entity_id = &""
	set_meta(EntityTags.META_ENTITY_ID, &"")
	dodge.active_timer = 0.0
	dodge.cooldown_remaining = 0.0
	velocity = Vector3.ZERO
	_is_aiming = false
	is_crouching = false
	flashlight_on = true
	stealth_visibility_mult = 1.0
	_melee_anim_timer = 0.0
	_last_flat_speed = 0.0
	_last_sprinting = false
	_no_ammo_hint_cooldown = 0.0
	if _camera_rig != null:
		_camera_rig.set_aiming(false)
	if health_component != null:
		health_component.entity_id = &""
		health_component.logic.invulnerable = false
		health_component.logic.is_dead = false
	_sync_equipped_visuals()
	_hud_emitter.reset()


func export_state() -> Dictionary:
	return PlayerCombatSaveLogic.export_state(
		entity_id,
		global_position,
		_visual_rig.get_yaw() if _visual_rig != null else 0.0,
		_camera_rig.yaw if _camera_rig != null else 0.0,
		_camera_rig.pitch if _camera_rig != null else -0.18,
		is_crouching,
		flashlight_on,
		stamina,
		dodge,
		health_component.logic if health_component != null else null,
		_roster_state
	)


func import_state(data: Dictionary) -> void:
	if entity_id == &"":
		var saved_id := StringName(str(data.get("entity_id", "")))
		if saved_id != &"":
			entity_id = saved_id
			set_meta(EntityTags.META_ENTITY_ID, entity_id)
			if health_component != null:
				health_component.entity_id = entity_id

	var min_pitch: float = _camera_rig.min_pitch_deg if _camera_rig != null else -58.0
	var max_pitch: float = _camera_rig.max_pitch_deg if _camera_rig != null else 54.0
	var applied: Dictionary = PlayerCombatSaveLogic.apply_import_state(
		data,
		entity_id,
		min_pitch,
		max_pitch,
		stamina,
		dodge,
		health_component.logic if health_component != null else null,
		_roster_state
	)
	if bool(applied["has_position"]):
		global_position = applied["position"] as Vector3

	velocity = Vector3.ZERO
	_is_aiming = false
	is_crouching = bool(applied["is_crouching"])
	flashlight_on = bool(applied["flashlight_on"])

	if _visual_rig != null:
		_visual_rig.set_yaw(float(applied["body_yaw"]))
	if _camera_rig != null:
		_camera_rig.yaw = float(applied["camera_yaw"])
		_camera_rig.pitch = float(applied["camera_pitch"])
		_camera_rig.set_aiming(false)
		_camera_rig.update_rig(0.0, is_crouching, 0.0, false)

	if bool(applied["emit_vitals"]) and health_component != null:
		EventBus.character_vitals_updated.emit(
			entity_id, health_component.logic.current_hp, health_component.logic.max_hp
		)

	_sync_equipped_visuals()
	_hud_emitter.force_next_emit()
	_emit_hud_snapshot(0.0)
