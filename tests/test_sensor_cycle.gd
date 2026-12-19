extends TestCase
## The sensor cycle that works out each unit's figures once per cycle must leave every track picture
## exactly as the original pair-by-pair cycle does: the same reports, in the same order, from the
## same random draws. Each test runs one world twice, once down each path, and compares every
## field of every track in every picture (positions, error ellipses, classification, contributors,
## ages, history), the random stream, and in the battles the whole saved engagement, with the
## optimised run saved and restored half way. Cached installation details are rebuilt after a
## restore. A restored engagement must carry on exactly as an uninterrupted one.

const HORMUZ := "res://data/scenarios/gulf_01_hormuz.json"
const TARTUS := "res://data/scenarios/med_01_tartus.json"
const PLAN_FIXTURE := "res://tests/fixtures/ai_plan_carrier.json"
const ISLAND := {"id": "isle", "name": "Isle", "elevation_m": 300.0, "points_nm": [[8, -6], [16, -6], [16, 6], [8, 6]]}


## Everything the radar, ESM and sonar passes treat differently, on one chart: aircraft at height
## with a jammer among them, a hovering dipping helicopter, ships and a shore battery either side
## of a hill, a boat that drops off the network as it goes deep, a merchant that was never on it,
## damaged sets, radars switched off and on, a ping, and a loss part way through.
func _world() -> Array:
	Terrain.load_from({"terrain": {"land": [ISLAND]}})
	Detection.set_environment({"sea_state": 3, "layer_depth_m": 60.0, "layer_strength": 0.5})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, {"units": [
		{"platform": "usn_ddg_burke_iii", "callsign": "Burke", "faction": "BLUE", "position_nm": [0, 0], "heading_deg": 90, "speed_kn": 18},
		{"platform": "usn_ea_ea18g", "callsign": "Growler", "faction": "BLUE", "position_nm": [-10, 20], "heading_deg": 100, "speed_kn": 300},
		{"platform": "usn_aew_e2d", "callsign": "Hawkeye", "faction": "BLUE", "position_nm": [-40, -10], "heading_deg": 0, "speed_kn": 250},
		{"platform": "usn_fighter_fa18e", "callsign": "Hornet", "faction": "BLUE", "position_nm": [5, 30], "heading_deg": 180, "speed_kn": 350},
		{"platform": "usn_ssn_virginia", "callsign": "Virginia", "faction": "BLUE", "position_nm": [20, -20], "heading_deg": 45, "speed_kn": 8, "depth_m": 15},
		{"platform": "usn_helo_mh60r", "callsign": "Seahawk", "faction": "BLUE", "position_nm": [22, 2], "speed_kn": 0},
		{"platform": "pla_ddg_type055", "callsign": "Nanchang", "faction": "RED", "position_nm": [30, 0], "heading_deg": 270, "speed_kn": 16},
		{"platform": "pla_ssn_type093b", "callsign": "Boat", "faction": "RED", "position_nm": [26, -8], "heading_deg": 300, "speed_kn": 6, "depth_m": 15},
		{"platform": "pla_fighter_j16", "callsign": "Flanker", "faction": "RED", "position_nm": [60, 25], "heading_deg": 250, "speed_kn": 400},
		{"platform": "pla_aew_kj500", "callsign": "Eye", "faction": "RED", "position_nm": [90, 0], "heading_deg": 0, "speed_kn": 280},
		{"platform": "pla_battery_yj12b", "callsign": "Battery", "faction": "RED", "position_nm": [12, 0]},
		{"platform": "civ_merchant_bulk", "callsign": "Merchant", "faction": "NEUTRAL", "position_nm": [15, 12], "heading_deg": 200, "speed_kn": 12},
	]})
	var seahawk := _named(um, "Seahawk")
	seahawk.flight_state = Unit.FlightState.AIRBORNE
	seahawk.altitude_m = 60.0
	_named(um, "Hawkeye").components["sensors"] = 0.6
	_named(um, "Nanchang").components["sensors"] = 0.8
	var tm := TrackManager.new()
	tm.neutral_factions = PackedStringArray(["NEUTRAL"])
	var sm := SensorManager.new()
	sm.unit_manager = um
	sm.track_manager = tm
	sm.rng.seed = 2026
	return [um, tm, sm]


