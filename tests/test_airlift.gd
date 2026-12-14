extends TestCase
## End-to-end check of transfers, using the same order as Air Operations.

var sim: Simulation
var origin: Unit
var dest: Unit
var transport: Unit


func _doc() -> Dictionary:
	return {"id": "supply_test", "name": "Supply test", "player_faction": "BLUE",
			"map": {"extent_nm": 200, "center_nm": [0, 0], "open_water": true},
			"units": [
				{"platform": "shore_air_station", "callsign": "West", "faction": "BLUE", "position_nm": [-10, 0],
					"heading_deg": 90, "airlift_to": "East", "air_wing": [
						{"platform": "usaf_c17a", "count": 2, "callsign": "Lift"},
						{"platform": "usaf_kc46a", "count": 1, "callsign": "Fuel"}]},
				{"platform": "shore_air_station", "callsign": "East", "faction": "BLUE", "position_nm": [10, 0], "air_wing": []}],
			"objectives": {"victory": [
				{"id": "delivery", "type": "supplies_delivered", "count": 4, "callsigns": ["East"]},
				{"id": "watch", "type": "time_elapsed", "seconds": 36000}]}}


func _find() -> void:
	for u in sim.unit_manager.units:
		match u.callsign:
			"West": origin = u
			"East": dest = u
			"Lift 1": transport = u


func _start(computer := false, doc: Dictionary = {}) -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://work/supply_test.json", _doc() if doc.is_empty() else doc))
	_find()


func _finish() -> void:
	sim.unit_manager.clear()
	sim.free()
	sim = null
	origin = null
	dest = null
	transport = null


func _dispatch() -> bool:
	return sim.unit_manager.issue_order(origin, Order.airlift("usaf_c17a", dest))


func test_one_manifest_one_delivery_and_one_reserved_parking_space_in_a_saved_flight() -> void:
	_start()
	var quote := Airlift.preview(origin, "usaf_c17a", dest, sim.air_mission_manager)
	assert_eq(quote.reason, "")
	assert_eq(quote.aircraft, transport)
	assert_true(quote.eta_s > 190)
	assert_true(dest.inbound_aircraft.is_empty())
	assert_true(_dispatch())
	assert_eq(transport.airlift_target_id, dest.id)
	assert_eq(dest.inbound_aircraft, [transport])
	assert_eq(dest.cargo_received, 0)
	SimClock.advance(160)
	assert_true(transport.airborne() and transport.returning)
	assert_true(transport.position.x > origin.position.x)
	var saved := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(saved), "")
	SimClock.advance(500)
	assert_eq(transport.home, dest)
	assert_eq(transport.airlift_cargo, 0)
	assert_eq(dest.cargo_received, 4)
	assert_eq(dest.service_crates, 4)
	assert_true(sim.mission_manager.victory_objectives[0].complete)
	var remaining := transport.state_timer_s
	assert_true(remaining > 0.0)
	assert_eq(sim.restore_snapshot(saved), "")
	_find()
	assert_eq(dest.cargo_received, 0)
	assert_eq(transport.recovery_base, dest)
	assert_eq(dest.inbound_aircraft, [transport])
	SimClock.advance(500)
	assert_eq(transport.state_timer_s, remaining)
	assert_eq(dest.cargo_received, 4)
	assert_eq(dest.service_crates, 4)
	assert_eq(transport.airlift_target_id, -1)
	assert_true(dest.inbound_aircraft.is_empty())
	assert_true(not origin.embarked.has(transport))
	assert_true(dest.embarked.has(transport))
	sim.aviation_manager._step_turnaround(transport, remaining + 1.0)
	assert_true(transport.ready_to_launch())
	assert_eq(transport.airlift_cargo, 0)
	assert_true(not sim.unit_manager.issue_order(dest, Order.airlift("usaf_c17a", origin)))
	_finish()


