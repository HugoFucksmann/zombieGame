class_name PlayerCombatController
extends CharacterBody3D

## Controlador modular del superviviente activo:
## - Por defecto: exploración 3.ª persona cercana, clic izquierdo pega melee.
## - Al mantener clic derecho: equipa/alza el arma de fuego permitida por su clase, zoom sobre hombro y mira según arma.
## - Respeta el almacén propio del personaje activo (munición, reserva, armas permitidas y botiquines con H).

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
var melee_slots: Array[MeleeWeaponLogic] = []
var active_melee_index: int = 0
var weapon_slots: Array[RangedWeaponLogic] = []
var active_slot_index: int = 0

var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _reserve_ammo: Dictionary = {} # weapon_id -> int
var _medkits: int = 2

var _walk_speed_mult: float = 1.0
var _sprint_speed_mult: float = 1.0
var _dodge_cooldown: float = 2.4
var _melee_damage_mult: float = 1.0
var _melee_speed_mult: float = 1.0
var _melee_stamina_cost_mult: float = 1.0
var _ranged_damage_mult: float = 1.0
var _pistol_damage_mult: float = 1.0
var _reload_speed_mult: float = 1.0
var _spread_mult: float = 1.0
var _recoil_mult: float = 1.0
var _noise_mult: float = 1.0
var _dismember_bonus: float = 0.0
var _knockdown_bonus: float = 0.0
var _instant_kill_bonus: float = 0.0
var _field_medic_aura_radius: float = 0.0

var _camera_rig: CombatCameraRig
var _visual_root: Node3D
var _rig: Dictionary = {}
var _hand_mount: Node3D
var _back_mount: Node3D
var _weapon_meshes: Dictionary = {}
var _muzzle_marker: Marker3D
var _flashlight: SpotLight3D

var _is_aiming: bool = false
var is_crouching: bool = false
## Expuesto para consumidores externos (p. ej. selección de objetivos de zombis).
var is_dead: bool:
	get:
		return health_component != null and health_component.logic.is_dead
var flashlight_on: bool = true
var stealth_visibility_mult: float = 1.0
var _melee_anim_timer: float = 0.0
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _capsule_col: CollisionShape3D
var _capsule_shape: CapsuleShape3D
var _sprint_noise_timer: float = 0.0
var _walk_noise_timer: float = 0.0
var _no_ammo_hint_cooldown: float = 0.0
var _melee_shape: SphereShape3D
var _prev_hp: float = 100.0
var _last_flat_speed: float = 0.0
var _last_sprinting: bool = false
# Throttle del HUD: solo se emite cuando cambia algo visible (o por latido periódico).
const HUD_HEARTBEAT_SEC: float = 0.25
var _hud_key: Array = []
var _stance_key: Array = []
var _hud_heartbeat: float = 0.0
# Diccionario reutilizado por frame para el motion driver (evita alocar uno nuevo cada tick).
var _motion_state: Dictionary = {}

var _char_vitals: Dictionary = {} # char_id -> {"hp": float, "stamina": float}
var _stats_cache_by_char: Dictionary = {} # char_id -> Dictionary
var _loadout_cache_by_char: Dictionary = {} # char_id -> Dictionary
var _active_initialized_char_id: StringName = &""
var _active_loadout_char_id: StringName = &""
var _equipped_mods_by_slot: Dictionary = {}
var _equipped_armor_ids: Dictionary = {}


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2
	collision_mask = 1 | 4

	_load_default_weapons()

	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	health_component.entity_id = entity_id
	health_component.max_hp = 100.0
	health_component.entity_type = &"player"
	add_child(health_component)
	health_component.health_changed.connect(_on_health_changed)

	_build_visuals_and_collision()

	_camera_rig = CombatCameraRig.new()
	_camera_rig.name = "CombatCameraRig"
	add_child(_camera_rig)
	_camera_rig.set_weapon_profile(_active_weapon().data)

	_melee_shape = SphereShape3D.new()
	_melee_shape.radius = _active_melee().data.attack_range

	EventBus.character_switched.connect(_on_character_switched)
	EventBus.character_effective_stats_updated.connect(_on_character_stats_updated)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_healed.connect(_on_character_healed)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)

	_sync_equipped_visuals()
	_emit_hud_snapshot()


