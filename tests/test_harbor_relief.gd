extends TestCase


func test_starter_is_an_independent_editable_coastal_chart() -> void:
	var sc := ScenarioWorkshop.harbor_relief()
	assert_eq(ScenarioWorkshop.validate(sc), "")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(sc)))
	assert_eq(ScenarioWorkshop.validate(restored), "")
	assert_eq(restored.units.size(), 6)
	var areas := {}
	for task: Dictionary in restored.objectives.victory:
		assert_eq(task.callsigns.size(), 1, "each objective can be assigned in the workshop")
		if task.type == "reach_area":
			areas[task.id] = task.get("chart_label", "")
	assert_eq(areas, {"mercy_station": "Medical Anchorage", "san_antonio_station": "Supply Anchorage", "coast_survey": "Approach Buoy"})
	for label in restored.map.get("labels", []):
		assert_true(label.text != "Gull Island" and not areas.values().has(label.text), "each place has one chart caption")
	assert_eq(ScenarioWorkshop.rename_unit(restored, restored.units[2], "North Field"), "")
	assert_eq(ScenarioWorkshop.validate(restored), "", "rebasing survives an airfield rename")
	assert_eq(restored.units[3].home, "North Field")
	assert_eq(sc.units[3].home, "Gull Harbor Field")
	sc.units[0].position_nm[0] = 100
	assert_eq(ScenarioWorkshop.harbor_relief().units[0].position_nm, [-3, -1])


func _load_exercise() -> Simulation:
	var path := "user://harbor-relief-test-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(ScenarioWorkshop.export_scenario(ScenarioWorkshop.harbor_relief())))
	file.close()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path))
	DirAccess.remove_absolute(path)
	return sim


func _by_callsign(sim: Simulation) -> Dictionary:
	var roster := {}
	for u: Unit in sim.unit_manager.units:
		roster[u.callsign] = u
	return roster


func test_save_and_play_keeps_based_aircraft_selectable_and_launch_ready() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var editor := ScenarioEditor.new()
	root.add_child(editor)
	var sc := ScenarioWorkshop.harbor_relief()
	sc.id = "test_harbor_relief_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	assert_true(editor.load_dict(sc))
	assert_eq(editor.validate(), "")
	var chart := editor._chart
	chart.size = Vector2(640, 460)
	chart.fit()
	var hosts := {}
	var markers := chart._marker_positions(hosts)
	assert_eq(hosts.size(), 3, "each based aircraft has a separate marker beside the field")
	for row: int in hosts:
		assert_eq(editor.scenario.units[hosts[row]].callsign, "Gull Harbor Field")
		assert_eq(chart._unit_at(markers[row]), row)
	var sim := Simulation.new()
	root.add_child(sim)
	editor.play_requested.connect(sim.load_scenario)
	editor._play()
	assert_eq(sim.scenario_path, editor.opened_path())
	var roster := _by_callsign(sim)
	var field: Unit = roster["Gull Harbor Field"]
	assert_eq(field.embarked.size(), 3)
	for row: Dictionary in sim.scenario.units:
		if row.has("home"):
			assert_true(not row.has("position_nm"), "the editor marker stays out of saved scenario coordinates")
			var aircraft: Unit = roster[row.callsign]
			assert_true(aircraft.home == field and aircraft.ready_to_launch())
			assert_eq(aircraft.position, field.position)
	ScenarioIndex.forget(editor.opened_path())
	DirAccess.remove_absolute(editor.opened_path())
	sim.free()
	editor.free()


func test_opening_places_unarmed_aircraft_on_the_runway_and_leaves_ship_decks_free() -> void:
	var sim := _load_exercise()
	var roster := _by_callsign(sim)
	var field: Unit = roster["Gull Harbor Field"]
	assert_eq(field.spec.flight_facility(), "airfield")
	assert_true(Terrain.is_land(field.position))
	assert_eq(field.embarked.size(), 3)
	for u: Unit in sim.unit_manager.units:
		assert_eq(u.faction, "BLUE")
		# The starter empties every aircraft's racks and Mercy has no fit. It leaves San Antonio's
		# fit alone, so she sails with her class's own RAM magazine and nothing else.
		if u.spec.id == "usn_lpd_san_antonio":
			assert_eq(u.magazines, {"ram_block2": 42}, u.callsign)
		else:
			assert_true(u.magazines.is_empty(), u.callsign)
		if u.is_aircraft():
			assert_true(u.home == field and u.ready_to_launch(), u.callsign)
			assert_eq(u.position, field.position)
		elif u.needs_sea_room():
			assert_true(not Terrain.is_land(u.position), u.callsign)
			assert_true(u.embarked.is_empty(), u.callsign)
	var tasks := sim.mission_manager
	for id: String in ["mercy_station", "san_antonio_station"]:
		var task := tasks.objective(id)
		assert_true(not Terrain.blocks_path(roster[task.callsigns[0]].position, task.center))
	SimClock.advance(60)
	for task: MissionObjective in tasks.victory_objectives:
		assert_true(not task.complete, "the opening must wait for an order: " + task.id)
	assert_eq(roster["USS San Antonio"].magazines, {"ram_block2": 42}, "with nobody to shoot at, nothing is fired")
	assert_true(sim.weapon_manager.in_flight.is_empty(), "and no round is in the air")
	sim.free()


