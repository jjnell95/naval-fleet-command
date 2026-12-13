extends TestCase

const Plans := preload("res://scripts/simulation/battle_plans.gd")


func test_every_objective_and_region_generates_exportable_and_playable_orders() -> void:
	for goal in Plans.GOALS.size():
		for region in 4:
			var doc := Plans.build({"goal": goal, "region": region, "coasts": true, "blue": region, "red": 3 - region, "year": 1990 if region % 2 else 2027, "seed": 412})
			assert_true(not doc.is_empty(), "valid plan %d / %d" % [goal, region])
			if doc.is_empty():
				continue
			assert_eq(ScenarioWorkshop.validate(doc), "", doc.name)
			var saved: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(doc)))
			assert_eq(ScenarioWorkshop.validate(saved), "", doc.name + " after export")
			assert_eq(saved.objectives.victory.size(), 1)
			assert_eq(saved.objectives.victory[0].type, ["force_destroyed", "unit_lost", "reach_area", "hold_area", "time_elapsed"][goal])
			assert_eq(saved.objectives.loss.size(), 2 if goal in [Plans.Goal.PASSAGE, Plans.Goal.CONTROL] else 1)


func test_reusing_the_seed_repeats_the_roster_without_sharing_mutable_orders() -> void:
	var settings := {"seed": 947, "blue": 3, "red": 1, "weather": 2, "goal": Plans.Goal.CONTROL, "hour": 3, "minutes": 30}
	var first := Plans.build(settings)
	var second := Plans.build(settings)
	assert_eq(first, second)
	assert_eq(first.objectives.victory[0].opposed_by, "RED")
	assert_eq(first.objectives.loss[-1].seconds, 1800)
	assert_eq(first.environment.sea_state, 5)
	assert_true(first.start_time_utc.ends_with("23:00:00"))
	first.units[0].callsign = "No longer the original"
	assert_eq(second.units[0].callsign, "BLUE 01")
	settings.seed = 948
	assert_true(second.units != Plans.build(settings).units)


func test_copy_and_battle_plan_cancel_preserve_the_active_mission() -> void:
	var main: Main = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var original := main.simulation.scenario_path
	main._edit_copy("res://data/scenarios/northern_passage.json")
	var draft := main._editor.scenario.duplicate(true)
	assert_true(main._editor.visible and main._editor.opened_path().is_empty())
	assert_true(str(draft.id).begins_with("custom_copy_"))
	assert_eq(ScenarioLoader.load_file("res://data/scenarios/northern_passage.json").id, "northern_passage")
	main._open_planner()
	assert_true(main._planner.visible and not main._editor.visible)
	main._close_planner()
	assert_true(main._editor.visible and main._editor.scenario == draft)
	main._open_draft(Plans.build({"goal": Plans.Goal.PASSAGE}), false)
	assert_eq(main._editor.scenario.objectives.victory[0].type, "reach_area")
	main._editor.undo()
	assert_eq(main._editor.scenario, draft)
	assert_eq(main.simulation.scenario_path, original)
	main.free()


func test_every_shipped_mission_can_be_copied_and_exported_without_touching_the_source() -> void:
	var main: Main = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var editor := main._editor
	for entry: Dictionary in ScenarioIndex.list_all():
		if entry.custom:
			continue
		var source := ScenarioLoader.load_file(entry.path)
		main._edit_copy(entry.path)
		assert_eq(editor.opened_path(), "", entry.id)
		var exported: Dictionary = JSON.parse_string(editor.to_json())
		assert_eq(exported.id, "custom_copy_" + str(entry.path).get_file().get_basename())
		assert_eq(editor.validate(exported), "", entry.id)
		assert_eq(exported.units.size(), source.units.size(), entry.id)
		assert_eq(exported.events.size(), source.get("events", []).size(), entry.id)
		assert_eq(ScenarioLoader.load_file(entry.path).id, entry.id)
	main.free()
