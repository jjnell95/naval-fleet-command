extends TestCase


func _ship(faction := "BLUE") -> Unit:
	var u := Unit.new()
	u.spec = PlatformSpec.new()
	u.spec.domain = "surface"
	u.spec.max_speed_kn = 30
	u.spec.accel_kn_s = 0.5
	u.spec.turn_rate_deg_s = 2
	u.spec.length_m = 150
	u.spec.decoy_effectiveness = 0.9
	u.spec.torpedo_decoy_effectiveness = 0.8
	u.spec.fire_control_channels = 1
	u.spec.has_datalink = true
	u.faction = faction
	u.callsign = faction
	u.speed_kn = 18
	u.ordered_speed_kn = 18
	u.health = 100
	u.decoys = 3
	u.torpedo_decoys = 2
	return u


func _round(u: Unit, guidance := "active_radar_homing") -> Weapon:
	var w := Weapon.new()
	w.id = 900
	w.spec = WeaponSpec.new()
	w.spec.guidance = guidance
	w.spec.speed_kn = 480
	w.spec.max_range_nm = 60
	w.spec.min_range_nm = 0.1
	w.spec.base_pk = 0.8
	w.position = Vector2(1, 0)
	w.faction = "RED"
	w.heading_deg = 270
	w.acquired = u
	w.phase = Weapon.Phase.TERMINAL
	return w


func _harness() -> Array:
	Terrain.clear()
	var um := UnitManager.new()
	var u := _ship()
	um.add_unit(u)
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	wm.unit_manager = um
	wm.rng.seed = 29
	return [um, tm, wm, u]


func _clean(h: Array) -> void:
	h[2].clear()
	h[2].free()
	h[1].free()
	h[0].free()


func test_manual_pulse_consumes_one_pack_has_a_window_and_cannot_be_spammed() -> void:
	var h := _harness()
	var u: Unit = h[3]
	assert_true(DefensiveResponse.deploy(u, "radar", h[2]))
	assert_eq(u.decoys, 2)
	assert_true(not DefensiveResponse.deploy(u, "radar", h[2]))
	assert_eq(u.decoys, 2)
	DefensiveResponse.tick(u, 20)
	assert_eq(u.countermeasure_remaining_s, 0.0)
	assert_true(not DefensiveResponse.can_deploy(u, "radar"))
	DefensiveResponse.tick(u, 5)
	assert_true(DefensiveResponse.can_deploy(u, "radar"))
	_clean(h)


func test_radar_decoys_do_not_roll_against_infrared_or_acoustic_seekers() -> void:
	var h := _harness()
	var u: Unit = h[3]
	DefensiveResponse.deploy(u, "radar", h[2])
	var ir := _round(u, "imaging_infrared")
	assert_true(not DefensiveResponse.try_active(u, ir, h[2]))
	assert_true(ir.countermeasure_attempts.is_empty())
	assert_true(ir.acquired == u)
	var torpedo := _round(u, "acoustic_homing")
	torpedo.spec.type = "torpedo"
	assert_true(not DefensiveResponse.try_active(u, torpedo, h[2]))
	assert_true(torpedo.countermeasure_attempts.is_empty())
	_clean(h)


func test_a_pulse_has_one_roll_per_threat_and_can_cover_a_salvo() -> void:
	var h := _harness()
	var u: Unit = h[3]
	DefensiveResponse.deploy(u, "radar", h[2])
	for i in 4:
		var w := _round(u)
		w.id += i
		DefensiveResponse.try_active(u, w, h[2])
		DefensiveResponse.try_active(u, w, h[2])
		assert_eq(w.countermeasure_attempts.size(), 1)
	assert_eq(u.decoys, 2, "four threats do not require four simultaneous deployments")
	_clean(h)


func test_manual_acoustic_decoy_uses_its_own_inventory_and_wake_homing_is_distinct() -> void:
	var h := _harness()
	var u: Unit = h[3]
	assert_true(DefensiveResponse.deploy(u, "acoustic", h[2]))
	assert_eq(u.torpedo_decoys, 1)
	assert_eq(u.decoys, 3)
	var w := _round(u, "wake_homing_abstracted")
	w.spec.type = "torpedo"
	assert_eq(w.spec.seeker_band(), "none")
	assert_true(not DefensiveResponse.try_active(u, w, h[2]))
	_clean(h)


func test_automatic_soft_kill_still_works_under_weapons_hold_and_damage() -> void:
	var h := _harness()
	var u: Unit = h[3]
	u.roe = Unit.Roe.HOLD
	u.components["weapons"] = 0
	var w := _round(u)
	h[1].mark_detected("BLUE", w, 0, u)
	DefensiveResponse.run_cycle(h[0], h[1], h[2])
	assert_eq(u.decoys, 2)
	assert_eq(w.countermeasure_attempts.size(), 1)
	_clean(h)


func test_manual_mode_does_not_spend_packs_automatically() -> void:
	var h := _harness()
	var u: Unit = h[3]
	u.auto_countermeasures = false
	var w := _round(u)
	h[1].mark_detected("BLUE", w, 0, u)
	DefensiveResponse.run_cycle(h[0], h[1], h[2])
	assert_eq(u.decoys, 3)
	assert_true(DefensiveResponse.deploy(u, "radar", h[2]))
	DefensiveResponse.run_cycle(h[0], h[1], h[2])
	assert_eq(w.countermeasure_attempts.size(), 1)
	_clean(h)


func test_undetected_or_non_threatening_weapons_cannot_supply_an_evasion_bearing() -> void:
	var h := _harness()
	var u: Unit = h[3]
	var w := _round(u)
	h[2].in_flight.append(w)
	assert_true(not DefensiveResponse.start_evasion(u, h[0], h[1]))
	assert_eq(u.evasion_remaining_s, 0.0)
	h[1].mark_detected("BLUE", w, 0, u)
	assert_true(DefensiveResponse.start_evasion(u, h[0], h[1]))
	_clean(h)


func test_evasion_preserves_routes_and_uses_real_turning_before_it_helps() -> void:
	var h := _harness()
	var u: Unit = h[3]
	u.waypoints.append(Vector2(0, 20))
	var route := u.waypoints.duplicate()
	var w := _round(u)
	w.position = Vector2(0, 2)
	h[1].mark_detected("BLUE", w, 0, u)
	assert_true(DefensiveResponse.start_evasion(u, h[0], h[1]))
	assert_eq(DefensiveResponse.evasion_factor(u, w.spec), 1.0, "the button cannot grant immediate immunity")
	Movement.step(u, 0.25)
	assert_true(absf(Geo.heading_delta(0, u.heading_deg)) <= u.spec.turn_rate_deg_s * 0.25)
	assert_eq(u.waypoints, route)
	u.heading_deg = u.evasion_course_deg
	u.speed_kn = u.effective_max_speed()
	assert_true(DefensiveResponse.evasion_factor(u, w.spec) < 1.0)
	DefensiveResponse.tick(u, 60)
	Movement.step(u, 0.25)
	assert_eq(u.waypoints, route)
	assert_eq(u.evasion_remaining_s, 0.0)
	_clean(h)