func test_ordinary_landing_spends_one_crate_without_reversing_objective_progress() -> void:
	_start()
	assert_true(_dispatch())
	SimClock.advance(580)
	var tanker := origin.embarked.back() as Unit
	assert_eq(tanker.spec.id, "usaf_kc46a")
	var time := AviationManager.turnaround_for(tanker, dest)
	tanker.flight_state = Unit.FlightState.RECOVERING
	tanker.position = dest.position
	tanker.recovery_base = dest
	sim.aviation_manager._step_recovery(tanker, 1.0)
	assert_eq(tanker.home, dest)
	assert_near(tanker.state_timer_s, time * 0.75, 0.001)
	assert_eq(dest.service_crates, 3)
	assert_eq(dest.cargo_received, 4)
	var later := MissionObjective.from_dict({"type": "supplies_delivered", "callsigns": ["East", "East"], "count": 5, "after": ["delivery"]})
	later.note_unlocked(sim.unit_manager)
	later.unlocked = true
	assert_eq(later.progress(sim.unit_manager, 0), "0 / 5 crates delivered")
	assert_true(_dispatch())
	SimClock.advance(600)
	assert_eq(later.progress(sim.unit_manager, 0), "4 / 5 crates delivered")
	assert_eq(dest.service_crates, 7)
	assert_eq(dest.cargo_received, 8)
	_finish()


func test_diversion_carries_the_manifest_home_and_releases_the_booking() -> void:
	_start()
	assert_true(_dispatch())
	SimClock.advance(180)
	assert_true(sim.unit_manager.issue_order(transport, Order.return_to_base(origin)))
	assert_true(dest.inbound_aircraft.is_empty())
	SimClock.advance(550)
	assert_eq(transport.home, origin)
	assert_eq(transport.completed_sorties, 1)
	assert_eq(transport.airlift_cargo, 4)
	assert_eq(transport.airlift_target_id, -1)
	assert_eq(origin.cargo_received + dest.cargo_received, 0)
	_finish()


func test_reject_foreign_stale_incompatible_closed_and_distant_bases_without_launch() -> void:
	_start()
	for invalid: Unit in [origin, null, Unit.new()]:
		assert_true(not sim.unit_manager.issue_order(origin, Order.airlift("usaf_c17a", invalid)))
	assert_true(not sim.unit_manager.issue_order(origin, Order.airlift("usaf_kc46a", dest)))
	dest.faction = "RED"
	assert_true(not _dispatch())
	dest.faction = "BLUE"
	dest.fire = 0.6
	assert_true(not _dispatch())
	dest.fire = 0.0
	var field := dest.spec
	dest.spec = DataDB.platform("usn_esb_puller")
	assert_true(not _dispatch())
	dest.spec = field
	dest.position.x = 10000
	assert_true(not _dispatch())
	assert_true(transport.ready_to_launch())
	assert_true(dest.inbound_aircraft.is_empty())
	assert_eq(transport.airlift_cargo, 4)
	_finish()


func test_inbound_transport_books_the_last_parking_space_before_launch() -> void:
	_start()
	dest.spec = dest.spec.duplicate()
	dest.spec.aircraft_capacity = 1
	assert_true(_dispatch())
	assert_true(not _dispatch())
	assert_eq(dest.inbound_aircraft.size(), 1)
	assert_eq(origin.launch_spots_busy(), 1)
	_finish()


func test_computer_dispatches_only_from_a_base_with_an_authored_route() -> void:
	_start(true)
	SimClock.advance(720)
	assert_eq(dest.cargo_received, 8)
	assert_eq(origin.cargo_received, 0)
	_finish()
	var manual := _doc()
	manual.units[0].erase("airlift_to")
	_start(true, manual)
	SimClock.advance(720)
	assert_eq(dest.cargo_received, 0)
	assert_true(transport.ready_to_launch())
	_finish()


