extends TestCase
## The editor chart draws a reach or hold area that names no centre where the game puts it, at
## the chart origin, instead of stopping its draw with a script error and leaving out every unit.


func _editor(victory: Array) -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var d := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	d["objectives"] = {"victory": victory, "defeat": []}
	assert_eq(ScenarioWorkshop.validate(d), "", "the mission is valid without a centre")
	assert_true(editor.load_dict(d))
	return editor


func test_a_hold_area_without_a_centre_is_drawn_at_the_game_centre() -> void:
	var task := {"id": "h", "type": "hold_area", "seconds": 600, "radius_nm": 5}
	var editor := _editor([task])
	var chart := editor._chart
	chart.size = Vector2(680, 490)
	chart.center = Vector2(3, -4)
	chart.ppn = 3
	var areas := chart._objective_areas()
	assert_eq(areas.size(), 1)
	assert_eq(areas[0]["at"], chart.w2s(MissionObjective.from_dict(task).center), "the game's default centre")
	assert_near(areas[0]["radius_px"], 15.0, 1e-4, "5 nm at 3 px a mile")
	assert_eq(areas[0]["label"], "HOLD AREA")
	editor.free()


func test_a_named_reach_area_without_a_centre_is_drawn() -> void:
	var editor := _editor([
		{"id": "r", "type": "reach_area", "radius_nm": 4, "chart_label": "Gate"},
		{"id": "t", "type": "time_elapsed", "seconds": 600},
	])
	var chart := editor._chart
	chart.size = Vector2(680, 490)
	var areas := chart._objective_areas()
	assert_eq(areas.size(), 1, "only area tasks are drawn")
	assert_eq(areas[0]["at"], chart.w2s(Vector2.ZERO), "the origin, as in the game")
	assert_eq(areas[0]["label"], "Gate")
	editor.free()
