class_name TestCase
extends RefCounted
## Minimal assertion base for headless tests. Methods named test_* are run by run_tests.gd.

var failures: Array[String] = []
var expected_engine_errors: Array[String] = []


func expect_engine_error(message: String) -> void:
	expected_engine_errors.append(message)


func assert_true(cond: bool, msg := "") -> void:
	if not cond:
		failures.append("assert_true: %s" % msg)


func assert_eq(a, b, msg := "") -> void:
	if a != b:
		failures.append("assert_eq: %s != %s %s" % [a, b, msg])


func assert_near(a: float, b: float, tol := 1e-4, msg := "") -> void:
	if absf(a - b) > tol:
		failures.append("assert_near: %s vs %s (tol %s) %s" % [a, b, tol, msg])


## A private, editable chart with an airfield, three aircraft and named stations.
static func coastal_mission() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/coastal_mission.json"))
