class_name MutantClipLogic
extends RefCounted

## Lógica pura: traduce el estado de un mutado a una clave de animación (idle, walk, run, attack, bite, press, crawl, down,
## death, getup, tumble, vault, mantle, ladder, drop, pile, brace). `MutantClipDriver` mapea cada clave a un clip concreto.

## Desnivel (m) a partir del cual una caída controlada se anima como caída dura (coincide con `hard_fall_height`).
const HARD_DROP_M: float = 1.3
const KEYS: Array[String] = ["idle", "walk", "run", "attack", "bite", "press", "crawl", "down", "death", "getup", "tumble", "vault", "mantle", "ladder", "drop", "pile", "brace"]


static func clip_key(rec: MutantRecord, speed: float, clip_profile: StringName = &"common") -> String:
	var st: MutantStateMachine.AiState = rec.ai_state
	if rec.is_dead:
		return "death"
	if st == MutantStateMachine.AiState.KNOCKED_DOWN:
		return "down"
	if st == MutantStateMachine.AiState.GETTING_UP:
		return "getup"
	# En una pila: los cuerpos se retuercen tumbados, el escalón empuja el muro y el ancla cuelga del borde.
	if st == MutantStateMachine.AiState.PILED:
		return "press" if rec.pile_role == MutantRecord.PileRole.BRACE else "pile"
	if st == MutantStateMachine.AiState.ANCHORED:
		return "brace"
	if MutantStateMachine.is_in_air_crossing(st):
		match rec.traversal.style:
			TraversalMotion.Style.TUMBLE:
				return "tumble"
			TraversalMotion.Style.MANTLE:
				return "mantle"
			TraversalMotion.Style.LADDER:
				return "ladder"
			TraversalMotion.Style.DROP:
				# El clip termina en el suelo (caída dura que derriba); una caída corta se aterriza corriendo.
				return "drop" if rec.traversal.start.y - rec.traversal.end.y > HARD_DROP_M else "run"
			TraversalMotion.Style.ARC:
				return "vault"
		return "run"
	if st == MutantStateMachine.AiState.BITING:
		return "bite"
	if rec.is_dismembered:
		return "crawl"
	if st == MutantStateMachine.AiState.ATTACK:
		return "attack"
	if st == MutantStateMachine.AiState.CHASE and rec.barrier_pressure_timer > 0.05:
		return "press"
	if clip_profile == &"crawler":
		return "crawl"
	if speed > 0.2:
		return "run" if st == MutantStateMachine.AiState.CHASE else "walk"
	return "idle"
