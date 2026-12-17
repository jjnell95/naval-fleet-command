extends "res://tests/command_case.gd"


func test_departure_stops_a_60x_frame_on_its_own_quarter_tick_with_no_time_debt() -> void:
	var main := _open("northern_passage.json")
	SimClock.advance(10.0)
	var host := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	var watch := main._flight_pause
	assert_true(main.simulation.unit_manager.issue_order(host, Order.launch_aircraft()))
	assert_true(watch.arm(a, main.simulation.player_faction))
	assert_eq(watch.event, FlightPause.DEPARTURE)
	var due := SimClock.sim_time + ceilf(a.state_timer_s / AviationManager.CYCLE_DT) * AviationManager.CYCLE_DT
	SimClock.advance(due - SimClock.sim_time - 0.5)
	main._pause_timer.restore(10.0)
	var budget := SimClock.frame_budget_usec
	SimClock.frame_budget_usec = 0
	main._set_time_scale(5)
	SimClock.set_paused(false)
	SimClock._advance_frame(0.5)
	assert_true(a.airborne() and SimClock.paused and not watch.armed())
	assert_eq(SimClock.sim_time, due)
	assert_eq(main._pause_timer.remaining(), 9.5)
	assert_true(main.radio.last_advice.contains(a.callsign))
	SimClock.set_paused(false)
	SimClock._advance_frame(SimClock.TICK_DT / 60.0)
	assert_eq(SimClock.sim_time, due + SimClock.TICK_DT, "no carried acceleration")
	SimClock.frame_budget_usec = budget
	_close(main)


func test_deck_closure_holds_the_estimate_and_the_real_report_pauses_after_reopening() -> void:
	var main := _open("northern_passage.json")
	var host := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	var side := main.simulation.player_faction
	assert_true(main.simulation.unit_manager.issue_order(host, Order.launch_aircraft()))
	a.state_timer_s = 0.5
	host.fire = AviationManager.DECK_FIRE_LIMIT + 0.1
	var entry := FlightSchedule.event_for(a, side)
	assert_eq(entry.remaining(), "HOLD")
	assert_eq(FlightSchedulePanel.due(entry, main.simulation.aviation_manager), "—")
	assert_true(main._flight_pause.arm(a, side))
	SimClock.set_paused(false)
	SimClock.advance(1.0)
	assert_true(not SimClock.paused and main._flight_pause.armed())
	assert_eq(a.state_timer_s, 0.5)
	host.fire = 0
	SimClock.advance(0.75)
	assert_true(not SimClock.paused and main._flight_pause.armed(), "the deck works on whole aviation cycles")
	SimClock.advance(0.25)
	assert_true(SimClock.paused and not main._flight_pause.armed() and a.airborne())
	_close(main)


func test_recovery_watch_follows_the_return_and_fires_on_touchdown_then_on_service() -> void:
	var main := _open("northern_passage.json")
	var host := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	var m := main.simulation.unit_manager
	var side := main.simulation.player_faction
	var pause := main._flight_pause
	assert_true(m.issue_order(host, Order.launch_aircraft()))
	SimClock.advance(ceilf(a.state_timer_s) + 1.0)
	assert_true(m.issue_order(a, Order.return_to_base()))
	assert_true(pause.arm(a, side))
	assert_eq(pause.event, FlightPause.LANDING)
	assert_eq(FlightSchedulePanel.due(FlightSchedule.event_for(a, side), main.simulation.aviation_manager), "—")
	SimClock.set_paused(false)
	var final := false
	for tick in 1200:
		if a.flight_state == Unit.FlightState.RECOVERING and not final:
			final = true
			assert_eq(FlightSchedulePanel.due(FlightSchedule.event_for(a, side), main.simulation.aviation_manager), "—")
			assert_true(not SimClock.paused and pause.armed())
		if SimClock.paused:
			break
		SimClock.advance(SimClock.TICK_DT)
	assert_true(final and SimClock.paused and not pause.armed())
	assert_eq(a.flight_state, Unit.FlightState.TURNAROUND)
	assert_true(pause.arm(a, side))
	assert_eq(pause.event, FlightPause.READY)
	a.state_timer_s = 0.5
	SimClock.set_paused(false)
	SimClock.advance(0.75)
	assert_true(not SimClock.paused and pause.armed(), "still waiting for the aviation update")
	SimClock.advance(0.25)
	assert_true(SimClock.paused and not pause.armed() and a.ready_to_launch())
	_close(main)