func test_workshop_checks_the_destination_and_keeps_links_on_rename() -> void:
	var doc := _doc()
	assert_eq(ScenarioWorkshop.validate(doc), "")
	assert_eq(ScenarioWorkshop.rename_unit(doc, doc.units[1], "Eastern Field"), "")
	assert_eq(doc.units[0].airlift_to, "Eastern Field")
	assert_eq(doc.objectives.victory[0].callsigns, ["Eastern Field"])
	doc.units[1].faction = "RED"
	assert_true(ScenarioWorkshop.validate(doc).contains("friendly"))
	doc.units[1].faction = "BLUE"
	doc.units[0].airlift_to = "Unknown"
	assert_true(ScenarioWorkshop.validate(doc).contains("destination"))
	doc.units[0].airlift_to = 555
	assert_true(ScenarioWorkshop.validate(doc).contains("text"))
	assert_true(ScenarioLoader.refusal(doc).contains("callsign"))
	for n in [-1, 0, 1.5]:
		assert_true(MissionObjective.problem({"type": "supplies_delivered", "count": n, "faction": "BLUE"}) != "")


func test_deck_board_marks_only_the_loaded_airframe_and_preserves_the_receipt() -> void:
	_start()
	transport.airlift_cargo = 0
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
	assert_eq(board._airlift_destination, dest)
	assert_eq(board._selection_labels[0].text, "—")
	assert_eq(board._selection_labels[1].text, "NEXT")
	assert_true(board._launch_hint.text.contains("4 service crates"))
	assert_true(not board._count.editable)
	dest.fire = 0.5
	board._refresh_launch()
	assert_true(board._launch.disabled and board._launch_hint.text.to_lower().contains("closed"))
	dest.fire = 0.0
	board._refresh_launch()
	assert_true(not board._launch.disabled)
	board._launch_selected()
	assert_true(board._receipt.text.contains("Lift 2") and board._receipt.text.contains("East"))
	assert_true(transport.ready_to_launch() and board._launch.disabled)
	assert_eq(dest.inbound_aircraft.size(), 1)
	var a: Unit = dest.inbound_aircraft[0]
	assert_eq(a.callsign, "Lift 2")
	board.record_flight(a, "Airlift", "East")
	board.record_flight(a, "Delivered", "East received 4 service crates")
	board.restore_flight_history(board.flight_history.duplicate(true))
	assert_eq(board.flight_history.size(), 2)
	board._plan_tabs.current_tab = 0
	assert_true(board._count.editable and not board._airlifting)
	board.clear_selection()
	assert_true(board._airlift_destination == null and board._airlift_aircraft == null)
	holder.free()
	_finish()


func test_departure_rechecks_a_closed_destination_and_retains_the_load() -> void:
	_start()
	assert_true(_dispatch())
	dest.fire = 0.6
	sim.aviation_manager._step_launch(transport, 999)
	assert_true(transport.returning)
	assert_eq(transport.recovery_base, origin)
	assert_true(dest.inbound_aircraft.is_empty())
	assert_eq(transport.airlift_cargo, 4)
	assert_eq(dest.cargo_received, 0)
	_finish()


func test_queued_mission_holds_its_transport_until_cancelled() -> void:
	_start()
	var queued := AirMission.new()
	queued.base = origin
	queued.platform_id = "usaf_c17a"
	queued.pending_launches = 1
	sim.air_mission_manager.missions.append(queued)
	assert_true(not _dispatch())
	assert_true(transport.ready_to_launch())
	queued.cancelled = true
	assert_true(_dispatch())
	_finish()


func test_moving_receiver_gets_one_tiltrotor_and_cannot_book_a_second() -> void:
	var doc := _doc()
	doc.units[0].platform = "usn_esb_puller"
	doc.units[0].air_wing = [{"platform": "usn_cmv22b", "count": 2, "callsign": "Lift"}]
	doc.units[1].platform = "usns_epf_spearhead"
	doc.units[1].heading_deg = 120
	doc.units[1].speed_kn = 15
	_start(false, doc)
	var first := dest.position
	assert_true(sim.unit_manager.issue_order(origin, Order.airlift("usn_cmv22b", dest)))
	assert_true(not sim.unit_manager.issue_order(origin, Order.airlift("usn_cmv22b", dest)))
	var saved := SimSnapshot.capture(sim)
	assert_eq(sim.restore_snapshot(saved), "")
	_find()
	assert_eq(transport.airlift_target_id, dest.id)
	assert_eq(dest.inbound_aircraft, [transport])
	SimClock.advance(950)
	assert_true(dest.position.distance_to(first) > 1.0)
	assert_eq(transport.home, dest)
	assert_eq(dest.cargo_received, 2)
	assert_eq(dest.service_crates, 2)
	assert_eq(origin.embarked.size(), 1)
	_finish()


