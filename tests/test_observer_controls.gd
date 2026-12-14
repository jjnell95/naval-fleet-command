extends "res://tests/command_case.gd"


func test_classic_tab_keeps_working_in_the_full_observer_and_only_cycles_when_the_view_has_input() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	main.set_classic_keys(true, false)
	_key(main, KEY_F10)
	_settle(main)
	_key(main, KEY_TAB)
	assert_eq(main.map.selected, [own[1]], "Tab cycles when the full observer owns the keys")
	assert_true(main._world_full)
	main._toggle_boards(StatusBoards.BOARD_COMMS)
	var previous := main.map.selected.duplicate()
	_key(main, KEY_TAB)
	assert_eq(main.map.selected, previous, "Tab belongs to an open board")
	main.status_boards.close_boards()
	main.set_classic_keys(false, false)
	var symbols := main.map.symbol_mode
	_key(main, KEY_TAB)
	assert_eq(main.map.symbol_mode, symbols, "the hidden chart keeps its symbol mode")
	assert_eq(main.map.selected, previous)
	_close(main)


func test_comma_steps_backwards_and_wraps_without_modifying_the_chart_layout() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_COMMA)
		assert_eq(main.map.selected, [own[-1]])
		_key(main, KEY_PERIOD)
		assert_eq(main.map.selected, [own[0]])
		main.map.select_units([own[0]])
		_key(main, KEY_F10)
	_close(main)


func test_escape_closes_a_status_board_before_leaving_the_observer() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	_key(main, KEY_F10)
	_key(main, KEY_A)
	assert_true(main._world_full and main.status_boards.visible)
	_key(main, KEY_ESCAPE)
	assert_true(main._world_full and not main.status_boards.visible, "the board is on top")
	_key(main, KEY_ESCAPE)
	assert_true(not main._world_full and main.map.is_visible_in_tree())
	_close(main)


func test_chart_training_guide_clears_immediately_when_the_observer_or_a_board_opens() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var guide := main._command_guide
	guide.enabled = true
	main._process(0.6)
	assert_true(guide.visible)
	_key(main, KEY_F10)
	assert_true(not guide.visible, "no stale card over the ship name")
	_key(main, KEY_F10)
	assert_true(guide.visible)
	main._toggle_boards(StatusBoards.BOARD_COMMS)
	assert_true(not guide.visible, "no stale card over the message log")
	main.status_boards.close_boards()
	assert_true(guide.visible)
	_key(main, KEY_G)
	assert_true(not guide.visible)
	_close(main)


func test_long_camera_captions_fit_the_small_swapped_and_full_views() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var caption := "A passenger ship with a long mission name ".repeat(8)
	view._focus = {"name": caption}
	view._update_subject_label()
	_settle(main)
	assert_eq(view._subject_label.tooltip_text, caption)
	assert_true(view._subject_label.get_theme_stylebox("normal").get_content_margin(SIDE_LEFT) > 0, "a contrasting caption plate isolates the name from bright sky")
	view._motion_label.text = caption
	view._motion_label.show()
	view._fit_readouts()
	for key in [KEY_NONE, KEY_G, KEY_F10, KEY_F10, KEY_G]:
		if key != KEY_NONE:
			_key(main, key)
		_settle(main)
		var plate := view._subject_label.get_global_rect()
		var motion := view._motion_label.get_global_rect()
		assert_true(plate.size.x > view.size.x * 0.8 and view.get_global_rect().encloses(plate), "long subject uses the pane width")
		assert_true(motion.size.x > 40.0 and view.get_global_rect().encloses(motion), "a long motion readout cannot run out of the pane")
		if view.watch.visible:
			assert_true(motion.end.x < view.watch.get_global_rect().position.x, "the clock has a separate space")
	_close(main)


func test_observer_watch_has_mouse_control_key_hints_and_one_shared_message_lamp() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var watch := view.watch
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	assert_true(not watch.is_visible_in_tree() and not watch.is_processing())
	_key(main, KEY_F10)
	_settle(main)
	var keys := watch.buttons
	assert_true(watch.is_visible_in_tree() and watch.is_processing())
	for id: String in keys:
		var b: Button = keys[id]
		assert_true(view.get_global_rect().encloses(b.get_global_rect()), id)
		assert_eq(b.focus_mode, Control.FOCUS_NONE)
	_click(main, keys.next_platform.get_global_rect().get_center())
	assert_eq(main.map.selected, [own[1]])
	_click(main, keys.previous_platform.get_global_rect().get_center())
	assert_eq(main.map.selected, [own[0]])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		watch.refresh()
		assert_true(keys.toggle_pause.tooltip_text.contains("[P]" if classic else "[Space]"))
		assert_true(keys.next_platform.tooltip_text.contains("[Tab]" if classic else "[.]"))
		assert_true(keys.time_menu.tooltip_text.contains("[%s]" % KeyCommands.scale_keys()))
		_click(main, keys.toggle_pause.get_global_rect().get_center())
		assert_true(not SimClock.paused)
		watch.refresh()
		assert_eq(keys.toggle_pause.text, "PAUSE")
		_click(main, keys.toggle_pause.get_global_rect().get_center())
		assert_true(SimClock.paused)
	main.data_display.unread_alerts = 3
	watch.refresh()
	assert_true(keys.message_lamp.text.ends_with(DataDisplay.clock_text()))
	assert_true(keys.message_lamp.tooltip_text.begins_with("3 unread"))
	_click(main, keys.message_lamp.get_global_rect().get_center())
	assert_true(main.status_boards.showing_comms())
	assert_eq(main.data_display.unread_alerts, 0)
	_key(main, KEY_ESCAPE)
	assert_true(main._world_full)
	_key(main, KEY_F10)
	assert_true(not watch.visible and not watch.is_processing())
	_close(main)


func test_observer_steps_from_no_selection_or_a_group_choose_the_first_and_last_friendlies() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.clear_selection()
	_key(main, KEY_COMMA)
	assert_eq(main.map.selected, [own[-1]])
	main.map.select_units([own[1], own[0]])
	_key(main, KEY_PERIOD)
	assert_eq(main.map.selected, [own[0]])
	main.map.clear_selection()
	_key(main, KEY_PERIOD)
	assert_eq(main.map.selected, [own[0]])
	_close(main)
