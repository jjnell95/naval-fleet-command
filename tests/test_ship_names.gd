extends TestCase

const Names := ScenarioWorkshop.ShipNames


func test_register_resolves_to_the_right_class_and_never_makes_up_a_hull_number() -> void:
	for id: String in Names.POOL:
		var spec := DataDB.platform(id)
		assert_true(spec != null and spec.domain in ["surface", "subsurface"], id)
		var names := Names.choices(id)
		var taken := {}
		var set_names := Names.new(319)
		for i in names.size():
			var label: String = set_names.next_name(spec)
			assert_true(names.has(label), id)
			assert_true(not taken.has(label), label)
			taken[label] = true
		assert_eq(set_names.next_name(spec), spec.short_name + " 01")
		assert_eq(set_names.next_name(spec), spec.short_name + " 02")
	assert_eq(Names.choices("usn_sub_ohio")[0], "USS Ohio")
	assert_true(Names.choices("usn_lcs_freedom").has("USS Fort Worth (LCS 3)"))
	assert_true(Names.choices("usn_lcs_independence").has("USS Coronado (LCS 4)"))
	assert_true(Names.choices("cw90_los_angeles").has("USS Newport News (SSN 750)"))
	assert_true(Names.choices("usn_ddg_arleigh_burke_iia").has("USS Truxtun (DDG 103)"))
	assert_true(Names.choices("usns_epf_spearhead").has("USNS Spearhead (T-EPF 1)"))
	assert_true(Names.choices("unknown").is_empty())


func test_the_naming_choice_does_not_affect_geometry_or_break_formation_links() -> void:
	for year in [1990, 2027]:
		var recipe := {"year": year, "seed": 31, "blue_ships": 87, "blue_carriers": 4, "blue_subs": 6}
		var numbered := ScenarioWorkshop.generate(recipe)
		assert_eq(numbered.units[0].callsign, "BLUE 01")
		recipe["us_ship_names"] = true
		var named := ScenarioWorkshop.generate(recipe)
		assert_eq(named, ScenarioWorkshop.generate(recipe))
		assert_true(named.units[0].callsign.begins_with("USS "))
		assert_eq(named.objectives.loss[0].callsigns, [named.units[0].callsign])
		assert_eq(ScenarioWorkshop.validate(named), "")
		assert_eq(ScenarioWorkshop.validate(JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(named)))), "")
		var mapped := {}
		for i in named.units.size():
			var a: Dictionary = numbered.units[i]
			var b: Dictionary = named.units[i]
			mapped[a.callsign] = b.callsign
			assert_eq(a.platform, b.platform)
			assert_eq(a.position_nm, b.position_nm)
			if a.has("formation_leader"):
				assert_eq(b.formation_leader, mapped[a.formation_leader])
				assert_eq(a.formation_offset_nm, b.formation_offset_nm)
			if a.faction == "RED":
				assert_eq(a, b)


func test_a_thousand_named_hulls_do_not_share_an_aircraft_callsign_in_either_era() -> void:
	for year in [1990, 2027]:
		var doc := ScenarioWorkshop.generate({"seed": 31, "year": year, "us_ship_names": true,
				"blue_ships": 480, "red_ships": 480, "blue_subs": 20, "red_subs": 20,
				"blue_carriers": 6, "red_carriers": 6, "aircraft_per_carrier": 16})
		assert_eq(doc.units.size(), 1000)
		assert_eq(ScenarioWorkshop.validate(doc), "")
		var um := UnitManager.new()
		ScenarioLoader.populate(um, doc)
		var seen := {}
		var duplicates := PackedStringArray()
		for u: Unit in um.units:
			if seen.has(u.callsign):
				duplicates.append(u.callsign)
			seen[u.callsign] = true
		assert_true(seen.size() > 1190)
		assert_eq(duplicates.size(), 0, "%s: %s" % [year, duplicates.slice(0, 8)])
		um.clear()
		um.free()


