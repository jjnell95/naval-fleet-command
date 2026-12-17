extends TestCase
## A change to the referee's hidden world cannot update the commander's
## estimate without a new report or a task actually changing state.


func _scenario(name: String) -> Simulation:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://data/scenarios/%s.json" % name))
	SimClock.set_paused(true)
	return sim


func _read(sim: Simulation) -> PackedStringArray:
	var briefing := BriefingPanel.new()
	var mm := sim.mission_manager
	briefing.mission_manager = mm
	briefing.unit_manager = sim.unit_manager
	var out := PackedStringArray()
	for o in mm.victory_objectives:
		out.append(briefing._line(o))
	for o in mm.loss_objectives:
		out.append(briefing._line(o, true))
	briefing.free()
	out.append(MissionReports.summary(mm, sim.unit_manager, SimClock.sim_time))
	out.append(DataDisplay.rows_text(DataDisplay.mission_rows(sim, null)))
	return out


func test_no_enemy_distance_damage_or_survivor_tally_in_the_briefing_or_readout() -> void:
	for scenario: String in ["cold_war_02_barrier", "cold_war_01_convoy", "aegis_bastion", "med_01_tartus", "pacific_02_taiwan_strait"]:
		var sim := _scenario(scenario)
		var mm := sim.mission_manager
		var before := _read(sim)
		var moved := 0
		for u: Unit in sim.unit_manager.units:
			if u.faction != sim.player_faction:
				u.position += Vector2(300, 200)
				u.health = u.spec.health * 0.23
				moved += 1
		assert_true(moved > 0, scenario)
		assert_eq(_read(sim), before, scenario)
		if scenario == "cold_war_02_barrier":
			var barrier: MissionObjective = mm.loss_objectives[1]
			assert_true(barrier.progress(sim.unit_manager, 0).contains("nm to go"), "the referee has the range")
			assert_true(not " ".join(before).contains("nm to go"), "the commander does not")
			var opposing: Array[Unit] = sim.unit_manager.get_faction_units("RED")
			for u: Unit in opposing:
				u.alive = false
			assert_eq(_read(sim), before, "no reported loss and no task completion yet")
		if scenario == "aegis_bastion":
			assert_true(" ".join(before).contains("HNoMS Maud (A 530) 100%"))
			assert_true(not " ".join(before).contains("MV Northern Trader 100%"))
		sim.free()


func test_red_command_cannot_count_the_other_fleet_or_read_its_clock() -> void:
	var sim := _scenario("northern_passage")
	var um := sim.unit_manager
	var reduction := MissionObjective.from_dict({"type": "force_destroyed", "faction": "BLUE", "max_alive": 2})
	var goal := MissionReports.progress(reduction, um, "RED", 0)
	assert_true(goal.contains("goal 2 or fewer") and not goal.contains("remaining"))
	assert_true(MissionReports.progress(reduction, um, "BLUE", 0).contains("remaining"))
	var hold := MissionObjective.from_dict({"type": "hold_area", "callsigns": ["MV Northern Light"], "seconds": 90,
			"chart_label": "Pier", "opposed_by": "RED", "center_nm": [0, 0], "radius_nm": 4})
	hold.contested = true
	hold.held_seconds = 32
	assert_true(MissionReports.progress(hold, um, "BLUE", 40).contains("Contested"))
	var foreign := MissionReports.progress(hold, um, "RED", 40)
	var marks := TacticalMap.objective_marks([hold], [], um, "RED")
	assert_eq(TacticalMap.objective_marks([hold], [], um, "BLUE")[0].text, "Pier · CONTESTED · 0:58")
	assert_true(not marks[0].text.contains("CONTESTED"))
	hold.held_seconds = 11
	hold.contested = false
	assert_eq(TacticalMap.objective_marks([hold], [], um, "RED"), marks)
	assert_eq(MissionReports.progress(hold, um, "RED", 50), foreign)
	hold.complete = true
	assert_eq(MissionReports.progress(hold, um, "RED", 50), "done")
	sim.free()


