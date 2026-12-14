extends TestCase
## A single helicopter serves two decks in succession. The saved booking,
## turnaround and rescue count must follow it to its new home.

const RELAY := "res://data/scenarios/arctic_01_ice_edge.json"
const STORIS := "USCGC Storis (WAGB 21)"
const HEALY := "USCGC Healy (WAGB 20)"
const BERTHOLF := "USCGC Bertholf (WMSL 750)"
const DIVE := "res://data/scenarios/arctic_02_soundings.json"
const ALVIN := "HOV Alvin"
const ATLANTIS := "R/V Atlantis (AGOR 25)"
const STAR := "USCGC Polar Star (WAGB 10)"
const AIRPORT := "Svalbard Airport"
const JAYHAWK := "uscg_mh60t"


func _start(path: String, computer := false, seed_index := 2) -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = seed_index
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path))
	assert_eq(ScenarioWorkshop.validate(sim.scenario), "")
	return sim


func _find(sim: Simulation, callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _finish(sim: Simulation) -> void:
	sim.unit_manager.clear()
	sim.free()


func _result(sim: Simulation) -> void:
	while sim.mission_manager.result == MissionManager.Result.RUNNING and SimClock.sim_time < 4800:
		SimClock.advance(15.0)


func test_relay_restores_a_spent_load_and_allows_a_second_job_on_the_new_deck() -> void:
	var sim := _start(RELAY)
	var um := sim.unit_manager
	var ship := _find(sim, STORIS)
	var station := sim.mission_manager.objective("relay").center
	assert_true(um.issue_order(ship, Order.move(station)))
	assert_true(um.issue_order(_find(sim, HEALY), Order.airlift(JAYHAWK, ship)))
	SimClock.advance(540.25)
	assert_eq(ship.cargo_received, 1)
	assert_eq(ship.embarked.size(), 1)
	var snapshot := sim.capture_snapshot()
	SimClock.advance(300.0)
	var revised := sim.mission_manager.objective("relay").center
	assert_true(station != revised)
	assert_eq(sim.restore_snapshot(snapshot), "")
	ship = _find(sim, STORIS)
	var aircraft := ship.embarked[0]
	assert_eq(aircraft.home, ship)
	assert_eq(aircraft.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(aircraft.airlift_cargo, 0)
	assert_true(_find(sim, HEALY).embarked.is_empty())
	var crew := _find(sim, BERTHOLF)
	assert_true(not um.issue_order(ship, Order.rescue(JAYHAWK, crew)))
	SimClock.advance(300.0)
	assert_eq(sim.mission_manager.objective("relay").center, revised)
	assert_true(um.issue_order(ship, Order.move(revised)))
	assert_true(um.issue_order(ship, Order.set_speed(15.0)))
	while aircraft.flight_state == Unit.FlightState.TURNAROUND and SimClock.sim_time < 3100:
		SimClock.advance(10.0)
	assert_true(um.issue_order(ship, Order.rescue(JAYHAWK, crew)))
	_result(sim)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY)
	assert_true(sim.mission_manager.assessment().percent >= 60)
	assert_eq(aircraft.completed_sorties, 2)
	assert_eq(crew.people_rescued, 4)
	assert_eq(ship.cargo_received, 1)
	_finish(sim)


func test_red_can_win_ice_edge_before_timeout_if_the_player_leaves_the_bridge() -> void:
	var sim := _start(RELAY)
	_result(sim)
	assert_eq(sim.mission_manager.orders_given, 0)
	assert_eq(sim.mission_manager.result, MissionManager.Result.DEFEAT)
	assert_true(sim.mission_manager.objective("red_finishes").complete)
	assert_true(not sim.mission_manager.objective("deadline").complete)
	_finish(sim)


func test_automated_ice_edge_follows_the_revised_station_and_collects_four_people() -> void:
	var sim := _start(RELAY, true, 13)
	_result(sim)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY)
	assert_eq(_find(sim, STORIS).cargo_received, 1)
	assert_eq(_find(sim, BERTHOLF).people_rescued, 4)
	_finish(sim)


func test_computer_science_party_completes_both_samples_and_the_air_rescue() -> void:
	var sim := _start(DIVE, true)
	_result(sim)
	for key in ["shallow", "deep", "recovery", "crew"]:
		assert_true(sim.mission_manager.objective(key).complete, key)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY)
	_finish(sim)


