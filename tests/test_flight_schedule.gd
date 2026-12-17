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


func test_airborne_flight_stays_on_the_schedule_without_a_made_up_due_time() -> void:
	var main := _open("northern_passage.json")
	var ship := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	var side := main.simulation.player_faction
	main.map.select_units([ship])
	assert_true(main.simulation.unit_manager.issue_order(ship, Order.launch_aircraft()))
	main._open_flight_schedule()
	var s := main._air_operations.schedule
	assert_eq(s.selected().aircraft, a)
	main._toggle_air_operations()
	a.state_timer_s = 0.5
	SimClock.advance(1.0)
	assert_true(a.airborne())
	main._open_flight_schedule()
	assert_true(s.visible and s.selected() != null, "the aircraft should still be listed after launch")
	if not s.visible or s.selected() == null:
		_close(main)
		return
	var row := s.table.get_selected()
	assert_eq(s.selected().aircraft, a)
	assert_eq(row.get_text(3), "AIRBORNE")
	assert_eq(row.get_text(4), "Fuel 100%")
	assert_eq(row.get_text(5), "—")
	assert_true(not s._follow.disabled and not s._locate.disabled)
	assert_true(s._detail.text.contains("bingo") and s._detail.text.contains("28%"))
	assert_eq(FlightSchedule.event_for(a, "RED"), null)
	assert_true(not main._flight_pause.arm(a, "RED"))
	assert_true(not s._pause.disabled)
	s._pause.pressed.emit()
	assert_eq(main._flight_pause.event, "return")
	s._locate.pressed.emit()
	assert_eq(main.map.selected, [ship])
	assert_true(main.map.center_nm.is_equal_approx(a.position))
	var rows := main.map.air_board_lines().filter(func(line: Dictionary) -> bool: return line.code == "AIRBORNE")
	assert_eq(rows.size(), 1)
	if not rows.is_empty():
		assert_eq(rows[0].units, [a])
	assert_eq(FlightSchedule.new([a], side).groups.size(), 0, "no per-aircraft clutter on the main plot")
	main._flight_pause.cancel()
	assert_true(main.map.air_board_lines().all(func(line: Dictionary) -> bool: return line.code != "AIRBORNE"))
	_close(main)


func test_fuel_watch_waits_for_the_real_return_report_and_can_then_watch_landing() -> void:
	var main := _open("northern_passage.json")
	var m := main.simulation.unit_manager
	var a := _own(main, "Seahawk")
	var pause := main._flight_pause
	var side := main.simulation.player_faction
	assert_true(m.issue_order(_own(main, "Truxtun"), Order.launch_aircraft()))
	a.state_timer_s = 0.5
	SimClock.advance(10.0)
	assert_true(pause.arm(a, side))
	if not pause.armed():
		_close(main)
		return
	assert_eq(main.save_engagement("schedule", "manual", "At sea"), "")
	pause.cancel()
	assert_eq(main.load_engagement(SaveGame.slot_path("schedule")), "")
	var live := _own(main, "Seahawk")
	assert_true(live != a and pause.aircraft == live and pause.event == "return")
	var aviation := main.simulation.aviation_manager
	live.position = live.home.position + Vector2(4, 0)
	live.fuel_s = aviation.return_fuel_required(live, live.home)
	SimClock.set_paused(false)
	SimClock.advance(0.75)
	assert_true(not SimClock.paused and pause.armed() and not live.returning)
	var budget := SimClock.frame_budget_usec
	SimClock.frame_budget_usec = 0
	main._set_time_scale(5)
	SimClock._advance_frame(0.5)
	SimClock.frame_budget_usec = budget
	assert_eq(SimClock.sim_time, 11.0)
	assert_true(live.returning and SimClock.paused and not pause.armed())
	assert_true(pause.arm(live, side))
	assert_eq(pause.event, FlightPause.LANDING)
	SimClock.set_paused(false)
	assert_true(main.simulation.unit_manager.issue_order(live, Order.return_to_base()))
	assert_true(pause.armed() and not SimClock.paused, "the repeated order is not a landing")
	_close(main)