func _load_default_weapons() -> void:
	if melee_weapons.is_empty():
		melee_weapons = GameDataCatalog.load_melee_weapons()
	melee_slots.clear()
	for mdata: MeleeWeaponData in melee_weapons:
		if mdata != null:
			melee_slots.append(MeleeWeaponLogic.new(mdata))
	if melee_slots.is_empty():
		melee_slots.append(MeleeWeaponLogic.new(MeleeWeaponData.new()))

	if ranged_weapons.is_empty():
		ranged_weapons = GameDataCatalog.load_ranged_weapons()
	weapon_slots.clear()
	_ranged_catalog.clear()
	for wdata: RangedWeaponData in ranged_weapons:
		if wdata != null:
			_ranged_catalog[wdata.weapon_id] = wdata
			weapon_slots.append(RangedWeaponLogic.new(wdata))
			_reserve_ammo[wdata.weapon_id] = 999
	if weapon_slots.is_empty():
		var fallback := RangedWeaponData.new()
		_ranged_catalog[fallback.weapon_id] = fallback
		weapon_slots.append(RangedWeaponLogic.new(fallback))


func _build_visuals_and_collision() -> void:
	_capsule_col = CollisionShape3D.new()
	_capsule_shape = CapsuleShape3D.new()
	_capsule_shape.radius = 0.36
	_capsule_shape.height = 1.75
	_capsule_col.shape = _capsule_shape
	_capsule_col.position = Vector3(0.0, 0.875, 0.0)
	add_child(_capsule_col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_rig = HumanoidRigBuilder.build_survivor_rig(_visual_root, Color(0.24, 0.33, 0.42, 1.0))
	_hand_mount = _rig["hand_mount"] as Node3D
	_back_mount = _rig["back_mount"] as Node3D
	_muzzle_marker = _rig["muzzle"] as Marker3D

	var torso := _rig["torso"] as Node3D
	_flashlight = SpotLight3D.new()
	_flashlight.position = Vector3(-0.22, 0.46, -0.18)
	_flashlight.light_color = Color(0.98, 0.94, 0.84, 1.0)
	_flashlight.light_energy = 1.65
	_flashlight.spot_range = 28.0
	_flashlight.spot_angle = 34.0
	_flashlight.spot_attenuation = 1.15
	_flashlight.shadow_enabled = false
	torso.add_child(_flashlight)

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

	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	melee.step(delta)

	var was_reloading: bool = weapon.is_reloading
	var res_ammo: int = _get_reserve(weapon.data.weapon_id)
	var loaded: int = weapon.step_with_reserve(delta, _reload_speed_mult, res_ammo)
	if loaded >= 0:
		_reserve_ammo[weapon.data.weapon_id] = maxi(0, res_ammo - loaded)
		EventBus.character_ammo_sync.emit(entity_id, weapon.data.weapon_id, weapon.current_ammo, _get_reserve(weapon.data.weapon_id))

	if frame.reload_pressed:
		if res_ammo <= 0 and weapon.current_ammo < weapon.effective_magazine_size:
			_notify_no_ammo()
		else:
			weapon.start_reload(res_ammo)

	var wants_aim: bool = frame.aim and not weapon.is_reloading
	var aim_changed: bool = (wants_aim != _is_aiming)
	if aim_changed:
		_is_aiming = wants_aim
		_camera_rig.set_aiming(_is_aiming)
		EventBus.aim_state_changed.emit(entity_id, _is_aiming, weapon.data.weapon_id, weapon.data.reticle_type)

	if aim_changed or weapon.is_reloading != was_reloading:
		_sync_equipped_visuals()

	if frame.crouch_pressed:
		is_crouching = not is_crouching
	if frame.flashlight_pressed:
		flashlight_on = not flashlight_on

	_camera_rig.update_rig(delta, is_crouching, _last_flat_speed, _last_sprinting)

	if _is_aiming:
		if frame.primary_pressed and weapon.current_ammo <= 0 and not weapon.is_reloading:
			if res_ammo > 0:
				weapon.start_reload(res_ammo)
			else:
				_notify_no_ammo()
		elif weapon.try_fire(frame.primary_pressed, frame.primary_held):
			_execute_ranged_shot(weapon)
	else:
		if frame.primary_pressed:
			_execute_melee_attack(melee)

	var cam_fwd: Vector3 = _camera_rig.get_forward_flat()
	var cam_right: Vector3 = _camera_rig.get_right_flat()
	var wish_dir: Vector3 = cam_right * frame.move_axes.x - cam_fwd * frame.move_axes.y
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	if frame.dodge_pressed:
		if dodge.try_start_dodge(wish_dir, -_visual_root.global_basis.z, _dodge_cooldown):
			is_crouching = false
			EventBus.dodge_performed.emit(entity_id, dodge.dodge_direction)
			health_component.logic.invulnerable = true

	if frame.sprint and not _is_aiming and not dodge.is_dodging() and wish_dir.length_squared() > 0.01:
		is_crouching = false

	var trying_sprint: bool = frame.sprint and not _is_aiming and not is_crouching and not dodge.is_dodging() and wish_dir.length_squared() > 0.01
	var can_sprint: bool = stamina.step(delta, trying_sprint)

	if _capsule_shape != null and _capsule_col != null:
		var target_h: float = 1.18 if is_crouching else 1.75
		_capsule_shape.height = MathUtils.damp_float(_capsule_shape.height, target_h, 12.0, delta)
		_capsule_col.position.y = _capsule_shape.height * 0.5

	if dodge.is_dodging():
		velocity.x = dodge.dodge_direction.x * dodge.dodge_speed
		velocity.z = dodge.dodge_direction.z * dodge.dodge_speed
	else:
		var target_speed: float = base_walk_speed * _walk_speed_mult
		if is_crouching:
			target_speed = base_crouch_speed * _walk_speed_mult
		elif _is_aiming:
			target_speed = base_aim_walk_speed * _walk_speed_mult
		elif can_sprint:
			target_speed = base_sprint_speed * _sprint_speed_mult

		var target_vel: Vector3 = wish_dir * target_speed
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

	if can_sprint:
		_walk_noise_timer = 0.0
		_sprint_noise_timer -= delta
		if _sprint_noise_timer <= 0.0:
			_sprint_noise_timer = 0.42
			EventBus.noise_emitted.emit(global_position, 11.0 * _noise_mult, entity_id, &"footstep")
	elif flat_spd > 0.8 and not dodge.is_dodging():
		_sprint_noise_timer = 0.0
		_walk_noise_timer -= delta
		if _walk_noise_timer <= 0.0:
			_walk_noise_timer = 0.78 if is_crouching else 0.58
			var walk_noise: float = (1.4 if is_crouching else 4.2) * _noise_mult
			EventBus.noise_emitted.emit(global_position, walk_noise, entity_id, &"footstep")
	else:
		_sprint_noise_timer = 0.0
		_walk_noise_timer = 0.0

	if is_crouching:
		stealth_visibility_mult = 0.78 if flashlight_on else 0.55
	else:
		stealth_visibility_mult = 1.12 if (can_sprint or flashlight_on) else 1.0

	if _is_aiming:
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, frame.look_yaw, 18.0, delta)
	elif wish_dir.length_squared() > 0.02:
		var move_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, move_yaw, 12.0, delta)

	var swing_t: float = 0.0
	if _melee_anim_timer > 0.0:
		_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)
		swing_t = _melee_anim_timer / 0.18
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var local_vx: float = flat_vel.dot(_visual_root.global_basis.x)
	var local_vz: float = flat_vel.dot(_visual_root.global_basis.z)
	_motion_state["flat_speed"] = flat_spd
	_motion_state["local_vel_x"] = local_vx
	_motion_state["local_vel_z"] = local_vz
	_motion_state["is_aiming"] = _is_aiming
	_motion_state["is_crouching"] = is_crouching
	_motion_state["is_sprinting"] = can_sprint
	_motion_state["is_dodging"] = dodge.is_dodging()
	_motion_state["is_reloading"] = weapon.is_reloading
	_motion_state["melee_swing_t"] = swing_t
	_motion_driver.step(_rig, delta, _motion_state)

	if _flashlight != null:
		var has_laser: bool = _has_laser_light_mod()
		_flashlight.visible = flashlight_on
		_flashlight.light_energy = (2.8 if _is_aiming else 1.95) if has_laser else (2.4 if _is_aiming else 1.45)
		_flashlight.spot_range = 38.0 if has_laser else 28.0
		_flashlight.spot_angle = 28.0 if has_laser else 34.0
		_flashlight.light_color = Color(1.0, 0.96, 0.88, 1.0) if has_laser else Color(0.98, 0.94, 0.84, 1.0)

	_emit_hud_snapshot(delta)


