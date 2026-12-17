extends TestCase
## Fly both versions of Broken Signal through public orders and the fixed simulation clock.

const PATH := "res://data/scenarios/training_beacon.json"
const FIELD := "Andersen Air Force Base"
const SHIP := "USS America (LHA 6)"
const NORTH := "R/V Atlantis"
const SOUTH := "USNS Brunswick"


func _exercise(number: int) -> Simulation:
	var sim := Simulation.new()
	sim.seed_override = number
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(PATH))
	SimClock.set_paused(true)
	return sim


func _unit(sim: Simulation, name: String) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == name:
			return u
	return null


func _until(check: Callable, seconds: int) -> bool:
	for i in range(0, seconds, 5):
		if check.call():
			return true
		SimClock.advance(5.0)
	return check.call()


func test_exercise_has_no_contacts_or_solution_without_orders() -> void:
	var sc := ScenarioLoader.load_file(PATH)
	assert_eq(ScenarioWorkshop.validate(sc), "")
	assert_eq(sc.collection, "exercises")
	var sim := _exercise(1)
	assert_eq(_unit(sim, NORTH), null)
	assert_eq(_unit(sim, SOUTH), null)
	SimClock.advance(75 * 60)
	assert_eq(sim.mission_manager.result, MissionManager.Result.DEFEAT)
	assert_eq(_unit(sim, NORTH), null)
	assert_eq(_unit(sim, SOUTH), null)
	assert_true(sim.mission_manager.tasking_updates.is_empty())
	assert_true(not sim.mission_manager.objective("datum").complete)
	sim.free()


func test_find_the_ship_change_course_and_land_both_flights() -> void:
	var drawn: Array[String] = []
	for number in range(1, 16):
		var sim := _exercise(number)
		var key: String = sim.director.variant.bearing.variant
		if not drawn.has(key):
			drawn.append(key)
			_fly(sim, key)
		sim.free()
		if drawn.size() == 2:
			break
	drawn.sort()
	assert_eq(drawn, ["fix_north", "fix_south"])


func _fly(sim: Simulation, key: String) -> void:
	var um := sim.unit_manager
	var mm := sim.mission_manager
	var king := _unit(sim, "King 71")
	assert_true(mm.objective(key) == null)
	assert_true(um.issue_order(_unit(sim, FIELD), Order.launch_aircraft(king.callsign)))
	assert_true(_until(king.airborne, 200))
	assert_true(um.issue_order(king, Order.move(mm.objective("datum").center)))
	assert_true(_until(func() -> bool: return not mm.tasking_updates.is_empty(), 700))
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	assert_eq(_unit(sim, NORTH), null)
	assert_eq(_unit(sim, SOUTH), null)
	assert_true(mm.objective(key) != null, "The first check-in must reveal one new fix.")
	if mm.objective(key) == null:
		return
	var point := mm.objective(key).center
	assert_eq(mm.tasking_updates.size(), 1)
	assert_eq(mm.tasking_updates[0].position, point)
	assert_true(point.distance_to(king.position) > 10)
	var saved := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(saved), "")
	assert_eq(sim.restore_snapshot(saved), "")
	assert_eq(_unit(sim, NORTH), null)
	assert_eq(_unit(sim, SOUTH), null)
	mm = sim.mission_manager
	um = sim.unit_manager
	king = _unit(sim, "King 71")
	assert_eq(mm.objective(key).center, point)
	assert_eq(mm.tasking_updates.size(), 1)
	assert_eq(mm.tasking_updates[0].position, point)
	assert_true(um.issue_order(king, Order.move(point)))
	var north := key == "fix_north"
	var name := NORTH if north else SOUTH
	assert_true(_until(func() -> bool: return _unit(sim, name) != null, 700))
	assert_eq(_unit(sim, SOUTH if north else NORTH), null)
	var ship := _unit(sim, name)
	if ship == null:
		return
	assert_eq(ship.position, point)
	assert_eq(mm.tasking_updates.size(), 2)
	assert_eq(mm.tasking_updates[1].position, point)
	assert_true(mm.objective(key).complete)
	assert_eq(mm.result, MissionManager.Result.RUNNING)
	var base := _unit(sim, SHIP if north else FIELD)
	var other := _unit(sim, FIELD if north else SHIP)
	var type := "usn_mh53e" if north else "usaf_hh60w"
	var alternate := "usaf_hh60w" if north else "usn_mh53e"
	var helo := _unit(sim, "Dragon 53" if north else "Jolly 22")
	var plan := RescueFlight.plan(base, type, ship, sim.air_mission_manager)
	var backup := RescueFlight.plan(other, alternate, ship, sim.air_mission_manager)
	assert_eq(plan.reason, "")
	assert_eq(backup.reason, "")
	assert_true(plan.eta_s < backup.eta_s, "The best launch base changes with the fix")
	assert_true(um.issue_order(king, Order.return_to_base()))
	assert_true(um.issue_order(base, Order.rescue(type, ship)))
	assert_true(_until(func() -> bool: return helo.people_aboard == 4, 1500))
	assert_eq(ship.people_rescued, 0)
	assert_true(not mm.objective("rescue").complete and mm.result == MissionManager.Result.RUNNING)
	assert_true(_until(func() -> bool: return mm.result != MissionManager.Result.RUNNING, 1600))
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	assert_eq(ship.people_rescued, 4)
	assert_eq(king.completed_sorties, 1)
	assert_true(mm.objective("home").complete and mm.objective("rescue").complete)
	assert_eq(mm.tasking_updates.size(), 2)
	assert_true(SimClock.sim_time < 75 * 60)