func test_dive_requires_player_commands_and_a_continuous_sample_at_each_depth() -> void:
	var sim := _start(DIVE)
	SimClock.advance(30.0)
	var boat := _find(sim, ALVIN)
	assert_eq(boat.ordered_depth_m, 0.0)
	assert_eq(sim.mission_manager.orders_given, 0)
	var mm := sim.mission_manager
	var um := sim.unit_manager
	assert_true(um.issue_order(boat, Order.move(mm.objective("shallow").center)))
	assert_true(um.issue_order(boat, Order.set_speed(3.0)))
	assert_true(um.issue_order(boat, Order.set_depth(60.0)))
	assert_true(um.issue_order(_find(sim, ATLANTIS), Order.move(mm.objective("recovery").center)))
	SimClock.advance(350.0)
	assert_true(um.issue_order(_find(sim, AIRPORT), Order.rescue("usaf_hh60w", _find(sim, STAR))))
	while mm.objective("shallow").held_seconds < 60.0 and SimClock.sim_time < 2200:
		SimClock.advance(10.0)
	var hold := mm.objective("shallow").held_seconds
	assert_true(hold >= 60.0 and hold < 180.0)
	var here := sim.capture_snapshot()
	assert_true(um.issue_order(boat, Order.set_depth(200.0)))
	SimClock.advance(60.0)
	assert_eq(mm.objective("shallow").held_seconds, 0.0)
	assert_true(not mm.objective("deep").unlocked)
	assert_eq(sim.restore_snapshot(here), "")
	boat = _find(sim, ALVIN)
	mm = sim.mission_manager
	assert_near(mm.objective("shallow").held_seconds, hold, 0.001)
	assert_eq(mm.objective("shallow").sample_depth_m, 60)
	var panel := DataDisplay.rows_text(DataDisplay.unit_rows(boat))
	assert_true(panel.contains("60 m") and panel.contains("197 FT"), panel)
	assert_true(mm.objective("shallow").progress(um, SimClock.sim_time).contains("60 m"))
	SimClock.advance(175.0)
	assert_true(mm.objective("shallow").complete and mm.objective("deep").unlocked)
	assert_eq(boat.ordered_depth_m, 60.0, "automatic crew does not dive for the human")
	assert_eq(mm.objective("deep").held_seconds, 0.0)
	assert_true(um.issue_order(boat, Order.set_depth(200.0)))
	_result(sim)
	assert_true(mm.objective("deep").complete and mm.objective("crew").complete)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	assert_true(mm.assessment().percent >= 60)
	_finish(sim)


func test_sampling_station_is_tied_to_one_scientific_platform() -> void:
	var sc := ScenarioLoader.load_file(DIVE)
	var station: Dictionary = sc.objectives.victory[0]
	for invalid in [null, "60", NAN, INF, 0, -1, 60.5, 150, 500, 1e30]:
		assert_true(not MissionObjective.problem(station.merged({"sample_depth_m": invalid}, true)).is_empty())
	for fields in [{"opposed_by": "RED"}, {"count": 2}, {"callsigns": []}, {"callsigns": [" "]}, {"radius_nm": 0}, {"type": "reach_area"}, {"seconds": 0}]:
		assert_true(not MissionObjective.problem(station.merged(fields, true)).is_empty())
	station.callsigns = [ATLANTIS]
	assert_true(ScenarioWorkshop.validate(sc).contains("research craft"))
	assert_true(ScenarioLoader.refusal(sc).contains("research craft"))
	station.callsigns = [ALVIN]
	var wrong := station.merged({"callsigns": [ATLANTIS]}, true)
	sc.objectives.victory.append({"type": "any", "of": [wrong]})
	assert_true(ScenarioLoader.refusal(sc).contains("research craft"))
	sc.objectives.victory.pop_back()
	var first: Dictionary = sc.events[0].ai[0]
	first.units = [ATLANTIS]
	assert_true(ScenarioLoader.refusal(sc).contains("research craft"))
	first.units = [ALVIN]
	sc.events.append({"variants": [{"id": "missed", "objectives": {"update": {"shallow": {"callsigns": [ATLANTIS]}}}}]})
	assert_true(ScenarioLoader.refusal(sc).contains("research craft"))
	sc.events.pop_back()
	assert_eq(ScenarioWorkshop.validate(sc), "")


func test_editor_keeps_ordinary_holds_and_samples_distinct() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	assert_true(editor.load_dict(ScenarioLoader.load_file(DIVE)))
	editor._task_index = 0
	editor._sync_task()
	assert_true(editor._sample_depth.visible and not editor._contest.visible)
	assert_eq(editor._sample_depth.get_selected_id(), 60)
	editor._sample_depth.item_selected.emit(2)
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	assert_eq(exported.objectives.victory[0].sample_depth_m, 200)
	editor.undo()
	assert_eq(editor._sample_depth.get_selected_id(), 60)
	editor._sample_depth.item_selected.emit(0)
	assert_true(editor._contest.visible)
	assert_true(not editor.scenario.objectives.victory[0].has("sample_depth_m"))
	editor._sample_depth.item_selected.emit(1)
	editor._scope.item_selected.emit(0)
	assert_true(not editor.scenario.objectives.victory[0].has("sample_depth_m"))
	assert_true(not editor._sample_depth.visible)
	editor.undo()
	assert_eq(editor._sample_depth.get_selected_id(), 60)
	editor._objective_kind.select(2)
	editor._apply_objective()
	assert_true(not editor.scenario.objectives.victory[0].has("sample_depth_m"))
	editor.free()
