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
var _show_ranged: bool = false
var _aim_state_emitted: bool = false

const STATIONARY_SPEED_THRESHOLD: float = 0.25
const ON_KILL_MOBILITY_DURATION: float = 4.0

var _visual_rig: HumanoidActorVisual3D
## Mordida: mutado que lo tiene agarrado, dónde está y cuánto tarda en zafarse solo.
var _grabbed_by: StringName = &""
var _grab_mutant_pos: Vector3 = Vector3.ZERO
var _grab_break_timer: float = 0.0
const GRAB_BREAK_MIN_SEC: float = 1.2
const GRAB_BREAK_MAX_SEC: float = 2.5
var _base_tint: Color = Color(0.3, 0.5, 0.4, 1.0)
var _leader_node: Node3D
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _bound_events: Array[Array] = []
var _last_flat_speed: float = 0.0
var _is_sprinting_now: bool = false
var _on_kill_boost_timer: float = 0.0
var _slow_factor: float = 1.0
var _slow_timer: float = 0.0


func _ready() -> void:
	add_to_group(EntityTags.GROUP_COMPANION)
	collision_layer = 2
	collision_mask = 1 | 4 | EntityTags.LAYER_BALLISTIC_TRANSPARENT
	_rng.randomize()
	if _ai_config == null:
		_ai_config = CompanionAiConfigData.new()
	_combat.load_catalogs()
	_build_visuals()
	_steering.reset_navigation(global_position)

	_bound_events = SignalBinder.bind([
		[EventBus.damage_requested, _on_damage_requested],
		[EventBus.character_healed, _on_character_healed],
		[EventBus.entity_slow_requested, _on_entity_slow_requested],
		[EventBus.character_effective_stats_updated, _on_effective_stats_updated],
		[EventBus.character_loadout_updated, _on_loadout_updated],
		[EventBus.kill_confirmed, _on_kill_confirmed],
		[EventBus.mutant_grab_started, _on_mutant_grab_started],
		[EventBus.mutant_grab_ended, _on_mutant_grab_ended],
	])


func _exit_tree() -> void:
	_set_aiming_emitted(false)
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _build_visuals() -> void:
	_capsule_col = CollisionShape3D.new()
	_capsule_shape = CapsuleShape3D.new()
	_capsule_shape.radius = 0.34
	_capsule_shape.height = 1.72
	_capsule_col.shape = _capsule_shape
	_capsule_col.position = Vector3(0.0, 0.86, 0.0)
	add_child(_capsule_col)

	_visual_rig = HumanoidActorVisual3D.new()
	_visual_rig.name = "VisualRoot"
	add_child(_visual_rig)
	_visual_rig.configure_model("", _base_tint)


func set_ai_config(cfg: CompanionAiConfigData) -> void:
	if cfg != null:
		_ai_config = cfg


func set_leader(leader: Node3D) -> void:
	_leader_node = leader


func get_live_mag_ammo() -> int:
	if _combat != null and _combat.ranged_data != null:
		return _combat.mag_ammo
	return -1


func reset_after_load() -> void:
	_steering.cancel_vault()
	collision_mask = 1 | 4 | EntityTags.LAYER_BALLISTIC_TRANSPARENT
	velocity = Vector3.ZERO
	_last_flat_speed = 0.0
	_is_sprinting_now = false
	_on_kill_boost_timer = 0.0
	_slow_factor = 1.0
	_slow_timer = 0.0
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
		"hold_position": MathUtils.vec3_to_array(hold_position),
	}


