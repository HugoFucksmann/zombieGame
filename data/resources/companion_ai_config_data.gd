class_name CompanionAiConfigData
extends Resource

## Parámetros tácticos de IA de acompañantes: escaneo de amenazas, bandas por arma,
## histéresis de kiting/melee, formación/separación, fuego amigo, atasco y salto.
## Editable en el Inspector sin tocar lógica.

@export_group("Escaneo y Amenazas")
@export var threat_scan_interval: float = 0.18
@export var max_engage_range_cap: float = 48.0
@export var los_bonus_score: float = 28.0
@export var leader_threat_radius: float = 12.0
@export var leader_threat_weight: float = 3.2
@export var self_threat_weight: float = 2.0
@export var current_target_stickiness: float = 4.5
## Los mutados que aún no notaron a nadie solo se engagan dentro de este radio (defensa propia); más lejos se ignoran.
@export var unalerted_engage_radius: float = 3.5
## Bonus de puntuación para un mutado que está atacando en ese momento (amenaza inmediata).
@export var attacker_bonus_score: float = 12.0
## Penalización por cada otro compañero que ya fijó a ese mutado: reparte los objetivos.
@export var shared_target_penalty: float = 6.0

@export_group("Bandas por Arma e Histéresis")
@export var sniper_ideal_dist: float = 16.0
@export var sniper_kite_enter_dist: float = 6.5
@export var rifle_ideal_dist: float = 11.0
@export var rifle_kite_enter_dist: float = 4.8
@export var smg_pistol_ideal_dist: float = 7.5
@export var smg_pistol_kite_enter_dist: float = 3.6
@export var shotgun_ideal_dist: float = 4.2
@export var shotgun_kite_enter_dist: float = 2.3
@export var kite_hysteresis_margin: float = 2.0
@export var melee_enter_margin: float = 0.45
@export var melee_hysteresis_margin: float = 1.6
@export var mode_commit_sec: float = 0.48
@export var ranged_band_tolerance: float = 2.0
@export var kite_speed_mult: float = 0.92
@export var melee_push_speed_mult: float = 1.12
@export var melee_aggro_range: float = 11.0

@export_group("Formación, Separación y Fuego Amigo")
@export var follow_stop_dist_idle: float = 1.15
@export var follow_stop_dist_combat: float = 2.20
@export var sprint_catchup_dist: float = 5.50
@export var sprint_catchup_mult: float = 1.28
@export var emergency_teleport_dist: float = 26.0
@export var leader_separation_radius: float = 1.65
@export var ally_separation_radius: float = 1.55
@export var separation_weight: float = 2.40
@export var friendly_fire_check_dist: float = 9.0
@export var friendly_fire_cone_half_width: float = 0.75
@export var friendly_fire_sidestep_commit_sec: float = 0.40
@export var friendly_fire_sidestep_weight: float = 1.35

@export_group("Sigilo de Acompañantes")
@export var stealth_speed_mult: float = 0.58
@export var quiet_weapon_noise_threshold: float = 15.0
@export var stealth_self_defense_margin: float = 2.5

@export_group("Evasión, Atasco y Salto")
@export var avoid_commit_duration: float = 0.62
@export var avoid_steer_weight: float = 1.65
@export var trap_avoid_margin: float = 0.65
@export var trap_avoid_lookahead: float = 2.20
@export var trap_avoid_weight: float = 2.60
@export var stuck_timeout_sec: float = 0.95
@export var stuck_min_progress: float = 0.40
@export var stuck_escape_duration: float = 0.85
@export var vault_duration: float = 0.48
@export var vault_arc_height: float = 0.58
@export var vault_cooldown_sec: float = 1.10
@export var auto_medkit_hp_ratio: float = 0.45
@export var auto_medkit_cooldown: float = 4.0


func get_weapon_band(category: int, eff_max_range: float) -> Dictionary:
	var ideal_dist: float = rifle_ideal_dist
	var kite_dist: float = rifle_kite_enter_dist
	match category:
		RangedWeaponData.WeaponCategory.SNIPER, RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
			ideal_dist = sniper_ideal_dist
			kite_dist = sniper_kite_enter_dist
		RangedWeaponData.WeaponCategory.SHOTGUN:
			ideal_dist = shotgun_ideal_dist
			kite_dist = shotgun_kite_enter_dist
		RangedWeaponData.WeaponCategory.PISTOL, RangedWeaponData.WeaponCategory.SMG:
			ideal_dist = smg_pistol_ideal_dist
			kite_dist = smg_pistol_kite_enter_dist
		_:
			ideal_dist = rifle_ideal_dist
			kite_dist = rifle_kite_enter_dist

	var engage_range: float = clampf(eff_max_range, 5.0, max_engage_range_cap)
	return {
		"ideal_dist": minf(ideal_dist, engage_range * 0.8),
		"kite_enter_dist": kite_dist,
		"engage_range": engage_range,
	}
