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
		assert_true(options.has("usaf_c17a") and options.has("usaf_kc46a") and options.has("usaf_c5m"))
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
	for id in ["usaf_c17a", "usaf_kc46a", "usaf_c5m", "usaf_c130j30", "usaf_kc135r", "usn_c40a"]:
		var plane := DataDB.platform(id)
		assert_true(shore.can_operate(plane) and not carrier.can_operate(plane))
	assert_true(DataDB.platform("usaf_kc46a").tanker_offload_s > 0.0)
	assert_true(DataDB.platform("usaf_kc135r").tanker_offload_s > 0.0)
	for id in ["usn_esb_puller", "usns_epf_spearhead", "usns_tao_john_lewis", "usn_lcc_blue_ridge", "usns_take_lewis_clark"]:
		var ship := DataDB.platform(id)
		assert_true(ship.can_operate(DataDB.platform("usn_cmv22b")))
		assert_true(not ship.can_operate(DataDB.platform("usaf_c17a")))
		for pid in ship.default_air_wing:
			assert_true(ship.can_operate(DataDB.platform(pid)))
		assert_true(ship.weapon_loadout.is_empty())
	for id in ["usaf_c17a", "usaf_kc46a", "usn_cmv22b"]:
		assert_true(DataDB.platform(id).weapon_loadout.is_empty())


func test_patrol_classes_keep_their_course_and_depth_across_a_save() -> void:
	SimClock.set_paused(true)
	for pid in ["usn_sub_ohio", "usn_sub_seawolf", "usn_sub_los_angeles", "cw90_sturgeon", "cw90_dolphin", "cw90_nr1"]:
		var doc := {
			"id": "patrol_run", "name": "Patrol run", "player_faction": "BLUE",
			"map": {"extent_nm": 120, "center_nm": [0, 0], "open_water": true},
			"units": [{"platform": pid, "callsign": "Patrol", "faction": "BLUE",
					"position_nm": [0, 0], "depth_m": 20, "speed_kn": 10, "heading_deg": 90}],
			"objectives": {"victory": [{"id": "watch", "type": "time_elapsed", "seconds": 3600}]},
		}
		var sim := Simulation.new()
		sim.seed_override = 7
		(Engine.get_main_loop() as SceneTree).root.add_child(sim)
		assert_true(sim.load_scenario("res://work/patrol_run.json", doc))
		var boat: Unit = sim.unit_manager.units[0]
		assert_eq(boat.spec.id, pid)
		assert_true(boat.spec.weapon_loadout.is_empty())
		assert_true(sim.unit_manager.issue_order(boat, Order.move(Vector2(5, 0))))
		assert_true(sim.unit_manager.issue_order(boat, Order.set_depth(55.0)))
		SimClock.advance(10.0)
		assert_true(boat.position.x > 0.0)
		assert_true(boat.depth_m > 20.0 and boat.depth_m < 55.0)
		var saved := SimSnapshot.capture(sim)
		assert_eq(SimSnapshot.validate(saved), "")
		SimClock.advance(30.0)
		var expected := boat.position
		assert_near(boat.depth_m, 55.0, 0.001)
		assert_eq(sim.restore_snapshot(saved), "")
		boat = sim.unit_manager.units[0]
		assert_eq(boat.spec.id, pid)
		SimClock.advance(30.0)
		assert_eq(boat.position, expected)
		assert_near(boat.depth_m, 55.0, 0.001)
		sim.unit_manager.clear()
		sim.free()


func test_maritime_detachment_can_be_assigned_and_reopened_in_the_air_station_editor() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var sc := ScenarioWorkshop.generate({"aircraft_per_carrier": 0})
	sc.units[0].platform = "shore_air_station"
	sc.units[0].air_wing = []
	editor.load_dict(sc)
	editor.select_unit(0)
	var ids := ["usaf_hh60w", "uscg_mh60t", "uscg_mh65e", "usmc_ch53k", "usmc_kc130j",
			"usmc_mv22b", "usaf_cv22b", "usn_mh53e", "usaf_hc130j", "uscg_hc144b"]
	for id: String in ids:
		var picker := editor._wing_box.find_child("AddAircraft", true, false) as OptionButton
		var found := false
		for i in range(1, picker.item_count):
			if picker.get_item_metadata(i) == id:
				picker.item_selected.emit(i)
				found = true
				break
		assert_true(found, id)
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	editor.load_dict(saved)
	editor.select_unit(0)
	var wing: Array = editor.scenario.units[0].air_wing
	assert_eq(wing.size(), ids.size())
	for entry in wing:
		assert_true(ids.has(entry.platform))
		ids.erase(entry.platform)
		assert_eq(int(entry.count), 1)
	assert_true(ids.is_empty())
	editor.free()