func import_order_state(data: Dictionary) -> void:
	var ord_id: StringName = StringName(str(data.get("order_id", String(EntityTags.ORDER_FOLLOW))))
	if EntityTags.is_valid_companion_order(ord_id):
		current_order = ord_id
	else:
		current_order = EntityTags.ORDER_FOLLOW
	var hp_fallback: Vector3 = global_position if current_order == EntityTags.ORDER_HOLD else hold_position
	hold_position = MathUtils.array_to_vec3(data.get("hold_position", null), hp_fallback)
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
	var skin_id := StringName(str(loadout.get("skin_id", "")))
	var model_path: String = GameDataCatalog.get_skin_model_path(skin_id)
	var rig_rebuilt: bool = _visual_rig.configure_model(model_path, tint)
	formation_offset = Vector3(-2.1, 0.0, 2.2) if slot_index == 0 else Vector3(2.1, 0.0, 2.4)

	max_hp = maxf(1.0, p_max_hp)
	current_hp = clampf(p_hp, 1.0, max_hp)
	is_dead = false
	_last_flat_speed = 0.0
	_is_sprinting_now = false
	_on_kill_boost_timer = 0.0
	_slow_factor = 1.0
	_slow_timer = 0.0
	if ai_state == CompanionStateMachine.AiState.DEAD:
		ai_state = CompanionStateMachine.AiState.FOLLOW

	var next_v: Dictionary = _combat.apply_stats(eff_stats, current_hp, max_hp)
	current_hp = float(next_v["current_hp"])
	max_hp = float(next_v["max_hp"])
	_combat.ranged_data = ranged_data
	_combat.melee_data = melee_data
	var need_rebuild: bool = _combat.apply_loadout(loadout, _visual_rig.get_rig_dict()) or rig_rebuilt
	_combat.rebuild_weapon_meshes(
		_visual_rig.get_hand_mount(),
		_visual_rig.get_back_mount(),
		_visual_rig.get_muzzle_marker(),
		_show_ranged,
		need_rebuild,
		_visual_rig.is_skeletal(),
		_visual_rig.get_hip_mount()
	)
	if char_id != &"":
		EventBus.companion_order_changed.emit(char_id, current_order)


func _physics_process(delta: float) -> void:
	if is_dead or ai_state == CompanionStateMachine.AiState.DEAD:
		return

	_steering.tick_cooldowns(delta)
	_mode_commit_timer = maxf(0.0, _mode_commit_timer - delta)
	_ff_sidestep_timer = maxf(0.0, _ff_sidestep_timer - delta)
	_on_kill_boost_timer = maxf(0.0, _on_kill_boost_timer - delta)
	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - delta)
		if _slow_timer <= 0.0:
			_slow_factor = 1.0
	var swing_t: float = _combat.tick_timers(char_id, delta)
	_combat.try_auto_medkit(char_id, current_hp, max_hp, _ai_config)
	if _grabbed_by != &"":
		_step_grabbed(delta)
		return

	if _leader_node == null:
		var players: Array[Node] = get_tree().get_nodes_in_group(EntityTags.GROUP_PLAYER)
		if not players.is_empty():
			_leader_node = players[0] as Node3D
		return

	if ai_state == CompanionStateMachine.AiState.VAULTING:
		_step_vault_state(delta)
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	var eval: Dictionary = _evaluate_ai_and_friendly_fire(space_state, exclude_rids, delta)
	_execute_combat_actions(space_state, eval, delta)
	_step_tactical_navigation_and_motion(space_state, exclude_rids, eval, swing_t, delta)


func _step_vault_state(delta: float) -> void:
	var vault_step: Dictionary = _steering.step_vault(delta, _ai_config)
	global_position = vault_step["position"] as Vector3
	velocity = Vector3.ZERO
	is_crouching = false
	stealth_visibility_mult = EntityTags.STEALTH_VIS_ALERT
	if bool(vault_step["finished"]):
		collision_mask = 1 | 4 | EntityTags.LAYER_BALLISTIC_TRANSPARENT
		ai_state = CompanionStateMachine.AiState.HOLD_POSITION if current_order == EntityTags.ORDER_HOLD else CompanionStateMachine.AiState.FOLLOW
		_steering.stuck_anchor_pos = global_position
		_steering.stuck_timer = 0.0
	_last_flat_speed = 0.0
	_is_sprinting_now = false
	_step_motion(delta, Vector3(0.0, 0.0, -base_move_speed * 0.85), false, false, true, false, 0.0)


