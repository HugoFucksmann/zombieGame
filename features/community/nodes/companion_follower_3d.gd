class_name CompanionFollower3D
extends CharacterBody3D

## Coordinador 3D liviano del acompañante de expedición (máx. 2):
## - Orquesta CompanionStateMachine, CompanionTacticsLogic, CompanionSteeringLogic,
##   CompanionObstacleSensor y CompanionCombatExecutor sin lógica monolítica.
## - Mantiene aislamiento estricto vía EventBus y EntityTags.

var char_id: StringName = &""
var formation_offset: Vector3 = Vector3(-1.8, 0.0, 2.0)
var base_move_speed: float = 5.2
var gravity_strength: float = 24.0

var max_hp: float = 100.0
var current_hp: float = 100.0
var is_dead: bool = false

var ai_state: CompanionStateMachine.AiState = CompanionStateMachine.AiState.FOLLOW
var current_order: StringName = EntityTags.ORDER_FOLLOW
var hold_position: Vector3 = Vector3.ZERO
var aim_forward_dir: Vector3 = Vector3.FORWARD

var _ai_config: CompanionAiConfigData
var _combat: CompanionCombatExecutor = CompanionCombatExecutor.new()
var _steering: CompanionSteeringLogic = CompanionSteeringLogic.new()

var _threat_scan_timer: float = 0.0
var _cached_threat: Node3D
var _cached_threat_id: StringName = &""
var _mode_commit_timer: float = 0.0
var _ff_sidestep_dir: float = 1.0
var _ff_sidestep_timer: float = 0.0
var _last_env_sensor: Dictionary = {}

var stealth_visibility_mult: float = 1.0
var is_crouching: bool = false
var _capsule_col: CollisionShape3D
var _capsule_shape: CapsuleShape3D
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _motion_state: Dictionary = {}
var _show_ranged: bool = false
var _aim_state_emitted: bool = false

var _rig: Dictionary = {}
var _skeletal: SkeletalCharacterRig
var _skeletal_driver: SkeletalMotionDriver
var _clip_driver: ClipMotionDriver
var _hand_mount: Node3D
var _back_mount: Node3D
var _base_tint: Color = Color(0.3, 0.5, 0.4, 1.0)
var _visual_root: Node3D
var _muzzle_marker: Marker3D
var _leader_node: Node3D
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

const COMPANION_MODELS: Array[String] = [
	"res://assets/models_v3/characters/man_rigged.glb",
	"res://assets/models_v3/characters/woman_rigged.glb",
]


func _ready() -> void:
	add_to_group(EntityTags.GROUP_COMPANION)
	collision_layer = 2
	collision_mask = 1 | 4
	_rng.randomize()
	if _ai_config == null:
		_ai_config = CompanionAiConfigData.new()
	_combat.load_catalogs()
	_build_visuals()
	_steering.reset_navigation(global_position)

	EventBus.damage_requested.connect(_on_damage_requested)
	EventBus.character_healed.connect(_on_character_healed)
	EventBus.character_effective_stats_updated.connect(_on_effective_stats_updated)
	EventBus.character_loadout_updated.connect(_on_loadout_updated)
	EventBus.companion_order_requested.connect(_on_companion_order_requested)


func _exit_tree() -> void:
	_set_aiming_emitted(false)


