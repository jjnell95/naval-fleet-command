extends TestCase
## The source document owns the coordinates. The drawn land is its projection into Vector2.


func _start() -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._chart.size = Vector2(620, 500)
	return editor


func _islands() -> Dictionary:
	return {"source": "author's chart", "land": [
		{"id": "east", "name": "East", "points_nm": [[20.221752, 10.0], [26.12513, 10], [23, 15]], "info": ["survey", 1]},
		{"id": "west", "name": "West", "points_nm": [[-10.0225, 5.0], [-5, 5], [-7, 10]], "elevation_m": 123.54, "sector": 4},
	]}


func test_editing_one_island_retains_the_precision_and_fields_of_both() -> void:
	var editor := _start()
	var original := coastal_mission()
	original.terrain = _islands()
	assert_true(editor.load_dict(original))
	editor.select_coast(1)
	assert_near(editor._coast_elevation.value, 123.54, 0.0001, "show the imported height even between spinner steps")
	editor.select_coast(0)
	editor._coast_elevation.value = 60
	var expected := _islands()
	expected.land[0]["elevation_m"] = 60.0
	assert_eq(editor.scenario.terrain, expected)
	editor._coast_set_name("East Bank")
	expected.land[0].name = "East Bank"
	assert_eq(editor.scenario.terrain, expected, "changing the chart label should not replace the document id")
	editor.add_coast_point(Vector2(20.203, 12.09))
	expected.land[0].points_nm.append([20.2, 12.1])
	assert_eq(JSON.stringify(editor.scenario.terrain), JSON.stringify(expected))
	editor.undo_coast_point()
	expected.land[0].points_nm.pop_back()
	editor.finish_coast()
	assert_eq(editor.scenario.terrain, expected)
	assert_eq(editor._export_document().terrain, expected)
	# The JSON reader returns every number (including array entries) as a float.
	assert_eq(JSON.parse_string(editor.to_json()).terrain, JSON.parse_string(JSON.stringify(expected)))
	assert_eq(original.terrain, _islands())
	editor.free()


func test_undo_and_redo_preserve_the_coast_being_drawn_and_the_working_scale() -> void:
	var editor := _start()
	editor._set_mode(ScenarioEditor.Mode.COAST)
	var chart := editor._chart
	chart._zoom(Vector2(80, 72), 3.0)
	var zoom := chart.ppn
	var center := chart.center
	editor.add_coast_point(Vector2(2, 3))
	editor.add_coast_point(Vector2(8, 3))
	editor.add_coast_point(Vector2(4, 8))
	editor.finish_coast()
	var closed: Dictionary = editor.scenario.terrain.duplicate(true)
	assert_true(editor.on_land(Vector2(4, 4)))
	assert_eq(editor._history.size(), 3, "finish on valid land does not change the document")
	editor.undo()
	assert_eq(editor.coast_index, 0)
	assert_true(not editor.on_land(Vector2(4, 4)) and chart._land.mesh == null)
	assert_eq(zoom, chart.ppn)
	assert_eq(center, chart.center)
	editor.redo()
	assert_eq(editor.coast_index, -1, "the original triangle was finished")
	assert_eq(editor.scenario.terrain, closed)
	assert_true(editor.on_land(Vector2(4, 4)) and chart._land.mesh != null)
	editor.undo()
	editor.add_coast_point(Vector2(6, 15))
	assert_true(editor._redo.is_empty())
	assert_eq(editor.scenario.terrain.land.size(), 1)
	assert_true(editor.on_land(Vector2(6, 10)))
	editor.free()


