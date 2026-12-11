class_name PlayerCombatController
extends CharacterBody3D

## Controlador coordinador del superviviente activo en escena:
## - Delega locomoción/sigilo/ruido a PlayerLocomotionLogic, estado multimiembro a
##   PlayerRosterStateLogic, armamento a PlayerWeaponCoordinator, HUD a PlayerHudEmitterLogic
##   y serialización a PlayerCombatSaveLogic.
## - Orquesta CharacterBody3D, PlayerVisualRig, CombatCameraRig y EventBus.

signal dodge_performed(entity_id: StringName, direction: Vector3)
signal stance_updated(entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float)
signal hud_updated(
	entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String,
	reload_progress: float,
	active_ranged_slot: int
)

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
var _mods: CombatStatsSnapshot = CombatStatsSnapshot.new()
var _locomotion: PlayerLocomotionLogic = PlayerLocomotionLogic.new()
var _roster_state: PlayerRosterStateLogic = PlayerRosterStateLogic.new()
var _hud_emitter: PlayerHudEmitterLogic = PlayerHudEmitterLogic.new()
var _weapons: PlayerWeaponCoordinator = PlayerWeaponCoordinator.new()
var _grab: PlayerGrabHandler = PlayerGrabHandler.new()

var _camera_rig: CombatCameraRig
var _visual_rig: PlayerVisualRig

var is_crouching: bool = false
## Expuesto para consumidores externos (p. ej. selección de objetivos de mutados).
# Contrato de actor (ver core/README.md): propiedades planas que otros módulos leen vía EntityTags.
var is_dead: bool:
	get:
		return health_component != null and health_component.logic.is_dead
var current_hp: float:
	get:
		return health_component.logic.current_hp if health_component != null else 0.0
var is_invulnerable: bool:
	get:
		return health_component != null and health_component.logic.invulnerable
var flashlight_on: bool = true
var stealth_visibility_mult: float = 1.0
var aim_forward_dir: Vector3 = Vector3.FORWARD
var _capsule_col: CollisionShape3D
var _capsule_shape: CapsuleShape3D
var _last_flat_speed: float = 0.0
var _last_sprinting: bool = false
var _queued_radial_cmds: Dictionary = {}
var _combat_suppress_until_ms: int = 0
var build_mode_active: bool = false
var _slow_factor: float = 1.0
var _slow_timer: float = 0.0
var _bound_events: Array[Array] = []
## Traversal: enlaces del mundo al alcance (escalera, izado, vault, caída) y cruce en curso (animado, sin física).
var _traversal: TraversalState = TraversalState.new()
var _traversal_registry: TraversalRegistry = TraversalRegistry.new()
var _traversal_feed: TraversalLinkFeed = TraversalLinkFeed.new()
var _traversal_ability: TraversalAbility = TraversalAbility.make(2.2, true, 4.0, true)
var _traversal_prompt: String = ""
## Freno de borde: no se camina hacia una caída mayor que esto (se baja con [E] por escalera o enlace de caída).
const LEDGE_MAX_STEP_DOWN_M: float = 1.2
const LEDGE_PROBE_AHEAD_M: float = 0.4


func _ready() -> void:
	add_to_group(EntityTags.GROUP_PLAYER)
	set_meta(EntityTags.META_ENTITY_ID, entity_id)
	collision_layer = 2
	collision_mask = 1 | 4 | EntityTags.LAYER_BALLISTIC_TRANSPARENT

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
	var init_weapon: RangedWeaponLogic = _arsenal.active_ranged()
	_camera_rig.set_weapon_profile(
		init_weapon.data if init_weapon != null else null,
		init_weapon.effective_aim_fov if init_weapon != null else -1.0
	)

	_weapons.setup(self, _arsenal, _mods, stamina, health_component, _camera_rig, _visual_rig, _locomotion)
	_weapons.melee_impact.connect(_on_melee_impact)

	_bound_events = SignalBinder.bind(_get_event_bindings())
	_traversal_feed.bind(_traversal_registry)

	_weapons.sync_equipped_visuals()
	_emit_hud_snapshot()


