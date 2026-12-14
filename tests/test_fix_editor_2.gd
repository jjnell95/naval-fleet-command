extends TestCase
## The editor shows and draws an area task's radius as the game plays it: the game's default when
## the task names none, and an authored sub-mile radius exactly.


func _editor() -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	return editor


func _load(editor: ScenarioEditor, victory: Array) -> void:
	var d := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	d["objectives"] = {"victory": victory, "defeat": []}
	assert_true(editor.load_dict(d))
	editor._task_index = 0
	editor._sync_task()


func test_an_area_without_a_radius_shows_the_radius_the_game_uses() -> void:
	var editor := _editor()
	var task := {"id": "r", "type": "reach_area", "center_nm": [0, -10]}
	var game_radius := MissionObjective.from_dict(task).radius_nm
	_load(editor, [task])
	assert_near(editor._objective_radius.value, game_radius, 1e-4, "the inspector")
	var chart := editor._chart
	chart.ppn = 2
	assert_near(chart._objective_areas()[0]["radius_px"], game_radius * 2, 1e-4, "the chart")
	editor._objective_count.value = 3
	var saved: Dictionary = ScenarioWorkshop.export_scenario(editor.scenario)["objectives"]["victory"][0]
	assert_eq(saved["count"], 3)
	assert_near(MissionObjective.from_dict(saved).radius_nm, editor._objective_radius.value, 1e-4,
		"after another field is edited the saved task still plays the radius shown")
	editor.free()


func test_a_sub_mile_radius_is_shown_and_kept() -> void:
	var editor := _editor()
	assert_true(editor.load_dict(coastal_mission()))
	editor._task_index = 0
	editor._sync_task()
	var task: Dictionary = editor.scenario["objectives"]["victory"][0]
	assert_near(float(task["radius_nm"]), 0.65, 1e-6, "The fixture's first task is a sub-mile area")
	assert_near(editor._objective_radius.value, 0.65, 1e-6, "the inspector shows it")
	editor._objective_radius.value = 1.5
	assert_near(float(task["radius_nm"]), 1.5, 1e-6, "an authored 1.5 nm is kept")
	editor._objective_radius.value = 0.65
	assert_near(float(task["radius_nm"]), 0.65, 1e-6, "and 0.65 nm can be entered")
	editor.free()