func _named(um: UnitManager, callsign: String) -> Unit:
	for u: Unit in um.units:
		if u.callsign == callsign:
			return u
	return null


## The same scripted evolution for both runs: everything moves, aircraft turn, the boats change
## depth, radars and a sonar switch, and a ship is lost.
func _evolve(um: UnitManager, cycle: int) -> void:
	for u: Unit in um.units:
		if not u.alive:
			continue
		if u.is_aircraft() and u.speed_kn > 100.0:
			u.heading_deg = fposmod(u.heading_deg + 4.0, 360.0)
		u.position += Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn) * SensorManager.SENSOR_DT
	var virginia := _named(um, "Virginia")
	virginia.depth_m = 120.0 if floori(cycle / 25.0) % 2 == 1 else 15.0
	_named(um, "Boat").depth_m = 150.0 if floori(cycle / 35.0) % 2 == 1 else 15.0
	_named(um, "Nanchang").radar_on = floori(cycle / 15.0) % 3 != 1
	_named(um, "Growler").radar_on = floori(cycle / 20.0) % 4 != 3
	_named(um, "Burke").active_sonar_on = floori(cycle / 30.0) % 2 == 1
	if cycle == 140:
		_named(um, "Merchant").alive = false


func _run(reference: bool, cycles: int) -> Dictionary:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	sm.reference_path = reference
	var added := [0]
	tm.track_added.connect(func(_f: String, _t: Track) -> void: added[0] += 1)
	for i in cycles:
		sm.run_cycle(float(i + 1))
		_evolve(um, i)
	var out := {"pictures": _pictures(tm), "rng": sm.rng.state, "next": tm._next_number.duplicate(), "added": added[0]}
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()
	Detection.set_environment({})
	return out


## Every track in every picture, every field, with units written as their ids.
static func _pictures(tm: TrackManager) -> Dictionary:
	var out := {}
	var keys := tm._tracks.keys()
	keys.sort()
	for key: String in keys:
		var list := []
		for t: Track in tm._tracks[key]:
			var row := {}
			for field: String in SimSnapshot.script_variables(t):
				row[field] = _plain(t.get(field))
			list.append(row)
		out[key] = list
	return out


static func _plain(v: Variant) -> Variant:
	if v is Unit:
		return "unit %d" % (v as Unit).id
	if v is Dictionary:
		var d := {}
		for k in v:
			d[_plain(k)] = _plain(v[k])
		return d
	return v


## The path to the first difference, so a failure says which track and field moved.
func _first_difference(a: Variant, b: Variant, path: String) -> String:
	if typeof(a) != typeof(b):
		return "%s: %s vs %s" % [path, a, b]
	if a is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s/%s missing" % [path, k]
			var d := _first_difference(a[k], b[k], "%s/%s" % [path, k])
			if d != "":
				return d
		for k in b:
			if not a.has(k):
				return "%s/%s extra" % [path, k]
		return ""
	if a is Array:
		if a.size() != b.size():
			return "%s: %d vs %d entries" % [path, a.size(), b.size()]
		for i in a.size():
			var d := _first_difference(a[i], b[i], "%s[%d]" % [path, i])
			if d != "":
				return d
		return ""
	return "" if a == b else "%s: %s vs %s" % [path, a, b]


func test_indexed_cycle_matches_the_reference_on_a_mixed_chart() -> void:
	var reference := _run(true, 200)
	var indexed := _run(false, 200)
	assert_eq(_first_difference(reference, indexed, ""), "", "every picture identical")
	# The world must actually exercise what it claims to: firm plots and bearings, a jammed and a
	# masked line, a disconnected unit's own picture, classification well under way.
	var sources := {}
	var classified := 0
	var local_pictures := 0
	for key: String in reference["pictures"]:
		if key.begins_with("local:"):
			local_pictures += 1
		for row: Dictionary in reference["pictures"][key]:
			sources[row["source"]] = true
			if float(row["last_esm_time"]) > -1.0e8:
				sources["esm"] = true  # an intercept the plot holds, whatever made its last position
			if int(row["classification"]) >= Track.Classification.CLASS_KNOWN:
				classified += 1
	for source in ["radar", "esm", "sonar_passive"]:
		assert_true(sources.has(source), "the run made %s reports" % source)
	assert_true(classified > 0, "tracks reached class")
	assert_true(local_pictures >= 2, "both boats kept their own pictures")
	assert_true(int(reference["added"]) > 4)