func _build_visuals() -> void:
	_capsule_col = CollisionShape3D.new()
	_capsule_shape = CapsuleShape3D.new()
	_capsule_shape.radius = 0.34
	_capsule_shape.height = 1.72
	_capsule_col.shape = _capsule_shape
	_capsule_col.position = Vector3(0.0, 0.86, 0.0)
	add_child(_capsule_col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_rig = HumanoidRigBuilder.build_survivor_rig(_visual_root, _base_tint)
	_hand_mount = _rig["hand_mount"] as Node3D
	_back_mount = _rig["back_mount"] as Node3D
	_muzzle_marker = _rig["muzzle"] as Marker3D


func set_ai_config(cfg: CompanionAiConfigData) -> void:
	if cfg != null:
		_ai_config = cfg


func set_leader(leader: Node3D) -> void:
	_leader_node = leader


func reset_after_load() -> void:
	_steering.cancel_vault()
	collision_mask = 1 | 4
	velocity = Vector3.ZERO
	_cached_threat = null
	_cached_threat_id = &""
	_mode_commit_timer = 0.0
	if not is_dead:
		ai_state = CompanionStateMachine.AiState.HOLD_POSITION if current_order == EntityTags.ORDER_HOLD else CompanionStateMachine.AiState.FOLLOW
		is_crouching = (current_order == EntityTags.ORDER_STEALTH)
	_steering.reset_navigation(global_position)


func export_order_state() -> Dictionary:
	return {
		"order_id": String(current_order),
		"hold_position": [hold_position.x, hold_position.y, hold_position.z],
	}


func import_order_state(data: Dictionary) -> void:
	var ord_id: StringName = StringName(str(data.get("order_id", String(EntityTags.ORDER_FOLLOW))))
	if EntityTags.is_valid_companion_order(ord_id):
		current_order = ord_id
	else:
		current_order = EntityTags.ORDER_FOLLOW
	var hp_raw: Variant = data.get("hold_position", null)
	if hp_raw is Array and (hp_raw as Array).size() >= 3:
		var arr := hp_raw as Array
		hold_position = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	elif current_order == EntityTags.ORDER_HOLD:
		hold_position = global_position
	if char_id != &"":
		EventBus.companion_order_changed.emit(char_id, current_order)


func configure(
	p_char_id: StringName,
	_display_name: String, # El nombre y la vida se muestran en la UI, no sobre el personaje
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
	_try_upgrade_to_skeletal(slot_index)
	if _skeletal == null:
		HumanoidRigBuilder.set_rig_tint(_rig, tint)
	_motion_driver.set_base_tint(tint)
	formation_offset = Vector3(-2.1, 0.0, 2.2) if slot_index == 0 else Vector3(2.1, 0.0, 2.4)

	max_hp = maxf(1.0, p_max_hp)
	current_hp = clampf(p_hp, 1.0, max_hp)
	is_dead = false
	if ai_state == CompanionStateMachine.AiState.DEAD:
		ai_state = CompanionStateMachine.AiState.FOLLOW

	var next_v: Dictionary = _combat.apply_stats(eff_stats, current_hp, max_hp)
	current_hp = float(next_v["current_hp"])
	max_hp = float(next_v["max_hp"])
	_combat.ranged_data = ranged_data
	_combat.melee_data = melee_data
	var need_rebuild: bool = _combat.apply_loadout(loadout, _rig)
	_combat.rebuild_weapon_meshes(_hand_mount, _back_mount, _muzzle_marker, _show_ranged, need_rebuild)
	if char_id != &"":
		EventBus.companion_order_changed.emit(char_id, current_order)


func _physics_process(delta: float) -> void:
	if is_dead or ai_state == CompanionStateMachine.AiState.DEAD:
		return

	_steering.tick_cooldowns(delta)
	_mode_commit_timer = maxf(0.0, _mode_commit_timer - delta)
	_ff_sidestep_timer = maxf(0.0, _ff_sidestep_timer - delta)
	var swing_t: float = _combat.tick_timers(char_id, delta)
	_combat.try_auto_medkit(char_id, current_hp, max_hp, _ai_config)

	if _leader_node == null:
		var players: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER)
		if not players.is_empty():
			_leader_node = players[0] as Node3D
		return

	if ai_state == CompanionStateMachine.AiState.VAULTING:
		var vault_step: Dictionary = _steering.step_vault(delta, _ai_config)
		global_position = vault_step["position"] as Vector3
		velocity = Vector3.ZERO
		is_crouching = false
		stealth_visibility_mult = 1.12
		if bool(vault_step["finished"]):
			collision_mask = 1 | 4
			ai_state = CompanionStateMachine.AiState.HOLD_POSITION if current_order == EntityTags.ORDER_HOLD else CompanionStateMachine.AiState.FOLLOW
			_steering.stuck_anchor_pos = global_position
			_steering.stuck_timer = 0.0
		_step_motion(delta, Vector3(0.0, 0.0, -base_move_speed * 0.85), false, false, true, false, 0.0)
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	var band: Dictionary = _ai_config.get_weapon_band(_combat.get_ranged_category(), _combat.eff_max_range)
	var engage_range: float = float(band["engage_range"])
	var ideal_dist: float = float(band["ideal_dist"])
	var kite_enter: float = float(band["kite_enter_dist"])
	var has_any_ammo: bool = _combat.ranged_data != null and (_combat.mag_ammo > 0 or _combat.reserve_ammo > 0 or _combat.is_reloading)
	var scan_range: float = engage_range if has_any_ammo else minf(engage_range, _ai_config.melee_aggro_range)

	_refresh_threat_target(space_state, exclude_rids, scan_range, delta)
	var has_threat: bool = _is_threat_valid(_cached_threat)
	var threat_pos: Vector3 = _cached_threat.global_position if has_threat else Vector3.ZERO
	var threat_dist: float = sqrt(SimLod.flat_distance_sq(global_position, threat_pos)) if has_threat else INF
	var eye_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var has_los: bool = CompanionObstacleSensor.has_los_to_node(space_state, eye_pos, _cached_threat, exclude_rids) if has_threat else false

	var weapon_is_quiet: bool = _combat.is_quiet_weapon(_ai_config.quiet_weapon_noise_threshold)
	var prev_state: CompanionStateMachine.AiState = ai_state
	ai_state = CompanionStateMachine.resolve_next_state(
		ai_state,
		has_threat,
		threat_dist,
		has_los,
		_combat.ranged_data != null,
		_combat.mag_ammo,
		_combat.reserve_ammo,
		_combat.is_reloading,
		_combat.get_melee_range(),
		kite_enter,
		engage_range,
		_mode_commit_timer,
		current_order,
		_ai_config,
		weapon_is_quiet
	)
	if ai_state != prev_state and CompanionStateMachine.is_combat_state(ai_state):
		_mode_commit_timer = _ai_config.mode_commit_sec

	var ff_blocked: bool = false
	if has_threat and CompanionStateMachine.can_shoot(ai_state):
		var aim_dir: Vector3 = MathUtils.flat_direction(threat_pos - global_position)
		ff_blocked = CompanionObstacleSensor.is_friendly_fire_blocked(
			get_tree(),
			self,
			global_position,
			aim_dir,
			threat_dist,
			_ai_config.friendly_fire_check_dist,
			_ai_config.friendly_fire_cone_half_width
		)
		if ff_blocked and _ff_sidestep_timer <= 0.0:
			var left_b: bool = bool(_last_env_sensor.get("left_blocked", false))
			var right_b: bool = bool(_last_env_sensor.get("right_blocked", false))
			_ff_sidestep_dir = CompanionTacticsLogic.pick_friendly_fire_sidestep(
				_ff_sidestep_dir, 0.0, char_id, left_b, right_b
			)
			_ff_sidestep_timer = _ai_config.friendly_fire_sidestep_commit_sec

	var want_show_ranged: bool = CompanionStateMachine.can_shoot(ai_state) or ai_state == CompanionStateMachine.AiState.RELOADING or _combat.is_reloading
	if want_show_ranged != _show_ranged:
		_show_ranged = want_show_ranged
		_combat.sync_weapon_visibility(_show_ranged)

	var is_actively_aiming: bool = has_threat and CompanionStateMachine.can_shoot(ai_state) and not ff_blocked and _combat.mag_ammo > 0 and not _combat.is_reloading
	if has_threat:
		var look_to: Vector3 = MathUtils.flat_direction(threat_pos - global_position)
		if look_to.length_squared() > 0.001:
			aim_forward_dir = look_to
		if CompanionStateMachine.can_melee(ai_state):
			if look_to.length_squared() > 0.001:
				_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, atan2(-look_to.x, -look_to.z), 14.0, delta)
			# El golpe necesita línea de visión: no se golpea a través de paredes
			if threat_dist <= _combat.get_melee_range() + 0.35 and has_los:
				_combat.perform_melee(char_id, global_position, _cached_threat, look_to, _rng)
		elif CompanionStateMachine.can_shoot(ai_state):
			if look_to.length_squared() > 0.001:
				_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, atan2(-look_to.x, -look_to.z), 14.0, delta)
			if _combat.mag_ammo > 0 and not _combat.is_reloading and not ff_blocked:
				if _combat.perform_shot(char_id, global_position, _muzzle_marker.global_position, _cached_threat, space_state, get_rid(), _rng):
					_motion_driver.trigger_shot_recoil(0.75)
					if _skeletal_driver != null:
						_skeletal_driver.trigger_shot_recoil(0.75)
					if _clip_driver != null:
						_clip_driver.trigger_shot_recoil(0.75)
			elif _combat.mag_ammo <= 0 and not _combat.is_reloading and _combat.reserve_ammo > 0:
				_combat.try_start_reload()
	elif _combat.mag_ammo <= 0 and not _combat.is_reloading and _combat.reserve_ammo > 0 and CompanionStateMachine.can_move(ai_state):
		_combat.try_start_reload()
	_set_aiming_emitted(is_actively_aiming)

	var move_plan: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		ai_state,
		global_position,
		_leader_node.global_position,
		_leader_node.global_basis,
		formation_offset,
		hold_position,
		threat_pos,
		has_threat,
		ideal_dist,
		kite_enter,
		ff_blocked,
		_ff_sidestep_dir,
		_combat.mobility_mult,
		current_order,
		_ai_config
	)

	var desired_dir: Vector3 = move_plan["desired_dir"] as Vector3
	var speed_mult: float = float(move_plan["speed_mult"])
	is_crouching = bool(move_plan.get("is_crouching", false))
	var plan_sprinting: bool = bool(move_plan.get("is_sprinting", false))
	var formation_pos: Vector3 = _leader_node.global_position + (_leader_node.global_basis * formation_offset)

	if current_order != EntityTags.ORDER_HOLD and SimLod.flat_distance_sq(global_position, formation_pos) > _ai_config.emergency_teleport_dist * _ai_config.emergency_teleport_dist:
		# Apoya al compañero en el suelo real bajo la formación (no flotando ni dentro de un obstáculo)
		formation_pos.y = CompanionObstacleSensor.find_ground_y(space_state, formation_pos, exclude_rids)
		global_position = formation_pos
		velocity = Vector3.ZERO
		_steering.reset_navigation(global_position)
		return

	var probe_fwd: Vector3 = desired_dir if desired_dir.length_squared() > 0.01 else Vector3(-sin(_visual_root.rotation.y), 0.0, -cos(_visual_root.rotation.y))
	_last_env_sensor = CompanionObstacleSensor.probe_environment(space_state, global_position, probe_fwd, exclude_rids)
	_steering.update_stuck_detector(global_position, desired_dir, CompanionStateMachine.can_move(ai_state), char_id, _ai_config, delta)

	var ally_positions: Array[Vector3] = CompanionObstacleSensor.get_other_companion_positions(get_tree(), self)
	var steer_res: Dictionary = _steering.compute_move_velocity(
		global_position,
		desired_dir,
		base_move_speed * speed_mult,
		_leader_node.global_position,
		ally_positions,
		_last_env_sensor,
		char_id,
		CompanionStateMachine.can_vault(ai_state),
		_ai_config
	)

	if bool(steer_res["wants_vault"]):
		ai_state = CompanionStateMachine.AiState.VAULTING
		collision_mask = 0
		velocity = Vector3.ZERO
		var vault_yaw: float = _steering.start_vault(
			global_position,
			_last_env_sensor["landing_pos"] as Vector3,
			float(_last_env_sensor["barrier_top_y"]),
			_ai_config
		)
		_visual_root.rotation.y = vault_yaw
		return

	var target_vel: Vector3 = steer_res["velocity"] as Vector3
	var damp_rate: float = 10.0 if target_vel.length_squared() > 0.01 else 12.0
	velocity.x = MathUtils.damp_float(velocity.x, target_vel.x, damp_rate, delta)
	velocity.z = MathUtils.damp_float(velocity.z, target_vel.z, damp_rate, delta)

	if not CompanionStateMachine.is_combat_state(ai_state) and target_vel.length_squared() > 0.04:
		var move_yaw: float = atan2(-target_vel.x, -target_vel.z)
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, move_yaw, 10.0, delta)

	if _capsule_shape != null and _capsule_col != null:
		var target_h: float = 1.18 if is_crouching else 1.72
		_capsule_shape.height = MathUtils.damp_float(_capsule_shape.height, target_h, 12.0, delta)
		_capsule_col.position.y = _capsule_shape.height * 0.5

	velocity.y = 0.0 if is_on_floor() else (velocity.y - gravity_strength * delta)
	move_and_slide()

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	var is_sprinting_now: bool = plan_sprinting and flat_spd > 0.5 and not is_crouching
	stealth_visibility_mult = 0.55 if is_crouching else (1.12 if is_sprinting_now else 1.0)
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	_step_motion(delta, flat_vel, CompanionStateMachine.can_shoot(ai_state), is_crouching, is_sprinting_now, _combat.is_reloading, swing_t)
	var stepped_foot: bool = (_clip_driver.footstep_triggered if _clip_driver != null else (_skeletal_driver.footstep_triggered if _skeletal_driver != null else _motion_driver.footstep_triggered))
	if stepped_foot and flat_spd > 0.9:
		var foot_noise: float = 1.4 if is_crouching else (11.0 if is_sprinting_now else 4.2)
		EventBus.noise_emitted.emit(global_position, foot_noise * maxf(0.05, _combat.noise_mult), char_id, &"footstep")


