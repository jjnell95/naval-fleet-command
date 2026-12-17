extends TestCase
## Validate saved model state before replacing a watch. Keep live connections intact.


func _start() -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = 31
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario("res://data/scenarios/northern_passage.json"))
	return sim


func test_damaged_timers_and_random_streams_are_refused_before_install() -> void:
	var sim := _start()
	var good := sim.capture_snapshot()
	assert_eq(SimSnapshot.validate(good), "", "initial sensor delay is legal")
	SimClock.advance(2.25)
	var running := sim.capture_snapshot()
	var first: Unit = sim.unit_manager.units[0]
	assert_eq(SimSnapshot.validate(running), "", "ordinary in-progress cycle")
	var samples := [
		["clock", "sim_time", NAN], ["clock", "sim_time", INF],
		["clock", "sim_time", -1.0], ["clock", "sim_time", 1.0e30],
		["simulation", "defence_accum", INF], ["simulation", "ai_accum", 1.0e20],
		["SensorManager", "_accum", 1.0e15], ["AviationManager", "_accum", 1.0e12],
		["AirMissionManager", "_accum", NAN], ["GroupAttackManager", "_accum", -7.0],
		["SensorManager", "_slice", SensorManager.SLICES], ["SensorManager", "_slice", -1],
		["SensorManager", "_cycle_at", NAN], ["SensorManager", "_plan", [0, 1, 2, 3]],
		["SensorManager", "_plan", [[running.units.size()], [], [], []]],
		["SensorManager", "_plan", [[-1], [], [], []]],
		["rng", "director", [2]], ["rng", "director", ["x", "y"]]]
	for sample: Array in samples:
		var bad := good.duplicate(true)
		var section: Dictionary = bad[sample[0]] if bad.has(sample[0]) else bad.managers[sample[0]]
		section[sample[1]] = sample[2]
		var why := SimSnapshot.validate(bad)
		assert_true(why.begins_with("Saved engagement is damaged"), str(sample))
		if why != "":
			assert_eq(sim.restore_snapshot(bad), why)
			assert_eq(sim.unit_manager.units[0], first)
			assert_eq(SimClock.sim_time, 2.25)
	assert_eq(var_to_bytes(sim.capture_snapshot()), var_to_bytes(running))
	sim.unit_manager.clear()
	sim.free()


func test_initial_delay_and_an_unsliced_sensor_cycle_can_be_saved_again() -> void:
	var sim := _start()
	var initial := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(initial), "")
	for i in 8:
		SimClock.advance(SimClock.TICK_DT)
		var snap := sim.capture_snapshot()
		assert_eq(SimSnapshot.validate(snap), "", "quarter %d" % (i + 1))
		assert_eq(sim.restore_snapshot(snap), "")
		assert_eq(SimClock.sim_time, SimClock.TICK_DT * (i + 1))
	var old := sim.capture_snapshot()
	old.version = 2
	old.rng.erase("director")
	old.managers.SensorManager = {"_accum": 0.75}
	assert_eq(sim.restore_snapshot(old), "")
	assert_eq(sim.restore_snapshot(sim.capture_snapshot()), "", "resave before the first tick")
	SimClock.advance(SimClock.TICK_DT)
	assert_eq(sim.sensor_manager._accum, 0.0)
	assert_eq(SimSnapshot.validate(sim.capture_snapshot()), "")
	sim.unit_manager.clear()
	sim.free()


