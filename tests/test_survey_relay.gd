extends TestCase
## Fly both routes using ordinary orders and the same released-signal referee as the chart.

const PATH := "res://data/scenarios/survey_relay.json"
const DART := "ex_signal_dart"


func _open() -> Simulation:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(PATH))
	SimClock.set_paused(true)
	return sim


func _unit(sim: Simulation, callsign: String) -> Unit:
	for unit: Unit in sim.unit_manager.units:
		if unit.callsign == callsign:
			return unit
	return null


func _release(sim: Simulation, air: Unit) -> bool:
	assert_true(air.magazine_count(DART) > 0)
	air.consume_magazine(DART, 1)
	return sim.record_survey_mark(air)


func _fly_to_mark(sim: Simulation, route: int) -> void:
	var site := sim.survey_sites()[route]
	var air := _unit(sim, "Swift 1")
	assert_true(sim.unit_manager.issue_order(air, Order.move(site.center)))
	for second in 195:
		SimClock.advance(1)
		if air.position.distance_to(site.center) <= float(site.radius_nm) * 0.9:
			break
	assert_true(_release(sim, air), "An aircraft in the chosen ring sets the handoff")
	assert_eq(sim.survey_sites().size(), 1)
	var boat := _unit(sim, "Survey 1")
	assert_true(sim.unit_manager.issue_order(boat, Order.move(site.center)))
	assert_true(sim.unit_manager.issue_order(boat, Order.set_depth(boat.spec.patrol_depth_m)))


func _land(sim: Simulation) -> void:
	assert_true(sim.unit_manager.issue_order(_unit(sim, "Swift 1"), Order.return_to_base(_unit(sim, "Kite Field"))))


func _finish(sim: Simulation, classic: bool) -> void:
	var task := sim.mission_manager.objective("survey_mark")
	var boat := _unit(sim, "Survey 1")
	while not task.practice_state.get("collected", false) and SimClock.sim_time < 560.0:
		SimClock.advance(1)
	assert_true(task.practice_state.get("collected", false), "Boat arrived and completed its search at %.0f s, position %s, depth %.0f" % [SimClock.sim_time, boat.position, boat.depth_m])
	assert_true(not sim.mission_manager.objective("survey_sample").complete)
	if classic:
		assert_true(not SubmarineComms.connected(boat), "the exercising unit is deep")
		assert_true(sim.unit_manager.issue_order(boat, Order.request_sub_checkin()))
	else:
		assert_true(sim.unit_manager.issue_order(boat, Order.set_depth(Unit.PERISCOPE_DEPTH_M)))
	while sim.mission_manager.result == MissionManager.Result.RUNNING and SimClock.sim_time < 601.0:
		SimClock.advance(1)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY, "Relay ended at %.0f s. Landing %s. Return phase %s. Sample %s." % [SimClock.sim_time, sim.mission_manager.objective("survey_landing").complete, _unit(sim, "Swift 1").flight_state, sim.mission_manager.objective("survey_sample").complete])


func test_inner_route_early_return_and_checkpoint_replay() -> void:
	var sim := _open()
	var boat := _unit(sim, "Survey 1")
	assert_eq(boat.depth_m, 18.0)
	assert_eq(boat.magazines.size(), 0, "No weapons aboard the research boat")
	assert_eq(_unit(sim, "Swift 1").magazines.keys(), [DART])
	assert_true(not _release(sim, _unit(sim, "Swift 1")), "Releasing outside a float has no effect on tasking")
	assert_eq(sim.survey_sites().size(), 2)
	_fly_to_mark(sim, 0)
	assert_true(sim.mission_manager.objective("survey_mark").practice_state.get("received", false), "Crew acknowledged the plotted assignment")
	var snap := sim.capture_snapshot()
	_land(sim)
	_finish(sim, false)
	assert_eq(sim.mission_manager.effectiveness(), 90)
	assert_true(not sim.mission_manager.objective("far_bonus").complete)
	var finish_s := SimClock.sim_time
	assert_eq(sim.restore_snapshot(snap), "")
	assert_eq(sim.survey_sites().size(), 1)
	assert_eq(sim.survey_sites()[0].id, "near")
	assert_eq(_unit(sim, "Swift 1").magazine_count(DART), 0)
	_land(sim)
	_finish(sim, false)
	assert_eq(SimClock.sim_time, finish_s)
	assert_eq(sim.mission_manager.effectiveness(), 90)
	sim.free()


