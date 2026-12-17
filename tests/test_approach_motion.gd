extends "res://tests/command_case.gd"
## Use the real one-second deck cycle and eight display frames per second.
## A render-only fraction must survive the three intervening quarter ticks.


func _advance_frame(main: Main) -> void:
	SimClock._advance_frame(0.125)
	main._world_view._process(0.125)


func _depart(base: String, callsign: String) -> void:
	var main := _open("carrier_qualification.json")
	_window(main)
	var host := _own(main, base)
	var a := _own(main, callsign)
	var view := main._world_view
	main.map.select_units([host])
	assert_true(main.simulation.unit_manager.issue_order(host, Order.launch_aircraft(a.callsign)))
	SimClock.advance(ceilf(a.state_timer_s) - 3.0)
	SimClock.set_speed_index(0)
	SimClock.set_paused(false)
	view._process(0.01)
	var deck := view._scene._flight_deck
	assert_true(deck.parked.has(a))
	var plane: Node3D = deck.parked[a].node
	var xs: Array[float] = [plane.position.x]
	for i in 15:
		_advance_frame(main)
		xs.append(plane.position.x)
	var monotone := true
	for i in range(1, xs.size()):
		monotone = monotone and xs[i] > xs[i-1]
	assert_true(monotone, "%s launch positions %s" % [callsign, xs])
	assert_near(a.state_timer_s, 2.0, 0.0001, "the actual countdown still advances in whole seconds")
	SimClock.set_paused(true)
	view._process(0.01)
	var paused := plane.transform
	view._process(0.19)
	assert_eq(plane.transform, paused)
	assert_true(a.flight_state == Unit.FlightState.LAUNCHING)
	_close(main)


func test_carrier_and_runway_takeoffs_progress_through_the_whole_deck_cycle() -> void:
	_depart("Charles de Gaulle", "Marine 11")
	_depart("Bodo", "Viper 71")


func test_a_seahawk_descends_between_deck_cycles_without_changing_its_reported_altitude() -> void:
	var main := _open("carrier_qualification.json")
	_window(main)
	var ship := _own(main, "USS America")
	var a := _own(main, "Seahawk 61")
	var view := main._world_view
	var manager := main.simulation.unit_manager
	assert_true(manager.issue_order(ship, Order.launch_aircraft(a.callsign)))
	SimClock.advance(ceilf(a.state_timer_s) + 6.0)
	assert_true(manager.issue_order(a, Order.return_to_base()))
	for i in 300:
		if a.flight_state == Unit.FlightState.RECOVERING and a.state_timer_s <= 0.0 and a.altitude_m < AviationManager.FINAL_APPROACH_ALTITUDE_M:
			break
		SimClock.advance(1.0)
	assert_true(a.flight_state == Unit.FlightState.RECOVERING and a.altitude_m > 10.0)
	view.follow_aircraft(a)
	main.map.select_units([a])
	SimClock.set_speed_index(0)
	SimClock.set_paused(false)
	view._process(0.01)
	var deck := view._scene._flight_deck
	var body: Node3D = view._scene._records["u:%d" % a.id].root
	var alt := a.altitude_m
	var pos := a.position
	var fuel := a.fuel_s
	var heights: Array[float] = [(deck.transform.affine_inverse() * body.position).y * deck.scale.y]
	for i in 8:
		_advance_frame(main)
		heights.append((deck.transform.affine_inverse() * body.position).y * deck.scale.y)
		if i < 7:
			assert_eq(a.altitude_m, alt)
			assert_eq(a.position, pos)
			assert_eq(a.fuel_s, fuel)
	var smooth := true
	for i in range(1, heights.size()):
		var drop: float = heights[i-1] - heights[i]
		smooth = smooth and drop > 0.5 and drop < 1.5
	assert_true(smooth, "height over the moving deck %s" % [heights])
	assert_near(a.altitude_m, alt - a.spec.altitude_rate_m_s, 0.01)
	_close(main)


