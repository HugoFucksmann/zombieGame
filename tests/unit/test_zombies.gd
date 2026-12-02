class_name TestZombies
extends TestCaseBase


func run() -> void:
	_test_200_zombies_lod_tiers_and_pool_cap()
	_test_detection_by_sight_and_noise()
	_test_dismemberment_and_knockdown_lifecycle()
	_test_tank_archetype_and_mid_ray_hit()
	_test_tank_instant_kill_resistance_knockback_and_origin_target()
	_test_zonal_damage_head_body_legs()
	_test_stealth_visibility_reduces_detection()
	_test_safe_zone_wander_avoidance()


func _make_common_arch() -> ZombieArchetypeData:
	var a := ZombieArchetypeData.new()
	a.archetype_id = &"common"
	a.max_hp = 100.0
	a.walk_speed = 1.5
	a.chase_speed = 4.0
	a.crawl_speed_mult = 0.35
	a.attack_damage = 14.0
	a.attack_range = 1.8
	a.sight_range = 16.0
	a.proximity_sense_range = 4.0
	a.hearing_sensitivity = 1.0
	a.knockdown_duration = 1.5
	a.getup_duration = 0.8
	return a


func _make_tank_arch() -> ZombieArchetypeData:
	var t := ZombieArchetypeData.new()
	t.archetype_id = &"tank"
	t.entity_type = &"zombie_tank"
	t.max_hp = 520.0
	t.walk_speed = 1.2
	t.chase_speed = 3.2
	t.crawl_speed_mult = 0.42
	t.attack_damage = 34.0
	t.attack_range = 2.2
	t.knockdown_resistance = 0.5
	t.dismember_resistance = 0.4
	t.instant_kill_resistance = 0.85
	return t


func _test_200_zombies_lod_tiers_and_pool_cap() -> void:
	var sim := ZombieSimLogic.new(123)
	sim.register_archetype(_make_common_arch())
	sim.register_archetype(_make_tank_arch())
	sim.max_near_active = 72

	# 100 zombis dentro de NEAR (deben capearse a 72 NEAR y 28 degradados a MID)
	for i: int in 100:
		sim.spawn_zombie(StringName("zn_%d" % i), &"common", Vector3(float(i % 10) * 2.0, 0.0, -5.0 - float(i / 10) * 2.0), i % 5)
	# 60 zombis en MID (~65m)
	for i: int in 60:
		sim.spawn_zombie(StringName("zm_%d" % i), &"common", Vector3(65.0 + float(i % 6), 0.0, float(i / 6)), i % 5)
	# 40 zombis en FAR (~135m)
	for i: int in 40:
		sim.spawn_zombie(StringName("zf_%d" % i), &"tank" if i < 10 else &"common", Vector3(135.0, 0.0, float(i)), 0)

	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.016, Vector3.ZERO, empty_targets)
	var counts: Dictionary = sim.get_counts_by_tier()
	assert_eq(counts["alive"], 200, "all 200 zombies alive in simulation")
	assert_eq(counts["near"], 72, "NEAR capped at max_near_active (72)")
	assert_eq(counts["mid"], 88, "excess near zombies fall back to MID alongside 60 MID")
	assert_eq(counts["far"], 40, "40 zombies simulated in FAR without rendering")