func test_submarine_progress_uses_the_last_report_until_the_crew_can_check_in() -> void:
	var um := UnitManager.new()
	var boat := Unit.new()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.faction = "BLUE"
	boat.callsign = "Test boat"
	boat.health = boat.spec.health
	boat.position = Vector2(10, 0)
	boat.comms_enabled = true
	boat.depth_m = 120
	um.add_unit(boat)
	SubmarineComms.initialize(boat, 0)
	var health := MissionObjective.from_dict({"type": "unit_lost", "callsigns": ["Test boat"]})
	var arrival := MissionObjective.from_dict({"type": "reach_area", "callsigns": ["Test boat"], "center_nm": [0, 0], "radius_nm": 2})
	boat.health *= .54
	boat.position = Vector2(2.5, 0)
	assert_eq(MissionReports.progress(health, um, "BLUE", 1), "Test boat 100% at last report")
	assert_eq(MissionReports.progress(arrival, um, "BLUE", 1), "8.0 nm to go · last report")
	boat.alive = false
	assert_eq(MissionReports.progress(arrival, um, "BLUE", 1), "8.0 nm to go · last report")
	var wide := MissionObjective.from_dict({"type": "hold_area", "faction": "BLUE", "seconds": 800})
	assert_eq(MissionReports.progress(wide, um, "BLUE", 1), "awaiting station report")
	boat.alive = true
	boat.comms_report.clear()
	assert_eq(MissionReports.progress(health, um, "BLUE", 1), "Test boat awaiting check-in")
	assert_eq(MissionReports.progress(arrival, um, "BLUE", 1), "awaiting position report")
	boat.depth_m = 10
	assert_eq(MissionReports.progress(health, um, "BLUE", 1), "Test boat 54%")
	assert_eq(MissionReports.progress(arrival, um, "BLUE", 1), "0.5 nm to go")
	um.free()


func test_group_arrival_shows_the_next_required_ship_and_skips_parked_aircraft() -> void:
	var sim := _scenario("northern_passage")
	var um := sim.unit_manager
	var task := MissionObjective.from_dict({"type": "reach_area", "faction": "BLUE", "count": 2, "center_nm": [0, 0], "radius_nm": 1})
	var ships := um.get_engageable_units("BLUE")
	for u: Unit in um.get_faction_units("BLUE"):
		u.position = Vector2(8, 0) if u.is_engageable() else Vector2.ZERO
	ships[0].position = Vector2.ZERO
	assert_eq(MissionReports.progress(task, um, "BLUE", 0), "1 / 2 inside · next 7.0 nm")
	ships[1].position = Vector2(1.04, 0)
	assert_eq(MissionReports.progress(task, um, "BLUE", 0), "1 / 2 inside · next <0.1 nm")
	ships[1].position = Vector2.ZERO
	assert_eq(MissionReports.progress(task, um, "BLUE", 0), "2 / 2 inside")
	sim.free()


func test_current_assignment_prefers_available_required_work_and_no_empty_parentheses() -> void:
	var mm := MissionManager.new()
	var um := UnitManager.new()
	mm.configure({"objectives": {"victory": [
		{"type": "all", "id": "extra", "text": "Optional call", "optional": true},
		{"type": "all", "id": "after", "text": "Return home", "after": ["gate"]},
		{"type": "all", "id": "gate", "text": "Report in", "phase_only": true},
	]}})
	assert_eq(MissionReports.summary(mm, um, 1), "Report in")
	mm.objective("gate").complete = true
	mm.objective("after").unlocked = true
	assert_eq(MissionReports.summary(mm, um, 1), "Return home")
	mm.objective("after").complete = true
	assert_eq(MissionReports.summary(mm, um, 1), "Bonus · Optional call")
	mm.objective("extra").complete = true
	assert_eq(MissionReports.summary(mm, um, 1), "objectives complete")
	mm.free()
	um.free()


