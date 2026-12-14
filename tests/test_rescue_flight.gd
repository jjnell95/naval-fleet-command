extends TestCase
## Follow a rescue through the same order, clock and save path as a played mission.

var sim: Simulation
var origin: Unit
var ship: Unit
var flight: Unit
var reserve: Unit
var alternate: Unit


func _doc() -> Dictionary:
	return {"id": "rescue_test", "name": "Rescue test", "player_faction": "BLUE",
		"map": {"extent_nm": 200, "center_nm": [0, 0], "open_water": true},
		"units": [
			{"platform": "shore_air_station", "callsign": "Base", "faction": "BLUE", "position_nm": [-4, 0],
				"heading_deg": 90, "air_wing": [{"platform": "uscg_mh60t", "count": 2, "callsign": "Jayhawk"}]},
			{"platform": "usns_ah_mercy", "callsign": "Mercy", "faction": "BLUE", "position_nm": [3, 0],
				"heading_deg": 40, "speed_kn": 12, "awaiting_rescue": 5, "air_wing": []},
			{"platform": "shore_air_station", "callsign": "Annex", "faction": "BLUE", "position_nm": [3, -4], "air_wing": []}],
		"objectives": {"victory": [
			{"type": "people_rescued", "callsigns": ["Mercy"], "count": 4, "id": "safe"},
			{"type": "time_elapsed", "seconds": 18000, "id": "end"}]}}


func _find() -> void:
	for u in sim.unit_manager.units:
		match u.callsign:
			"Base": origin = u
			"Annex": alternate = u
			"Mercy": ship = u
			"Jayhawk 1": flight = u
			"Jayhawk 2": reserve = u


func _start(doc: Dictionary = {}, computer := false) -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://work/rescue_test.json", _doc() if doc.is_empty() else doc))
	_find()


func _finish() -> void:
	sim.unit_manager.clear()
	sim.free()
	sim = null
	origin = null
	ship = null
	flight = null
	reserve = null
	alternate = null


func _send() -> bool:
	return sim.unit_manager.issue_order(origin, Order.rescue("uscg_mh60t", ship))


func _reach_hover() -> void:
	for i in 140:
		SimClock.advance(5)
		if flight.rescue_elapsed_s > 5.0:
			break
	assert_true(flight.rescue_elapsed_s > 0.0, "In position above the moving ship")


func test_hover_saves_then_lands_once_back_at_base_without_using_the_cargo() -> void:
	_start()
	var site := ship.position
	var preview := RescueFlight.plan(origin, "uscg_mh60t", ship, sim.air_mission_manager)
	assert_eq(preview.reason, "")
	assert_eq(preview.aircraft, flight)
	assert_eq(preview.party, 4)
	assert_true(preview.eta_s > 100.0)
	assert_eq(ship.awaiting_rescue, 5)
	assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 5)
	assert_true(_send())
	assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 1)
	_reach_hover()
	assert_true(site.distance_to(ship.position) > 0.4)
	assert_true(flight.position.distance_to(RescueFlight.pickup_point(ship)) <= RescueFlight.PICKUP_NM)
	assert_eq(flight.people_aboard, 0)
	var elapsed := flight.rescue_elapsed_s
	var saved := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(saved), "")
	SimClock.advance(90)
	assert_true(flight.returning)
	assert_eq(flight.people_aboard, 4)
	assert_eq(ship.awaiting_rescue, 1)
	assert_eq(ship.people_rescued, 0)
	assert_true(not sim.mission_manager.victory_objectives[0].complete)
	var inbound := flight.position
	assert_eq(sim.restore_snapshot(saved), "")
	_find()
	assert_eq(flight.rescue_ship, ship)
	assert_eq(flight.rescue_elapsed_s, elapsed)
	assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 1)
	SimClock.advance(90)
	assert_eq(flight.position, inbound)
	var returning := SimSnapshot.capture(sim)
	SimClock.advance(650)
	assert_true(sim.mission_manager.victory_objectives[0].complete)
	assert_eq(ship.people_rescued, 4)
	assert_eq(flight.people_aboard, 0)
	assert_eq(flight.airlift_cargo, 1)
	assert_eq(flight.rescue_ship, null)
	assert_eq(flight.completed_sorties, 1)
	assert_eq(sim.restore_snapshot(returning), "")
	_find()
	SimClock.advance(650)
	assert_eq(ship.people_rescued, 4)
	assert_eq(flight.completed_sorties, 1)
	_finish()