func test_new_navigation_orders_override_emergency_steering() -> void:
	var u := _ship()
	u.evasion_remaining_s = 60
	u.apply_order(Order.set_course(180))
	assert_eq(u.evasion_remaining_s, 0.0)
	assert_eq(u.ordered_heading_deg, 180.0)


func test_evasion_preserves_formation_and_station_keeping_resumes() -> void:
	var leader := _ship()
	var member := _ship()
	member.apply_order(Order.form_up(leader, Vector2(4, 0)))
	member.evasion_remaining_s = 60
	member.ordered_heading_deg = 123
	Formation.step(member)
	assert_eq(member.ordered_heading_deg, 123.0)
	assert_true(member.formation_leader == leader)
	member.apply_order(Order.resume_plan())
	Formation.step(member)
	assert_true(member.ordered_heading_deg > 0.0 and member.ordered_heading_deg <= 90.0, "station keeping steers again, for the station abeam, led by the guide's movement")
	member.formation_leader = null


func test_formation_directions_follow_the_guide_but_respect_a_fixed_station() -> void:
	Terrain.clear()
	var axes := Formation.GuideAxes.new()
	for heading in [30.0, 30.0, 275.25, 30.0]:
		var guide := _ship()
		guide.heading_deg = heading
		for axis in [-1.0, 90.0]:
			guide.position += Vector2(3, 4)
			guide.speed_kn += 2.0
			var escort := _ship()
			escort.formation_leader = guide
			escort.formation_axis_deg = axis
			escort.formation_offset = Vector2(4, 6)
			escort.position = Formation.station_for(escort)
			Formation.step(escort, -1.0, axes)
			assert_near(escort.ordered_heading_deg, guide.heading_deg, 0.001, "an escort on station steers with its guide")
			assert_near(escort.ordered_speed_kn, guide.speed_kn, 0.001)


func test_large_patterns_never_reuse_stations() -> void:
	for pattern: String in ["screen", "column", "abreast", "wedge", "dispersed"]:
		var positions: Dictionary = {}
		for i in 96:
			var offset := Formation.offset_for(i, pattern)
			assert_true(not positions.has(offset), "%s station %d is unique" % [pattern, i])
			assert_true(offset.length() > 0)
			positions[offset] = true


func test_formation_cannot_cross_factions_domains_or_create_a_reference_cycle() -> void:
	var a := _ship()
	var b := _ship()
	var enemy := _ship("RED")
	assert_true(not UnitManager.can_accept_order(a, Order.form_up(enemy, Vector2.ONE)))
	b.apply_order(Order.form_up(a, Vector2.ONE))
	assert_true(not UnitManager.can_accept_order(a, Order.form_up(b, Vector2.ONE)))
	assert_true(not UnitManager.can_accept_order(a, Order.form_up(a, Vector2.ONE)))
	b.formation_leader = null
	b.spec.domain = "subsurface"
	assert_true(not Formation.can_join(b, a))


func test_flagship_paces_the_slowest_damaged_consort_and_dead_members_do_not_limit_it() -> void:
	var h := _harness()
	var leader: Unit = h[3]
	var slow := _ship()
	slow.spec.max_speed_kn = 20
	slow.components["propulsion"] = 0.5
	h[0].add_unit(slow)
	slow.apply_order(Order.form_up(leader, Vector2(4, 0)))
	Formation.update_speed_caps(h[0].units)
	assert_near(leader.formation_speed_cap_kn, Formation.stationing_cap(slow))
	assert_true(leader.formation_speed_cap_kn < slow.effective_max_speed(), "with knots in hand for the consort")
	slow.alive = false
	Formation.update_speed_caps(h[0].units)
	assert_eq(leader.formation_speed_cap_kn, INF)
	_clean(h)


func test_losing_a_flagship_promotes_a_surviving_consort_without_cycles() -> void:
	var h := _harness()
	var leader: Unit = h[3]
	var a := _ship()
	var b := _ship()
	a.position = Vector2(4, 0)
	b.position = Vector2(-4, 0)
	h[0].add_unit(a)
	h[0].add_unit(b)
	a.apply_order(Order.form_up(leader, Vector2(4, 0)))
	b.apply_order(Order.form_up(leader, Vector2(-4, 0)))
	leader.alive = false
	Formation.update_speed_caps(h[0].units)
	assert_true(a.formation_leader == null)
	assert_true(b.formation_leader == a)
	assert_near(b.position.distance_to(Formation.station_for(b)), 0)
	_clean(h)


func test_ram_is_self_guided_and_can_answer_with_a_busy_area_defence_channel() -> void:
	var h := _harness()
	var u: Unit = h[3]
	var ram := DataDB.weapon("ram_block2")
	assert_true(not ram.requires_radar_support())
	assert_true(not ram.requires_fire_control_channel())
	var area := WeaponSpec.new()
	area.type = "sam"
	area.guidance = "semi_active_radar"
	var other := _round(u)
	other.id = 901
	var engaged := Weapon.new()
	engaged.spec = area
	engaged.shooter = u
	engaged.intercept_target = other
	h[2].in_flight.append(engaged)
	assert_true(not h[2].channel_available(u, _round(u)))
	u.weapons.append(ram)
	u.magazines[ram.id] = 10
	u.radar_on = false
	var threat := _round(u)
	assert_eq(h[2].launch_interceptor(u, ram, threat, 1, 0), 1)
	assert_eq(h[2].channel_targets(u).size(), 1, "RAM does not occupy a second illumination channel")
	_clean(h)


func test_interceptor_policy_escalates_conserve_when_the_threat_is_urgent() -> void:
	var u := _ship()
	u.defence_policy = "conserve"
	assert_eq(AirDefence.guided_budget(u, 120), 1)
	assert_eq(AirDefence.guided_budget(u, 20), 2)
	u.defence_policy = "balanced"
	assert_eq(AirDefence.guided_budget(u, 120), 2)
	u.defence_policy = "saturation"
	assert_eq(AirDefence.guided_budget(u, 120), 3)


func test_an_unspecified_inertial_terminal_weapon_is_not_magically_vulnerable_to_flares() -> void:
	for id: String in ["kinzhal_family", "oneway_attack_drone"]:
		assert_eq(DataDB.weapon(id).seeker_band(), "none")
	assert_eq(DataDB.weapon("agm_158c_lrasm").seeker_band(), "infrared")


func test_recipe_is_reproducible_and_different_seeds_change_the_mix() -> void:
	var a := ScenarioWorkshop.generate({"seed": 29})
	var b := ScenarioWorkshop.generate({"seed": 29})
	assert_eq(JSON.stringify(a), JSON.stringify(b))
	var c := ScenarioWorkshop.generate({"seed": 31})
	assert_true(JSON.stringify(a["units"]) != JSON.stringify(c["units"]))