func _step_motion(
	delta: float,
	flat_vel: Vector3,
	p_is_aiming: bool,
	p_is_crouching: bool,
	p_is_sprinting: bool,
	p_is_reloading: bool,
	melee_swing_t: float
) -> void:
	var local_vx: float = flat_vel.dot(_visual_root.global_basis.x) if _visual_root != null else 0.0
	var local_vz: float = flat_vel.dot(_visual_root.global_basis.z) if _visual_root != null else 0.0
	_motion_state["flat_speed"] = Vector2(flat_vel.x, flat_vel.z).length()
	_motion_state["local_vel_x"] = local_vx
	_motion_state["local_vel_z"] = local_vz
	_motion_state["is_aiming"] = p_is_aiming
	_motion_state["is_crouching"] = p_is_crouching
	_motion_state["is_sprinting"] = p_is_sprinting
	_motion_state["is_dodging"] = false
	_motion_state["is_reloading"] = p_is_reloading
	_motion_state["melee_swing_t"] = melee_swing_t
	_motion_state["is_dead"] = is_dead
	_motion_state["weapon_stance"] = _current_weapon_stance()
	if _clip_driver != null:
		_clip_driver.step(delta, _motion_state)
		_skeletal.update_mounts()
	elif _skeletal_driver != null:
		_skeletal_driver.step(delta, _motion_state)
		_skeletal.update_mounts()
	else:
		_motion_driver.step(_rig, delta, _motion_state)