func test_visiting_helicopter_can_transfer_from_the_airfield_to_mercy() -> void:
	var sim := _load_exercise()
	var roster := _by_callsign(sim)
	var field: Unit = roster["Gull Harbor Field"]
	var mercy: Unit = roster["USNS Mercy"]
	var visitor: Unit = roster["Lifeguard 6"]
	var visit := sim.mission_manager.objective("deck_visit")
	assert_true(visit.optional)
	assert_true(sim.unit_manager.issue_order(field, Order.launch_aircraft(visitor.callsign)))
	for minute in 5:
		SimClock.advance(60)
		if visitor.airborne():
			break
	assert_true(sim.unit_manager.issue_order(visitor, Order.return_to_base(mercy)), "order the deck visit")
	for minute in 25:
		SimClock.advance(60)
		if visit.complete:
			break
	assert_true(visit.complete)
	assert_true(visitor.home == mercy and mercy.embarked.has(visitor), "the visitor transferred to Mercy")
	assert_eq(sim.mission_manager.result, MissionManager.Result.RUNNING)
	sim.free()


func test_commanded_relief_flights_and_ship_transits_complete_the_watch() -> void:
	var sim := _load_exercise()
	var roster := _by_callsign(sim)
	var field: Unit = roster["Gull Harbor Field"]
	var greyhound: Unit = roster["Greyhound 21"]
	var hercules: Unit = roster["Coast Guard 14"]
	var tasks := sim.mission_manager
	var units := sim.unit_manager
	# Leave Mercy at her starting point until both transports have landed.
	assert_true(units.issue_order(roster["USS San Antonio"], Order.move(tasks.objective("san_antonio_station").center)))
	for aircraft: Unit in [greyhound, hercules]:
		assert_true(units.issue_order(field, Order.launch_aircraft(aircraft.callsign)), aircraft.callsign)
	for minute in 5:
		SimClock.advance(60)
		if greyhound.airborne() and hercules.airborne():
			break
	assert_true(greyhound.airborne() and hercules.airborne())
	assert_true(units.issue_order(hercules, Order.move(tasks.objective("coast_survey").center)))
	assert_true(units.issue_order(greyhound, Order.return_to_base(field)))
	for minute in 15:
		SimClock.advance(60)
		if tasks.objective("coast_survey").complete:
			break
	assert_true(tasks.objective("coast_survey").complete)
	assert_true(units.issue_order(hercules, Order.return_to_base(field)))
	for minute in 25:
		SimClock.advance(60)
		if tasks.objective("coast_landing").complete:
			break
	assert_eq(greyhound.completed_sorties_by_facility.get("airfield"), 1)
	assert_eq(hercules.completed_sorties_by_facility.get("airfield"), 1)
	assert_eq(tasks.result, MissionManager.Result.RUNNING)
	assert_true(units.issue_order(roster["USNS Mercy"], Order.move(tasks.objective("mercy_station").center)))
	for minute in 35:
		SimClock.advance(60)
		if tasks.result != MissionManager.Result.RUNNING:
			break
	assert_eq(tasks.result, MissionManager.Result.VICTORY)
	assert_true(not tasks.objective("deck_visit").complete, "the helicopter visit is optional")
	assert_true(tasks.rounds_spent.is_empty())
	sim.free()


## The starter's harbour has a charted floor, not the unknown floor the chart paints as 2000 m
## ocean.
func test_starter_harbour_has_a_shallow_floor() -> void:
	var sc: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(ScenarioWorkshop.harbor_relief())))
	Bathymetry.load_for(sc)
	assert_true(Bathymetry.uniform_m >= 0.0, "the harbour floor is known (uniform_m %.0f)" % Bathymetry.uniform_m)
	assert_true(Bathymetry.uniform_m < 200.0, "the harbour is shallow water")
	Bathymetry.clear()