func test_personal_names_respect_author_reservations_and_relink_on_undo() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var use := editor._recipe_popup.find_child("UseShipNames", true, false) as CheckBox
	assert_true(use != null and use.button_pressed)
	var doc := ScenarioWorkshop.generate(editor._recipe)
	var original: String = doc.units[0].callsign
	doc.units[0].air_wing[-1].callsign = "Quiet Flight"
	use.button_pressed = false
	assert_eq(ScenarioWorkshop.generate(editor._recipe).units[0].callsign, "BLUE 01")
	var options := Names.choices("usn_cvn_nimitz")
	options.remove_at(options.find(original))
	doc["events"] = [{"at_s": 30., "reinforcements": [], "variants": [
			{"id": "late", "reinforcements": [{"platform": "usn_cvn_nimitz", "callsign": options[0],
					"position_nm": [0., 40.], "faction": "BLUE"}]}]}]
	editor.load_dict(doc)
	editor.select_unit(0)
	assert_true(editor._ship_names.visible)
	editor._build_ship_names()
	var menu := editor._ship_names.get_popup()
	var choice := -1
	for i in menu.item_count:
		var value := menu.get_item_text(i)
		assert_eq(menu.is_item_disabled(i), value in [original, options[0]])
		assert_eq(menu.is_item_checked(i), value == original)
		if value == options[1]:
			choice = i
	assert_true(choice >= 0)
	editor._choose_ship_name(choice)
	assert_eq(editor.scenario.units[0].callsign, options[1])
	assert_eq(editor.scenario.units[1].formation_leader, options[1])
	assert_true(editor.scenario.units[0].air_wing[0].callsign.begins_with(options[1] + " "))
	assert_eq(editor.scenario.units[0].air_wing[-1].callsign, "Quiet Flight")
	assert_eq(editor.scenario.objectives.loss[0].callsigns, [options[1]])
	editor.undo()
	assert_eq(editor.scenario.units[0].callsign, original)
	assert_eq(editor.scenario.units[1].formation_leader, original)
	editor.redo()
	assert_eq(editor.scenario.units[0].callsign, options[1])
	editor.free()


func test_automatic_flight_names_yield_to_an_authored_flight_and_an_earlier_wave() -> void:
	var um := UnitManager.new()
	var lead := {"platform": "cw90_ticonderoga", "callsign": "USS Bunker Hill (CG 52)",
			"position_nm": [0., 0.], "faction": "BLUE"}
	var other := {"platform": "cw90_spruance", "callsign": "USS Harry W. Hill (DD 986)",
			"position_nm": [2., 0.], "faction": "BLUE", "air_wing": [
					{"platform": "cw90_sh60b", "callsign": "Hill", "first_modex": 61, "count": 1}]}
	ScenarioLoader.populate(um, {"units": [lead, other]})
	assert_eq(um.units[1].embarked[0].callsign, "Hill 61")
	assert_eq(um.units[0].embarked[0].callsign, "USS Bunker Hill (CG 52) 60")
	assert_eq(um.units[0].embarked[1].callsign, "USS Bunker Hill (CG 52) 61")
	var newcomer := {"platform": "cw90_ticonderoga", "callsign": "Point Hill",
			"position_nm": [3., 0.], "faction": "BLUE"}
	ScenarioLoader.populate(um, {"units": [newcomer]})
	assert_eq(um.units[-1].callsign, "Point Hill 61")
	um.clear()
	um.free()


func test_research_craft_coast_guard_and_sealift_keep_their_own_prefixes() -> void:
	assert_eq(Names.choices("us_agor_atlantis"), PackedStringArray(["R/V Atlantis (AGOR 25)"]))
	assert_eq(Names.choices("us_hov_alvin"), PackedStringArray(["HOV Alvin"]))
	assert_eq(Names.choices("cw90_pigeon"), PackedStringArray(["USS Pigeon (ASR 21)", "USS Ortolan (ASR 22)"]))
	assert_eq(Names.choices("cw90_mystic"), PackedStringArray(["Mystic (DSRV 1)", "Avalon (DSRV 2)"]))
	assert_eq(Names.choices("cw90_nr1"), PackedStringArray(["NR-1"]))
	assert_eq(Names.choices("cw90_dolphin"), PackedStringArray(["USS Dolphin (AGSS 555)"]))
	assert_true("USCGC Bertholf (WMSL 750)" in Names.choices("uscg_wmsl_legend"))
	assert_true("USNS Bridge (T-AOE 10)" in Names.choices("usns_aoe_supply"))
	assert_true("USNS Rappahannock (T-AO 204)" in Names.choices("usns_tao_kaiser"))


func test_polar_sea_is_a_period_choice_and_newer_cutters_keep_their_numbers() -> void:
	var star := "USCGC Polar Star (WAGB 10)"
	assert_eq(Names.choices("cw90_polar"), PackedStringArray([star, "USCGC Polar Sea (WAGB 11)"]))
	assert_eq(Names.choices("uscg_wagb_polar_star"), PackedStringArray([star]))
	assert_eq(Names.choices("uscg_wagb_healy"), PackedStringArray(["USCGC Healy (WAGB 20)"]))
	assert_eq(Names.choices("uscg_wagb_storis"), PackedStringArray(["USCGC Storis (WAGB 21)"]))
