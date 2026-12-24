extends TestCase
## The fast-air rule: what it marks, what it never marks, that nobody fires on the assumption, and
## that evidence and the commander both overrule it.


func _sim(speed := 600.0, faction := "RED", extra := []) -> Simulation:
	var sim := Simulation.new()
	Engine.get_main_loop().root.add_child(sim)
	var units: Array = [{"platform": "usn_ddg_arleigh_burke_iia", "callsign": "Ship", "faction": "BLUE", "position_nm": [0, 0]},
		{"platform": "rfn_strike_su30sm", "callsign": "Jet", "faction": faction, "position_nm": [70, 0], "heading_deg": 270, "speed_kn": speed, "radar_on": false}]
	units.append_array(extra)
	assert_true(sim.load_scenario("res://tests/assumed", {"name": "Fast", "seed": 5, "units": units, "neutral_factions": ["NEUTRAL"],
		"map": {"center_nm": [0, 0], "extent_nm": 400, "open_water": true},
		"objectives": {"text": "Hold", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 90000, "text": "Held"}], "loss": []}}))
	sim.ai_enabled = false
	for u in sim.unit_manager.units:
		if u.callsign == "Jet":
			u.apply_order(Order.move(Vector2(-300, 0)))
			u.ordered_speed_kn = speed
	return sim


func _run(sim: Simulation, seconds: float) -> void:
	for i in int(seconds / SimClock.TICK_DT):
		SimClock.sim_time += SimClock.TICK_DT
		sim._on_tick(SimClock.TICK_DT)


func _held(sim: Simulation, callsign := "Jet") -> Track:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return sim.track_manager.find_track("BLUE", u)
	return null


func _assumed(sim: Simulation) -> Array:
	var calls := []
	sim.track_manager.track_assumed_hostile.connect(func(_f: String, t: Track) -> void: calls.append(t))
	return calls


func test_a_fast_closing_aircraft_is_assumed_hostile_once_and_no_crew_fires_on_it() -> void:
	var sim := _sim()
	sim.track_manager.set_assume_fast_air("BLUE", true)
	var calls := _assumed(sim)
	var shots := []
	sim.weapon_manager.weapon_launched.connect(func(u: Unit, _s: WeaponSpec, _t: Track, _n: int) -> void: shots.append(u))
	var ship: Unit = sim.unit_manager.units[0]
	ship.roe = Unit.Roe.FREE
	_run(sim, 215)
	var t := _held(sim)
	assert_true(ship.position.distance_to(t.position) < 40.0, "well inside her SM-2")
	assert_eq(calls, [t], "called once")
	assert_eq(t.identity, "HOSTILE")
	assert_true(not t.confirmed_hostile())
	assert_true(shots.is_empty(), "weapons free, and she still waits")
	assert_true(not UnitManager.attack_rejection(ship, t).contains("dentif"), "the commander may order it")
	ship.roe = Unit.Roe.TIGHT
	assert_eq(UnitManager.attack_rejection(ship, t), "Identify contact first (weapons tight)")
	ship.roe = Unit.Roe.FREE
	t.settle_identity("HOSTILE", "Visual markings")
	_run(sim, 10)
	assert_true(not shots.is_empty(), "with proof she fires by herself")
	sim.free()


func test_it_is_off_unless_asked_for() -> void:
	var sim := _sim()
	var calls := _assumed(sim)
	_run(sim, 150)
	assert_true(calls.is_empty() and _held(sim).identity == "UNKNOWN")
	sim.free()


func test_slow_or_departing_aircraft_are_left_alone() -> void:
	var slow := _sim(440.0)
	slow.track_manager.set_assume_fast_air("BLUE", true)
	var calls := _assumed(slow)
	_run(slow, 240)
	assert_true(calls.is_empty(), "an airliner's speed is not enough")
	slow.free()
	var away := _sim()
	away.track_manager.set_assume_fast_air("BLUE", true)
	calls = _assumed(away)
	var jet: Unit = away.unit_manager.units[1]
	jet.position = Vector2(30, 0)
	jet.heading_deg = 90.0
	jet.apply_order(Order.move(Vector2(300, 0)))
	_run(away, 150)
	assert_true(calls.is_empty(), "going away")
	away.free()


func test_evidence_replaces_the_assumption_either_way() -> void:
	var tm := TrackManager.new()
	for truth: String in ["NEUTRAL", "HOSTILE"]:
		var t := Track.new()
		t.identity = "HOSTILE"
		t.assumption = "assumed"
		assert_true(t.identity_open())
		t.settle_identity(truth, "Visual markings")
		assert_true(not t.identity_open())
		assert_eq(t.confirmed_hostile(), truth == "HOSTILE")
	tm.free()
	# The whole way: a neutral fast jet a fighter goes to look at.
	var sim := _sim(600.0, "NEUTRAL")
	sim.track_manager.set_assume_fast_air("BLUE", true)
	_run(sim, 120)
	var t := _held(sim)
	assert_eq(t.assumption, "assumed", "the rule can be wrong")
	sim.unit_manager.units[1].position = Vector2(3, 0)
	sim.unit_manager.units[1].altitude_m = 300.0
	for i in 40:
		sim.unit_manager.units[1].position = Vector2(2, 0)
		_run(sim, 1)
	t = _held(sim)
	assert_eq(t.identity, "NEUTRAL", "seen close to, it is what it is: %s" % t.identity_evidence)
	sim.free()


func test_the_commander_can_withdraw_it_and_the_rule_does_not_argue() -> void:
	var sim := _sim()
	sim.track_manager.set_assume_fast_air("BLUE", true)
	var calls := _assumed(sim)
	_run(sim, 120)
	var t := _held(sim)
	assert_true(sim.track_manager.designate("BLUE", t, "UNKNOWN"))
	_run(sim, 60)
	assert_eq(_held(sim).identity, "UNKNOWN")
	assert_eq(calls.size(), 1)
	assert_true(sim.track_manager.designate("BLUE", _held(sim), "HOSTILE"))
	assert_true(_held(sim).confirmed_hostile(), "his own word is enough for the crews")
	sim.free()


func test_turning_it_off_withdraws_the_marks_and_a_save_keeps_them() -> void:
	var sim := _sim()
	sim.track_manager.set_assume_fast_air("BLUE", true)
	_run(sim, 120)
	var snap: Dictionary = bytes_to_var(var_to_bytes(sim.capture_snapshot()))
	assert_eq(sim.restore_snapshot(snap), "")
	assert_eq(_held(sim).assumption, "assumed")
	assert_true(sim.track_manager.assume_fast_air.has("BLUE"))
	(snap["managers"]["TrackManager"] as Dictionary).erase("assume_fast_air")
	assert_eq(sim.restore_snapshot(snap), "")
	assert_true(sim.track_manager.assume_fast_air.is_empty(), "an older save was played without it")
	sim.track_manager.set_assume_fast_air("BLUE", false)
	assert_eq(_held(sim).identity, "UNKNOWN")
	sim.free()


func test_the_option_reaches_the_plot() -> void:
	SimClock.set_paused(true)
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var tm := main.simulation.track_manager
	var side := main.simulation.player_faction
	main.options = GameOptions.normal().toggled("assume_fast_air")
	main._apply_doctrine()
	assert_true(tm.assume_fast_air.has(side))
	main.options = GameOptions.normal()
	main._apply_doctrine()
	assert_true(not tm.assume_fast_air.has(side))
	main.free()