func _exit_tree() -> void:
	HitStop.cancel()
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()
	_traversal_feed.unbind()


func _get_event_bindings() -> Array[Array]:
	return [
		[EventBus.character_switched, _on_character_switched],
		[EventBus.character_effective_stats_updated, _on_character_stats_updated],
		[EventBus.character_loadout_updated, _on_character_loadout_updated],
		[EventBus.character_vitals_updated, _on_character_vitals_updated],
		[EventBus.character_healed, _on_character_healed],
		[EventBus.entity_slow_requested, _on_entity_slow_requested],
		[EventBus.kill_confirmed, _on_kill_confirmed],
		[EventBus.character_died_permanently, _on_character_died_permanently],
		[EventBus.world_state_reset, _on_world_state_reset],
		[EventBus.mutant_grab_started, _on_mutant_grab_started],
		[EventBus.mutant_grab_ended, _on_mutant_grab_ended],
	]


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_camera_rig.add_look_input(motion.relative)


func _physics_process(delta: float) -> void:
	if health_component != null and health_component.logic.is_dead:
		return
	var allow_combat: bool = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and Time.get_ticks_msec() >= _combat_suppress_until_ms
	var frame: PlayerInputFrame = InputActions.read_local_frame(_camera_rig.yaw, _camera_rig.pitch, allow_combat)
	if _camera_rig.cursor_aim:
		var aim_dir: Vector3 = _camera_rig.get_aim_forward_flat(global_position + Vector3.UP * 1.3)
		frame.look_yaw = atan2(-aim_dir.x, -aim_dir.z)
		frame.look_pitch = 0.0
	if not _queued_radial_cmds.is_empty():
		if _queued_radial_cmds.has("weapon_slot_requested"):
			frame.weapon_slot_requested = int(_queued_radial_cmds["weapon_slot_requested"])
		if bool(_queued_radial_cmds.get("melee_cycle_pressed", false)):
			frame.melee_cycle_pressed = true
		if bool(_queued_radial_cmds.get("reload_pressed", false)):
			frame.reload_pressed = true
		if bool(_queued_radial_cmds.get("use_medkit_pressed", false)):
			frame.use_medkit_pressed = true
		if bool(_queued_radial_cmds.get("flashlight_pressed", false)):
			frame.flashlight_pressed = true
		if bool(_queued_radial_cmds.get("crouch_pressed", false)):
			frame.crouch_pressed = true
		_queued_radial_cmds.clear()
		frame.sanitize()
	if build_mode_active:
		frame.aim = false
		frame.primary_pressed = false
		frame.primary_held = false
		frame.reload_pressed = false
		frame.melee_cycle_pressed = false
		frame.use_medkit_pressed = false
		frame.weapon_slot_requested = -1
		frame.weapon_cycle_delta = 0
		frame.shove_pressed = false
	apply_input_frame(frame, delta)


func set_build_mode_active(active: bool) -> void:
	build_mode_active = active


func suppress_combat_input_ms(duration_ms: int = 100) -> void:
	_combat_suppress_until_ms = maxi(_combat_suppress_until_ms, Time.get_ticks_msec() + maxi(0, duration_ms))


func queue_radial_command(cmd: StringName, arg: int = 0) -> void:
	match cmd:
		&"ranged_slot":
			_queued_radial_cmds["weapon_slot_requested"] = arg
		&"melee_cycle":
			_queued_radial_cmds["melee_cycle_pressed"] = true
		&"reload":
			_queued_radial_cmds["reload_pressed"] = true
		&"use_medkit":
			_queued_radial_cmds["use_medkit_pressed"] = true
		&"toggle_flashlight":
			_queued_radial_cmds["flashlight_pressed"] = true
		&"toggle_crouch":
			_queued_radial_cmds["crouch_pressed"] = true


