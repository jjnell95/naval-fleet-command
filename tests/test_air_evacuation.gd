extends TestCase
## A manifest follows its departure field across the launch queue, a
## save and an alternate landing. Cargo and sea rescue remain independent.

var sim: Simulation
var origin: Unit
var dest: Unit
var plane: Unit
var alternate: Unit


func _doc(count := 35, type := "usaf_c17a") -> Dictionary:
	return {"id": "evacuation", "name": "Twilight shuttle", "player_faction": "BLUE",
		"map": {"extent_nm": 150, "center_nm": [0, 0], "open_water": true},
		"units": [
			{"platform": "shore_air_station", "callsign": "West", "faction": "BLUE", "position_nm": [-8, 0],
				"heading_deg": 90, "evacuate_to": "East", "awaiting_evacuation": count, "air_wing": [
					{"platform": type, "count": 2, "callsign": "Lift"},
					{"platform": "usaf_kc46a", "count": 1, "callsign": "Fuel"}]},
			{"platform": "shore_air_station", "callsign": "East", "faction": "BLUE", "position_nm": [8, 0], "air_wing": []},
			{"platform": "shore_air_station", "callsign": "North", "faction": "BLUE", "position_nm": [0, 10], "air_wing": []}],
		"objectives": {"victory": [
			{"id": "safe", "type": "people_evacuated", "count": count, "callsigns": ["West"]},
			{"id": "watch", "type": "time_elapsed", "seconds": 36000}]}}


func _find() -> void:
	for u in sim.unit_manager.units:
		match u.callsign:
			"West": origin = u
			"East": dest = u
			"North": alternate = u
			"Lift 1": plane = u


func _start(doc: Dictionary, computer := false) -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://work/evacuation_test.json", doc))
	_find()


func _finish() -> void:
	sim.unit_manager.clear()
	sim.free()
	sim = null
	origin = null
	dest = null
	alternate = null
	plane = null


func _order() -> bool:
	return sim.unit_manager.issue_order(origin, Order.evacuate(plane.spec.id, dest))


func _goal() -> MissionObjective:
	return sim.mission_manager.victory_objectives[0]


func test_two_flights_share_the_last_seats_and_resume_from_both_sides_of_boarding() -> void:
	_start(_doc())
	var quote := Airlift.evacuation(origin, plane.spec.id, dest, sim.air_mission_manager)
	assert_eq(quote.reason, "")
	assert_eq(quote.passengers_booked, 32)
	assert_eq(Airlift.waiting(origin), 35)
	assert_true(dest.inbound_aircraft.is_empty())
	assert_true(_order())
	assert_eq(plane.evacuation_party, 32)
	assert_eq(plane.people_aboard, 0)
	assert_eq(origin.awaiting_evacuation, 35)
	assert_eq(Airlift.waiting(origin), 3)
	var booked := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(booked), "")
	assert_true(_order())
	assert_eq(dest.inbound_aircraft.size(), 2)
	assert_eq(dest.inbound_aircraft.back().evacuation_party, 3)
	assert_true(not _order())
	assert_eq(Airlift.waiting(origin), 0)
	SimClock.advance(750)
	assert_true(_goal().complete)
	assert_eq(origin.people_evacuated, 35)
	assert_eq(origin.awaiting_evacuation, 0)
	assert_eq(origin.people_rescued, 0)
	assert_eq(dest.cargo_received, 0)
	assert_eq(plane.airlift_cargo, 4)
	assert_eq(plane.evacuation_party, 0)
	assert_eq(plane.people_aboard, 0)
	assert_eq(sim.restore_snapshot(booked), "")
	_find()
	assert_eq(Airlift.waiting(origin), 3)
	assert_eq(dest.inbound_aircraft, [plane])
	SimClock.advance(160)
	assert_eq(origin.awaiting_evacuation, 3)
	assert_eq(plane.people_aboard, 32)
	assert_eq(origin.people_evacuated, 0)
	assert_eq(_goal().progress(sim.unit_manager, 0), "0 / 35 evacuated")
	var airborne := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(airborne), "")
	SimClock.advance(520)
	assert_eq(_goal().progress(sim.unit_manager, 0), "32 / 35 evacuated")
	var remaining := plane.state_timer_s
	assert_eq(sim.restore_snapshot(airborne), "")
	_find()
	assert_eq(plane.people_aboard, 32)
	SimClock.advance(520)
	assert_eq(plane.home, dest)
	assert_eq(plane.state_timer_s, remaining)
	assert_eq(origin.people_evacuated, 32)
	assert_true(not _goal().complete)
	assert_eq(plane.airlift_cargo, 4)
	assert_eq(dest.cargo_received, 0)
	_finish()


