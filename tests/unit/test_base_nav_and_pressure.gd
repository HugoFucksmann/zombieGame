class_name TestBaseNavAndPressure
extends TestCaseBase


func run() -> void:
	_test_nav_graph_door_cost_target_selection_and_elevated_mapping()
	_test_max_two_attackers_and_queue_overflow()
	_test_pressure_threshold_hysteresis_tank_weight_and_crossing()
	_test_crossing_state_collision_and_knockdown()
	_test_half_wall_immediate_rollover_and_wear_integration()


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


func _load_common_arch() -> MutantArchetypeData:
	var a := load("res://data/mutants/common_mutant.tres") as MutantArchetypeData
	return a if a != null else MutantArchetypeData.new()


func _load_tank_arch() -> MutantArchetypeData:
	var a := load("res://data/mutants/tank_mutant.tres") as MutantArchetypeData
	return a if a != null else MutantArchetypeData.new()


func _load_horde_config() -> MutantHordeConfigData:
	var c := load("res://data/mutants/horde_config.tres") as MutantHordeConfigData
	return c if c != null else MutantHordeConfigData.new()


func _test_nav_graph_door_cost_target_selection_and_elevated_mapping() -> void:
	var grid := BaseGridLogic.new()
	# Recinto sellado de 4 muros alrededor de celda (-2, 0) -> mundo (-4, 0, 0)
	for r: int in range(4):
		grid.place_structure(&"base_wall", Vector2i(-2, 0), 0, r)

	# Recinto con puerta abierta en lado Norte (-Z) alrededor de celda (1, 0) -> mundo (2, 0, 0)
	var door_rec: Dictionary = grid.place_structure(&"base_door", Vector2i(1, 0), 0, 0)
	grid.place_structure(&"base_wall", Vector2i(1, 0), 0, 1)
	grid.place_structure(&"base_wall", Vector2i(1, 0), 0, 2)
	grid.place_structure(&"base_wall", Vector2i(1, 0), 0, 3)
	var door_id: StringName = door_rec["id"] as StringName
	assert_true(bool(grid.toggle_door(door_id)["is_open"]), "starter test door toggles open")

	var nav := BaseNavGraphLogic.new()
	nav.set_edges(grid.base_center, grid.config.cell_size_m, grid.config.build_radius_m, grid.export_nav_edges(0))
	assert_true(nav.has_edges(), "BaseNavGraphLogic receives exported base edges")

	var z_pos := Vector3(-4.0, 0.05, -4.0) # celda (-2, -2)
	var t_sealed := {
		"id": &"p_sealed",
		"pos": Vector3(-4.0, 0.05, 0.0), # 4.0 m directo detrás de muro de 260 HP
		"visibility_mult": 1.0,
		"flashlight_on": false,
	}
	var t_open_elevated := {
		"id": &"p_open_high",
		"pos": Vector3(2.0, 4.0, 0.0), # 7.21 m más lejos y elevado en piso 2, pero con puerta abierta
		"visibility_mult": 1.0,
		"flashlight_on": false,
	}
	var targets: Array[Dictionary] = [t_sealed, t_open_elevated]
	nav.update_target_fields(targets, 3.85, 18.0)

	# Mapeo de actor elevado sobre la celda de suelo debajo de él
	assert_eq(nav.world_to_cell(t_open_elevated["pos"] as Vector3), Vector2i(1, 0), "elevated target maps onto underlying ground cell")

	var cost_sealed: float = nav.get_target_route_cost(z_pos, &"p_sealed", t_sealed["pos"] as Vector3)
	var cost_open: float = nav.get_target_route_cost(z_pos, &"p_open_high", t_open_elevated["pos"] as Vector3)
	assert_true(cost_open < cost_sealed, "open door route has lower cost than closer target behind solid wall")

	# Objetivo fuera de la lista viva (p. ej. aliado muerto): su campo se cachea y se rehace solo si cambia de celda
	var ghost_pos := Vector3(-4.0, 0.05, 0.0)
	var nav_a: Dictionary = nav.query_navigation(z_pos, &"p_gone", ghost_pos)
	var nav_b: Dictionary = nav.query_navigation(z_pos, &"p_gone", ghost_pos)
	assert_eq(nav._extra_fields.size(), 1, "untracked target field is cached once")
	assert_near(float(nav_a["route_cost"]), float(nav_b["route_cost"]), 0.0001, "cached untracked field gives same route")
	assert_near(float(nav_a["route_cost"]), cost_sealed, 0.01, "untracked field matches tracked field for same goal")
	nav.query_navigation(z_pos, &"p_gone", Vector3(2.0, 0.05, 0.0))
	assert_eq(nav._extra_fields.size(), 1, "moving the untracked goal rebuilds its entry instead of adding another")

	# Percepción elige al jugador de menor costo de ruta (aunque p_sealed esté más cerca en línea recta)
	var common_arch: MutantArchetypeData = _load_common_arch()
	var horde_cfg: MutantHordeConfigData = _load_horde_config()
	var rec := MutantRecord.new()
	rec.mutant_id = &"z_nav"
	rec.position = z_pos
	rec.yaw = PI # mirando hacia +Z
	var records: Dictionary = {&"z_nav": rec}
	for _i: int in range(12):
		MutantPerceptionLogic.step_perception(
			rec, common_arch, 0.15, targets, records, true, Callable(), horde_cfg, {}, nav
		)
	assert_eq(rec.target_id, &"p_open_high", "mutant targets lower route-cost player through open door instead of closer walled player")

	var nav_res: Dictionary = nav.query_navigation(z_pos, &"p_open_high", t_open_elevated["pos"] as Vector3)
	assert_true(bool(nav_res["has_path"]), "nav graph provides path toward open-door player")
	assert_true((nav_res["waypoint"] as Vector3).x > z_pos.x, "waypoint detours laterally toward open door cell")

	# Al cerrar la puerta se recalcula el grafo y sube el costo de ruta al objetivo encerrado
	grid.toggle_door(door_id)
	nav.set_edges(grid.base_center, grid.config.cell_size_m, grid.config.build_radius_m, grid.export_nav_edges(0))
	nav.update_target_fields(targets, 3.85, 18.0)
	var cost_after_close: float = nav.get_target_route_cost(z_pos, &"p_open_high", t_open_elevated["pos"] as Vector3)
	assert_true(cost_after_close > cost_open + 5.0, "closing door dynamically increases route cost in BaseNavGraphLogic")


