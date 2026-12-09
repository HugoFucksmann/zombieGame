class_name ZombieClipLogic
extends RefCounted

## Lógica pura: traduce el estado de un zombi a una clave de animación (idle, walk, run, attack, press, crawl, down,
## death, getup, tumble). `ZombieClipDriver` mapea cada clave a un clip concreto.

const KEYS: Array[String] = ["idle", "walk", "run", "attack", "press", "crawl", "down", "death", "getup", "tumble"]


static func clip_key(rec: ZombieRecord, speed: float, clip_profile: StringName = &"common") -> String:
	var st: ZombieStateMachine.AiState = rec.ai_state
	if rec.is_dead:
		return "death"
	if st == ZombieStateMachine.AiState.KNOCKED_DOWN:
		return "down"
	if st == ZombieStateMachine.AiState.GETTING_UP:
		return "getup"
	if ZombieStateMachine.is_in_air_crossing(st):
		return "run" if rec.vault_graceful else "tumble"
	if rec.is_dismembered:
		return "crawl"
	if st == ZombieStateMachine.AiState.ATTACK:
		return "attack"
	if st == ZombieStateMachine.AiState.CHASE and rec.barrier_pressure_timer > 0.05:
		return "press"
	if clip_profile == &"crawler":
		return "crawl"
	if speed > 0.2:
		return "run" if st == ZombieStateMachine.AiState.CHASE else "walk"
	return "idle"
