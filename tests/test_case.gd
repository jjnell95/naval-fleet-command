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


## Check every opening and scheduled position, including mutually exclusive event variants.
## Only names shared by every option can support an unconditional objective.
static func authored_units(sc: Dictionary, guaranteed_only := false) -> Array:
	var roster: Array = sc.get("units", []).duplicate()
	for event: Dictionary in sc.get("events", []):
		var base: Array = event.get("reinforcements", [])
		var options: Array = event.get("variants", [])
		if options.is_empty():
			roster.append_array(base)
			continue
		var common: Array = options[0].get("reinforcements", base).duplicate()
		for option: Dictionary in options:
			var arrivals: Array = option.get("reinforcements", base)
			if not guaranteed_only:
				roster.append_array(arrivals)
				continue
			var names := {}
			for row: Dictionary in arrivals:
				names[row["callsign"]] = row["faction"]
			common = common.filter(func(row: Dictionary) -> bool:
				return names.get(row["callsign"]) == row["faction"])
		if guaranteed_only:
			roster.append_array(common)
	return roster
