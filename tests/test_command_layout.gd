extends "res://tests/command_case.gd"
## The chart must be usable whenever the commander is asked to click it.


func test_plotting_bringing_back_the_chart_keeps_the_split_and_selection() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var ship := main.map._own_units()[0]
	main.map.select_units([ship])
	for swapped in [false, true]:
		if swapped:
			_key(main, KEY_G)
		for patrol in [false, true]:
			_key(main, KEY_F10)
			assert_true(main._world_full and not main.map.is_visible_in_tree())
			_key(main, KEY_W, patrol)
			assert_eq(main.map.interaction_mode, TacticalMap.InteractionMode.PATROL if patrol else TacticalMap.InteractionMode.MOVE)
			assert_true(main.map.is_visible_in_tree() and main.map.has_focus(), "A route needs a visible, focused chart")
			assert_eq(main._views_swapped, swapped)
			_key(main, KEY_ESCAPE)
			assert_eq(main.map.interaction_mode, TacticalMap.InteractionMode.SELECT, "one Escape puts the pencil down")
			assert_eq(main.map.selected, [ship])
			main.map.cancel_interaction_mode()
	_close(main)


func test_air_board_chart_pick_from_full_observer_hands_back_the_original_clock() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	for paused in [true, false]:
		SimClock.set_paused(paused)
		main._toggle_world_full()
		_key(main, KEY_F3)
		assert_true(main._air_operations.visible and SimClock.paused)
		main._air_operations.chart_pick_requested.emit(false)
		assert_true(main._air_picking and not main._air_operations.visible)
		assert_true(main.map.is_visible_in_tree() and main.map.has_focus(), "station picker needs the chart")
		assert_true(SimClock.paused)
		_key(main, KEY_ESCAPE)
		assert_true(main._air_operations.visible and not main._air_picking, "Escape must go straight back to the board")
		if main._air_picking:
			main.map.cancel_interaction_mode()
		_key(main, KEY_ESCAPE)
		assert_eq(SimClock.paused, paused)
	_close(main)


func test_expanded_chart_keeps_controls_and_focus_through_full_observer_and_escape() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var ship := main.map._own_units()[0]
	main.map.select_units([ship])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_G)
		_settle(main)
		assert_true(main.map.get_parent() == main._view_frame)
		_key(main, KEY_G, true)
		_settle(main)
		assert_true(main.map.get_parent() == main._upper and not main._bottom_strip.visible)
		assert_true(main.command_bar.is_visible_in_tree() and main.map.is_visible_in_tree())
		assert_true(not view.is_visible_in_tree() and not view.is_processing(), "the hidden 3D viewport should stop")
		_key(main, KEY_F10)
		assert_true(view.is_visible_in_tree() and main._world_full)
		_key(main, KEY_ESCAPE)
		assert_true(main.map.is_visible_in_tree() and not view.is_visible_in_tree(), "F10 returns to expanded chart")
		_key(main, KEY_W)
		_key(main, KEY_ESCAPE)
		assert_eq(main.map.interaction_mode, TacticalMap.InteractionMode.SELECT)
		assert_true(not main._bottom_strip.visible, "Escape first cancels the tool")
		_key(main, KEY_ESCAPE)
		_settle(main)
		assert_true(main._bottom_strip.visible and main.map.get_parent() == main._view_frame, "second Escape restores original split")
		assert_true(view.is_visible_in_tree() and view.is_processing())
		assert_eq(main.map.selected, [ship])
		_key(main, KEY_G)
	_close(main)