func test_editor_creates_a_delivery_task_and_retains_named_scopes() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var doc := _doc()
	doc.units.append({"callsign": "Patrol", "platform": "usn_sub_ohio", "position_nm": [1, 1], "faction": "BLUE"})
	doc.objectives.victory.remove_at(0)
	assert_true(editor.load_dict(doc))
	editor._objective_kind.select(ScenarioEditor.OBJECTIVE_TYPES.find("supplies_delivered"))
	editor._apply_objective()
	assert_eq(editor._scope.item_count, 3, "only bases and any friendly destination")
	editor._scope.item_selected.emit(2)
	editor._objective_count.value = 3
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	var task: Dictionary = saved.objectives.victory[0]
	assert_eq(task.type, "supplies_delivered")
	assert_eq(task.callsigns, ["East"])
	assert_eq(task.text, "Deliver 3 service crates")
	assert_eq(ScenarioWorkshop.validate(saved), "")
	editor.free()


func test_support_aircraft_carry_one_manifest_across_a_save_and_delivery() -> void:
	# Exercise the original short deck and each new receiver. One-off
	# transfers must retain the same load through a save on every route.
	for leg in [
		["usaf_hh60w", "usns_epf_spearhead", 1], ["uscg_mh60t", "usns_epf_spearhead", 1],
		["uscg_mh65e", "usns_epf_spearhead", 1], ["usmc_ch53k", "usn_esb_puller", 3],
		["usmc_kc130j", "shore_air_station", 3], ["usmc_mv22b", "usn_esb_puller", 2],
		["usaf_cv22b", "usn_esb_puller", 2], ["usn_mh53e", "usn_esb_puller", 3],
		["usaf_hc130j", "shore_air_station", 3], ["uscg_hc144b", "shore_air_station", 1],
		["uscg_mh65e", "uscg_wmsl_legend", 1], ["usaf_hh60w", "usns_tao_kaiser", 1],
		["uscg_mh60t", "usns_aoe_supply", 1],
		["uscg_c27j", "shore_air_station", 2], ["usaf_lc130h", "shore_air_station", 3],
		["cw90_c9b", "cw90_airfield", 2],
		["cw90_c130h", "cw90_airfield", 3], ["cw90_c141b", "cw90_airfield", 4],
		["cw90_ch46d", "cw90_nimitz", 2], ["cw90_hh3f", "cw90_airfield", 1],
		["cw90_hh65a", "cw90_polar", 1], ["uscg_mh65e", "uscg_wagb_storis", 1],
		["uscg_mh60t", "uscg_wagb_healy", 1], ["uscg_mh65e", "uscg_wagb_polar_star", 1],
	]:
		var id: String = leg[0]
		var crates: int = leg[2]
		var doc := _doc()
		doc.units[0].air_wing = [{"platform": id, "count": 1, "callsign": "Lift"}]
		if id.begins_with("cw90_"):
			doc.units[0].platform = "cw90_airfield"
		doc.units[1].platform = leg[1]
		doc.objectives.victory[0].count = crates
		assert_eq(ScenarioWorkshop.validate(doc), "", id)
		_start(false, doc)
		assert_eq(transport.airlift_cargo, crates)
		assert_true(sim.unit_manager.issue_order(origin, Order.airlift(id, dest)), id)
		SimClock.advance(160.0)
		assert_true(transport.airborne() and transport.returning, id)
		var snap := sim.capture_snapshot()
		assert_eq(sim.restore_snapshot(snap), "", id)
		_find()
		assert_eq(transport.airlift_cargo, crates)
		assert_eq(transport.recovery_base, dest)
		assert_eq(dest.inbound_aircraft, [transport])
		SimClock.advance(1200.0)
		assert_eq(transport.home, dest, id)
		assert_eq(transport.airlift_cargo, 0, id)
		assert_eq(dest.cargo_received, crates, id)
		assert_eq(dest.service_crates, crates, id)
		assert_true(sim.mission_manager.victory_objectives[0].complete, id)
		_finish()