func _test_max_two_attackers_and_queue_overflow() -> void:
	var grid := BaseGridLogic.new()
	# Recinto con Reja en Norte (-Z) y Muros en los demás lados para forzar ataque por la Reja (180 HP < 260 HP)
	var fence_rec: Dictionary = grid.place_structure(&"base_fence", Vector2i(0, 0), 0, 0)
	var fence_id: StringName = fence_rec["id"] as StringName
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 1)
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 2)
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 3)

	var sim := MutantSimLogic.new(77)
	sim.config = _load_horde_config()
	sim.register_archetype(_load_common_arch())
	sim.register_archetype(_load_tank_arch())
	sim.sync_base_nav_edges(grid.base_center, grid.config.cell_size_m, grid.config.build_radius_m, grid.export_nav_edges(0))

	var targets: Array[Dictionary] = [{
		"id": &"p1",
		"pos": Vector3(0.0, 0.05, 0.2),
		"visibility_mult": 1.0,
		"flashlight_on": false,
	}]

	var z_ids: Array[StringName] = []
	for i: int in range(5):
		var zid := StringName("zq_%d" % i)
		var r: MutantRecord = sim.spawn_mutant(zid, &"common", Vector3(-0.4 + float(i) * 0.2, 0.05, -1.65))
		r.lod_tier = SimLod.Tier.NEAR
		r.ai_state = MutantStateMachine.AiState.CHASE
		r.target_id = &"p1"
		r.target_pos = Vector3(0.0, 0.05, 0.2)
		r.alert_timer = 7.0
		r.awareness = 1.0
		r.yaw = PI
		z_ids.append(zid)

	var observer := Vector3(0.0, 0.05, -1.65)
	var fence_damage_total: float = 0.0
	for _step: int in range(10): # 1.0 s (< 2.0 s cross interval, dentro del ciclo ATTACK)
		var atks: Array[Dictionary] = sim.step_all(0.1, observer, targets)
		for atk: Dictionary in atks:
			if atk["target_id"] == fence_id:
				fence_damage_total += float(atk["damage"])

	var attackers: int = 0
	var queued: int = 0
	var piled: int = 0
	var in_attack_state: int = 0
	for zid: StringName in z_ids:
		var r := sim.records[zid] as MutantRecord
		if r.barrier_role == MutantRecord.BarrierRole.ATTACKER:
			attackers += 1
		elif r.barrier_role == MutantRecord.BarrierRole.QUEUED:
			queued += 1
		elif MutantStateMachine.is_held(r.ai_state):
			piled += 1
		if r.ai_state == MutantStateMachine.AiState.ATTACK:
			in_attack_state += 1

	assert_eq(attackers, 2, "only 2 mutants hold ATTACKER slot per barrier contact cell")
	assert_eq(queued + piled, 3, "overflowing mutants wait in QUEUED role on contact cell (or already joined the pile)")
	assert_true(piled >= 1, "3 queued reach the pressure threshold: the overflow starts a physical pile")
	assert_eq(in_attack_state, 2, "only the 2 active attackers enter ATTACK state")
	assert_true(fence_damage_total > 0.0, "active barrier attackers deal damage to the fence")