func _left(main: Main, at: Vector2, down: bool, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = MOUSE_BUTTON_LEFT
	e.double_click = twice and down
	e.pressed = down
	main.get_viewport().push_input(e)


func _pull(main: Main, delta: float, cancel := false) -> void:
	var from := (main.get_node("Layout/MapEdge") as Control).get_global_rect().get_center()
	_left(main, from, true)
	var e := InputEventMouseMotion.new()
	e.position = from + Vector2(0.0, delta)
	e.global_position = e.position
	e.relative = Vector2(0.0, delta)
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	main.get_viewport().push_input(e)
	if cancel:
		_key(main, KEY_ESCAPE)
	_left(main, e.position, false)
	_settle(main)


func test_moving_the_divider_preserves_the_hook_chart_and_minimum_pane_sizes() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var original := main.map.size.y
	assert_near(original, 589.0, 1.0, "keep the opening chart height of the original 1600 × 900 desk")
	var pose := main.map.chart_view()
	var selection := main.map.selected.duplicate()
	_pull(main, -74.0)
	assert_near(main.map.size.y, original - 74.0, 1.0, "the divider follows the mouse")
	_pull(main, 45.0, true)
	assert_near(main.map.size.y, original - 74.0, 1.0, "Escape cancels a drag")
	assert_eq(main.map.selected, selection, "Escape does not reach the chart")
	assert_eq(main.map.chart_view(), pose, "same chart point and scale")
	_pull(main, 390.0)
	assert_true(main.map.size.y > original and main.data_display.size.y >= 198.0)
	_pull(main, -500.0)
	assert_true(main.map.size.y < original and main.map.size.y >= 320.0)
	assert_near(main._regional_frame.size.x, main._regional_frame.size.y)
	var at := (main.get_node("Layout/MapEdge") as Control).get_global_rect().get_center()
	_left(main, at, true, true)
	_left(main, at, false)
	_settle(main)
	assert_near(main.map.size.y, original, 1.0, "double click restores default split")
	_close(main)


func test_saved_expanded_view_returns_to_the_same_split_and_new_missions_reset_it() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var start := main.map.size.y
	_pull(main, -82.0)
	_key(main, KEY_G, true)
	_key(main, KEY_F10)
	assert_eq(main.save_engagement("layout", "manual", "Layout"), "")
	assert_eq(main.load_engagement(SaveGame.slot_path("layout")), "")
	assert_true(main._world_full and main._world_view.is_visible_in_tree())
	_key(main, KEY_F10)
	assert_true(main.map.is_visible_in_tree() and not main._bottom_strip.visible)
	_key(main, KEY_G, true)
	_settle(main)
	assert_near(main.map.size.y, start - 82.0, 1.0)
	main.start_scenario(SCENARIOS + "northern_passage.json")
	main._on_briefing_start()
	_settle(main)
	assert_near(main.map.size.y, start, 1.0)
	assert_true(main._bottom_strip.is_visible_in_tree() and main.map.get_parent() == main._upper)
	_close(main)


func test_direct_camera_and_chart_commands_reveal_their_destination_on_both_layouts() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_G, true)
		_key(main, KEY_F11)
		assert_true(main._world_view.is_visible_in_tree(), "fly-by must be visible")
		assert_eq(main._world_view.camera_mode(), WorldView.CAM_FLYBY)
		_key(main, KEY_F10)
		_key(main, KEY_HOME)
		assert_true(main.map.is_visible_in_tree(), "find my fleet from full observer")
		if main._world_full:
			_key(main, KEY_F10)
		if main._chart_full:
			_key(main, KEY_G, true)
		_key(main, KEY_F10)
		_key(main, KEY_C)
		assert_true(main.map.is_visible_in_tree(), "centre selection from full observer")
		if main._world_full:
			_key(main, KEY_F10)
	_close(main)


func test_legacy_and_damaged_layout_data_leave_all_controls_on_screen() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._capture_presentation()
	var start := main.map.size.y
	view.erase("chart_full")
	view.erase("upper_share")
	_key(main, KEY_G, true)
	main._restore_presentation(view)
	_settle(main)
	assert_true(main.map.is_visible_in_tree() and main._bottom_strip.visible)
	assert_near(main.map.size.y, start, 1.0)
	for bad in [0, 4.0, INF, NAN, "bad", {}, null]:
		view.upper_share = bad
		main._restore_presentation(view)
		_settle(main)
		assert_true(main.map.size.y >= 320 and main._bottom_strip.size.y >= 208 and main._bottom_strip.get_global_rect().end.y <= main.size.y)
	_close(main)


func test_system_cancellation_of_the_divider_keeps_the_previous_split() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var divider := main._divider
	var share := divider.share
	var at := divider.get_global_rect().get_center()
	_left(main, at, true)
	assert_true(divider._held)
	var release := InputEventMouseButton.new()
	release.position = at - Vector2(0, 65)
	release.global_position = release.position
	release.button_index = MOUSE_BUTTON_LEFT
	release.canceled = true
	main.get_viewport().push_input(release)
	assert_true(not divider._held)
	assert_eq(divider.share, share)
	_close(main)
