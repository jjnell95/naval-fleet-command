extends TestCase
## The last Pacific Lifeline operation stays playable with no carryover help.

const PATH := "res://data/scenarios/lifeline_03_squall.json"
const FERRY := "USNS Choctaw County"
const GUAM := "Andersen Air Force Base"
const CUTTER := "USCGC Bertholf"


func _start(doc: Dictionary = {}, computer := false) -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = 2
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(PATH, doc))
	return sim


func _find(sim: Simulation, callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _finish(sim: Simulation) -> void:
	sim.unit_manager.clear()
	sim.free()


func _until_result(sim: Simulation) -> void:
	while sim.mission_manager.result == MissionManager.Result.RUNNING and SimClock.sim_time < 3600:
		SimClock.advance(15)


func test_the_late_call_arrives_on_a_saved_watch_and_the_rival_can_finish_first() -> void:
	var sim := _start()
	assert_eq(ScenarioWorkshop.validate(sim.scenario), "")
	SimClock.advance(210.25)
	assert_eq(_find(sim, FERRY), null)
	var saved := SimSnapshot.capture(sim)
	SimClock.advance(260)
	assert_eq(_find(sim, FERRY).awaiting_rescue, 4)
	var at := _find(sim, FERRY).position
	assert_eq(sim.restore_snapshot(saved), "")
	SimClock.advance(260)
	assert_eq(_find(sim, FERRY).position, at)
	assert_eq(_find(sim, FERRY).awaiting_rescue, 4)
	_until_result(sim)
	var mm := sim.mission_manager
	assert_eq(mm.result, MissionManager.Result.DEFEAT)
	assert_true(mm.objective("red_finishes").complete)
	assert_true(not mm.objective("deadline").complete)
	assert_eq(mm.orders_given, 0)
	assert_eq(_find(sim, FERRY).people_rescued, 0)
	_finish(sim)


func test_rescue_and_mercy_can_win_together_without_returning_ship_or_its_aircraft() -> void:
	var logbook := {"lifeline_02_crossdeck": {"result": "VICTORY", "best_percent": 93, "campaign_force": {
		"USS Lewis B. Puller": {"platform": "usn_esb_puller", "hull": 0.0}}}}
	var incomplete := CampaignForce.prepare(PATH, ScenarioLoader.load_file(PATH), logbook)
	assert_true(incomplete.campaign_start.changes.is_empty(), "A single out-of-sequence result cannot change the fleet")
	logbook["lifeline_01_marianas"] = {"result": "VICTORY", "best_percent": 86}
	var doc := CampaignForce.prepare(PATH, ScenarioLoader.load_file(PATH), logbook)
	assert_eq(doc.campaign_start.changes.size(), 1)
	assert_eq(ScenarioWorkshop.validate(doc), "")
	var sim := _start(doc)
	assert_eq(_find(sim, "USS Lewis B. Puller"), null)
	var mm := sim.mission_manager
	var host := _find(sim, CUTTER)
	var mercy := _find(sim, "USNS Mercy")
	var um := sim.unit_manager
	assert_true(um.issue_order(mercy, Order.move(mm.objective("roads").center)))
	assert_true(um.issue_order(mercy, Order.set_speed(16)))
	assert_true(um.issue_order(_find(sim, "USS Wasp"), Order.rescue("usmc_ch53k", _find(sim, "USNS Alan Shepard"))))
	assert_true(um.issue_order(host, Order.rescue("uscg_mh60t", _find(sim, "USNS Pecos"))))
	SimClock.advance(200)
	assert_true(um.issue_order(host, Order.rescue("uscg_mh65e", _find(sim, "USNS Pecos"))))
	SimClock.advance(260)
	assert_true(um.issue_order(_find(sim, GUAM), Order.rescue("usaf_hh60w", _find(sim, FERRY))))
	_until_result(sim)
	for id in ["oiler", "stores", "transport", "roads"]:
		assert_true(mm.objective(id).complete, id)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	assert_true(mm.assessment().percent >= 60)
	assert_true(mm.assessment().pace > 0)
	assert_eq(mm.orders_given, 6)
	_finish(sim)


func test_automatic_crews_receive_the_late_call_and_land_all_eighteen() -> void:
	var sim := _start({}, true)
	_until_result(sim)
	assert_eq(_find(sim, "USNS Pecos").people_rescued, 6)
	assert_eq(_find(sim, "USNS Alan Shepard").people_rescued, 8)
	assert_eq(_find(sim, FERRY).people_rescued, 4)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY)
	_finish(sim)