func test_incomplete_units_and_mistyped_records_cannot_enter_the_live_roster() -> void:
	var sim := _start()
	var good := sim.capture_snapshot()
	var before := var_to_bytes(good)
	var first: Unit = sim.unit_manager.units[0]
	var cases := {
		"no platform": {"spec": null},
		"wrong catalogue": {"spec": {"$u": first.id}},
		"bad position": {"position": Vector2.INF},
		"invalid heading": {"heading_deg": NAN},
		"bad route": {"waypoints": [Vector2.ZERO, 12]},
		"wrong sensor": {"sensors": [{"$u": first.id}]},
		"wrong weapon": {"weapons": [good.units[0].spec]},
		"wrong flight": {"embarked": [good.units[0].spec]},
		"invalid flight state": {"flight_state": -1}}
	for label: String in cases:
		var bad := good.duplicate(true)
		bad.units[0].merge(cases[label], true)
		var why := SimSnapshot.validate(bad)
		assert_true(why.begins_with("Saved engagement is damaged"), label)
		if why != "":
			assert_eq(sim.restore_snapshot(bad), why)
	for key in ["weapons", "ai", "objectives"]:
		var bad := good.duplicate(true)
		match key:
			"weapons":
				bad.weapons.append({"id": 90, "position": Vector2.ZERO, "spec": good.units[0].spec})
			"ai":
				bad.ai = [["RED", {}, [null]]]
			"objectives":
				bad.objectives.events = {"when:arrival": 5}
		var why := SimSnapshot.validate(bad)
		assert_true(why.begins_with("Saved engagement is damaged"), key)
		if why != "":
			assert_eq(sim.restore_snapshot(bad), why)
	assert_eq(sim.unit_manager.units[0], first)
	assert_eq(var_to_bytes(sim.capture_snapshot()), before)
	sim.unit_manager.clear()
	sim.free()


func test_legacy_extras_cannot_replace_connections_or_transient_state() -> void:
	var sim := _start()
	var original := sim.capture_snapshot()
	var old := original.duplicate(true)
	# Removed fields may remain in old saves. Only the fields emitted by
	# capture belong to the saved engagement. These links belong to the scene.
	old.managers.SensorManager.merge({
		"_last_heading": {}, "unit_manager": null, "reference_path": true,
		"lookout_pairs_weighed": 900, "name": "Detached"})
	old.units[0]["metadata/unrelated"] = "discard"
	var name := sim.sensor_manager.name
	assert_eq(sim.restore_snapshot(old), "")
	assert_eq(sim.sensor_manager.name, name)
	assert_eq(sim.sensor_manager.unit_manager, sim.unit_manager)
	assert_true(not sim.sensor_manager.reference_path)
	assert_eq(sim.sensor_manager.lookout_pairs_weighed, 0)
	assert_true(not sim.unit_manager.units[0].has_meta("unrelated"))
	assert_eq(var_to_bytes(sim.capture_snapshot()), var_to_bytes(original))
	sim.unit_manager.clear()
	sim.free()


func test_wrong_types_in_operational_lists_are_refused_before_replacing_the_watch() -> void:
	var sim := _start()
	var good := sim.capture_snapshot()
	var before := var_to_bytes(good)
	var first: Unit = sim.unit_manager.units[0]
	var ship := {"$u": first.id}
	var cases := [
		["unit", "inbound_aircraft", [good.units[0].spec]],
		["unit", "station_route", [Vector2.INF]],
		["unit", "plan_waypoints", ["east"]],
		["unit", "patrol_route", [12]],
		["unit", "home", good.units[0].spec],
		["unit", "attack_track", ship],
		["WeaponManager", "in_flight", [ship]],
		["WeaponManager", "_pending", [null]],
		["WeaponManager", "_pending", [{"shooter": ship, "time": INF}]],
		["TrackManager", "_tracks", {"BLUE": [ship]}],
		["TrackManager", "_tracks", {"BLUE": "unknown"}],
		["mission", "aircraft", [null]],
		["group", "members", [good.units[0].spec]],
		["group", "targets", [ship]]]
	for sample: Array in cases:
		var bad := good.duplicate(true)
		var fields := {}
		match sample[0]:
			"unit":
				fields = bad.units[0]
			"mission":
				fields = {"id": 1}
				bad.air_missions = [fields]
			"group":
				bad.group_attacks = [fields]
			_:
				fields = bad.managers[sample[0]]
		fields[sample[1]] = sample[2]
		var why := SimSnapshot.validate(bad)
		assert_true(why.begins_with("Saved engagement is damaged"), "%s.%s" % [sample[0], sample[1]])
		if why != "":
			assert_eq(sim.restore_snapshot(bad), why)
	assert_eq(sim.unit_manager.units[0], first)
	assert_eq(var_to_bytes(sim.capture_snapshot()), before)
	sim.unit_manager.clear()
	sim.free()