func _try_upgrade_to_skeletal(slot_index: int) -> void:
	if _skeletal != null or _visual_root == null:
		return
	var model_path: String = COMPANION_MODELS[posmod(slot_index, COMPANION_MODELS.size())]
	var prev_children: Array[Node] = _visual_root.get_children()
	_skeletal = SkeletalCharacterRig.try_build(_visual_root, model_path)
	if _skeletal == null:
		return
	for child: Node in prev_children:
		child.queue_free()
	_rig.clear()
	_skeletal_driver = SkeletalMotionDriver.new(_skeletal.pose)
	if PlayerVisualRig.USE_CLIPS:
		_clip_driver = _skeletal.create_clip_driver(PlayerVisualRig.CLIP_LIBS)
	_hand_mount = _skeletal.hand_mount
	_back_mount = _skeletal.back_mount
	_muzzle_marker = _skeletal.muzzle


func _current_weapon_stance() -> String:
	if _show_ranged and _combat.ranged_data != null:
		return "pistol" if _combat.ranged_data.weapon_id == &"pistol" else "rifle"
	if _combat.melee_data != null:
		return "melee"
	return "unarmed"


func _refresh_threat_target(space_state: PhysicsDirectSpaceState3D, exclude_rids: Array[RID], engage_range: float, delta: float) -> void:
	_threat_scan_timer -= delta
	if _threat_scan_timer > 0.0 and _is_threat_valid(_cached_threat):
		return
	_threat_scan_timer = _ai_config.threat_scan_interval
	var eye_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var nodes: Dictionary = {}
	var candidates: Array[Dictionary] = CompanionObstacleSensor.gather_threat_candidates(
		get_tree(), space_state, global_position, eye_pos, exclude_rids, engage_range, nodes,
		_ai_config.unalerted_engage_radius, self
	)
	var winner: Dictionary = CompanionTacticsLogic.select_best_threat(
		global_position, _leader_node.global_position, candidates, _cached_threat_id, engage_range, _ai_config
	)
	if winner.is_empty():
		_cached_threat = null
		_cached_threat_id = &""
		if has_meta(EntityTags.META_THREAT_ID):
			remove_meta(EntityTags.META_THREAT_ID)
	else:
		_cached_threat_id = winner["id"] as StringName
		_cached_threat = nodes.get(_cached_threat_id, null) as Node3D
		set_meta(EntityTags.META_THREAT_ID, _cached_threat_id)