func _test_pressure_threshold_hysteresis_tank_weight_and_crossing() -> void:
	# Verificación de umbral cuadrático U(h) = U_reja * (h / 2)^2
	assert_near(MutantBarrierPressureLogic.compute_threshold(2.0, 3.0), 3.0, 0.001, "2m fence threshold equals U_reja")
	assert_near(MutantBarrierPressureLogic.compute_threshold(4.0, 3.0), 12.0, 0.001, "4m high wall threshold equals 4x fence threshold")

	var grid := BaseGridLogic.new()
	var fence_rec: Dictionary = grid.place_structure(&"base_fence", Vector2i(0, 0), 0, 0)
	var fence_id: StringName = fence_rec["id"] as StringName
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 1)
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 2)
	grid.place_structure(&"base_wall", Vector2i(0, 0), 0, 3)

	var nav := BaseNavGraphLogic.new()
	nav.set_edges(grid.base_center, grid.config.cell_size_m, grid.config.build_radius_m, grid.export_nav_edges(0))
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.05, 0.2)}]
	nav.update_target_fields(targets, 3.85, 18.0)

	var common_arch: MutantArchetypeData = _load_common_arch()
	var tank_arch: MutantArchetypeData = _load_tank_arch()
	var cfg: MutantHordeConfigData = _load_horde_config()
	var archs: Dictionary = {&"common": common_arch, &"tank": tank_arch}
	var pressure := MutantBarrierPressureLogic.new()

	var recs: Dictionary = {}
	for i: int in range(4): # 2 atacantes + 2 en cola -> presión 2.0 (< 3.0)
		var r := MutantRecord.new()
		r.mutant_id = StringName("zc_%d" % i)
		r.archetype_id = &"common"
		r.lod_tier = SimLod.Tier.NEAR
		r.ai_state = MutantStateMachine.AiState.CHASE
		r.target_id = &"p1"
		r.target_pos = Vector3(0.0, 0.05, 0.2)
		r.position = Vector3(-0.3 + float(i) * 0.2, 0.05, -1.65)
		recs[r.mutant_id] = r

	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var f0: Dictionary = pressure.get_face_state(fence_id, -1)
	assert_near(float(f0.get("pressure", -1.0)), 2.0, 0.001, "2 queued commons generate pressure 2.0")
	assert_false(bool(f0.get("pile_active", true)), "pile stays inactive below threshold 3.0")

	# Sumamos 3er común en cola -> presión 3.0 >= 3.0 -> se activa pila
	var r4 := MutantRecord.new()
	r4.mutant_id = &"zc_4"
	r4.archetype_id = &"common"
	r4.lod_tier = SimLod.Tier.NEAR
	r4.ai_state = MutantStateMachine.AiState.CHASE
	r4.target_id = &"p1"
	r4.target_pos = Vector3(0.0, 0.05, 0.2)
	r4.position = Vector3(0.0, 0.05, -1.9)
	recs[&"zc_4"] = r4

	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var f1: Dictionary = pressure.get_face_state(fence_id, -1)
	assert_near(float(f1.get("pressure", -1.0)), 3.0, 0.001, "3 queued commons reach pressure 3.0")
	assert_true(bool(f1.get("pile_active", false)), "pile activates upon reaching threshold 3.0")

	# Histéresis: al bajar presión a 2.0 (>= 1.5), la pila sigue activa
	recs.erase(&"zc_4")
	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var f2: Dictionary = pressure.get_face_state(fence_id, -1)
	assert_near(float(f2.get("pressure", -1.0)), 2.0, 0.001, "pressure drops to 2.0")
	assert_true(bool(f2.get("pile_active", false)), "hysteresis keeps pile active above 50% of threshold")

	# Al bajar por debajo de la mitad (< 1.5), la pila se deshace
	recs.erase(&"zc_3")
	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var f3: Dictionary = pressure.get_face_state(fence_id, -1)
	assert_near(float(f3.get("pressure", -1.0)), 1.0, 0.001, "pressure drops to 1.0")
	assert_false(bool(f3.get("pile_active", true)), "pile collapses when pressure falls below half threshold")

	# Peso del Tanque = 3: 1 Tanque solo en cola detrás de 2 comunes dispara la pila (= 3.0) y empuja 1 común a CROSSING
	recs.erase(&"zc_2")
	var r_tank := MutantRecord.new()
	r_tank.mutant_id = &"zt_0"
	r_tank.archetype_id = &"tank"
	r_tank.lod_tier = SimLod.Tier.NEAR
	r_tank.ai_state = MutantStateMachine.AiState.CHASE
	r_tank.target_id = &"p1"
	r_tank.target_pos = Vector3(0.0, 0.05, 0.2)
	r_tank.position = Vector3(0.15, 0.05, -2.05) # más atrás -> queda en cola (peso 3.0)
	recs[&"zt_0"] = r_tank

	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var ft: Dictionary = pressure.get_face_state(fence_id, -1)
	assert_near(float(ft.get("pressure", -1.0)), 3.0, 0.001, "queued Tank contributes pressure weight 3.0")
	assert_true(bool(ft.get("pile_active", false)), "queued Tank immediately activates pile")

	# Pila física: el tanque se planta como escalón (1.1 m) y un común trepa por encima de él.
	var piles := MutantPileLogic.new()
	var crossed_id: StringName = &""
	for _i: int in 40:
		var reports: Array[Dictionary] = pressure.step_barriers(0.1, recs, nav, archs, cfg)
		for ev: Dictionary in piles.step(0.1, recs, archs, cfg, reports):
			if ev["event"] == MutantPileLogic.EVENT_CLIMB and crossed_id == &"":
				crossed_id = ev["mutant_id"] as StringName
		if crossed_id != &"":
			break
	assert_true(crossed_id != &"", "active pile launches a climber over the 2m fence")
	assert_eq((recs[&"zt_0"] as MutantRecord).pile_role, MutantRecord.PileRole.BRACE, "the tank braces against the fence as a step")
	assert_true(crossed_id != &"zt_0", "2m fence crossing selects eligible common climber rather than 1.1m-cap tank")
	assert_eq((recs[crossed_id] as MutantRecord).ai_state, MutantStateMachine.AiState.CROSSING, "launched mutant enters CROSSING state")


