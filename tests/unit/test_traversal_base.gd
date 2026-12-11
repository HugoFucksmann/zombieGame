class_name TestTraversalBase
extends TestCaseBase

## Escaleras de los andamios de la base como enlaces de traversal: publicación, uso por jugador y por mutados.


func run() -> void:
	_test_scaffold_publishes_ladder_link()
	_test_perched_records_hold_height_and_position()


func _mount_root(root_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)
	return root


func _unmount_root(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()


func _test_scaffold_publishes_ladder_link() -> void:
	var root: Node3D = _mount_root("TestTraversalBaseRoot")
	var mutants := MutantService.new()
	var base_svc := BaseService.new()
	root.add_child(mutants)
	root.add_child(base_svc)
	# Registro de superviviente (como el del jugador): recibe todo. El de los mutados descarta lo `survivors_only`.
	var reg := TraversalRegistry.new()
	var feed := TraversalLinkFeed.new()
	feed.bind(reg)
	assert_eq(reg.link_count(), 0, "sin andamios no hay enlaces de base")

	var res: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(0, -2), 0, 0, &"", [], true)
	assert_true(bool(res["ok"]), "construye el muro alto")
	var sid: StringName = (res["record"] as Dictionary)["id"] as StringName
	assert_eq(reg.link_count(), 1, "el andamio publica su escalera")
	assert_eq(mutants.sim.traversal.link_count(), 0, "los mutados ni reciben la escalera del andamio (solo supervivientes)")
	var link: TraversalLink = reg.all_links()[0]
	assert_true(link.kind == TraversalLink.Kind.LADDER and link.two_way, "escalera de doble sentido")
	assert_near(link.to_pos.y, 2.75 + 0.06, 0.2, "sube a la cubierta del andamio")
	assert_true(link.from_pos.y < 0.5, "empieza en el suelo")

	# El jugador la tiene al alcance al pie (y arriba para bajar); los mutados no la usan (llegan arriba apilándose)
	assert_true(link.survivors_only, "la escalera del andamio es solo para supervivientes")
	var ability: TraversalAbility = TraversalAbility.make(2.2, true, 4.0, true)
	var foot: Vector3 = link.from_pos + Vector3(0.0, 0.0, 0.0)
	assert_false(TraversalInteractionLogic.find(reg, foot, Vector3.ZERO, ability).is_empty(), "jugador al pie: puede subir")
	var top: Dictionary = TraversalInteractionLogic.find(reg, link.to_pos, Vector3.ZERO, ability)
	assert_true(bool(top.get("reverse", false)), "jugador en la cubierta: puede bajar")
	var mutant_plan: Dictionary = TraversalPlanner.plan(reg, foot, link.to_pos + Vector3(0.0, 0.0, 0.3), TraversalAbility.make(2.2, true, 3.0))
	assert_true(mutant_plan["link"] == null, "un mutado al pie con el objetivo en la cubierta no sube por la escalera")

	base_svc.demolish_structure(sid, &"", false)
	assert_eq(reg.link_count(), 0, "al demoler el andamio se retira la escalera")
	feed.unbind()
	_unmount_root(root)


func _test_perched_records_hold_height_and_position() -> void:
	var sim := MutantSimLogic.new(7)
	sim.register_archetype(load("res://data/mutants/common_mutant.tres") as MutantArchetypeData)
	sim.near_radius = 5.0
	sim.mid_radius = 200.0
	var up: MutantRecord = sim.spawn_mutant(&"z_up", &"common", Vector3(30.0, 2.8, 0.0))
	var down: MutantRecord = sim.spawn_mutant(&"z_down", &"common", Vector3(30.0, 0.0, 6.0))
	for rec: MutantRecord in [up, down]:
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.target_id = &"p1"
		rec.alert_timer = 30.0
		rec.awareness = 1.0
	var start_up: Vector3 = up.position
	var start_down: Vector3 = down.position
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(30.0, 0.0, 20.0)}]
	for _i: int in 60:
		up.target_pos = targets[0]["pos"] as Vector3
		down.target_pos = targets[0]["pos"] as Vector3
		sim.step_all(0.1, Vector3.ZERO, targets)
	assert_true(up.lod_tier != SimLod.Tier.NEAR, "el registro elevado está en MID/FAR")
	assert_true(up.position.is_equal_approx(start_up), "un registro elevado sin superficie conocida no camina en el aire")
	assert_true(down.position.distance_to(start_down) > 1.0, "el de suelo sí avanza (control del test)")