## Seeded random worlds for what one scripted chart cannot cover: every platform in the catalogue,
## any sea state, low, high and flat land, aircraft launching, recovering and stowed at any
## height, and between cycles units that change side, die, switch sets or join the battle. The
## cycle's per-side lists are rebuilt from scratch every cycle, so none of that may make them
## differ from the pair-by-pair scan.
func test_indexed_cycle_matches_the_reference_in_random_worlds() -> void:
	var tracks := 0
	# Catalogue additions change the mix drawn from each seed. Keep the
	# original twelve worlds and exercise twelve more, with the same
	# minimum sample size and a full comparison in every world.
	for world in 24:
		var reference := _random_run(500 + world, true, 60)
		var indexed := _random_run(500 + world, false, 60)
		assert_eq(_first_difference(reference, indexed, ""), "", "random world %d" % world)
		for key: String in reference["pictures"]:
			tracks += (reference["pictures"][key] as Array).size()
	assert_true(tracks > 500, "the worlds hold %d tracks" % tracks)


func _random_run(seed_value: int, reference: bool, cycles: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var land := []
	for i in rng.randi_range(0, 4):
		var c := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		var r := rng.randf_range(2, 15)
		land.append({"id": "l%d" % i, "name": "L%d" % i, "elevation_m": [0.0, 5.0, 120.0, 300.0, 1200.0, 2500.0][rng.randi() % 6], "points_nm": [[c.x - r, c.y - r], [c.x + r, c.y - r * 0.5], [c.x + r * 0.7, c.y + r], [c.x - r, c.y + r * 0.8]]})
	Terrain.load_from({"terrain": {"land": land}})
	Detection.set_environment({"sea_state": rng.randi_range(0, 6), "layer_depth_m": rng.randf_range(0, 120), "layer_strength": rng.randf(), "cz_range_nm": 30.0 if rng.randf() < 0.5 else 0.0})
	var platforms: Array = DataDB.all_platforms()
	var um := UnitManager.new()
	var flights := [Unit.FlightState.STOWED, Unit.FlightState.LAUNCHING, Unit.FlightState.AIRBORNE, Unit.FlightState.AIRBORNE, Unit.FlightState.RECOVERING]
	for i in 40:
		_add_random(um, rng, platforms, ["BLUE", "RED", "NEUTRAL"][rng.randi() % 3], flights[rng.randi() % flights.size()])
	var tm := TrackManager.new()
	tm.neutral_factions = PackedStringArray(["NEUTRAL"])
	var sm := SensorManager.new()
	sm.unit_manager = um
	sm.track_manager = tm
	sm.rng.seed = seed_value
	sm.reference_path = reference
	Terrain.height_shortcut = not reference
	for cycle in cycles:
		sm.run_cycle(float(cycle + 1))
		for u: Unit in um.units:
			if not u.alive:
				continue
			if rng.randf() < 0.1:
				u.heading_deg = fposmod(u.heading_deg + rng.randf_range(-20, 20), 360.0)
			u.position += Geo.heading_to_vector(u.heading_deg) * Geo.knots_to_nm_per_s(u.speed_kn) * SensorManager.SENSOR_DT
			if rng.randf() < 0.03:
				u.radar_on = not u.radar_on
			if rng.randf() < 0.02:
				u.active_sonar_on = not u.active_sonar_on
			if u.is_aircraft() and rng.randf() < 0.03:
				u.flight_state = flights[rng.randi() % flights.size()]
			if u.is_submarine() and rng.randf() < 0.05:
				u.depth_m = [10.0, 15.0, 120.0][rng.randi() % 3]
			if rng.randf() < 0.01:
				u.components["sensors"] = rng.randf()
			if rng.randf() < 0.003:
				u.alive = false
			if rng.randf() < 0.004:
				u.faction = ["BLUE", "RED", "NEUTRAL"][rng.randi() % 3]
		if cycle % 13 == 5:
			_add_random(um, rng, platforms, ["BLUE", "RED"][rng.randi() % 2], Unit.FlightState.AIRBORNE)
	var out := {"pictures": _pictures(tm), "rng": sm.rng.state, "next": tm._next_number.duplicate()}
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()
	Terrain.height_shortcut = true
	Detection.set_environment({})
	return out


func _add_random(um: UnitManager, rng: RandomNumberGenerator, platforms: Array, faction: String, flight: Unit.FlightState) -> void:
	var spec: PlatformSpec = platforms[rng.randi() % platforms.size()]
	# Built by hand rather than by the scenario loader, which warns about every hull a random
	# chart puts ashore: the sensors do not care.
	var u := Unit.new()
	u.spec = spec
	u.callsign = "%s %d" % [spec.short_name, um.units.size()]
	u.faction = faction
	for id in spec.sensor_ids:
		if DataDB.sensor(id) != null:
			u.sensors.append(DataDB.sensor(id))
	u.health = spec.health
	u.position = Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
	u.heading_deg = rng.randf_range(0, 360)
	u.speed_kn = rng.randf_range(0, spec.max_speed_kn)
	u.radar_on = rng.randf() < 0.75
	u.depth_m = minf([0.0, 10.0, 15.0, 40.0, 150.0][rng.randi() % 5], spec.max_depth_m)
	um.add_unit(u)
	if u.is_aircraft():
		u.flight_state = flight
		u.altitude_m = [0.0, 30.0, 60.0, 300.0, 3000.0, 10000.0][rng.randi() % 6]
	if rng.randf() < 0.3:
		u.components["sensors"] = rng.randf()
	u.active_sonar_on = rng.randf() < 0.2


## A terrain walk shared between a radar plot and an ESM bearing must give the same answer as
## walking it twice: the island screens the battery from the destroyer at sea level.
func test_a_shared_sight_line_still_masks() -> void:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	var burke := _named(um, "Burke")
	var battery := _named(um, "Battery")
	battery.position = Vector2(20, 0)  # in the lee of the island, seen from the west
	for u: Unit in um.units:
		if u != burke and u != battery:
			u.alive = false
	assert_true(Detection.terrain_masks(burke, battery), "the hill is in the way")
	sm.run_cycle(1.0)
	assert_true(tm.find_track("BLUE", battery) == null, "neither radar nor ESM sees through it")
	battery.position = Vector2(20, 20)
	sm.run_cycle(2.0)
	assert_true(tm.find_track("BLUE", battery) != null, "in the open it is seen")
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()
	Detection.set_environment({})


## `group_side`, when given, orders that side's ships into one group attack on two of its hostile
## surface contacts the moment each run starts, so the group's shared budget and look are decided
## inside the tick on the plot each path builds.
func _battle(path: String, seed_value: int, warm_s: float, compare_s: float, group_side := "") -> void:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = seed_value
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path), path)
	sim.ai_plays_player = true
	sim._build_ai()
	if group_side == "":
		SimClock.advance(warm_s)
	else:
		# Identification now follows actual evidence; by a fixed late timestamp the enemy can
		# already have gone stale. Exercise a real held firing opportunity, then compare both
		# sensor paths from exactly that same saved state.
		while SimClock.sim_time < warm_s:
			SimClock.advance(1.0)
			var contacts := sim.track_manager.get_tracks(group_side)
			if contacts.any(func(t: Track) -> bool: return t.domain == "surface" and t.identity == "HOSTILE" and t.status == Track.Status.ACTIVE and not t.is_bearing_only()):
				break
	# Restored twice from one snapshot held in memory: a restore copies what it takes, so the
	# snapshot is still the moment it was taken.
	var start := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(start), "")
	# The reference walks every sight line too, as the sensor cycle did before either shortcut.
	sim.sensor_manager.reference_path = true
	Terrain.height_shortcut = false
	_order_group_attack(sim, group_side)
	SimClock.advance(compare_s)
	var reference := SimSnapshot.capture(sim)
	var group_rounds := _group_rounds(sim)
	assert_eq(sim.restore_snapshot(start), "")
	sim.sensor_manager.reference_path = false
	Terrain.height_shortcut = true
	_order_group_attack(sim, group_side)
	SimClock.advance(compare_s * 0.5)
	var middle := var_to_bytes(sim.capture_snapshot())
	assert_eq(sim.restore_snapshot(bytes_to_var(middle)), "")
	SimClock.advance(compare_s * 0.5)
	var indexed := SimSnapshot.capture(sim)
	assert_eq(_first_difference(reference, indexed, ""), "", "%s: the whole engagement identical" % path.get_file())
	print("    %s: %d tracks, %d units, %d group rounds" % [path.get_file(), (reference["tracks"] as Array).size(), (reference["units"] as Array).size(), group_rounds])
	assert_true((reference["tracks"] as Array).size() > 0, "the battle holds tracks")
	if group_side != "":
		assert_true(group_rounds > 0, "the group attack fired")
	sim.unit_manager.clear()
	sim.get_parent().remove_child(sim)
	sim.free()