func _flight(main: Main, platform: String, callsign: String, home: Unit, fuel: float) -> Unit:
	var a := Unit.new()
	a.spec = DataDB.platform(platform)
	a.faction = main.simulation.player_faction
	a.home = home
	a.callsign = callsign
	a.health = a.spec.health
	a.speed_kn = a.spec.cruise_speed_kn
	a.altitude_m = a.spec.cruise_altitude_m
	a.fuel_s = a.spec.endurance_s * fuel
	a.flight_state = Unit.FlightState.AIRBORNE
	main.simulation.unit_manager.add_unit(a)
	return a


func test_filter_and_watch_a_flight_with_no_field_on_the_chart_through_its_exit() -> void:
	var main := _open("northern_passage.json")
	var av := main.simulation.aviation_manager
	var side := main.simulation.player_faction
	var pause := main._flight_pause
	var ship := _own(main, "Truxtun")
	var helo := _own(main, "Seahawk")
	assert_true(main.simulation.unit_manager.issue_order(ship, Order.launch_aircraft()))
	var jet := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.81)
	jet.position = av.map_center
	main._open_flight_schedule()
	var s := main._air_operations.schedule
	assert_eq(s.count(), 2)
	assert_eq(s.selected().aircraft, helo, "the launch clock comes first")
	var index := s._bases.find(null) + 1
	assert_true(index > 0 and not s._filter.disabled)
	s._filter.select(index)
	s._filter.item_selected.emit(index)
	assert_eq(s._found.size(), 1)
	assert_eq(s.selected().aircraft, jet)
	assert_eq(s.table.get_selected().get_text(2), "No base on chart")
	s._pause.pressed.emit()
	main._toggle_air_operations()
	SimClock.set_paused(false)
	assert_true(main.simulation.unit_manager.issue_order(jet, Order.return_to_base()))
	assert_true(jet.returning and jet.recovery_base == null and SimClock.paused and not pause.armed())
	var entry := FlightSchedule.event_for(jet, side)
	assert_eq(entry.label(), "EXITING")
	assert_eq(FlightSchedulePanel.due(entry, av), "—")
	assert_true(main.map.air_board_lines().any(func(row: Dictionary) -> bool: return row.code == "EXITING" and row.units == [jet]))
	assert_true(pause.arm(jet, side))
	assert_eq(pause.event, FlightPause.EXIT)
	SimClock.set_paused(false)
	pause.reported(jet, FlightPause.EXIT, side)
	assert_true(pause.armed() and not SimClock.paused, "still on the chart")
	jet.position = av.map_center + Vector2(av.map_extent_nm * 0.5 + AviationManager.OFF_MAP_MARGIN_NM + 1, 0)
	SimClock.advance(1.0)
	assert_true(jet.departed and not jet.alive and SimClock.paused and not pause.armed())
	assert_eq(FlightSchedule.event_for(jet, side), null)
	assert_eq(FlightPause.action_for(jet, side), "")
	assert_true(main._air_operations.flight_history.any(func(row: Dictionary) -> bool: return row.aircraft_id == jet.id and row.event == "Left chart"))
	_close(main)


func test_going_to_a_tanker_defers_the_return_watch_and_hides_the_bingo_estimate() -> void:
	var main := _open("northern_passage.json")
	var side := main.simulation.player_faction
	var av := main.simulation.aviation_manager
	var jet := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.27)
	var tanker := _flight(main, "usn_uav_mq25", "Navy 22", null, 1.0)
	jet.position = av.map_center
	tanker.position = jet.position + Vector2(2, 0)
	tanker.tanker_offload_s = tanker.spec.tanker_offload_s
	var pause := main._flight_pause
	assert_true(pause.arm(jet, side))
	SimClock.set_paused(false)
	SimClock.advance(1.0)
	assert_true(jet.tanking_on == tanker and not jet.returning and pause.armed())
	var entry := FlightSchedule.event_for(jet, side)
	assert_eq(entry.label(), "TANKING")
	assert_true(entry.explanation(av).contains("Navy 22") and not entry.explanation(av).contains("bingo"))
	tanker.alive = false
	SimClock.set_paused(false)
	SimClock.advance(1.0)
	assert_true(SimClock.paused and jet.returning and not pause.armed())
	_close(main)


