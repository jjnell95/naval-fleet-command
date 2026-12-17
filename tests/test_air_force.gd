extends TestCase
## Work through the air station picker, the mission loader and normal air orders.

const WING := ["usaf_aew_e3", "usaf_fighter_f15ex", "usaf_fighter_f35a"]


func test_air_force_aircraft_resolve_and_preserve_deck_distinctions() -> void:
	var field := DataDB.platform("shore_air_station")
	var carrier := DataDB.platform("usn_cvn_ford")
	var stovl := DataDB.platform("usn_lha_america")
	for id: String in WING:
		var p := DataDB.platform(id)
		assert_true(DataDB.all_platforms().has(p))
		assert_true(p.flight_requirement() == "runway" and field.can_operate(p))
		assert_true(not carrier.can_operate(p) and not stovl.can_operate(p))
		assert_true(not p.recognition_note.is_empty() and not p.service_note.is_empty())
		assert_true(p.source_status.contains("GAMEPLAY_ESTIMATE"))
		assert_true(p.can_refuel and p.endurance_s > 0.0)
		for sid in p.sensor_ids:
			assert_true(DataDB.sensor(sid) != null, id + " sensor " + sid)
		for wid in p.weapon_loadout:
			assert_true(DataDB.weapon(wid) != null, id + " weapon " + wid)
	assert_true(DataDB.platform(WING[0]).weapon_loadout.is_empty())
	assert_true(DataDB.platform(WING[0]).sensor_ids.has("an_apy_2"))
	assert_true(DataDB.platform(WING[1]).sensor_ids.has("an_apg_82"))
	assert_true(DataDB.platform(WING[2]).sensor_ids.has("an_apg_81"))
	assert_true(carrier.can_operate(DataDB.platform("usn_fighter_f35c")))
	assert_true(stovl.can_operate(DataDB.platform("rn_fighter_f35b")))


func _edited_mission() -> Dictionary:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var sc := ScenarioLoader.load_file("res://data/scenarios/carrier_qualification.json")
	sc.units[3].air_wing = []
	assert_true(editor.load_dict(sc))
	editor.select_unit(3)
	for id: String in WING:
		var picker := editor._wing_box.find_child("AddAircraft", true, false) as OptionButton
		var found := false
		if picker != null:
			for i in range(1, picker.item_count):
				if picker.get_item_metadata(i) == id:
					picker.item_selected.emit(i)
					found = true
					break
		assert_true(found, "editor offers " + id)
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(saved.units[3].air_wing.size(), WING.size())
	editor.free()
	return saved


func _field(sim: Simulation) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.spec.id == "shore_air_station":
			return u
	return null


func test_mixed_runway_group_launch_save_reload_and_recover() -> void:
	var sc := _edited_mission()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	var field := _field(sim)
	assert_eq(field.embarked.size(), WING.size())
	for u: Unit in field.embarked:
		assert_true(WING.has(u.spec.id))
		assert_true(sim.unit_manager.issue_order(field, Order.launch_aircraft(u.callsign)), u.callsign)
	SimClock.advance(45.0)
	var checkpoint := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(bytes_to_var(var_to_bytes(checkpoint))), "")
	field = _field(sim)
	assert_eq(field.embarked.size(), WING.size())
	SimClock.advance(135.0)
	for u: Unit in field.embarked:
		assert_true(u.airborne() and u.home == field, "launched " + u.callsign)
		assert_true(sim.unit_manager.issue_order(u, Order.return_to_base(field)), u.callsign)
	for minute in 20:
		SimClock.advance(60.0)
		if field.embarked.all(func(u: Unit) -> bool: return u.completed_sorties_by_facility.get("airfield", 0) == 1):
			break
	for u: Unit in field.embarked:
		assert_eq(u.completed_sorties_by_facility.get("airfield", 0), 1, u.callsign)
	assert_eq(field.embarked.size(), WING.size())
	sim.free()