func test_minimum_deck_size_applies_in_the_workshop_and_to_the_receiving_ship() -> void:
	var heavy := DataDB.platform("usmc_ch53k")
	var courier := DataDB.platform("uscg_mh65e")
	var fixed := DataDB.platform("usmc_kc130j")
	var base := DataDB.platform("shore_air_station")
	var large := DataDB.platform("usn_esb_puller")
	var small := DataDB.platform("usns_epf_spearhead")
	assert_true(base.can_operate(heavy) and base.can_operate(fixed))
	assert_true(large.can_operate(heavy) and large.can_operate(courier))
	assert_true(small.can_operate(courier) and not small.can_operate(heavy))
	assert_true(not large.can_operate(fixed))
	var doc := _doc()
	doc.units[0].erase("airlift_to")
	doc.units[0].air_wing = [{"platform": heavy.id, "count": 1, "callsign": "Lift"}]
	doc.units[1].platform = small.id
	_start(false, doc)
	assert_true(Airlift.preview(origin, heavy.id, dest, sim.air_mission_manager).reason != "")
	assert_true(not sim.unit_manager.issue_order(origin, Order.airlift(heavy.id, dest)))
	assert_true(dest.inbound_aircraft.is_empty())
	_finish()
	doc.units[0].platform = small.id
	assert_true(ScenarioWorkshop.validate(doc).contains("cannot operate"))


func test_relief_wings_round_trip_through_the_editor_and_launch_the_period_tanker() -> void:
	for period in [false, true]:
		var period_ids := ["cw90_c9a", "cw90_c9b", "cw90_c141b", "cw90_c130h", "cw90_kc10a", "cw90_hh3f", "cw90_ch46d"]
		var modern_ids := ["uscg_c27j", "usaf_lc130h", "usaf_c37a", "usn_c37b"]
		var ids := period_ids if period else modern_ids
		var doc := _doc()
		if period:
			for base in doc.units:
				base.platform = "cw90_airfield"
		doc.units[0].erase("airlift_to")
		doc.units[0].air_wing = []
		var editor := ScenarioEditor.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(editor)
		editor.load_dict(doc)
		editor.select_unit(0)
		for id in ids:
			var picker := editor._wing_box.find_child("AddAircraft", true, false) as OptionButton
			var options := {}
			for i in range(1, picker.item_count):
				options[picker.get_item_metadata(i)] = i
			for other in (modern_ids if period else period_ids):
				assert_true(not options.has(other), other)
			assert_true(options.has(id), id)
			if options.has(id):
				picker.item_selected.emit(options[id])
		var saved: Dictionary = JSON.parse_string(editor.to_json())
		editor.free()
		assert_eq(ScenarioWorkshop.validate(saved), "")
		_start(false, saved)
		var wing := {}
		for aircraft: Unit in origin.embarked:
			wing[aircraft.spec.id] = aircraft
			assert_true(aircraft.spec.weapon_loadout.is_empty())
		assert_eq(wing.size(), ids.size())
		for id in ids:
			assert_true(wing.has(id), id)
		if period and wing.has("cw90_kc10a"):
			assert_true(sim.unit_manager.issue_order(origin, Order.launch_aircraft("cw90_kc10a")))
			SimClock.advance(200.0)
			var tanker: Unit = wing.cw90_kc10a
			assert_true(tanker.airborne() and tanker.tanker_offload_s > 0.0)
			var remaining := tanker.tanker_offload_s
			var snap := sim.capture_snapshot()
			assert_eq(sim.restore_snapshot(snap), "")
			_find()
			var found := false
			for unit: Unit in sim.unit_manager.units:
				if unit.spec.id == "cw90_kc10a":
					found = unit.home == origin and unit.airborne() and unit.tanker_offload_s == remaining
			assert_true(found, "restored tanker has the same home and fuel")
		_finish()