func _try_use_medkit() -> void:
	if _medkits <= 0:
		EventBus.system_notification.emit("Sin medicinas en la mochila de este personaje")
		return
	var needs_heal: bool = health_component.logic.current_hp < health_component.logic.max_hp
	if not needs_heal and _field_medic_aura_radius <= 0.0:
		EventBus.system_notification.emit("Salud ya al máximo")
		return
	EventBus.medkit_use_requested.emit(entity_id, _field_medic_aura_radius)


func _notify_no_ammo() -> void:
	if _no_ammo_hint_cooldown <= 0.0:
		_no_ammo_hint_cooldown = 1.5
		EventBus.system_notification.emit("Sin munición de reserva para %s" % _active_weapon().data.display_name)


func _handle_weapon_switch(frame: PlayerInputFrame) -> void:
	var changed: bool = false
	if frame.melee_cycle_pressed and melee_slots.size() > 1:
		active_melee_index = posmod(active_melee_index + 1, melee_slots.size())
		_melee_shape.radius = _active_melee().data.attack_range
		changed = true

	var new_index: int = active_slot_index
	if frame.weapon_slot_requested >= 0:
		if frame.weapon_slot_requested < weapon_slots.size():
			new_index = frame.weapon_slot_requested
		else:
			EventBus.system_notification.emit("Esta clase solo usa sus armas permitidas + pistola")
	elif frame.weapon_cycle_delta != 0 and weapon_slots.size() > 1:
		new_index = posmod(active_slot_index + frame.weapon_cycle_delta, weapon_slots.size())

	if new_index != active_slot_index:
		_active_weapon().cancel_reload()
		active_slot_index = new_index
		var active: RangedWeaponLogic = _active_weapon()
		_camera_rig.set_weapon_profile(active.data)
		if _is_aiming:
			EventBus.aim_state_changed.emit(entity_id, true, active.data.weapon_id, active.data.reticle_type)
		changed = true

	if changed:
		_rebuild_weapon_visuals()
		EventBus.character_weapons_sync.emit(entity_id, _active_weapon().data.weapon_id, _active_melee().data.weapon_id)


