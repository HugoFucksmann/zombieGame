class_name TestCombatMeleeBite
extends TestCaseBase

## Combo cuerpo a cuerpo (ventanas de clip, impacto diferido, encadenado), mordidas de mutados (agarre, drenaje,
## zafarse), forcejeo del jugador, caída de daño por distancia, temblor de cámara y marca de headshot.


func run() -> void:
	_test_swing_clip_windows()
	_test_combo_impact_and_chain()
	_test_combo_grace_and_reset()
	_test_shove_logic()
	_test_struggle_meter()
	_test_grab_start_and_exclusive()
	_test_bite_drains_progressively()
	_test_bite_releases_when_target_leaves()
	_test_break_free_knocks_down()
	_test_validate_releases_knocked_biter()
	_test_attack_event_starts_grab_in_sim()
	_test_range_falloff()
	_test_camera_trauma()
	_test_headshot_feedback_order()


func _test_swing_clip_windows() -> void:
	for swing: StringName in MeleeSwingClips.WINDOWS.keys():
		var w: Dictionary = MeleeSwingClips.WINDOWS[swing]
		assert_true(float(w["start"]) < float(w["impact"]) and float(w["impact"]) < float(w["end"]), "ventana ordenada %s" % swing)
		var f: float = MeleeSwingClips.impact_fraction(swing)
		assert_true(f > 0.0 and f < 1.0, "impacto dentro del golpe %s" % swing)
	assert_near(MeleeSwingClips.swing_duration(0, 0.1), MeleeSwingClips.MIN_SWING_SEC, 0.001, "duración mínima")
	assert_near(MeleeSwingClips.swing_duration(0, 9.0), MeleeSwingClips.MAX_SWING_SEC, 0.001, "duración máxima")
	assert_true(MeleeSwingClips.swing_duration(2, 0.6) > MeleeSwingClips.swing_duration(0, 0.6), "el remate dura más")
	assert_eq(MeleeSwingClips.combo_swing(0), MeleeSwingClips.SWING_HORIZONTAL, "primer golpe horizontal")
	assert_eq(MeleeSwingClips.combo_swing(3), MeleeSwingClips.SWING_HORIZONTAL, "el combo da la vuelta")
	assert_true(MeleeSwingClips.combo_damage_mult(2) > MeleeSwingClips.combo_damage_mult(0), "el remate pega más")
	assert_true(MeleeSwingClips.combo_knockdown_bonus(2) > 0.0 and MeleeSwingClips.combo_knockdown_bonus(0) == 0.0, "solo el remate derriba más")


func _test_combo_impact_and_chain() -> void:
	var c := MeleeComboLogic.new()
	assert_eq(c.begin_swing(0.6), 0, "empieza en el paso 0")
	assert_true(c.is_swinging(), "golpe en curso")
	var impacts: int = 0
	var chained: bool = false
	var t: float = 0.0
	var queued_ok: bool = false
	while t < c.swing_total + 0.05:
		if not queued_ok and c.swing_t() < 0.4:
			queued_ok = c.try_queue()
		var r: Dictionary = c.advance(0.01)
		if bool(r["impact"]):
			impacts += 1
		if bool(r["chain"]):
			chained = true
			break
		t += 0.01
	assert_eq(impacts, 1, "un solo impacto por golpe")
	assert_true(queued_ok, "se puede guardar el siguiente clic en la segunda mitad")
	assert_true(chained, "un clic guardado encadena al terminar")
	assert_eq(c.begin_swing(0.6), 1, "el encadenado avanza el combo")
	var early := MeleeComboLogic.new()
	early.begin_swing(0.6)
	early.advance(0.01)
	assert_false(early.try_queue(), "no se guarda un clic al principio del golpe")


func _test_combo_grace_and_reset() -> void:
	var c := MeleeComboLogic.new()
	c.begin_swing(0.5)
	for i: int in 200:
		c.advance(0.01)
		if not c.is_swinging():
			break
	assert_false(c.is_swinging(), "el golpe termina")
	assert_eq(c.begin_swing(0.5), 1, "dentro de la gracia continúa el combo")
	var d := MeleeComboLogic.new()
	d.begin_swing(0.5)
	for i: int in 300:
		d.advance(0.01)
	assert_eq(d.begin_swing(0.5), 0, "tras la gracia vuelve al primer golpe")


func _test_shove_logic() -> void:
	var c := MeleeComboLogic.new()
	c.begin_shove()
	assert_true(c.is_shove and c.is_swinging(), "empujón en curso")
	assert_eq(c.swing, MeleeSwingClips.SWING_KICK, "el empujón usa la patada")
	var impact: bool = false
	for i: int in 100:
		if bool(c.advance(0.01)["impact"]):
			impact = true
	assert_true(impact, "el empujón tiene impacto")


