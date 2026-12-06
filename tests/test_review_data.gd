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


## Flight School: Swift 1 lands at Kite Field before the gate, then flies through the gate. The
## earlier landing must not finish "land after passing the gate" while it is still airborne.
func test_a_landing_before_the_gate_does_not_complete_the_landing_after_it() -> void:
	var sim := _load("flight_school")
	var mm := sim.mission_manager
	var swift := _unit(sim, "Swift 1")
	var gate := mm.objective("pennant_gate")
	var landing := mm.objective("trainer_landing")
	# A completed landing at the field before the gate, as the aircraft's own record keeps it.
	swift.completed_sorties = 1
	swift.completed_sorties_by_facility = {"airfield": 1}
	SimClock.advance(1.0)
	assert_true(not landing.unlocked and not landing.complete, "the landing task waits for the gate")
	swift.position = gate.center
	SimClock.advance(1.0)
	assert_true(gate.complete, "Swift 1 is through the gate")
	assert_true(landing.unlocked, "the landing task is open after the gate")
	assert_true(not landing.complete, "a landing made before the gate does not count")
	assert_eq(mm.result, MissionManager.Result.RUNNING, "the exercise is not won with the trainer airborne")
	# The baseline is saved with the objective, so a reloaded engagement keeps waiting too.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(landing.progress_state()))
	var restored := MissionObjective.from_dict({"id": "trainer_landing", "type": "aircraft_recovered",
			"callsigns": ["Swift 1"], "facility": "airfield", "after": ["pennant_gate"]})
	restored.restore_progress(saved)
	assert_true(restored.unlocked)
	assert_true(not restored.evaluate(sim.unit_manager, SimClock.sim_time), "a restored task still discounts the earlier landing")
	# A landing after the gate completes it.
	swift.completed_sorties = 2
	swift.completed_sorties_by_facility = {"airfield": 2}
	SimClock.advance(1.0)
	assert_true(landing.complete, "a landing after the gate completes the task")
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	sim.free()

