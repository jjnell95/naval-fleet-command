extends TestCase
## One slot per individually assigned flight, including later reliefs.

const BURKE := "usn_ddg_arleigh_burke_iia"
const ROMEO := "usn_helo_mh60r"


func _helo(callsign: String) -> Dictionary:
	return {"platform": ROMEO, "callsign": callsign, "faction": "BLUE", "home": "USS Truxtun"}


func _scenario() -> Dictionary:
	var sc := ScenarioWorkshop.generate({"blue_ships": 1, "blue_carriers": 0, "red_ships": 1,
			"blue_subs": 0, "red_subs": 0})
	var ship: Dictionary = sc.units[0]
	ship.platform = BURKE
	assert_eq(ScenarioWorkshop.rename_unit(sc, ship, "USS Truxtun"), "")
	ship.erase("air_wing")
	sc.events = [{"id": "relief", "at_s": 45, "reinforcements": [_helo("Truxtun 60")]}]
	return sc


func _ship(sim: Simulation) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == "USS Truxtun":
			return u
	return null


func test_explicit_wing_counts_individual_aircraft_and_wave_once_each() -> void:
	var sc := _scenario()
	sc.units.append(_helo("Guard"))
	sc.units[0].air_wing = []
	assert_eq(ScenarioWorkshop.validate(sc), "")
	sc.units[0].air_wing.append({"platform": ROMEO, "count": 1})
	assert_true(ScenarioWorkshop.validate(sc).contains("Truxtun air wing exceeds 2"))


func test_default_wing_leaves_a_spot_and_callsign_for_the_relief_after_reload() -> void:
	var sc := _scenario()
	assert_eq(ScenarioWorkshop.validate(sc), "")
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	var ship := _ship(sim)
	assert_eq(ship.embarked.size(), 1, "one default and one reserved berth")
	for helo: Unit in ship.embarked:
		assert_true(helo.callsign != "Truxtun 60", "reserve the later callsign too")
	assert_eq(sim.restore_snapshot(sim.capture_snapshot()), "")
	ship = _ship(sim)
	SimClock.advance(46.0)
	var relief := 0
	for u: Unit in sim.unit_manager.units:
		if u.callsign == "Truxtun 60":
			relief += 1
			assert_true(u.home == ship and ship.embarked.has(u))
	assert_eq(relief, 1)
	assert_eq(ship.embarked.size(), 2)
	sim.free()


func test_mutually_exclusive_waves_share_their_berths() -> void:
	var sc := _scenario()
	var event: Dictionary = sc.events[0]
	event.variants = [{"id": "one"}, {"id": "other", "reinforcements": [_helo("Guard")]},
			{"id": "unused", "weight": 0, "reinforcements": [_helo("A"), _helo("B")]}]
	sc.units[0].air_wing = [{"platform": ROMEO, "count": 1}]
	assert_eq(ScenarioWorkshop.authored_roster(sc).based.get("USS Truxtun"), 1)
	assert_eq(ScenarioWorkshop.validate(sc), "", "at most one arrives")
	event.variants[1].reinforcements.append(_helo("Second"))
	assert_true(ScenarioWorkshop.validate(sc).contains("air wing exceeds 2"))
	for variant: Dictionary in event.variants:
		variant.weight = 0
	event.variants[-1].reinforcements.clear()
	assert_eq(ScenarioWorkshop.authored_roster(sc).based, {}, "zero weights take the final choice")


func test_expiry_releases_a_berth_for_another_flight() -> void:
	var sc := _scenario()
	sc.events[0].expires_s = 20
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	var ship := _ship(sim)
	var visitor := Unit.new()
	visitor.spec = DataDB.platform(ROMEO)
	visitor.faction = ship.faction
	visitor.flight_state = Unit.FlightState.AIRBORNE
	assert_eq(ship.expected_aircraft, 1)
	assert_eq(AviationManager.recovery_rejection_reason(visitor, ship), "NO AIRCRAFT CAPACITY")
	assert_eq(AviationManager.recovery_rejection_reason(ship.embarked[0], ship), "", "the assigned flight can return")
	SimClock.advance(21.0)
	assert_eq(ship.expected_aircraft, 0)
	assert_eq(AviationManager.recovery_rejection_reason(visitor, ship), "")
	assert_eq(sim.restore_snapshot(sim.capture_snapshot()), "")
	assert_eq(_ship(sim).expected_aircraft, 0, "an expired wave stays expired")
	sim.free()


func test_ship_arriving_first_keeps_space_for_the_aircraft_that_follows() -> void:
	var sc := _scenario()
	var late: Dictionary = sc.units[0].duplicate(true)
	sc.units[0].callsign = "USS Porter"
	sc.events.push_front({"id": "ship", "at_s": 5, "reinforcements": [late]})
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	assert_eq(_ship(sim), null)
	SimClock.advance(6.0)
	assert_eq(_ship(sim).embarked.size(), 1)
	assert_eq(_ship(sim).expected_aircraft, 1)
	SimClock.advance(40.0)
	assert_eq(_ship(sim).embarked.size(), 2)
	assert_eq(_ship(sim).expected_aircraft, 0)
	sim.free()


func test_a_skipped_relief_keeps_the_full_default_detachment() -> void:
	var sc := _scenario()
	sc.events[0].chance = 0
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("", sc))
	assert_eq(_ship(sim).embarked.size(), 2)
	assert_eq(_ship(sim).expected_aircraft, 0)
	SimClock.advance(46.0)
	assert_eq(_ship(sim).embarked.size(), 2)
	sim.free()