func test_reopening_the_briefing_leads_with_current_orders_and_keeps_the_original_plan() -> void:
	var sim := _scenario("cold_war_02_barrier")
	var mm := sim.mission_manager
	var panel := BriefingPanel.new()
	panel.mission_manager = mm
	panel.unit_manager = sim.unit_manager
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	panel.configure(sim.scenario_name, "", "", {}, sim.scenario)
	panel.set_mode(true)
	var opening := panel._body.get_parsed_text()
	assert_true(opening.find("OPENING ORDERS") >= 0)
	assert_true(opening.find("OPENING ORDERS") < opening.find("SUCCESS CONDITIONS"))
	mm.apply_update({}, 300.0, "Earlier message from command")
	mm.apply_update({"briefing": "Cover the return"}, 86404.0, "A revised [task] from command")
	panel.set_mode(false)
	var live := panel._body.get_parsed_text()
	assert_true(live.find("LATEST ORDERS") >= 0)
	assert_true(live.find("A revised [task] from command") > live.find("LATEST ORDERS"))
	assert_true(live.find("SUCCESS CONDITIONS") > live.find("A revised [task] from command"))
	assert_true(live.find("PROTECT AGAINST") > live.find("SUCCESS CONDITIONS"))
	assert_true(live.find("Earlier message from command") > live.find("PROTECT AGAINST"))
	assert_true(live.find("OPENING ORDERS") > live.find("Earlier message from command"))
	assert_true(live.contains("1990-09-17 01:10:04Z"), "use the full watch date across midnight")
	assert_eq(live.count("A revised [task] from command"), 1)
	assert_eq(panel._intent.text, "Cover the return")
	panel.free()
	sim.free()


func test_live_score_cannot_reveal_hidden_enemy_damage_or_conduct_adjustments() -> void:
	var sim := _scenario("cold_war_02_barrier")
	var mm := sim.mission_manager
	var reports := PackedStringArray()
	var before := mm.command_estimate(reports)
	assert_eq(before.percent, 20)
	for u: Unit in sim.unit_manager.units:
		if u.faction == "RED":
			u.health *= .21
	var full := mm.assessment()
	assert_eq(full.percent, 36, "the referee still scores actual damage")
	mm.civilian_incidents.append({"callsign": "Unreported incident"})
	mm.own_fire_hits += 1
	mm.rounds_spent["1"] = 999999
	mm.screen_s = 12
	mm.screen_short_s = 10
	assert_eq(mm.command_estimate(reports), before)
	var adjusted := mm.assessment()
	assert_true(adjusted.percent < full.percent)
	assert_true(adjusted.civilian > 0 and adjusted.own_fire > 0 and adjusted.economy > 0 and adjusted.screen > 0)
	assert_true(MissionManager.assessment_text(before).contains("Attrition pending"))
	mm.pace_par_s = 3600
	assert_true(MissionManager.assessment_text(mm.command_estimate(reports)).contains("Pace pending"))
	assert_true(MissionManager.assessment_text(mm.assessment()).contains("Pace 0/20"))
	sim.free()


func test_force_estimate_waits_for_a_silent_boat_to_report() -> void:
	var mm := MissionManager.new()
	var um := UnitManager.new()
	mm.unit_manager = um
	var boat := Unit.new()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.faction = "BLUE"
	boat.callsign = "Virginia"
	boat.comms_enabled = true
	boat.depth_m = 120
	boat.opening_hull = .8
	boat.health = boat.spec.health * boat.opening_hull
	um.add_unit(boat)
	var reports := PackedStringArray()
	boat.health *= .5
	assert_eq(mm.command_estimate(reports).force, 20.0, "without a check-in use the starting condition")
	SubmarineComms.initialize(boat, 0)
	boat.health = 0
	assert_near(mm.command_estimate(reports).force, 10.0, .01, "last known loss during this mission")
	boat.depth_m = SubmarineComms.DEPTH_M
	assert_eq(mm.command_estimate(reports).force, 0.0, "on the link, take the report")
	boat.depth_m = 120
	boat.alive = false
	assert_near(mm.command_estimate(reports).force, 10.0)
	assert_eq(mm.assessment().force, 0.0)
	reports.append(boat.callsign)
	assert_eq(mm.command_estimate(reports).force, 0.0, "a witnessed loss counts")
	mm.free()
	um.free()
