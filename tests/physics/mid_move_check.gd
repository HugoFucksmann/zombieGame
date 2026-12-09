extends SceneTree

## Verificación con física real del avance de mutados MID/FAR (`MutantLightMoveBlocker` + `MutantSimLogic.move_blocker`):
##   godot --headless --script res://tests/physics/mid_move_check.gd
## Una valla salteable debe cruzarse; un muro largo no; un muro corto se rodea.

var _fails: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	_add_box(root_node, Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0), &"") # suelo
	_add_box(root_node, Vector3(0.0, 0.48, -20.0), Vector3(7.4, 0.96, 0.28), EntityTags.GROUP_CLIMBABLE_OBSTACLE) # valla
	_add_box(root_node, Vector3(40.0, 0.9, -20.0), Vector3(3.4, 1.8, 0.7), &"") # muro corto
	_add_box(root_node, Vector3(0.0, 0.9, -60.0), Vector3(400.0, 1.8, 0.7), &"") # muro larguísimo
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = root_node.get_world_3d().direct_space_state

	var arch := MutantArchetypeData.new()
	arch.archetype_id = &"common"
	arch.walk_speed = 1.5
	arch.chase_speed = 4.0
	var sim := MutantSimLogic.new(5)
	sim.register_archetype(arch)
	sim.move_blocker = func(a: Vector3, b: Vector3) -> Vector3: return MutantLightMoveBlocker.resolve(space, a, b)
	var los_ok := func(_a: Vector3, _b: Vector3) -> bool: return true

	# Observador lejos: todos quedan en MID
	var observer := Vector3(0.0, 0.0, 70.0)
	var goal := Vector3(0.0, 0.0, 0.0)
	var specs: Dictionary = {
		&"z_fence": Vector3(0.0, 0.05, -30.0),
		&"z_short": Vector3(40.0, 0.05, -30.0),
		&"z_long": Vector3(-40.0, 0.05, -70.0),
	}
	for id: StringName in specs.keys():
		var z := sim.spawn_mutant(id, &"common", specs[id] as Vector3)
		z.ai_state = MutantStateMachine.AiState.CHASE
		z.target_id = &"p1"
		z.target_pos = Vector3(z.position.x, 0.0, 0.0)
		z.alert_timer = 120.0
	var targets: Array[Dictionary] = []
	for id: StringName in specs.keys():
		var p: Vector3 = specs[id] as Vector3
		targets.append({"id": &"p1", "pos": Vector3(p.x, 0.0, 0.0)})
	# Un único objetivo por carril no existe: usamos el último; fijamos target_pos a mano en cada paso
	for _i: int in 400:
		for id2: StringName in specs.keys():
			var zr: MutantRecord = sim.records[id2] as MutantRecord
			zr.alert_timer = 120.0
			zr.target_pos = Vector3(zr.position.x if id2 != &"z_short" else 40.0, 0.0, 0.0)
		var one: Array[Dictionary] = []
		sim.step_all(0.1, observer, one, los_ok)

	var zf: MutantRecord = sim.records[&"z_fence"] as MutantRecord
	var zs: MutantRecord = sim.records[&"z_short"] as MutantRecord
	var zl: MutantRecord = sim.records[&"z_long"] as MutantRecord
	_check(zf.position.z > -19.0, "MID cruza la valla salteable (z=%.2f)" % zf.position.z)
	_check(zs.position.z > -19.0, "MID rodea el muro corto (z=%.2f)" % zs.position.z)
	_check(zl.position.z < -60.5, "MID no atraviesa un muro larguísimo (z=%.2f)" % zl.position.z)
	print("=== mid_move_check: %s ===" % ("OK" if _fails == 0 else "%d FALLOS" % _fails))
	quit(0 if _fails == 0 else 1)


func _add_box(parent: Node3D, pos: Vector3, size_vec: Vector3, group_name: StringName) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	if group_name != &"":
		body.add_to_group(group_name)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_vec
	col.shape = box
	body.add_child(col)
	parent.add_child(body)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   %s" % msg)
	else:
		_fails += 1
		print("  FAIL %s" % msg)