func test_outer_route_second_mark_survives_save_and_shallow_checkin() -> void:
	var sim := _open()
	sim.unit_manager.configure_submarine_comms(sim.player_faction, true)
	_fly_to_mark(sim, 1)
	var air := _unit(sim, "Swift 1")
	var task := sim.mission_manager.objective("survey_mark")
	while not task.practice_state.get("drifted", false) and SimClock.sim_time < 260:
		SimClock.advance(1)
	var site := sim.survey_sites()[0]
	assert_true(str(site.text).contains("drift"), "shifted ring " + str(site))
	assert_true(sim.unit_manager.issue_order(air, Order.move(site.center)))
	for second in 80:
		SimClock.advance(1)
		if air.position.distance_to(site.center) <= float(site.radius_nm):
			break
	assert_true(not _release(sim, air), "A corrected fix keeps the first handoff checkpoint")
	assert_true(task.practice_state.get("updated", false), "second pass at %.0fs: %s (plane) vs %s (ring), state %s" % [SimClock.sim_time, air.position, site.center, task.practice_state])
	var snap := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(snap), "")
	assert_eq(Detection.environment.get("wind_kn"), 15.0)
	assert_true(sim.mission_manager.objective("survey_mark").practice_state.get("updated", false), "corrected fix saved")
	_land(sim)
	_finish(sim, true)
	assert_eq(sim.mission_manager.effectiveness(), 100)
	assert_true(SimClock.sim_time < 575.0, "The second flight leaves time to operate the controls")
	assert_true(MissionManager.assessment_text(sim.mission_manager.assessment()).contains("Outer float bonus 10/10"), "far bonus grade")
	sim.free()


func test_unmarked_route_times_out_without_points() -> void:
	var sim := _open()
	SimClock.advance(600)
	assert_eq(sim.mission_manager.result, MissionManager.Result.DEFEAT)
	assert_eq(sim.mission_manager.effectiveness(), 0)
	sim.free()


func test_a_late_flight_can_retry_the_handoff_from_saved_engagements() -> void:
	var previous_root := SaveGame.root_override
	SaveGame.root_override = "user://survey-test-%s" % Time.get_ticks_usec()
	var main: Main = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._scripted_session = true
	main.start_scenario(PATH)
	assert_eq(main._briefing._primary_action(), main._briefing._plan)
	main._briefing._primary_action().pressed.emit()
	assert_true(SimClock.paused, "The default action leaves time to choose a float")
	var sim := main.simulation
	var site := sim.survey_sites()[0]
	var air := _unit(sim, "Swift 1")
	main.map.select_units([air])
	main._on_move_order_requested(site.center, false)
	while air.position.distance_to(site.center) > float(site.radius_nm) and SimClock.sim_time < 150.0:
		SimClock.advance(1)
	main._release_exercise_signal(air)
	var path := main._survey_handoff_path()
	assert_true(FileAccess.file_exists(path), "Releasing a valid dart through Orders creates an actual save file")
	var handoff_s := SimClock.sim_time
	var boat := _unit(sim, "Survey 1")
	main.map.select_units([boat])
	main._on_move_order_requested(site.center, false)
	assert_true(sim.unit_manager.issue_order(boat, Order.set_depth(boat.spec.patrol_depth_m)))
	var state := sim.mission_manager.objective("survey_mark").practice_state
	while not state.get("collected", false) and SimClock.sim_time < 530:
		SimClock.advance(1)
	assert_true(sim.unit_manager.issue_order(boat, Order.set_depth(18)))
	SimClock.advance(600 - SimClock.sim_time)
	assert_eq(sim.mission_manager.result, MissionManager.Result.DEFEAT)
	assert_eq(sim.mission_manager.effectiveness(), 50, "The sample is credited even when Swift 1 misses the field closing")
	var id := main._survey_handoff_id
	assert_true(main._report._handoff.visible)
	assert_true(not main.load_engagement(path, id + "0").is_empty(), "a different playthrough cannot use this checkpoint")
	assert_eq(sim.mission_manager.result, MissionManager.Result.DEFEAT)
	main._report._handoff.pressed.emit()
	assert_true(SimClock.paused, "retry lands on the original handoff paused")
	assert_eq(main._survey_handoff_id, id)
	assert_eq(SimClock.sim_time, handoff_s)
	assert_eq(sim.mission_manager.result, MissionManager.Result.RUNNING)
	assert_eq(sim.survey_sites()[0].id, "near")
	assert_eq(_unit(sim, "Swift 1").magazine_count(DART), 1)
	assert_true(not sim.mission_manager.objective("survey_sample").complete)
	main.start_scenario(PATH)
	assert_true(main._survey_handoff_id.is_empty(), "a new run cannot offer the previous handoff")
	assert_true(FileAccess.file_exists(path), "starting a new run keeps the earlier checkpoint")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.root_override))
	SaveGame.root_override = previous_root


func test_fresh_weather_changes_drift_and_a_saved_forecast_repeats() -> void:
	var sim := _open()
	sim.variation_seed = 0
	var handoff := sim.capture_snapshot()
	SimClock.advance(210)
	var first_drift := sim.survey_sites()[0]
	assert_true(str(first_drift.text).contains("drift"))
	assert_eq(sim.restore_snapshot(handoff), "")
	assert_true(not str(sim.survey_sites()[0].text).contains("drift"))
	SimClock.advance(210)
	assert_eq(sim.survey_sites()[0], first_drift)
	assert_eq(sim.restore_snapshot(handoff), "")
	sim.variation_seed = 14
	SimClock.advance(210)
	assert_true(not str(sim.survey_sites()[0].text).contains("drift"), "The wind shifts later on this draw")
	SimClock.advance(14)
	assert_true(str(sim.survey_sites()[0].text).contains("drift"))
	assert_true(sim.survey_sites()[0].center != first_drift.center, "A different wind pushes the float in a different direction")
	sim.free()