func _order_group_attack(sim: Simulation, side: String) -> void:
	if side == "":
		return
	var members: Array = []
	for u: Unit in sim.unit_manager.get_faction_units(side):
		if u.is_engageable() and not u.is_aircraft() and not u.weapons.is_empty():
			members.append(u)
	var targets: Array = []
	for t: Track in sim.track_manager.get_tracks(side):
		if t.domain == "surface" and t.identity == "HOSTILE" and t.status == Track.Status.ACTIVE and targets.size() < 2:
			targets.append(t)
	assert_true(members.size() >= 2 and not targets.is_empty(), "%d ships for a group attack on %d contacts" % [members.size(), targets.size()])
	if members.is_empty() or targets.is_empty():
		return
	var order := Order.group_attack(members, targets, 6)
	sim.unit_manager.issue_order(members[0], order)
	assert_true(order.execution_accepted, "the group attack was accepted")


func _group_rounds(sim: Simulation) -> int:
	var fired := 0
	for g: GroupAttack in sim.group_attack_manager.groups:
		fired += g.fired_total
	return fired


## Twenty-six units in a narrow strait: small craft, shore sites, a shallow layer and a coast.
func test_indexed_cycle_matches_the_reference_in_a_seeded_hormuz_battle() -> void:
	_battle(HORMUZ, 45, 600.0, 300.0)


