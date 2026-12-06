extends TestCase
## Clicking another victory task while an area name is still being typed both saves the name and
## selects the task clicked: committing the name on focus loss does not rebuild the task list.


func _lay_out(node: Control) -> void:
	for i in 4:
		node.propagate_notification(Container.NOTIFICATION_SORT_CHILDREN)


func _click(viewport: Viewport, at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion)
	for pressed in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = at
		button.global_position = at
		viewport.push_input(button)


func test_a_click_on_another_task_commits_the_area_name_and_selects_that_task() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var old_size := root.size
	root.size = Vector2i(1600, 900)
	var editor := ScenarioEditor.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var d := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	d["objectives"] = {"victory": [
		{"id": "a", "type": "reach_area", "center_nm": [0, -10], "radius_nm": 5, "text": "Reach A"},
		{"id": "b", "type": "reach_area", "center_nm": [0, 10], "radius_nm": 5, "text": "Reach B"},
	], "defeat": []}
	assert_true(editor.load_dict(d))
	editor._task_index = 0
	editor._sync_tasks()
	editor._sync_task()
	_lay_out(editor)
	var list: ItemList = editor._tasks
	list.force_update_list_size()
	var r := list.get_item_rect(1)
	var at := list.get_global_transform_with_canvas() * (r.position + r.size * 0.5)
	assert_true(list.is_visible_in_tree() and editor._area_label.is_visible_in_tree())
	assert_eq(list.get_item_at_position(list.get_global_transform_with_canvas().affine_inverse() * at), 1,
		"the click point is on the second task")
	editor._area_label.grab_focus()
	editor._area_label.text = "Alpha"
	_click(root, at)
	var victory: Array = editor.scenario["objectives"]["victory"]
	assert_eq(victory[0].get("chart_label", ""), "Alpha", "the name typed is saved on the first task")
	assert_true(not editor._area_label.has_focus())
	assert_eq(editor._task_index, 1, "the click selects the second task")
	assert_eq(list.get_selected_items(), PackedInt32Array([1]))
	assert_eq(list.get_item_text(0), "1. Reach A", "the edited row keeps its text")
	editor.free()
	root.size = old_size


func test_a_row_whose_text_follows_an_edit_is_renamed_after_the_edit() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var d := ScenarioWorkshop.harbor_relief()
	d["objectives"]["victory"] = [{"id": "r", "type": "aircraft_recovered", "faction": "BLUE", "count": 1,
		"text": "Complete 1 aircraft recoveries"}]
	assert_true(editor.load_dict(d))
	editor._task_index = 0
	editor._sync_task()
	editor._objective_count.value = 3
	editor._rename_task_rows()  # deferred by the edit
	assert_eq(editor._tasks.get_item_text(0), "1. Complete 3 aircraft recoveries")
	assert_eq(editor._tasks.item_count, 1)
	editor.free()
