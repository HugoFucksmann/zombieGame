class_name TestTraversalRouting
extends TestCaseBase

## Superficies elevadas, ruta de varios saltos (`TraversalRouter`) y altura de los mutados sin física.


func run() -> void:
	_test_surface_contains_and_support()
	_test_route_chains_two_ladders()
	_test_route_skips_dead_end_platform()
	_test_far_actor_goes_flat_first()
	_test_mid_mutant_walks_ramp_onto_deck()
	_test_light_record_stays_on_deck_edge()
	_test_feed_carries_surfaces()
	_test_survivor_only_ladder()
	_test_block_links_every_side()


func _deck_world() -> TraversalRegistry:
	var reg := TraversalRegistry.new()
	reg.set_chunk(Vector2i.ZERO,
		[TraversalLink.ramp(Vector3(0.0, 0.0, 10.0), Vector3(0.0, 3.0, 4.0))],
		[TraversalSurface.make(Vector3(0.0, 3.0, 0.0), Vector2(3.0, 10.0))])
	return reg


func _test_surface_contains_and_support() -> void:
	var s: TraversalSurface = TraversalSurface.make(Vector3(10.0, 3.0, 0.0), Vector2(2.0, 6.0), PI * 0.5)
	assert_true(s.contains_xz(Vector3(12.5, 0.0, 0.5)), "rotada 90°: el eje largo queda en X")
	assert_false(s.contains_xz(Vector3(10.0, 0.0, 2.5)), "fuera del lado corto")
	var reg: TraversalRegistry = _deck_world()
	assert_eq(reg.surface_at(Vector3(0.0, 3.1, 1.0)), 0, "sobre la cubierta")
	assert_eq(reg.surface_at(Vector3(0.0, 0.0, 1.0)), -1, "debajo de la cubierta no cuenta")
	assert_near(reg.support_height(Vector3(0.0, 0.0, 1.0)), 0.0, 0.01, "bajo la cubierta, el apoyo es el suelo")
	assert_near(reg.support_height(Vector3(0.0, 2.9, 1.0)), 3.0, 0.01, "a su altura, el apoyo es la cubierta")
	assert_near(reg.support_height(Vector3(0.0, 0.0, 9.0)), 0.5, 0.05, "al pie de la rampa sube con ella")
	assert_near(reg.support_height(Vector3(0.0, 1.5, 7.0)), 1.5, 0.05, "a media rampa")
	assert_near(reg.support_height(Vector3(5.0, 0.0, 7.0)), 0.0, 0.01, "fuera del carril de la rampa: suelo")


func _test_route_chains_two_ladders() -> void:
	# Suelo -> escalera 1 -> plataforma A (3 m) -> escalera 2 -> plataforma B (6 m), donde está el objetivo.
	var reg := TraversalRegistry.new()
	var l1: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 3.0, -1.2), 3.0, true)
	var l2: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0.0, 3.0, -4.5), Vector3(0.0, 6.0, -6.4), 6.0, true)
	reg.set_chunk(Vector2i.ZERO, [l1, l2], [
		TraversalSurface.make(Vector3(0.0, 3.0, -3.0), Vector2(4.0, 4.0)),
		TraversalSurface.make(Vector3(0.0, 6.0, -8.0), Vector2(4.0, 4.0)),
	])
	var ab: TraversalAbility = TraversalAbility.make(1.6, true, 3.5)
	var target := Vector3(0.0, 6.0, -8.0)
	var from_ground: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 6.0), target, ab)
	assert_true((from_ground["waypoint"] as Vector3).distance_to(l1.from_pos) < 0.1, "desde el suelo: primero la escalera 1")
	var at_foot: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 0.3), target, ab)
	assert_true(at_foot["link"] == l1 and not bool(at_foot["reverse"]), "al pie: sube la escalera 1")
	var on_a: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 3.0, -2.0), target, ab)
	assert_true((on_a["waypoint"] as Vector3).distance_to(l2.from_pos) < 0.1, "en la plataforma A: va a la escalera 2")
	var down: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 6.0, -8.0), Vector3(0.0, 0.0, 8.0), ab)
	assert_true((down["waypoint"] as Vector3).distance_to(l2.to_pos) < 0.1, "bajando: primero la escalera 2 al revés")
	var ladderless: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 6.0), target, TraversalAbility.make(1.6, false, 3.5))
	assert_false(ladderless["link"] != null or (ladderless["waypoint"] as Vector3).is_finite(), "sin escaleras no hay ruta: persigue en plano")


