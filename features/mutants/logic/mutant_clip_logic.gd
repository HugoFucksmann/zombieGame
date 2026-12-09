class_name MutantClipLogic
extends RefCounted

## Lógica pura: traduce el estado de un mutado a una clave de animación (idle, walk, run, attack, press, crawl, down,
## death, getup, tumble). `MutantClipDriver` mapea cada clave a un clip concreto.

const KEYS: Array[String] = ["idle", "walk", "run", "attack", "press", "crawl", "down", "death", "getup", "tumble"]


static func clip_key(rec: MutantRecord, speed: float, clip_profile: StringName = &"common") -> String:
	var st: MutantStateMachine.AiState = rec.ai_state
	if rec.is_dead:
		return "death"
	if st == MutantStateMachine.AiState.KNOCKED_DOWN:
		return "down"
	if st == MutantStateMachine.AiState.GETTING_UP:
		return "getup"
	if MutantStateMachine.is_in_air_crossing(st):
		return "run" if rec.vault_graceful else "tumble"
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