## Fifteen units with aircraft, a convergence zone and a coast.
func test_indexed_cycle_matches_the_reference_in_a_seeded_tartus_battle() -> void:
	_battle(TARTUS, 7, 600.0, 300.0)


## The opposing force's mission plan and the carrier raid it sends, deciding inside the tick on
## the plot each path builds: the raid gets its missiles away at the carrier within the hour.
func test_indexed_cycle_matches_the_reference_under_an_enemy_mission_plan() -> void:
	_battle(PLAN_FIXTURE, 11, 900.0, 2400.0)


## A coordinated group attack sharing one budget across two contacts, its look and its volleys
## timed on each path's plot, saved and restored half way like the rest of the engagement.
func test_indexed_cycle_matches_the_reference_through_a_group_attack() -> void:
	_battle(HORMUZ, 45, 900.0, 600.0, "RED")


func test_transmitter_power_is_measured_only_within_the_listeners_horizon() -> void:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	var listener := _named(um, "Burke")
	var near := _named(um, "Nanchang")
	var far := _named(um, "Eye")
	near.position = Vector2(-3, 0)
	far.position = Vector2(-2000, 0)
	far.radar_on = true
	near.radar_on = true
	var oi := um.units.find(listener)
	var a := um.units.find(near)
	var b := um.units.find(far)
	var slice := SensorManager.CycleFacts.new(um.units)
	assert_true(slice.emitting[a] and slice.emitting[b])
	assert_true(slice.power[a] < 0.0 and slice.power[b] < 0.0, "no receiver has looked yet")
	sm._esm_pass_indexed(slice, oi, 1.0, SensorManager.Antennas.new(listener))
	assert_true(slice.power[a] > 0.0)
	assert_eq(slice.power[a], Detection.emitted_radar_power(near))
	assert_true(slice.power[b] < 0.0, "outside the horizon")
	# A different slice can have a different set of transmitters.
	near.radar_on = false
	far.position = Vector2(-6, 0)
	slice = SensorManager.CycleFacts.new(um.units)
	sm._esm_pass_indexed(slice, oi, 2.0, SensorManager.Antennas.new(listener))
	assert_true(slice.power[a] < 0.0, "no stale value from the previous slice")
	assert_eq(slice.power[b], Detection.emitted_radar_power(far))
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()


