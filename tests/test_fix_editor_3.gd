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
	var d := coastal_mission()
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


func test_a_hold_accepts_short_durations_and_its_controls_fit_at_720p() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var old_size := root.size
	var old_scale := root.content_scale_factor
	root.size = Vector2i(1280, 720)
	root.content_scale_factor = 1.25
	var editor := ScenarioEditor.new()
	editor.theme = UITheme.build()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert_true(editor.load_dict(coastal_mission()))
	editor._objective_kind.select(3)
	editor._objective_kind.item_selected.emit(3)
	var task: Dictionary = editor.scenario.objectives.victory[0]
	assert_eq(task.type, "hold_area")
	assert_true(not task.has("opposed_by") and not editor._contest.button_pressed)
	editor._hold_seconds.value = 45
	assert_eq(task.seconds, 45)
	_lay_out(editor)
	editor._properties_scroll.ensure_control_visible(editor._task_properties)
	_lay_out(editor)
	var bounds := editor._properties_scroll.get_global_rect().intersection(root.get_visible_rect())
	for control: Control in [editor._hold_seconds, editor._contest]:
		assert_true(control.is_visible_in_tree() and bounds.encloses(control.get_global_rect()), "complete station controls")
	var point := root.get_final_transform() * editor._contest.get_global_transform_with_canvas() * (editor._contest.size * 0.5)
	_click(root, point)
	assert_true(editor._contest.button_pressed and task.get("opposed_by", "") == "RED")
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(exported.objectives.victory[0].get("seconds", -1), 45, "a short hold travels in the mission file")
	assert_eq(exported.objectives.victory[0].get("opposed_by", ""), "RED")
	_click(root, point)
	assert_true(not task.has("opposed_by") and not editor._contest.button_pressed, "a second click leaves the hold unopposed")
	editor.undo()
	assert_true(editor._contest.button_pressed)
	assert_eq(editor._hold_seconds.value, 45)
	editor.redo()
	assert_true(not editor._contest.button_pressed)
	editor.free()
	root.size = old_size
	root.content_scale_factor = old_scale


func test_editing_a_joint_hold_keeps_the_station_and_prerequisites() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var d := coastal_mission()
	var task := {"id": "transfer", "type": "hold_area", "chart_label": "Haven", "center_nm": [1.0, 2.0],
		"radius_nm": 0.35, "seconds": 75, "count": 2, "callsigns": ["USNS Mercy", "San Antonio"],
		"after": ["a", "b"], "text": "Prepare for the transfer"}
	d.objectives.victory = [{"id": "a", "type": "time_elapsed", "seconds": 60},
		{"id": "b", "type": "time_elapsed", "seconds": 75}, task]
	assert_true(editor.load_dict(d))
	editor._task_index = 2
	editor._sync_task()
	assert_eq(editor._hold_seconds.value, 75)
	editor._hold_seconds.value = 90
	var expected := task.duplicate(true)
	expected.seconds = 90
	assert_eq(editor.scenario.objectives.victory[2], expected)
	assert_eq(editor._chart._objective_areas()[0].label, "Haven")
	editor._objective_kind.select(2)
	editor._objective_kind.item_selected.emit(2)
	var reach: Dictionary = editor.scenario.objectives.victory[2]
	assert_true(not reach.has("seconds") and not editor._hold_seconds.is_visible_in_tree())
	assert_eq(reach.callsigns, task.callsigns)
	assert_eq(reach.after, task.after)
	assert_eq(reach.center_nm, task.center_nm)
	editor._objective_kind.select(3)
	editor._objective_kind.item_selected.emit(3)
	var hold: Dictionary = editor.scenario.objectives.victory[2]
	assert_eq(hold.type, "hold_area")
	assert_eq(hold.callsigns, task.callsigns)
	assert_eq(hold.after, task.after)
	editor.free()


func test_contest_authoring_makes_the_other_side_explicit_and_removes_hidden_limits() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var mission := coastal_mission()
	var task := {"id": "h", "type": "hold_area", "center_nm": [1.5, -2.0], "radius_nm": 3, "seconds": 60}
	mission.objectives.victory = [task]
	assert_true(editor.load_dict(mission))
	assert_true(editor._contest.visible and not editor._advantage.get_parent().visible)
	editor._contest.button_pressed = true
	assert_eq(editor.scenario.objectives.victory[0].opposed_by, "RED")
	assert_eq(editor._advantage.value, 1)
	editor._advantage.value = 3
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(exported.objectives.victory[0].advantage, 3)
	editor._contest.button_pressed = false
	assert_eq(editor.scenario.objectives.victory[0], task, "one click removes both the opponent and the lead")
	editor.undo()
	assert_true(editor._contest.button_pressed)
	assert_eq(editor._advantage.value, 3)
	editor._objective_kind.select(2)
	editor._objective_kind.item_selected.emit(2)
	var reach: Dictionary = editor.scenario.objectives.victory[0]
	assert_true(not reach.has("opposed_by") and not reach.has("advantage"))
	mission.player_faction = "RED"
	assert_true(editor.load_dict(mission))
	editor._contest.button_pressed = true
	assert_eq(editor.scenario.objectives.victory[0].opposed_by, "BLUE")
	editor.free()