func test_reload_rebinds_to_the_live_aircraft_and_rejects_other_sides_or_stale_events() -> void:
	var main := _open("northern_passage.json")
	var a := _own(main, "Seahawk")
	var side := main.simulation.player_faction
	var pause := main._flight_pause
	assert_true(main.simulation.unit_manager.issue_order(_own(main, "Truxtun"), Order.launch_aircraft()))
	assert_true(pause.arm(a, side))
	var saved := pause.capture()
	assert_eq(main.save_engagement("schedule", "manual", "Flight pause"), "")
	pause.cancel()
	assert_eq(main.load_engagement(SaveGame.slot_path("schedule")), "")
	var live := _own(main, "Seahawk")
	assert_true(live != a and pause.aircraft == live and pause.event == FlightPause.DEPARTURE)
	var ids := {live.id: live}
	for malformed: Variant in [null, {}, "launch", 1, {"id": "1", "event": "launch"}, {"id": 0.5, "event": "launch"}, {"id": live.id, "event": "landing"}]:
		pause.restore(malformed, ids, side)
		assert_true(not pause.armed())
	pause.restore(saved, ids, "RED")
	assert_true(not pause.armed())
	pause.restore(JSON.parse_string(JSON.stringify(saved)), ids, side)
	assert_true(pause.aircraft == live)
	var legacy := main._capture_presentation()
	legacy.erase("flight_pause")
	main._restore_presentation(legacy)
	assert_true(not pause.armed())
	assert_true(pause.arm(live, side))
	main.start_scenario(SCENARIOS + "gulf_01_hormuz.json")
	assert_true(not pause.armed())
	_close(main)


func test_schedule_lists_friendly_reserves_in_time_order_and_does_not_duplicate_the_deck() -> void:
	var main := _open("cold_war_03_carrier.json")
	var panel := main._air_operations
	main._toggle_air_operations()
	assert_true(not panel._lower_tabs.visible and panel._body.visible and not panel.schedule.visible)
	assert_true(not panel._switch_schedule.disabled)
	assert_eq(panel.schedule.table.get_root(), null, "opening the launch plan does not draw every reserve")
	panel._switch_schedule.pressed.emit()
	var s := panel.schedule
	assert_true(s.visible and not panel._body.visible)
	assert_true(s.count() > 1)
	var previous := 0.0
	var first := s.selected().aircraft
	for row: TreeItem in s.table.get_root().get_children():
		var entry: FlightSchedule.Entry = row.get_metadata(0)
		assert_eq(entry.aircraft.faction, main.simulation.player_faction)
		assert_eq(entry.phase, FlightSchedule.Phase.RESERVE)
		assert_true(entry.seconds >= previous)
		previous = entry.seconds
	assert_true(s._follow.disabled and not s._locate.disabled)
	s._pause.pressed.emit()
	assert_eq(main._flight_pause.event, FlightPause.READY)
	assert_true(s._pause.disabled and not s._clear.disabled and s._status.text.contains(first.callsign))
	s.table.get_root().get_child(1).select(0)
	assert_true(not s._pause.disabled)
	s._pause.pressed.emit()
	assert_true(main._flight_pause.aircraft != first)
	var watched := main._flight_pause.aircraft
	main._toggle_air_operations()
	var visible_reserves := main.map.air_board_lines().filter(func(row: Dictionary) -> bool: return row.code == "RESERVE")
	assert_eq(visible_reserves.size(), 1)
	assert_eq(visible_reserves[0].units, [watched.home])
	first.state_timer_s = 0.25
	watched.state_timer_s = 1.5
	SimClock.set_paused(false)
	SimClock.advance(1.75)
	assert_true(first.ready_to_launch() and not SimClock.paused and main._flight_pause.aircraft == watched, "the first reserve report cannot stand in for the second")
	SimClock.advance(0.25)
	assert_true(watched.ready_to_launch() and SimClock.paused and not main._flight_pause.armed())
	_close(main)


func test_schedule_keeps_a_stable_due_time_across_partial_cycles_and_midnight() -> void:
	var main := _open("northern_passage.json")
	var a := _own(main, "Seahawk")
	var aviation := main.simulation.aviation_manager
	var start := SimClock.start_unix_time
	SimClock.start_unix_time = Time.get_unix_time_from_datetime_string("2026-12-17T23:59:59")
	assert_true(main.simulation.unit_manager.issue_order(_own(main, "Truxtun"), Order.launch_aircraft()))
	a.state_timer_s = 1.25
	for tick in 8:
		var entry := FlightSchedule.event_for(a, main.simulation.player_faction)
		var tomorrow := " +1d" if SimClock.sim_time < 1.0 else ""
		assert_eq(FlightSchedulePanel.due(entry, aviation), "00:00:01" + tomorrow)
		assert_eq(aviation.cycle_delay(a.state_timer_s), 2.0 - tick * SimClock.TICK_DT)
		SimClock.advance(SimClock.TICK_DT)
	assert_true(a.airborne())
	SimClock.start_unix_time = start
	_close(main)