func test_a_thousand_airborne_flights_sort_by_fuel_and_add_only_one_watched_row() -> void:
	var main := _open("northern_passage.json")
	var ship := _own(main, "Truxtun")
	var first: Unit
	var last: Unit
	for i in 1000:
		var a := _flight(main, "usn_fighter_f35c", "Navy %04d" % (i + 1), null, 1.0 - float(i) / 1250.0)
		if i == 0:
			first = a
		last = a
	var unknown := _flight(main, "usn_fighter_f35c", "Unknown", ship, 0.03)
	unknown.faction = "RED"
	main._open_flight_schedule()
	var s := main._air_operations.schedule
	assert_eq(s.count(), 1000)
	assert_eq(s.selected().aircraft, last)
	assert_eq(s.table.get_root().get_child_count(), FlightSchedulePanel.PAGE_SIZE)
	assert_eq(s._all.back().aircraft, first)
	s._find.text = "Navy 0001"
	s._find.text_changed.emit(s._find.text)
	assert_eq(s.selected().aircraft, first)
	s._pause.pressed.emit()
	main._toggle_air_operations()
	var board := main.map.air_board_lines()
	assert_eq(board.size(), 1)
	if not board.is_empty():
		assert_eq(board[0].units, [first])
	main._open_flight_schedule()
	assert_eq(s.selected().aircraft, first)
	assert_true(s._first > 900)
	_close(main)


func test_flight_shortcuts_keep_the_plotted_group_and_a_different_pending_watch() -> void:
	var main := _open("northern_passage.json")
	var ship := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	var m := main.map
	var other := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.49)
	var pause := main._flight_pause
	var side := main.simulation.player_faction
	assert_true(main.simulation.unit_manager.issue_order(ship, Order.launch_aircraft()))
	assert_true(pause.arm(other, side))
	m.select_units([ship])
	var initial := m.chart_view()
	var watch := m.air_watch
	watch.layout(m.air_board_lines(), Vector2(900, 392))
	var launches := watch.rows.filter(func(row: Dictionary) -> bool: return row.code == "LAUNCH")
	assert_eq(launches.size(), 1)
	if launches.is_empty():
		_close(main)
		return
	var point := (launches[0].rect as Rect2).get_center()
	assert_true(watch.tooltip(point).contains(a.callsign))
	var click := InputEventMouseButton.new()
	click.position = point
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.shift_pressed = true
	watch.handle(m, click)
	var s := main._air_operations.schedule
	assert_true(s.is_visible_in_tree() and s.selected().aircraft == a)
	assert_eq(m.selected, [ship])
	assert_eq(m.chart_view(), initial)
	assert_eq(pause.aircraft, other)
	_key(main, KEY_F3, true)
	assert_true(main._air_operations.visible and not s.visible)
	_key(main, KEY_F3, true)
	assert_true(s.visible)
	_key(main, KEY_ESCAPE)
	assert_true(not main._air_operations.visible and SimClock.paused)
	a.flight_state = Unit.FlightState.STOWED
	watch.handle(m, click)
	assert_true(not main._air_operations.visible, "a former launch row cannot open another flight")
	m.select_units([other])
	pause.cancel()
	_key(main, KEY_F3, true)
	assert_true(s.is_visible_in_tree() and s.selected().aircraft == other)
	_key(main, KEY_ESCAPE)
	main._run_palette_action("flight_schedule")
	assert_true(s.is_visible_in_tree() and s.selected().aircraft == other)
	assert_eq(m.selected, [other])
	_close(main)


func test_shortcut_on_an_air_mission_follows_its_lowest_reported_fuel() -> void:
	var main := _open("northern_passage.json")
	var ship := _own(main, "Truxtun")
	var full := _flight(main, "usn_fighter_f35c", "Navy 71", null, 0.92)
	var low := _flight(main, "usn_fighter_f35c", "Navy 72", null, 0.34)
	var lost := _flight(main, "usn_fighter_f35c", "Navy 73", null, 0.08)
	lost.alive = false
	var patrol := AirMission.new()
	patrol.base = ship
	patrol.kind = AirMission.Kind.CAP
	patrol.aircraft = [full, lost, low]
	var row := AirWatch._mission_line(patrol, main.simulation.player_faction)
	assert_eq(row.flight, low)
	assert_eq(row.value, "fuel 34%")
	assert_eq(row.units, [full, low], "normal selection keeps the mission's order")
	assert_true(row.warn)
	patrol.aircraft.clear()
	_close(main)


