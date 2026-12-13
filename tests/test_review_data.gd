extends TestCase
## Scenario data and mission bookkeeping found in review: a landing task gated behind another task
## counts only landings made after it unlocks, and a player ship given a route sails it.


func _load(id: String) -> Simulation:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://data/scenarios/%s.json" % id))
	SimClock.set_paused(true)
	return sim


func _unit(sim: Simulation, callsign: String) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


## A field, a transport already airborne, a gate to fly through and a landing asked for after it.
const GATED_LANDING := {"id": "gated_landing_test", "name": "Gated landing", "player_faction": "BLUE", "seed": 7,
	"units": [
		{"platform": "shore_air_station", "callsign": "North Field", "faction": "BLUE", "position_nm": [10, 1]},
		{"platform": "uscg_hc130j", "callsign": "Rescue 1", "faction": "BLUE", "position_nm": [-5, 2], "speed_kn": 200, "loadout": {}}],
	"objectives": {"victory": [
		{"id": "gate", "type": "reach_area", "callsigns": ["Rescue 1"], "center_nm": [1, 0], "radius_nm": 1.45, "text": "Fly Rescue 1 through the gate"},
		{"id": "landing", "type": "aircraft_recovered", "callsigns": ["Rescue 1"], "facility": "airfield", "after": ["gate"],
			"text": "Land Rescue 1 at North Field after passing the gate"}],
		"loss": [{"id": "lost", "type": "unit_lost", "callsigns": ["Rescue 1"], "text": "Rescue 1 was lost"}]}}


func _load_dict(scenario: Dictionary) -> Simulation:
	var path := "user://review-data-test-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(scenario))
	file.close()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path))
	DirAccess.remove_absolute(path)
	SimClock.set_paused(true)
	return sim


## The transport lands at the field before the gate, then flies through the gate. The earlier
## landing must not finish "land after passing the gate" while it is still airborne.
func test_a_landing_before_the_gate_does_not_complete_the_landing_after_it() -> void:
	assert_eq(ScenarioWorkshop.validate(GATED_LANDING.duplicate(true)), "")
	var sim := _load_dict(GATED_LANDING)
	var mm := sim.mission_manager
	var transport := _unit(sim, "Rescue 1")
	assert_true(transport.airborne())
	var gate := mm.objective("gate")
	var landing := mm.objective("landing")
	# A completed landing at the field before the gate, as the aircraft's own record keeps it.
	transport.completed_sorties = 1
	transport.completed_sorties_by_facility = {"airfield": 1}
	SimClock.advance(1.0)
	assert_true(not landing.unlocked and not landing.complete, "the landing task waits for the gate")
	transport.position = gate.center
	SimClock.advance(1.0)
	assert_true(gate.complete, "Rescue 1 is through the gate")
	assert_true(landing.unlocked, "the landing task is open after the gate")
	assert_true(not landing.complete, "a landing made before the gate does not count")
	assert_eq(mm.result, MissionManager.Result.RUNNING, "the mission is not won with the transport airborne")
	# The baseline is saved with the objective, so a reloaded engagement keeps waiting too.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(landing.progress_state()))
	var restored := MissionObjective.from_dict({"id": "landing", "type": "aircraft_recovered",
			"callsigns": ["Rescue 1"], "facility": "airfield", "after": ["gate"]})
	restored.restore_progress(saved)
	assert_true(restored.unlocked)
	assert_true(not restored.evaluate(sim.unit_manager, SimClock.sim_time), "a restored task still discounts the earlier landing")
	# A landing after the gate completes it.
	transport.completed_sorties = 2
	transport.completed_sorties_by_facility = {"airfield": 2}
	SimClock.advance(1.0)
	assert_true(landing.complete, "a landing after the gate completes the task")
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	sim.free()


## A player unit is not driven by the AI, so a route it should sail has to be an opening order.
func test_no_shipped_player_unit_has_a_route_it_does_not_sail() -> void:
	var dir := DirAccess.open("res://data/scenarios")
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var sc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/" + file))
		var player := str(sc.get("player_faction", "BLUE"))
		for u: Dictionary in sc.get("units", []):
			if u.has("patrol_nm") and str(u.get("faction", "")) == player:
				assert_true(bool(u.get("follow_route", false)), "%s: player unit %s has patrol_nm but no follow_route" % [file, u.get("callsign", "?")])


## A player ship on a route circuit keeps sailing it: USS Spruance walks her picket line south of
## Iceland out and back for an hour and is still on it, neither stopped at one end nor wandering.
func test_a_player_ship_on_a_route_circuit_keeps_to_it() -> void:
	var sim := _load("cold_war_02_barrier")
	var picket := _unit(sim, "USS Spruance (DD 963)")
	var data: Dictionary = {}
	for u: Dictionary in sim.scenario.units:
		if u.callsign == picket.callsign:
			data = u
	assert_true(bool(data.get("route_circuit", false)) and data.patrol_nm.size() == 2, "the scenario still gives her a two-point circuit")
	var a := Vector2(data.patrol_nm[0][0], data.patrol_nm[0][1])
	var b := Vector2(data.patrol_nm[1][0], data.patrol_nm[1][1])
	assert_true(picket.has_route(), "the picket starts on her line")
	var start := picket.position
	var off_line := 0.0
	var furthest := 0.0
	for minute in 60:
		SimClock.advance(60.0)
		off_line = maxf(off_line, picket.position.distance_to(Geometry2D.get_closest_point_to_segment(picket.position, a, b)))
		furthest = maxf(furthest, picket.position.distance_to(start))
	assert_true(off_line < 1.5, "the picket stays on her line (furthest off it %.2f nm)" % off_line)
	assert_true(furthest > 2.0, "and has sailed along it (%.2f nm from where she began)" % furthest)
	assert_true(picket.alive and picket.has_route() and picket.speed_kn > 1.0, "the picket is still under way after an hour")
	sim.free()
