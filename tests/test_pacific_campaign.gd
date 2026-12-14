extends TestCase

const FIRST := "res://data/scenarios/lifeline_01_marianas.json"
const SECOND := "res://data/scenarios/lifeline_02_crossdeck.json"
const GUAM := "Andersen Air Force Base"
const SAIPAN := "Saipan International Airport"


func _start(path: String, doc: Dictionary = {}) -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = 2
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path, doc))
	return sim


func _find(sim: Simulation, callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _finish(sim: Simulation) -> void:
	sim.unit_manager.clear()
	sim.free()


func test_airlift_is_a_command_when_the_deck_accepts_the_order() -> void:
	var sim := _start(FIRST)
	var base := _find(sim, GUAM)
	var mm := sim.mission_manager
	assert_eq(mm.orders_given, 0)
	assert_true(not sim.unit_manager.issue_order(base, Order.airlift("usaf_kc46a", _find(sim, SAIPAN))))
	assert_eq(mm.orders_given, 0)
	assert_true(sim.unit_manager.issue_order(base, Order.airlift("usaf_c17a", _find(sim, SAIPAN))))
	assert_eq(mm.orders_given, 1)
	_finish(sim)


func test_unarmed_trial_grades_pace_and_counts_no_damage_to_the_other_team() -> void:
	var sim := _start(FIRST)
	var mm := sim.mission_manager
	var doc := ScenarioLoader.load_file(FIRST)
	doc["pace_par_s"] = 1200
	doc.objectives.victory = [{"id": "finish", "type": "time_elapsed", "seconds": 1000}]
	doc.objectives.loss = [{"id": "deadline", "type": "time_elapsed", "seconds": 3600}]
	for t: int in [1000, 1200, 2400, 3600]:
		mm.configure(doc)
		mm.record_order(_find(sim, "USS Ohio"), Order.move(Vector2.ZERO))
		mm.tick(t)
		var grade := mm.assessment()
		var pace := 20 if t <= 1200 else 10 if t == 2400 else 0
		assert_eq(grade.get("pace", -1), pace)
		assert_eq(grade.attrition, 0)
		assert_eq(grade.percent, (80 + pace) if t < 3600 else 20)
		assert_true(MissionManager.assessment_text(grade).contains("Pace %d/20" % pace))
		assert_true(not MissionManager.assessment_text(grade).contains("Attrition"))
	doc["pace_par_s"] = 4900
	assert_true(ScenarioLoader.refusal(doc).contains("pace"))
	doc["pace_par_s"] = "bad"
	assert_true(ScenarioLoader.refusal(doc).contains("pace"))
	_finish(sim)


func test_a_revised_relay_and_the_reserved_load_round_trip() -> void:
	var sim := _start(FIRST)
	var start := sim.mission_manager.objective("relay").center
	assert_true(sim.unit_manager.issue_order(_find(sim, GUAM), Order.airlift("usaf_c5m", _find(sim, SAIPAN))))
	SimClock.advance(435.0)
	var revised := sim.mission_manager.objective("relay").center
	assert_true(start != revised)
	assert_true(sim.mission_manager.tasking_updates.size() >= 1)
	var save := SimSnapshot.capture(sim)
	assert_eq(sim.restore_snapshot(save), "")
	assert_eq(sim.mission_manager.objective("relay").center, revised)
	assert_eq(_find(sim, SAIPAN).inbound_aircraft.size(), 1)
	assert_eq(sim.mission_manager.orders_given, 1)
	assert_eq(sim.mission_manager.assessment().get("pace", -1), 0)
	_finish(sim)


func test_the_race_officials_never_plot_a_course_for_the_player() -> void:
	for path in [FIRST, SECOND]:
		var sim := _start(path)
		var sub := _find(sim, "USS Ohio" if path == FIRST else "USS Seawolf")
		var gate := sim.mission_manager.objective("relay")
		var original := gate.center
		SimClock.advance(1.0)
		assert_true(sub.waypoints.is_empty())
		assert_eq(sub.patrol_route, [original], "computer commander has an opening leg")
		if path == SECOND:
			assert_true(_find(sim, "USNS Spearhead").waypoints.is_empty())
		assert_true(sim.unit_manager.issue_order(sub, Order.move(original)))
		SimClock.advance(630.0)
		assert_true(gate.center != original)
		assert_eq(sub.patrol_route, [gate.center], "computer commander sees the update")
		assert_eq(sub.waypoints, [original], "the player's order stands until revised")
		_finish(sim)


func test_both_rivals_can_finish_before_timeout_if_left_unopposed() -> void:
	for path in [FIRST, SECOND]:
		var sim := _start(path)
		var deadline := float(sim.mission_manager.objective("deadline").seconds)
		var mm := sim.mission_manager
		while mm.result == MissionManager.Result.RUNNING and SimClock.sim_time < deadline:
			SimClock.advance(30)
		assert_eq(mm.result, MissionManager.Result.DEFEAT)
		assert_true(mm.objective("red_finishes").complete)
		assert_true(not mm.objective("deadline").complete)
		assert_eq(mm.orders_given, 0)
		_finish(sim)


func test_absent_returning_ships_leave_every_required_task_available() -> void:
	var logbook := {"lifeline_01_marianas": {"result": "VICTORY", "best_percent": 89, "campaign_force": {
			"USS Ohio": {"platform": "usn_sub_ohio", "hull": 0.0},
			"USS Blue Ridge": {"platform": "usn_lcc_blue_ridge", "hull": 0.0}}}}
	var doc := CampaignForce.prepare(SECOND, ScenarioLoader.load_file(SECOND), logbook)
	assert_eq(doc.campaign_start.changes.size(), 2)
	assert_eq(ScenarioWorkshop.validate(doc), "")
	var sim := _start(SECOND, doc)
	assert_true(_find(sim, "USS Ohio") == null and _find(sim, "USS Blue Ridge") == null)
	assert_true(_find(sim, "USS Seawolf") != null)
	assert_true(sim.unit_manager.issue_order(_find(sim, "USS Lewis B. Puller"), Order.airlift("usn_cmv22b", _find(sim, "USNS Spearhead"))))
	assert_true(sim.unit_manager.issue_order(_find(sim, "USNS Lewis and Clark"), Order.airlift("usn_cmv22b", _find(sim, "USNS Harvey Milk"))))
	var ship := _find(sim, "USNS Spearhead")
	var boat := _find(sim, "USS Seawolf")
	var mm := sim.mission_manager
	var original := mm.objective("relay").center
	assert_true(sim.unit_manager.issue_order(ship, Order.move(mm.objective("roads").center)))
	assert_true(sim.unit_manager.issue_order(ship, Order.set_speed(24)))
	assert_true(sim.unit_manager.issue_order(boat, Order.move(original)))
	assert_true(sim.unit_manager.issue_order(boat, Order.set_speed(21)))
	SimClock.advance(660)
	assert_true(mm.objective("relay").center != original)
	assert_true(sim.unit_manager.issue_order(boat, Order.move(mm.objective("relay").center)))
	while mm.result == MissionManager.Result.RUNNING and SimClock.sim_time < 3300:
		SimClock.advance(30)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	assert_true(mm.assessment().percent >= 60)
	_finish(sim)
