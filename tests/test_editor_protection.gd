extends TestCase


func _editor(input: Dictionary) -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	assert_true(editor.load_dict(input))
	return editor


func _mission() -> Dictionary:
	var sc := coastal_mission()
	sc.objectives.loss = [
		{"type": "unit_lost", "id": "first", "callsigns": ["USNS Mercy"], "text": "Keep Mercy safe"},
		{"type": "unit_lost", "id": "second", "callsigns": ["USS San Antonio"], "text": "Keep San Antonio safe"},
		{"type": "unit_lost", "id": "protect", "callsigns": ["Greyhound 21"], "caused_by": "BLUE", "text": "Special rule"},
	]
	return sc


func test_protect_reads_every_unconditional_rule_and_keeps_authored_rules_separate() -> void:
	var sc := _mission()
	var editor := _editor(sc)
	var original := editor.scenario.duplicate(true)
	editor.select_unit(1)
	assert_true(editor._protect.button_pressed, "second rule is shown")
	editor.select_unit(3)
	assert_true(not editor._protect.button_pressed, "a filtered loss only applies under special conditions")
	editor._protect.button_pressed = true
	assert_eq(editor.scenario.objectives.loss.slice(0, 3), sc.objectives.loss, "authored rules unchanged")
	assert_eq(editor.scenario.objectives.loss.size(), 4)
	assert_eq(editor.scenario.objectives.loss.back().id, "protect_2")
	editor.undo()
	assert_eq(editor.scenario, original)
	assert_true(not editor._protect.button_pressed)
	editor.redo()
	assert_true(editor._protect.button_pressed)
	editor.select_unit(5)
	editor._protect.button_pressed = true
	assert_eq(editor.scenario.objectives.loss.size(), 4)
	assert_eq(editor.scenario.objectives.loss.back().callsigns, ["Greyhound 21", "Lifeguard 6"])
	editor._protect.button_pressed = false
	editor.select_unit(3)
	editor._protect.button_pressed = false
	assert_eq(editor.scenario, original)
	editor.free()


func test_unchecking_a_unit_in_two_lists_undoes_in_one_step_without_changing_a_gated_rule() -> void:
	var sc := _mission()
	sc.objectives.loss[0].callsigns.append("USS San Antonio")
	sc.objectives.loss.append({"type": "unit_lost", "id": "gate", "callsigns": ["USNS Mercy"], "after": ["coast_survey"]})
	var editor := _editor(sc)
	var before := editor.scenario.duplicate(true)
	editor.select_unit(0)
	editor._protect.button_pressed = false
	var loss: Array = editor.scenario.objectives.loss
	assert_eq(loss[0].callsigns, ["USS San Antonio"])
	assert_eq(loss.back(), sc.objectives.loss.back())
	assert_true(not editor._protected_names().has("USNS Mercy"))
	editor.select_unit(1)
	editor._protect.button_pressed = false
	assert_eq(editor.scenario.objectives.loss, sc.objectives.loss.slice(2))
	editor.undo()
	assert_eq(editor.selected_index, 1)
	assert_true(editor._protect.button_pressed)
	editor.undo()
	assert_eq(editor.scenario, before)
	assert_eq(editor.selected_index, 0)
	assert_true(editor._protect.button_pressed)
	editor.free()


func test_delete_prunes_only_affected_loss_rules_and_restores_every_field() -> void:
	var sc := _mission()
	sc.objectives.loss.append({"type": "unit_lost", "id": "empty"})
	sc.objectives.loss.append({"type": "unit_lost", "id": "both", "callsigns": ["USNS Mercy", "Greyhound 21"], "note": 2})
	var editor := _editor(sc)
	var before := editor.scenario.duplicate(true)
	editor.select_unit(3)
	editor.delete_selected()
	var expected: Array = before.objectives.loss.duplicate(true)
	expected.remove_at(2)
	expected.back().callsigns = ["USNS Mercy"]
	assert_eq(editor.scenario.objectives.loss, expected)
	editor.undo()
	assert_eq(editor.scenario, before)
	assert_eq(editor.selected_index, 3)
	editor.free()


func test_rejected_changes_keep_the_redo_stack() -> void:
	var editor := _editor(_mission())
	var origin := editor.scenario.duplicate(true)
	editor._edit_weather("sea_state", 4)
	editor.undo()
	editor.delete_selected()
	editor.add_patrol_leg(Vector2.ZERO)
	editor.select_unit(0)
	var island: Array = origin.terrain.land[0].points_nm
	var point := Vector2.ZERO
	for p: Array in island:
		point += Vector2(p[0], p[1])
	point /= island.size()
	assert_true(editor.on_land(point))
	editor.add_patrol_leg(point)
	editor._set_protected(true)
	assert_true(editor._history.is_empty())
	assert_eq(editor.scenario, origin)
	editor.redo()
	assert_eq(editor.scenario.environment.sea_state, 4)
	editor.free()


func test_mission_details_are_distinct_undo_steps_and_group_text_by_visit() -> void:
	var editor := _editor(_mission())
	var before := editor.scenario.duplicate(true)
	var old_id: String = before.id
	editor._name.text_changed.emit("Wh")
	editor._name.text_changed.emit("Whitecaps")
	editor._name.focus_exited.emit()
	editor._description.text = "The harbour"
	editor._description.text_changed.emit()
	editor._description.text += " at dawn"
	editor._description.text_changed.emit()
	editor._description.focus_exited.emit()
	editor._objective_text.text_changed.emit("Arrive")
	editor._objective_text.text_changed.emit("Arrive together")
	editor._objective_text.focus_exited.emit()
	editor._extent.value = 185
	editor._victory_mode.item_selected.emit(1)
	var after := editor.scenario.duplicate(true)
	assert_eq(editor._history.size(), 5)
	assert_eq(after.victory_mode, "any")
	assert_eq(after.description, "The harbour at dawn")
	assert_true(old_id != after.id)
	editor.undo()
	assert_eq(editor.scenario.get("victory_mode", "all"), "all")
	editor.undo()
	assert_eq(editor.scenario.map, before.map)
	editor.undo()
	assert_eq(editor.scenario.objectives.text, before.objectives.text)
	editor.undo()
	assert_eq(editor.scenario.get("description"), before.get("description"))
	assert_eq(editor.scenario.name, "Whitecaps")
	editor.undo()
	assert_eq(editor.scenario, before)
	for i in 5:
		editor.redo()
	assert_eq(editor.scenario, after)
	editor.free()


func test_choosing_a_task_in_an_empty_list_undoes_to_empty() -> void:
	var sc := _mission()
	sc.objectives.victory.clear()
	var editor := _editor(sc)
	editor._objective_kind.select(2)
	editor._apply_objective()
	assert_eq(editor.scenario.objectives.victory[0].type, "reach_area")
	editor.undo()
	assert_true(editor.scenario.objectives.victory.is_empty())
	editor.redo()
	assert_eq(editor.scenario.objectives.victory[0].type, "reach_area")
	editor.free()
