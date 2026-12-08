class_name ZombieStateMachine
extends RefCounted

## Máquina de estados pura para zombis (compatible con NEAR, MID y FAR).

enum AiState {
	IDLE = 0,
	WANDER = 1,
	INVESTIGATE = 2,
	CHASE = 3,
	ATTACK = 4,
	KNOCKED_DOWN = 5,
	GETTING_UP = 6,
	DEAD = 7,
	VAULTING = 8,
	CROSSING = 9,
	PIT_TRAPPED = 10,
}


static func can_move(state: AiState) -> bool:
	return state == AiState.WANDER or state == AiState.INVESTIGATE or state == AiState.CHASE


static func can_detect(state: AiState) -> bool:
	return (
		state != AiState.DEAD
		and state != AiState.KNOCKED_DOWN
		and state != AiState.GETTING_UP
		and state != AiState.VAULTING
		and state != AiState.CROSSING
		and state != AiState.PIT_TRAPPED
	)


static func is_in_air_crossing(state: AiState) -> bool:
	return state == AiState.VAULTING or state == AiState.CROSSING


static func state_name(state: AiState) -> String:
	match state:
		AiState.IDLE:
			return "Inactivo"
		AiState.WANDER:
			return "Deambulando"
		AiState.INVESTIGATE:
			return "Investigando"
		AiState.CHASE:
			return "Persiguiendo"
		AiState.ATTACK:
			return "Atacando"
		AiState.KNOCKED_DOWN:
			return "Derribado"
		AiState.GETTING_UP:
			return "Levantándose"
		AiState.DEAD:
			return "Muerto"
		AiState.VAULTING:
			return "Saltando"
		AiState.CROSSING:
			return "Cruzando"
		AiState.PIT_TRAPPED:
			return "En foso"
	return "?"