func _execute_melee_attack(melee: MeleeWeaponLogic) -> void:
	if not melee.try_swing(stamina, _melee_speed_mult, _melee_stamina_cost_mult):
		return

	_melee_anim_timer = 0.18
	var atk_forward: Vector3 = -_visual_root.global_basis.z
	var atk_origin: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)

	MeleeSlashVfx.spawn(get_tree().current_scene, global_position, _visual_root.rotation.y, melee.data.attack_range)
	EventBus.melee_attack_performed.emit(entity_id, atk_origin, atk_forward, melee.data.weapon_id)
	EventBus.noise_emitted.emit(global_position, 5.5 * _noise_mult, entity_id, &"melee")

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _melee_shape
	params.transform = Transform3D(Basis.IDENTITY, atk_origin)
	params.exclude = [get_rid()]
	params.collision_mask = 4 | 8

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 12)
	for hit_entry: Dictionary in hits:
		var collider: Object = hit_entry["collider"]
		if collider == null or not collider.has_meta(&"entity_id"):
			continue
		var target_node: Node3D = collider as Node3D
		if target_node == null:
			continue
		if not melee.is_target_in_arc(global_position, atk_forward, target_node.global_position):
			continue

		var hit_pos: Vector3 = target_node.global_position + Vector3(0.0, 1.0, 0.0)
		var wall_q := PhysicsRayQueryParameters3D.create(atk_origin, hit_pos)
		wall_q.exclude = [get_rid()]
		wall_q.collision_mask = 1
		if not space_state.intersect_ray(wall_q).is_empty():
			continue

		var target_id: StringName = collider.get_meta(&"entity_id")
		var outcomes: Dictionary = melee.roll_special_outcomes(_dismember_bonus, _knockdown_bonus, _instant_kill_bonus)
		var dmg: float = melee.data.damage * _melee_damage_mult

		EventBus.melee_outcome_triggered.emit(
			target_id,
			outcomes["dismembered"],
			outcomes["knocked_down"],
			outcomes["instant_kill"],
			hit_pos
		)
		EventBus.damage_requested.emit(target_id, dmg, entity_id, hit_pos, true)