func test_an_airborne_receivers_horizon_follows_each_change_of_height() -> void:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	var plane := _named(um, "Hawkeye")
	plane.flight_state = Unit.FlightState.AIRBORNE
	var i := um.units.find(plane)
	var previous: SensorManager.Antennas
	var now := 0.0
	for height: float in [60.0, 60.0, 9000.0, 9000.0, 30.0]:
		plane.altitude_m = height
		now += 1.0
		sm.run_cycle(now)
		var fit := sm._roster_fits().antenna_sets[i]
		assert_near(fit.highest_radar, sqrt(height), 0.00001)
		assert_eq(fit.lines, SensorManager.Antennas.new(plane).lines)
		if previous != null:
			assert_eq(is_same(fit, previous), previous.altitude_m == height)
		previous = fit
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()


class RetainingPlot extends TrackManager:
	var first: SensorContact
	var observed: Array[Unit] = []
	var bearings: Array[float] = []
	var plotted: Array[Vector2] = []

	func observe_contact(_faction: String, c: SensorContact, _now: float, _dt: float) -> void:
		if first == null:
			first = c
		observed.append(c.target)
		bearings.append(c.error_axis_deg)
		plotted.append(c.position)


func test_esm_uses_the_strongest_set_and_the_first_in_a_tie() -> void:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	var listener := _named(um, "Burke")
	var emitter := _named(um, "Nanchang")
	emitter.position = Vector2(-3, 0)
	for u in um.units:
		u.radar_on = u == emitter
	var first := SensorSpec.new()
	first.kind = "esm"
	first.id = "first"
	var second: SensorSpec = first.duplicate()
	second.id = "second"
	listener.sensors = [first, second]
	for gain: float in [0.0, second.esm_gain]:
		first.esm_gain = gain
		var plot := RetainingPlot.new()
		sm.track_manager = plot
		var slice := SensorManager.CycleFacts.new(um.units)
		sm._esm_pass_indexed(slice, um.units.find(listener), 1.0, SensorManager.Antennas.new(listener))
		assert_eq(plot.observed, [emitter])
		if plot.first != null:
			assert_eq(plot.first.sensor_id, "second" if gain == 0.0 else "first")
			var expected := float(Detection.best_esm(listener, emitter)["range_nm"])
			assert_eq(plot.first.quality, 1.0 - 3.0 / expected)
		plot.free()
	sm.free()
	tm.free()
	um.free()
	Terrain.clear()


func test_two_intercepts_do_not_overwrite_a_report_the_plot_retained() -> void:
	var world := _world()
	var um: UnitManager = world[0]
	var tm: TrackManager = world[1]
	var sm: SensorManager = world[2]
	var listener := _named(um, "Burke")
	var first := _named(um, "Nanchang")
	var second := _named(um, "Eye")
	first.position = Vector2(-3, 0)
	second.position = Vector2(0, 6)
	for u in um.units:
		u.radar_on = u == first or u == second
	var plot := RetainingPlot.new()
	sm.track_manager = plot
	var slice := SensorManager.CycleFacts.new(um.units)
	sm._esm_pass_indexed(slice, um.units.find(listener), 1.0, SensorManager.Antennas.new(listener))
	assert_eq(plot.observed, [first, second])
	assert_eq(plot.first.target, first)
	assert_eq(plot.first.error_axis_deg, plot.bearings[0])
	assert_eq(plot.first.position, plot.plotted[0])
	assert_true(plot.plotted[0] != plot.plotted[1])
	sm.free()
	plot.free()
	tm.free()
	um.free()
	Terrain.clear()