func test_generator_uses_the_whole_shared_budget_and_rejects_overflow() -> void:
	for year in [1990, 2027]:
		var recipe := {"year": year, "blue_ships": 285, "red_ships": 2, "blue_subs": 12, "red_subs": 1}
		assert_eq(ScenarioWorkshop.recipe_unit_count(recipe), 300)
		var scenario := ScenarioWorkshop.generate(recipe)
		assert_eq(scenario.units.size(), 300)
		assert_eq(ScenarioWorkshop.validate(scenario), "")
		recipe.blue_ships += 700
		assert_eq(ScenarioWorkshop.recipe_unit_count(recipe), 1000)
		scenario = ScenarioWorkshop.generate(recipe)
		assert_eq(scenario.units.size(), 1000)
		assert_eq(ScenarioWorkshop.validate(scenario), "")
		recipe.red_ships += 1
		assert_true(ScenarioWorkshop.generate(recipe).is_empty())


## The fit an author empties unit by unit in the editor ("loadout": {} on a hull or on a wing
## entry) takes the rounds and nothing else: the airframes, their names and the countermeasures
## are those of the standard fleet.
func test_authored_empty_fits_keep_airframes_names_and_countermeasures() -> void:
	Terrain.clear()
	var standard := ScenarioWorkshop.generate({"blue_ships": 4, "red_ships": 4, "aircraft_per_carrier": 6})
	var emptied: Dictionary = standard.duplicate(true)
	for unit: Dictionary in emptied.units:
		unit["loadout"] = {}
		var spec := DataDB.platform(unit.platform)
		if spec.aircraft_capacity > 0:
			var wing: Array = unit.get("air_wing", ScenarioLoader._default_wing(spec))
			for flight: Dictionary in wing:
				flight["loadout"] = {}
			unit["air_wing"] = wing
	assert_eq(ScenarioWorkshop.validate(emptied), "")
	assert_eq(emptied.objectives, standard.objectives, "emptying magazines is not a change of mission")
	var regular := UnitManager.new()
	var empty := UnitManager.new()
	ScenarioLoader.populate(regular, standard)
	ScenarioLoader.populate(empty, JSON.parse_string(JSON.stringify(emptied)))
	assert_eq(empty.units.size(), regular.units.size())
	assert_true(empty.units.size() > emptied.units.size(), "carriers and escorts retain their aircraft")
	var names := {}
	for i in empty.units.size():
		var unit: Unit = empty.units[i]
		assert_eq(unit.callsign, regular.units[i].callsign)
		assert_true(not names.has(unit.callsign), "numbered fleets have distinct detachment names")
		names[unit.callsign] = true
		assert_true(unit.magazines.is_empty())
		assert_true(unit.sortie_loadout.is_empty())
		assert_eq(unit.decoys, regular.units[i].decoys)
	empty.free()
	regular.free()


## The builder once had a "Start with empty magazines" option that stripped every magazine and
## swapped the victory condition for a 30-minute wait. A recipe that still carries its key builds
## the ordinary armed fleet with the ordinary objectives.
func test_a_recipe_that_still_asks_for_empty_magazines_builds_the_standard_fleet() -> void:
	Terrain.clear()
	var recipe := {"blue_ships": 4, "red_ships": 4, "aircraft_per_carrier": 6}
	var standard := ScenarioWorkshop.generate(recipe)
	recipe["empty_magazines"] = true
	var old := ScenarioWorkshop.generate(recipe)
	assert_eq(old.units, standard.units)
	assert_eq(old.objectives, standard.objectives)
	assert_eq(ScenarioWorkshop.validate(old), "")


func test_magazine_presets_and_multi_squadron_counts_round_trip() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var sc := ScenarioWorkshop.generate({"aircraft_per_carrier": 6})
	var hull: Dictionary = sc.units[0]
	var pid: String = hull.air_wing[0].platform
	hull.air_wing = [{"platform": pid, "callsign": "First"}, {"platform": pid, "callsign": "Second", "count": 2, "loadout": {}}]
	editor.load_dict(sc)
	editor.select_unit(0)
	editor._set_wing_count(pid, 4)
	var wing: Array = editor.scenario.units[0].air_wing
	assert_eq(wing[0], hull.air_wing[0])
	assert_eq(wing[1], {"platform": pid, "callsign": "Second", "count": 3, "loadout": {}})
	editor._set_wing_count(pid, 1)
	assert_eq(editor.scenario.units[0].air_wing, [hull.air_wing[0]])
	editor._set_magazine_preset(true)
	var saved: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(saved.units[0].loadout, {})
	editor._set_magazine_preset(false)
	assert_true(not editor.scenario.units[0].has("loadout"))
	editor.undo()
	assert_eq(editor.scenario.units[0].loadout, {})
	assert_eq(editor.validate(), "")
	editor.free()


func test_builder_opening_distance_preserves_the_standard_start_and_seeded_fleets() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var picker: OptionButton = editor._recipe_popup.find_child("StartingFleetDistance", true, false)
	editor._recipe["blue_ships"] = 48
	editor._recipe["red_ships"] = 48
	var standard := ScenarioWorkshop.generate(editor._recipe)
	assert_eq(standard["units"][0]["position_nm"], [-38.0, -6.0])
	for choice in [1, 2, 0]:
		picker.select(choice)
		picker.item_selected.emit(choice)
		var sc := ScenarioWorkshop.generate(editor._recipe)
		var red: Dictionary = sc["units"].filter(func(u: Dictionary) -> bool: return u["callsign"] == "RED 01")[0]
		var blue_position: Array = sc["units"][0]["position_nm"]
		var red_position: Array = red["position_nm"]
		if choice == 0:
			assert_eq(sc, standard, "returning to Standard restores the complete original recipe")
			assert_eq(red_position, [38.0, 6.0])
		else:
			assert_near(Vector2(blue_position[0], blue_position[1]).distance_to(Vector2(red_position[0], red_position[1])), float(picker.get_item_id(choice)), 0.001)
			assert_eq(sc, ScenarioWorkshop.generate(sc["recipe"]), "same recipe reproduces every position")
			for i in sc["units"].size():
				assert_eq(sc["units"][i]["platform"], standard["units"][i]["platform"], "spacing leaves the seeded fleet mix intact")
	editor.free()


func test_generated_fleets_validate_in_every_theatre_and_both_eras() -> void:
	for region in 4:
		for year in [1990, 2027]:
			var sc := ScenarioWorkshop.generate({"region": region, "year": year, "seed": 29, "coastlines": true})
			assert_eq(ScenarioWorkshop.validate(sc), "", "%d region %d" % [year, region])
			for u: Dictionary in sc["units"]:
				assert_eq(str(u["platform"]).begins_with("cw90_"), year == 1990)