func _execute_ranged_shot(weapon: RangedWeaponLogic) -> void:
	_camera_rig.add_recoil(weapon.effective_recoil_kick * _recoil_mult)
	_motion_driver.trigger_shot_recoil(clampf(weapon.effective_recoil_kick * 0.45, 0.4, 1.8))
	EventBus.noise_emitted.emit(global_position, weapon.effective_noise_radius * _noise_mult, entity_id, &"gunshot")
	EventBus.character_ammo_sync.emit(entity_id, weapon.data.weapon_id, weapon.current_ammo, _get_reserve(weapon.data.weapon_id))

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var muzzle_pos: Vector3 = _muzzle_marker.global_position
	var chest_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var spread_rad: float = weapon.get_spread_rad(_spread_mult)
	var is_pistol: bool = (weapon.data.category == RangedWeaponData.WeaponCategory.PISTOL)
	var dmg_mult: float = _pistol_damage_mult if is_pistol else _ranged_damage_mult
	var shot_damage: float = weapon.effective_damage * dmg_mult

	if weapon.data.category == RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
		var bolt_cam_ray: Dictionary = _camera_rig.get_aim_ray(spread_rad, chest_pos)
		var bolt_cam_origin: Vector3 = bolt_cam_ray["origin"]
		var bolt_cam_dir: Vector3 = bolt_cam_ray["direction"]
		var bolt_cam_end: Vector3 = bolt_cam_origin + bolt_cam_dir * weapon.effective_max_range
		var bolt_q := PhysicsRayQueryParameters3D.create(bolt_cam_origin, bolt_cam_end)
		bolt_q.exclude = [get_rid()]
		bolt_q.collision_mask = 1 | 4 | 8
		var bolt_hit: Dictionary = space_state.intersect_ray(bolt_q)
		var aim_target: Vector3 = bolt_hit["position"] if not bolt_hit.is_empty() else bolt_cam_end
		var spawn_pos: Vector3 = muzzle_pos if (aim_target - muzzle_pos).dot(bolt_cam_dir) > 0.1 else chest_pos
		var bolt_dir: Vector3 = (aim_target - spawn_pos).normalized()
		CrossbowBoltProjectile.spawn(
			get_tree().current_scene,
			spawn_pos,
			bolt_dir,
			entity_id,
			shot_damage,
			weapon.effective_max_range,
			[get_rid()]
		)
		return

	CombatImpactVfx.spawn_muzzle_flash(get_tree().current_scene, muzzle_pos, -_visual_root.global_basis.z)

	for _p: int in weapon.data.pellets:
		var ray_info: Dictionary = _camera_rig.get_aim_ray(spread_rad, chest_pos)
		var cam_origin: Vector3 = ray_info["origin"]
		var cam_dir: Vector3 = ray_info["direction"]
		var cam_end: Vector3 = cam_origin + cam_dir * weapon.effective_max_range

		var cam_query := PhysicsRayQueryParameters3D.create(cam_origin, cam_end)
		cam_query.exclude = [get_rid()]
		cam_query.collision_mask = 1 | 4 | 8
		var cam_hit: Dictionary = space_state.intersect_ray(cam_query)
		var aim_target: Vector3 = cam_hit["position"] if not cam_hit.is_empty() else cam_end

		var fire_origin: Vector3 = muzzle_pos if (aim_target - muzzle_pos).dot(cam_dir) > 0.1 else chest_pos
		var fire_dir: Vector3 = (aim_target - fire_origin).normalized()
		var fire_end: Vector3 = fire_origin + fire_dir * weapon.effective_max_range

		var muzzle_query := PhysicsRayQueryParameters3D.create(fire_origin, fire_end)
		muzzle_query.exclude = [get_rid()]
		muzzle_query.collision_mask = 1 | 4 | 8
		var hit: Dictionary = space_state.intersect_ray(muzzle_query)

		var impact_pos: Vector3 = fire_end
		var hit_any: bool = false
		var effective_mid_range: float = weapon.effective_max_range
		if not hit.is_empty():
			impact_pos = hit["position"]
			hit_any = true
			effective_mid_range = fire_origin.distance_to(impact_pos)
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta(&"entity_id"):
				var target_id: StringName = collider.get_meta(&"entity_id")
				EventBus.damage_requested.emit(target_id, shot_damage, entity_id, impact_pos, false)

		ShotTracer.spawn(get_tree().current_scene, muzzle_pos, impact_pos, hit_any)
		if not hit_any:
			EventBus.shot_fired.emit(entity_id, fire_origin, fire_dir, weapon.data.weapon_id, effective_mid_range, shot_damage)


