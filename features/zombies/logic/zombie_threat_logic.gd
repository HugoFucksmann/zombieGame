class_name ZombieThreatLogic
extends RefCounted

## Lógica pura de escalado dinámico de amenaza por día de mundo, nivel del superviviente activo y fase nocturna.
## Compartida entre la simulación en tiempo real (`ZombieSimLogic`, `ZombieChunkDirectorLogic`, `ZombieAiLogic`)
## y el simulador de balance (`tests/tools/balance_simulator.gd`) como fuente única de cálculo.


static func compute_hybrid_threat(
	day_count: int,
	player_level: int,
	max_player_level: int,
	config: ZombieHordeConfigData = null
) -> float:
	var cfg: ZombieHordeConfigData = config if config != null else ZombieHordeConfigData.new()
	if not cfg.threat_scaling_enabled:
		return 0.0
	var eff_d: float = float(maxi(0, day_count - 1))
	var eff_l: float = float(maxi(0, player_level - 1))
	var half_life: float = maxf(1.0, cfg.threat_day_half_life)
	var t_day: float = (eff_d / (eff_d + half_life)) * maxf(0.0, cfg.threat_day_max_contrib)
	var level_span: float = maxf(1.0, float(maxi(2, max_player_level) - 1))
	var t_lvl: float = clampf(eff_l / level_span, 0.0, 1.5)
	return maxf(0.0, cfg.threat_day_weight * t_day + cfg.threat_level_weight * t_lvl)


static func compute_scaling(
	day_count: int,
	player_level: int,
	max_player_level: int,
	is_night: bool,
	config: ZombieHordeConfigData = null
) -> Dictionary:
	var cfg: ZombieHordeConfigData = config if config != null else ZombieHordeConfigData.new()
	var threat: float = compute_hybrid_threat(day_count, player_level, max_player_level, cfg)
	if not cfg.threat_scaling_enabled:
		return {
			"threat": 0.0,
			"base_hp_mult": 1.0,
			"base_dmg_mult": 1.0,
			"base_spd_mult": 1.0,
			"night_hp_mult": 1.0,
			"night_dmg_mult": 1.0,
			"night_spd_mult": 1.0,
			"hp_mult": 1.0,
			"dmg_mult": 1.0,
			"spd_mult": 1.0,
			"special_weight_mult": 1.0,
		}
	var base_hp_mult: float = 1.0 + cfg.threat_hp_scale * pow(threat, cfg.threat_hp_exponent)
	var base_dmg_mult: float = 1.0 + cfg.threat_dmg_scale * pow(threat, cfg.threat_dmg_exponent)
	var spd_cap: float = maxf(1.0, cfg.threat_spd_max_mult)
	var base_spd_mult: float = minf(spd_cap, 1.0 + cfg.threat_spd_scale * threat)
	var night_hp: float = cfg.night_hp_mult if is_night else 1.0
	var night_dmg: float = cfg.night_dmg_mult if is_night else 1.0
	var night_spd: float = cfg.night_spd_mult if is_night else 1.0
	return {
		"threat": threat,
		"base_hp_mult": base_hp_mult,
		"base_dmg_mult": base_dmg_mult,
		"base_spd_mult": base_spd_mult,
		"night_hp_mult": night_hp,
		"night_dmg_mult": night_dmg,
		"night_spd_mult": night_spd,
		"hp_mult": base_hp_mult * night_hp,
		"dmg_mult": base_dmg_mult * night_dmg,
		"spd_mult": minf(spd_cap, base_spd_mult * night_spd),
		"special_weight_mult": 1.0 + threat * maxf(0.0, cfg.threat_special_ratio_boost),
	}


static func resolve_archetype_ratios(
	danger_tier: int,
	threat_factor: float,
	config: ZombieHordeConfigData,
	has_tank: bool,
	has_crawler: bool,
	has_long: bool
) -> Dictionary:
	var cfg: ZombieHordeConfigData = config if config != null else ZombieHordeConfigData.new()
	var special_mult: float = 1.0 + maxf(0.0, threat_factor) * maxf(0.0, cfg.threat_special_ratio_boost) if cfg.threat_scaling_enabled else 1.0
	var tank_r: float = clampf((cfg.chunk_tank_ratio_base + float(danger_tier) * cfg.chunk_tank_ratio_per_tier) * special_mult, 0.0, 0.35) if has_tank else 0.0
	var crawler_r: float = clampf((cfg.chunk_crawler_ratio_base + float(danger_tier) * cfg.chunk_crawler_ratio_per_tier) * special_mult, 0.0, 0.35) if has_crawler else 0.0
	var long_r: float = clampf((cfg.chunk_long_ratio_base + float(danger_tier) * cfg.chunk_long_ratio_per_tier) * special_mult, 0.0, 0.35) if has_long else 0.0
	var total_special: float = tank_r + crawler_r + long_r
	if total_special > 0.75:
		var scale: float = 0.75 / total_special
		tank_r *= scale
		crawler_r *= scale
		long_r *= scale
		total_special = 0.75
	var common_r: float = maxf(0.0, 1.0 - total_special)
	return {
		"common": common_r,
		"tank": tank_r,
		"crawler": crawler_r,
		"long": long_r,
	}