func get_radial_arsenal_snapshot() -> Dictionary:
	var ranged_list: Array[Dictionary] = []
	for i: int in _arsenal.ranged_slots.size():
		var wl: RangedWeaponLogic = _arsenal.ranged_slots[i]
		if wl == null or wl.data == null:
			continue
		ranged_list.append({
			"slot_idx": i,
			"weapon_id": wl.data.weapon_id,
			"name": wl.data.display_name,
			"ammo": wl.current_ammo,
			"max_ammo": wl.effective_magazine_size,
			"reserve": _arsenal.get_reserve(wl.data.weapon_id),
			"active": (i == _arsenal.active_ranged_index),
		})
	var active_melee_w: MeleeWeaponLogic = _arsenal.active_melee()
	return {
		"ranged": ranged_list,
		"melee_count": _arsenal.melee_slots.size(),
		"melee_id": active_melee_w.data.weapon_id if (active_melee_w != null and active_melee_w.data != null) else &"",
		"melee_name": active_melee_w.data.display_name if (active_melee_w != null and active_melee_w.data != null) else "Cuerpo a cuerpo",
		"medkits": _arsenal.medkits,
		"flashlight_on": flashlight_on,
		"is_crouching": is_crouching,
	}


func apply_input_frame(frame: PlayerInputFrame, delta: float) -> void:
	if health_component != null and health_component.logic.is_dead:
		return
	if _traversal.is_active():
		_step_traversal(delta)
		_emit_hud_snapshot(delta)
		return
	dodge.step(delta)
	health_component.logic.invulnerable = dodge.is_evading_damage() or _grab.grace_remaining > 0.0
	if _grab.is_grabbed():
		_step_grabbed(frame, delta)
		return
	_grab.step(delta, frame, entity_id, global_position, _visual_rig)
	_update_traversal_interaction(frame)
	if _traversal.is_active():
		return

	if frame.crouch_pressed:
		is_crouching = not is_crouching
	if frame.flashlight_pressed:
		flashlight_on = not flashlight_on

	_weapons.step_prepare_and_aim(frame, delta, entity_id)
	_camera_rig.update_rig(delta, is_crouching, _last_flat_speed, _last_sprinting)
	var stationary: bool = PlayerLocomotionLogic.is_stationary(
		_last_flat_speed, dodge.is_dodging(), frame.move_axes
	)
	_weapons.step_fire_or_melee(frame, entity_id, dodge.is_dodging(), stationary)
	if frame.shove_pressed and not dodge.is_dodging():
		_weapons.try_shove(entity_id)
	_weapons.step_melee(delta, entity_id)

	var move_res: Dictionary = _step_movement_and_noise(frame, delta)
	_step_visual_rig(
		frame,
		delta,
		move_res["wish_dir"] as Vector3,
		bool(move_res["can_sprint"]),
		_weapons.is_reloading()
	)
	_emit_hud_snapshot(delta)


## Agarrado por un mutado: quieto, mirando al mordedor, forcejeando. Al zafarse empuja (patada) y recupera el control.
func _step_grabbed(frame: PlayerInputFrame, delta: float) -> void:
	_weapons.step_melee(delta, entity_id)
	var broke: bool = _grab.step(delta, frame, entity_id, global_position, _visual_rig)
	var to_mutant: Vector3 = _grab.struggle.mutant_position - global_position
	if broke:
		_weapons.try_shove(entity_id)
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity_strength * delta
	move_and_slide()
	_last_flat_speed = 0.0
	_last_sprinting = false
	if to_mutant.length_squared() > 0.0001:
		_visual_rig.damp_yaw(atan2(-to_mutant.x, -to_mutant.z), 14.0, delta)
	_camera_rig.update_rig(delta, false, 0.0, false)
	_visual_rig.step_motion(delta, Vector3.ZERO, false, false, false, false, false, _weapons.step_swing_t(delta), _weapons.current_weapon_stance())
	_emit_hud_snapshot(delta)


func _on_mutant_grab_started(mutant_id: StringName, target_id: StringName, mutant_pos: Vector3) -> void:
	if health_component == null or health_component.logic.is_dead:
		return
	if target_id == entity_id:
		_cancel_traversal(false)
		dodge.active_timer = 0.0
		is_crouching = false
	_grab.on_grab_started(mutant_id, target_id, mutant_pos, entity_id, _visual_rig)


