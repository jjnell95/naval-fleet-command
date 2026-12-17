extends TestCase

const FIELD := 3


func _editor(flights: Array = [], station := "shore_air_station") -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var sc := ScenarioLoader.load_file("res://data/scenarios/carrier_qualification.json")
	sc.units[FIELD].platform = station
	sc.units[FIELD].air_wing = flights.duplicate(true)
	assert_true(editor.load_dict(sc))
	editor.select_unit(FIELD)
	return editor


func _search(editor: ScenarioEditor, text: String) -> void:
	var input := editor._wing_box._search
	input.text = text
	input.text_changed.emit(text)


func test_find_one_aircraft_by_name_and_assign_it_with_enter() -> void:
	var editor := _editor()
	var panel := editor._wing_box
	var original: String = editor.to_json()
	_search(editor, "usaf F15EX")
	assert_eq(panel._picker.item_count, 2)
	assert_eq(panel._picker.get_item_metadata(1), "usaf_fighter_f15ex")
	_search(editor, "F-15 not a match")
	assert_true(panel._picker.disabled)
	panel._search.text_submitted.emit(panel._search.text)
	assert_eq(editor.to_json(), original)
	_search(editor, "Airborne warning Sentry")
	panel._search.text_submitted.emit(panel._search.text)
	assert_eq(editor.scenario.units[FIELD].air_wing.size(), 1)
	assert_true(panel._spins.has("usaf_aew_e3"))
	assert_eq(panel._free, 23)
	editor.undo()
	assert_eq(editor.to_json(), original)
	editor.free()


func test_add_group_preserves_named_loadouts_and_undo_is_one_edit() -> void:
	var existing := {"platform": "usaf_fighter_f15ex", "count": 1, "callsign": "Gold", "loadout": {}}
	var editor := _editor([existing])
	var panel := editor._wing_box
	var before := editor.to_json()
	assert_eq(panel._free, 23)
	assert_eq(panel._groups.get_item_text(0), "USAF watch")
	panel._add.pressed.emit()
	var field: Dictionary = editor.scenario.units[FIELD]
	assert_eq(panel._free, 17)
	assert_eq(field.air_wing.size(), 5)
	assert_eq(field.air_wing[0], existing, "the extra Eagles have a separate flight")
	assert_eq(int(panel._spins["usaf_fighter_f15ex"].value), 3)
	var saved := editor.to_json()
	editor.undo()
	assert_eq(editor.to_json(), before)
	editor.redo()
	assert_eq(editor.to_json(), saved)
	var sc: Dictionary = JSON.parse_string(saved)
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	var observed := {}
	var names := {}
	for u: Unit in sim.unit_manager.units:
		if u.home != null and u.home.callsign == field.callsign:
			names[u.callsign] = true
			observed[u.spec.id] = int(observed.get(u.spec.id, 0)) + 1
	assert_eq(names.size(), 7)
	assert_eq(observed, {"usaf_aew_e3": 1, "usaf_fighter_f15ex": 3, "usaf_fighter_f35a": 2, "usaf_kc46a": 1})
	editor.free()
	sim.free()


func test_spin_limits_and_group_buttons_follow_individual_and_wave_reservations() -> void:
	var editor := _editor([{"platform": "usn_mpa_p8a", "count": 16}])
	var field: Dictionary = editor.scenario.units[FIELD]
	var solo := {"platform": "usaf_hc130j", "faction": "BLUE", "callsign": "Guard", "home": field.callsign}
	editor.scenario.units.append(solo)
	var later := solo.duplicate()
	later.callsign = "Guard 2"
	editor.scenario.events = [{"at_s": 120, "reinforcements": [later]}]
	editor.select_unit(FIELD)
	var panel := editor._wing_box
	assert_eq(panel._free, 6)
	var poseidon: SpinBox = panel._spins["usn_mpa_p8a"]
	assert_eq(int(poseidon.max_value), 22)
	poseidon.value = 17
	assert_true(panel._add.disabled)
	var contents: Array = field.air_wing.duplicate(true)
	panel._add.pressed.emit()
	assert_eq(field.air_wing, contents, "no partial addition")
	poseidon.value = 40
	assert_eq(int(field.air_wing[0].count), 22, "maximum accounts for other reservations")
	assert_true(panel._picker.disabled)
	poseidon.value = 16
	assert_true(not panel._add.disabled)
	panel._add.pressed.emit()
	assert_eq(panel._free, 0)
	assert_true(panel._picker.disabled and panel._add.disabled)
	editor.free()


func test_group_choices_use_the_hosts_era_and_fit() -> void:
	for id in ["shore_air_station", "cw90_airfield"]:
		var editor := _editor([], id)
		var panel := editor._wing_box
		var station := DataDB.platform(id)
		for index in panel._groups.item_count:
			panel._groups.select(index)
			panel._groups.item_selected.emit(index)
			var total := 0
			for pid: String in panel._groups.get_item_metadata(index):
				var plane := DataDB.platform(pid)
				assert_true(plane != null and station.can_operate(plane), pid)
				assert_eq(pid.begins_with("cw90_"), id.begins_with("cw90_"))
				assert_true(panel._description.text.contains(plane.short_name))
				total += int(panel._groups.get_item_metadata(index)[pid])
			assert_true(total <= station.aircraft_capacity)
		if id == "cw90_airfield":
			_search(editor, "F35")
			assert_true(panel._picker.disabled)
			_search(editor, "P-3C")
			assert_eq(panel._picker.get_item_metadata(1), "cw90_p3c")
		editor.free()