func _test_detection_by_sight_and_noise() -> void:
	var sim := ZombieSimLogic.new(77)
	sim.register_archetype(_make_common_arch())

	# Zombi lejos de vista (35m)
	var z_noise := sim.spawn_zombie(&"z_noise", &"common", Vector3(0.0, 0.0, -35.0))
	# Zombi muy lejos (70m) fuera de ruido de ballesta (4m) pero dentro de sniper (75m)
	var z_far := sim.spawn_zombie(&"z_far", &"common", Vector3(0.0, 0.0, -70.0))

	# Ruido silencioso de ballesta no debe alertar a 35m
	var alerted_quiet: int = sim.apply_noise(Vector3.ZERO, 4.0, &"p1")
	assert_eq(alerted_quiet, 0, "silent crossbow noise does not alert distant zombies")
	assert_eq(z_noise.ai_state, ZombieStateMachine.AiState.WANDER, "still wandering after silent shot")

	# Disparo de escopeta (radio 60m) sí alerta al de 35m pero no al de 70m
	var alerted_shotgun: int = sim.apply_noise(Vector3.ZERO, 60.0, &"p1")
	assert_eq(alerted_shotgun, 1, "shotgun noise alerts zombie within 60m")
	assert_eq(z_noise.ai_state, ZombieStateMachine.AiState.INVESTIGATE, "zombie investigates gunshot origin")
	assert_eq(z_far.ai_state, ZombieStateMachine.AiState.WANDER, "zombie outside 60m stays wandering")

	# Detección directa por proximidad/vista
	var z_sight := sim.spawn_zombie(&"z_sight", &"common", Vector3(0.0, 0.0, -8.0))
	z_sight.yaw = PI # mirando hacia +Z (donde está el jugador en 0,0,0)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.1, Vector3.ZERO, targets)
	assert_eq(z_sight.ai_state, ZombieStateMachine.AiState.CHASE, "zombie chases target within sight cone")


func _test_dismemberment_and_knockdown_lifecycle() -> void:
	var sim := ZombieSimLogic.new(99)
	sim.register_archetype(_make_common_arch())

	var rec := sim.spawn_zombie(&"z_melee", &"common", Vector3(0.0, 0.0, -5.0))
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.05, Vector3.ZERO, targets)
	var normal_speed: float = rec.desired_velocity.length()

	# Desmembrar -> queda lento arrastrándose
	var res_dis: Dictionary = sim.apply_melee_outcome(&"z_melee", true, false, false)
	assert_true(res_dis["dismembered"], "dismemberment applied")
	assert_true(rec.is_dismembered, "zombie marked dismembered")
	sim.step_all(0.05, Vector3.ZERO, targets)
	var crawl_speed: float = rec.desired_velocity.length()
	assert_true(crawl_speed > 0.1 and crawl_speed < normal_speed * 0.5, "dismembered zombie crawls much slower")

	# Derribar -> cae (KNOCKED_DOWN), no se mueve, luego se levanta (GETTING_UP) y vuelve a perseguir
	var res_kd: Dictionary = sim.apply_melee_outcome(&"z_melee", false, true, false)
	assert_true(res_kd["knocked_down"], "knockdown applied")
	assert_eq(rec.ai_state, ZombieStateMachine.AiState.KNOCKED_DOWN, "enters KNOCKED_DOWN state")
	sim.step_all(0.5, Vector3.ZERO, targets)
	assert_near(rec.desired_velocity.length(), 0.0, 0.01, "cannot move while knocked down")

	# Pasa knockdown_duration (1.5s total) -> GETTING_UP
	sim.step_all(1.1, Vector3.ZERO, targets)
	assert_eq(rec.ai_state, ZombieStateMachine.AiState.GETTING_UP, "transitions to GETTING_UP after knockdown")

	# Pasa getup_duration (0.8s) -> vuelve a CHASE (aún desmembrado/arrastrándose)
	sim.step_all(0.9, Vector3.ZERO, targets)
	assert_eq(rec.ai_state, ZombieStateMachine.AiState.CHASE, "resumes CHASE after getting up")
	assert_true(rec.is_dismembered, "remains dismembered after getting up")


func _test_tank_archetype_and_mid_ray_hit() -> void:
	var sim := ZombieSimLogic.new(55)
	sim.register_archetype(_make_common_arch())
	sim.register_archetype(_make_tank_arch())

	var tank := sim.spawn_zombie(&"z_tank", &"tank", Vector3(0.0, 0.0, -75.0))
	assert_near(tank.max_hp, 520.0, 0.01, "tank spawns with 520 HP")

	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.016, Vector3.ZERO, empty_targets)
	assert_eq(tank.lod_tier, SimLod.Tier.MID, "tank at 75m is in MID tier")

	var hit: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.1, 0.0), Vector3.FORWARD, 200.0)
	assert_false(hit.is_empty(), "sniper ray hits MID zombie without collider")
	assert_eq(hit["zombie_id"], &"z_tank", "ray hit identifies tank zombie")

	var killed: bool = sim.apply_damage(&"z_tank", 115.0, &"p1", hit["position"])
	assert_false(killed, "single sniper shot does not kill 520 HP tank")
	assert_near(tank.hp, 405.0, 0.01, "tank takes 115 damage")