func _evaluate_ai_and_friendly_fire(
	space_state: PhysicsDirectSpaceState3D,
	exclude_rids: Array[RID],
	delta: float
) -> Dictionary:
	var band: Dictionary = _ai_config.get_weapon_band(_combat.get_ranged_category(), _combat.eff_max_range)
	var engage_range: float = float(band["engage_range"])
	var ideal_dist: float = float(band["ideal_dist"])
	var kite_enter: float = float(band["kite_enter_dist"])
	var has_any_ammo: bool = _combat.ranged_data != null
	var scan_range: float = engage_range if has_any_ammo else minf(engage_range, _ai_config.melee_aggro_range)

	_refresh_threat_target(space_state, exclude_rids, scan_range, delta)
	var has_threat: bool = _is_threat_valid(_cached_threat)
	var threat_pos: Vector3 = _cached_threat.global_position if has_threat else Vector3.ZERO
	var threat_dist: float = sqrt(SimLod.flat_distance_sq(global_position, threat_pos)) if has_threat else INF
	var eye_pos: Vector3 = global_position + Vector3(0.0, 1.35, 0.0)
	var has_los: bool = CompanionObstacleSensor.has_los_to_node(space_state, eye_pos, _cached_threat, exclude_rids) if has_threat else false

	var weapon_is_quiet: bool = _combat.is_quiet_weapon(_ai_config.quiet_weapon_noise_threshold)
	var prev_state: CompanionStateMachine.AiState = ai_state
	var effective_reserve: int = maxi(1, _combat.reserve_ammo) if _combat.ranged_data != null else 0
	ai_state = CompanionStateMachine.resolve_next_state(
		ai_state,
		has_threat,
		threat_dist,
		has_los,
		_combat.ranged_data != null,
		_combat.mag_ammo,
		effective_reserve,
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

	return {
		"has_threat": has_threat,
		"threat_pos": threat_pos,
		"threat_dist": threat_dist,
		"has_los": has_los,
		"ideal_dist": ideal_dist,
		"kite_enter": kite_enter,
		"ff_blocked": ff_blocked,
	}


func _execute_combat_actions(space_state: PhysicsDirectSpaceState3D, eval: Dictionary, delta: float) -> void:
	var has_threat: bool = bool(eval["has_threat"])
	var threat_pos: Vector3 = eval["threat_pos"] as Vector3
	var threat_dist: float = float(eval["threat_dist"])
	var has_los: bool = bool(eval["has_los"])
	var ff_blocked: bool = bool(eval["ff_blocked"])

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
				_visual_rig.damp_yaw(atan2(-look_to.x, -look_to.z), 14.0, delta)
			# El golpe necesita línea de visión: no se golpea a través de paredes
			if threat_dist <= _combat.get_melee_range() + 0.35 and has_los:
				_combat.perform_melee(char_id, global_position, _cached_threat, look_to, _rng)
		elif CompanionStateMachine.can_shoot(ai_state):
			if look_to.length_squared() > 0.001:
				_visual_rig.damp_yaw(atan2(-look_to.x, -look_to.z), 14.0, delta)
			if _combat.mag_ammo > 0 and not _combat.is_reloading and not ff_blocked:
				var muzzle_pos: Vector3 = _visual_rig.get_muzzle_marker().global_position
				var is_stationary: bool = _last_flat_speed <= STATIONARY_SPEED_THRESHOLD
				if _combat.perform_shot(char_id, global_position, muzzle_pos, _cached_threat, space_state, get_rid(), _rng, is_stationary):
					_visual_rig.trigger_shot_recoil(0.75)
			elif _combat.mag_ammo <= 0 and not _combat.is_reloading:
				_combat.try_start_reload()
	elif _combat.ranged_data != null and _combat.mag_ammo < _combat.ranged_runtime.effective_magazine_size and not _combat.is_reloading and CompanionStateMachine.can_move(ai_state):
		_combat.try_start_reload()
	_set_aiming_emitted(is_actively_aiming)


func _step_tactical_navigation_and_motion(
	space_state: PhysicsDirectSpaceState3D,
	exclude_rids: Array[RID],
	eval: Dictionary,
	swing_t: float,
	delta: float
) -> void:
	var effective_mobility_mult: float = _combat.mobility_mult * (
		(1.0 + _combat.stats.on_kill_mobility_boost)
		if (_on_kill_boost_timer > 0.0 and _combat.stats.on_kill_mobility_boost > 0.0)
		else 1.0
	) * _slow_factor
	var move_plan: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		ai_state,
		global_position,
		_leader_node.global_position,
		_leader_node.global_basis,
		formation_offset,
		hold_position,
		eval["threat_pos"] as Vector3,
		bool(eval["has_threat"]),
		float(eval["ideal_dist"]),
		float(eval["kite_enter"]),
		bool(eval["ff_blocked"]),
		_ff_sidestep_dir,
		effective_mobility_mult,
		current_order,
		_ai_config
	)

	var desired_dir: Vector3 = move_plan["desired_dir"] as Vector3
	var speed_mult: float = float(move_plan["speed_mult"])
	is_crouching = bool(move_plan.get("is_crouching", false))
	var plan_sprinting: bool = bool(move_plan.get("is_sprinting", false))
	var formation_pos: Vector3 = _leader_node.global_position + (_leader_node.global_basis * formation_offset)
	var hazards: Array[Dictionary] = CompanionObstacleSensor.gather_nearby_hazards(get_tree(), global_position)

	if current_order != EntityTags.ORDER_HOLD and SimLod.flat_distance_sq(global_position, formation_pos) > _ai_config.emergency_teleport_dist * _ai_config.emergency_teleport_dist:
		var leader_hazards: Array[Dictionary] = CompanionObstacleSensor.gather_nearby_hazards(get_tree(), _leader_node.global_position)
		if CompanionObstacleSensor.is_point_in_hazard(formation_pos, leader_hazards, 0.50):
			formation_pos = _pick_safe_teleport_pos(_leader_node.global_position, leader_hazards)
		# Apoya al compañero en el suelo real bajo la formación (no flotando ni dentro de un obstáculo)
		formation_pos.y = CompanionObstacleSensor.find_ground_y(space_state, formation_pos, exclude_rids)
		global_position = formation_pos
		velocity = Vector3.ZERO
		_steering.reset_navigation(global_position)
		return

	var cur_yaw: float = _visual_rig.get_yaw()
	var probe_fwd: Vector3 = desired_dir if desired_dir.length_squared() > 0.01 else Vector3(-sin(cur_yaw), 0.0, -cos(cur_yaw))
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
		_ai_config,
		hazards
	)

	if bool(steer_res["wants_vault"]):
		var vault_land: Vector3 = _last_env_sensor["landing_pos"] as Vector3
		if not CompanionObstacleSensor.is_point_in_hazard(vault_land, hazards, 0.45):
			ai_state = CompanionStateMachine.AiState.VAULTING
			collision_mask = 0
			velocity = Vector3.ZERO
			var vault_yaw: float = _steering.start_vault(
				global_position,
				vault_land,
				float(_last_env_sensor["barrier_top_y"]),
				_ai_config
			)
			_visual_rig.set_yaw(vault_yaw)
			return

	var target_vel: Vector3 = steer_res["velocity"] as Vector3
	var damp_rate: float = 10.0 if target_vel.length_squared() > 0.01 else 12.0
	velocity.x = MathUtils.damp_float(velocity.x, target_vel.x, damp_rate, delta)
	velocity.z = MathUtils.damp_float(velocity.z, target_vel.z, damp_rate, delta)

	if not CompanionStateMachine.is_combat_state(ai_state) and target_vel.length_squared() > 0.04:
		var move_yaw: float = atan2(-target_vel.x, -target_vel.z)
		_visual_rig.damp_yaw(move_yaw, 10.0, delta)

	if _capsule_shape != null and _capsule_col != null:
		var target_h: float = EntityTags.CAPSULE_CROUCH_HEIGHT if is_crouching else 1.72
		_capsule_shape.height = MathUtils.damp_float(_capsule_shape.height, target_h, 12.0, delta)
		_capsule_col.position.y = _capsule_shape.height * 0.5

	velocity.y = 0.0 if is_on_floor() else (velocity.y - gravity_strength * delta)
	move_and_slide()

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	var is_sprinting_now: bool = plan_sprinting and flat_spd > 0.5 and not is_crouching
	_last_flat_speed = flat_spd
	_is_sprinting_now = is_sprinting_now
	stealth_visibility_mult = EntityTags.compute_stealth_visibility(is_crouching, is_sprinting_now, false)
	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var stepped_foot: bool = _step_motion(delta, flat_vel, CompanionStateMachine.can_shoot(ai_state), is_crouching, is_sprinting_now, _combat.is_reloading, swing_t)
	if stepped_foot and flat_spd > 0.9:
		var foot_noise: float = EntityTags.compute_footstep_noise_radius(is_crouching, is_sprinting_now)
		EventBus.noise_emitted.emit(global_position, foot_noise * maxf(0.05, _combat.noise_mult), char_id, &"footstep")


