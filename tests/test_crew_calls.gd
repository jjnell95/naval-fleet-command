extends "res://tests/command_case.gd"
## Exercise player commands and live reports through the real radio router.
## The accelerated test clock leaves a clear channel between transmissions.

var _time := 100.0
var _heard: Array[String] = []


func _listen(main: Main) -> void:
	_heard.clear()
	main.voice.muted = func() -> bool: return false
	main.voice.compression = func() -> float: return 1.0
	main.voice.clock = func() -> float: return _time
	main.voice.sink = func(line: Dictionary) -> void:
		_heard.append(line.event)
		_time += CrewVoice.ROUTINE_GAP_S + 1.0
	main.voice.set_enabled(true, false)


func test_ship_and_flight_use_different_readbacks_from_orders_through_landing() -> void:
	var main := _open("northern_passage.json")
	var ship := _own(main, "Truxtun")
	var a := _own(main, "Seahawk")
	_listen(main)
	main.map.select_units([ship])
	main._apply_order_to_selection(Order.set_course(85))
	main._apply_order_to_selection(Order.set_speed(14))
	main._apply_order_to_selection(Order.launch_aircraft())
	assert_eq(_heard, ["course_ack", "speed_ack", "launch_ack"])
	assert_eq(a.flight_state, Unit.FlightState.LAUNCHING)
	a.state_timer_s = 0.5
	SimClock.advance(1.0)
	assert_true(a.airborne())
	assert_eq(_heard.count("airborne"), 1)
	assert_eq(Main._ack_event(Order.patrol_box(Vector2.ZERO, Vector2(8, 9))), "patrol_ack")
	main.map.select_units([a])
	main._return_selected_aircraft()
	assert_eq(a.recovery_base, ship)
	assert_true(not _heard.is_empty() and _heard.back() == "aircraft_rtb")
	assert_true(main.radio.latest_text.contains(ship.callsign))
	for i in 360:
		if a.flight_state == Unit.FlightState.TURNAROUND:
			break
		SimClock.advance(1.0)
	assert_eq(a.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(_heard.count("aircraft_aboard"), 1)
	assert_true(not _heard.has("aircraft_landed"))
	_close(main)


func test_radio_uses_the_selected_field_not_the_original_ship_and_ignores_foreign_traffic() -> void:
	var main := _open("carrier_qualification.json")
	var deck := _own(main, "Charles de Gaulle")
	var field := _own(main, "Bodo")
	var a := deck.stowed_aircraft()[0]
	var av := main.simulation.aviation_manager
	_listen(main)
	assert_true(main.simulation.unit_manager.issue_order(deck, Order.launch_aircraft(a.callsign)))
	a.state_timer_s = 0.5
	SimClock.advance(1.0)
	assert_true(a.airborne())
	main._issue_air_order(a, Order.return_to_base(field))
	assert_true(a.home == deck and a.recovery_base == field)
	assert_true(not _heard.is_empty() and _heard.back() == "field_rtb")
	assert_eq(Main._return_call(null), "field_rtb")
	var tanker := Unit.new()
	tanker.spec = DataDB.platform("usn_uav_mq25")
	tanker.faction = a.faction
	tanker.callsign = "Navy 72"
	_heard.clear()
	av.aircraft_recovered.emit(a, field)
	av.aircraft_tanking.emit(a, tanker)
	av.people_picked_up.emit(a, deck, 2)
	av.cargo_delivered.emit(a, field, 1)
	assert_eq(_heard, ["aircraft_landed", "joining_tanker", "rescue_pickup", "cargo_delivered"])
	a.faction = "RED"
	_heard.clear()
	av.aircraft_launched.emit(a, deck)
	av.aircraft_bingo.emit(a)
	av.aircraft_tanking.emit(a, tanker)
	av.people_picked_up.emit(a, deck, 2)
	av.cargo_delivered.emit(a, field, 1)
	av.aircraft_recovered.emit(a, field)
	assert_true(_heard.is_empty())
	_close(main)


func test_only_dispatched_orders_are_spoken_once_and_loading_does_not_repeat_them() -> void:
	var main := _open("lifeline_01_marianas.json")
	_listen(main)
	var mm := main.simulation.mission_manager
	mm.apply_update({}, 31.0)
	assert_true(_heard.is_empty())
	SimClock.set_speed_index(3)
	main.simulation.director.tick(401.0)
	assert_eq(SimClock.speed_index, 0)
	assert_eq(_heard.count("new_orders"), 1)
	mm.objectives_changed.emit()
	assert_eq(_heard.count("new_orders"), 1)
	assert_eq(main.save_engagement("dispatch", "manual", "Orders"), "")
	_heard.clear()
	assert_eq(main.load_engagement(SaveGame.slot_path("dispatch")), "")
	assert_true(not _heard.has("new_orders"))
	_close(main)