func _flight_action(main: Main, a: Unit, kind: String) -> Dictionary:
	for item: Dictionary in main._orders_items(a):
		var cmd: Dictionary = item.get("action", {})
		if cmd.get("kind") == kind:
			return cmd
	return {}


func test_flight_menu_acts_on_the_named_flight_and_rejects_stale_or_foreign_rows() -> void:
	var main := _open("northern_passage.json")
	var side := main.simulation.player_faction
	var watch := main._flight_pause
	var lead := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.68)
	var wing := _flight(main, "usn_fighter_f35c", "Navy 71", null, 0.58)
	var ship := _own(main, "Truxtun")
	main.map.select_units([lead, wing])
	var show := _flight_action(main, wing, "show_flight")
	var set_watch := _flight_action(main, wing, "flight_pause")
	assert_true(not show.is_empty() and not set_watch.is_empty())
	main._run_cds_action(set_watch)
	assert_true(watch.aircraft == wing and watch.event == FlightPause.RETURNING)
	var clear := _flight_action(main, wing, "flight_pause")
	main._run_cds_action(_flight_action(main, lead, "flight_pause"))
	assert_eq(watch.aircraft, lead)
	main._run_cds_action(clear)
	assert_eq(watch.aircraft, lead, "the old menu cannot cancel a different watch")
	main._run_cds_action(show)
	assert_eq(main._air_operations.schedule.selected().aircraft, wing)
	assert_eq(main.map.selected, [lead, wing])
	assert_eq(watch.aircraft, lead)
	main._toggle_air_operations()
	main._run_cds_action(_flight_action(main, lead, "flight_pause"))
	assert_true(not watch.armed())
	assert_true(main.simulation.unit_manager.issue_order(wing, Order.return_to_base()))
	main._run_cds_action(set_watch)
	assert_true(not watch.armed(), "a return watch cannot become a landing or exit watch")
	var leaving := _flight_action(main, wing, "flight_pause")
	wing.faction = "RED"
	main._run_cds_action(leaving)
	main._run_cds_action(show)
	assert_true(not watch.armed() and not main._air_operations.visible)
	assert_true(CdsMenus.flight_items(wing, side, watch, false).is_empty())
	assert_true(CdsMenus.flight_items(ship, side, watch, false).is_empty())
	wing.faction = side
	main.simulation.unit_manager.units.erase(wing)
	main._run_cds_action(leaving)
	assert_true(not watch.armed(), "an object from an earlier world cannot arm a pause")
	assert_true(CdsMenus.flight_items(lead, side, watch, true).all(func(item: Dictionary) -> bool: return item.get("action", {}).get("kind") != "flight_pause"))
	_close(main)


func test_schedule_focus_returns_to_the_aircraft_that_called_then_respects_the_next_selection() -> void:
	var main := _open("northern_passage.json")
	var a := _own(main, "Seahawk")
	var other := _flight(main, "usn_fighter_f35c", "Navy 74", null, 0.63)
	var watch := main._flight_pause
	assert_true(main.simulation.unit_manager.issue_order(_own(main, "Truxtun"), Order.launch_aircraft()))
	assert_true(watch.arm(a, main.simulation.player_faction))
	main._open_flight_schedule(other)
	var s := main._air_operations.schedule
	assert_eq(s.selected().aircraft, other)
	assert_eq(watch.aircraft, a)
	main._toggle_air_operations()
	a.state_timer_s = 0.5
	SimClock.set_paused(false)
	SimClock.advance(1.0)
	assert_true(SimClock.paused and a.airborne() and not watch.armed())
	main._open_flight_schedule()
	assert_eq(s.selected().aircraft, a)
	s.table.get_root().get_child(0).select(0)
	assert_eq(s.selected().aircraft, other)
	main._toggle_air_operations()
	main._open_flight_schedule()
	assert_eq(s.selected().aircraft, other, "the report only takes focus once")
	_close(main)


