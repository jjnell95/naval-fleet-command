extends "res://tests/command_case.gd"


func test_whole_minutes_and_explicit_seconds_are_unambiguous() -> void:
	for seconds in [1, 9, 30, 59, 60, 61, 3599, 3600, 5999]:
		assert_eq(PauseTimer.parse_time(PauseTimer.format_time(seconds)), seconds)
	assert_eq(PauseTimer.parse_time(" 7 "), 420)
	assert_eq(PauseTimer.parse_time("0:01"), 1)
	for bad in ["00:00", "1:60", "1:5", "1:", "100", "0.5", "+5", "-1", "a:20", "5:1a", "01:01:20", "", ":10", "1:+3", "1e2"]:
		assert_eq(PauseTimer.parse_time(bad), 0, "invalid " + bad)


func test_a_compressed_frame_stops_at_the_right_tick_and_carries_no_backlog() -> void:
	var main := _open("northern_passage.json")
	var timer := main._pause_timer
	var budget := SimClock.frame_budget_usec
	SimClock.frame_budget_usec = 0
	# Let the opening reports settle before asking for acceleration.
	SimClock.advance(10.0)
	main._set_time_scale(5)
	SimClock.set_paused(false)
	SimClock._advance_frame(0.25 / 60.0)
	var start := SimClock.sim_time
	assert_eq(start, 10.25)
	timer.restore(2)
	SimClock._advance_frame(1.0)
	assert_true(SimClock.paused and not timer.armed())
	assert_eq(SimClock.sim_time, start + 2.0)
	assert_eq(SimClock.multiplier(), 60.0)
	assert_eq(timer.pause_caption(""), "RESUME 00:00")
	main._toggle_pause()
	SimClock._advance_frame(0.25 / 60.0)
	assert_eq(SimClock.sim_time, start + 2.25)
	assert_eq(timer.pause_caption("no timer"), "no timer")
	assert_true(not SimClock.paused)
	SimClock.frame_budget_usec = budget
	_close(main)


func test_manually_stopping_the_watch_and_changing_the_rate_preserve_the_deadline() -> void:
	var main := _open("northern_passage.json")
	var timer := main._pause_timer
	var budget := SimClock.frame_budget_usec
	SimClock.frame_budget_usec = 0
	# Let the opening reports settle before asking for acceleration.
	SimClock.advance(10.0)
	timer.restore(10)
	main._toggle_pause()
	SimClock._advance_frame(0.75)
	main._toggle_pause()
	SimClock._advance_frame(8)
	assert_eq(timer.remaining(), 9.25)
	main._set_time_scale(3)
	assert_eq(timer.pause_caption(""), "RESUME 00:10")
	main._toggle_pause()
	SimClock._advance_frame(0.6)
	assert_eq(timer.remaining(), 3.25)
	SimClock.set_speed_index(0)
	SimClock._advance_frame(3.2)
	assert_true(not SimClock.paused and timer.armed())
	assert_eq(timer.remaining(), 0.25)
	SimClock._advance_frame(0.1)
	assert_true(SimClock.paused and not timer.armed())
	assert_eq(SimClock.sim_time, 20.0)
	SimClock.frame_budget_usec = budget
	_close(main)


func test_dialog_pauses_temporarily_and_does_not_change_time_or_orders_in_either_key_layout() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var timer := main._pause_timer
	var u := main.map._own_units()[0]
	main.map.select_units([u])
	var old_route := u.waypoints.duplicate()
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		SimClock.set_paused(false)
		_key(main, KEY_T, true)
		assert_true(timer.visible and SimClock.paused and main._has_visible_modal())
		timer._duration.text = "4:65"
		timer._duration.text_changed.emit(timer._duration.text)
		assert_true(timer.get_ok_button().disabled)
		timer._duration.text_submitted.emit(timer._duration.text)
		assert_true(timer.visible and not timer.armed())
		timer._choices.get_child(1).pressed.emit()
		assert_true(not timer.get_ok_button().disabled)
		timer._duration.text_submitted.emit(timer._duration.text)
		assert_true(not timer.visible and not SimClock.paused and timer.armed())
		assert_eq(timer.remaining(), 60.0)
		assert_eq(SimClock.multiplier(), 1.0)
		main._toggle_pause()
		_key(main, KEY_T, true)
		timer._fill(90)
		timer.hide()
		assert_true(SimClock.paused)
		assert_eq(timer.remaining(), 60.0, "closing drops edits")
		assert_eq(main.map.selected, [u])
		assert_eq(u.waypoints, old_route)
		main._run_palette_action("clear_pause_timer")
		assert_true(SimClock.paused and not timer.armed())
	_close(main)


func test_remaining_tick_survives_save_load_but_a_fresh_scenario_has_no_timer() -> void:
	var main := _open("northern_passage.json")
	var timer := main._pause_timer
	timer.restore(1.0)
	SimClock.advance(0.75)
	assert_eq(main.save_engagement("timer", "manual", "Last tick"), "")
	timer.reset()
	SimClock.advance(1.0)
	assert_eq(main.load_engagement(SaveGame.slot_path("timer")), "")
	assert_true(SimClock.paused and timer.armed())
	assert_eq(timer.remaining(), SimClock.TICK_DT)
	main._toggle_pause()
	SimClock._advance_frame(0.75)
	assert_eq(SimClock.sim_time, 1.0)
	assert_true(SimClock.paused and not timer.armed())
	timer.restore(100)
	var old := main._capture_presentation()
	old.erase("pause_after")
	main._restore_presentation(old)
	assert_true(not timer.armed())
	timer.restore(100)
	main.start_scenario(SCENARIOS + "gulf_01_hormuz.json")
	assert_true(not timer.armed())
	_close(main)


func test_invalid_saved_durations_and_an_ended_engagement_cannot_arm_the_timer() -> void:
	var main := _open("northern_passage.json")
	var timer := main._pause_timer
	for bad in [null, "1", true, [], -1, INF, NAN, 6000]:
		timer.restore(bad)
		assert_true(not timer.armed())
	main._last_report = ["VICTORY"]
	main._run_palette_action("pause_timer")
	assert_true(not timer.visible and SimClock.paused)
	assert_true(timer.menu_items(true)[1].disabled)
	_close(main)


func test_chart_and_observer_show_the_same_countdown_and_keep_the_command_keys_on_screen() -> void:
	var main := _open("northern_passage.json")
	var timer := main._pause_timer
	var bar := main.command_bar
	var watch := main._world_view.watch
	timer.restore(5999)
	var root := main.get_window()
	for pixels in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = pixels
		InterfaceScale.apply(root, 125, false)
		for expanded in [false, true]:
			if expanded != main._chart_full:
				main._toggle_chart_full()
			bar.refresh()
			_settle(main)
			assert_eq(bar.buttons.toggle_pause.text, "RESUME 99:59")
			assert_true(main.get_viewport_rect().encloses(bar.buttons.toggle_pause.get_global_rect()))
		main._toggle_chart_full()
		main._toggle_world_full()
		watch.refresh()
		_settle(main)
		assert_eq(watch.buttons.toggle_pause.text, "RESUME 99:59")
		assert_true(main.get_viewport_rect().encloses(watch.get_global_rect()))
		main._toggle_world_full()
	_close(main)