func test_big_recipe_loads_finite_wings_and_unique_surface_stations() -> void:
	Terrain.clear()
	var sc := ScenarioWorkshop.generate({"blue_ships": 32, "red_ships": 32, "blue_carriers": 2, "red_carriers": 2, "aircraft_per_carrier": 16})
	assert_eq(ScenarioWorkshop.validate(sc), "")
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var surface := 0
	for u in um.units:
		if u.spec.domain == "surface":
			surface += 1
		if u.spec.category.contains("carrier"):
			assert_eq(u.embarked.size(), 16)
	assert_eq(surface, 64)
	assert_true(um.units.size() > 128, "escort helicopter detachments are additional actors")
	um.free()


func test_fleet_board_distinguishes_one_selected_escort_from_its_whole_group() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var sim := Simulation.new()
	root.add_child(sim)
	var recipe := {"blue_ships": 48, "red_ships": 1, "blue_carriers": 0, "blue_subs": 0, "red_subs": 0}
	ScenarioLoader.populate(sim.unit_manager, ScenarioWorkshop.generate(recipe))
	var members := sim.unit_manager.get_engageable_units("BLUE")
	var escort := members[1]
	escort.defence_policy = "conserve"
	var board := FleetOperations.new()
	board.simulation = sim
	root.add_child(board)
	var selected: Array = [escort]
	board.selection_requested.connect(func(units: Array) -> void: selected.assign(units))
	board.open_for(selected)
	assert_true(board._list.get_selected_items().is_empty(), "a single escort must not highlight the entire fleet")
	assert_true(board._list.get_item_text(0).contains("1/48 SELECTED"))
	assert_true(board._list.get_item_text(0).contains("MIXED"), "the flagship's policy does not describe this group")
	assert_true(board._receipt.text.contains("1 platform selected"))
	assert_eq(selected, [escort], "opening the board preserves the chart selection")
	board._list.select(0)
	board._list.multi_selected.emit(0, true)
	assert_eq(selected.size(), 48)
	assert_true(not board._list.get_item_text(0).contains("1/48 SELECTED"))
	assert_true(board._receipt.text.contains("48 platforms selected"))
	board.free()
	sim.free()


func test_task_group_search_selects_friendly_ships_and_deck_aircraft_in_a_large_fleet() -> void:
	var um := UnitManager.new()
	ScenarioLoader.populate(um, ScenarioWorkshop.generate({"blue_ships": 48, "red_ships": 48, "blue_carriers": 1, "aircraft_per_carrier": 10}))
	var own := um.get_faction_units("BLUE")
	var ship: Unit = own.filter(func(u: Unit) -> bool: return u.callsign == "BLUE 48")[0]
	var plane: Unit = own.filter(func(u: Unit) -> bool: return u.is_aircraft() and not u.in_flight())[0]
	var map := TacticalMap.new()
	map.unit_manager = um
	map.select_units([ship, plane])
	var panel := UnitPanel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	var roster := panel.roster
	roster.map = map
	var search: LineEdit = panel.find_child("FleetSearch", true, false)
	search.text_changed.emit("  blUe 48  ")
	assert_eq(roster._rows, [ship])
	assert_eq(map.selected, [ship, plane], "typing only filters the roster")
	assert_true(roster.is_selected(0))
	search.text_submitted.emit("blue 48")
	assert_eq(map.selected, [ship], "Enter selects the one matching ship")
	search.text_changed.emit(plane.spec.short_name.to_lower())
	assert_true(roster._rows.has(plane), "class search includes aircraft on deck")
	for u: Unit in roster._rows:
		assert_eq(u.faction, "BLUE")
	var index := roster._rows.find(plane)
	var ctrl := InputEventKey.new()
	ctrl.keycode = KEY_CTRL
	ctrl.pressed = true
	Input.parse_input_event(ctrl)
	Input.flush_buffered_events()
	roster.select(index, false)
	roster.multi_selected.emit(index, true)
	var release := InputEventKey.new()
	release.keycode = KEY_CTRL
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	assert_eq(map.selected, [ship, plane], "Ctrl adds a match to a ship hidden by the query")
	search.text_changed.emit(plane.callsign)
	assert_true(roster._rows.size() > 1, "the carrier wing shares callsign text")
	search.text_submitted.emit(plane.callsign)
	assert_eq(map.selected, [plane], "an exact callsign wins even when other aircraft match the same words")
	map.select_units([ship, plane])
	search.text_changed.emit("missing-contact")
	assert_eq(roster._rows.size(), 0)
	assert_true(roster.is_item_disabled(0), "empty results have no selectable placeholder")
	search.text_submitted.emit("missing-contact")
	assert_eq(map.selected, [ship, plane])
	search.text_changed.emit("")
	assert_eq(roster._rows.size(), own.size())
	assert_true(roster.is_selected(roster._rows.find(ship)) and roster.is_selected(roster._rows.find(plane)))
	map.selection_changed.connect(panel.set_units)
	panel.hide()
	map.select_units([plane])
	panel.show()
	assert_eq(roster.get_selected_items(), PackedInt32Array([roster._rows.find(plane)]), "opening Task Group immediately highlights the chart selection")
	map.select_units([ship])
	assert_eq(roster.get_selected_items(), PackedInt32Array([roster._rows.find(ship)]), "a visible roster follows chart selection without waiting for the status timer")
	search.text = ship.callsign
	search.text_changed.emit(search.text)
	panel.hide()
	panel.show()
	assert_eq(search.text, ship.callsign)
	assert_eq(roster._rows, [ship], "the same engagement keeps its search when the board reopens")
	panel.clear_roster_search()
	assert_eq(search.text, "")
	assert_eq(roster._rows, own, "resetting for an engagement restores every friendly row")
	panel.free()
	map.free()
	um.free()


func test_task_group_locates_the_activated_row_at_its_reported_position() -> void:
	var um := UnitManager.new()
	var host := _ship()
	host.position = Vector2(10, 20)
	var plane := _ship()
	plane.spec = DataDB.platform("usn_helo_mh60r")
	plane.position = Vector2(12, 15)
	plane.home = host
	plane.flight_state = Unit.FlightState.STOWED
	var boat := _ship()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.position = Vector2(20, 30)
	boat.depth_m = 150
	boat.comms_enabled = true
	boat.comms_report = {"position": Vector2(21, 32)}
	for unit: Unit in [host, plane, boat]:
		um.add_unit(unit)
	var map := TacticalMap.new()
	map.unit_manager = um
	map.select_units([host, boat])
	var retained := Track.new()
	retained.position = Vector2(250, -240)
	map.select_track(retained)
	var roster := FleetRoster.new()
	roster.map = map
	(Engine.get_main_loop() as SceneTree).root.add_child(roster)
	roster.filter_by("")
	var plots: Array[Vector2] = []
	roster.unit_located.connect(func(at: Vector2) -> void: plots.append(at))
	roster.item_activated.emit(roster._rows.find(plane))
	plane.flight_state = Unit.FlightState.RECOVERING
	roster.item_activated.emit(roster._rows.find(plane))
	roster.item_activated.emit(roster._rows.find(boat))
	boat.comms_report.clear()
	roster.item_activated.emit(roster._rows.find(boat))
	assert_eq(plots, [host.position, plane.position, Vector2(21, 32)], "deck, approach, and last reported submarine plots each use their own source")
	assert_eq(map.selected, [host, boat])
	assert_eq(map.selected_track, retained)
	roster.free()
	map.free()
	um.free()


