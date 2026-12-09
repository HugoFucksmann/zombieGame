class_name CompanionStateMachine
extends RefCounted

## Máquina de estados explícita para acompañantes con guardas de acción
## e histéresis en transiciones entre combate a distancia, kiting y cuerpo a cuerpo.

enum AiState {
	FOLLOW = 0,
	HOLD_POSITION = 1,
	COMBAT_RANGED = 2,
	KITING = 3,
	COMBAT_MELEE = 4,
	RELOADING = 5,
	VAULTING = 6,
	DEAD = 7,
}


static func can_move(state: AiState) -> bool:
	return state != AiState.DEAD and state != AiState.VAULTING


static func can_shoot(state: AiState) -> bool:
	return state == AiState.COMBAT_RANGED or state == AiState.KITING


static func can_melee(state: AiState) -> bool:
	return state == AiState.COMBAT_MELEE


static func can_vault(state: AiState) -> bool:
	return state != AiState.DEAD and state != AiState.VAULTING


static func is_combat_state(state: AiState) -> bool:
	return (
		state == AiState.COMBAT_RANGED
		or state == AiState.KITING
		or state == AiState.COMBAT_MELEE
		or state == AiState.RELOADING
	)


static func resolve_next_state(
	current_state: AiState,
	has_threat: bool,
	threat_dist: float,
	has_los: bool,
	has_ranged_weapon: bool,
	mag_ammo: int,
	reserve_ammo: int,
	is_reloading: bool,
	melee_range: float,
	kite_enter_dist: float,
	engage_range: float,
	mode_commit_timer: float,
	order_id: StringName,
	config: CompanionAiConfigData,
	weapon_is_quiet: bool = false
) -> AiState:
	if current_state == AiState.DEAD or current_state == AiState.VAULTING:
		return current_state

	var base_idle: AiState = AiState.HOLD_POSITION if order_id == EntityTags.ORDER_HOLD else AiState.FOLLOW
	if not has_threat:
		return base_idle

	var is_stealth: bool = (order_id == EntityTags.ORDER_STEALTH)
	var melee_enter: float = melee_range + config.melee_enter_margin
	var melee_exit: float = melee_enter + config.melee_hysteresis_margin
	var stealth_defense_range: float = melee_enter + (config.stealth_self_defense_margin if is_stealth else 0.0)
	var kite_enter: float = maxf(melee_enter + 0.35, kite_enter_dist)
	var kite_exit: float = kite_enter + config.kite_hysteresis_margin
	var has_any_ammo: bool = has_ranged_weapon and (mag_ammo > 0 or reserve_ammo > 0 or is_reloading)

	# Defensa melee inmediata si el mutado está encima (o dentro del margen defensivo en sigilo)
	if threat_dist <= stealth_defense_range:
		return AiState.COMBAT_MELEE

	if is_reloading:
		return AiState.RELOADING

	if not has_any_ammo:
		if is_stealth:
			if current_state == AiState.COMBAT_MELEE and threat_dist < melee_exit + config.stealth_self_defense_margin:
				return AiState.COMBAT_MELEE
			return base_idle
		if order_id == EntityTags.ORDER_HOLD and threat_dist > melee_exit + 1.5:
			return AiState.HOLD_POSITION
		return AiState.COMBAT_MELEE

	# Histéresis para salir de melee hacia distancia
	if current_state == AiState.COMBAT_MELEE:
		if threat_dist < melee_exit or (mode_commit_timer > 0.0 and threat_dist <= melee_exit + 0.75):
			return AiState.COMBAT_MELEE

	# En orden de sigilo con arma ruidosa: contiene disparos a distancia salvo emergencia de kiting cercano
	if is_stealth and not weapon_is_quiet:
		if has_los and current_state == AiState.KITING and (threat_dist < kite_exit or mode_commit_timer > 0.0):
			return AiState.KITING
		if has_los and threat_dist <= kite_enter:
			return AiState.KITING
		return base_idle

	# Combate a distancia y kiting con histéresis
	if has_los and threat_dist <= engage_range:
		if current_state == AiState.KITING:
			if threat_dist < kite_exit or mode_commit_timer > 0.0:
				return AiState.KITING
			return AiState.COMBAT_RANGED
		if threat_dist <= kite_enter:
			return AiState.KITING
		return AiState.COMBAT_RANGED

	return base_idle
