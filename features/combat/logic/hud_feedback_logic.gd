class_name HudFeedbackLogic
extends RefCounted

## Estado puro del feedback visual de combate en HUD (sin nodos ni shaders):
## - Seguimiento de caída de vida -> intensidad de viñeta de daño y baja salud.
## - Ventana temporal de confirmación de impacto/baja para la retícula.
## - Decaimiento por frame de bloom, flash de impacto y giro de recarga.

const HIT_VIGNETTE_DECAY: float = 2.2
const HIT_FLASH_DECAY: float = 6.0
const SHOT_BLOOM_DECAY: float = 4.5
const RELOAD_SPIN_SPEED: float = 6.8
const LOW_HP_THRESHOLD: float = 0.35
const KILL_TARGET_WINDOW_MS: int = 100
const KILL_SHOT_WINDOW_MS: int = 50
const BASE_SIEGE_ALERT_COOLDOWN_MS: int = 5000
const BASE_DESTROY_ALERT_COOLDOWN_MS: int = 1800
const HEADSHOT_SAME_SHOT_MS: int = 40

var active_entity_id: StringName = &""
var last_hp: float = -1.0
var hit_vignette_alpha: float = 0.0
var low_hp_intensity: float = 0.0
var horde_intensity_target: float = 0.0
var horde_intensity: float = 0.0

var hit_flash: float = 0.0
var hit_killed: bool = false
## El último impacto fue en la cabeza (marca distinta en la retícula).
var hit_headshot: bool = false
var _last_headshot_ms: int = -10000
var shot_bloom: float = 0.0
var reload_spin: float = 0.0

var _last_hit_target: StringName = &""
var _last_hit_ms: int = -10000
var _last_shot_ms: int = -10000
var _last_base_damage_alert_ms: int = -100000
var _last_base_destroy_alert_ms: int = -100000


func reset() -> void:
	active_entity_id = &""
	last_hp = -1.0
	hit_vignette_alpha = 0.0
	low_hp_intensity = 0.0
	horde_intensity_target = 0.0
	horde_intensity = 0.0
	hit_headshot = false
	_last_headshot_ms = -10000
	hit_flash = 0.0
	hit_killed = false
	shot_bloom = 0.0
	reload_spin = 0.0
	_last_hit_target = &""
	_last_hit_ms = -10000
	_last_shot_ms = -10000
	_last_base_damage_alert_ms = -100000
	_last_base_destroy_alert_ms = -100000


func record_horde_proximity(intensity: float) -> void:
	horde_intensity_target = clampf(intensity, 0.0, 1.0)


func is_player_entity(entity_id: StringName, fallback_active_id: StringName = &"") -> bool:
	if active_entity_id != &"":
		return entity_id == active_entity_id
	return fallback_active_id == &"" or entity_id == fallback_active_id


func record_vitals(entity_id: StringName, hp: float, max_hp: float) -> void:
	if entity_id != active_entity_id:
		active_entity_id = entity_id
		last_hp = hp
	elif last_hp > hp + 0.5:
		hit_vignette_alpha = 1.0
	last_hp = hp

	var hp_ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	low_hp_intensity = clampf((LOW_HP_THRESHOLD - hp_ratio) / LOW_HP_THRESHOLD, 0.0, 1.0)


func record_shot(shooter_id: StringName, now_ms: int, fallback_active_id: StringName = &"") -> bool:
	if shooter_id == &"" or not is_player_entity(shooter_id, fallback_active_id):
		return false
	_last_shot_ms = now_ms
	shot_bloom = minf(1.0, shot_bloom + 0.45)
	return true


func record_damage(
	target_id: StringName,
	amount: float,
	source_id: StringName,
	now_ms: int,
	fallback_active_id: StringName = &""
) -> bool:
	if amount <= 0.0 or target_id == source_id:
		return false
	if source_id == &"" or not is_player_entity(source_id, fallback_active_id):
		return false
	_last_hit_target = target_id
	_last_hit_ms = now_ms
	hit_killed = false
	# El aviso de headshot puede llegar justo antes que el daño del mismo disparo: no se borra en ese caso.
	if now_ms - _last_headshot_ms > HEADSHOT_SAME_SHOT_MS:
		hit_headshot = false
	hit_flash = 1.0
	return true


func record_mid_hit(shooter_id: StringName, fallback_active_id: StringName = &"") -> bool:
	if shooter_id == &"" or not is_player_entity(shooter_id, fallback_active_id):
		return false
	hit_flash = 1.0
	return true


func record_headshot(shooter_id: StringName, now_ms: int, fallback_active_id: StringName = &"") -> bool:
	if shooter_id == &"" or not is_player_entity(shooter_id, fallback_active_id):
		return false
	_last_headshot_ms = now_ms
	hit_headshot = true
	hit_flash = 1.0
	return true


func record_kill_confirmed(target_id: StringName, amount: float, killed: bool, now_ms: int) -> bool:
	if amount <= 0.0 or not killed:
		return false
	var is_recent_target: bool = (target_id == _last_hit_target) and (now_ms - _last_hit_ms <= KILL_TARGET_WINDOW_MS)
	var is_recent_shot: bool = (now_ms - _last_shot_ms <= KILL_SHOT_WINDOW_MS)
	if is_recent_target or is_recent_shot:
		hit_killed = true
		hit_flash = 1.0
		return true
	return false


func step(delta: float, is_reloading: bool) -> bool:
	var dt: float = maxf(0.0, delta)
	if hit_vignette_alpha > 0.0:
		hit_vignette_alpha = maxf(0.0, hit_vignette_alpha - dt * HIT_VIGNETTE_DECAY)
	horde_intensity = MathUtils.damp_float(horde_intensity, horde_intensity_target, 5.5, dt)

	var reticle_dirty: bool = false
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - dt * HIT_FLASH_DECAY)
		if hit_flash <= 0.0:
			hit_killed = false
			hit_headshot = false
		reticle_dirty = true
	if shot_bloom > 0.0:
		shot_bloom = maxf(0.0, shot_bloom - dt * SHOT_BLOOM_DECAY)
		reticle_dirty = true
	if is_reloading:
		reload_spin += dt * RELOAD_SPIN_SPEED
		reticle_dirty = true
	return reticle_dirty


func evaluate_base_damage_alert(source_id: StringName, now_ms: int) -> String:
	if source_id == &"trap_wear" or source_id == &"player_demolish":
		return ""
	if now_ms - _last_base_damage_alert_ms < BASE_SIEGE_ALERT_COOLDOWN_MS:
		return ""
	_last_base_damage_alert_ms = now_ms
	return "¡La base está bajo ataque!"


func evaluate_base_destroyed_alert(_piece_id: StringName, source_id: StringName, now_ms: int) -> String:
	if source_id == &"player_demolish":
		return ""
	if now_ms - _last_base_destroy_alert_ms < BASE_DESTROY_ALERT_COOLDOWN_MS:
		return ""
	_last_base_destroy_alert_ms = now_ms
	if source_id == &"trap_wear":
		return "Trampa de la base agotada"
	_last_base_damage_alert_ms = now_ms
	return "¡Estructura de la base destruida!"
