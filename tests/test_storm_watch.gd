extends TestCase
## The rescue is won with ordinary chart moves. Do not teleport the vessels into the circles
## or set their speed directly. The exercise depends on the final approach bringing each to rest.

const PATH := "res://data/scenarios/storm_watch.json"


func _open() -> Simulation:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(PATH))
	SimClock.set_paused(true)
	return sim


func _ship(sim: Simulation, name: String) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == name:
			return u
	return null


func test_storm_watch_round_trips_through_the_workshop() -> void:
	var sc := ScenarioLoader.load_file(PATH)
	var edited: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(sc)))
	assert_eq(ScenarioWorkshop.validate(edited), "")
	assert_eq(edited.objectives.victory.size(), 4)
	assert_eq(edited.events.size(), sc.events.size())
	for task: Dictionary in edited.objectives.victory:
		assert_eq(task.max_speed_kn, 2.0)
		assert_eq(task.count, task.callsigns.size())
		assert_true(not task.chart_label.is_empty())
	assert_eq(edited.environment.sea_state, 4.0)


func test_parallel_rescue_and_tow_finish_with_time_to_spare() -> void:
	var sim := _open()
	var mm := sim.mission_manager
	var pickup := mm.objective("pickup")
	var standby := mm.objective("standby")
	var transfer := mm.objective("transfer")
	var tow := mm.objective("tow")
	assert_eq(transfer.center, standby.center, "the hospital ship can stay on its first station")
	assert_eq(transfer.count, 2)
	assert_true(not transfer.unlocked)
	for task: MissionObjective in [pickup, standby, tow]:
		var ship := _ship(sim, task.callsigns[0])
		assert_eq(ship.faction, sim.player_faction)
		assert_true(not Terrain.blocks_path(ship.position, task.center), task.id)
		assert_true(sim.unit_manager.issue_order(ship, Order.move(task.center)), task.id)
	for second in 900:
		SimClock.advance(1)
		if pickup.complete and standby.complete:
			break
	assert_true(pickup.complete and standby.complete, "the cutter and hospital ship have completed their preparations")
	assert_true(transfer.unlocked)
	SimClock.advance(65)
	assert_true(sim.director.fired.has("raft_report") and sim.director.fired.has("deck_ready"))
	assert_eq(transfer.held_seconds, 0.0, "Solace cannot complete the transfer alone")
	var cutter := _ship(sim, "Breakwater")
	assert_true(not Terrain.blocks_path(cutter.position, transfer.center))
	assert_true(sim.unit_manager.issue_order(cutter, Order.move(transfer.center)))
	for second in 900:
		SimClock.advance(1)
		if mm.result != MissionManager.Result.RUNNING:
			break
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	assert_true(tow.complete and transfer.complete)
	assert_true(SimClock.sim_time < mm.objective("deadline").seconds - 120.0, "a player has time to read and react to reports")
	sim.free()


func test_a_watch_without_orders_is_lost_when_the_squall_arrives() -> void:
	var sim := _open()
	var mm := sim.mission_manager
	SimClock.advance(1439.75)
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	assert_true(sim.director.fired.has("distress") and sim.director.fired.has("warning"))
	for task: MissionObjective in mm.victory_objectives:
		assert_true(not task.complete, task.id)
	assert_eq(_ship(sim, "Kestrel Bay").speed_kn, 0.0, "the neutral ferry stays at anchor")
	SimClock.advance(0.25)
	assert_eq(mm.result, MissionManager.Result.DEFEAT)
	assert_true(mm.objective("deadline").complete)
	sim.free()


func test_regional_pane_keeps_coastal_units_separately_clickable_after_a_large_chart() -> void:
	var sim := _open()
	var chart := TacticalMap.new()
	chart.simulation = sim
	chart.player_faction = sim.player_faction
	chart.unit_manager = sim.unit_manager
	chart.track_manager = sim.track_manager
	chart.size = Vector2(1280, 470)
	var regional := RegionalMap.new()
	regional.map = chart
	regional.size = Vector2(220, 220)
	# Leave the same pane and simulation in place, just as when returning to the desk.
	sim.map_extent_nm = 400.0
	chart.fit_to(Vector2.ZERO, 180.0)
	regional._process(0.0)
	assert_near(regional._extent_nm(), RegionalMap.THEATRE_MARGIN * 400.0)
	assert_true(sim.load_scenario(PATH))
	chart.fit_to(Vector2(0.18, 0.0), 5.5)
	regional._process(0.0)
	assert_true(Rect2(Vector2.ZERO, regional.size).encloses(regional.view_rect()))
	var cutter := _ship(sim, "Breakwater")
	var tug := _ship(sim, "Tideway")
	var a := regional.world_to_regional(cutter.position)
	var b := regional.world_to_regional(tug.position)
	assert_true(a.distance_to(b) > 2.0 * RegionalMap.PICK_RADIUS, "the two closest friendly dots must not share a click")
	assert_eq(regional._nearest_dot(a), cutter.position)
	assert_eq(regional._nearest_dot(b), tug.position)
	regional.free()
	chart.free()
	sim.free()
