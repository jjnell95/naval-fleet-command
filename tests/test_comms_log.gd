extends "res://tests/command_case.gd"


func _search(log: CommsLog, text: String) -> void:
	log._find.text = text
	log._find.text_changed.emit(text)


func test_search_uses_the_report_as_received_and_combines_filters() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	var log := boards.comms
	var host := _own(main, "Truxtun")
	main.radio.clear()
	main.radio.flash("Rescue [Team 2] safe", "good", host)
	main.radio.flash("Deck [Team 2] waiting", "warn", host)
	main.radio.flash("Team 2 checking in", "info")
	main.radio.flash("Bearing only", "alert")
	assert_eq(main.data_display.unread_alerts, 2)
	main._on_message_lamp()
	assert_eq(main.data_display.unread_alerts, 0)
	assert_eq(log._count.text, "4 / 4")
	var before := main.radio.journal.duplicate()
	_search(log, "[tEAM 2]")
	assert_eq(log._count.text, "2 / 4")
	assert_true(log.view.get_parsed_text().contains("Rescue [Team 2] safe"))
	_search(log, "[color=")
	assert_eq(log._count.text, "0 / 4")
	_search(log, "TRUXTUN")
	log._alerts.button_pressed = true
	assert_eq(log._count.text, "1 / 4")
	assert_true(log.view.get_parsed_text().contains("waiting"))
	_search(log, "")
	assert_eq(log._count.text, "2 / 4")
	log._located.button_pressed = true
	assert_eq(log._count.text, "1 / 4")
	assert_true(log.view.get_parsed_text().begins_with("Locate"))
	assert_true(not log.view.get_parsed_text().contains("Bearing"))
	log._latest.pressed.emit()
	assert_eq(log._count.text, "4 / 4")
	assert_eq(main.radio.journal, before)
	assert_true(SimClock.paused)
	_close(main)


func test_a_held_page_survives_the_whole_live_log_rolling_over_without_stopping_the_clock() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	var log := boards.comms
	main.radio.clear()
	main.radio.flash("The line that I am reading", "info", _own(main, "Truxtun"))
	SimClock.set_paused(false)
	boards.open_board(StatusBoards.BOARD_COMMS)
	var before := log.view.get_parsed_text()
	log._hold.button_pressed = true
	for i in StatusBoards.MAX_MESSAGES + 1:
		main.radio.flash("Next report %d" % i)
	main.radio.flash("Read me", "warn")
	log._flush()
	assert_eq(boards.message_count(), StatusBoards.MAX_MESSAGES)
	assert_eq(log.view.get_parsed_text(), before, "no scrolling jump while the watch continues")
	assert_eq(log._incoming, StatusBoards.MAX_MESSAGES + 2)
	assert_eq(main.data_display.unread_alerts, 1)
	assert_true(not SimClock.paused)
	main._on_message_lamp()
	assert_true(boards.showing_comms() and not log._hold.button_pressed)
	assert_eq(log._incoming, 0)
	assert_eq(main.data_display.unread_alerts, 0)
	assert_true(log.view.get_parsed_text().contains("Read me"))
	assert_true(not log.view.get_parsed_text().contains("I am reading"))
	assert_true(not SimClock.paused)
	_close(main)


func test_hidden_warnings_light_the_lamp_and_full_live_traffic_clears_it() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	var log := boards.comms
	main.radio.clear()
	boards.open_board(StatusBoards.BOARD_COMMS)
	log._located.button_pressed = true
	main.radio.flash("Bearing only", "alert")
	main.radio.flash("No reportable position", "info")
	main.radio.flash("This has a location", "warn", _own(main, "Truxtun"))
	log._flush()
	assert_eq(main.data_display.unread_alerts, 1, "only the unseen alert counts")
	assert_true(log._latest.text.contains("1 UNREAD"))
	assert_true(log.view.get_parsed_text().contains("This has a location"))
	log._located.button_pressed = false
	assert_eq(main.data_display.unread_alerts, 0)
	_search(log, "No match")
	main.radio.flash("New warning", "warn")
	assert_eq(main.data_display.unread_alerts, 1)
	main._on_message_lamp()
	assert_eq(main.data_display.unread_alerts, 0)
	assert_eq(log._find.text, "")
	assert_true(log.view.get_parsed_text().contains("New warning"))
	main._on_message_lamp()
	assert_true(not boards.visible)
	_close(main)


func test_a_burst_draws_once_and_opening_again_drops_a_previous_hold_or_filter() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	var log := boards.comms
	main.radio.clear()
	boards.open_board(StatusBoards.BOARD_COMMS)
	var before := log.view.get_parsed_text()
	for i in 40:
		main.radio.flash("Report %02d" % i)
	assert_true(log._queued)
	assert_eq(log.view.get_parsed_text(), before)
	log._flush()
	assert_eq(log._count.text, "40 / 40")
	assert_true(log.view.get_parsed_text().split("\n")[0].contains("Report 39"))
	log._scrolled(12)
	assert_true(log._hold.button_pressed)
	_search(log, "Report 08")
	boards.close_boards()
	main.radio.flash("Urgent", "alert")
	assert_eq(main.data_display.unread_alerts, 1)
	boards.open_board(StatusBoards.BOARD_COMMS)
	assert_eq(log._count.text, "41 / 41")
	assert_eq(main.data_display.unread_alerts, 0)
	assert_true(not log._hold.button_pressed and log._find.text == "")
	main.radio.clear()
	assert_eq(boards.message_count(), 0)
	assert_eq(log._snapshot.size(), 0)
	assert_eq(log.view.get_parsed_text(), "")
	_close(main)


