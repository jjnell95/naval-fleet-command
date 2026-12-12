extends TestCase
## All races use normal orders and the live rival controller. Every match must be winnable
## and a passive captain must lose to the rival team before the match timer expires.

const COURSES := ["twin_gates", "reef_run", "night_relay"]


func _open(course: String) -> Simulation:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://data/scenarios/battle_%s.json" % course))
	SimClock.set_paused(true)
	assert_true(sim.ai_controllers.has("RED"), course)
	return sim


func _unit(sim: Simulation, name: String) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == name:
			return u
	return null


func _send(sim: Simulation, name: String, point: String, offset := Vector2.ZERO) -> void:
	var ship := _unit(sim, name)
	var station := sim.mission_manager.objective(point)
	var destination := station.center + offset
	assert_true(offset.length() < station.radius_nm)
	if not ship.is_aircraft():
		assert_true(not Terrain.blocks_path(ship.position, destination), name)
	assert_true(sim.unit_manager.issue_order(ship, Order.move(destination)), name)


func _wait_for(sim: Simulation, goal := "") -> void:
	var mm := sim.mission_manager
	while SimClock.sim_time <= mm.objective("deadline").seconds and mm.result == MissionManager.Result.RUNNING:
		if goal != "" and mm.objective(goal).complete:
			break
		SimClock.advance(5.0)
	if goal != "":
		assert_true(mm.objective(goal).complete, goal)


func _finish(sim: Simulation) -> void:
	_wait_for(sim)
	assert_eq(sim.mission_manager.result, MissionManager.Result.VICTORY, sim.scenario_name)
	assert_true(_unit(sim, "Red Flight") != null, "the rival flypast entered the match")
	sim.free()


func test_early_rival_victory_on_all_three_unattended_courses() -> void:
	for course: String in COURSES:
		var sim := _open(course)
		assert_eq(ScenarioWorkshop.validate(sim.scenario), "", course)
		var mm := sim.mission_manager
		_wait_for(sim)
		assert_eq(mm.result, MissionManager.Result.DEFEAT, course)
		assert_true(not mm.objective("deadline").complete, course)
		if course == "reef_run":
			assert_true(not mm.objective("sun_ring").complete, "the Manta bonus needs a flight order")
		assert_true(mm.loss_objectives.any(func(task: MissionObjective) -> bool:
			return task.complete and task.opposed_by == "BLUE"), course)
		sim.free()


func test_split_the_team_and_win_both_gates() -> void:
	var sim := _open("twin_gates")
	_send(sim, "Gull", "north", Vector2(0.0, .3))
	_send(sim, "Meridian", "north", Vector2(0.0, -.3))
	_send(sim, "Crest", "south", Vector2(0.0, .3))
	_send(sim, "Tern", "south", Vector2(0.0, -.3))
	_finish(sim)


func test_cross_the_lagoon_after_the_first_gate_and_score_the_flight_bonus() -> void:
	var sim := _open("reef_run")
	_send(sim, "Reef", "pearl", Vector2(0.0, .2))
	_send(sim, "Dash", "pearl", Vector2(0.0, -.2))
	_send(sim, "Meridian", "crown", Vector2(-.25, -.25))
	_send(sim, "Piper", "crown", Vector2(.25, -.25))
	_send(sim, "Manta 1", "sun_ring")
	_wait_for(sim, "pearl")
	assert_true(sim.mission_manager.objective("sun_ring").complete)
	_send(sim, "Reef", "crown", Vector2(.25, .25))
	_send(sim, "Dash", "crown", Vector2(-.25, .25))
	_wait_for(sim)
	assert_true(sim.director.fired.has("pursuit"))
	_finish(sim)


func test_fly_the_night_checkpoint_then_join_the_two_teams() -> void:
	var sim := _open("night_relay")
	_send(sim, "Comet 1", "flash")
	_send(sim, "Flare", "west", Vector2(0.0, .3))
	_send(sim, "Spark", "west", Vector2(0.0, -.3))
	_send(sim, "Meridian", "east")
	_send(sim, "Lark", "east", Vector2(.25, .45))
	_send(sim, "Drift", "east", Vector2(.25, -.45))
	_wait_for(sim, "west")
	assert_true(sim.director.fired.has("flight_time"))
	_send(sim, "Flare", "east", Vector2(-.25, .45))
	_send(sim, "Spark", "east", Vector2(-.25, -.45))
	_wait_for(sim)
	assert_true(sim.director.fired.has("changeover"))
	var finish := sim.mission_manager.objective("east")
	assert_true(["Flare", "Spark"].any(func(name: String) -> bool:
		return _unit(sim, name).position.distance_to(finish.center) < finish.radius_nm), "the western team joined the final hold")
	_finish(sim)


func test_a_fresh_draw_can_change_the_rivals_flight_lane() -> void:
	var director := OperationDirector.new()
	for course: String in COURSES:
		var sc := ScenarioLoader.load_file("res://data/scenarios/battle_%s.json" % course)
		var event: String = sc.events[0].id
		var lanes := {}
		for seed_value in 16:
			director.configure(sc, seed_value)
			var draw: Dictionary = director.variant[event]
			lanes[draw.variant] = true
			var route: Array = director.event(event).reinforcements[0].patrol_nm
			director.configure(sc, seed_value)
			assert_eq(director.variant[event], draw)
			assert_eq(director.event(event).reinforcements[0].patrol_nm, route)
		assert_eq(lanes.size(), 2, course)
	director.free()