func test_recall_releases_the_last_booking_and_an_unloaded_transport_can_help() -> void:
	_start()
	ship.awaiting_rescue = 2
	flight.airlift_cargo = 0
	assert_true(_send())
	assert_eq(flight.rescue_party, 2)
	SimClock.advance(150)
	assert_true(flight.airborne())
	assert_true(not _send(), "Another aircraft cannot claim the same people")
	assert_true(sim.unit_manager.issue_order(flight, Order.return_to_base()))
	assert_eq(flight.rescue_ship, null)
	assert_true(_send())
	assert_eq(reserve.rescue_party, 2)
	SimClock.advance(1400)
	assert_eq(ship.people_rescued, 2)
	assert_eq(ship.awaiting_rescue, 0)
	assert_true(not _send())
	assert_eq(flight.airlift_cargo, 0)
	_finish()


func test_divert_with_people_and_credit_the_source_even_if_the_ship_is_lost() -> void:
	_start()
	assert_true(_send())
	_reach_hover()
	SimClock.advance(90)
	ship.alive = false
	assert_true(sim.unit_manager.issue_order(flight, Order.return_to_base(alternate)))
	assert_eq(flight.people_aboard, 4)
	assert_eq(ship.people_rescued, 0)
	SimClock.advance(650)
	assert_eq(flight.home, alternate)
	assert_eq(ship.people_rescued, 4)
	assert_eq(alternate.people_rescued, 0)
	assert_true(sim.mission_manager.victory_objectives[0].complete)
	var next := MissionObjective.from_dict({"type": "people_rescued", "faction": "BLUE", "count": 1})
	next.note_unlocked(sim.unit_manager)
	assert_true(not next.evaluate(sim.unit_manager, SimClock.sim_time))
	assert_eq(next.progress(sim.unit_manager, SimClock.sim_time), "0 / 1 landed safely")
	ship.people_rescued += 1
	assert_true(next.evaluate(sim.unit_manager, SimClock.sim_time))
	assert_eq(next.progress(sim.unit_manager, SimClock.sim_time), "done")
	_finish()


func test_return_without_a_pickup_on_fuel_shortage_or_loss_of_the_ship() -> void:
	for lost in [true, false]:
		_start()
		assert_true(_send())
		SimClock.advance(160)
		if lost:
			ship.alive = false
		else:
			flight.fuel_s = flight.spec.endurance_s * 0.24
		SimClock.advance(5)
		assert_true(flight.returning and flight.rescue_ship == null)
		assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 5)
		SimClock.advance(500)
		assert_eq(ship.awaiting_rescue, 5)
		assert_eq(ship.people_rescued, 0)
		_finish()


func test_a_lost_flight_cannot_score_a_pickup_or_permanently_reserve_a_party() -> void:
	for aboard in [false, true]:
		_start()
		assert_true(_send())
		_reach_hover()
		if aboard:
			SimClock.advance(90)
		flight.fuel_s = 0.1
		SimClock.advance(3)
		assert_true(not flight.alive)
		assert_eq(ship.people_rescued, 0)
		assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 1 if aboard else 5)
		_finish()


func test_no_foreign_distant_stale_empty_or_incompatible_pickup_orders() -> void:
	_start()
	for other in [null, origin, alternate, flight]:
		assert_true(not sim.unit_manager.issue_order(origin, Order.rescue("uscg_mh60t", other)))
	assert_true(not sim.unit_manager.issue_order(origin, Order.rescue("usaf_c17a", ship)))
	ship.faction = "RED"
	assert_true(not _send())
	ship.faction = "BLUE"
	ship.awaiting_rescue = 0
	assert_true(not _send())
	ship.awaiting_rescue = 1
	ship.position = Vector2(900, 100)
	assert_true(not _send())
	ship.position = Vector2(1, 1)
	sim.unit_manager.units.erase(ship)
	assert_true(not _send())
	assert_true(flight.ready_to_launch())
	assert_eq(flight.rescue_ship, null)
	_finish()


func test_mission_reader_rejects_impossible_rescue_data() -> void:
	var doc := _doc()
	assert_eq(ScenarioLoader.refusal(doc), "")
	for value in [0.2, -1, true, "three", INF, 1001, null]:
		doc.units[1].awaiting_rescue = value
		assert_true(ScenarioLoader.refusal(doc).contains("awaiting rescue"))
	doc = _doc()
	doc.units[0].awaiting_rescue = 3
	assert_true(ScenarioLoader.refusal(doc).contains("surface ship"))
	for count in [-1, 0, 0.5, INF, "ten"]:
		assert_true(MissionObjective.problem({"type": "people_rescued", "faction": "BLUE", "count": count}) != "")
	assert_true(MissionObjective.problem({"type": "people_rescued"}) != "")