func test_hidden_task_group_defers_rendering_and_opens_with_current_selection_roster_and_log() -> void:
	var um := UnitManager.new()
	var first := _ship()
	first.callsign = "First"
	um.add_unit(first)
	var map := TacticalMap.new()
	map.unit_manager = um
	var boards := StatusBoards.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(boards)
	var panel := UnitPanel.new()
	boards.host(Control.new(), StatusBoards.BOARD_ORDERS)
	boards.host(panel, StatusBoards.BOARD_TASK_GROUP)
	boards.host(Control.new(), StatusBoards.BOARD_TRACKS)
	boards.finish_boards()
	panel.roster.map = map
	map.selection_changed.connect(panel.set_units)
	boards.open_board(StatusBoards.BOARD_TASK_GROUP)
	map.select_units([first])
	assert_eq(panel._header.text, first.callsign)
	assert_eq(panel.roster._rows, [first])
	boards.close_boards()
	assert_true(not panel.is_processing() and not panel.roster.is_processing())
	assert_true(not panel._portrait.is_processing() and not panel._bars.is_processing(), "hidden instruments do no work")
	var second := _ship()
	second.callsign = "Second"
	um.add_unit(second)
	map.select_units([second])
	panel.add_event("New fleet report")
	boards.open_board(StatusBoards.BOARD_ORDERS)
	assert_eq(panel._header.text, first.callsign, "opening another board must not render the closed Task Group")
	assert_eq(panel.roster._rows, [first])
	assert_true(not panel._log.text.contains("New fleet report"))
	boards.open_board(StatusBoards.BOARD_TASK_GROUP)
	assert_true(panel.is_processing() and panel.roster.is_processing())
	assert_eq(panel._header.text, second.callsign)
	assert_eq(panel.roster._rows, [first, second])
	assert_eq(panel.roster.get_selected_items(), PackedInt32Array([1]))
	var tabs := panel._log.get_parent() as TabContainer
	tabs.current_tab = 1
	assert_true(panel._log.text.contains("New fleet report"), "the event is available the moment the log becomes visible")
	boards.free()
	map.free()
	um.free()


func test_defence_tab_shows_actual_missile_mode_and_issues_the_intercept_order() -> void:
	var panel := OrdersPanel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	var first := _ship()
	var second := _ship()
	first.auto_air_defence = false
	panel.set_units([first], true)
	assert_true(panel._defence_summary.text.contains("Missile defence MANUAL"))
	var orders: Array = []
	panel.order_requested.connect(func(order: Order) -> void: orders.append(order.type))
	panel._defence_buttons["intercept"].pressed.emit()
	assert_eq(orders, [Order.Type.INTERCEPT])
	panel.set_units([first, second], true)
	assert_true(panel._defence_summary.text.contains("Missile defence MIXED"))
	panel.set_units([second], true)
	assert_true(panel._defence_summary.text.contains("Missile defence AUTO"))
	panel.set_units([], false)
	assert_true(panel._defence_buttons["intercept"].disabled)
	panel._defence_buttons["intercept"].pressed.emit()
	assert_eq(orders.size(), 1)
	panel.free()


func test_reinforcements_are_exported_once_and_do_not_allow_an_early_victory() -> void:
	Terrain.clear()
	var sc := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_carriers": 0, "blue_subs": 0, "red_subs": 0})
	sc["units"][1]["editor_arrival_s"] = 300
	var exported := ScenarioWorkshop.export_scenario(sc)
	assert_eq(exported["events"].size(), 1)
	assert_eq(exported["units"].size(), 1)
	assert_true(exported["objectives"]["victory"][0]["after"].has("waves_arrived_red"))
	var um := UnitManager.new()
	ScenarioLoader.populate(um, exported)
	var mm := MissionManager.new()
	mm.unit_manager = um
	mm.configure(exported)
	mm.tick(0)
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	ScenarioLoader.populate(um, {"units": exported["events"][0]["reinforcements"]})
	mm.tick(300)
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	for u in um.units:
		if u.faction == "RED":
			u.alive = false
	mm.tick(301)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	mm.free()
	um.free()


func test_large_custom_fleet_victory_uses_the_edited_opponent_and_threshold() -> void:
	Terrain.clear()
	var sc := ScenarioWorkshop.generate({"blue_ships": 48, "red_ships": 48, "blue_carriers": 0, "red_carriers": 0, "blue_subs": 0, "red_subs": 0})
	sc["player_faction"] = "RED"
	sc["objectives"]["victory"] = [{"id": "win", "type": "time_elapsed", "seconds": 3600}]
	sc["objectives"]["loss"] = []
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.load_dict(sc)
	editor._objective_kind.select(1)
	editor._objective_kind.item_selected.emit(1)
	editor._max_opponents.value = 3
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(exported["objectives"]["victory"][0]["faction"], "BLUE")
	assert_eq(exported["objectives"]["victory"][0]["max_alive"], 3)
	editor.load_dict(exported)
	assert_eq(int(editor._max_opponents.value), 3)
	assert_true(editor._max_opponents.is_visible_in_tree())
	# A later edit must keep an imported task's explicitly named faction and briefing text.
	exported["objectives"]["victory"][0]["text"] = "Reduce the visiting fleet"
	editor.load_dict(exported)
	editor._max_opponents.value = 2
	exported = JSON.parse_string(editor.to_json())
	assert_eq(exported["objectives"]["victory"][0]["text"], "Reduce the visiting fleet")
	assert_eq(exported["objectives"]["victory"][0]["faction"], "BLUE")
	assert_eq(ScenarioWorkshop.validate(exported), "")
	editor.free()

	var um := UnitManager.new()
	ScenarioLoader.populate(um, exported)
	var mm := MissionManager.new()
	mm.player_faction = "RED"
	mm.unit_manager = um
	mm.configure(exported)
	var opponents := um.get_engageable_units("BLUE")
	assert_eq(opponents.size(), 48)
	for i in 45:
		opponents[i].alive = false
	mm.tick(10)
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	assert_eq(mm.victory_objectives[0].progress(um, 10), "3 remaining · goal 2 or fewer")
	opponents[45].alive = false
	mm.tick(11)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	mm.free()
	um.free()


func test_validator_reports_malformed_imports_and_impossible_fits() -> void:
	assert_true(ScenarioWorkshop.structural_problem({"units": "bad"}) != "")
	assert_true(ScenarioWorkshop.structural_problem({"units": [{"position_nm": [1, "bad"]}]}) != "")
	assert_true(ScenarioWorkshop.structural_problem({"objectives": {"victory": [{"after": "bad"}]}}) != "")
	var sc := ScenarioWorkshop.generate({"blue_carriers": 0})
	sc["units"][0]["platform"] = "usn_ddg_arleigh_burke_iia"
	sc["units"][0]["loadout"] = {"essm_family": 500}
	assert_true(ScenarioWorkshop.validate(sc).contains("VLS"))
	sc["units"][0]["loadout"] = {"not_a_weapon": 1}
	assert_true(ScenarioWorkshop.validate(sc).contains("incompatible"))