func _test_route_skips_dead_end_platform() -> void:
	# Dos rampas a la misma altura: la cercana lleva a una plataforma sin salida; la lejana, a la del objetivo.
	var reg := TraversalRegistry.new()
	var near_ramp: TraversalLink = TraversalLink.ramp(Vector3(-3.0, 0.0, 0.0), Vector3(-9.0, 3.0, 0.0))
	var far_ramp: TraversalLink = TraversalLink.ramp(Vector3(8.0, 0.0, 0.0), Vector3(14.0, 3.0, 0.0))
	reg.set_chunk(Vector2i.ZERO, [near_ramp, far_ramp], [
		TraversalSurface.make(Vector3(-12.0, 3.0, 0.0), Vector2(6.0, 4.0)),
		TraversalSurface.make(Vector3(17.0, 3.0, 0.0), Vector2(6.0, 4.0)),
	])
	var wp: Vector3 = TraversalPlanner.waypoint(reg, Vector3(0.0, 0.0, 0.0), Vector3(18.0, 3.0, 0.0))
	assert_true(wp.is_finite() and wp.x > 4.0, "elige la rampa que lleva a la plataforma del objetivo, no la más cercana")


func _test_far_actor_goes_flat_first() -> void:
	var reg: TraversalRegistry = _deck_world()
	var plan: Dictionary = TraversalPlanner.plan(reg, Vector3(300.0, 0.0, 0.0), Vector3(0.0, 3.0, 0.0), null)
	assert_false((plan["waypoint"] as Vector3).is_finite(), "muy lejos: primero se acerca en plano")


func _mid_sim(seed_value: int) -> MutantSimLogic:
	var sim := MutantSimLogic.new(seed_value)
	sim.register_archetype(load("res://data/mutants/common_mutant.tres") as MutantArchetypeData)
	sim.near_radius = 1.0
	sim.mid_radius = 1000.0
	return sim


func _chase(rec: MutantRecord) -> void:
	rec.ai_state = MutantStateMachine.AiState.CHASE
	rec.target_id = &"p1"
	rec.alert_timer = 60.0
	rec.awareness = 1.0


func _test_mid_mutant_walks_ramp_onto_deck() -> void:
	var sim: MutantSimLogic = _mid_sim(51)
	var reg: TraversalRegistry = _deck_world()
	sim.traversal = reg
	var z: MutantRecord = sim.spawn_mutant(&"z_mid", &"common", Vector3(4.0, 0.0, 16.0))
	_chase(z)
	var target := Vector3(0.0, 3.0, -3.0)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": target}]
	var max_float: float = 0.0
	for _i: int in 300:
		z.target_pos = target
		sim.step_all(0.1, Vector3(300.0, 0.0, 300.0), targets)
		max_float = maxf(max_float, z.position.y - reg.support_height(z.position))
	assert_true(z.lod_tier != SimLod.Tier.NEAR, "el registro está en MID/FAR (sin física)")
	assert_near(z.position.y, 3.0, 0.05, "sube por la rampa hasta la cubierta")
	assert_true(reg.surface_at(z.position) == 0, "termina sobre la cubierta")
	assert_true(Vector2(z.position.x, z.position.z - target.z).length() < 4.0, "y se acerca al objetivo")
	assert_true(max_float < 0.05, "nunca camina en el aire")


func _test_light_record_stays_on_deck_edge() -> void:
	var sim: MutantSimLogic = _mid_sim(52)
	sim.traversal = _deck_world()
	var z: MutantRecord = sim.spawn_mutant(&"z_edge", &"common", Vector3(0.0, 3.0, -2.0))
	_chase(z)
	var target := Vector3(8.0, 0.0, -2.0) # abajo, al costado: sin rampa ni caída por ese lado
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": target}]
	for _i: int in 60:
		z.target_pos = target
		sim.step_all(0.1, Vector3(300.0, 0.0, 300.0), targets)
	assert_true(z.position.y > 2.9 or z.position.y < 0.05, "nunca queda a media altura")
	assert_true(z.position.y < 0.05 or sim.traversal.surface_at(z.position) == 0, "si sigue arriba, está sobre la cubierta")


func _test_feed_carries_surfaces() -> void:
	var reg := TraversalRegistry.new()
	var feed := TraversalLinkFeed.new()
	feed.bind(reg)
	EventBus.traversal_changed.emit(Vector2i(5, 5), [], [TraversalSurface.make(Vector3(0.0, 2.0, 0.0), Vector2(2.0, 2.0))])
	assert_eq(reg.surfaces().size(), 1, "la superficie publicada llega al registro")
	EventBus.world_chunk_unloaded.emit(Vector2i(5, 5))
	assert_eq(reg.surfaces().size(), 0, "y se retira al descargar el chunk")
	feed.unbind()