func _on_health_changed(current_hp: float, p_max_hp: float) -> void:
	if current_hp < _prev_hp - 0.5 and _motion_driver != null:
		_motion_driver.trigger_stagger(1.0)
	_prev_hp = current_hp
	EventBus.character_vitals_updated.emit(entity_id, current_hp, p_max_hp)


func _on_character_vitals_updated(char_id: StringName, current_hp: float, _max_hp: float) -> void:
	if char_id == entity_id:
		return
	var entry: Dictionary = _char_vitals.get(char_id, {})
	entry["hp"] = current_hp
	_char_vitals[char_id] = entry


func _on_character_healed(target_id: StringName, heal_amount: float, _aura_radius: float) -> void:
	if target_id == entity_id and not health_component.logic.is_dead:
		health_component.logic.heal(heal_amount)


func _on_character_switched(new_active_id: StringName, previous_active_id: StringName) -> void:
	if previous_active_id != &"" and not health_component.logic.is_dead:
		_char_vitals[previous_active_id] = {
			"hp": health_component.logic.current_hp,
			"stamina": stamina.current_stamina,
		}

	entity_id = new_active_id
	_active_loadout_char_id = &""
	set_meta(&"entity_id", entity_id)
	health_component.entity_id = entity_id
	health_component.logic.is_dead = false
	_is_aiming = false
	is_crouching = false
	_camera_rig.set_aiming(false)
	_sync_equipped_visuals()

	if _loadout_cache_by_char.has(entity_id):
		_apply_loadout(_loadout_cache_by_char[entity_id])
	if _stats_cache_by_char.has(entity_id):
		_on_character_stats_updated(entity_id, _stats_cache_by_char[entity_id])
	_prev_hp = health_component.logic.current_hp


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_char_vitals.erase(dead_id)
	_stats_cache_by_char.erase(dead_id)
	_loadout_cache_by_char.erase(dead_id)


func _on_character_loadout_updated(char_id: StringName, loadout: Dictionary) -> void:
	_loadout_cache_by_char[char_id] = loadout
	if char_id == entity_id:
		_apply_loadout(loadout)


func _loadout_matches_current_slots(allowed: Array) -> bool:
	if allowed.is_empty() or allowed.size() != weapon_slots.size():
		return false
	for i: int in allowed.size():
		if StringName(str(allowed[i])) != weapon_slots[i].data.weapon_id:
			return false
	return true


