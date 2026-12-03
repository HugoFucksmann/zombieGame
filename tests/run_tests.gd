extends SceneTree

## Ejecutor headless de pruebas unitarias:
##   godot --headless --script res://tests/run_tests.gd


func _init() -> void:
	var suites: Array[TestCaseBase] = [
		TestCore.new(),
		TestCombatLogic.new(),
		TestProgressionAndCommunity.new(),
		TestCompanionAi.new(),
		TestZombies.new(),
		TestAnimationClips.new(),
		TestSaveAndSerialization.new(),
		TestWorldCycle.new(),
	]

	var total_passed: int = 0
	var all_failures: Array[String] = []

	for suite: TestCaseBase in suites:
		suite.run()
		total_passed += suite.passed
		all_failures.append_array(suite.failures)

	print("=== Tests completados: %d aserciones OK, %d fallos ===" % [total_passed, all_failures.size()])
	for fail_msg: String in all_failures:
		push_error(fail_msg)
		print("  [FAIL] %s" % fail_msg)

	quit(0 if all_failures.is_empty() else 1)