func _step_motion(
	delta: float,
	flat_vel: Vector3,
	p_is_aiming: bool,
	p_is_crouching: bool,
	p_is_sprinting: bool,
	p_is_reloading: bool,
	melee_swing_t: float
) -> bool:
	return _visual_rig.step_motion(
		delta,
		flat_vel,
		p_is_aiming,
		p_is_crouching,
		p_is_sprinting,
		false,
		p_is_reloading,
		melee_swing_t,
		_current_weapon_stance(),
		is_dead
	)


func _current_weapon_stance() -> String:
	var r_id: StringName = _combat.ranged_data.weapon_id if _combat.ranged_data != null else &""
	return HumanoidActorVisual3D.resolve_weapon_stance(
		_show_ranged and _combat.ranged_data != null,
		r_id,
		_combat.melee_data != null
	)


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
	# Un mutado muerto sale del grupo `mutant` aunque su cuerpo siga visible en la animación de muerte
	return node != null and is_instance_valid(node) and node.is_inside_tree() and node.visible and node.is_in_group(EntityTags.GROUP_MUTANT)


## Agarrado: quieto, mirando al mordedor; se zafa solo tras un rato (empujón al mordedor).
func _step_grabbed(delta: float) -> void:
	velocity = Vector3(0.0, velocity.y - 24.0 * delta if not is_on_floor() else 0.0, 0.0)
	move_and_slide()
	var to_m: Vector3 = _grab_mutant_pos - global_position
	to_m.y = 0.0
	if _visual_rig != null:
		if to_m.length_squared() > 0.0001:
			_visual_rig.set_yaw(atan2(-to_m.x, -to_m.z))
		_step_motion(delta, Vector3.ZERO, false, false, false, false, 0.0)
	_grab_break_timer -= delta
	if _grab_break_timer > 0.0:
		return
	_end_grab()
	EventBus.grab_break_requested.emit(char_id, to_m.normalized() if to_m.length_squared() > 0.0001 else Vector3.FORWARD)