func _apply_loadout(loadout: Dictionary) -> void:
	var allowed: Array = loadout.get("ranged_slot_weapon_ids", loadout.get("allowed_ranged_ids", []))
	var slot_eff_stats: Array = loadout.get("slot_effective_stats", [])
	var new_mods_by_slot: Dictionary = loadout.get("equipped_mod_ids_by_slot", {})
	var new_armor_ids: Dictionary = loadout.get("equipped_armor_ids", {})
	var armor_changed: bool = new_armor_ids != _equipped_armor_ids
	var mods_changed: bool = new_mods_by_slot != _equipped_mods_by_slot
	_equipped_armor_ids = new_armor_ids.duplicate(true)
	_equipped_mods_by_slot = new_mods_by_slot.duplicate(true)
	if armor_changed and not _rig.is_empty():
		HumanoidRigBuilder.apply_equipped_armor(_rig, _equipped_armor_ids)

	var is_incremental_update: bool = (_active_loadout_char_id == entity_id) and _loadout_matches_current_slots(allowed)

	_reserve_ammo.clear()
	var res_dict: Dictionary = loadout.get("reserve_ammo", {})
	for k: Variant in res_dict.keys():
		_reserve_ammo[StringName(str(k))] = int(res_dict[k])

	_medkits = int(loadout.get("total_medicines", loadout.get("medkits", _medkits)))

	if is_incremental_update:
		for i: int in mini(weapon_slots.size(), slot_eff_stats.size()):
			if slot_eff_stats[i] is Dictionary:
				weapon_slots[i].apply_mod_stats(slot_eff_stats[i] as Dictionary)
		var prev_slot: int = active_slot_index
		var prev_melee: StringName = _active_melee().data.weapon_id if not melee_slots.is_empty() else &""
		if loadout.has("equipped_ranged_id"):
			_select_ranged_by_id(loadout["equipped_ranged_id"])
		if loadout.has("equipped_melee_id"):
			_select_melee_by_id(loadout["equipped_melee_id"])
		var cur_melee: StringName = _active_melee().data.weapon_id if not melee_slots.is_empty() else &""
		if mods_changed or prev_slot != active_slot_index or prev_melee != cur_melee:
			_rebuild_weapon_visuals()
			_camera_rig.set_weapon_profile(_active_weapon().data)
		return

	_active_loadout_char_id = entity_id
	if not allowed.is_empty():
		weapon_slots.clear()
		for i: int in allowed.size():
			var wid := StringName(str(allowed[i]))
			var wdata: RangedWeaponData = _ranged_catalog.get(wid, null) as RangedWeaponData
			if wdata != null:
				var wl := RangedWeaponLogic.new(wdata)
				if i < slot_eff_stats.size() and slot_eff_stats[i] is Dictionary:
					wl.apply_mod_stats(slot_eff_stats[i] as Dictionary)
				var mags: Dictionary = loadout.get("mag_ammo", {})
				if mags.has(wid):
					wl.current_ammo = int(mags[wid])
				weapon_slots.append(wl)
		if weapon_slots.is_empty():
			weapon_slots.append(RangedWeaponLogic.new(RangedWeaponData.new()))

	active_slot_index = 0
	if loadout.has("equipped_ranged_id"):
		_select_ranged_by_id(loadout["equipped_ranged_id"])
	if loadout.has("equipped_melee_id"):
		_select_melee_by_id(loadout["equipped_melee_id"])
	_rebuild_weapon_visuals()
	_camera_rig.set_weapon_profile(_active_weapon().data)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_stats_cache_by_char[char_id] = stats
	if char_id != entity_id:
		return

	var old_max_hp: float = health_component.logic.max_hp
	var new_max_hp: float = float(stats.get("max_hp", 100.0))
	var new_max_stam: float = float(stats.get("max_stamina", 100.0))
	health_component.logic.max_hp = new_max_hp
	health_component.logic.set_damage_reduction(float(stats.get("damage_reduction", 0.0)))
	stamina.max_stamina = new_max_stam
	stamina.regen_rate = float(stats.get("stamina_regen", 22.0))

	if _active_initialized_char_id != char_id:
		_active_initialized_char_id = char_id
		if _char_vitals.has(char_id):
			var saved: Dictionary = _char_vitals[char_id]
			health_component.logic.current_hp = clampf(float(saved.get("hp", new_max_hp)), 1.0, new_max_hp)
			stamina.current_stamina = clampf(float(saved.get("stamina", new_max_stam)), 0.0, new_max_stam)
		else:
			health_component.logic.current_hp = new_max_hp
			stamina.current_stamina = new_max_stam
	else:
		var hp_delta: float = maxf(0.0, new_max_hp - old_max_hp)
		health_component.logic.current_hp = clampf(health_component.logic.current_hp + hp_delta, 1.0, new_max_hp)
		stamina.current_stamina = clampf(stamina.current_stamina, 0.0, new_max_stam)

	_prev_hp = health_component.logic.current_hp
	_char_vitals[char_id] = {
		"hp": health_component.logic.current_hp,
		"stamina": stamina.current_stamina,
	}
	EventBus.character_vitals_updated.emit(entity_id, health_component.logic.current_hp, health_component.logic.max_hp)

	_walk_speed_mult = float(stats.get("walk_speed_mult", stats.get("move_speed_mult", 1.0)))
	_sprint_speed_mult = float(stats.get("sprint_speed_mult", _walk_speed_mult))
	_dodge_cooldown = float(stats.get("dodge_cooldown", 2.4))
	dodge.cooldown_duration = _dodge_cooldown
	_melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	_melee_speed_mult = float(stats.get("melee_speed_mult", 1.0))
	_melee_stamina_cost_mult = float(stats.get("melee_stamina_cost_mult", 1.0))
	_ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	_pistol_damage_mult = float(stats.get("pistol_damage_mult", 1.0))
	_reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	_spread_mult = float(stats.get("spread_mult", 1.0))
	_recoil_mult = float(stats.get("recoil_mult", 1.0))
	_noise_mult = float(stats.get("noise_mult", 1.0))
	_dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	_knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	_instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))
	_field_medic_aura_radius = float(stats.get("field_medic_aura_radius", 0.0))

	if stats.has("tint_color"):
		var tint_col: Color = stats["tint_color"] as Color
		HumanoidRigBuilder.set_rig_tint(_rig, tint_col)
		_motion_driver.set_base_tint(tint_col)