func _is_threat_valid(node: Node3D) -> bool:
	# Un zombi muerto sale del grupo `zombie` aunque su cuerpo siga visible en la animación de muerte
	return node != null and is_instance_valid(node) and node.is_inside_tree() and node.visible and node.is_in_group(EntityTags.GROUP_ZOMBIE)


func _on_damage_requested(target_id: StringName, amount: float, _source_id: StringName, hit_pos: Vector3, _is_melee: bool) -> void:
	if target_id != char_id or is_dead or amount <= 0.0:
		return
	var mitigated: float = amount * (1.0 - clampf(_combat.damage_reduction, 0.0, 0.70))
	current_hp = maxf(0.0, current_hp - mitigated)
	_motion_driver.trigger_stagger(1.0)
	if _skeletal_driver != null:
		_skeletal_driver.trigger_stagger(1.0)
	if _clip_driver != null:
		_clip_driver.trigger_stagger(1.0)
	EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)
	EventBus.hit_confirmed.emit(char_id, mitigated, current_hp <= 0.0, hit_pos)
	if current_hp <= 0.0:
		if has_meta(EntityTags.META_THREAT_ID):
			remove_meta(EntityTags.META_THREAT_ID)
		if ai_state == CompanionStateMachine.AiState.VAULTING:
			_steering.cancel_vault()
			collision_mask = 1 | 4
			if is_inside_tree() and get_world_3d() != null:
				global_position.y = CompanionObstacleSensor.find_ground_y(get_world_3d().direct_space_state, global_position, [get_rid()])
		is_dead = true
		ai_state = CompanionStateMachine.AiState.DEAD
		_set_aiming_emitted(false)
		EventBus.entity_died.emit(char_id, EntityTags.TYPE_COMPANION, global_position)