func _test_crossing_state_collision_and_knockdown() -> void:
	var root: Node3D = _mount_root("TestCrossingActorRoot")
	var actor := MutantActor3D.new()
	root.add_child(actor)

	var common_arch: MutantArchetypeData = _load_common_arch()
	var tank_arch: MutantArchetypeData = _load_tank_arch()
	var cfg: MutantHordeConfigData = _load_horde_config()
	var v := MutantVariantData.new()

	var rec_c := MutantRecord.new()
	rec_c.mutant_id = &"zc_cross"
	rec_c.archetype_id = &"common"
	rec_c.position = Vector3(0.0, 0.05, -1.5)
	rec_c.target_id = &"p1"
	MutantVaultLogic.start_crossing(rec_c, common_arch, Vector3(0.0, 0.05, 0.2), 2.0, cfg, 1.0)
	assert_eq(rec_c.ai_state, MutantStateMachine.AiState.CROSSING, "start_crossing sets AiState.CROSSING")

	actor.activate(rec_c, common_arch, v)
	actor.step_physics(0.016)
	assert_eq(actor.collision_mask, 0, "CROSSING actor clears collision_mask to ignore players and base pieces")
	assert_eq(actor.collision_layer, 4, "CROSSING actor remains hittable on collision_layer 4")

	var finished: bool = false
	for _i: int in range(20):
		if MutantVaultLogic.step_crossing(rec_c, 0.1, cfg):
			finished = true
			break
	assert_true(finished, "step_crossing completes trajectory across barrier")
	assert_true(rec_c.position.is_equal_approx(Vector3(0.0, 0.05, 0.2)), "CROSSING lands at opposite ground point")
	assert_eq(rec_c.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "common mutant enters KNOCKED_DOWN on CROSSING landing")
	assert_near(rec_c.state_timer, 2.0, 0.01, "common mutant remains knocked down for 2.0 s after crossing")

	var rec_t := MutantRecord.new()
	rec_t.mutant_id = &"zt_cross"
	rec_t.archetype_id = &"tank"
	rec_t.position = Vector3(0.0, 0.05, -1.5)
	rec_t.target_id = &"p1"
	MutantVaultLogic.start_crossing(rec_t, tank_arch, Vector3(0.0, 0.05, 0.2), 1.0, cfg, 1.0)
	for _j: int in range(20):
		if MutantVaultLogic.step_crossing(rec_t, 0.1, cfg):
			break
	assert_eq(rec_t.ai_state, MutantStateMachine.AiState.CHASE, "tank immune to fall knockdown resumes CHASE upright after crossing")

	_unmount_root(root)


