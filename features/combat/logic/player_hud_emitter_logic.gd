class_name PlayerHudEmitterLogic
extends RefCounted

## Control de frecuencia y diffing para snapshots de HUD y postura del jugador.
## Evita emitir eventos redundantes cada frame cuando los valores visibles no cambian.

const HEARTBEAT_SEC: float = 0.25

var _hud_key: Array = []
var _stance_key: Array = []
var _heartbeat: float = 0.0


func reset() -> void:
	_hud_key.clear()
	_stance_key.clear()
	_heartbeat = 0.0


func force_next_emit() -> void:
	_hud_key.clear()
	_stance_key.clear()
	_heartbeat = HEARTBEAT_SEC


func evaluate_updates(hud_key: Array, stance_key: Array, delta: float = 0.0) -> Dictionary:
	_heartbeat += maxf(0.0, delta)
	var force: bool = _heartbeat >= HEARTBEAT_SEC
	var emit_hud: bool = force or (hud_key != _hud_key)
	if emit_hud:
		_hud_key = hud_key
	var emit_stance: bool = force or (stance_key != _stance_key)
	if emit_stance:
		_stance_key = stance_key
	if force:
		_heartbeat = 0.0
	return {
		"emit_hud": emit_hud,
		"emit_stance": emit_stance,
	}


func evaluate_player_snapshot(
	entity_id: StringName,
	health: HealthLogic,
	stamina: StaminaLogic,
	dodge: DodgeLogic,
	arsenal: PlayerArsenalLogic,
	is_aiming: bool,
	is_crouching: bool,
	flashlight_on: bool,
	delta: float = 0.0
) -> Dictionary:
	var weapon: RangedWeaponLogic = arsenal.active_ranged()
	var melee: MeleeWeaponLogic = arsenal.active_melee()
	var ammo_cnt: int = weapon.current_ammo if weapon != null else 0
	var max_ammo_cnt: int = weapon.effective_magazine_size if weapon != null else 0
	var res: int = arsenal.get_reserve(weapon.data.weapon_id) if weapon != null else 0
	var reloading_now: bool = weapon.is_reloading if weapon != null else false
	var reload_prog: float = weapon.get_reload_progress() if weapon != null else 0.0
	var active_slot: int = arsenal.active_ranged_index if arsenal.has_ranged_equipped() else -1
	var reticle_val: int = weapon.data.reticle_type if weapon != null else 0
	var ranged_name_val: String = weapon.data.display_name if weapon != null else ""
	var melee_name_val: String = melee.data.display_name if melee != null else ""
	var aiming_active: bool = is_aiming and weapon != null

	var hud_key: Array = [
		entity_id,
		health.current_hp,
		health.max_hp,
		snappedf(stamina.current_stamina, 0.5),
		stamina.max_stamina,
		ammo_cnt,
		max_ammo_cnt,
		res,
		arsenal.medkits,
		arsenal.ranged_slots.size(),
		active_slot,
		reloading_now,
		int(roundf(reload_prog * 50.0)),
		aiming_active,
		reticle_val,
		ranged_name_val,
		melee_name_val,
	]
	var dodge_ready_ratio: float = PlayerLocomotionLogic.compute_dodge_ready_ratio(dodge)
	var stance_key: Array = [entity_id, is_crouching, flashlight_on, int(roundf(dodge_ready_ratio * 100.0))]
	var eval: Dictionary = evaluate_updates(hud_key, stance_key, delta)
	return {
		"emit_hud": bool(eval["emit_hud"]),
		"emit_stance": bool(eval["emit_stance"]),
		"current_hp": health.current_hp,
		"max_hp": health.max_hp,
		"current_stamina": stamina.current_stamina,
		"max_stamina": stamina.max_stamina,
		"ammo": ammo_cnt,
		"max_ammo": max_ammo_cnt,
		"reserve_ammo": res,
		"medkits": arsenal.medkits,
		"ranged_slot_count": arsenal.ranged_slots.size(),
		"active_ranged_slot": active_slot,
		"is_reloading": reloading_now,
		"reload_progress": reload_prog,
		"is_aiming": aiming_active,
		"reticle_type": reticle_val,
		"ranged_name": ranged_name_val,
		"melee_name": melee_name_val,
		"dodge_ready_ratio": dodge_ready_ratio,
	}