func _on_mutant_grab_started(mutant_id: StringName, target_id: StringName, mutant_pos: Vector3) -> void:
	if target_id != char_id or is_dead:
		return
	_grabbed_by = mutant_id
	_grab_mutant_pos = mutant_pos
	_grab_break_timer = randf_range(GRAB_BREAK_MIN_SEC, GRAB_BREAK_MAX_SEC)
	if _visual_rig != null:
		_visual_rig.set_grabbed(true)


func _on_mutant_grab_ended(mutant_id: StringName, target_id: StringName, _broken_free: bool) -> void:
	if target_id == char_id and mutant_id == _grabbed_by:
		_end_grab()


func _end_grab() -> void:
	_grabbed_by = &""
	_grab_break_timer = 0.0
	if _visual_rig != null:
		_visual_rig.set_grabbed(false)


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_pos: Vector3, is_melee: bool, _weapon_id: StringName = &"") -> void:
	if target_id != char_id or is_dead or amount <= 0.0:
		return
	var mitigated: float = amount if source_id == EntityTags.SOURCE_HIGH_WALL_COLLAPSE else _combat.stats.compute_mitigated_damage(amount, _is_sprinting_now, is_melee)
	current_hp = maxf(0.0, current_hp - mitigated)
	var stagger_scale: float = _combat.stats.get_stagger_scale()
	if stagger_scale > 0.01:
		_visual_rig.trigger_stagger(stagger_scale)
	EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)
	EventBus.hit_confirmed.emit(char_id, mitigated, current_hp <= 0.0, hit_pos)
	if current_hp <= 0.0:
		if has_meta(EntityTags.META_THREAT_ID):
			remove_meta(EntityTags.META_THREAT_ID)
		if ai_state == CompanionStateMachine.AiState.VAULTING:
			_steering.cancel_vault()
			collision_mask = 1 | 4 | EntityTags.LAYER_BALLISTIC_TRANSPARENT
			if is_inside_tree() and get_world_3d() != null:
				global_position.y = CompanionObstacleSensor.find_ground_y(get_world_3d().direct_space_state, global_position, [get_rid()])
		is_dead = true
		ai_state = CompanionStateMachine.AiState.DEAD
		_set_aiming_emitted(false)
		EventBus.entity_died.emit(char_id, EntityTags.TYPE_COMPANION, global_position)