func test_restore_deleted_island_when_another_coast_follows_it() -> void:
	var editor := _start()
	var doc := coastal_mission()
	doc.terrain = _islands()
	assert_true(editor.load_dict(doc))
	editor.select_coast(0)
	editor.delete_coast()
	assert_eq(editor.scenario.terrain.land, [doc.terrain.land[1]])
	assert_true(not editor.on_land(Vector2(23, 11)))
	editor.undo()
	assert_eq(editor.coast_index, 0)
	assert_eq(editor.scenario.terrain, doc.terrain)
	assert_true(editor.on_land(Vector2(23, 11)))
	editor.redo()
	assert_eq(editor.coast_index, -1)
	assert_eq(editor.scenario.terrain.land, [doc.terrain.land[1]])
	editor.free()


func test_discarding_an_incomplete_coast_and_removing_its_last_point_can_be_undone() -> void:
	var editor := _start()
	editor.add_coast_point(Vector2(0, 3))
	editor.undo_coast_point()
	editor.undo_coast_point()
	assert_eq(editor._history.size(), 2, "there was no second vertex to remove")
	editor.undo()
	editor.finish_coast()
	assert_true(editor.scenario.terrain.land.is_empty())
	editor.undo()
	assert_eq(editor.coast_index, 0)
	editor.add_coast_point(Vector2(7, 3))
	editor.add_coast_point(Vector2(5, 14))
	assert_true(editor.on_land(Vector2(5, 8)))
	editor.new_scenario()
	assert_eq(editor.coast_index, -1)
	editor.undo()
	assert_eq(editor.coast_index, 0)
	assert_true(editor.on_land(Vector2(5, 8)))
	editor.redo()
	assert_true(editor.scenario.terrain.land.is_empty())
	assert_eq(editor.coast_index, -1)
	editor.free()


func test_opening_a_chart_with_only_its_extent_uses_the_local_origin() -> void:
	var editor := _start()
	var draft := editor.scenario.duplicate(true)
	draft.map = {"extent_nm": 100}
	assert_eq(ScenarioWorkshop.structural_problem(draft), "")
	assert_true(editor.load_dict(draft))
	assert_eq(editor._chart.center, Vector2.ZERO)
	assert_near(editor._chart.ppn, 4.5, 0.0001)
	assert_eq(editor.scenario.map, draft.map, "view defaults must not change the imported chart")
	editor._objective_kind.select(3)
	editor._objective_kind.item_selected.emit(3)
	assert_eq(editor.scenario.objectives.victory[0].center_nm, [0.0, 20.0])
	editor.free()


func test_typing_a_label_and_later_changing_the_height_each_make_one_undo_step() -> void:
	var editor := _start()
	var doc := coastal_mission()
	doc.terrain = _islands()
	assert_true(editor.load_dict(doc))
	editor.select_coast(0)
	for label in ["E", "East ", "East Bank"]:
		editor._coast_name.text = label
		editor._coast_name.text_changed.emit(label)
	editor._coast_name.focus_exited.emit()
	editor._coast_elevation.value = 120
	editor._coast_set_elevation(120)
	editor._coast_set_name("East Bank")
	assert_eq(editor._history.size(), 2)
	editor.undo()
	assert_eq(editor._coast_name.text, "East Bank")
	assert_true(not editor.scenario.terrain.land[0].has("elevation_m"))
	editor.undo()
	assert_eq(editor.scenario.terrain, doc.terrain)
	assert_eq(editor._coast_name.text, "East")
	editor.redo()
	editor.redo()
	assert_eq(editor._coast_elevation.value, 120.0)
	assert_eq(editor._coast_name.text, "East Bank")
	editor.free()


func test_replacing_the_first_of_two_coasts_does_not_reuse_an_existing_id() -> void:
	var editor := _start()
	for x in [0.0, 10.0]:
		editor.add_coast_point(Vector2(x, 0))
		editor.add_coast_point(Vector2(x + 5, 0))
		editor.add_coast_point(Vector2(x, 5))
		editor.finish_coast()
	editor.select_coast(0)
	editor.delete_coast()
	editor.add_coast_point(Vector2(-2, 5))
	var islands: Array = editor.scenario.terrain.land
	assert_eq(islands.size(), 2)
	assert_true(islands[0].id != islands[1].id)
	editor.free()