func _test_survivor_only_ladder() -> void:
	var ladder: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0.0, 0.0, 2.0), Vector3(0.0, 3.0, 0.0), 3.0, true)
	ladder.survivors_only = true
	var mutant: TraversalAbility = TraversalAbility.make(2.2, true, 3.0)
	var player: TraversalAbility = TraversalAbility.make(2.2, true, 4.0, true)
	assert_false(TraversalRouter.usable(ladder, false, mutant), "mutants never climb the base scaffold ladder")
	assert_false(TraversalRouter.usable(ladder, true, mutant), "nor go down it")
	assert_true(TraversalRouter.usable(ladder, false, player), "survivors do")
	var reg := TraversalRegistry.new()
	reg.set_chunk(Vector2i.ZERO, [ladder], [TraversalSurface.make(Vector3(0.0, 3.0, 0.0), Vector2(2.0, 2.0))])
	assert_true(TraversalRouter.next_step(reg, Vector3(0.0, 0.0, 6.0), Vector3(0.0, 3.0, 0.0), mutant).is_empty(), "a mutant gets no route up a survivor ladder")
	assert_false(TraversalRouter.next_step(reg, Vector3(0.0, 0.0, 6.0), Vector3(0.0, 3.0, 0.0), player).is_empty(), "the player does")


func _test_block_links_every_side() -> void:
	var links: Array[TraversalLink] = TraversalBlockLinks.for_block(Vector3(0.0, 0.0, 0.0), Vector3(2.5, 1.0, 2.5))
	var mantles: int = 0
	var drops: int = 0
	var dirs: Dictionary = {}
	for l: TraversalLink in links:
		if l.kind == TraversalLink.Kind.MANTLE:
			mantles += 1
			assert_near(l.to_pos.y, 1.0, 0.001, "mantle ends on the block top")
			var out := Vector3(l.from_pos.x, 0.0, l.from_pos.z).normalized().snapped(Vector3.ONE)
			dirs[out] = true
		elif l.kind == TraversalLink.Kind.DROP:
			drops += 1
			assert_near(l.to_pos.y, 0.0, 0.001, "drop lands on the ground")
	assert_eq(dirs.size(), 4, "a 1 m block can be climbed from its 4 sides")
	assert_eq(mantles, drops, "and left from each place it can be climbed")
	assert_true(mantles >= 8, "a 2.5 m face gets more than one climb point (always one within reach)")
	var player: TraversalAbility = TraversalAbility.make(2.2, true, 4.0, true)
	var reg := TraversalRegistry.new()
	reg.set_chunk(Vector2i.ZERO, links, [TraversalBlockLinks.top_surface(Vector3.ZERO, Vector3(2.5, 1.0, 2.5))])
	var back: Dictionary = TraversalInteractionLogic.find(reg, Vector3(0.6, 0.0, -2.0), Vector3(0.0, 0.0, 1.0), player)
	assert_true(not back.is_empty() and (back["link"] as TraversalLink).kind == TraversalLink.Kind.MANTLE, "climbable from behind too")
	var top_edge: Dictionary = TraversalInteractionLogic.find(reg, Vector3(-0.9, 1.0, 0.3), Vector3(-1.0, 0.0, 0.0), player)
	assert_true(not top_edge.is_empty() and (top_edge["link"] as TraversalLink).kind == TraversalLink.Kind.DROP, "on top at a side edge, facing out: drop")
	var top_in: Dictionary = TraversalInteractionLogic.find(reg, Vector3(-0.7, 1.0, 0.3), Vector3(1.0, 0.0, 0.0), player)
	assert_true(top_in.is_empty(), "on top facing inward: nothing offered")
	assert_true(TraversalBlockLinks.for_block(Vector3.ZERO, Vector3(2.0, 0.3, 2.0)).is_empty(), "a low step needs no links")
	assert_true(TraversalBlockLinks.for_block(Vector3.ZERO, Vector3(3.0, 1.2, 0.3)).is_empty(), "a thin wall has no room on top")
	var tall: Array[TraversalLink] = TraversalBlockLinks.for_block(Vector3.ZERO, Vector3(3.0, 3.5, 3.0))
	for l: TraversalLink in tall:
		assert_eq(l.kind, TraversalLink.Kind.DROP, "too high to climb: only drops")
	var masked: Array[TraversalLink] = TraversalBlockLinks.for_block(Vector3.ZERO, Vector3(2.0, 1.0, 2.0), 0.0, TraversalBlockLinks.SIDE_POS_X)
	assert_eq(masked.size(), 2, "only the requested side")