func _on_mutant_grab_ended(mutant_id: StringName, target_id: StringName, _broken_free: bool) -> void:
	_grab.on_grab_ended(mutant_id, target_id, entity_id, _visual_rig)


## No deja caminar (ni esquivar) por encima de un borde alto: anula la componente de la velocidad que lleva al vacío
## y conserva la que corre a lo largo del borde.
func _guard_ledge() -> void:
	if not is_on_floor() or not is_inside_tree():
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length_squared() < 0.0001 or _has_ground_ahead(flat.normalized()):
		return
	if absf(velocity.x) > 0.01 and not _has_ground_ahead(Vector3(signf(velocity.x), 0.0, 0.0)):
		velocity.x = 0.0
	if absf(velocity.z) > 0.01 and not _has_ground_ahead(Vector3(0.0, 0.0, signf(velocity.z))):
		velocity.z = 0.0
	if not _has_ground_ahead(Vector3(velocity.x, 0.0, velocity.z).normalized()):
		velocity.x = 0.0
		velocity.z = 0.0


func _has_ground_ahead(dir: Vector3) -> bool:
	if dir.length_squared() < 0.0001:
		return true
	var probe: Vector3 = global_position + dir * LEDGE_PROBE_AHEAD_M
	var query := PhysicsRayQueryParameters3D.create(
		probe + Vector3.UP * 0.5, probe + Vector3.DOWN * LEDGE_MAX_STEP_DOWN_M, collision_mask, [get_rid()]
	)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Busca un enlace de traversal al alcance, avisa del `[E]` y, si se pulsa, inicia el cruce animado.
func _update_traversal_interaction(frame: PlayerInputFrame) -> void:
	var hit: Dictionary = {}
	if not dodge.is_dodging() and not build_mode_active:
		hit = TraversalInteractionLogic.find(
			_traversal_registry, global_position, _visual_rig.get_forward_dir(), _traversal_ability
		)
	var text: String = ""
	if not hit.is_empty():
		text = TraversalInteractionLogic.prompt_text(hit["link"] as TraversalLink, bool(hit["reverse"]))
	if text != _traversal_prompt:
		_traversal_prompt = text
		EventBus.interact_prompt_changed.emit(&"traversal", text)
	if hit.is_empty() or not frame.interact_pressed:
		return
	var link: TraversalLink = hit["link"] as TraversalLink
	var reverse: bool = bool(hit["reverse"])
	var entry: Vector3 = link.to_pos if reverse else link.from_pos
	var exit_pos: Vector3 = link.from_pos if reverse else link.to_pos
	_traversal.begin_link(link, reverse, global_position, 0.75)
	_visual_rig.set_yaw(TraversalState.yaw_for(entry, exit_pos, _visual_rig.get_yaw()))
	var clip: StringName = ClipSelectionLogic.traversal_clip(_traversal.style, link.height())
	# Bajar una escalera reproduce el ciclo de trepa al revés
	_visual_rig.set_traversal_clip(clip, _traversal.duration, _traversal.style == TraversalMotion.Style.LADDER and exit_pos.y < entry.y)
	velocity = Vector3.ZERO
	is_crouching = false
	if _traversal_prompt != "":
		_traversal_prompt = ""
		EventBus.interact_prompt_changed.emit(&"traversal", "")


## true mientras el jugador recorre un enlace de traversal (control bloqueado).
func is_traversing() -> bool:
	return _traversal.is_active()


func _step_traversal(delta: float) -> void:
	var done: bool = _traversal.step(delta)
	global_position = _traversal.position()
	velocity = Vector3.ZERO
	_last_flat_speed = 0.0
	_last_sprinting = false
	_camera_rig.update_rig(delta, false, 0.0, false)
	_visual_rig.step_motion(delta, Vector3.ZERO, false, false, false, false, false, 0.0, _weapons.current_weapon_stance())
	if done:
		global_position = _traversal.end
		_traversal.clear()
		_visual_rig.set_traversal_clip(&"", 0.0)


