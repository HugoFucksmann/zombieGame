class_name TestMutantPile
extends TestCaseBase

## Pila física contra muros (`MutantPileLogic`): cuerpos, escalón, ancla, trepadores, derrumbes y recuperación.

var _archs: Dictionary = {}
var _cfg: MutantHordeConfigData


func run() -> void:
	_cfg = load("res://data/mutants/horde_config.tres") as MutantHordeConfigData
	for id: StringName in [&"common", &"tank", &"long", &"crawler"]:
		_archs[id] = load("res://data/mutants/%s_mutant.tres" % String(id)) as MutantArchetypeData
	_test_bodies_build_a_ramp_until_someone_can_climb()
	_test_crawler_climbs_first()
	_test_killing_the_bottom_lowers_the_pile()
	_test_anchor_death_drops_ladder_climbers()
	_test_dissolves_and_orphans_get_up()
	_test_save_puts_piled_on_the_ground()
	_test_world_requests_group_by_face()
	_test_four_meter_wall_needs_anchor()


func _face(height: float) -> MutantWallFace:
	return MutantWallFace.make("f", Vector3(0.0, 0.0, 0.2), Vector3(0.0, 0.0, 1.0), height, Vector3(0.0, 0.0, -1.2))


func _rec(recs: Dictionary, id: StringName, arch: StringName, z: float = 1.5) -> MutantRecord:
	var r := MutantRecord.new()
	r.mutant_id = id
	r.archetype_id = arch
	r.ai_state = MutantStateMachine.AiState.CHASE
	r.target_id = &"p1"
	r.hp = 100.0
	r.max_hp = 100.0
	r.position = Vector3(0.0, 0.0, z)
	recs[id] = r
	return r


## Avanza la pila con todos los que no están apilados ni cruzando como contribuyentes; devuelve los eventos.
func _run(piles: MutantPileLogic, recs: Dictionary, face: MutantWallFace, seconds: float, report: bool = true) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var t: float = 0.0
	while t < seconds:
		var contributors: Array[StringName] = []
		for id: Variant in recs.keys():
			var r: MutantRecord = recs[id] as MutantRecord
			if r.ai_state == MutantStateMachine.AiState.CHASE:
				contributors.append(id as StringName)
		var reports: Array[Dictionary] = []
		if report and not contributors.is_empty():
			reports.append({"face": face, "contributors": contributors})
		events.append_array(piles.step(0.1, recs, _archs, _cfg, reports))
		# Los que trepan llegan del otro lado y dejan de empujar
		for id: Variant in recs.keys():
			var r: MutantRecord = recs[id] as MutantRecord
			if r.ai_state == MutantStateMachine.AiState.CROSSING:
				MutantVaultLogic.step_crossing(r, 0.1, _cfg)
				if r.ai_state != MutantStateMachine.AiState.CROSSING:
					r.ai_state = MutantStateMachine.AiState.WANDER
		t += 0.1
	return events


func _climbs(events: Array[Dictionary]) -> Array[StringName]:
	var out: Array[StringName] = []
	for ev: Dictionary in events:
		if ev["event"] == MutantPileLogic.EVENT_CLIMB:
			out.append(ev["mutant_id"] as StringName)
	return out


func _test_bodies_build_a_ramp_until_someone_can_climb() -> void:
	var recs: Dictionary = {}
	for i: int in 6:
		_rec(recs, StringName("c%d" % i), &"common", 1.5 + float(i) * 0.3)
	var piles := MutantPileLogic.new()
	var face: MutantWallFace = _face(2.0)
	var events: Array[Dictionary] = _run(piles, recs, face, 1.0)
	var snap: Dictionary = piles.snapshot("f", recs, _archs, _cfg)
	assert_true((snap["bodies"] as Array).size() >= 2, "a 2 m wall: commons lie down against it one by one")
	assert_true(_climbs(events).is_empty(), "nobody climbs while the pile is too low")
	events = _run(piles, recs, face, 3.0)
	snap = piles.snapshot("f", recs, _archs, _cfg)
	assert_eq((snap["bodies"] as Array).size(), 3, "3 bodies (1.2 m) + a common's 1.15 m reach the 2 m edge: the pile stops growing")
	assert_true(not _climbs(events).is_empty(), "then the rest climb over the bodies")
	var front: MutantRecord = recs[(snap["bodies"] as Array)[0]] as MutantRecord
	var back: MutantRecord = recs[(snap["bodies"] as Array)[2]] as MutantRecord
	assert_true(front.position.y > back.position.y, "bodies near the wall lie higher: a ramp")
	assert_true(front.position.z < back.position.z, "and closer to the wall")


