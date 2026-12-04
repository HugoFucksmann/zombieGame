extends SceneTree

## Simulador independiente de balance y calibración (no modifica .tres ni lógica de producción).
## Uso headless en Godot:
##   godot --headless --script res://tests/tools/balance_simulator.gd

const ROLL_SAMPLES: int = 25000
const PROPOSED_HEADSHOT_MULT: float = 3.0
const PROPOSED_KNIFE_DMG: float = 25.0
const PROPOSED_KNIFE_CD: float = 0.48
const PROPOSED_KNIFE_STAMINA: float = 14.0
const PROPOSED_KNIFE_IK: float = 0.0
const PROPOSED_CROWBAR_DMG: float = 36.0
const PROPOSED_CROWBAR_CD: float = 0.55
const PROPOSED_CROWBAR_STAMINA: float = 16.0
const PROPOSED_PISTOL_DMG: float = 34.0
const PROPOSED_PISTOL_RATE: float = 4.2
const PROPOSED_PISTOL_RELOAD: float = 1.35

const PROPOSED_XP_BASE: int = 260
const PROPOSED_XP_STEP: int = 180
const PROPOSED_XP_QUAD: int = 42


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var config: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var melee_map: Dictionary = GameDataCatalog.load_melee_weapon_map()
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var common := load("res://data/zombies/common_zombie.tres") as ZombieArchetypeData
	var tank := load("res://data/zombies/tank_zombie.tres") as ZombieArchetypeData

	print("================================================================================")
	print(" SIMULADOR DE BALANCE - FASE 2 (Solo lectura sobre .tres actuales)")
	print("================================================================================")

	_sim_dice_rolls(config)
	_sim_level1_combat(config, melee_map, ranged_map, common)
	_sim_xp_curve(config, common, tank)
	_sim_endgame_hybrid(config, melee_map, ranged_map, common, tank)

	print("================================================================================")
	quit(0)


