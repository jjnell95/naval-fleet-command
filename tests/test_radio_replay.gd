extends "res://tests/command_case.gd"
## A timestamp is a way back to what the watch saw. The live group,
## chart, running state and held COMMS page must still be there on return.


func test_a_held_report_opens_the_last_plot_before_the_call_and_keeps_the_watch() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var boards := main.status_boards
	main.map.select_units([_own(main, "Truxtun")])
	SimClock.advance(6.25)
	var fix := Vector2(12.5, -3.25)
	boards.add_message("Deck [Team 2] ready", "good", fix)
	var call: Dictionary = boards._messages.front()
	SimClock.advance(8.75)
	main._on_message_lamp()
	var log := boards.comms
	log._find.text = "team 2"
	log._find.text_changed.emit(log._find.text)
	assert_true(log.can_replay(call))
	assert_true(log.view.get_parsed_text().contains("Deck [Team 2] ready"))
	log._hold.button_pressed = true
	main.radio.flash("Later report", "warn")
	var lines := log.view.get_parsed_text()
	var group := main.map.selected.duplicate()
	var centre := main.map.center_nm
	var orders := main.simulation.mission_manager.orders_given
	SimClock.set_speed_index(2)
	SimClock.set_paused(false)
	var rate := SimClock.multiplier()
	log.view.meta_clicked.emit(call)
	_settle(main)
	var panel := main._report._playback
	assert_true(panel != null and main._report.visible and not main._report._report_page.visible)
	if panel != null:
		assert_true(SimClock.paused and not panel._playing and not main.map.keyboard_navigation_enabled)
		assert_eq(panel.record.frames[panel.chart.index].time_s, 5.0, "the next plot is after this report")
		assert_eq(panel.chart.event_fix, fix)
		assert_eq(panel.chart.floor_layer.view_center_nm, fix, "the initial resize must not undo a jump")
		assert_true(panel._radio.text.contains("Deck [Team 2] ready"))
		assert_true(not panel._radio.text.contains("Later report"))
		_key(main, KEY_RIGHT)
		assert_eq(panel.record.frames[panel.chart.index].time_s, 10.0)
		assert_eq(panel.chart.event_fix, Vector2.INF)
		_key(main, KEY_END)
		assert_eq(panel.chart.index, 3)
		_key(main, KEY_SPACE)
		assert_true(panel._playing and panel.chart.index == 0)
		_key(main, KEY_SPACE)
		assert_true(not panel._playing)
		assert_true(SimClock.paused and SimClock.sim_time == 15.0)
		_key(main, KEY_ESCAPE)
	assert_true(main._report._playback == null and not main._report.visible)
	assert_true(boards.showing_comms() and log._hold.button_pressed)
	assert_eq(log._find.text, "team 2")
	assert_eq(log.view.get_parsed_text(), lines)
	assert_true(not SimClock.paused and main.map.keyboard_navigation_enabled)
	assert_eq(SimClock.multiplier(), rate)
	assert_eq(main.map.center_nm, centre)
	assert_eq(main.map.selected, group)
	assert_eq(main.simulation.mission_manager.orders_given, orders)
	SimClock.set_paused(true)
	SimClock.advance(5.0)
	assert_eq(main._report._record.frames.back().time_s, 20.0, "the live recorder was never closed")
	_close(main)


func test_a_paused_save_keeps_its_radio_timestamps_and_legacy_lines_have_no_invented_time() -> void:
	var main := _open("northern_passage.json")
	main.set_classic_keys(true, false)
	var boards := main.status_boards
	SimClock.advance(8.0)
	boards.add_message("Keep the report")
	assert_eq(main.save_engagement("log", "manual", "Log"), "")
	SimClock.advance(10.0)
	assert_eq(main.load_engagement(SaveGame.slot_path("log")), "")
	var calls := boards._messages.filter(func(row: Dictionary) -> bool: return row.line.contains("Keep the report"))
	assert_eq(calls.size(), 1)
	var log := boards.comms
	main._on_message_lamp()
	assert_true(not log.can_replay(CommsLog.restore("[b]13:15:00Z[/b]   Old watch")))
	assert_true(not log.can_replay({"time_s": 10.0}))
	assert_true(not log.can_replay({"time_s": NAN}))
	assert_true(not log.can_replay({"time_s": "8"}))
	if calls.size() == 1:
		assert_eq(calls[0].time_s, 8.0)
		log.view.meta_clicked.emit(calls[0])
		var panel := main._report._playback
		assert_true(panel != null)
		if panel != null:
			assert_true(panel._radio.text.contains("Keep the report"))
			assert_eq(panel.chart.event_fix, Vector2.INF, "a call without a position has no location")
			assert_eq(panel.chart.index, 1)
			_key(main, KEY_HOME)
			assert_eq(panel.chart.index, 0)
			_key(main, KEY_LEFT)
			assert_eq(panel.chart.index, 0)
			panel.closed.emit()
	assert_true(SimClock.paused and boards.showing_comms())
	assert_eq(SimClock.sim_time, 8.0)
	_close(main)


func test_an_opening_radio_report_can_be_read_before_a_second_plot_exists() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	boards.add_message("Ready")
	main._on_message_lamp()
	boards.comms.view.meta_clicked.emit(boards._messages.front())
	var panel := main._report._playback
	assert_true(panel != null)
	if panel != null:
		assert_true(panel._play.disabled and not panel._playing)
		_key(main, KEY_SPACE)
		assert_true(not panel._playing)
		assert_eq(panel.chart.index, 0)
		assert_true(panel._radio.text.contains("Ready"))
		_key(main, KEY_F1)
	assert_true(SimClock.paused and not main._report.visible)
	assert_true(main._last_report.is_empty())
	_close(main)