func test_objective_cycles_and_missing_units_are_rejected() -> void:
	var sc := ScenarioWorkshop.generate({})
	sc["objectives"]["victory"] = [{"id": "a", "type": "time_elapsed", "after": ["b"]}, {"id": "b", "type": "time_elapsed", "after": ["a"]}]
	assert_true(ScenarioWorkshop.validate(sc).contains("cycle"))
	sc["objectives"]["victory"] = [{"id": "reach", "type": "reach_area", "callsigns": ["missing"]}]
	assert_true(ScenarioWorkshop.validate(sc).contains("missing"))


func test_air_wing_limits_reject_overbooking_but_do_not_double_count_default_detachments() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_carriers": 0, "blue_subs": 0, "red_subs": 0})
	sc["units"][0]["platform"] = "usn_ddg_arleigh_burke_iia"
	sc["units"].append({"platform": "usn_helo_mh60r", "callsign": "Helo", "faction": "BLUE", "home": "BLUE 01"})
	assert_eq(ScenarioWorkshop.validate(sc), "", "the default detachment fills only spare hangar spots")
	sc["units"][0]["air_wing"] = [{"platform": "usn_helo_mh60r", "count": 2}]
	assert_true(ScenarioWorkshop.validate(sc).contains("exceeds"))


func test_import_rejects_non_numeric_rounds_and_task_values_without_runtime_casts() -> void:
	for malformed in [{"units": [{"loadout": {"sm2_family": []}}]}, {"units": [{"air_wing": [{"platform": "usn_fa18e", "count": 1.5}]}]}, {"objectives": {"victory": [{"seconds": "bad"}]}}, {"objectives": {"victory": [{"callsigns": [{}]}]}}, {"map": {"extent_nm": -20}}]:
		assert_true(ScenarioWorkshop.structural_problem(malformed) != "")


func test_an_all_late_player_force_is_rejected_after_wave_export() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	sc["units"][0]["editor_arrival_s"] = 300
	assert_true(ScenarioWorkshop.validate(ScenarioWorkshop.export_scenario(sc)).contains("start"))


func test_authoring_rejects_formation_cycles_enemy_leaders_and_late_flagships() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 2, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	sc["units"][0]["formation_leader"] = "BLUE 02"
	assert_true(ScenarioWorkshop.validate(sc).contains("cycle"))
	sc["units"][0].erase("formation_leader")
	sc["units"][1]["formation_leader"] = "RED 01"
	assert_true(ScenarioWorkshop.validate(sc).contains("friendly"))
	sc["units"][1]["formation_leader"] = "BLUE 01"
	sc["units"][0]["editor_arrival_s"] = 300
	assert_true(ScenarioWorkshop.validate(ScenarioWorkshop.export_scenario(sc)).contains("arrives before"))


func test_coastal_large_recipes_do_not_stack_ships_on_the_same_water_point() -> void:
	for region in 4:
		var sc := ScenarioWorkshop.generate({"region": region, "coastlines": true, "blue_ships": 24, "red_ships": 24})
		assert_eq(ScenarioWorkshop.validate(sc), "")
		var seen: Dictionary = {}
		for u: Dictionary in sc["units"]:
			var p := Vector2(u["position_nm"][0], u["position_nm"][1])
			assert_true(not seen.has(p), "coastal placement has independent stations")
			seen[p] = true
		assert_true(not sc["map"].has("focus_center_nm"), "a template's camera cannot hide the generated fleet")


func test_close_custom_fleets_keep_clearance_on_each_coastline() -> void:
	for region in 4:
		var sc := ScenarioWorkshop.generate({"region": region, "coastlines": true, "opening_separation_nm": 12, "blue_ships": 48, "red_ships": 48})
		assert_eq(ScenarioWorkshop.validate(sc), "", "all units are in water")
		var occupied: Array[Vector2] = []
		for unit: Dictionary in sc["units"]:
			var pos: Array = unit["position_nm"]
			var point := Vector2(pos[0], pos[1])
			assert_true(ScenarioWorkshop._clear_point(point, occupied), "nearby fleets retain spacing between units")
			occupied.append(point)


func test_a_nested_formation_paces_its_slowest_descendant() -> void:
	var h := _harness()
	var root: Unit = h[3]
	var section := _ship()
	var slow := _ship()
	slow.components["propulsion"] = 0.2
	h[0].add_unit(section)
	h[0].add_unit(slow)
	section.apply_order(Order.form_up(root, Vector2(3, -3)))
	slow.apply_order(Order.form_up(section, Vector2(3, -3)))
	Formation.update_speed_caps(h[0].units)
	assert_near(root.formation_speed_cap_kn, Formation.stationing_cap(slow))
	assert_near(section.formation_speed_cap_kn, Formation.stationing_cap(slow))
	_clean(h)


class PictureProbe:
	extends AIController
	var seen: Dictionary = {}
	func _update_unit(u: Unit, _now: float) -> void:
		seen[u] = _inbound_on(u).size()


func test_ai_shared_geometry_preserves_per_ship_visibility_and_forgets_old_picture() -> void:
	var h := _harness()
	var victim: Unit = h[3]
	victim.spec.has_datalink = false
	var sensor := _ship()
	h[0].add_unit(sensor)
	var w := _round(victim)
	h[1].mark_detected("BLUE", w, 0, sensor)
	var ai := PictureProbe.new()
	ai.faction = "BLUE"
	ai.unit_manager = h[0]
	ai.threat_manager = h[1]
	ai.tick(0)
	assert_eq(ai.seen[victim], 0, "a disconnected victim cannot use another ship's detection")
	h[1].mark_detected("BLUE", w, 0, victim)
	ai.tick(1)
	assert_eq(ai.seen[victim], 1)
	h[1].forget(w)
	ai.tick(2)
	assert_eq(ai.seen[victim], 0, "the next cycle must discard the old geometry")
	ai.free()
	_clean(h)


func test_chart_cached_geometry_updates_observer_and_new_detections_while_paused() -> void:
	var h := _harness()
	var victim: Unit = h[3]
	victim.spec.has_datalink = false
	var sensor := _ship()
	h[0].add_unit(sensor)
	var chart := TacticalMap.new()
	chart.unit_manager = h[0]
	chart.threat_manager = h[1]
	chart.player_faction = "BLUE"
	chart.selected = [victim]
	var w := _round(victim)
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 0, "nothing is shown before anyone holds the round")
	h[1].mark_detected("BLUE", w, 0, sensor)
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 1, "a round a consort on the link holds is shown though an unlinked ship is hooked, without advancing time")
	chart.selected = [sensor]
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 1, "and whichever ship is hooked")
	h[1].forget(w)
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 0)
	h[1].mark_detected("BLUE", w, 0, victim)
	chart.selected = [victim]
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 1, "a new detection invalidates geometry even while paused")
	# Spec change (observed information): a dead round vanished at once, seen or not. It goes when
	# somebody watching it saw it end; `close` is what the simulation calls when one does.
	w.phase = Weapon.Phase.DEAD
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 1, "the chart is not told by the round itself")
	h[1].close(w, "ended")
	chart._refresh_threats()
	assert_eq(chart._threats.size(), 0, "a round seen to end goes immediately")
	chart.free()
	_clean(h)


