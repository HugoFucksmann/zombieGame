class_name TestCaseBase
extends RefCounted

## Base ligera de aserciones para pruebas unitarias headless sin dependencias externas.

var failures: Array[String] = []
var passed: int = 0


func assert_true(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append("ASSERT_TRUE FAILED: %s" % msg)


func assert_false(cond: bool, msg: String) -> void:
	assert_true(not cond, msg)


func assert_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failures.append("ASSERT_EQ FAILED (%s): got=%s expected=%s" % [msg, str(actual), str(expected)])


func assert_near(actual: float, expected: float, eps: float, msg: String) -> void:
	if absf(actual - expected) <= eps:
		passed += 1
	else:
		failures.append("ASSERT_NEAR FAILED (%s): got=%f expected=%f" % [msg, actual, expected])