func test_earlier_saves_keep_searchable_text_and_only_recorded_locations() -> void:
	var main := _open("northern_passage.json")
	var boards := main.status_boards
	var log := boards.comms
	var old := "[b]00:00:09[/b]   [color=%s]Bering [lb]track 7][/color]" % StatusBoards.SEVERITY_COLORS.warn
	var pos := Vector2(-4, 8)
	boards.restore_messages([old, {"line": "Previous fix", "position": pos}, {"line": "Unlocated", "position": Vector2.INF}, 12, {"line": 6}])
	boards.open_board(StatusBoards.BOARD_COMMS)
	assert_eq(boards.message_count(), 3)
	assert_eq(log.view.get_parsed_text().count("Locate"), 1)
	log._alerts.button_pressed = true
	_search(log, "[track 7]")
	assert_eq(log._count.text, "1 / 3")
	assert_true(log.view.get_parsed_text().contains("Bering [track 7]"))
	log.catch_up()
	log._located.button_pressed = true
	assert_eq(log.view.get_parsed_text(), "Locate   Previous fix")
	_close(main)


func test_unread_reports_and_a_fix_survive_saving_but_private_filters_do_not() -> void:
	var main := _open("northern_passage.json")
	main.radio.clear()
	var boards := main.status_boards
	var ship := _own(main, "Truxtun")
	var fix := ship.position
	main.radio.flash("Deck closed", "warn", ship)
	main.radio.flash("Bearing only", "info")
	ship.position += Vector2(2, 4)
	assert_eq(main.save_engagement("comms", "manual", "Unread"), "")
	main._on_message_lamp()
	_search(boards.comms, "Truxtun")
	assert_eq(main.load_engagement(SaveGame.slot_path("comms")), "")
	assert_eq(main.data_display.unread_alerts, 1)
	assert_eq(boards._messages[1].position, fix)
	assert_true(not boards._messages[0].has("position"))
	main._on_message_lamp()
	assert_eq(main.data_display.unread_alerts, 0)
	assert_true(boards.showing_comms())
	assert_eq(boards.comms._find.text, "")
	boards.comms._alerts.button_pressed = true
	assert_true(boards.comms.view.get_parsed_text().contains("Deck closed"))
	var legacy := main._capture_presentation()
	legacy.erase("unread_alerts")
	main._restore_presentation(legacy)
	assert_eq(main.data_display.unread_alerts, 0)
	_close(main)


func test_classic_space_hooks_the_recovery_deck_instead_of_an_off_chart_airframe() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	main.set_classic_keys(true, false)
	var host := _own(main, "Truxtun")
	var frigate := _own(main, "Amundsen")
	var aircraft := _own(main, "Seahawk")
	var manager := main.simulation.unit_manager
	assert_true(manager.issue_order(host, Order.launch_aircraft()))
	SimClock.advance(ceilf(aircraft.state_timer_s) + 1.0)
	main.map.select_units([frigate])
	main.radio.flash("Checking in", "info", aircraft)
	main.map.grab_focus()
	_key(main, KEY_SPACE)
	assert_eq(main.map.selected, [aircraft])
	assert_true(manager.issue_order(aircraft, Order.return_to_base()))
	for second in 360:
		if aircraft.flight_state == Unit.FlightState.TURNAROUND:
			break
		SimClock.advance(1.0)
	assert_eq(aircraft.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(main.radio.last_speaker, aircraft)
	main.map.select_units([frigate])
	_key(main, KEY_SPACE)
	assert_eq(main.map.selected, [host])
	assert_true(SimClock.paused)
	main.map.select_units([frigate])
	host.alive = false
	_key(main, KEY_SPACE)
	assert_eq(main.map.selected, [frigate], "no receiving ship to plot")
	_close(main)


func test_wheel_middle_and_cancelled_clicks_cannot_open_reports_or_pull_the_chart_to_a_threat() -> void:
	var main := _open("northern_passage.json")
	var display := main.data_display
	var calls := []
	display.messages_requested.connect(func() -> void: calls.append("messages"))
	display.threat_requested.connect(func() -> void: calls.append("threat"))
	display._lamp_rect = Rect2(280, 185, 11, 11)
	display._threat_rect = Rect2(5, 150, 270, 16)
	for area: Rect2 in [display._lamp_rect, display._threat_rect]:
		for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			event.pressed = true
			event.canceled = button == MOUSE_BUTTON_LEFT
			event.position = area.get_center()
			display._gui_input(event)
	assert_eq(calls, [], "no accidental activation")
	for area: Rect2 in [display._lamp_rect, display._threat_rect]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = area.get_center()
		display._gui_input(click)
	assert_eq(calls, ["messages", "threat"])
	_close(main)