func test_turning_back_returns_everyone_to_the_queue_and_an_alternate_field_counts_once() -> void:
	for turn_back in [true, false]:
		_start(_doc(9))
		assert_true(_order())
		SimClock.advance(160)
		assert_eq(plane.people_aboard, 9)
		var arrival := origin if turn_back else alternate
		assert_true(sim.unit_manager.issue_order(plane, Order.return_to_base(arrival)))
		assert_true(dest.inbound_aircraft.is_empty())
		SimClock.advance(570)
		assert_eq(plane.home, arrival)
		assert_eq(origin.awaiting_evacuation, 9 if turn_back else 0)
		assert_eq(origin.people_evacuated, 0 if turn_back else 9)
		assert_eq(_goal().complete, not turn_back)
		assert_eq(origin.cargo_received + dest.cargo_received + alternate.cargo_received, 0)
		assert_eq(plane.people_aboard, 0)
		_finish()


func test_flying_cargo_does_not_move_people_and_an_empty_transport_can_evacuate() -> void:
	_start(_doc(11))
	plane.airlift_cargo = 0
	assert_true(sim.unit_manager.issue_order(origin, Order.airlift(plane.spec.id, dest)))
	assert_eq(Airlift.waiting(origin), 11)
	SimClock.advance(720)
	assert_eq(dest.cargo_received, 4)
	assert_eq(origin.people_evacuated, 0)
	assert_eq(origin.awaiting_evacuation, 11)
	assert_true(_order())
	assert_eq(plane.evacuation_party, 11)
	SimClock.advance(720)
	assert_eq(origin.people_evacuated, 11)
	assert_eq(dest.cargo_received, 4)
	assert_eq(dest.service_crates, 4)
	assert_true(_goal().complete)
	_finish()


func test_rejecting_an_invalid_booking_does_not_consume_seats_or_destination_space() -> void:
	_start(_doc(8))
	var field := dest.spec
	for bad: Unit in [origin, null, Unit.new()]:
		assert_true(not sim.unit_manager.issue_order(origin, Order.evacuate(plane.spec.id, bad)))
	assert_true(not sim.unit_manager.issue_order(origin, Order.evacuate("usaf_kc46a", dest)))
	dest.faction = "RED"
	assert_true(not _order())
	dest.faction = "BLUE"
	dest.spec = DataDB.platform("usn_lhd_wasp")
	assert_true(not _order())
	dest.spec = field
	dest.fire = 0.6
	assert_true(not _order())
	dest.fire = 0.
	dest.position = Vector2(8000, 0)
	assert_true(not _order())
	dest.position = Vector2(8, 0)
	assert_true(dest.inbound_aircraft.is_empty())
	assert_eq(Airlift.waiting(origin), 8)
	assert_true(plane.ready_to_launch())
	assert_true(_order())
	assert_eq(Airlift.waiting(origin), 0)
	assert_true(not _order())
	plane.alive = false
	assert_eq(Airlift.waiting(origin), 8)
	assert_true(_order())
	_finish()


