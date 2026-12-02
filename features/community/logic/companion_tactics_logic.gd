class_name CompanionTacticsLogic
extends RefCounted

## Lógica táctica pura para acompañantes:
## - Puntuación de amenazas priorizando protección al líder, línea de tiro y rango real.
## - Selección de banda por arma y kiting/melee sin temblores.
## - Paso lateral ante obstrucción de línea de fuego aliada.


static func select_best_threat(
	self_pos: Vector3,
	leader_pos: Vector3,
	candidates: Array[Dictionary],
	current_target_id: StringName,
	max_scan_range: float,
	config: CompanionAiConfigData
) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -INF
	var max_sq: float = max_scan_range * max_scan_range

	for cand: Dictionary in candidates:
		var z_pos: Vector3 = cand.get("pos", Vector3.ZERO) as Vector3
		var self_dist_sq: float = SimLod.flat_distance_sq(self_pos, z_pos)
		if self_dist_sq > max_sq:
			continue

		var self_dist: float = sqrt(self_dist_sq)
		var leader_dist: float = sqrt(SimLod.flat_distance_sq(leader_pos, z_pos))
		var has_los: bool = bool(cand.get("has_los", false))
		var cand_id: StringName = cand.get("id", &"") as StringName

		var score: float = -self_dist * config.self_threat_weight
		score += config.los_bonus_score if has_los else -14.0

		if leader_dist <= config.leader_threat_radius:
			score += (config.leader_threat_radius - leader_dist) * config.leader_threat_weight

		if bool(cand.get("is_attacking", false)):
			score += config.attacker_bonus_score
		# Reparte objetivos: no todos sobre el mismo zombi (salvo que sea el propio fijado)
		if cand_id != current_target_id:
			score -= float(int(cand.get("claimed_by", 0))) * config.shared_target_penalty

		if current_target_id != &"" and cand_id == current_target_id:
			score += config.current_target_stickiness

		if score > best_score:
			best_score = score
			best = cand

	return best


