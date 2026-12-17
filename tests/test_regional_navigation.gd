extends "res://tests/command_case.gd"
## Exercise capture and cancellation through the same viewport as a real player.


func _watch() -> Main:
	var main := _open("northern_passage.json")
	_window(main)
	main.map.restore_chart_view({"center": main.simulation.map_center, "ppn": 12.0})
	main.regional._process(0.0)
	return main


func _button(main: Main, point: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = main.regional.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = button
	e.pressed = down
	main.get_viewport().push_input(e, true)


func _drag(main: Main, point: Vector2, relative: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = main.regional.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.relative = relative
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	main.get_viewport().push_input(e, true)


func test_pan_keeps_the_grab_point_when_the_last_or_every_motion_is_missing() -> void:
	var main := _watch()
	var chart := main.map
	var pane := main.regional
	var before := chart.chart_view()
	var hook := chart.selected.duplicate()
	var at := pane.view_rect().get_center() + Vector2(5, -3)
	var end := at + Vector2(26, 31)
	var expected := chart.center_nm + pane.regional_to_world(end) - pane.regional_to_world(at)
	for with_motion in [false, true]:
		_button(main, at, true)
		assert_true(pane._press_position.is_finite(), "the overview took the press")
		if with_motion:
			_drag(main, at + Vector2(10, 6), Vector2(10, 6))
			_drag(main, at + Vector2(22, 18), Vector2(-1, 7))
			var preview := Vector2(22, -18) / pane._scale() + chart.simulation.map_center
			assert_near(chart.center_nm.distance_to(preview), 0.0, 0.01, "preview uses the grab, not accumulated deltas")
		_button(main, end, false)
		assert_near(chart.center_nm.distance_to(expected), 0.0, 0.01, "release always reaches the same position")
		assert_true(not pane._dragging and not pane._press_position.is_finite())
		assert_eq(chart.selected, hook)
		assert_eq(chart.ppn, before.ppn)
		_key(main, KEY_BRACKETLEFT)
		assert_eq(chart.chart_view(), before, "one step back for the entire gesture")
		_key(main, KEY_BRACKETRIGHT)
		assert_near(chart.center_nm.distance_to(expected), 0.0, 0.01)
		_key(main, KEY_BRACKETLEFT)
	_close(main)


func test_escape_right_click_and_focus_loss_cancel_only_the_regional_gesture() -> void:
	var main := _watch()
	var chart := main.map
	var pane := main.regional
	var ship := _own(main, "Truxtun")
	var before := chart.chart_view()
	var route := ship.waypoints.duplicate()
	var at := pane.view_rect().get_center()
	var end := at + Vector2(25, -18)
	for action in ["escape", "right", "focus", "swap"]:
		chart.select_units([ship])
		chart.set_follow_selection(true)
		chart.set_move_mode(true)
		_button(main, at, true)
		_drag(main, end, end - at)
		assert_true(pane._dragging and chart.chart_view() != before and not chart.follow_selection, action + " moved")
		match action:
			"escape":
				_key(main, KEY_ESCAPE)
			"right":
				_button(main, end, true, MOUSE_BUTTON_RIGHT)
				_button(main, end, false, MOUSE_BUTTON_RIGHT)
			"focus":
				pane.notification(Control.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			"swap":
				_key(main, KEY_G)
				_key(main, KEY_G)
		assert_true(not pane._dragging and not pane._press_position.is_finite(), action + " released")
		_button(main, end + Vector2(12, 11), false)
		assert_eq(chart.chart_view(), before, action + " restores the opening view")
		assert_true(chart.follow_selection, action + " restores follow")
		assert_eq(chart.selected, [ship])
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.MOVE, "keep the other tool armed")
		assert_eq(ship.waypoints, route, action + " cannot issue an order")
		assert_true(not chart.can_revisit_chart_view(), "no history from a cancelled drag")
	_close(main)


func test_saving_during_a_regional_drag_keeps_the_accepted_position_and_follow_switch() -> void:
	var main := _watch()
	var chart := main.map
	chart.select_units([chart._own_units()[0]])
	chart.set_follow_selection(true)
	var pane := main.regional
	var before := chart.chart_view()
	var at := pane.view_rect().get_center()
	var end := at + Vector2(17, 11)
	_button(main, at, true)
	_drag(main, end, end - at)
	var preview := chart.chart_view()
	assert_true(preview != before)
	assert_eq(main.save_engagement("panning", "manual", "Regional"), "")
	assert_true(pane.drag_pending() and chart.chart_view() == preview)
	_button(main, end, false)
	assert_eq(main._capture_presentation().view, preview)
	assert_eq(main.load_engagement(SaveGame.slot_path("panning")), "")
	assert_eq(chart.chart_view(), before, "a save must not commit a drag")
	assert_true(chart.follow_selection, "return to the same follow mode")
	_close(main)


func test_pan_from_open_water_lands_in_the_clear_area_and_ignores_the_wheel_until_release() -> void:
	var main := _watch()
	var chart := main.map
	var pane := main.regional
	chart.show_key = true
	var at := Vector2(12, 12)
	var end := at + Vector2(21, 18)
	assert_true(not pane.view_rect().has_point(at))
	var expected := pane.regional_to_world(end)
	var before := chart.chart_view()
	_button(main, at, true)
	_drag(main, at + Vector2(0, 10), Vector2(0, 10))
	_button(main, at, true, MOUSE_BUTTON_WHEEL_UP)
	_button(main, at, false, MOUSE_BUTTON_WHEEL_UP)
	_button(main, end, false)
	assert_eq(chart.ppn, before.ppn)
	assert_near(chart.world_to_screen(expected).distance_to(chart.unobstructed_chart_rect().get_center()), 0.0, 0.01)
	_key(main, KEY_BRACKETLEFT)
	assert_eq(chart.chart_view(), before)
	_button(main, at, true, MOUSE_BUTTON_WHEEL_UP)
	_button(main, at, false, MOUSE_BUTTON_WHEEL_UP)
	assert_near(chart.ppn, float(before.ppn) * TacticalMap.ZOOM_STEP)
	_close(main)


func test_return_without_a_button_restores_the_pan_without_making_a_jump() -> void:
	var main := _watch()
	var pane := main.regional
	var chart := main.map
	chart.select_units([_own(main, "Truxtun")])
	chart.set_follow_selection(true)
	var before := chart.chart_view()
	var start := pane.view_rect().get_center()
	var end := start + Vector2(23, 5)
	_button(main, start, true)
	_drag(main, end, end - start)
	assert_true(pane._dragging and chart.chart_view() != before)
	var hover := InputEventMouseMotion.new()
	hover.position = pane.get_global_transform_with_canvas() * (end + Vector2(1, 8))
	hover.global_position = hover.position
	main.get_viewport().push_input(hover, true)
	assert_true(not pane.drag_pending() and chart.follow_selection)
	assert_eq(chart.chart_view(), before)
	_button(main, end, false)
	assert_eq(chart.chart_view(), before)
	_close(main)