func test_period_and_modern_patrol_boats_have_distinct_editor_entries() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.load_dict(ScenarioWorkshop.generate({}))
	for era in [1, 2]:
		editor._palette_era.select(era)
		editor._palette_search.text = "Los Angeles"
		editor._fill_palette()
		assert_eq(editor._palette_specs.size(), 1)
		assert_eq(editor.palette_platform, "cw90_los_angeles" if era == 2 else "usn_sub_los_angeles")
		editor._palette_search.text = "Sturgeon"
		editor._fill_palette()
		assert_eq(editor.palette_platform, "cw90_sturgeon" if era == 2 else "")
		for id: String in ["cw90_dolphin", "cw90_nr1", "cw90_pigeon", "cw90_mystic"]:
			editor._palette_search.text = DataDB.platform(id).display_name
			editor._fill_palette()
			assert_eq(editor.palette_platform, id if era == 2 else "")
		for id: String in ["us_agor_atlantis", "us_hov_alvin"]:
			editor._palette_search.text = DataDB.platform(id).display_name
			editor._fill_palette()
			assert_eq(editor.palette_platform, id if era == 1 else "")
	editor.free()


func test_mixed_surface_decks_keep_their_aircraft_after_editor_and_engagement_reload() -> void:
	SimClock.set_paused(true)
	var ids := ["usn_lhd_wasp", "usn_lsd_whidbey_island", "usn_lsd_harpers_ferry",
			"usn_lcs_independence", "usn_lcs_freedom", "usn_ddg_zumwalt",
			"uscg_wmsl_legend", "usns_tao_kaiser", "usns_aoe_supply"]
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.load_dict(ScenarioWorkshop.generate({"aircraft_per_carrier": 0, "seed": 3}))
	var n: int = editor.scenario.units.size()
	for i in ids.size():
		var id: String = ids[i]
		var spec := DataDB.platform(id)
		assert_true(spec.weapon_loadout.is_empty())
		assert_true(spec.can_operate(DataDB.platform("uscg_mh60t")))
		assert_true(not spec.can_operate(DataDB.platform("usmc_kc130j")))
		assert_eq(spec.can_operate(DataDB.platform("usmc_ch53k")), i == 0)
		editor.palette_platform = id
		editor.place(Vector2(30, i*4-8))
		assert_eq(editor.scenario.units.size(), n+i+1, id)
	var doc: Dictionary = JSON.parse_string(editor.to_json())
	editor.load_dict(doc)
	assert_eq(editor.scenario.units.size(), n+ids.size())
	editor.free()
	assert_eq(ScenarioWorkshop.validate(doc), "")
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://work/support.json", doc))
	var seen := {}
	for u: Unit in sim.unit_manager.units:
		if u.spec.id in ids:
			seen[u.spec.id] = u
	assert_eq(seen.size(), ids.size())
	assert_eq(seen.uscg_wmsl_legend.embarked.size(), 1)
	assert_eq(seen.uscg_wmsl_legend.embarked[0].spec.id, "uscg_mh65e")
	assert_eq(seen.usns_tao_kaiser.embarked.size(), 0)
	assert_eq(seen.usns_aoe_supply.embarked.size(), 0)
	var training: Unit = seen["usn_ddg_zumwalt"]
	assert_eq(training.spec.category, "training ship")
	assert_true(training.spec.display_name.begins_with("Zumwalt-class destroyer"))
	assert_true(training.spec.display_name.contains("unarmed exercise"))
	var wasp: Unit = seen[ids[0]]
	assert_eq(wasp.embarked.size(), 4)
	var dest: Unit = seen[ids[1]]
	assert_true(sim.unit_manager.issue_order(wasp, Order.airlift("usn_cmv22b", dest)))
	SimClock.advance(25.)
	var saved := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(saved), "")
	for u: Unit in sim.unit_manager.units:
		if u.spec.id == ids[1]:
			assert_eq(u.inbound_aircraft.size(), 1)
			assert_eq(u.inbound_aircraft[0].spec.id, "usn_cmv22b")
	sim.unit_manager.clear()
	sim.free()


func test_rescue_support_types_offer_the_right_flight_decks_in_the_editor() -> void:
	var airfield := DataDB.platform("shore_air_station")
	var platforms := ["usns_tao_kaiser", "usns_aoe_supply", "uscg_wmsl_legend", "usn_esb_puller"]
	for id: String in ["usmc_mv22b", "usaf_cv22b", "usn_mh53e", "usaf_hc130j", "uscg_hc144b"]:
		var spec := DataDB.platform(id)
		assert_true(spec != null, id)
		if spec == null:
			continue
		assert_true(airfield.can_operate(spec) and spec.airlift_capacity > 0, id)
		assert_true(spec.weapon_loadout.is_empty() and spec.nation == "USA", id)
		var rotary := id not in ["usaf_hc130j", "uscg_hc144b"]
		assert_eq(spec.can_hover, rotary, id)
		for ship: String in platforms:
			var deck := DataDB.platform(ship)
			assert_true(deck != null and deck.aircraft_capacity > 0, ship)
			if deck == null:
				continue
			assert_true(deck.can_operate(DataDB.platform("uscg_mh65e")))
			assert_eq(deck.can_operate(spec), rotary and ship == "usn_esb_puller", id + " aboard " + ship)