func _test_struggle_meter() -> void:
	var s := GrabStruggleLogic.new()
	assert_false(s.step(0.1, 3, true), "sin agarre no hay forcejeo")
	s.begin(&"m1", Vector3(1.0, 0.0, 0.0))
	assert_false(s.step(0.1, 1, false), "un clic no basta")
	var broke: bool = false
	for i: int in 10:
		if s.step(0.05, 1, i % 2 == 0):
			broke = true
			break
	assert_true(broke, "clics y empujones seguidos zafan")
	var idle := GrabStruggleLogic.new()
	idle.begin(&"m1", Vector3.ZERO)
	idle.add(0.5)
	idle.step(1.0, 0, false)
	assert_true(idle.meter < 0.5, "el medidor baja solo")
	assert_near(s.push_direction(Vector3.ZERO).x, 1.0, 0.001, "empuja hacia el mordedor")


func _make_arch(can_grab: bool = true) -> MutantArchetypeData:
	var a := MutantArchetypeData.new()
	a.archetype_id = &"common"
	a.can_grab = can_grab
	a.bite_damage_per_sec = 8.0
	a.bite_tick_sec = 0.5
	a.grab_max_sec = 7.0
	return a


func _make_rec(id: StringName, pos: Vector3 = Vector3.ZERO) -> MutantRecord:
	var r := MutantRecord.new()
	r.mutant_id = id
	r.archetype_id = &"common"
	r.position = pos
	r.ai_state = MutantStateMachine.AiState.ATTACK
	return r


func _test_grab_start_and_exclusive() -> void:
	var g := MutantGrabLogic.new()
	var a := _make_arch()
	var r1 := _make_rec(&"m1", Vector3(1.0, 0.0, 0.0))
	var r2 := _make_rec(&"m2", Vector3(-1.0, 0.0, 0.0))
	assert_true(g.try_start(r1, a, &"p1", Vector3.ZERO), "agarra a un objetivo libre")
	assert_eq(r1.ai_state, MutantStateMachine.AiState.BITING, "pasa a morder")
	assert_false(g.try_start(r2, a, &"p1", Vector3.ZERO), "un solo mordedor por objetivo")
	assert_false(g.try_start(_make_rec(&"m3"), _make_arch(false), &"p2", Vector3.ZERO), "el tanque no muerde")
	var evs: Array[Dictionary] = g.drain_events()
	assert_eq(evs.size(), 1, "un evento de agarre")
	assert_eq(evs[0]["event"], MutantGrabLogic.EVENT_STARTED, "evento de inicio")


func _test_bite_drains_progressively() -> void:
	var g := MutantGrabLogic.new()
	var a := _make_arch()
	var r := _make_rec(&"m1", Vector3(2.0, 0.0, 0.0))
	g.try_start(r, a, &"p1", Vector3.ZERO)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	var total: float = 0.0
	var ticks: int = 0
	for i: int in 30:
		var ev: Dictionary = MutantGrabLogic.step_biting(r, a, 0.1, targets, 1.0)
		if ev.get("event", &"") == MutantAiLogic.EVENT_ATTACK:
			ticks += 1
			total += float(ev["damage"])
			assert_true(bool(ev.get("bite", false)), "el ataque es un mordisco")
	assert_eq(ticks, 6, "un mordisco cada medio segundo en 3 s")
	assert_near(total, 24.0, 0.01, "8 de vida por segundo")
	assert_true(Vector2(r.position.x, r.position.z).length() < 1.0, "se arrima a la víctima")


func _test_bite_releases_when_target_leaves() -> void:
	var g := MutantGrabLogic.new()
	var a := _make_arch()
	var r := _make_rec(&"m1", Vector3(0.8, 0.0, 0.0))
	g.try_start(r, a, &"p1", Vector3.ZERO)
	var far: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(10.0, 0.0, 0.0)}]
	var ev: Dictionary = MutantGrabLogic.step_biting(r, a, 0.1, far, 1.0)
	assert_eq(ev.get("event", &""), MutantGrabLogic.EVENT_RELEASED, "suelta si la víctima se aleja")
	var none: Array[Dictionary] = []
	assert_eq(MutantGrabLogic.step_biting(r, a, 0.1, none, 1.0).get("event", &""), MutantGrabLogic.EVENT_RELEASED, "suelta sin víctima")
	g.release(r, false)
	assert_false(g.is_target_grabbed(&"p1"), "el objetivo queda libre")
	assert_eq(r.ai_state, MutantStateMachine.AiState.CHASE, "vuelve a perseguir")
	assert_true(r.grab_cooldown_timer > 0.0, "no reagarra enseguida")


func _test_break_free_knocks_down() -> void:
	var g := MutantGrabLogic.new()
	var a := _make_arch()
	var r := _make_rec(&"m1", Vector3(0.8, 0.0, 0.0))
	g.try_start(r, a, &"p1", Vector3.ZERO)
	g.drain_events()
	var rng := RandomNumberGenerator.new()
	var broke: StringName = g.break_free({&"m1": r}, {&"common": a}, &"p1", Vector3(1.0, 0.0, 0.0), rng)
	assert_eq(broke, &"m1", "suelta el mordedor")
	assert_eq(r.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "el mordedor cae")
	assert_true(r.knockback_velocity.x > 0.0, "sale despedido hacia donde empuja")
	var evs: Array[Dictionary] = g.drain_events()
	assert_true(evs.size() == 1 and bool(evs[0]["broken"]), "evento de zafarse")
	assert_eq(g.break_free({}, {}, &"p1", Vector3.FORWARD, rng), &"", "nada que soltar")