func _rebuild_weapon_visuals() -> void:
	var active_mods: Dictionary = _equipped_mods_by_slot.get(active_slot_index, {}) as Dictionary
	_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
		_hand_mount,
		_back_mount,
		_muzzle_marker,
		_active_weapon().data.weapon_id,
		_active_melee().data.weapon_id,
		_weapon_meshes,
		active_mods
	)
	_sync_equipped_visuals()


func _select_ranged_by_id(w_id: StringName) -> void:
	for i: int in weapon_slots.size():
		if weapon_slots[i].data.weapon_id == w_id:
			active_slot_index = i
			return


func _select_melee_by_id(m_id: StringName) -> void:
	for i: int in melee_slots.size():
		if melee_slots[i].data.weapon_id == m_id:
			active_melee_index = i
			_melee_shape.radius = melee_slots[i].data.attack_range
			return


func _get_reserve(w_id: StringName) -> int:
	return int(_reserve_ammo.get(w_id, 0))


func _sync_equipped_visuals() -> void:
	var holding_ranged: bool = _is_aiming or (not weapon_slots.is_empty() and _active_weapon().is_reloading)
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, holding_ranged)


func _active_weapon() -> RangedWeaponLogic:
	return weapon_slots[active_slot_index]


func _active_melee() -> MeleeWeaponLogic:
	return melee_slots[active_melee_index]


func _has_laser_light_mod() -> bool:
	var active_mods: Dictionary = _equipped_mods_by_slot.get(active_slot_index, {}) as Dictionary
	for mod_v: Variant in active_mods.values():
		if StringName(str(mod_v)) == &"mod_laser_light":
			return true
	return false


func _emit_hud_snapshot(delta: float = 0.0) -> void:
	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	var res: int = _get_reserve(weapon.data.weapon_id)

	_hud_heartbeat += delta
	var force: bool = _hud_heartbeat >= HUD_HEARTBEAT_SEC

	# Stamina cuantizada a 0.5 para no re-emitir por cada micro-regeneración.
	var hud_key: Array = [
		entity_id,
		health_component.logic.current_hp,
		health_component.logic.max_hp,
		snappedf(stamina.current_stamina, 0.5),
		stamina.max_stamina,
		weapon.current_ammo,
		weapon.effective_magazine_size,
		res,
		_medkits,
		weapon_slots.size(),
		weapon.is_reloading,
		_is_aiming,
		weapon.data.reticle_type,
		weapon.data.display_name,
		melee.data.display_name,
	]
	var hud_changed: bool = hud_key != _hud_key
	if hud_changed or force:
		_hud_key = hud_key
		EventBus.combat_hud_updated.emit(
			entity_id,
			health_component.logic.current_hp,
			health_component.logic.max_hp,
			stamina.current_stamina,
			stamina.max_stamina,
			weapon.current_ammo,
			weapon.effective_magazine_size,
			res,
			_medkits,
			weapon_slots.size(),
			weapon.is_reloading,
			_is_aiming,
			weapon.data.reticle_type,
			weapon.data.display_name,
			melee.data.display_name
		)

	var dodge_ready_ratio: float = 1.0
	if not dodge.can_dodge():
		dodge_ready_ratio = clampf(1.0 - dodge.cooldown_remaining / maxf(0.1, dodge.cooldown_duration), 0.0, 0.99)
	# El HUD muestra el esquive en porcentaje entero: comparamos a esa resolución.
	var stance_key: Array = [entity_id, is_crouching, flashlight_on, int(roundf(dodge_ready_ratio * 100.0))]
	if stance_key != _stance_key or force:
		_stance_key = stance_key
		EventBus.player_stance_updated.emit(entity_id, is_crouching, flashlight_on, dodge_ready_ratio)

	if force:
		_hud_heartbeat = 0.0