func _test_crawler_climbs_first() -> void:
	var recs: Dictionary = {}
	for i: int in 4:
		_rec(recs, StringName("c%d" % i), &"common", 1.5 + float(i) * 0.3)
	_rec(recs, &"cr", &"crawler", 3.5)
	var piles := MutantPileLogic.new()
	var climbs: Array[StringName] = _climbs(_run(piles, recs, _face(2.0), 4.0))
	assert_true(not climbs.is_empty() and climbs[0] == &"cr", "the crawler (climber role) is the first over the pile")
	assert_false((recs[&"cr"] as MutantRecord).pile_role == MutantRecord.PileRole.BODY, "climbers never lie down in the pile")


func _test_killing_the_bottom_lowers_the_pile() -> void:
	var recs: Dictionary = {}
	for i: int in 3:
		_rec(recs, StringName("c%d" % i), &"common", 1.5 + float(i) * 0.3)
	var piles := MutantPileLogic.new()
	var face: MutantWallFace = _face(2.4) # alto: nadie trepa, solo se apilan
	_run(piles, recs, face, 2.0)
	var before: float = float(piles.snapshot("f", recs, _archs, _cfg)["top"])
	var first: StringName = (piles.snapshot("f", recs, _archs, _cfg)["bodies"] as Array)[0]
	MutantDamageLogic.mark_dead(recs[first] as MutantRecord)
	_run(piles, recs, face, 0.1)
	var after: float = float(piles.snapshot("f", recs, _archs, _cfg)["top"])
	assert_true(after < before, "killing a piled body lowers the pile")
	assert_near((recs[first] as MutantRecord).position.y, 0.0, 0.01, "the dead body falls to the foot of the wall")


func _test_anchor_death_drops_ladder_climbers() -> void:
	var recs: Dictionary = {}
	var anchor: MutantRecord = _rec(recs, &"long", &"long", 1.2)
	for i: int in 6:
		_rec(recs, StringName("c%d" % i), &"common", 1.6 + float(i) * 0.3)
	var piles := MutantPileLogic.new()
	var face: MutantWallFace = _face(3.5)
	var climber: MutantRecord = null
	var t: float = 0.0
	while t < 8.0 and climber == null:
		var contributors: Array[StringName] = []
		for id: Variant in recs.keys():
			if (recs[id] as MutantRecord).ai_state == MutantStateMachine.AiState.CHASE:
				contributors.append(id as StringName)
		for ev: Dictionary in piles.step(0.1, recs, _archs, _cfg, [{"face": face, "contributors": contributors}]):
			if ev["event"] == MutantPileLogic.EVENT_CLIMB:
				climber = recs[ev["mutant_id"]] as MutantRecord
		t += 0.1
	assert_eq(anchor.ai_state, MutantStateMachine.AiState.ANCHORED, "the long mutant hangs from the 3.5 m edge")
	assert_true(anchor.position.y > 0.5, "hanging above the ground, against the wall")
	assert_true(climber != null and climber.traversal.style == TraversalMotion.Style.LADDER, "others climb him like a ladder")
	climber.traversal.step(0.6)
	climber.position = climber.traversal.position()
	MutantDamageLogic.mark_dead(anchor)
	var events: Array[Dictionary] = piles.step(0.1, recs, _archs, _cfg, [])
	var fell: bool = false
	for ev: Dictionary in events:
		fell = fell or ev["event"] == MutantPileLogic.EVENT_FALL or ev["event"] == MutantPileLogic.EVENT_FALL_DEATH
	assert_true(fell, "killing the anchor drops whoever was climbing him")
	assert_true(climber.ai_state == MutantStateMachine.AiState.KNOCKED_DOWN or climber.is_dead, "the climber falls down")
	assert_near(climber.position.y, 0.0, 0.01, "to the foot of the wall")