func test_passenger_task_validates_and_follows_the_departure_field_on_rename() -> void:
	var sc := _doc()
	assert_eq(ScenarioLoader.refusal(sc), "")
	var doc := sc.duplicate(true)
	for count: Variant in [-1, 1.5, INF, "10", false, RescueFlight.MAX_WAITING + 1]:
		doc.units[0].awaiting_evacuation = count
		assert_true(ScenarioLoader.refusal(doc).contains("awaiting evacuation"))
	doc = sc.duplicate(true)
	doc.units[0].platform = "usn_lhd_wasp"
	assert_true(ScenarioLoader.refusal(doc).contains("airfield"))
	doc = sc.duplicate(true)
	doc.units[0].evacuate_to = 2
	assert_true(ScenarioLoader.refusal(doc).contains("evacuate_to"))
	doc.units[0].evacuate_to = "West"
	assert_true(ScenarioWorkshop.validate(doc).contains("evacuation destination"))
	doc.units[0].evacuate_to = "East"
	doc.objectives.victory[0].count = 36
	assert_true(ScenarioWorkshop.validate(doc).contains("Only 35"))
	doc.objectives.victory[0].count = 2.5
	assert_true(ScenarioLoader.refusal(doc).contains("whole number"))
	assert_eq(ScenarioWorkshop.rename_unit(sc, sc.units[0], "Departure"), "")
	assert_eq(ScenarioWorkshop.rename_unit(sc, sc.units[1], "Arrival"), "")
	assert_eq(sc.units[0].evacuate_to, "Arrival")
	assert_eq(sc.objectives.victory[0].callsigns, ["Departure"])
	assert_eq(ScenarioWorkshop.validate(sc), "")


func test_the_computer_uses_only_an_authored_evacuation_route() -> void:
	for assigned in [true, false]:
		var doc := _doc(33)
		if not assigned:
			doc.units[0].erase("evacuate_to")
		_start(doc, true)
		SimClock.advance(850)
		assert_eq(origin.people_evacuated, 33 if assigned else 0)
		assert_eq(origin.awaiting_evacuation, 0 if assigned else 33)
		assert_eq(dest.embarked.size(), 2 if assigned else 0)
		assert_eq(dest.cargo_received, 0)
		assert_eq(plane.ready_to_launch(), not assigned)
		_finish()


func test_the_editor_offers_only_airfields_and_undoes_a_manifest_change() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var doc := _doc()
	doc.units.append({"platform": "usn_lhd_wasp", "faction": "BLUE", "position_nm": [1, 0], "callsign": "Pier"})
	doc.objectives.victory.remove_at(0)
	assert_true(editor.load_dict(doc))
	editor.select_unit(0)
	assert_true(editor._evacuation_count.get_parent().visible)
	editor._evacuation_count.value = 27
	assert_eq(editor.scenario.units[0].awaiting_evacuation, 27)
	editor.undo()
	assert_eq(editor._evacuation_count.value, 35.0)
	editor.redo()
	editor.select_unit(3)
	assert_true(not editor._evacuation_count.get_parent().visible)
	editor._objective_kind.select(ScenarioEditor.OBJECTIVE_TYPES.find("people_evacuated"))
	editor._apply_objective()
	assert_eq(editor._scope.item_count, 4)
	editor._scope.item_selected.emit(1)
	editor._objective_count.value = 27
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(saved.units[0].awaiting_evacuation, 27)
	var task: Dictionary = saved.objectives.victory[0]
	assert_eq(task.callsigns, ["West"])
	assert_eq(task.type, "people_evacuated")
	assert_eq(task.text, "Evacuate 27 people by air")
	assert_eq(ScenarioWorkshop.validate(saved), "")
	editor.free()


func test_computer_dispatches_do_not_count_as_player_orders_or_leave_people_behind() -> void:
	for count in [0, 35, 10]:
		var doc := _doc(count)
		if count == 0:
			doc.units[0].erase("evacuate_to")
			doc.objectives.victory.pop_front()
		doc.units[0].airlift_to = "North"
		_start(doc, true)
		SimClock.advance(860)
		assert_eq(origin.people_evacuated, count)
		assert_eq(alternate.cargo_received, 8 if count == 0 else 4 if count <= 32 else 0)
		assert_eq(sim.mission_manager.orders_given, 0)
		_finish()


