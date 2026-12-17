extends "res://tests/command_case.gd"
## The shortcut quotes a particular crew and never commits a different one.

const SCENARIO := "lifeline_03_squall.json"


func _options(main: Main, ship: Unit) -> Array:
	return CdsMenus.rescue_items(ship, main.simulation.player_faction, main.simulation.air_mission_manager)


func test_quickest_pickup_uses_the_order_path_and_keeps_the_group_and_clock() -> void:
	var main := _open(SCENARIO)
	var ship := _own(main, "Pecos")
	var group: Array[Unit] = [ship, _own(main, "Mercy")]
	main.map.select_units(group)
	var sim := main.simulation
	var options := RescueFlight.options(ship, "BLUE", sim.air_mission_manager)
	assert_true(options.flights.size() > 5)
	var earlier := 0.0
	for flight: RescueFlight in options.flights:
		assert_true(flight.eta_s >= earlier)
		earlier = flight.eta_s
		var a := flight.aircraft
		var plan := RescueFlight.plan(a.home, a.spec.id, ship, sim.air_mission_manager)
		assert_eq(flight.aircraft, plan.aircraft)
		assert_eq(flight.party, plan.party)
		assert_eq(flight.eta_s, plan.eta_s)
	var list := _options(main, ship)
	assert_eq(list[0].action.flight, options.flights[0].aircraft)
	assert_true(list[1].children.size() <= 6)
	var before := sim.mission_manager.orders_given
	SimClock.set_paused(false)
	main._on_map_context(Vector2(80, 60), {"kind": "own_unit", "unit": ship})
	var menus := main._cds_menus
	var menu := menus._root
	var choice: Dictionary = menus._actions[menu.get_instance_id()][0]
	assert_eq(choice.kind, "rescue_now")
	assert_eq(choice.flight, list[0].action.flight)
	assert_eq(sim.mission_manager.orders_given, before)
	assert_eq(RescueFlight.available(ship, sim.unit_manager.units), ship.awaiting_rescue)
	menu.id_pressed.emit(0)
	assert_eq(choice.flight.rescue_ship, ship)
	assert_eq(choice.flight.rescue_party, choice.party)
	assert_eq(sim.mission_manager.orders_given, before + 1)
	assert_eq(main.map.selected, group)
	assert_true(not main._air_operations.visible and not SimClock.paused)
	main._run_cds_action(choice)
	assert_eq(sim.mission_manager.orders_given, before + 1, "a late second click cannot launch another crew")
	_close(main)


func test_f3_opens_the_right_pickup_and_chosen_aircraft_without_dispatching() -> void:
	var main := _open(SCENARIO)
	var ship := _own(main, "Pecos")
	var items := _options(main, ship)
	var plan: Dictionary = items[1].children.back().action
	assert_eq(plan.kind, "plan_rescue")
	plan.base.rescue_from = "USNS Alan Shepard"
	var previous := main.map.selected.duplicate()
	var before := main.simulation.mission_manager.orders_given
	SimClock.set_paused(false)
	main._run_cds_action(plan)
	var board := main._air_operations
	assert_true(board.visible and board._rescuing and not board._launch.disabled and SimClock.paused)
	assert_eq(board._airlift_destination, ship)
	assert_eq(board._base, plan.base)
	assert_eq(board._airlift_aircraft, plan.flight)
	assert_eq(board._type_ids[board._type_picker.selected], plan.flight.spec.id)
	assert_eq(board._rescue_picker.get_item_text(board._rescue_picker.selected), ship.callsign)
	main._close_air_operations()
	assert_eq(main.map.selected, previous)
	assert_true(not SimClock.paused and plan.flight.ready_to_launch())
	assert_eq(main.simulation.mission_manager.orders_given, before)
	_close(main)


func test_changed_party_wrong_side_unavailable_or_finished_rescues_give_no_order() -> void:
	var main := _open(SCENARIO)
	var ship := _own(main, "Pecos")
	var sim := main.simulation
	var choice: Dictionary = _options(main, ship)[0].action
	var before := sim.mission_manager.orders_given
	ship.awaiting_rescue = 1
	main._run_cds_action(choice)
	assert_true(choice.flight.ready_to_launch())
	assert_eq(_options(main, ship)[0].action.party, 1)
	ship.faction = "RED"
	assert_true(_options(main, ship).is_empty())
	main._run_cds_action(choice)
	ship.faction = "BLUE"
	ship.awaiting_rescue = choice.party
	for a: Unit in sim.unit_manager.units:
		if a.is_aircraft() and a.spec.rescue_seats > 0:
			a.flight_state = Unit.FlightState.TURNAROUND
	var blocked := _options(main, ship)
	assert_true(blocked[0].disabled and not blocked[0].tooltip.is_empty())
	main._run_cds_action(choice)
	choice.flight.flight_state = Unit.FlightState.STOWED
	sim.mission_manager.result = MissionManager.Result.VICTORY
	main._run_cds_action(choice)
	assert_eq(sim.mission_manager.orders_given, before)
	assert_true(choice.flight.ready_to_launch())
	_close(main)


func test_a_thousand_hulls_quote_each_deck_once_per_type_and_keep_the_menu_short() -> void:
	var vessel := {"platform": "usns_tao_kaiser", "callsign": "Oil", "faction": "BLUE",
		"position_nm": [0, 0], "awaiting_rescue": 4, "air_wing": []}
	var sc := {"units": [vessel]}
	for i in 999:
		sc.units.append({"platform": "usn_lha_america", "faction": "BLUE", "callsign": "Deck %03d" % i,
			"position_nm": [1 + i % 37, 1 + floori(i / 37.0)],
			"air_wing": [{"platform": "usn_mh53e", "count": 2, "callsign": "Crew %03d" % i}]})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var ship: Unit = um.units[0]
	var missions := AirMissionManager.new()
	missions.unit_manager = um
	missions.aviation_manager = AviationManager.new()
	missions.aviation_manager.unit_manager = um
	assert_eq(um.units.size(), 2998)
	var options := RescueFlight.options(ship, "BLUE", missions)
	assert_eq(options.flights.size(), 999)
	var items := CdsMenus.rescue_items(ship, "BLUE", missions)
	for i in range(1, 5):
		assert_eq(items[1].children[i-1].action.flight, options.flights[i].aircraft, "shortlist agrees with the full ranking")
	assert_eq(items[0].action.base.callsign, "Deck 000")
	assert_eq(items[0].action.flight.callsign, "Crew 000 1")
	assert_eq(items[1].children.size(), 6, "four other flights, a separator and F3")
	assert_eq(items[1].children.back().action.kind, "plan_rescue")
	assert_eq(RescueFlight.available(ship, um.units), 4)
	missions.aviation_manager.free()
	missions.free()
	um.clear()
	um.free()