func _on_kill_confirmed(killer_id: StringName, _target_id: StringName, _target_type: StringName, _pos: Vector3) -> void:
	if killer_id != char_id or is_dead:
		return
	if _combat.stats.on_kill_mobility_boost > 0.0:
		_on_kill_boost_timer = ON_KILL_MOBILITY_DURATION


func _set_aiming_emitted(active: bool) -> void:
	if active == _aim_state_emitted or char_id == &"":
		return
	_aim_state_emitted = active
	var w_id: StringName = _combat.ranged_data.weapon_id if _combat.ranged_data != null else &""
	var ret: int = int(_combat.ranged_data.reticle_type) if _combat.ranged_data != null else 0
	EventBus.aim_state_changed.emit(char_id, active, w_id, ret)


func _pick_safe_teleport_pos(leader_pos: Vector3, leader_hazards: Array[Dictionary]) -> Vector3:
	var candidate_offsets: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(2.0, 0.0, 0.0),
		Vector3(-2.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 2.0),
		Vector3(0.0, 0.0, -2.0),
		Vector3(2.2, 0.0, 2.2),
		Vector3(-2.2, 0.0, 2.2),
	]
	for off: Vector3 in candidate_offsets:
		var cand: Vector3 = leader_pos + off
		if not CompanionObstacleSensor.is_point_in_hazard(cand, leader_hazards, 0.50):
			return cand
	return leader_pos


func _on_entity_slow_requested(p_entity_id: StringName, slow_factor: float, duration_sec: float) -> void:
	if is_dead or p_entity_id != char_id or duration_sec <= 0.0:
		return
	var clamped_factor: float = clampf(slow_factor, 0.15, 1.0)
	_slow_factor = minf(_slow_factor, clamped_factor) if _slow_timer > 0.0 else clamped_factor
	_slow_timer = maxf(_slow_timer, duration_sec)


func _on_character_healed(target_id: StringName, heal_amount: float) -> void:
	if is_dead or target_id != char_id:
		return
	current_hp = minf(max_hp, current_hp + heal_amount)
	EventBus.character_vitals_updated.emit(char_id, current_hp, max_hp)


func _on_effective_stats_updated(p_char_id: StringName, stats: Dictionary) -> void:
	if p_char_id == char_id:
		var next_v: Dictionary = _combat.apply_stats(stats, current_hp, max_hp)
		current_hp = float(next_v["current_hp"])
		max_hp = float(next_v["max_hp"])


func _on_loadout_updated(p_char_id: StringName, loadout: Dictionary) -> void:
	if p_char_id == char_id:
		var rig_rebuilt: bool = false
		if loadout.has("skin_id"):
			var sid := StringName(str(loadout["skin_id"]))
			rig_rebuilt = _visual_rig.configure_model(GameDataCatalog.get_skin_model_path(sid), _base_tint)
		var need_rebuild: bool = _combat.apply_loadout(loadout, _visual_rig.get_rig_dict()) or rig_rebuilt
		if need_rebuild:
			_combat.rebuild_weapon_meshes(
				_visual_rig.get_hand_mount(),
				_visual_rig.get_back_mount(),
				_visual_rig.get_muzzle_marker(),
				_show_ranged,
				true,
				_visual_rig.is_skeletal(),
				_visual_rig.get_hip_mount()
			)


func apply_order(order_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> void:
	if is_dead:
		return
	if not EntityTags.is_valid_companion_order(order_id):
		return
	current_order = order_id
	if order_id == EntityTags.ORDER_HOLD:
		hold_position = world_pos if world_pos != Vector3.ZERO else global_position
	EventBus.companion_order_changed.emit(char_id, current_order)
