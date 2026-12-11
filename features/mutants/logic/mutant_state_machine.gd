class_name MutantStateMachine
extends RefCounted

## Máquina de estados pura para mutados (compatible con NEAR, MID y FAR).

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
	PILED = 11,     ## Parte de una pila contra un muro (cuerpo o escalón): quieto, lo coloca `MutantPileLogic`.
	ANCHORED = 12,  ## Agarrado del borde de un muro para que otros trepen por él (rol ancla).
	BITING = 13,    ## Agarrado a su víctima mordiéndola (`MutantGrabLogic`): quieto, pegado a ella.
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
		and not is_held(state)
	)


## En una pila (cuerpo, escalón o ancla): sin IA propia ni física; su posición la decide `MutantPileLogic`.
static func is_held(state: AiState) -> bool:
	return state == AiState.PILED or state == AiState.ANCHORED


static func is_in_air_crossing(state: AiState) -> bool:
	return state == AiState.VAULTING or state == AiState.CROSSING