func test_a_lost_aircraft_or_cancelled_flight_cannot_pause_a_later_sortie() -> void:
	var main := _open("northern_passage.json")
	var a := _own(main, "Seahawk")
	var watch := main._flight_pause
	var side := main.simulation.player_faction
	assert_true(not watch.arm(a, side))
	assert_true(main.simulation.unit_manager.issue_order(_own(main, "Truxtun"), Order.launch_aircraft()))
	assert_true(watch.arm(a, side))
	SimClock.set_paused(false)
	watch.reported(a, FlightPause.READY, side)
	watch.reported(a, FlightPause.DEPARTURE, "RED")
	assert_true(not SimClock.paused and watch.armed())
	a.flight_state = Unit.FlightState.STOWED
	SimClock.advance(SimClock.TICK_DT)
	assert_true(not watch.armed() and not SimClock.paused)
	assert_true(main.radio.last_advice.contains("cleared"))
	a.flight_state = Unit.FlightState.LAUNCHING
	assert_true(watch.arm(a, side))
	a.alive = false
	SimClock.advance(SimClock.TICK_DT)
	assert_true(not watch.armed() and not SimClock.paused)
	_close(main)


func test_selecting_a_base_filters_the_schedule_but_leaves_the_commander_hook_untouched() -> void:
	var main := _open("carrier_qualification.json")
	var m := main.simulation.unit_manager
	var carrier := _own(main, "Charles de Gaulle")
	var ship := _own(main, "USS America")
	var field := _own(main, "Bodo")
	main.map.select_units([ship, carrier])
	assert_true(m.issue_order(field, Order.launch_aircraft()))
	assert_true(m.issue_order(carrier, Order.launch_aircraft()))
	main._open_flight_schedule()
	var s := main._air_operations.schedule
	assert_true(s.visible and s._bases.has(field) and s._bases.has(carrier))
	var index := s._bases.find(field) + 1
	s._filter.select(index)
	s._filter.item_selected.emit(index)
	var matches := s._all.filter(func(entry: FlightSchedule.Entry) -> bool: return entry.base == field)
	assert_true(matches.size() > 0)
	assert_eq(s._found, matches)
	assert_eq(s.table.get_root().get_child_count(), matches.size())
	for item: TreeItem in s.table.get_root().get_children():
		var entry: FlightSchedule.Entry = item.get_metadata(0)
		assert_eq(entry.base, field)
	s._find.text = "Missing flight"
	s._find.text_changed.emit(s._find.text)
	assert_eq(s.selected(), null)
	assert_true(s._locate.disabled and s._follow.disabled and s._pause.disabled)
	s._find.text = "bOdO"
	s._find.text_changed.emit(s._find.text)
	assert_eq(s.selected().base, field)
	s._pause.pressed.emit()
	var a := s.selected().aircraft
	assert_eq(main._flight_pause.aircraft, a)
	s._locate.pressed.emit()
	assert_true(not main._air_operations.visible and SimClock.paused)
	assert_eq(main.map.selected, [ship, carrier])
	assert_true(main.map.center_nm.is_equal_approx(field.position))
	main._run_palette_action("clear_flight_pause")
	assert_true(not main._flight_pause.armed() and SimClock.paused)
	main._open_flight_schedule()
	assert_true(not s._follow.disabled)
	s._follow.pressed.emit()
	assert_eq(main._world_view._followed_aircraft, a, "return to the last aircraft after closing the filtered table")
	assert_eq(main.map.selected, [ship, carrier])
	_close(main)


func test_every_aircraft_is_reachable_once_and_search_matches_beyond_the_first_page() -> void:
	var main := _open("northern_passage.json")
	var host := _own(main, "Truxtun")
	var example := _own(main, "Seahawk")
	var expected: Array[Unit] = []
	for i in FlightSchedulePanel.PAGE_SIZE * 2 + 5:
		var a := Unit.new()
		a.spec = example.spec
		a.home = host
		a.faction = host.faction
		a.callsign = host.callsign + " Seahawk %03d" % (i + 1)
		a.health = a.spec.health
		a.flight_state = Unit.FlightState.RESERVE
		a.state_timer_s = 5.0 + i * 1.25
		main.simulation.unit_manager.add_unit(a)
		expected.append(a)
	main._open_flight_schedule()
	var s := main._air_operations.schedule
	assert_eq(s.count(), expected.size())
	var seen: Array[Unit] = []
	for page in 3:
		assert_eq(s._first, s.PAGE_SIZE * page)
		assert_eq(s._prev.disabled, page == 0)
		assert_eq(s._next.disabled, page == 2)
		for row: TreeItem in s.table.get_root().get_children():
			var entry: FlightSchedule.Entry = row.get_metadata(0)
			seen.append(entry.aircraft)
			assert_eq(row.get_text(0), "Seahawk %03d" % seen.size(), "keep the number beside the base")
		if page < 2:
			s._next.pressed.emit()
	assert_eq(seen, expected)
	s._prev.pressed.emit()
	s._prev.pressed.emit()
	var last := expected.back() as Unit
	s._find.text = last.callsign.to_lower()
	s._find.text_changed.emit(s._find.text)
	assert_eq(s.selected().aircraft, last)
	assert_eq(s.table.get_root().get_child_count(), 1)
	assert_true(not s._next.visible and not s._prev.visible)
	s._pause.pressed.emit()
	s._find.text = ""
	s._find.text_changed.emit("")
	assert_eq(s._first, 2 * s.PAGE_SIZE)
	assert_eq(s.selected().aircraft, last)
	assert_eq(main._flight_pause.aircraft, last)
	_close(main)
