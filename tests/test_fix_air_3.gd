extends TestCase
## Review of December 2026: people set back down on the ship they were lifted from are not
## rescued, a lost evacuation field does not hold the computer's freight on the ground, and a
## gated combined task starts its parts' counts when it opens.

var sim: Simulation


func _start(doc: Dictionary, computer := false) -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	sim.ai_plays_player = computer
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://work/fix_air_3.json", doc))


func _finish() -> void:
	sim.unit_manager.clear()
	sim.free()
	sim = null


func _u(callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _rescue_doc() -> Dictionary:
	return {"id": "zz_rescue", "name": "Rescue probe", "player_faction": "BLUE",
		"map": {"extent_nm": 200, "center_nm": [0, 0], "open_water": true},
		"units": [
			{"platform": "shore_air_station", "callsign": "Base", "faction": "BLUE", "position_nm": [-4, 0],
				"heading_deg": 90, "air_wing": [{"platform": "uscg_mh60t", "count": 2, "callsign": "Jayhawk"}]},
			{"platform": "usns_ah_mercy", "callsign": "Mercy", "faction": "BLUE", "position_nm": [3, 0],
				"heading_deg": 40, "speed_kn": 12, "awaiting_rescue": 5, "air_wing": []}],
		"objectives": {"victory": [
			{"type": "people_rescued", "callsigns": ["Mercy"], "count": 4, "id": "safe"},
			{"type": "time_elapsed", "seconds": 18000, "id": "end"}]}}


func _evac_doc(count := 35, type := "usaf_c17a") -> Dictionary:
	return {"id": "zz_evac", "name": "Evac probe", "player_faction": "BLUE",
		"map": {"extent_nm": 150, "center_nm": [0, 0], "open_water": true},
		"units": [
			{"platform": "shore_air_station", "callsign": "West", "faction": "BLUE", "position_nm": [-8, 0],
				"heading_deg": 90, "evacuate_to": "East", "awaiting_evacuation": count, "air_wing": [
					{"platform": type, "count": 2, "callsign": "Lift"}]},
			{"platform": "shore_air_station", "callsign": "East", "faction": "BLUE", "position_nm": [8, 0], "air_wing": []},
			{"platform": "shore_air_station", "callsign": "North", "faction": "BLUE", "position_nm": [0, 10], "air_wing": []}],
		"objectives": {"victory": [
			{"id": "safe", "type": "people_evacuated", "count": count, "callsigns": ["West"]},
			{"id": "watch", "type": "time_elapsed", "seconds": 36000}]}}


func _pick_up(flight: Unit) -> void:
	for i in 200:
		SimClock.advance(5)
		if flight.people_aboard > 0:
			break
	assert_true(flight.people_aboard > 0, "picked up")



func test_people_set_back_down_on_their_own_ship_wait_again() -> void:
	_start(_rescue_doc())
	var ship := _u("Mercy")
	var flight := _u("Jayhawk 1")
	assert_true(sim.unit_manager.issue_order(_u("Base"), Order.rescue("uscg_mh60t", ship)))
	_pick_up(flight)
	assert_eq(ship.awaiting_rescue, 1)
	assert_true(sim.unit_manager.issue_order(flight, Order.return_to_base(ship)))
	SimClock.advance(900)
	assert_eq(flight.home, ship, "the helicopter landed on the ship it lifted them from")
	assert_eq(flight.people_aboard, 0)
	assert_eq(ship.people_rescued, 0, "nobody was landed anywhere safer")
	assert_eq(ship.awaiting_rescue, 5, "all five wait again")
	assert_true(not sim.mission_manager.objective("safe").complete)
	_finish()


func test_a_diversion_to_the_stricken_ship_is_not_a_rescue() -> void:
	_start(_rescue_doc())
	var base := _u("Base")
	var ship := _u("Mercy")
	var flight := _u("Jayhawk 1")
	assert_true(sim.unit_manager.issue_order(base, Order.rescue("uscg_mh60t", ship)))
	_pick_up(flight)
	base.fire = 0.6
	SimClock.advance(900)
	assert_eq(flight.home, ship, "the closed station diverts the flight to the only other deck")
	assert_eq(ship.people_rescued, 0)
	assert_eq(ship.awaiting_rescue, 5)
	_finish()


func test_a_landing_on_another_deck_still_counts() -> void:
	_start(_rescue_doc())
	var ship := _u("Mercy")
	var flight := _u("Jayhawk 1")
	assert_true(sim.unit_manager.issue_order(_u("Base"), Order.rescue("uscg_mh60t", ship)))
	_pick_up(flight)
	SimClock.advance(900)
	assert_eq(flight.home, _u("Base"))
	assert_eq(ship.people_rescued, 4)
	assert_eq(ship.awaiting_rescue, 1)
	_finish()


func test_after_the_squall_does_not_score_people_put_back_aboard_pecos() -> void:
	SimClock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = 7
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://data/scenarios/lifeline_03_squall.json"))
	var cutter := _u("USCGC Bertholf")
	var pecos := _u("USNS Pecos")
	var waiting := pecos.awaiting_rescue
	assert_true(sim.unit_manager.issue_order(cutter, Order.rescue("uscg_mh60t", pecos)))
	var flight: Unit = null
	for a in cutter.embarked:
		if a.rescue_ship == pecos:
			flight = a
	_pick_up(flight)
	assert_true(sim.unit_manager.issue_order(flight, Order.return_to_base(pecos)))
	SimClock.advance(600)
	assert_eq(flight.home, pecos)
	assert_eq(pecos.people_rescued, 0, "people put back aboard Pecos are not landed safely")
	assert_eq(pecos.awaiting_rescue, waiting)
	_finish()


func test_computer_flies_freight_when_the_evacuation_field_is_lost() -> void:
	var doc := _evac_doc(35, "usaf_c17a")
	doc.units[0].airlift_to = "North"
	_start(doc, true)
	_u("East").alive = false
	SimClock.advance(3000)
	assert_true(_u("North").cargo_received > 0, "freight flies although the evacuation route is gone")
	assert_eq(Airlift.waiting(_u("West")), 35)
	_finish()


func test_a_gated_combined_task_counts_only_landings_after_it_opens() -> void:
	var doc := _evac_doc(35)
	doc.objectives.victory = [
		{"id": "gate", "type": "time_elapsed", "seconds": 1200},
		{"id": "both", "type": "all", "after": ["gate"], "of": [
			{"type": "people_evacuated", "count": 3, "callsigns": ["West"]}]},
		{"id": "plain", "type": "people_evacuated", "count": 3, "callsigns": ["West"], "after": ["gate"]},
		{"id": "watch", "type": "time_elapsed", "seconds": 36000}]
	_start(doc)
	var west := _u("West")
	assert_true(sim.unit_manager.issue_order(west, Order.evacuate("usaf_c17a", _u("East"))))
	SimClock.advance(900)
	assert_eq(west.people_evacuated, 32)
	SimClock.advance(400)
	assert_true(sim.mission_manager.objective("gate").complete)
	assert_true(not sim.mission_manager.objective("plain").complete)
	assert_true(not sim.mission_manager.objective("both").complete, "the part must not count the earlier flight")
	assert_true(sim.unit_manager.issue_order(west, Order.evacuate("usaf_c17a", _u("East"))))
	SimClock.advance(900)
	assert_eq(west.people_evacuated, 35)
	assert_true(sim.mission_manager.objective("plain").complete)
	assert_true(sim.mission_manager.objective("both").complete, "three more landed after the gate")
	_finish()


func test_a_part_with_its_own_prerequisite_is_refused() -> void:
	var doc := _evac_doc(35)
	doc.objectives.victory = [
		{"id": "gate", "type": "time_elapsed", "seconds": 100},
		{"id": "both", "type": "all", "of": [
			{"type": "people_evacuated", "count": 3, "callsigns": ["West"], "after": ["gate"]}]},
		{"id": "watch", "type": "time_elapsed", "seconds": 36000}]
	assert_true(MissionObjective.problem(doc.objectives.victory[1]).contains("cannot have its own 'after'"))
	assert_true(ScenarioLoader.refusal(doc) != "", "the mission is refused before it starts")
	doc.objectives.victory[1] = {"id": "both", "type": "all", "after": ["gate"], "of": [
		{"type": "people_evacuated", "count": 3, "callsigns": ["West"]}]}
	assert_eq(MissionObjective.problem(doc.objectives.victory[1]), "")