## Corta un cruce en curso (cambio de personaje, carga, reinicio o muerte). Con `snap_to_ground` deja el cuerpo
## en el extremo más cercano del enlace (ambos son suelo firme) en vez de colgado a media escalera o en el aire.
func _cancel_traversal(snap_to_ground: bool) -> void:
	if not _traversal.is_active():
		return
	if snap_to_ground:
		global_position = _traversal.start if _traversal.progress < 0.5 else _traversal.end
	_traversal.clear()
	if _visual_rig != null:
		_visual_rig.set_traversal_clip(&"", 0.0)


func _step_movement_and_noise(frame: PlayerInputFrame, delta: float) -> Dictionary:
	_locomotion.step_timers(delta)
	var cam_fwd: Vector3 = _camera_rig.get_forward_flat()
	aim_forward_dir = cam_fwd
	var wish_dir: Vector3 = PlayerLocomotionLogic.compute_wish_dir(
		cam_fwd, _camera_rig.get_right_flat(), frame.move_axes
	)

	if frame.dodge_pressed:
		var dodge_fallback: Vector3 = PlayerLocomotionLogic.resolve_dodge_fallback_dir(
			cam_fwd, _visual_rig.get_forward_dir()
		)
		if dodge.try_start_dodge(wish_dir, dodge_fallback, _mods.dodge_cooldown):
			is_crouching = false
			_locomotion.trigger_post_dodge_empower(_mods.get_resolved_post_dodge_shots())
			dodge_performed.emit(entity_id, dodge.dodge_direction)
			EventBus.dodge_performed.emit(entity_id, global_position, dodge.dodge_direction)
			health_component.logic.invulnerable = true

	var is_aiming: bool = _weapons.is_aiming
	var is_reloading: bool = _weapons.is_reloading()
	if frame.sprint and not is_aiming and not dodge.is_dodging() and not is_reloading and wish_dir.length_squared() > 0.01:
		is_crouching = false

	var trying_sprint: bool = PlayerLocomotionLogic.can_sprint(
		frame.sprint, is_aiming, is_crouching, dodge.is_dodging(), is_reloading, wish_dir
	)
	var can_sprint: bool = stamina.step(delta, trying_sprint)
	var is_sprinting_or_dodging: bool = can_sprint or dodge.is_dodging()
	var situational_dr: float = _mods.sprint_dodge_dr_pct if is_sprinting_or_dodging else _mods.not_sprinting_dr_pct
	if health_component != null and health_component.logic != null:
		health_component.logic.set_situational_damage_reduction(situational_dr)

	if _capsule_shape != null and _capsule_col != null:
		var target_h: float = PlayerLocomotionLogic.CROUCH_CAPSULE_HEIGHT if is_crouching else PlayerLocomotionLogic.STAND_CAPSULE_HEIGHT
		_capsule_shape.height = MathUtils.damp_float(_capsule_shape.height, target_h, 12.0, delta)
		_capsule_col.position.y = _capsule_shape.height * 0.5

	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - delta)
		if _slow_timer <= 0.0:
			_slow_factor = 1.0

	if dodge.is_dodging():
		velocity.x = dodge.dodge_direction.x * dodge.dodge_speed
		velocity.z = dodge.dodge_direction.z * dodge.dodge_speed
	else:
		var effective_mobility_mult: float = _locomotion.get_effective_mobility_mult(
			_mods.mobility_mult, _mods.on_kill_mobility_boost
		) * _slow_factor
		var target_vel: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
			wish_dir,
			is_crouching,
			is_aiming,
			can_sprint,
			base_walk_speed,
			base_crouch_speed,
			base_aim_walk_speed,
			base_sprint_speed,
			effective_mobility_mult
		)
		velocity.x = MathUtils.damp_float(velocity.x, target_vel.x, acceleration, delta)
		velocity.z = MathUtils.damp_float(velocity.z, target_vel.z, acceleration, delta)

	_guard_ledge()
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
	var is_aiming: bool = _weapons.is_aiming
	if is_aiming:
		_visual_rig.damp_yaw(frame.look_yaw, 18.0, delta)
	elif _weapons.is_melee_swinging():
		_visual_rig.damp_yaw(_weapons.get_melee_attack_yaw(), 24.0, delta)
	elif wish_dir.length_squared() > 0.02:
		var move_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
		_visual_rig.damp_yaw(move_yaw, 12.0, delta)

	var swing_t: float = _weapons.step_swing_t(delta)
	_visual_rig.set_aim_pitch(frame.look_pitch)
	_visual_rig.step_motion(
		delta,
		Vector3(velocity.x, 0.0, velocity.z),
		is_aiming,
		is_crouching,
		can_sprint,
		dodge.is_dodging(),
		is_reloading_now,
		swing_t,
		_weapons.current_weapon_stance()
	)
	_visual_rig.update_flashlight(
		flashlight_on,
		is_aiming,
		_arsenal.active_slot_has_mod(&"mod_laser_light")
	)