func test_air_operations_offers_the_same_off_map_return_as_the_chart_and_honours_the_watch() -> void:
	var main := _open("northern_passage.json")
	var av := main.simulation.aviation_manager
	var jet := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.81)
	jet.position = av.map_center
	main.map.select_units([jet])
	assert_true(main._flight_pause.arm(jet, jet.faction))
	SimClock.set_paused(false)
	main._toggle_air_operations()
	var ui := main._air_operations
	assert_eq(ui._aircraft, jet)
	assert_true(ui._destinations.is_empty() and ui._destination.disabled)
	assert_true(ui._return.is_visible_in_tree() and not ui._return.disabled)
	assert_eq(ui._return.text, "RETURN OFF MAP")
	assert_true(ui._return.tooltip_text.contains("unavailable"))
	ui._return.pressed.emit()
	assert_true(jet.returning and jet.recovery_base == null and not jet.waypoints.is_empty())
	assert_true(ui._receipt.text.contains("off-map base") and not ui._receipt.text.contains("rejected"))
	assert_eq(ui._roster.get_selected().get_text(1), "EXITING")
	assert_eq(ui._roster.get_selected().get_text(3), "OFF MAP")
	assert_eq(ui._return.text, "EXITING")
	assert_true(ui._return.disabled)
	assert_true(not main._flight_pause.armed() and ui._clock_hint.text.contains("Resume from"))
	main._toggle_air_operations()
	assert_true(SimClock.paused, "closing F3 must preserve the pause on the actual RTB report")
	assert_true(main._flight_pause.arm(jet, jet.faction))
	jet.position = av.map_center + Vector2(av.map_extent_nm * 0.5 + AviationManager.OFF_MAP_MARGIN_NM + 1, 0)
	SimClock.set_paused(false)
	SimClock.advance(1.0)
	assert_true(jet.departed and not jet.alive and not main._flight_pause.armed() and SimClock.paused)
	_close(main)


func test_no_off_map_order_without_a_chart_and_no_extra_pause_without_a_watch() -> void:
	var main := _open("northern_passage.json")
	var av := main.simulation.aviation_manager
	var jet := _flight(main, "usn_fighter_f35c", "Navy 70", null, 0.81)
	jet.position = av.map_center
	var extent := av.map_extent_nm
	av.map_extent_nm = 0.0
	main.map.select_units([jet])
	SimClock.set_paused(false)
	main._toggle_air_operations()
	var ui := main._air_operations
	assert_true(ui._return.disabled and ui._return.text != "RETURN OFF MAP")
	av.map_extent_nm = extent
	ui.refresh()
	assert_true(not ui._return.disabled)
	ui._return.pressed.emit()
	assert_true(jet.returning and ui._clock_hint.text.contains("Close resumes"))
	main._toggle_air_operations()
	assert_true(not SimClock.paused)
	_close(main)


func test_an_unbased_flight_can_divert_after_starting_its_off_map_return() -> void:
	var main := _open("carrier_qualification.json")
	var station := _own(main, "Bodo")
	var jet := _flight(main, "usaf_fighter_f35a", "Lightning 70", null, 0.81)
	station.components.flight_deck = 0.2
	main.map.select_units([jet])
	main._toggle_air_operations()
	var ui := main._air_operations
	assert_eq(ui._return.text, "RETURN OFF MAP")
	ui._return.pressed.emit()
	assert_true(jet.returning and jet.recovery_base == null)
	main._toggle_air_operations()
	assert_true(main._flight_pause.arm(jet, jet.faction))
	assert_eq(main._flight_pause.event, FlightPause.EXIT)
	station.components.flight_deck = 1.0
	SimClock.advance(1.0)
	assert_true(jet.returning and jet.recovery_base == station)
	main._toggle_air_operations()
	assert_true(not main._flight_pause.armed(), "diversion clears the obsolete watch on leaving the chart")
	assert_eq(ui._return.text, "RETURN & LAND")
	assert_true(not ui._return.disabled)
	assert_eq(ui._roster.get_selected().get_text(3), station.callsign)
	assert_eq(FlightPause.action_for(jet, jet.faction), FlightPause.LANDING)
	_close(main)