func test_opening_a_ship_with_a_full_default_detachment_does_not_overbook_it() -> void:
	var editor := _editor()
	var host: Dictionary = editor.scenario.units[2]
	host.platform = "usn_ddg_arleigh_burke_iia"
	host.erase("air_wing")
	editor.scenario.units.append({"platform": "usn_helo_mh60r", "callsign": "Lamp", "faction": "BLUE", "home": host.callsign})
	editor.select_unit(2)
	var panel := editor._wing_box
	assert_eq(panel._free, 0)
	assert_true(not host.has("air_wing"), "inspection leaves the automatic detachment alone")
	var helo: SpinBox = panel._spins["usn_helo_mh60r"]
	assert_eq(int(helo.value), 1, "one explicit helo leaves room for only one default")
	helo.value = 0
	assert_eq(host.air_wing, [])
	assert_eq(panel._free, 1)
	editor.free()


func test_find_an_existing_row_and_add_one_keeps_the_named_flight() -> void:
	var named := {"platform": "usaf_fighter_f35a", "callsign": "Wind", "count": 2, "loadout": {}}
	var editor := _editor([named])
	var panel := editor._wing_box
	_search(editor, "Air Force F35A")
	assert_eq(panel._picker.item_count, 2)
	panel._search.text_submitted.emit(panel._search.text)
	named.count = 3
	assert_eq(editor.scenario.units[FIELD].air_wing, [named])
	assert_true(panel._capacity.text.contains("21 free"))
	panel._spins["usaf_fighter_f35a"].value = 0
	assert_eq(editor.scenario.units[FIELD].air_wing, [])
	panel._search.text_submitted.emit(panel._search.text)
	assert_eq(int(panel._spins["usaf_fighter_f35a"].value), 1)
	assert_true(panel._capacity.text.contains("23 free"))
	editor.free()


func test_an_unnamed_station_can_be_repaired_after_adding_a_group() -> void:
	var editor := _editor()
	var station: Dictionary = editor.scenario.units[FIELD]
	station.erase("callsign")
	editor.select_unit(FIELD)
	editor._wing_box._add.pressed.emit()
	assert_eq(editor._wing_box._free, 18)
	for entry: Dictionary in station.air_wing:
		assert_true(not entry.has("callsign"))
	editor.free()


func test_group_respects_aircraft_callsigns_and_losing_the_selected_host() -> void:
	var editor := _editor()
	var base: Dictionary = editor.scenario.units[FIELD]
	var name := "%s E-3 1" % base.callsign
	editor.scenario.units.append({"platform": "usaf_hc130j", "faction": "BLUE", "callsign": name, "home": base.callsign})
	editor.select_unit(FIELD)
	var panel := editor._wing_box
	panel._add.pressed.emit()
	assert_true(not base.air_wing[0].has("callsign"))
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", JSON.parse_string(editor.to_json())))
	var names := {}
	for u: Unit in sim.unit_manager.units:
		if u.home != null and u.home.callsign == base.callsign:
			names[u.callsign] = true
	assert_true(names.has(name))
	assert_eq(names.size(), 7)
	var original := editor.to_json()
	editor.select_unit(editor.scenario.units.size() - 1)
	editor._set_wing_count("usaf_fighter_f35a", 6)
	assert_eq(editor.to_json(), original)
	editor.free()
	sim.free()


func test_objectives_can_reference_explicit_aircraft_by_callsign_or_squadron() -> void:
	var sc := ScenarioLoader.load_file("res://data/scenarios/carrier_qualification.json")
	var field: Dictionary = sc.units[FIELD]
	field.air_wing = [{"platform": "usaf_fighter_f16c", "count": 2, "squadron": "Falcon", "first_modex": 31}]
	var goal: Dictionary = sc.objectives.victory[1]
	goal.callsigns = ["Falcon 32"]
	assert_eq(ScenarioWorkshop.validate(sc), "")
	goal.callsigns = ["Falcon 33"]
	assert_true(ScenarioWorkshop.validate(sc).contains("missing unit Falcon 33"))
	field.air_wing.append({"platform": "usaf_hc130j", "count": 1, "callsign": "Falcon", "first_modex": 33})
	assert_eq(ScenarioWorkshop.validate(sc), "")
	field.air_wing[1].first_modex = 32
	goal.callsigns = ["Falcon 32"]
	assert_true(ScenarioWorkshop.validate(sc).contains("unique aircraft callsign"))
	goal.callsigns = ["Falcon 31"]
	assert_eq(ScenarioWorkshop.validate(sc), "", "an unrelated name remains usable")
	field.air_wing[0].erase("squadron")
	assert_true(ScenarioWorkshop.validate(sc).contains("missing unit Falcon 31"))
	assert_eq(ScenarioLoader.flight_names({"callsign": "Ferry", "count": 1000000}, 2), PackedStringArray(["Ferry 1", "Ferry 2"]))