func _test_tank_instant_kill_resistance_knockback_and_origin_target() -> void:
	var sim := ZombieSimLogic.new(314)
	sim.register_archetype(_make_common_arch())
	var immune_tank := _make_tank_arch()
	immune_tank.instant_kill_resistance = 1.0
	sim.register_archetype(immune_tank)

	var tank := sim.spawn_zombie(&"z_tk", &"tank", Vector3(0.0, 0.0, -3.0))
	var res_ik: Dictionary = sim.apply_melee_outcome(&"z_tk", false, false, true)
	assert_false(res_ik["killed"], "tank with instant_kill_resistance=1.0 resists instant kill")
	assert_false(tank.is_dead, "tank remains alive after resisted instant kill")

	# Knockback escala según resistencia y decae durante simulación
	sim.apply_knockback(&"z_tk", Vector3.BACK, 6.0)
	assert_true(tank.knockback_velocity.z > 1.0, "knockback impulse applied")

	# Objetivo exactamente en Vector3.ZERO debe mantenerse en CHASE aunque salga del cono visual breve
	var z_c := sim.spawn_zombie(&"z_origin", &"common", Vector3(0.0, 0.0, -6.0))
	z_c.yaw = 0.0
	z_c.ai_state = ZombieStateMachine.AiState.CHASE
	z_c.target_id = &"p1"
	z_c.target_pos = Vector3.ZERO
	z_c.alert_timer = 5.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.1, Vector3.ZERO, targets)
	assert_eq(z_c.ai_state, ZombieStateMachine.AiState.CHASE, "keeps chasing target located at Vector3.ZERO")

	# Ruido de otra fuente no roba el foco de un zombi que ya persigue activamente
	sim.apply_noise(Vector3(12.0, 0.0, 0.0), 40.0, &"p2")
	assert_eq(z_c.target_id, &"p1", "noise does not hijack active chase target")


func _test_zonal_damage_head_body_legs() -> void:
	var z_pos := Vector3(0.0, 0.0, -5.0)
	assert_eq(
		ZombieSimLogic.resolve_hit_zone_from_height(Vector3(0.0, 1.55, -5.0), z_pos, 1.80, false),
		ZombieSimLogic.HitZone.HEAD,
		"upper hit resolves to HEAD"
	)
	assert_eq(
		ZombieSimLogic.resolve_hit_zone_from_height(Vector3(0.0, 1.00, -5.0), z_pos, 1.80, false),
		ZombieSimLogic.HitZone.BODY,
		"mid torso hit resolves to BODY"
	)
	assert_eq(
		ZombieSimLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.35, -5.0), z_pos, 1.80, false),
		ZombieSimLogic.HitZone.LEGS,
		"lower hit resolves to LEGS"
	)
	assert_eq(
		ZombieSimLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.25, -5.0), z_pos, 1.80, true),
		ZombieSimLogic.HitZone.BODY,
		"dismembered crawler cannot take LEGS zone hits"
	)

	var sim := ZombieSimLogic.new(2026)
	var sturdy := _make_common_arch()
	sturdy.max_hp = 300.0
	sim.register_archetype(sturdy)

	var z_head := sim.spawn_zombie(&"zh", &"common", z_pos)
	var head_res: Dictionary = sim.apply_zonal_damage(&"zh", 50.0, ZombieSimLogic.HitZone.HEAD, &"p1", z_pos)
	assert_near(float(head_res["damage_applied"]), 50.0 * ZombieSimLogic.HEADSHOT_DAMAGE_MULT, 0.01, "HEAD applies 2.2x damage")
	if not bool(head_res["killed"]):
		assert_near(z_head.hp, 300.0 - 50.0 * ZombieSimLogic.HEADSHOT_DAMAGE_MULT, 0.01, "HEAD damage deducted from HP")

	var z_body := sim.spawn_zombie(&"zb", &"common", z_pos)
	var body_res: Dictionary = sim.apply_zonal_damage(&"zb", 50.0, ZombieSimLogic.HitZone.BODY, &"p1", z_pos)
	assert_near(float(body_res["damage_applied"]), 50.0, 0.01, "BODY applies 1.0x damage")
	assert_near(z_body.hp, 250.0, 0.01, "BODY damage deducted cleanly")

	var z_legs := sim.spawn_zombie(&"zl", &"common", z_pos)
	var legs_res: Dictionary = sim.apply_zonal_damage(&"zl", 50.0, ZombieSimLogic.HitZone.LEGS, &"p1", z_pos)
	assert_near(float(legs_res["damage_applied"]), 50.0 * ZombieSimLogic.LEGS_DAMAGE_MULT, 0.01, "LEGS applies 0.65x damage")
	assert_near(z_legs.hp, 300.0 - 50.0 * ZombieSimLogic.LEGS_DAMAGE_MULT, 0.01, "LEGS reduced damage deducted")