func test_no_advance_to_an_unseen_closed_or_foreign_landing_site() -> void:
	var main := _open("carrier_qualification.json")
	var ship := _own(main, "USS America")
	var a := _own(main, "Seahawk 61")
	a.flight_state = Unit.FlightState.RECOVERING
	a.recovery_base = ship
	a.position = ship.position + Vector2(0.5, 0.0)
	a.state_timer_s = 10.0
	a.altitude_m = 80.0
	var before := Vector3(a.position.x, a.position.y, a.altitude_m)
	assert_eq(WorldScene.AircraftPose.approach(a, {}, 0.75), before)
	var entry := WorldPresentation.own_entry(ship)
	var records := {entry.key: {"entry": entry}}
	var preview := WorldScene.AircraftPose.approach(a, records, 0.75)
	assert_true(preview.x < before.x and preview.z < before.z)
	ship.fire = AviationManager.DECK_FIRE_LIMIT + 0.01
	assert_eq(WorldScene.AircraftPose.approach(a, records, 0.75), before)
	ship.fire = 0.0
	entry.kind = "visual"
	assert_eq(WorldScene.AircraftPose.approach(a, records, 0.75), before)
	entry.kind = "own"
	a.faction = "RED"
	assert_eq(WorldScene.AircraftPose.approach(a, records, 0.75), before)
	a.faction = ship.faction
	a.recovery_base = null
	_close(main)


func test_a_closed_catapult_never_runs_forward_on_a_frozen_countdown() -> void:
	var main := _open("carrier_qualification.json")
	_window(main)
	var ship := _own(main, "Charles de Gaulle")
	var a := _own(main, "Marine 11")
	main.map.select_units([ship])
	assert_true(main.simulation.unit_manager.issue_order(ship, Order.launch_aircraft(a.callsign)))
	SimClock.advance(ceilf(a.state_timer_s) - 2.0)
	var time := a.state_timer_s
	ship.components.flight_deck = 0.1
	SimClock.set_speed_index(0)
	SimClock.set_paused(false)
	main._world_view._process(0.01)
	var deck := main._world_view._scene._flight_deck
	var fixed: Vector3 = deck.parked[a].node.position
	for i in 10:
		_advance_frame(main)
		var at: Vector3 = deck.parked[a].node.position
		assert_eq(at.x, fixed.x, "no motion down the launch lane")
		assert_eq(at.z, fixed.z)
		assert_near(at.y, fixed.y, 0.000001, "wheel contact on a rolling deck")
		assert_eq(a.state_timer_s, time)
	ship.components.flight_deck = 1.0
	_advance_frame(main)
	assert_true(deck.parked[a].node.position.x > fixed.x)
	_close(main)


func test_harrier_pair_uses_separate_stations_over_the_last_deck_cycle() -> void:
	var main := _open("carrier_qualification.json")
	_window(main)
	var ship := _own(main, "USS America")
	var a := _own(main, "Harrier 101")
	var b := _own(main, "Harrier 102")
	var view := main._world_view
	var manager := main.simulation.unit_manager
	main.map.select_units([ship])
	for flight: Unit in [a, b]:
		assert_true(flight.home == ship and flight.spec.id == "usmc_fighter_av8b")
		assert_true(manager.issue_order(ship, Order.launch_aircraft(flight.callsign)))
	SimClock.advance(ceilf(maxf(a.state_timer_s, b.state_timer_s)) + 6.0)
	for flight: Unit in [a, b]:
		assert_true(flight.airborne())
		assert_true(manager.issue_order(flight, Order.return_to_base()))
	for i in 240:
		if a.flight_state == Unit.FlightState.RECOVERING and a.state_timer_s <= 4.0:
			break
		SimClock.advance(1.0)
	assert_eq(a.flight_state, Unit.FlightState.RECOVERING)
	assert_eq(b.flight_state, Unit.FlightState.RECOVERING)
	view.follow_aircraft(a)
	SimClock.set_speed_index(0)
	SimClock.set_paused(false)
	view._process(.01)
	var deck := view._scene._flight_deck
	var first: Node3D = view._scene._records["u:%d" % a.id].root
	var second: Node3D = view._scene._records["u:%d" % b.id].root
	var previous := deck.transform.affine_inverse() * first.position
	var countdown := a.state_timer_s
	for i in 8:
		_advance_frame(main)
		assert_true(first.position.distance_to(second.position) > 22.0)
		var next := deck.transform.affine_inverse() * first.position
		assert_near(next.x, previous.x, .001)
		assert_near(next.z, previous.z, .001)
		assert_true(next.y < previous.y, "descends throughout each simulated second")
		previous = next
		assert_eq(a.state_timer_s, countdown if i < 7 else countdown - 1.0)
	SimClock.advance(12.0)
	for flight: Unit in [a, b]:
		assert_eq(flight.flight_state, Unit.FlightState.TURNAROUND)
		assert_eq(flight.home, ship)
	_close(main)
