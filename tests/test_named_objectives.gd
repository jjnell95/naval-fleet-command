extends TestCase

const Plans := preload("res://scripts/simulation/battle_plans.gd")


func test_passage_counts_distinct_named_units_including_late_arrivals() -> void:
	var sc := Plans.build({"goal": Plans.Goal.PASSAGE})
	var gate: Dictionary = sc.objectives.victory[0]
	gate.count = 2
	assert_true(ScenarioWorkshop.validate(sc).contains("gate"))
	gate.callsigns.append("BLUE 01")
	assert_true(ScenarioWorkshop.validate(sc).contains("gate"))
	gate.callsigns = ["BLUE 01", "BLUE 03"]
	sc.units[2].editor_arrival_s = 60
	var saved := ScenarioWorkshop.export_scenario(sc)
	assert_eq(ScenarioWorkshop.validate(saved), "")
	saved.objectives.victory[0].count = 3
	assert_true(ScenarioWorkshop.validate(saved).contains("gate"))


# A player-authored contested station, independent of the Battle Plans goal list.
func _contest() -> Dictionary:
	var sc := Plans.build({"blue": 1})
	sc.objectives.victory = [{"id": "gate", "type": "hold_area", "faction": "BLUE", "opposed_by": "RED",
		"center_nm": [0, 0], "radius_nm": 1.5, "seconds": 120, "advantage": 1}]
	return sc


func test_contests_require_a_possible_lead_among_eligible_named_units() -> void:
	var sc := _contest()
	var task: Dictionary = sc.objectives.victory[0]
	task.callsigns = ["BLUE 01"]
	task.advantage = 2
	assert_true(ScenarioWorkshop.validate(sc).contains("lead"))
	task.callsigns.append("BLUE SUB 01")
	assert_true(ScenarioWorkshop.validate(sc).contains("lead"))
	task.callsigns.append("BLUE 02")
	assert_eq(ScenarioWorkshop.validate(sc), "")
	task.advantage = 1
	task.callsigns = ["BLUE SUB 01"]
	assert_true(ScenarioWorkshop.validate(sc).contains("aircraft"))
	task.erase("opposed_by")
	task.erase("advantage")
	assert_eq(ScenarioWorkshop.validate(sc), "", "A submarine can hold an uncontested area")


func test_recovery_counts_only_distinct_named_aircraft() -> void:
	var sc := coastal_mission()
	var landing: Dictionary = sc.objectives.victory[3]
	landing.count = 2
	landing.callsigns.append_array(["USNS Mercy", "Coast Guard 14"])
	assert_true(ScenarioWorkshop.validate(sc).contains("aircraft"))
	landing.callsigns.append("Greyhound 21")
	assert_eq(ScenarioWorkshop.validate(sc), "")


func test_scripted_changes_can_revise_a_named_requirement() -> void:
	var sc := Plans.build({"goal": Plans.Goal.PASSAGE})
	sc.objectives.victory[0].count = 2
	var patch := {"text": "New orders"}
	sc.events = [{"id": "new_orders", "at_s": 5, "variants": [{"id": "relief", "objectives": {"update": {"gate": patch}}}]}]
	assert_true(ScenarioWorkshop.validate(sc).contains("gate"), "Changing the label leaves the required count intact")
	patch["count"] = 1
	assert_eq(ScenarioWorkshop.validate(sc), "")


func test_an_arrival_variant_can_supply_an_eligible_platform() -> void:
	var sc := _contest()
	sc.objectives.victory[0].callsigns = ["Relief"]
	var base := {"callsign": "Relief", "platform": "usn_ssn_virginia", "faction": "BLUE", "position_nm": [0, 1]}
	var alternative := base.merged({"platform": "usns_ah_mercy"}, true)
	sc.events = [{"id": "arrive", "at_s": 20, "reinforcements": [base]}]
	assert_true(ScenarioWorkshop.validate(sc).contains("aircraft"))
	sc.events[0].variants = [{"id": "transfer", "reinforcements": [alternative]}]
	assert_eq(ScenarioWorkshop.validate(sc), "")


func test_malformed_event_changes_are_rejected_before_named_checks() -> void:
	var sc := Plans.build({"goal": Plans.Goal.PASSAGE})
	sc.objectives.victory[0].count = 2
	for bad in [1, {"complete": 1}, {"remove": null}, {"update": []}]:
		sc.events = [{"id": "orders", "objectives": bad}]
		assert_true(ScenarioWorkshop.validate(sc).contains("Event objectives"))
		sc.events = [{"id": "orders", "variants": [{"id": "late", "objectives": bad}]}]
		assert_true(ScenarioWorkshop.validate(sc).contains("Event objectives"))
