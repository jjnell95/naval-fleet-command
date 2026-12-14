extends TestCase
## The same aircraft should be accessible to the player and the scenario builder.

func test_neutral_air_station_can_assign_a_modern_air_wing_in_the_editor() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var sc := ScenarioWorkshop.generate({"aircraft_per_carrier": 0})
	var host: Dictionary = sc.units[0]
	host["platform"] = "shore_air_station"
	host["air_wing"] = []
	editor.load_dict(sc)
	editor.select_unit(0)
	var picker := editor._wing_box.find_child("AddAircraft", true, false) as OptionButton
	assert_true(picker != null, "a generic airfield with no nationality can choose a detachment")
	if picker != null:
		var options := {}
		for i in range(1, picker.item_count):
			options[picker.get_item_metadata(i)] = i
		assert_true(options.has("usaf_c17a") and options.has("usaf_kc46a") and options.has("usaf_fighter_peregrine"))
		assert_true(not options.has("cw90_f14a") and not options.has("usns_epf_spearhead"))
		if options.has("usaf_c17a"):
			picker.item_selected.emit(options.usaf_c17a)
			var saved: Dictionary = JSON.parse_string(editor.to_json())
			assert_eq(saved.units[0].air_wing.size(), 1)
			assert_eq(saved.units[0].air_wing[0].platform, "usaf_c17a")
			assert_eq(saved.units[0].air_wing[0].count, 1)
			assert_eq(editor._wing_box.find_children("*", "SpinBox", true, false).size(), 1)
			editor.undo()
			assert_true(editor.scenario.units[0].air_wing.is_empty())
	editor.free()


func test_ship_and_shore_facilities_match_the_new_airframes() -> void:
	var shore := DataDB.platform("shore_air_station")
	var carrier := DataDB.platform("usn_cvn_ford")
	for id in ["usaf_c17a", "usaf_kc46a", "usaf_fighter_peregrine"]:
		var plane := DataDB.platform(id)
		assert_true(shore.can_operate(plane) and not carrier.can_operate(plane))
	assert_true(DataDB.platform("usaf_kc46a").tanker_offload_s > 0.0)
	assert_true(carrier.can_operate(DataDB.platform("usn_fighter_petrel")))
	for id in ["usn_esb_puller", "usns_epf_spearhead", "usns_tao_john_lewis", "usn_escort_cape_sable"]:
		var ship := DataDB.platform(id)
		assert_true(ship.can_operate(DataDB.platform("usn_cmv22b")))
		assert_true(not ship.can_operate(DataDB.platform("usn_fighter_petrel")))
		for pid in ship.default_air_wing:
			assert_true(ship.can_operate(DataDB.platform(pid)))
		if id != "usn_escort_cape_sable":
			assert_true(ship.weapon_loadout.is_empty())
	for id in ["usaf_c17a", "usaf_kc46a", "usn_cmv22b"]:
		assert_true(DataDB.platform(id).weapon_loadout.is_empty())
