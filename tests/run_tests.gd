extends SceneTree

## Ejecutor headless de pruebas unitarias:
##   godot --headless --script res://tests/run_tests.gd


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	# Esperar un frame asegura que `root` y los autoloads (EventBus) estén dentro del árbol
	# antes de montar servicios/nodos de integración y habilitar `get_tree()` / `_ready()`.
	await process_frame

	var suite_paths: Array[String] = [
		"res://tests/unit/test_core.gd",
		"res://tests/unit/test_combat_logic.gd",
		"res://tests/unit/test_combat_melee_bite.gd",
		"res://tests/unit/test_progression_and_community.gd",
		"res://tests/unit/test_companion_ai.gd",
		"res://tests/unit/test_mutants.gd",
		"res://tests/unit/test_traversal_planner.gd",
		"res://tests/unit/test_traversal_crossings.gd",
		"res://tests/unit/test_traversal_player.gd",
		"res://tests/unit/test_traversal_base.gd",
		"res://tests/unit/test_traversal_routing.gd",
		"res://tests/unit/test_mutant_detour.gd",
		"res://tests/unit/test_mutant_pile.gd",
		"res://tests/unit/test_traversal.gd",
		"res://tests/unit/test_animation_clips.gd",
		"res://tests/unit/test_save_and_serialization.gd",
		"res://tests/unit/test_world_cycle.gd",
		"res://tests/unit/test_world_chunks.gd",
		"res://tests/unit/test_world_city.gd",
		"res://tests/unit/test_world_generator.gd",
		"res://tests/unit/test_base.gd",
		"res://tests/unit/test_base_bloque_c.gd",
		"res://tests/unit/test_base_nav_and_pressure.gd",
		"res://tests/unit/test_services_integration.gd",
		"res://tests/unit/test_phase1_regressions.gd",
		"res://tests/unit/test_phase2_regressions.gd",
		"res://tests/unit/test_audio_logic.gd",
		"res://tests/unit/test_phase3_regressions.gd",
		"res://tests/unit/test_weapon_model_fit.gd",
		"res://tests/unit/test_asset_test_catalog.gd",
		"res://tests/unit/test_mutant_swarm_logic.gd",
		"res://tests/unit/test_base_economy_and_hazards.gd",
		"res://tests/unit/test_container_loot_logic.gd",
		"res://tests/unit/test_progression_serializer.gd",
		"res://tests/unit/test_data_integrity.gd",
		"res://tests/unit/test_ui_widgets.gd",
		"res://tests/unit/test_base_build_rules.gd",
	]

	var total_passed: int = 0
	var all_failures: Array[String] = []
	var event_bus: Node = root.get_node_or_null("EventBus")
	var prev_loot_conns: int = event_bus.get_signal_connection_list(&"loot_pickup_requested").size() if event_bus != null else 0
	if prev_loot_conns > 0:
		all_failures.append(
			"LEAK CHECK FAILED (antes de iniciar suites): loot_pickup_requested ya tiene %d listener(s): %s" % [
				prev_loot_conns, _describe_loot_listeners(event_bus)
			]
		)

	for path: String in suite_paths:
		var script_res: GDScript = load(path) as GDScript
		if script_res == null or not script_res.can_instantiate():
			all_failures.append("No se pudo cargar/compilar %s (regenerá .godot/global_script_class_cache.cfg si agregaste o moviste scripts con class_name)" % path)
			continue
		var suite: TestCaseBase = script_res.new() as TestCaseBase
		suite.run()
		total_passed += suite.passed
		all_failures.append_array(suite.failures)
		if event_bus != null:
			var after_loot_conns: int = event_bus.get_signal_connection_list(&"loot_pickup_requested").size()
			if after_loot_conns > prev_loot_conns:
				all_failures.append(
					"LEAK CHECK FAILED (%s): loot_pickup_requested subió de %d a %d (%s)" % [
						path, prev_loot_conns, after_loot_conns, _describe_loot_listeners(event_bus)
					]
				)
				prev_loot_conns = after_loot_conns

	# Vaciar nodos liberados con `queue_free()` durante las pruebas de integración antes de salir.
	await process_frame
	await process_frame

	print("=== Tests completados: %d aserciones OK, %d fallos ===" % [total_passed, all_failures.size()])
	for fail_msg: String in all_failures:
		push_error(fail_msg)
		print("  [FAIL] %s" % fail_msg)

	quit(0 if all_failures.is_empty() else 1)


static func _describe_loot_listeners(event_bus: Node) -> String:
	if event_bus == null:
		return ""
	var parts: Array[String] = []
	for conn_var: Variant in event_bus.get_signal_connection_list(&"loot_pickup_requested"):
		var conn: Dictionary = conn_var as Dictionary
		var cb: Callable = conn.get("callable", Callable()) as Callable
		var obj: Object = cb.get_object()
		var obj_desc: String = str(obj)
		if obj is Node:
			var node := obj as Node
			obj_desc = str(node.get_path()) if node.is_inside_tree() else "%s(detached)" % node.name
		parts.append("%s.%s" % [obj_desc, String(cb.get_method())])
	return ", ".join(parts)