func _sim_dice_rolls(config: ProgressionConfigData) -> void:
	print("\n[1] TIRADA INICIAL DE ATRIBUTOS (N = %d personajes)" % ROLL_SAMPLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612

	var cur_stats: Dictionary = _sample_roll_distribution(rng, false)
	var prop_stats: Dictionary = _sample_roll_distribution(rng, true)

	print("  Actual (4d6 drop lowest, 3..18): media=%.2f | P(>=15)=%.1f%% | P(>=18)=%.2f%% | P(Total>=75)=%.1f%% | P(Total>=85)=%.2f%%" % [
		float(cur_stats["mean"]),
		float(cur_stats["p15"]),
		float(cur_stats["p18"]),
		float(cur_stats["t75"]),
		float(cur_stats["t85"]),
	])
	print("  Propuesta (3d6 + overdrive raro, 3..20): media=%.2f | P(>=15)=%.1f%% | P(>=18)=%.2f%% | P(20)=%.2f%% | P(Total>=75)=%.1f%% | P(Total>=85)=%.2f%%" % [
		float(prop_stats["mean"]),
		float(prop_stats["p15"]),
		float(prop_stats["p18"]),
		float(prop_stats["p20"]),
		float(prop_stats["t75"]),
		float(prop_stats["t85"]),
	])

	var sample_rolls: Array[int] = [4, 10, 16, 18, 20]
	print("  Impacto Lv 1 por tirada (Actual vs Propuesta con mayor amplitud):")
	for r: int in sample_rolls:
		if r <= 18:
			var cur_hp: float = config.base_max_hp + float(r - config.stat_roll_neutral) * config.hp_per_roll_point
			var cur_stam: float = config.base_max_stamina + float(r - config.stat_roll_neutral) * config.stamina_per_roll_point
			var cur_mob: float = 1.0 + float(r - config.stat_roll_neutral) * config.mobility_per_roll_point
			var prop_hp: float = 110.0 + float(r - 10) * 4.5
			var prop_stam: float = 105.0 + float(r - 10) * 4.5
			var prop_mob: float = 1.0 + float(r - 10) * 0.03
			print("    Roll %2d -> Actual: HP %.0f, Stam %.0f, Mob x%.2f | Propuesta: HP %.0f, Stam %.0f, Mob x%.2f" % [
				r, cur_hp, cur_stam, cur_mob, prop_hp, prop_stam, prop_mob
			])
		else:
			var prop_hp20: float = 110.0 + float(r - 10) * 4.5
			var prop_stam20: float = 105.0 + float(r - 10) * 4.5
			var prop_mob20: float = 1.0 + float(r - 10) * 0.03
			print("    Roll %2d -> Actual: N/A (max 18)                    | Propuesta: HP %.0f, Stam %.0f, Mob x%.2f" % [
				r, prop_hp20, prop_stam20, prop_mob20
			])


func _sample_roll_distribution(rng: RandomNumberGenerator, proposed: bool) -> Dictionary:
	var sum_vals: float = 0.0
	var count_vals: int = 0
	var c15: int = 0
	var c18: int = 0
	var c20: int = 0
	var t75: int = 0
	var t85: int = 0

	for _i: int in ROLL_SAMPLES:
		var total: int = 0
		for _s: int in 6:
			var val: int = _roll_proposed_stat(rng) if proposed else StatDefinitionData.roll_4d6_drop_lowest(rng)
			sum_vals += float(val)
			count_vals += 1
			total += val
			if val >= 15:
				c15 += 1
			if val >= 18:
				c18 += 1
			if val >= 20:
				c20 += 1
		if total >= 75:
			t75 += 1
		if total >= 85:
			t85 += 1

	var cf: float = maxf(1.0, float(count_vals))
	var sf: float = maxf(1.0, float(ROLL_SAMPLES))
	return {
		"mean": sum_vals / cf,
		"p15": float(c15) / cf * 100.0,
		"p18": float(c18) / cf * 100.0,
		"p20": float(c20) / cf * 100.0,
		"t75": float(t75) / sf * 100.0,
		"t85": float(t85) / sf * 100.0,
	}


func _roll_proposed_stat(rng: RandomNumberGenerator) -> int:
	var s: int = rng.randi_range(1, 6) + rng.randi_range(1, 6) + rng.randi_range(1, 6)
	if s >= 15 and rng.randf() < 0.30:
		s += 1
		if s >= 17 and rng.randf() < 0.25:
			s += 1
			if s >= 19 and rng.randf() < 0.20:
				s += 1
	return clampi(s, 3, 20)


func _sim_level1_combat(
	config: ProgressionConfigData,
	melee_map: Dictionary,
	ranged_map: Dictionary,
	common: ZombieArchetypeData
) -> void:
	print("\n[2] COMBATE INICIAL LV 1 / DIA 1 (Zombi Comun = %.0f HP, %.1f dmg cada %.2fs)" % [
		common.max_hp, common.attack_damage, common.attack_cooldown
	])

	var knife: MeleeWeaponData = melee_map.get(&"combat_knife", null) as MeleeWeaponData
	var crowbar: MeleeWeaponData = melee_map.get(&"crowbar", null) as MeleeWeaponData
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData

	if knife != null:
		var cur_k_hits: int = ceili(common.max_hp / knife.damage)
		var cur_k_exp: float = _expected_hits_with_ik(cur_k_hits, knife.instant_kill_chance)
		print("  Cuchillo ACTUAL     : dmg=%.0f, IK=%.0f%%, cd=%.2fs, stam=%.0f -> %d golpes max (%.2f prom) | %.2fs TTK | %.1f stam/zombi" % [
			knife.damage, knife.instant_kill_chance * 100.0, knife.cooldown, knife.stamina_cost,
			cur_k_hits, cur_k_exp, (cur_k_exp - 1.0) * knife.cooldown, cur_k_exp * knife.stamina_cost
		])

	var prop_k_hits: int = ceili(common.max_hp / PROPOSED_KNIFE_DMG)
	print("  Cuchillo PROPUESTO  : dmg=%.0f, IK=%.0f%%, cd=%.2fs, stam=%.0f -> %d golpes exactos | %.2fs TTK | %.1f stam/zombi (2 zombis = %.0f stam > %.0f base)" % [
		PROPOSED_KNIFE_DMG, PROPOSED_KNIFE_IK * 100.0, PROPOSED_KNIFE_CD, PROPOSED_KNIFE_STAMINA,
		prop_k_hits, float(prop_k_hits - 1) * PROPOSED_KNIFE_CD, float(prop_k_hits) * PROPOSED_KNIFE_STAMINA,
		float(prop_k_hits * 2) * PROPOSED_KNIFE_STAMINA, config.base_max_stamina
	])

	if crowbar != null:
		var cur_c_hits: int = ceili(common.max_hp / crowbar.damage)
		var prop_c_hits: int = ceili(common.max_hp / PROPOSED_CROWBAR_DMG)
		print("  Palanca (companero) : Actual %.0f dmg (%d golpes) -> Propuesta %.0f dmg (%d golpes, cd %.2fs)" % [
			crowbar.damage, cur_c_hits, PROPOSED_CROWBAR_DMG, prop_c_hits, PROPOSED_CROWBAR_CD
		])

	if pistol != null:
		var cur_body_hits: int = ceili(common.max_hp / pistol.damage)
		var cur_hs_dmg: float = pistol.damage * ZombieDamageLogic.HEADSHOT_DAMAGE_MULT
		var cur_head_hits: int = ceili(common.max_hp / cur_hs_dmg)
		print("  Pistola ACTUAL      : dmg=%.0f, HS x%.2f (%.1f) -> %d cuerpo / %d cabeza" % [
			pistol.damage, ZombieDamageLogic.HEADSHOT_DAMAGE_MULT, cur_hs_dmg, cur_body_hits, cur_head_hits
		])

	var prop_body_hits: int = ceili(common.max_hp / PROPOSED_PISTOL_DMG)
	var prop_hs_dmg: float = PROPOSED_PISTOL_DMG * PROPOSED_HEADSHOT_MULT
	var prop_head_hits: int = ceili(common.max_hp / prop_hs_dmg)
	print("  Pistola PROPUESTA   : dmg=%.0f, HS x%.2f (%.1f) -> %d cuerpo / %d cabeza" % [
		PROPOSED_PISTOL_DMG, PROPOSED_HEADSHOT_MULT, prop_hs_dmg, prop_body_hits, prop_head_hits
	])


func _sim_xp_curve(config: ProgressionConfigData, common: ZombieArchetypeData, tank: ZombieArchetypeData) -> void:
	print("\n[3] CURVA DE XP Y HORAS DE JUEGO (Niveles 1 -> %d)" % config.max_level)
	var cur_total: int = 0
	var prop_total: int = 0
	var avg_base_xp: float = float(common.xp_reward) * 0.93 + float(tank.xp_reward) * 0.07

	for lvl: int in range(1, config.max_level):
		cur_total += config.get_xp_for_level(lvl)
		prop_total += _get_proposed_xp_for_level(lvl)

	print("  Actual (100 + 40*d)             : Lv1->2=%d XP | Lv24->25=%d XP | Total=%d XP (~%.0f bajas)" % [
		config.get_xp_for_level(1), config.get_xp_for_level(config.max_level - 1), cur_total, float(cur_total) / avg_base_xp
	])
	print("  Propuesta (260 + 180*d + 42*d^2): Lv1->2=%d XP | Lv24->25=%d XP | Total=%d XP" % [
		_get_proposed_xp_for_level(1), _get_proposed_xp_for_level(config.max_level - 1), prop_total
	])

	var est_hours: float = 0.0
	var est_kills: float = 0.0
	var acc_xp: int = 0
	for lvl: int in range(1, config.max_level):
		var req: int = _get_proposed_xp_for_level(lvl)
		var th: float = _hybrid_threat(lvl, lvl)
		var tank_r: float = minf(0.24, 0.07 + 0.12 * th)
		var base_xp: float = float(common.xp_reward) * (1.0 - tank_r) + float(tank.xp_reward) * tank_r
		var eff_xp_kill: float = base_xp * (1.0 + 0.40 * th)
		var pace_kph: float = 85.0 + float(lvl - 1) / 23.0 * 115.0
		var kills_lvl: float = float(req) / eff_xp_kill
		est_kills += kills_lvl
		est_hours += kills_lvl / pace_kph
		acc_xp += req
		if lvl in [1, 4, 9, 14, 19, 24]:
			print("    Hito Lv %2d | Req=%5d XP | Acum=%6d XP | ~%.0f bajas totales | ~%.1fh estimadas" % [
				lvl + 1, req, acc_xp, est_kills, est_hours
			])


func _sim_endgame_hybrid(
	_config: ProgressionConfigData,
	_melee_map: Dictionary,
	ranged_map: Dictionary,
	common: ZombieArchetypeData,
	tank: ZombieArchetypeData
) -> void:
	print("\n[4] ESCALAMIENTO HIBRIDO (Dia + Nivel) vs PROGRESION JUGADOR")
	var stages: Array[Dictionary] = [
		{"label": "Dia 1  Lv 1  (Dia)  ", "day": 1, "lvl": 1, "night": false, "dmg_mult": 1.0, "hs_bonus": 1.0},
		{"label": "Dia 5  Lv 5  (Dia)  ", "day": 5, "lvl": 5, "night": false, "dmg_mult": 1.15, "hs_bonus": 1.08},
		{"label": "Dia 10 Lv 12 (Dia)  ", "day": 10, "lvl": 12, "night": false, "dmg_mult": 1.35, "hs_bonus": 1.18},
		{"label": "Dia 20 Lv 25 (Dia)  ", "day": 20, "lvl": 25, "night": false, "dmg_mult": 1.65, "hs_bonus": 1.35},
		{"label": "Dia 25 Lv 25 (Noche)", "day": 25, "lvl": 25, "night": true, "dmg_mult": 1.65, "hs_bonus": 1.35},
	]
	var rifle: RangedWeaponData = ranged_map.get(&"assault_rifle", null) as RangedWeaponData
	var shotgun: RangedWeaponData = ranged_map.get(&"shotgun", null) as RangedWeaponData

	for st: Dictionary in stages:
		var s: Dictionary = _enemy_scaling(int(st["day"]), int(st["lvl"]), bool(st["night"]))
		var c_hp: float = common.max_hp * float(s["hp_mult"])
		var c_dmg: float = common.attack_damage * float(s["dmg_mult"])
		var t_hp: float = tank.max_hp * float(s["hp_mult"])
		var dm: float = float(st["dmg_mult"])
		var hsb: float = float(st["hs_bonus"])

		var pistol_b: int = ceili(c_hp / (PROPOSED_PISTOL_DMG * dm))
		var pistol_h: int = ceili(c_hp / (PROPOSED_PISTOL_DMG * dm * PROPOSED_HEADSHOT_MULT * hsb))
		var ar_h: int = ceili(c_hp / ((rifle.damage if rifle != null else 34.0) * dm * PROPOSED_HEADSHOT_MULT * hsb))
		var sg_b: int = ceili(c_hp / ((shotgun.damage * float(shotgun.pellets) if shotgun != null else 128.0) * dm))

		print("  %s | amenaza=%.2f | Comun=%.0f HP (%.1f dmg, x%.2f spd) | Tanque(%.0f%%)=%.0f HP | Pistola:%db/%dh | Rifle:%dh | Escop:%db" % [
			str(st["label"]), float(s["threat"]), c_hp, c_dmg, float(s["spd_mult"]),
			float(s["tank_ratio"]) * 100.0, t_hp, pistol_b, pistol_h, ar_h, sg_b
		])


func _get_proposed_xp_for_level(p_level: int) -> int:
	var d: int = maxi(0, p_level - 1)
	return PROPOSED_XP_BASE + PROPOSED_XP_STEP * d + PROPOSED_XP_QUAD * d * d


func _hybrid_threat(day: int, player_lvl: int) -> float:
	var eff_d: float = float(maxi(0, day - 1))
	var eff_l: float = float(maxi(0, player_lvl - 1))
	var t_day: float = (eff_d / (eff_d + 14.0)) * 1.45
	var t_lvl: float = eff_l / 24.0
	return 0.50 * t_day + 0.50 * t_lvl


func _enemy_scaling(day: int, player_lvl: int, is_night: bool) -> Dictionary:
	var threat: float = _hybrid_threat(day, player_lvl)
	var night_hp: float = 1.12 if is_night else 1.0
	var night_dmg: float = 1.15 if is_night else 1.0
	var night_spd: float = 1.08 if is_night else 1.0
	return {
		"threat": threat,
		"hp_mult": (1.0 + 1.85 * pow(threat, 1.15)) * night_hp,
		"dmg_mult": (1.0 + 1.15 * pow(threat, 1.05)) * night_dmg,
		"spd_mult": minf(1.28, (1.0 + 0.16 * threat) * night_spd),
		"tank_ratio": minf(0.24, 0.07 + 0.12 * threat),
	}


func _expected_hits_with_ik(max_hits: int, ik_chance: float) -> float:
	if ik_chance <= 0.0:
		return float(max_hits)
	var exp_val: float = 0.0
	var surv: float = 1.0
	for k: int in range(1, max_hits + 1):
		if k == max_hits:
			exp_val += float(k) * surv
		else:
			exp_val += float(k) * surv * ik_chance
			surv *= (1.0 - ik_chance)
	return exp_val
