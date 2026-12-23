extends TestCase
## Regressions from the sensor review: air plots through a turn, coast look-ahead, neutral shipping
## on its lanes, ranges worked from bearings, and which tanker a thirsty jet goes to.

const NEUTRAL_MISSIONS: Array[String] = ["aegis_bastion", "cold_war_01_convoy", "gulf_01_hormuz", "med_01_tartus", "northern_passage", "pacific_02_taiwan_strait"]


func _sim(scenario: String, seed := 7) -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = seed
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	sim.load_scenario("res://data/scenarios/%s.json" % scenario)
	return sim


func _done(sim: Simulation) -> void:
	sim.unit_manager.clear()
	sim.free()
	Terrain.clear()


func _named(sim: Simulation, part: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign.contains(part):
			return u
	return null


func _airborne(sim: Simulation, platform: String, faction: String, callsign: String, at: Vector2, altitude_m: float) -> Unit:
	var a := Unit.new()
	a.spec = DataDB.platform(platform)
	a.faction = faction
	a.callsign = callsign
	a.health = a.spec.health
	a.flight_state = Unit.FlightState.AIRBORNE
	a.position = at
	a.altitude_m = altitude_m
	a.ordered_altitude_m = altitude_m
	a.fuel_s = a.spec.endurance_s
	sim.unit_manager.add_unit(a)
	return a


# --- An air plot through a turn -----------------------------------------------------------------

## A jet 90 miles north of the carrier runs in at 450 knots and reverses six minutes later.
func _reversing_jet(sim: Simulation) -> Unit:
	sim.ai_enabled = false
	var carrier := _named(sim, "Eisenhower")
	carrier.radar_on = true
	var jet := _airborne(sim, "cw90_f14a", "RED", "BOGEY", carrier.position + Vector2(0, 90), 9000.0)
	jet.heading_deg = 180.0
	jet.ordered_heading_deg = 180.0
	jet.speed_kn = 450.0
	jet.ordered_speed_kn = 450.0
	SimClock.advance(360.0)
	jet.ordered_heading_deg = 0.0
	return jet


func test_a_radar_plot_follows_a_jet_through_a_reversal() -> void:
	var sim := _sim("cold_war_03_carrier")
	var jet := _reversing_jet(sim)
	var before := sim.track_manager.find_track("BLUE", jet)
	assert_near(absf(Geo.heading_delta(before.course_deg, 180.0)), 0.0, 5.0, "a steady run is plotted straight")
	assert_near(before.speed_kn, 450.0, 25.0)
	while absf(Geo.heading_delta(jet.heading_deg, 0.0)) > 1.0 and SimClock.sim_time < 600.0:
		SimClock.advance(5.0)
	SimClock.advance(90.0)
	var t := sim.track_manager.find_track("BLUE", jet)
	assert_true(t.has_kinematics)
	assert_true(absf(Geo.heading_delta(t.course_deg, 0.0)) <= 20.0, "course %.0f 90 s after steadying on north" % t.course_deg)
	assert_near(t.speed_kn, 450.0, 90.0, "speed after the turn")
	_done(sim)


func test_a_jet_lost_soon_after_a_turn_stays_inside_its_stated_error() -> void:
	for silent_after: float in [15.0, 40.0, 100.0]:
		var sim := _sim("cold_war_03_carrier")
		var jet := _reversing_jet(sim)
		SimClock.advance(silent_after)
		var t := sim.track_manager.find_track("BLUE", jet)
		for u in sim.unit_manager.units:
			u.radar_on = false
		while true:
			SimClock.advance(20.0)
			if t.status == Track.Status.LOST:
				break
			var miss := t.position.distance_to(jet.position)
			assert_true(miss <= t.position_error_nm, "radar lost %.0f s after the turn, held %.0f s: %.1f nm off, %.1f stated" % [silent_after, t.age_s(SimClock.sim_time), miss, t.position_error_nm])
		_done(sim)


## The test for a turn must not mistake a coarse set's scatter for one.
func test_a_steady_jet_on_a_coarse_set_keeps_its_long_fit() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tm := TrackManager.new()
	var jet := Unit.new()
	jet.spec = PlatformSpec.new()
	jet.spec.domain = "air"
	jet.faction = "RED"
	var step := Geo.knots_to_nm_per_s(450.0)
	var worst_course := 0.0
	var worst_speed := 0.0
	for second in range(1, 901):
		var now := float(second)
		var at := Vector2(0.0, 300.0 - step * now)
		var c := SensorContact.make(jet, at + Vector2(rng.randfn(0.0, 2.0), rng.randfn(0.0, 2.0)), 4.0, 0.5, 1.0, 200.0, "radar")
		c.altitude_m = 9000.0
		tm.observe_contact("BLUE", c, now, 1.0)
		tm.tick(now, 1.0)
		if second >= 320:
			var t := tm.find_track("BLUE", jet)
			worst_course = maxf(worst_course, absf(Geo.heading_delta(t.course_deg, 180.0)))
			worst_speed = maxf(worst_speed, absf(t.speed_kn - 450.0))
	tm.free()
	assert_true(worst_course < 4.0 and worst_speed < 25.0, "worst %.1f deg, %.0f kn off" % [worst_course, worst_speed])


# --- Coast look-ahead ---------------------------------------------------------------------------

func test_the_open_bearing_is_one_a_hull_can_sail() -> void:
	var sim := _sim("gulf_01_hormuz", 2)
	# The strait and the water off Qeshm and Musandam, where Thondor 1 went ashore: the coarse height
	# grid shows water in places the drawn coastline does not.
	var asked := 0
	var onto_land: Array[String] = []
	for x in range(-40, 21, 3):
		for y in range(-15, 58, 3):
			var from := Vector2(x, y)
			if Terrain.is_land(from):
				continue
			for wanted: float in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
				var bearing := Terrain.open_bearing_deg(from, wanted, 3.0)
				asked += 1
				if not Terrain.sea_leg_clear(from, from + Geo.heading_to_vector(bearing) * 3.0):
					onto_land.append("%s wanted %.0f, sent %.0f" % [from, wanted, bearing])
	assert_true(asked > 1000)
	assert_eq(onto_land.size(), 0, "sent onto the coast: %s" % [onto_land.slice(0, 4)])
	_done(sim)


func test_a_hemmed_in_hull_takes_the_longest_water() -> void:
	# A pool with a wall close by to the east and further off everywhere else.
	var ring: Array = []
	for wall: Array in [[[2, -30], [30, -30], [30, 30], [2, 30]], [[-30, -30], [-12, -30], [-12, 30], [-30, 30]],
			[[-12, 6], [2, 6], [2, 30], [-12, 30]], [[-12, -30], [2, -30], [2, -6], [-12, -6]]]:
		ring.append({"id": "wall_%d" % ring.size(), "name": "", "elevation_m": 100, "points_nm": wall})
	Terrain.load_from({"terrain": {"land": ring}})
	var bearing := Terrain.open_bearing_deg(Vector2.ZERO, 90.0, 40.0)
	assert_true(Terrain.first_land_contact(Vector2.ZERO, Geo.heading_to_vector(bearing) * 40.0) * 40.0 > 8.0, "chose %.0f, straight at the near wall" % bearing)
	Terrain.clear()


func test_withdrawing_missile_boats_stay_off_the_beach() -> void:
	var sim := _sim("gulf_01_hormuz", 2)
	var aground := {}
	sim.unit_manager.blocked_by_coast.connect(func(u: Unit) -> void:
		if u.callsign.begins_with("Thondor"):
			aground[u.callsign] = int(aground.get(u.callsign, 0)) + 1)
	SimClock.advance(4200.0)
	assert_eq(aground, {}, "no missile boat is stopped by the coast")
	_done(sim)


# --- Neutral shipping ---------------------------------------------------------------------------

func test_no_shipped_neutral_has_a_route_it_does_not_sail() -> void:
	for file in DirAccess.get_files_at("res://data/scenarios"):
		if not file.ends_with(".json"):
			continue
		var sc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/" + file))
		var ships: Array = sc.get("units", []).duplicate()
		for e: Dictionary in sc.get("events", []):
			ships.append_array(e.get("reinforcements", []))
			for v: Dictionary in e.get("variants", []):
				ships.append_array(v.get("reinforcements", []))
		for u: Dictionary in ships:
			if u.has("patrol_nm") and str(u.get("faction", "")) in sc.get("neutral_factions", []):
				assert_true(bool(u.get("follow_route", false)), "%s: %s has a route and no order to sail it" % [file, u.callsign])
				var first: Array = u.patrol_nm[0]
				var toward := Geo.bearing_deg(Vector2(u.position_nm[0], u.position_nm[1]), Vector2(first[0], first[1]))
				assert_true(absf(Geo.heading_delta(float(u.heading_deg), toward)) < 1.0, "%s: %s starts on her lane" % [file, u.callsign])


## Ten hours is the longest watch any of these missions allows.
func test_neutral_shipping_keeps_moving_clear_of_the_coast() -> void:
	for mission in NEUTRAL_MISSIONS:
		var sim := _sim(mission, 2)
		var ships: Array[Unit] = []
		for u in sim.unit_manager.units:
			if u.faction in sim.track_manager.neutral_factions:
				ships.append(u)
		var hours := 1.0
		for o: Dictionary in sim.scenario.objectives.victory + sim.scenario.objectives.loss:
			if o.type == "time_elapsed":
				hours = maxf(hours, float(o.seconds) / 3600.0)
		if mission == "med_01_tartus":
			hours = 6.0  # no clock on this one: longer than the passage takes
		assert_true(not ships.is_empty(), mission)
		for u in ships:
			var blocked := false
			var slowest := INF
			for i in int(hours * 3600.0 * 2.0):
				Movement.step(u, 0.5)
				blocked = blocked or u.coast_blocked
				slowest = minf(slowest, u.speed_kn)
			assert_true(not blocked, "%s: %s is stopped by the coast" % [mission, u.callsign])
			assert_true(slowest > 3.0, "%s: %s stops in the lane (%.1f kn)" % [mission, u.callsign, slowest])
		_done(sim)


## Her loss is a defeat, so her lane has to keep her inside the reach of the screen's area missiles,
## and on the group's side of the pickets, for the whole four hours.
func test_the_protected_trader_stays_under_the_groups_cover() -> void:
	var sim := _sim("aegis_bastion", 2)
	var trader := _named(sim, "Northern Trader")
	var carrier := _named(sim, "Eisenhower")
	var escort := _named(sim, "Truxtun")
	var picket := _named(sim, "Gettysburg")
	var reach := 0.0
	for w in escort.weapons:
		if w.type == "sam":
			reach = maxf(reach, w.max_range_nm)
	# The screen is held on a fixed axis, so the escort stays this far off the carrier all watch.
	var station := escort.position - carrier.position
	var furthest := 0.0
	var ahead_of_picket := 0
	for minute in 4 * 60:
		for step in 120:
			for u: Unit in [carrier, picket, trader]:
				Movement.step(u, 0.5)
		furthest = maxf(furthest, trader.position.distance_to(carrier.position + station))
		ahead_of_picket += int(trader.position.x > picket.position.x)
	assert_true(furthest < reach * 0.8, "up to %.0f nm from the escort, whose missiles reach %.0f" % [furthest, reach])
	assert_eq(ahead_of_picket, 0, "never on the enemy's side of the pickets")
	_done(sim)


# --- Ranges worked from bearings ----------------------------------------------------------------

## A quiet submarine's five minutes on one leg and ten on the next against a steady ship, a look (the
## mean of a sample's worth) every ten seconds, run after run: [solutions given, runs that ever gave one grossly wrong, description of the first].
func _passive_batch(seed: int, near_nm: float, far_nm: float, runs: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var solved := 0
	var gross := 0
	var example := ""
	for run in runs:
		var target := Geo.heading_to_vector(rng.randf() * 360.0) * rng.randf_range(near_nm, far_nm)
		var drift := Geo.heading_to_vector(rng.randf() * 360.0) * Geo.knots_to_nm_per_s(rng.randf_range(4.0, 16.0))
		var course := rng.randf() * 360.0
		var turn: float = [60.0, -60.0, 90.0, -90.0][rng.randi() % 4]
		var own := Vector2.ZERO
		var history := []
		var index := {}
		var got := false
		var bad := false
		for look in range(1, 91):
			var t := look * 10
			if t == 310:
				course += turn
			own += Geo.heading_to_vector(course) * Geo.knots_to_nm_per_s(8.0) * 10.0
			target += drift * 10.0
			var c := SensorContact.new()
			c.bearing_key = "s"
			c.bearing_origin = own
			c.bearing_accuracy_deg = 0.5
			c.bearing_range_limit_nm = 32.0
			c.bearing_speed_limit_kn = 40.0
			c.error_axis_deg = fposmod(Geo.bearing_deg(own, target) + rng.randfn(0.0, 0.5), 360.0)
			BearingSolution.add(history, c, float(t), index)
			if t % 30 != 0 or t <= 120:
				continue
			var e := BearingSolution.estimate(history, float(t))
			if e.is_empty():
				continue
			if float(e["quality"]) < TrackManager.RANGE_ACCEPT_QUALITY:
				continue  # not good enough for the plot to take up
			got = true
			var miss := (e["position"] as Vector2).distance_to(target)
			if miss > 0.5 * own.distance_to(target) and miss > 2.0 * float(e["major"]):
				bad = true
				if example == "":
					example = "run %d t=%d true %.1f nm, plotted %.1f, ellipse %.1f, quality %.2f" % [run, t, own.distance_to(target), own.distance_to(e["position"]), e["major"], e["quality"]]
		solved += int(got)
		gross += int(bad)
	return [solved, gross, example]


func test_no_passive_range_is_confident_and_far_short() -> void:
	var solved := 0
	for band: Array in [[4.0, 8.0, 110], [8.0, 14.0, 70], [14.0, 20.0, 40]]:
		var out := _passive_batch(29, band[0], band[1], band[2])
		solved += out[0]
		assert_eq(out[1], 0, "%s nm: %s" % [band, out[2]])
	assert_true(solved >= 60, "and the bearings still give a range where they can (%d runs)" % solved)


# --- Which tanker, if any -----------------------------------------------------------------------

## Jets at bingo a hundred miles from the deck, and a tanker 120 miles further out. Returns how
## many got aboard, and how many took fuel.
func _thirsty(tanker_fuel: float, offload: float, jets: int) -> Array:
	var sim := _sim("cold_war_03_carrier")
	sim.ai_enabled = false
	var deck := _named(sim, "Eisenhower")
	deck.waypoints.clear()
	deck.patrol_active = false
	deck.ordered_speed_kn = 0.0
	deck.speed_kn = 0.0
	deck.position = Vector2.ZERO
	var tanker := _airborne(sim, "cw90_kc10a", "BLUE", "TANKER", Vector2(0, 220), 8000.0)
	tanker.tanker_offload_s = tanker.spec.tanker_offload_s * offload
	tanker.fuel_s = tanker.spec.endurance_s * tanker_fuel
	var section: Array[Unit] = []
	for i in jets:
		var jet := _airborne(sim, "cw90_f14a", "BLUE", "JET%d" % i, Vector2(i * 4, 100), 8000.0)
		jet.home = deck
		deck.embarked.append(jet)
		jet.fuel_s = sim.aviation_manager.return_fuel_required(jet, deck) + 60.0
		section.append(jet)
	for u: Unit in section + [tanker]:
		u.speed_kn = 350.0
		u.ordered_speed_kn = 350.0
		Movement.enter_hold(u, u.position)
	var joined := {}
	sim.aviation_manager.aircraft_tanking.connect(func(a: Unit, _t: Unit) -> void: joined[a] = a.fuel_s)
	var filled := {}
	for i in 120:
		SimClock.advance(60.0)
		for jet: Unit in joined:
			if jet.fuel_s > float(joined[jet]) + 300.0 and jet.airborne():
				filled[jet] = true
	var home := 0
	for jet in section:
		home += int(jet.alive)
	_done(sim)
	return [home, filled.size()]


func test_a_jet_does_not_fly_out_to_a_tanker_that_cannot_get_it_home() -> void:
	assert_eq(_thirsty(0.32, 1.0, 1)[0], 1, "a tanker down to its own reserve")


func test_a_section_does_not_share_a_tanker_that_cannot_fill_it() -> void:
	assert_eq(_thirsty(0.9, 0.1, 4)[0], 4, "four jets and a tenth of an offload")


func test_a_full_tanker_still_keeps_a_section_flying() -> void:
	assert_eq(_thirsty(1.0, 1.0, 4), [4, 4], "all four refuel and all four come home")