func test_empty_palette_search_cannot_place_a_batch_and_clearing_search_restores_placement() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._place_count.value = 12
	editor._palette_search.text = "no-such-platform"
	editor._palette_search.text_changed.emit(editor._palette_search.text)
	assert_eq(editor._palette.item_count, 0)
	assert_eq(editor.palette_platform, "")
	assert_true(not editor._preview.visible)
	assert_eq(editor._preview.shown_spec(), null)
	assert_true(editor._status.text.contains("No platforms match"))
	var point := editor._chart.w2s(Vector2(20, 20))
	editor._chart._left_down(point)
	assert_eq(editor.scenario.units.size(), 0)
	assert_true(editor._history.is_empty())
	assert_true(editor._status.text.contains("No platforms match"))

	editor._palette_search.clear()
	editor._palette_search.text_changed.emit("")
	assert_true(editor._palette.item_count > 0)
	assert_true(editor._preview.visible)
	assert_eq(editor._preview.shown_spec().id, editor.palette_platform)
	assert_true(editor._status.text.contains(editor._preview.shown_spec().short_name))
	editor._chart._left_down(point)
	assert_eq(editor.scenario.units.size(), 12)
	assert_eq(editor._history.size(), 1)
	for unit: Dictionary in editor.scenario.units:
		assert_eq(unit.platform, editor.palette_platform)
	editor.free()


func test_bulk_placement_counts_waves_reserves_names_and_has_one_undo() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.palette_platform = "usn_ssn_virginia"
	var name := DataDB.platform(editor.palette_platform).short_name + " 1"
	editor.scenario["events"] = [{"at_s": 600, "reinforcements": [{"platform": editor.palette_platform, "callsign": name, "faction": "BLUE", "position_nm": [0, 0]}]}]
	var before := editor.scenario.duplicate(true)
	editor._place_count.value = ScenarioWorkshop.MAX_AUTHORED_UNITS - 1
	editor.place(Vector2(10, 10))
	assert_eq(editor.scenario.units.size(), ScenarioWorkshop.MAX_AUTHORED_UNITS - 1)
	var names := {name: true}
	for unit: Dictionary in editor.scenario.units:
		assert_true(not names.has(unit.callsign), "the batch reserves names across units and authored waves")
		names[unit.callsign] = true
	var complete := editor.scenario.duplicate(true)
	assert_eq(editor.validate(), "", "the inclusive 1000-row limit permits this mission")
	editor._place_count.value = 1
	editor.duplicate_selected()
	assert_eq(editor.scenario, complete)
	assert_true(editor._status.text.contains("0 of 1"))
	assert_eq(editor._history.size(), 1, "a rejected batch does not add an undo step")
	editor.undo()
	assert_eq(editor.scenario, before)
	editor.redo()
	assert_eq(editor.scenario, complete)
	editor.free()


func test_mutually_exclusive_reinforcements_share_slots_and_reserve_all_callsigns() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.palette_platform = "usn_ssn_virginia"
	var short := DataDB.platform(editor.palette_platform).short_name
	var ships := []
	for i in 4:
		ships.append({"platform": editor.palette_platform, "callsign": "%s %d" % [short, i + 1], "faction": "BLUE", "position_nm": [0, i]})
	var event := {"id": "choice", "at_s": 600, "reinforcements": [ships[0]], "variants": [
		{"id": "inherited"}, {"id": "pair", "reinforcements": [ships[1], ships[2]]},
		{"id": "other_pair", "reinforcements": [ships[1], ships[3]]}]}
	editor.scenario.events = [event]
	var slots := ScenarioWorkshop.MAX_AUTHORED_UNITS - 2
	editor._place_count.value = slots
	editor.place(Vector2.ZERO)
	assert_eq(editor.scenario.units.size(), slots)
	assert_eq(editor.scenario.units[0].callsign, "%s 5" % short)
	assert_eq(editor.validate(), "", "the inherited single and the two alternative pairs take two slots together")
	editor._place_count.value = 1
	editor.place(Vector2.ZERO)
	assert_eq(editor.scenario.units.size(), slots)
	assert_true(editor._status.text.contains("0 of 1"))
	editor.scenario.units.append({"platform": editor.palette_platform, "callsign": "Extra", "faction": "BLUE", "position_nm": [1, 1]})
	assert_true(editor.validate().contains("up to %d" % ScenarioWorkshop.MAX_AUTHORED_UNITS))
	editor.scenario.units.pop_back()
	editor.scenario.units[0].callsign = ships[3].callsign
	assert_true(editor.validate().contains("unique callsign"), "an opening unit cannot collide with a variant-only arrival")
	var overridden := {"reinforcements": ships, "variants": [{"id": "empty", "reinforcements": []}]}
	assert_eq(ScenarioWorkshop.authored_roster({"events": [overridden]}).count, 0, "a replaced base wave never arrives")
	for malformed in [{}, [], [null], [{"reinforcements": {}}], [{"reinforcements": [false]}]]:
		assert_true(not ScenarioWorkshop.structural_problem({"events": [{"variants": malformed}]}).is_empty())
	editor.free()


func test_bulk_placement_reports_partial_land_or_deck_capacity_without_adding_any_units() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.palette_platform = "usn_ssn_virginia"
	editor._land.append(Landmass.from_dict({"id": "island", "points_nm": [[1,-1],[3,-1],[3,1],[1,1]]}))
	editor._place_count.value = 2
	editor.place(Vector2.ZERO)
	assert_eq(editor.scenario.units.size(), 0, "the second position falls on land")
	assert_true(editor._status.text.contains("Position 2 is on land"))
	assert_true(editor._history.is_empty())
	editor._land.clear()
	var carrier := DataDB.platform("usn_cvn_nimitz")
	editor.scenario.units.append({"callsign": "Home", "faction": "BLUE", "platform": carrier.id, "position_nm": [0, 0],
		"air_wing": [{"platform": "usn_fighter_fa18e", "count": carrier.aircraft_capacity - 2}, {"platform": "usn_helo_mh60r"}]})
	editor.palette_platform = "usn_fighter_fa18e"
	editor.place(Vector2.ZERO)
	assert_eq(editor.scenario.units.size(), 1, "authored wing reservations leave just one usable slot")
	assert_true(editor._status.text.contains("room for 1"))
	editor._place_count.value = 1
	editor.place(Vector2.ZERO)
	assert_eq(editor.scenario.units.size(), 2)
	assert_eq(editor.scenario.units.back().home, "Home")
	editor.duplicate_selected()
	assert_eq(editor.scenario.units.size(), 2, "clone respects the same capacity")
	editor.free()