func _test_half_wall_immediate_rollover_and_wear_integration() -> void:
	var base_sync_conns: int = EventBus.get_signal_connection_list(&"base_nav_edges_synced").size()
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()
	var root: Node3D = _mount_root("TestHalfWallIntegrationRoot")

	var base_svc := BaseService.new()
	var mutants := MutantService.new()
	var player := Node3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.set_meta(EntityTags.META_ENTITY_ID, &"p1")
	player.position = Vector3(0.0, 0.05, 1.2)

	root.add_child(base_svc)
	root.add_child(mutants)
	root.add_child(player)

	var build_res: Dictionary = base_svc.build_structure(&"base_half_wall", Vector2i(0, 0), 0, 0, &"", [], true)
	assert_true(bool(build_res["ok"]), "builds Medio muro at cell (0,0) North border")
	var hw_id: StringName = (build_res["record"] as Dictionary)["id"] as StringName
	var hw_max_hp: float = float((build_res["record"] as Dictionary)["max_hp"])
	assert_true(mutants.sim.nav_graph.has_edges(), "BaseService syncs base_half_wall edge to MutantService nav_graph")

	var zid: StringName = mutants.spawn_mutant(&"common", Vector3(0.0, 0.05, -1.55))
	var zrec := mutants.sim.records[zid] as MutantRecord
	zrec.lod_tier = SimLod.Tier.NEAR
	zrec.ai_state = MutantStateMachine.AiState.CHASE
	zrec.target_id = &"p1"
	zrec.target_pos = player.global_position
	zrec.alert_timer = 7.0
	zrec.awareness = 1.0
	zrec.yaw = PI

	# Primer tick: el mutado cruza inmediatamente el medio muro y le aplica desgaste por cruce
	mutants._physics_process(0.05)
	assert_eq(zrec.ai_state, MutantStateMachine.AiState.CROSSING, "mutant approaching Medio muro rolls over immediately into CROSSING")
	var hw_after: Dictionary = base_svc.grid.get_structure(hw_id)
	assert_near(float(hw_after["hp"]), hw_max_hp - 6.0, 0.01, "crossing Medio muro applies climb_wear_per_cross damage")

	# Completar cruce y verificar caída de 2 s del otro lado
	for _k: int in range(12):
		mutants._physics_process(0.1)
		if zrec.ai_state == MutantStateMachine.AiState.KNOCKED_DOWN:
			break
	assert_true(zrec.position.z > -0.5, "mutant lands on far side of Medio muro")
	assert_eq(zrec.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "mutant enters KNOCKED_DOWN after Medio muro rollover")
	assert_true(zrec.state_timer > 1.5, "knockdown timer preserves ~2.0 s stun after rollover")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"base_nav_edges_synced").size(), base_sync_conns, "no leaked base_nav_edges_synced listeners")
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "no leaked damage_requested listeners")