## Peso del golpe: pausa de impacto y temblor de cámara si conectó (más fuertes en el remate del combo).
func _on_melee_impact(hit_count: int, is_finisher: bool, is_shove: bool) -> void:
	if hit_count <= 0:
		return
	if is_shove:
		_camera_rig.add_trauma(0.22)
		return
	HitStop.trigger(get_tree(), 0.085 if is_finisher else 0.05)
	_camera_rig.add_trauma(0.42 if is_finisher else 0.26)


func _on_health_changed(p_current_hp: float, p_max_hp: float) -> void:
	var lost: float = _roster_state.prev_hp - p_current_hp
	if lost > 0.5 and _camera_rig != null:
		_camera_rig.add_trauma(clampf(lost / 40.0, 0.14, 0.5))
	if p_current_hp < _roster_state.prev_hp - 0.5 and _visual_rig != null:
		var stagger_scale: float = _mods.get_stagger_scale()
		if stagger_scale > 0.01:
			_visual_rig.trigger_stagger(stagger_scale)
	_roster_state.prev_hp = p_current_hp
	EventBus.character_vitals_updated.emit(entity_id, p_current_hp, p_max_hp)


func _on_character_vitals_updated(char_id: StringName, p_current_hp: float, _max_hp: float) -> void:
	_roster_state.record_vitals_for_load_or_inactive(entity_id, char_id, p_current_hp)


func _on_character_healed(target_id: StringName, heal_amount: float) -> void:
	if target_id == entity_id and not health_component.logic.is_dead:
		health_component.logic.heal(heal_amount)


func _on_entity_slow_requested(p_entity_id: StringName, slow_factor: float, duration_sec: float) -> void:
	if p_entity_id != entity_id or health_component == null or health_component.logic.is_dead:
		return
	if health_component.logic.invulnerable or duration_sec <= 0.0:
		return
	var clamped_factor: float = clampf(slow_factor, 0.15, 1.0)
	_slow_factor = minf(_slow_factor, clamped_factor) if _slow_timer > 0.0 else clamped_factor
	_slow_timer = maxf(_slow_timer, duration_sec)


func _on_kill_confirmed(killer_id: StringName, _target_id: StringName, _target_type: StringName, _pos: Vector3) -> void:
	if killer_id != entity_id or health_component == null or health_component.logic.is_dead:
		return
	if _mods.stamina_on_own_kill > 0.0:
		stamina.restore(_mods.stamina_on_own_kill)
	if _mods.on_kill_mobility_boost > 0.0:
		_locomotion.trigger_on_kill_boost()