func _test_dissolves_and_orphans_get_up() -> void:
	var recs: Dictionary = {}
	for i: int in 3:
		_rec(recs, StringName("c%d" % i), &"common", 1.5 + float(i) * 0.3)
	var piles := MutantPileLogic.new()
	var face: MutantWallFace = _face(2.4)
	_run(piles, recs, face, 2.0)
	_run(piles, recs, face, _cfg.pile_dissolve_sec + 1.0, false)
	for id: Variant in recs.keys():
		var r: MutantRecord = recs[id] as MutantRecord
		assert_false(MutantStateMachine.is_held(r.ai_state), "without anyone pushing the pile dissolves (%s)" % String(id))
	var orphan: MutantRecord = _rec(recs, &"orphan", &"common")
	orphan.ai_state = MutantStateMachine.AiState.PILED
	orphan.pile_key = "gone"
	orphan.position.y = 1.0
	piles.step(0.1, recs, _archs, _cfg, [])
	assert_eq(orphan.ai_state, MutantStateMachine.AiState.GETTING_UP, "a piled mutant whose pile no longer exists gets up")


func _test_save_puts_piled_on_the_ground() -> void:
	var r := MutantRecord.new()
	r.mutant_id = &"s"
	r.archetype_id = &"common"
	r.ai_state = MutantStateMachine.AiState.PILED
	r.position = Vector3(1.0, 1.2, 2.0)
	var d: Dictionary = r.to_dict()
	assert_eq(int(d["ai_state"]), int(MutantStateMachine.AiState.CHASE), "piles are not saved: a piled mutant saves as chasing")
	assert_near(float((d["position"] as Array)[1]), 0.0, 0.001, "and on the ground")


func _test_world_requests_group_by_face() -> void:
	var recs: Dictionary = {}
	var a: MutantRecord = _rec(recs, &"a", &"common")
	var b: MutantRecord = _rec(recs, &"b", &"common")
	var c: MutantRecord = _rec(recs, &"c", &"common")
	a.pile_request = _face(2.0)
	b.pile_request = _face(2.0)
	c.pile_request = MutantWallFace.make("other", Vector3.ZERO, Vector3.FORWARD, 2.0, Vector3.BACK)
	var reports: Array[Dictionary] = MutantPileLogic.collect_world_requests(recs)
	assert_eq(reports.size(), 2, "requests on the same face are grouped")
	assert_true(a.pile_request == null and c.pile_request == null, "requests are consumed")


func _test_four_meter_wall_needs_anchor() -> void:
	var recs: Dictionary = {}
	for i: int in 10:
		_rec(recs, StringName("c%d" % i), &"common", 1.5 + float(i) * 0.3)
	var piles := MutantPileLogic.new()
	var climbs: Array[StringName] = _climbs(_run(piles, recs, _face(4.0), 8.0))
	assert_true(climbs.is_empty(), "commons alone can't top a 4 m wall (pile capped below what they need)")
	_rec(recs, &"long", &"long", 4.0)
	_run(piles, recs, _face(4.0), 1.0)
	assert_eq((recs[&"long"] as MutantRecord).ai_state, MutantStateMachine.AiState.ANCHORED, "a long mutant arrives and anchors on the edge")
	climbs = _climbs(_run(piles, recs, _face(4.0), 25.0))
	assert_true(climbs.size() >= 10, "the whole horde goes over the 4 m wall through him (bodies too, top down)")
	assert_eq(climbs.back(), &"long", "the anchor is the last one over")