func _test_stealth_visibility_reduces_detection() -> void:
	var sim := ZombieSimLogic.new(808)
	sim.register_archetype(_make_common_arch())

	# sight_range = 16.0; a 12m un objetivo agachado sin linterna (0.55 => 8.8m) no debe detectarse
	var z_far_cone := sim.spawn_zombie(&"z_stealth_far", &"common", Vector3(0.0, 0.0, -12.0))
	z_far_cone.yaw = PI
	var z_close_cone := sim.spawn_zombie(&"z_stealth_close", &"common", Vector3(0.0, 0.0, -7.5))
	z_close_cone.yaw = PI

	var crouched_targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO, "visibility_mult": 0.55}]
	sim.step_all(0.1, Vector3.ZERO, crouched_targets)
	assert_eq(z_far_cone.ai_state, ZombieStateMachine.AiState.WANDER, "crouched dark player at 12m avoids zombie sight detection")
	assert_eq(z_close_cone.ai_state, ZombieStateMachine.AiState.CHASE, "crouched dark player at 7.5m still detected within reduced 8.8m cone")

	var standing_targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO, "visibility_mult": 1.0}]
	sim.step_all(0.1, Vector3.ZERO, standing_targets)
	assert_eq(z_far_cone.ai_state, ZombieStateMachine.AiState.CHASE, "standing player at 12m is detected inside 16m sight cone")


func _test_safe_zone_wander_avoidance() -> void:
	var sim := ZombieSimLogic.new(909)
	sim.register_archetype(_make_common_arch())
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 22.0

	var z_in := sim.spawn_zombie(&"z_inside", &"common", Vector3(0.0, 0.0, -10.0))
	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.05, Vector3.ZERO, empty_targets)
	var target_flat_dist: float = Vector2(z_in.wander_target.x, z_in.wander_target.z).length()
	assert_true(target_flat_dist >= 23.0, "wandering zombie inside base safe zone picks exit target outside perimeter")

	# Zombi en persecución sí puede seguir persiguiendo hacia la zona segura
	var z_chase := sim.spawn_zombie(&"z_chaser", &"common", Vector3(0.0, 0.0, -25.0))
	z_chase.ai_state = ZombieStateMachine.AiState.CHASE
	z_chase.target_id = &"p1"
	z_chase.target_pos = Vector3.ZERO
	z_chase.alert_timer = 5.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.05, Vector3.ZERO, targets)
	assert_eq(z_chase.ai_state, ZombieStateMachine.AiState.CHASE, "chasing zombie is not blocked by base wander safe zone")
	assert_true(z_chase.desired_velocity.z > 0.5, "chasing zombie advances toward target inside base")