func _set_aiming_emitted(active: bool) -> void:
	if active == _aim_state_emitted or char_id == &"":
		return
	_aim_state_emitted = active
	var w_id: StringName = _combat.ranged_data.weapon_id if _combat.ranged_data != null else &""
	var ret: int = int(_combat.ranged_data.reticle_type) if _combat.ranged_data != null else 0
	EventBus.aim_state_changed.emit(char_id, active, w_id, ret)


func _on_character_healed(target_id: StringName, heal_amount: float, aura_radius: float) -> void:
	if is_dead:
		return
	var should_heal: bool = (target_id == char_id)
	if not should_heal and aura_radius > 0.0 and _leader_node != null:
		if global_position.distance_to(_leader_node.global_position) <= aura_radius:
			should_heal = true
	if should_heal:
		current_hp = minf(max_hp, current_hp + heal_amount)
		EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)


func _on_effective_stats_updated(p_char_id: StringName, stats: Dictionary) -> void:
	if p_char_id == char_id:
		var next_v: Dictionary = _combat.apply_stats(stats, current_hp, max_hp)
		current_hp = float(next_v["current_hp"])
		max_hp = float(next_v["max_hp"])


func _on_loadout_updated(p_char_id: StringName, loadout: Dictionary) -> void:
	if p_char_id == char_id:
		var need_rebuild: bool = _combat.apply_loadout(loadout, _rig)
		if need_rebuild:
			_combat.rebuild_weapon_meshes(_hand_mount, _back_mount, _muzzle_marker, _show_ranged, true)


func _on_companion_order_requested(target_char_id: StringName, order_id: StringName, world_pos: Vector3) -> void:
	if is_dead or (target_char_id != &"" and target_char_id != char_id):
		return
	if not EntityTags.is_valid_companion_order(order_id):
		return
	current_order = order_id
	if order_id == EntityTags.ORDER_HOLD:
		hold_position = world_pos if world_pos != Vector3.ZERO else global_position
	EventBus.companion_order_changed.emit(char_id, current_order)