func test_editor_stores_a_whole_party_and_a_scoped_rescue_goal() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var doc := _doc()
	doc.objectives.victory.remove_at(0)
	assert_true(editor.load_dict(doc))
	editor.selected_index = 1
	editor._sync_unit()
	assert_true(editor._rescue_count.get_parent().visible)
	editor._rescue_count.value = 7
	editor.selected_index = 0
	editor._sync_unit()
	assert_true(not editor._rescue_count.get_parent().visible)
	editor._objective_kind.select(ScenarioEditor.OBJECTIVE_TYPES.find("people_rescued"))
	editor._apply_objective()
	assert_eq(editor._scope.item_count, 2)
	editor._scope.item_selected.emit(1)
	editor._objective_count.value = 7
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(int(saved.units[1].awaiting_rescue), 7)
	var task: Dictionary = saved.objectives.victory[0]
	assert_eq(task.type, "people_rescued")
	assert_eq(task.callsigns, ["Mercy"])
	assert_eq(task.text, "Rescue 7 people")
	assert_eq(ScenarioWorkshop.validate(saved), "")
	task.count = 8
	assert_true(ScenarioWorkshop.validate(saved).contains("Only 7"))
	task.callsigns = ["Base"]
	assert_true(ScenarioWorkshop.validate(saved).contains("surface ship"))
	editor.free()


func test_f3_selects_the_right_flight_and_only_a_personal_pickup_is_offered() -> void:
	_start()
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
	board._plan_tabs.current_tab = 4
	assert_eq(board._rescue_picker.item_count, 1)
	assert_eq(board._airlift_destination, ship)
	assert_true(board._launch_hint.text.contains("4 people"))
	assert_true(not board._launch.disabled)
	assert_eq(board._selection_labels[0].text, "NEXT")
	board._launch.pressed.emit()
	assert_eq(flight.rescue_ship, ship)
	assert_true(board._receipt.text.contains("Mercy"))
	SimClock.advance(160)
	board.refresh()
	assert_true(board._rescue_help.text.contains("1 awaiting a flight"))
	assert_true(board._launch_hint.text.contains("1 person"))
	assert_eq(AirOperations.status_text(flight), "RESCUE")
	_reach_hover()
	assert_eq(AirOperations.status_text(flight), "PICKUP")
	SimClock.advance(90)
	assert_eq(AirOperations.status_text(flight), "4 ABOARD")
	board._plan_tabs.current_tab = 3
	assert_true(not board._rescuing)
	assert_true(board._airlift_picker.item_count == 2)
	assert_true(board._launch_hint.text.contains("service crate"))
	board._plan_tabs.current_tab = 4
	ship.faction = "RED"
	board.refresh()
	assert_eq(board._rescue_picker.item_count, 0)
	assert_true(board._launch.disabled)
	board.clear_selection()
	assert_eq(board._airlift_destination, null)
	holder.free()
	_finish()


func test_computer_respects_assigned_pickups_and_leaves_other_aircraft_alone() -> void:
	for assigned in [true, false]:
		var doc := _doc()
		if assigned:
			doc.units[0].rescue_from = "Mercy"
		_start(doc, true)
		SimClock.advance(1400)
		assert_eq(ship.people_rescued, 5 if assigned else 0)
		assert_eq(ship.awaiting_rescue, 0 if assigned else 5)
		assert_eq(flight.completed_sorties, 1 if assigned else 0)
		assert_eq(reserve.completed_sorties, 1 if assigned else 0)
		assert_eq(sim.mission_manager.orders_given, 0, "Automatic rescues do not count as player orders")
		_finish()


func test_assigned_rescue_ship_is_validated_and_follows_renames() -> void:
	var doc := _doc()
	doc.units[0].rescue_from = "Mercy"
	assert_eq(ScenarioWorkshop.validate(doc), "")
	assert_eq(ScenarioWorkshop.rename_unit(doc, doc.units[1], "Mercy 2"), "")
	assert_eq(doc.units[0].rescue_from, "Mercy 2")
	assert_eq(doc.objectives.victory[0].callsigns, ["Mercy 2"])
	doc.units[1].faction = "RED"
	assert_true(ScenarioWorkshop.validate(doc).contains("friendly"))
	doc.units[1].faction = "BLUE"
	doc.units[0].rescue_from = "Annex"
	assert_true(ScenarioWorkshop.validate(doc).contains("awaiting rescue"))
	doc.units[0].rescue_from = true
	assert_true(ScenarioWorkshop.validate(doc).contains("text"))
	assert_true(ScenarioLoader.refusal(doc).contains("callsign"))