func test_final_approach_readouts_change_to_the_deck_cycle_only_at_the_ship() -> void:
	var main := _open("carrier_qualification.json")
	var a := _own(main, "Lightning 51")
	var host := _own(main, "USS America")
	a.flight_state = Unit.FlightState.RECOVERING
	a.recovery_base = host
	a.state_timer_s = 7.25
	a.fuel_s = a.spec.endurance_s * 0.988
	a.speed_kn = 250.0
	a.altitude_m = 30.0
	a.position = host.position + Vector2(0.09, 0.0)
	var rows := DataDisplay.rows_text(DataDisplay.unit_rows(a))
	assert_true(rows.contains("250 KTS") and rows.contains("ALTITUDE"), rows)
	a.position = host.position + Vector2(0.067, 0.0)
	rows = DataDisplay.rows_text(DataDisplay.unit_rows(a))
	assert_true(rows.contains("Deck cycle 00:08") and rows.contains("%FUEL: 99"), rows)
	assert_eq(WorldPresentation.own_entry(a).sublabel, "Deck cycle 00:08")
	assert_true(not rows.contains("250 KTS") and not rows.contains("ALTITUDE"))
	var group := DataDisplay.rows_text(DataDisplay.group_rows([host, a]))
	assert_true(group.contains("Deck cycle 00:08") and not group.contains("250 KTS"), group)
	var hover := "\n".join(TacticalMap.own_hover_lines(a, SimClock.sim_time))
	assert_true(hover.contains("Deck cycle 00:08") and hover.contains("FUEL") and not hover.contains("250.0 kn"), hover)
	main.unit_panel.set_units([host, a])
	main.unit_panel._refresh()
	assert_true(main.unit_panel._body.text.contains("Deck cycle 00:08"))
	main.unit_panel.set_units([a])
	main.unit_panel._refresh()
	var body := main.unit_panel._body.text
	assert_true(body.contains("Deck cycle 00:08") and body.contains(host.callsign))
	assert_true(not body.contains("250.0 kn") and not body.contains("30 m   ordered"))
	var board := main._air_operations
	board.open_for([a])
	board._aircraft = a
	board._refresh_recovery()
	var detail := board._aircraft_detail.text
	assert_true(detail.contains("Deck cycle 00:08") and not detail.contains("250 kn"), detail)
	assert_true(detail.contains("Fuel 99%"), detail)
	board._refresh_roster()
	var flight := board._roster.get_selected()
	assert_true(flight != null)
	if flight != null:
		assert_eq(flight.get_text(2), "99%")
		assert_eq(flight.get_text(4), "00:08")
	assert_true(board._return.disabled and board._destination.disabled)
	assert_eq(a.speed_kn, 250.0, "a readout never changes flight or fuel calculations")
	host.fire = AviationManager.DECK_FIRE_LIMIT + 0.1
	assert_true(DataDisplay.rows_text(DataDisplay.unit_rows(a)).contains("HOLD"))
	assert_eq(WorldPresentation.own_entry(a).sublabel, "Deck cycle HOLD")
	host.fire = 0.0
	a.state_timer_s = 0.0
	assert_true(DataDisplay.rows_text(DataDisplay.unit_rows(a)).contains("CLOSING"))
	a.recovery_base = null
	assert_true(DataDisplay.rows_text(DataDisplay.unit_rows(a)).contains("250 KTS"))
	_close(main)


func test_final_approach_label_follows_the_runway_and_releases_on_a_go_around() -> void:
	var main := _open("carrier_qualification.json")
	var a := _own(main, "Viper")
	a.flight_state = Unit.FlightState.RECOVERING
	a.recovery_base = a.home
	a.position = a.home.position
	a.speed_kn = 185.0
	a.state_timer_s = 3.0
	assert_true(DataDisplay.rows_text(DataDisplay.unit_rows(a)).contains("Runway cycle 00:03"))
	a.flight_state = Unit.FlightState.AIRBORNE
	var rows := DataDisplay.rows_text(DataDisplay.unit_rows(a))
	assert_true(rows.contains("185 KTS") and not rows.contains("Runway cycle"), rows)
	assert_true(WorldPresentation.own_entry(a).sublabel.contains("185 kn"))
	_close(main)