func _test_validate_releases_knocked_biter() -> void:
	var g := MutantGrabLogic.new()
	var a := _make_arch()
	var r := _make_rec(&"m1")
	g.try_start(r, a, &"p1", Vector3.ZERO)
	g.drain_events()
	r.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
	g.validate({&"m1": r})
	assert_false(g.is_target_grabbed(&"p1"), "un mordedor derribado suelta")
	assert_eq(r.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "sigue derribado")
	g.try_start(_make_rec(&"m2"), a, &"p2", Vector3.ZERO)
	g.validate({})
	assert_false(g.is_target_grabbed(&"p2"), "un mordedor que ya no existe suelta")


func _test_attack_event_starts_grab_in_sim() -> void:
	var sim := MutantSimLogic.new(5)
	var a := _make_arch()
	sim.register_archetype(a)
	var rec: MutantRecord = sim.spawn_mutant(&"m1", &"common", Vector3(1.0, 0.0, 0.0))
	var attacks: Array[Dictionary] = []
	sim._dispatch_step_event({
		"event": MutantAiLogic.EVENT_ATTACK, "mutant_id": &"m1", "target_id": &"p1", "damage": 10.0,
		"position": Vector3.UP, "grab": true, "target_pos": Vector3.ZERO,
	}, attacks)
	assert_eq(attacks.size(), 1, "el golpe inicial sigue haciendo daño")
	assert_eq(rec.ai_state, MutantStateMachine.AiState.BITING, "el ataque se convierte en mordida")
	assert_eq(sim.grabs.biter_of(&"p1"), &"m1", "registrado como mordedor")
	var dodge_rec: MutantRecord = sim.spawn_mutant(&"m2", &"common", Vector3(-1.0, 0.0, 0.0))
	sim._dispatch_step_event({
		"event": MutantAiLogic.EVENT_ATTACK, "mutant_id": &"m2", "target_id": &"p2", "damage": 10.0,
		"position": Vector3.UP, "grab": true, "target_pos": Vector3.ZERO, "target_invulnerable": true,
	}, attacks)
	assert_true(dodge_rec.ai_state != MutantStateMachine.AiState.BITING, "no agarra a quien esquiva")
	assert_eq(sim.break_grab(&"p1", Vector3.RIGHT), &"m1", "zafarse por la simulación")
	assert_false(sim.grabs.is_target_grabbed(&"p1"), "objetivo libre tras zafarse")


func _test_range_falloff() -> void:
	var f := Vector3(10.0, 30.0, 0.5)
	assert_near(CombatBallisticsUtils.range_falloff_mult(5.0, f), 1.0, 0.001, "daño completo de cerca")
	assert_near(CombatBallisticsUtils.range_falloff_mult(20.0, f), 0.75, 0.001, "a medio camino")
	assert_near(CombatBallisticsUtils.range_falloff_mult(80.0, f), 0.5, 0.001, "mínimo a larga distancia")
	assert_near(CombatBallisticsUtils.range_falloff_mult(80.0, Vector3.ZERO), 1.0, 0.001, "sin caída configurada")
	var shotgun := load("res://data/weapons/shotgun.tres") as RangedWeaponData
	assert_true(shotgun != null and shotgun.falloff_end_m > shotgun.falloff_start_m, "la escopeta pierde daño con la distancia")


func _test_camera_trauma() -> void:
	var cam := CombatCameraLogic.new()
	assert_eq(cam.get_shake_offset(), Vector3.ZERO, "sin trauma no tiembla")
	cam.add_trauma(0.6)
	cam.step(0.016, false)
	assert_true(cam.get_shake_offset().length() > 0.0, "tiembla con trauma")
	cam.add_trauma(5.0)
	assert_near(cam.trauma, 1.0, 0.001, "trauma acotado a 1")
	for i: int in 120:
		cam.step(0.016, false)
	assert_near(cam.trauma, 0.0, 0.001, "el temblor se apaga solo")


func _test_headshot_feedback_order() -> void:
	var fb := HudFeedbackLogic.new()
	fb.active_entity_id = &"p1"
	assert_true(fb.record_headshot(&"p1", 1000), "headshot del jugador")
	fb.record_damage(&"m1", 30.0, &"p1", 1005)
	assert_true(fb.hit_headshot, "el daño del mismo disparo no borra la marca")
	fb.record_damage(&"m1", 30.0, &"p1", 1500)
	assert_false(fb.hit_headshot, "un impacto posterior normal la borra")
	assert_false(fb.record_headshot(&"m9", 1600), "headshots ajenos no cuentan")