func test_science_and_rescue_pairs_can_steer_and_resume_independently() -> void:
	SimClock.set_paused(true)
	for pair in [["us_agor_atlantis", "us_hov_alvin"], ["cw90_pigeon", "cw90_mystic"]]:
		var doc := {
			"id": "science", "name": "Dive trials", "player_faction": "BLUE",
			"map": {"extent_nm": 120, "center_nm": [0, 0], "open_water": true},
			"units": [
				{"platform": pair[0], "callsign": "Tender", "faction": "BLUE", "position_nm": [0, 0], "heading_deg": 90},
				{"platform": pair[1], "callsign": "Deep", "faction": "BLUE", "position_nm": [1, 0], "heading_deg": 0, "depth_m": 15}],
			"objectives": {"victory": [{"id": "watch", "type": "time_elapsed", "seconds": 3600}]},
		}
		assert_eq(ScenarioWorkshop.validate(doc), "")
		var sim := Simulation.new()
		sim.seed_override = 7
		(Engine.get_main_loop() as SceneTree).root.add_child(sim)
		assert_true(sim.load_scenario("res://work/science.json", doc))
		var tender: Unit = sim.unit_manager.units[0]
		var sub: Unit = sim.unit_manager.units[1]
		assert_true(tender.spec.weapon_loadout.is_empty() and sub.spec.weapon_loadout.is_empty())
		assert_true(sim.unit_manager.issue_order(tender, Order.move(Vector2(5, 0))))
		assert_true(sim.unit_manager.issue_order(sub, Order.move(Vector2(1, 1))))
		assert_true(sim.unit_manager.issue_order(sub, Order.set_depth(52.0)))
		SimClock.advance(14.)
		var snap := sim.capture_snapshot()
		assert_eq(SimSnapshot.validate(snap), "")
		assert_true(sub.depth_m > 15.0 and sub.depth_m < 52.0, "%s descending at %s m" % [pair[1], sub.depth_m])
		SimClock.advance(60.)
		var expected := sub.position
		var alongside := tender.position
		assert_true(alongside.x > 0.0 and expected.y > 0.0, "%s aboard %s below %s" % [pair[0], alongside, expected])
		assert_eq(sim.restore_snapshot(snap), "")
		SimClock.advance(60.)
		sub = sim.unit_manager.units[1]
		assert_eq(sub.spec.id, pair[1])
		assert_eq(sub.position, expected)
		assert_eq(sim.unit_manager.units[0].position, alongside)
		assert_near(sub.depth_m, 52.0, .001)
		sim.unit_manager.clear()
		sim.free()


func test_icebreakers_keep_their_era_and_flight_after_editor_and_save_round_trips() -> void:
	SimClock.set_paused(true)
	var wings := {"cw90_polar": "cw90_hh65a", "uscg_wagb_polar_star": "uscg_mh65e",
			"uscg_wagb_healy": "uscg_mh60t", "uscg_wagb_storis": ""}
	var editor := ScenarioEditor.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(editor)
	editor.load_dict(ScenarioWorkshop.generate({"aircraft_per_carrier": 0, "seed": 3}))
	var index: int = editor.scenario.units.size()
	for era in [1, 2]:
		editor._palette_era.select(era)
		for id: String in wings.keys() + ["cw90_hh65a", "uscg_mh65e"]:
			editor._palette_search.text = DataDB.platform(id).display_name
			editor._fill_palette()
			if id.begins_with("cw90_") != (era == 2):
				assert_eq(editor.palette_platform, "", id)
				continue
			assert_eq(editor.palette_platform, id, id)
			if not id in wings:
				continue
			editor.place(Vector2(30, 4 * index))
			index += 1
			assert_eq(editor.scenario.units.size(), index, id)
	var doc: Dictionary = JSON.parse_string(editor.to_json())
	editor.load_dict(doc)
	doc = JSON.parse_string(editor.to_json())
	editor.free()
	assert_eq(ScenarioWorkshop.validate(doc), "")
	var sim := Simulation.new()
	root.add_child(sim)
	assert_true(sim.load_scenario("res://work/icebreakers.json", doc))
	var saved := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(saved), "")
	for u: Unit in sim.unit_manager.units:
		if not u.spec.id in wings:
			continue
		var expected: String = wings[u.spec.id]
		assert_eq(u.spec.category, "icebreaker")
		assert_true(u.spec.weapon_loadout.is_empty())
		assert_eq(u.embarked.size(), 0 if expected.is_empty() else 1, u.spec.id)
		if not u.embarked.is_empty():
			assert_eq(u.embarked[0].spec.id, expected, u.spec.id)
			assert_eq(u.embarked[0].home, u, u.spec.id)
		wings.erase(u.spec.id)
	assert_true(wings.is_empty())
	sim.unit_manager.clear()
	sim.free()