static func compute_tactical_movement(
	ai_state: CompanionStateMachine.AiState,
	self_pos: Vector3,
	leader_pos: Vector3,
	leader_basis: Basis,
	formation_offset: Vector3,
	hold_pos: Vector3,
	threat_pos: Vector3,
	has_threat: bool,
	ideal_dist: float,
	kite_enter_dist: float,
	friendly_fire_blocked: bool,
	ff_sidestep_dir: float,
	walk_speed_mult: float,
	sprint_speed_mult: float,
	order_id: StringName,
	config: CompanionAiConfigData
) -> Dictionary:
	var formation_pos: Vector3 = leader_pos + (leader_basis * formation_offset)
	formation_pos.y = leader_pos.y
	var is_holding: bool = (order_id == EntityTags.ORDER_HOLD)
	var is_stealth: bool = (order_id == EntityTags.ORDER_STEALTH)
	var anchor_pos: Vector3 = hold_pos if is_holding else formation_pos
	var dist_to_anchor_sq: float = SimLod.flat_distance_sq(self_pos, anchor_pos)

	if ai_state == CompanionStateMachine.AiState.HOLD_POSITION:
		var to_hold: Vector3 = hold_pos - self_pos
		to_hold.y = 0.0
		var hold_dir: Vector3 = to_hold.normalized() if to_hold.length_squared() > 0.01 else Vector3.ZERO
		var look: Vector3 = MathUtils.flat_direction(threat_pos - self_pos) if has_threat else hold_dir
		return {
			"desired_dir": hold_dir if to_hold.length() > config.follow_stop_dist_idle else Vector3.ZERO,
			"speed_mult": walk_speed_mult,
			"look_dir": look,
			"goal_pos": hold_pos,
			"stop_dist": config.follow_stop_dist_idle,
			"is_crouching": false,
			"is_sprinting": false,
		}

	if not has_threat or ai_state == CompanionStateMachine.AiState.FOLLOW:
		var to_form: Vector3 = formation_pos - self_pos
		to_form.y = 0.0
		var d_form: float = to_form.length()
		var dir: Vector3 = (to_form / d_form) if d_form > config.follow_stop_dist_idle else Vector3.ZERO
		var catchup_thresh: float = config.sprint_catchup_dist * (1.35 if is_stealth else 1.0)
		var is_catchup: bool = d_form > catchup_thresh
		var spd: float = walk_speed_mult
		var crouch_now: bool = false
		if is_catchup:
			spd = sprint_speed_mult * config.sprint_catchup_mult
		elif is_stealth:
			spd = walk_speed_mult * config.stealth_speed_mult
			crouch_now = true
		return {
			"desired_dir": dir,
			"speed_mult": spd,
			"look_dir": dir,
			"goal_pos": formation_pos,
			"stop_dist": config.follow_stop_dist_idle,
			"is_crouching": crouch_now,
			"is_sprinting": is_catchup,
		}

	var to_threat: Vector3 = threat_pos - self_pos
	to_threat.y = 0.0
	var threat_dist: float = to_threat.length()
	var threat_dir: Vector3 = (to_threat / threat_dist) if threat_dist > 0.01 else Vector3.FORWARD
	var right_vec := Vector3(-threat_dir.z, 0.0, threat_dir.x)
	var sidestep_vec: Vector3 = right_vec * (ff_sidestep_dir * config.friendly_fire_sidestep_weight) if friendly_fire_blocked else Vector3.ZERO

	if ai_state == CompanionStateMachine.AiState.COMBAT_MELEE:
		return {
			"desired_dir": threat_dir,
			"speed_mult": walk_speed_mult * config.melee_push_speed_mult,
			"look_dir": threat_dir,
			"goal_pos": threat_pos,
			"stop_dist": 1.15,
			"is_crouching": false,
			"is_sprinting": false,
		}

	if ai_state == CompanionStateMachine.AiState.KITING or (ai_state == CompanionStateMachine.AiState.RELOADING and threat_dist <= kite_enter_dist + config.kite_hysteresis_margin):
		var away_dir: Vector3 = -threat_dir
		var to_anchor_dir: Vector3 = MathUtils.flat_direction(anchor_pos - self_pos)
		var leash_blend: float = 0.45 if dist_to_anchor_sq > 144.0 else 0.18
		var kite_dir: Vector3 = MathUtils.flat_direction(away_dir + to_anchor_dir * leash_blend + sidestep_vec)
		return {
			"desired_dir": kite_dir,
			"speed_mult": walk_speed_mult * config.kite_speed_mult,
			"look_dir": threat_dir,
			"goal_pos": self_pos + kite_dir * 3.0,
			"stop_dist": 0.25,
			"is_crouching": is_stealth,
			"is_sprinting": false,
		}

	# COMBAT_RANGED o RELOADING seguro: respeta ancla (hold_pos o formación) y banda del arma
	var move_vec := Vector3.ZERO
	var spd_mult: float = walk_speed_mult * (config.stealth_speed_mult if is_stealth else 1.0)
	var sprint_now: bool = false
	var crouch_combat: bool = is_stealth
	var anchor_dist: float = sqrt(dist_to_anchor_sq)
	var combat_catchup_thresh: float = config.sprint_catchup_dist * (1.35 if is_stealth else 1.0)
	if anchor_dist > config.follow_stop_dist_combat + 3.2:
		move_vec = MathUtils.flat_direction(anchor_pos - self_pos)
		if not is_holding and anchor_dist > combat_catchup_thresh:
			spd_mult = sprint_speed_mult * config.sprint_catchup_mult
			sprint_now = true
			crouch_combat = false
	elif threat_dist < ideal_dist - config.ranged_band_tolerance:
		move_vec = -threat_dir * 0.65
	elif threat_dist > ideal_dist + config.ranged_band_tolerance and dist_to_anchor_sq < 100.0:
		move_vec = threat_dir * 0.65

	if sidestep_vec.length_squared() > 0.01:
		move_vec = MathUtils.flat_direction(move_vec + sidestep_vec)

	return {
		"desired_dir": move_vec,
		"speed_mult": spd_mult,
		"look_dir": threat_dir,
		"goal_pos": anchor_pos,
		"stop_dist": config.follow_stop_dist_combat,
		"is_crouching": crouch_combat,
		"is_sprinting": sprint_now,
	}


static func pick_friendly_fire_sidestep(
	current_dir: float,
	commit_timer: float,
	char_id: StringName,
	left_blocked: bool,
	right_blocked: bool
) -> float:
	var fallback: float = 1.0 if (posmod(char_id.hash(), 2) == 0) else -1.0
	return SteeringNavUtils.pick_clear_turn_dir(left_blocked, right_blocked, current_dir, commit_timer, fallback)
