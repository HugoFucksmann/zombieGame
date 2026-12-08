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
		"res://tests/unit/test_progression_and_community.gd",
		"res://tests/unit/test_companion_ai.gd",
		"res://tests/unit/test_zombies.gd",
		"res://tests/unit/test_animation_clips.gd",
		"res://tests/unit/test_save_and_serialization.gd",
		"res://tests/unit/test_world_cycle.gd",
		"res://tests/unit/test_world_chunks.gd",
		"res://tests/unit/test_base.gd",
		"res://tests/unit/test_base_bloque_c.gd",
		"res://tests/unit/test_base_nav_and_pressure.gd",
		"res://tests/unit/test_services_integration.gd",
	]

	var total_passed: int = 0
	var all_failures: Array[String] = []

	for path: String in suite_paths:
		var script_res: GDScript = load(path) as GDScript
		if script_res == null or not script_res.can_instantiate():
			all_failures.append("No se pudo cargar/compilar %s (regenerá .godot/global_script_class_cache.cfg si agregaste o moviste scripts con class_name)" % path)
			continue
		var suite: TestCaseBase = script_res.new() as TestCaseBase
		suite.run()
		total_passed += suite.passed
		all_failures.append_array(suite.failures)

	# Vaciar nodos liberados con `queue_free()` durante las pruebas de integración antes de salir.
	await process_frame
	await process_frame

	print("=== Tests completados: %d aserciones OK, %d fallos ===" % [total_passed, all_failures.size()])
	for fail_msg: String in all_failures:
		push_error(fail_msg)
		print("  [FAIL] %s" % fail_msg)

	quit(0 if all_failures.is_empty() else 1)