func test_weather_and_time_edits_preserve_the_date_seconds_and_unrelated_fields() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var mission := coastal_mission()
	mission.start_time_utc = "1990-03-24T17:07:42"
	mission.environment = {"sea_state": 1, "cloud_cover": 0.67, "bottom_m": 145, "cloud_base_m": 980}
	assert_true(editor.load_dict(mission))
	assert_eq(editor._history.size(), 0)
	assert_eq(editor._start_hour.value, 17)
	assert_eq(editor._start_minute.value, 7)
	assert_eq(editor._cloud_cover.value, 67)
	assert_eq(editor.scenario.environment, mission.environment, "viewing implicit defaults does not write them")
	editor._start_hour.value = 23
	editor._start_minute.value = 58
	assert_true(editor._sunlight.text.contains("Night"))
	editor._sea.value = 4
	assert_eq(editor._wind_speed.value, 24, "implicit wind follows the sea state")
	assert_true(not editor.scenario.environment.has("wind_kn"))
	editor._wind_speed.value = 18
	editor._wind_from.value = 172
	editor._sea.value = 5
	assert_eq(editor._wind_speed.value, 18, "manual wind survives sea changes")
	editor._visibility.value = 4.5
	editor._rain.value = 66
	editor._cloud_cover.value = 91
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(exported.start_time_utc, "1990-03-24T23:58:42")
	var expected := {"sea_state": 5, "cloud_cover": 0.91, "bottom_m": 145, "cloud_base_m": 980,
		"wind_kn": 18, "wind_from_deg": 172, "visibility_nm": 4.5, "rain_intensity": 0.66}
	assert_eq(exported.environment.size(), expected.size())
	for key in expected:
		assert_near(exported.environment.get(key, -1.0), expected[key], 1e-6, key)
	editor.undo()
	assert_eq(editor._cloud_cover.value, 67)
	editor.redo()
	assert_eq(editor._cloud_cover.value, 91)
	editor.free()


func test_player_radio_cues_keep_ids_and_fire_once_after_time_or_a_task() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var d := coastal_mission()
	d.objectives.victory = [{"id": "radio_1", "type": "time_elapsed", "seconds": 60, "text": "First minute"},
		{"id": "finish", "type": "time_elapsed", "seconds": 180}]
	var complex := {"id": "radio_2", "at_s": 90, "message": "Special weather bulletin", "chance": 0.5}
	d.events = [complex, {"id": "private", "message": "Exercise staff", "audience": "RED"}]
	assert_true(editor.load_dict(d))
	var popup := editor._radio_popup
	popup.open_for(editor.scenario)
	assert_eq(popup._rows.item_count, 0, "other audiences and conditional messages stay untouched")
	popup._message.text = "Stand by"
	popup._seconds.value = 10
	popup._apply()
	var timed: Dictionary = editor.scenario.events.back()
	assert_eq(timed.id, "radio_3")
	assert_eq(timed.audience, "BLUE")
	popup._message.text = "First bell"
	popup._apply()
	assert_eq(editor.scenario.events.back().id, timed.id, "editing keeps the same id")
	popup._select(-1)
	popup._trigger.select(1)
	popup._message.text = "Change the watch"
	popup._apply()
	assert_eq(editor.scenario.events.back().after, ["radio_1"])
	assert_true(not editor.scenario.events.back().has("at_s"))
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(OperationDirector.event_problem(exported), "")
	var director := OperationDirector.new()
	var tasks := MissionManager.new()
	tasks.configure(exported)
	director.mission_manager = tasks
	director.configure(exported, 11)
	var heard: Array[String] = []
	director.message.connect(func(text: String, _position: Vector2) -> void: heard.append(text))
	director.tick(9.75)
	assert_true(heard.is_empty())
	director.tick(10)
	director.tick(60)
	assert_eq(heard, ["First bell"])
	tasks.objective("radio_1").complete = true
	director.tick(60.25)
	director.tick(60.5)
	assert_eq(heard, ["First bell", "Change the watch"])
	director.free()
	tasks.free()
	popup._delete()
	popup.hide()
	editor.undo()
	assert_eq(editor.scenario.events.back().message, "Change the watch")
	editor.redo()
	assert_eq(editor.scenario.events.size(), 3)
	assert_eq(editor.scenario.events[0], complex)
	editor.free()


func test_radio_editor_does_not_break_scripted_dependencies_or_add_blank_messages() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var d := coastal_mission()
	d.events = [{"id": "one", "message": "Harbour open", "at_s": 30},
		{"id": "two", "after": ["one"], "message": "Staff confirmation"}]
	editor.load_dict(d)
	var popup := editor._radio_popup
	popup.open_for(editor.scenario)
	popup._message.text = "  "
	popup._apply()
	popup._message.text = "Report {pos}"
	popup._apply()
	assert_eq(popup._rows.item_count, 1)
	popup._select(0)
	popup._delete()
	assert_eq(editor.scenario.events, d.events)
	assert_true(editor._history.is_empty())
	popup.hide()
	editor.free()


func test_snow_and_ice_are_independent_of_rain_and_survive_undo_and_reopen() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var doc := coastal_mission()
	doc.environment = {"rain_intensity": 0.28}
	assert_true(editor.load_dict(doc))
	assert_true(not editor.scenario.environment.has("snowfall"))
	assert_true(not editor.scenario.environment.has("drift_ice"))
	editor._snowfall.value = 67
	editor._drift_ice.value = 42
	editor.undo()
	assert_eq(editor._drift_ice.value, 0)
	assert_eq(editor._snowfall.value, 67)
	editor.redo()
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_near(exported.environment.snowfall, 0.67, 0.0001)
	assert_near(exported.environment.drift_ice, 0.42, 0.0001)
	assert_near(exported.environment.rain_intensity, 0.28, 0.0001)
	assert_true(editor.load_dict(exported))
	assert_eq(editor._drift_ice.value, 42)
	assert_eq(editor._snowfall.value, 67)
	assert_eq(editor._rain.value, 28)
	editor.free()