func test_roster_finds_an_editable_arrival_and_clones_preserve_its_settings() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var source := editor.scenario.duplicate(true)
	source.units = [{"platform": "usn_ssn_virginia", "callsign": "First", "faction": "BLUE", "position_nm": [0, 0]}]
	source.events = [{"at_s": 600, "editor_wave": true, "reinforcements": [{"platform": "usn_ssn_virginia", "callsign": "Late boat",
		"faction": "RED", "position_nm": [60, 40], "patrol_nm": [[55, 40]], "depth_m": 90}]}]
	editor.load_dict(source)
	editor._open_roster()
	editor._roster_search.text = "late red arrival"
	editor._refresh_roster()
	assert_eq(editor._roster_units.item_count, 1)
	assert_true(not editor._roster_inspect.disabled)
	editor._inspect_roster_unit(0)
	assert_eq(editor.selected_index, 1)
	assert_eq(editor._chart.center, Vector2(60, 40))
	editor._place_count.value = 3
	editor.duplicate_selected()
	assert_eq(editor.scenario.units.size(), 5)
	assert_eq(editor.scenario.units[2].editor_arrival_s, 600.0)
	assert_eq(editor.scenario.units[2].patrol_nm, [[55, 40]])
	assert_eq(editor.scenario.units[2].depth_m, 90)
	assert_near(editor.scenario.units[2].position_nm[0], 62)
	assert_eq(editor._history.size(), 1)
	editor.undo()
	assert_eq(editor.scenario.units.size(), 2)
	editor.free()


func test_finder_combines_chart_number_with_class_and_scope_without_retaining_departures() -> void:
	var um := UnitManager.new()
	var map := TacticalMap.new()
	map.unit_manager = um
	var panel := UnitPanel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	var roster := panel.roster
	roster.map = map
	var counts: Array = []
	roster.count_changed.connect(func(shown: int, total: int) -> void: counts.append([shown, total]))
	var host := _ship()
	host.spec = DataDB.platform("usn_lhd_wasp")
	host.callsign = "USS Bataan"
	var boat := _ship()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.callsign = "USS Hawaii"
	for u: Unit in [host, _ship("RED"), boat]:
		um.add_unit(u)
	for query: String in ["#2", "#0002", " #02 Virginia  HAWaii "]:
		roster.filter_by(query)
		assert_eq(roster._rows, [boat], query)
		assert_true(roster.get_item_text(0).begins_with(map.track_number_text(boat) + "  "))
	for invalid: String in ["#", "#0", "#00002", "#002a", "#-2", "#+2", "#2 Wasp", "#3"]:
		roster.filter_by(invalid)
		assert_true(roster._rows.is_empty() and roster.is_item_disabled(0), invalid)
	roster.filter_by("")
	roster.set_scope(FleetRoster.Scope.BOATS)
	assert_eq(roster._rows, [boat], "a surfaced submarine remains a submarine")
	assert_eq(counts.back(), [1, 2])
	boat.callsign = "Hawaii"
	roster._refresh()
	assert_true(roster.get_item_text(0).ends_with("/  Hawaii"))
	map.select_units([host])
	boat.departed = true
	roster.select_listed()
	assert_eq(map.selected, [host], "no live matches leaves the selection alone")
	assert_eq(counts.back(), [0, 1])
	assert_true(not roster._listings.has(boat))
	panel.hide()
	panel.clear_roster_search()
	panel.show()
	assert_true(not roster.filtered())
	assert_eq(roster._rows, [host])
	assert_eq(counts.back(), [1, 1])
	panel.free()
	map.free()
	um.free()


func test_finder_updates_aircraft_and_rescue_filters_without_changing_the_selection() -> void:
	var um := UnitManager.new()
	var host := _ship()
	host.awaiting_rescue = 8
	var crew := _ship()
	crew.spec = DataDB.platform("uscg_mh60t")
	crew.flight_state = Unit.FlightState.STOWED
	crew.home = host
	var port := _ship()
	port.spec.domain = "land"
	for u: Unit in [host, crew, port]:
		um.add_unit(u)
	var map := TacticalMap.new()
	map.unit_manager = um
	map.select_units([host])
	var roster := FleetRoster.new()
	roster.map = map
	(Engine.get_main_loop() as SceneTree).root.add_child(roster)
	roster.set_scope(FleetRoster.Scope.SHORE)
	assert_eq(roster._rows, [port])
	roster.set_scope(FleetRoster.Scope.PARKED)
	assert_eq(roster._rows, [crew])
	crew.flight_state = Unit.FlightState.AIRBORNE
	crew.rescue_ship = host
	roster._process(0.6)
	assert_eq(roster._rows.size(), 0)
	roster.set_scope(FleetRoster.Scope.FLYING)
	assert_eq(roster._rows, [crew])
	roster.set_scope(FleetRoster.Scope.RESCUE)
	assert_eq(roster._rows, [host, crew])
	assert_true(roster.get_item_text(0).contains("8 WAIT"))
	crew.people_aboard = 8
	crew.rescue_ship = null
	host.awaiting_rescue = 0
	roster._process(0.6)
	assert_eq(roster._rows, [crew])
	assert_true(roster.get_item_text(0).contains("8 ABOARD"))
	assert_eq(map.selected, [host])
	crew.people_aboard = 0
	roster._process(0.6)
	assert_eq(roster._rows.size(), 0)
	roster.free()
	map.free()
	um.free()


func test_paging_large_selection_reports_does_not_change_the_group() -> void:
	var um := UnitManager.new()
	for i in 41:
		var u := _ship()
		u.callsign = "Ship %03d" % (i + 1)
		um.add_unit(u)
	var map := TacticalMap.new()
	map.unit_manager = um
	var panel := UnitPanel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	map.selection_changed.connect(panel.set_units)
	panel.roster.map = map
	panel.roster.set_scope(FleetRoster.Scope.SHIPS)
	um.units[0].alive = false
	panel.roster.select_listed()
	assert_eq(map.selected.size(), 40)
	assert_true(panel._previous.disabled and not panel._next.disabled)
	assert_true(panel._body.text.contains("Ship 002") and not panel._body.text.contains("Ship 041"))
	panel._next.pressed.emit()
	assert_true(panel._body.text.contains("Ship 041") and not panel._body.text.contains("Ship 002"))
	assert_true(not panel._previous.disabled and panel._next.disabled)
	assert_eq(map.selected, um.units.slice(1))
	assert_eq(panel.roster.get_selected_items().size(), 40)
	map.select_units([um.units[2]])
	assert_true(not panel._pages.visible and panel._portrait.visible)
	assert_eq(panel._page, 0)
	panel.free()
	map.free()
	um.free()