func test_only_flights_after_a_task_opens_count_toward_its_target() -> void:
	_start(_doc())
	assert_true(_order())
	SimClock.advance(820)
	var task := MissionObjective.from_dict({"type": "people_evacuated", "count": 3, "faction": "BLUE"})
	task.note_unlocked(sim.unit_manager)
	assert_true(not task.evaluate(sim.unit_manager, SimClock.sim_time))
	assert_eq(task.progress(sim.unit_manager, SimClock.sim_time), "0 / 3 evacuated")
	assert_true(_order())
	SimClock.advance(850)
	assert_eq(origin.people_evacuated, 35)
	assert_true(task.evaluate(sim.unit_manager, SimClock.sim_time))
	assert_eq(task.progress(sim.unit_manager, SimClock.sim_time), "done")
	_finish()


func test_every_evacuation_transport_can_fly_with_an_empty_hold() -> void:
	var seats := {"usaf_c5m": 40, "usaf_c17a": 32, "usaf_c130j30": 18, "usaf_lc130h": 12,
			"usn_c40a": 20, "uscg_c27j": 12, "cw90_c130h": 18, "cw90_c141b": 22,
			"cw90_c9a": 18, "cw90_c9b": 20, "usaf_c37a": 6, "usn_c37b": 6}
	for id: String in seats:
		var sc := _doc(seats[id] + 1, id)
		if id.begins_with("cw90_"):
			for field in sc.units:
				field.platform = "cw90_airfield"
			sc.units[0].air_wing.pop_back()
		assert_eq(ScenarioWorkshop.validate(sc), "", id)
		_start(sc)
		if id in ["cw90_c9a", "usaf_c37a", "usn_c37b"]:
			assert_eq(plane.airlift_cargo, 0)
			assert_true(not sim.unit_manager.issue_order(origin, Order.airlift(id, dest)), id)
		plane.airlift_cargo = 0
		assert_true(_order(), id)
		assert_eq(Airlift.waiting(origin), 1, id)
		SimClock.advance(920)
		assert_eq(origin.people_evacuated, seats[id], id)
		assert_eq(dest.cargo_received, 0)
		assert_eq(plane.home, dest)
		_finish()


func test_f3_switches_manifests_and_preserves_the_selected_airfield_on_refresh() -> void:
	var doc := _doc()
	doc.units[0].airlift_to = "North"
	_start(doc)
	var holder := Control.new()
	holder.theme = UITheme.build()
	holder.size = Vector2(1280, 720)
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var board := AirOperations.new()
	board.simulation = sim
	holder.add_child(board)
	board.order_requested.connect(func(host: Unit, order: Order) -> void:
		var ok := sim.unit_manager.issue_order(host, order)
		board.show_receipt(order.receipt, ok))
	board.open_for([origin])
	board._plan_tabs.current_tab = 3
	assert_eq(board._airlift_destination, alternate)
	assert_true(board._launch_hint.text.contains("4 service crates"))
	board._payload.item_selected.emit(1)
	assert_eq(board._airlift_destination, dest)
	assert_true(board._launch_hint.text.contains("32 people"))
	assert_eq(board._airlift_picker.item_count, 2)
	board._airlift_picker.item_selected.emit(board._airlift_destinations.find(alternate))
	board.refresh()
	assert_eq(board._airlift_destination, alternate)
	board._launch_selected()
	assert_eq(plane.recovery_base, alternate)
	assert_eq(plane.evacuation_party, 32)
	assert_true(board._airlift_help.text.contains("3 waiting"))
	assert_true(board._airlift_help.text.contains("32 booked"))
	assert_true(board._launch_hint.text.contains("3 people"))
	board._choose_payload(0)
	assert_eq(board._airlift_destination, alternate)
	assert_true(board._launch_hint.text.contains("4 service crates"))
	board._choose_payload(1)
	assert_eq(board._airlift_destination, dest)
	assert_true(board._launch_hint.text.contains("3 people"))
	holder.free()
	_finish()