func _on_character_switched(new_active_id: StringName, previous_active_id: StringName) -> void:
	_roster_state.save_before_switch(previous_active_id, health_component.logic, stamina)
	_cancel_traversal(false)
	_grab.reset(_visual_rig)

	entity_id = new_active_id
	dodge.active_timer = 0.0
	_locomotion.reset()
	_slow_factor = 1.0
	_slow_timer = 0.0
	velocity = Vector3.ZERO
	set_meta(EntityTags.META_ENTITY_ID, entity_id)
	health_component.entity_id = entity_id
	health_component.logic.is_dead = false
	health_component.logic.invulnerable = false
	is_crouching = false
	_weapons.on_character_switched(previous_active_id)

	if _roster_state.loadout_cache.has(entity_id):
		_weapons.apply_loadout(_roster_state.loadout_cache[entity_id], entity_id)
	if _roster_state.stats_cache.has(entity_id):
		_on_character_stats_updated(entity_id, _roster_state.stats_cache[entity_id])
	else:
		health_component.logic.reset_full()
	_roster_state.prev_hp = health_component.logic.current_hp


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_roster_state.erase_member(dead_id)
	if dead_id == entity_id:
		_cancel_traversal(true)
		velocity = Vector3.ZERO
		dodge.active_timer = 0.0
		_weapons.clear_aiming_for_death(dead_id)


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	_roster_state.loadout_cache[char_id] = loadout
	if char_id == entity_id:
		_weapons.apply_loadout(loadout, entity_id)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_roster_state.stats_cache[char_id] = stats
	if char_id != entity_id:
		return

	_roster_state.apply_effective_stats_for_active(
		char_id, stats, health_component.logic, stamina, _mods, dodge
	)
	_arsenal.apply_combat_stats(_mods)
	EventBus.character_vitals_updated.emit(
		entity_id, health_component.logic.current_hp, health_component.logic.max_hp
	)


func _emit_hud_snapshot(delta: float = 0.0) -> void:
	var snap: Dictionary = _hud_emitter.evaluate_player_snapshot(
		entity_id,
		health_component.logic,
		stamina,
		dodge,
		_arsenal,
		_weapons.is_aiming,
		is_crouching,
		flashlight_on,
		delta
	)
	if bool(snap["emit_hud"]):
		hud_updated.emit(
			entity_id,
			float(snap["current_hp"]),
			float(snap["max_hp"]),
			float(snap["current_stamina"]),
			float(snap["max_stamina"]),
			int(snap["ammo"]),
			int(snap["max_ammo"]),
			int(snap["reserve_ammo"]),
			int(snap["medkits"]),
			int(snap["ranged_slot_count"]),
			bool(snap["is_reloading"]),
			bool(snap["is_aiming"]),
			int(snap["reticle_type"]),
			str(snap["ranged_name"]),
			str(snap["melee_name"]),
			float(snap["reload_progress"]),
			int(snap["active_ranged_slot"])
		)
	if bool(snap["emit_stance"]):
		stance_updated.emit(
			entity_id, is_crouching, flashlight_on, float(snap["dodge_ready_ratio"])
		)


func emit_hud_now() -> void:
	if health_component == null:
		return
	_hud_emitter.force_next_emit()
	_emit_hud_snapshot(0.0)


func _on_world_state_reset() -> void:
	var prev_entity_id: StringName = entity_id
	_cancel_traversal(false)
	_grab.reset(_visual_rig)
	_roster_state.reset()
	_locomotion.reset()
	entity_id = &""
	set_meta(EntityTags.META_ENTITY_ID, &"")
	dodge.active_timer = 0.0
	dodge.cooldown_remaining = 0.0
	velocity = Vector3.ZERO
	is_crouching = false
	flashlight_on = true
	stealth_visibility_mult = 1.0
	_last_flat_speed = 0.0
	_last_sprinting = false
	_slow_factor = 1.0
	_slow_timer = 0.0
	if health_component != null:
		health_component.entity_id = &""
		health_component.logic.invulnerable = false
		health_component.logic.is_dead = false
	_weapons.reset(prev_entity_id)
	_hud_emitter.reset()


func export_state() -> Dictionary:
	return PlayerCombatSaveLogic.export_state(
		entity_id,
		global_position,
		_visual_rig.get_yaw() if _visual_rig != null else 0.0,
		_camera_rig.yaw if _camera_rig != null else 0.0,
		_camera_rig.pitch if _camera_rig != null else -1.134,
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

	var min_pitch: float = _camera_rig.min_pitch_deg if _camera_rig != null else -85.0
	var max_pitch: float = _camera_rig.max_pitch_deg if _camera_rig != null else -40.0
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
	_cancel_traversal(false)
	if bool(applied["has_position"]):
		global_position = applied["position"] as Vector3

	velocity = Vector3.ZERO
	_weapons.is_aiming = false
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

	_weapons.sync_equipped_visuals()
	_hud_emitter.force_next_emit()
	_emit_hud_snapshot(0.0)