func test_flight_history_never_follows_a_later_flight_from_a_completed_rescue() -> void:
	_start()
	var board := AirOperations.new()
	board.simulation = sim
	for report in ["Landing", "Delivered", "Rescued"]:
		board.record_flight(flight, report, "Base")
	assert_true(_send())
	SimClock.advance(200)
	board.record_flight(flight, "Departure", "Base")
	board.restore_flight_history(board.flight_history.duplicate(true))
	assert_eq(board.flight_history.size(), 4)
	for i in 3:
		assert_eq(board._reported_flight(board.flight_history[i]), null)
	assert_eq(board._reported_flight(board.flight_history.back()), flight)
	board.free()
	_finish()


func test_rescue_counts_and_progress_follow_the_ship_and_flight_on_the_chart() -> void:
	_start()
	assert_eq(TacticalMap.rescue_annotation(ship), " · 5 WAITING")
	assert_true(DataDisplay.rows_text(DataDisplay.summary_rows(DataDisplay.unit_rows(ship))).contains("5 waiting"))
	assert_true(_send())
	SimClock.advance(160)
	assert_true(DataDisplay.orders_text(flight).contains("Rescue 4 people"))
	_reach_hover()
	assert_eq(TacticalMap.rescue_annotation(flight), " · PICKUP")
	assert_true(DataDisplay.orders_text(flight).contains("s left"))
	SimClock.advance(90)
	assert_eq(TacticalMap.rescue_annotation(ship), " · 1 WAITING")
	assert_eq(TacticalMap.rescue_annotation(flight), " · 4 ABOARD")
	assert_true(DataDisplay.rows_text(DataDisplay.summary_rows(DataDisplay.unit_rows(flight))).contains("4 people"))
	SimClock.advance(680)
	assert_eq(TacticalMap.rescue_annotation(flight), "")
	assert_true(DataDisplay.rows_text(DataDisplay.unit_rows(ship)).contains("4 landed safely"))
	_finish()


func test_a_second_rescue_holds_clear_then_moves_in_even_after_a_reload_or_recall() -> void:
	_start()
	assert_true(_send())
	assert_true(_send())
	_reach_hover()
	SimClock.advance(20)
	assert_eq(flight.rescue_slot, 0)
	assert_true(reserve.rescue_slot > 0)
	assert_eq(AirOperations.status_text(reserve), "WAITING PICKUP")
	assert_true(flight.position.distance_to(reserve.position) > 0.22)
	assert_true(absf(flight.speed_kn - ship.speed_kn) < 1.0)
	assert_eq(reserve.rescue_elapsed_s, 0.0)
	var saved := SimSnapshot.capture(sim)
	SimClock.advance(180)
	assert_eq(flight.people_aboard, 4)
	assert_eq(reserve.people_aboard, 1)
	var where := reserve.position
	assert_eq(sim.restore_snapshot(saved), "")
	_find()
	assert_true(reserve.rescue_slot > 0)
	SimClock.advance(180)
	assert_eq(reserve.position, where)
	assert_eq(sim.restore_snapshot(saved), "")
	_find()
	assert_true(sim.unit_manager.issue_order(flight, Order.return_to_base()))
	SimClock.advance(2)
	assert_eq(reserve.rescue_slot, 0)
	SimClock.advance(850)
	assert_eq(ship.people_rescued, 1)
	assert_eq(ship.awaiting_rescue, 4)
	assert_eq(RescueFlight.available(ship, sim.unit_manager.units), 4)
	_finish()


func test_all_rescue_airframes_pick_up_at_a_turning_ship_and_come_home() -> void:
	var types := 0
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.rescue_seats <= 0:
			continue
		types += 1
		assert_true(spec.can_hover and spec.weapon_loadout.is_empty(), spec.id)
		var doc := _doc()
		if spec.id.begins_with("cw90_"):
			doc.units[0].platform = "cw90_airfield"
			doc.units[2].platform = "cw90_airfield"
		doc.units[0].air_wing[0].platform = spec.id
		doc.units[1].awaiting_rescue = spec.rescue_seats
		_start(doc)
		assert_true(sim.unit_manager.issue_order(origin, Order.rescue(spec.id, ship)), spec.id)
		SimClock.advance(190)
		assert_true(sim.unit_manager.issue_order(ship, Order.set_course(132.0)), spec.id)
		SimClock.advance(1250)
		assert_eq(flight.home, origin, spec.id)
		assert_eq(flight.completed_sorties, 1, spec.id)
		assert_eq(ship.people_rescued, spec.rescue_seats, spec.id)
		_finish()
	assert_eq(types, 10)


func test_only_an_accepted_player_rescue_earns_command_credit() -> void:
	_start()
	assert_true(not sim.unit_manager.issue_order(origin, Order.rescue("usaf_c17a", ship)))
	assert_eq(sim.mission_manager.orders_given, 0)
	assert_true(_send())
	assert_eq(sim.mission_manager.orders_given, 1)
	_finish()
