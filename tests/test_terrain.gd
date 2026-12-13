extends TestCase
## Terrain geometry: what is ashore, what a sight line clears and what a hull may do about it.

const ISLAND := {
	"id": "test_island",
	"name": "Test Island",
	"elevation_m": 300.0,
	"points_nm": [[-5, -5], [5, -5], [5, 5], [-5, 5]],
}


func _load(land: Array) -> void:
	Terrain.load_from({"terrain": {"land": land}})


func test_open_ocean_is_untouched() -> void:
	Terrain.clear()
	assert_true(Terrain.is_empty(), "no scenario terrain")
	assert_true(not Terrain.is_land(Vector2(10, 10)), "nothing is ashore")
	assert_true(not Terrain.masks_line_of_sight(Vector2(-50, 0), 25.0, Vector2(50, 0), 25.0), "nothing masks")
	assert_true(not Terrain.blocks_path(Vector2(-50, 0), Vector2(50, 0)), "nothing blocks")
	assert_eq(Terrain.first_land_contact(Vector2(-50, 0), Vector2(50, 0)), -1.0, "no coast to hit")
	assert_eq(Terrain.constrain_step(Vector2.ZERO, Vector2(1, 1)), Vector2(1, 1), "step is free")
	assert_eq(Terrain.distance_to_land_nm(Vector2.ZERO), INF, "no land at any range")


func test_a_scenario_without_terrain_loads_as_open_ocean() -> void:
	_load([ISLAND])
	Terrain.load_from({"units": []})
	assert_true(Terrain.is_empty(), "the previous scenario's coast is gone")


func test_point_in_land() -> void:
	_load([ISLAND])
	assert_eq(Terrain.landmasses.size(), 1, "one landmass")
	assert_true(Terrain.is_land(Vector2.ZERO), "middle of the island")
	assert_true(Terrain.is_land(Vector2(4.9, 0)), "just inside the beach")
	assert_true(not Terrain.is_land(Vector2(5.1, 0)), "just off the beach")
	assert_true(not Terrain.is_land(Vector2(40, 40)), "open water")
	assert_near(Terrain.distance_to_land_nm(Vector2(9, 0)), 4.0, 0.01, "four miles off")
	assert_eq(Terrain.distance_to_land_nm(Vector2(1, 1)), 0.0, "ashore")


func test_a_bay_is_water() -> void:
	# A C-shaped landmass: the water inside the arms is still water.
	_load([{
		"name": "Cape Test",
		"elevation_m": 200.0,
		"points_nm": [[-10, -10], [10, -10], [10, -6], [-6, -6], [-6, 6], [10, 6], [10, 10], [-10, 10]],
	}])
	assert_true(Terrain.is_land(Vector2(-8, 0)), "the spine of the cape")
	assert_true(not Terrain.is_land(Vector2(5, 0)), "the bay between the arms")
	assert_true(Terrain.is_land(Vector2(0, 8)), "the northern arm")


func test_high_ground_masks_two_ships() -> void:
	_load([ISLAND])
	var west := Vector2(-20, 0)
	var east := Vector2(20, 0)
	assert_true(Terrain.masks_line_of_sight(west, 25.0, east, 25.0), "island between two mastheads")
	assert_true(not Terrain.masks_line_of_sight(west, 25.0, Vector2(-20, 40), 25.0), "clear water to the north")


func test_an_aircraft_sees_over_the_island() -> void:
	_load([ISLAND])
	assert_true(not Terrain.masks_line_of_sight(Vector2(-20, 0), 8000.0, Vector2(20, 0), 25.0), "8 km up, looking down")
	assert_true(Terrain.masks_line_of_sight(Vector2(-20, 0), 150.0, Vector2(20, 0), 25.0), "150 m is not enough")


func test_low_ground_does_not_mask() -> void:
	var sandbar := ISLAND.duplicate()
	sandbar["elevation_m"] = 5.0
	_load([sandbar])
	assert_true(not Terrain.masks_line_of_sight(Vector2(-8, 0), 25.0, Vector2(8, 0), 25.0), "a five metre sandbar hides nothing")


func test_sound_does_not_go_through_rock() -> void:
	_load([ISLAND])
	assert_true(Terrain.blocks_path(Vector2(-20, 0), Vector2(20, 0)), "across the island")
	assert_true(not Terrain.blocks_path(Vector2(-20, 20), Vector2(20, 20)), "around the north")
	# Height is irrelevant to sound: the same path masks nothing for a high flyer but still
	# stops an acoustic path.
	assert_true(not Terrain.masks_line_of_sight(Vector2(-20, 0), 9000.0, Vector2(20, 0), 9000.0), "two aircraft see each other")
	assert_true(Terrain.blocks_path(Vector2(-20, 0), Vector2(20, 0)), "sound still blocked")


func test_first_land_contact() -> void:
	_load([ISLAND])
	assert_near(Terrain.first_land_contact(Vector2(-20, 0), Vector2(20, 0)), 0.375, 0.001, "hits the west shore")
	assert_eq(Terrain.first_land_contact(Vector2(-20, 20), Vector2(20, 20)), -1.0, "passes north of it")


func test_a_hull_stops_at_the_beach() -> void:
	_load([ISLAND])
	assert_eq(Terrain.constrain_step(Vector2(-6, 0), Vector2(-4, 0)), Vector2(-6, 0), "straight at the shore, stopped")
	assert_eq(Terrain.constrain_step(Vector2(-6, 0), Vector2(-4, 2)), Vector2(-6, 2), "glancing, slides along the coast")
	assert_eq(Terrain.constrain_step(Vector2(-20, 0), Vector2(-19, 0)), Vector2(-19, 0), "open water is free")


func test_nearest_water() -> void:
	_load([ISLAND])
	var w := Terrain.nearest_water(Vector2(0, 0), Vector2(-30, 0))
	assert_true(not Terrain.is_land(w), "the fallback is wet")
	assert_true(w.x < -5.0, "it backed out the way it came")
	var out := Terrain.nearest_water(Vector2(2, 2))
	assert_true(not Terrain.is_land(out), "with no approach it heads out to sea")
	assert_eq(Terrain.nearest_water(Vector2(30, 30)), Vector2(30, 30), "open water is left alone")


func test_elevation_raster_matches_the_polygon() -> void:
	_load([ISLAND])
	assert_near(Terrain.elevation_at(Vector2.ZERO), 300.0, 0.5, "the middle is high ground")
	assert_eq(Terrain.elevation_at(Vector2(30, 30)), 0.0, "the sea is at sea level")


func test_round_trip_through_json() -> void:
	_load([ISLAND])
	var saved := Terrain.to_dict()
	Terrain.clear()
	assert_true(Terrain.is_empty(), "cleared")
	Terrain.load_from({"terrain": saved})
	assert_eq(Terrain.landmasses.size(), 1, "reloaded")
	assert_eq(Terrain.landmasses[0].name, "Test Island", "kept its name")
	assert_true(Terrain.masks_line_of_sight(Vector2(-20, 0), 25.0, Vector2(20, 0), 25.0), "still masks after a round trip")


func test_a_degenerate_polygon_is_ignored() -> void:
	_load([{"name": "Sliver", "points_nm": [[0, 0], [1, 1]]}])
	assert_true(Terrain.is_empty(), "two points do not enclose anything")


func test_earth_bulge_matches_the_radar_horizon() -> void:
	# A 25 m masthead's horizon is HORIZON_K * sqrt(25) nm; at exactly that range the sea has
	# risen to eye level, which is the same statement the bulge makes.
	var horizon := Detection.radar_horizon_nm(25.0, 0.0)
	assert_near(Geo.earth_bulge_m(horizon, 0.0001), 0.0, 0.01, "no drop at the observer")
	assert_near(Geo.earth_bulge_m(horizon * 0.5, horizon * 0.5) * 4.0, 25.0, 0.05, "the far end sits on the horizon")

# --- What land does to the fight ----------------------------------------------------------

func _radar(surface_nm: float, antenna_m: float) -> SensorSpec:
	var s := SensorSpec.new()
	s.id = "test_radar"
	s.kind = "radar"
	s.range_surface_nm = surface_nm
	s.range_air_nm = surface_nm * 2.0
	s.antenna_height_m = antenna_m
	return s


func _ship(faction: String, pos: Vector2, radar: SensorSpec = null) -> Unit:
	var spec := PlatformSpec.new()
	spec.short_name = "FFG Test"
	spec.domain = "surface"
	spec.max_speed_kn = 30.0
	spec.cruise_speed_kn = 15.0
	spec.turn_rate_deg_s = 6.0
	spec.accel_kn_s = 5.0
	spec.signature_factor = 1.0
	spec.mast_height_m = 25.0
	spec.health = 100.0
	var u := Unit.new()
	u.spec = spec
	u.faction = faction
	u.callsign = "%s-1" % faction
	u.position = pos
	u.health = 100.0
	if radar != null:
		u.sensors.append(radar)
	return u


func _flyer(faction: String, pos: Vector2, altitude_m: float) -> Unit:
	var u := _ship(faction, pos)
	u.spec.domain = "air"
	u.spec.max_speed_kn = 900.0
	u.spec.max_altitude_m = 12000.0
	u.spec.altitude_rate_m_s = 30.0
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = altitude_m
	u.ordered_altitude_m = altitude_m
	return u


func test_an_island_hides_a_ship_from_radar() -> void:
	# A radar with plenty of reach and a clear horizon: only the ground is in the way.
	var observer := _ship("BLUE", Vector2(-20, 0), _radar(200.0, 4000.0))
	observer.altitude_m = 0.0
	var target := _ship("RED", Vector2(20, 0))
	Terrain.clear()
	var open_water := Detection.radar_quality(observer, target)
	assert_true(open_water > 0.0, "seen across open water")
	_load([ISLAND])
	assert_near(Detection.radar_quality(observer, target), 0.0, 1e-6, "the island is in the way")
	target.position = Vector2(0, 30)
	assert_true(Detection.radar_quality(observer, target) > 0.0, "clear water north of it")


func test_an_aircraft_over_the_island_is_still_seen() -> void:
	_load([ISLAND])
	var observer := _ship("BLUE", Vector2(-20, 0), _radar(200.0, 4000.0))
	var high := _flyer("RED", Vector2(20, 0), 9000.0)
	assert_true(Detection.radar_quality(observer, high) > 0.0, "an aircraft is above the hill")


func test_sound_and_bearings_stop_at_the_coast() -> void:
	_load([ISLAND])
	var west := _ship("BLUE", Vector2(-20, 0))
	var east := _ship("RED", Vector2(20, 0))
	assert_true(Detection.acoustic_path_blocked(west, east), "no acoustic path through an island")
	assert_true(Detection.terrain_masks(west, east), "no radar or ESM path either")
	east.position = Vector2(-20, 30)
	assert_true(not Detection.acoustic_path_blocked(west, east), "clear water is clear")


func test_a_sea_skimmer_has_no_line_of_fire_over_land() -> void:
	var skimmer := WeaponSpec.new()
	skimmer.id = "test_asm"
	skimmer.type = "asm"
	skimmer.profile = "sea_skimming"
	skimmer.max_range_nm = 80.0
	skimmer.speed_kn = 480.0
	skimmer.target_types = PackedStringArray(["surface"])
	var shooter := _ship("BLUE", Vector2(-20, 0))
	shooter.weapons.append(skimmer)
	shooter.magazines[skimmer.id] = 8
	var target := _ship("RED", Vector2(20, 0))
	var t := Track.new()
	t.id = "T1001"
	t.owner_faction = "BLUE"
	t.truth = target
	t.position = target.position
	t.status = Track.Status.ACTIVE
	t.domain = "surface"
	Terrain.clear()
	assert_true(Combat.check_engagement(shooter, skimmer, t)["ok"], "clear shot over open water")
	_load([ISLAND])
	var blocked := Combat.check_engagement(shooter, skimmer, t)
	assert_true(not blocked["ok"], "the island is in the way")
	assert_eq(blocked["reason"], "NO LINE OF FIRE", "and it says so")
	# A round that flies over the weather does not care about a 300 m hill.
	skimmer.profile = "high"
	assert_true(Combat.check_engagement(shooter, skimmer, t)["ok"], "a high-flying round clears it")
	assert_true(Combat.profile_is_surface_bound(WeaponSpec.new()), "the default profile stays low")


func test_a_hull_cannot_be_ordered_onto_land() -> void:
	_load([ISLAND])
	var um := UnitManager.new()
	var ship := _ship("BLUE", Vector2(-20, 0))
	var jet := _flyer("BLUE", Vector2(-20, 0), 6000.0)
	um.add_unit(ship)
	um.add_unit(jet)
	assert_true(not um.issue_order(ship, Order.move(Vector2.ZERO)), "a ship is refused")
	assert_true(ship.waypoints.is_empty(), "and takes no waypoint from it")
	assert_true(um.issue_order(jet, Order.move(Vector2.ZERO)), "an aircraft overflies it")
	assert_true(um.issue_order(ship, Order.move(Vector2(-20, 30))), "open water is fine")
	um.free()


func test_a_ship_driven_at_a_coast_follows_it() -> void:
	_load([ISLAND])
	var ship := _ship("BLUE", Vector2(-6.0, 0.0))
	ship.heading_deg = 90.0  # due east, straight at the beach
	ship.ordered_heading_deg = 90.0
	ship.speed_kn = 30.0
	ship.ordered_speed_kn = 30.0
	for i in 400:
		Movement.step(ship, 0.25)
	assert_true(not Terrain.is_land(ship.position), "it is still in the water")
	assert_true(ship.position.x <= -4.9, "it did not cross the beach")
	var flyer := _flyer("BLUE", Vector2(-6.0, 0.0), 6000.0)
	flyer.heading_deg = 90.0
	flyer.ordered_heading_deg = 90.0
	flyer.speed_kn = 400.0
	flyer.ordered_speed_kn = 400.0
	for i in 400:
		Movement.step(flyer, 0.25)
	assert_true(flyer.position.x > 0.0, "an aircraft flies straight over")


func test_a_waypoint_ashore_is_dropped() -> void:
	_load([ISLAND])
	var ship := _ship("BLUE", Vector2(-20, 0))
	ship.waypoints.append(Vector2.ZERO)
	ship.ordered_speed_kn = 20.0
	Movement.step(ship, 0.25)
	assert_true(ship.waypoints.is_empty(), "an unreachable waypoint does not survive a tick")
	assert_near(ship.ordered_speed_kn, 0.0, 1e-6, "and the ship stops rather than steering at the beach")


func test_a_screen_station_ashore_is_moved_to_water() -> void:
	_load([ISLAND])
	var leader := _ship("BLUE", Vector2(-14, 0))
	var consort := _ship("BLUE", Vector2(-16, 4))
	consort.formation_leader = leader
	consort.formation_offset = Vector2(0.0, 16.0)  # sixteen miles ahead, i.e. on the island
	leader.heading_deg = 90.0
	var station := Formation.station_for(consort)
	assert_true(not Terrain.is_land(station), "the station is in the water")


func test_open_bearing_turns_along_a_coast() -> void:
	_load([ISLAND])
	var from := Vector2(-20, 0)
	assert_near(Terrain.open_bearing_deg(from, 0.0, 30.0), 0.0, 1e-6, "north is already clear")
	var away := Terrain.open_bearing_deg(from, 90.0, 40.0)
	assert_true(absf(Geo.heading_delta(90.0, away)) > 1.0, "due east is not")
	assert_true(not Terrain.blocks_path(from, from + Geo.heading_to_vector(away) * 40.0), "the chosen bearing is clear")


## The engine's polygon test double-counts where its ray runs through a vertex, which left a
## hair-thin line of "land" across open water south of Cyprus in the Tartus chart: Mistral's step
## landed on it and she sat there for hours. The open sea there is sea, and the coast is still land.
func test_a_chart_sized_polygon_has_no_phantom_land_lines() -> void:
	Terrain.load_from(ScenarioLoader.load_file("res://data/scenarios/med_01_tartus.json"))
	var phantom := Vector2(-54.00552, -30.50199)
	assert_true(not Terrain.is_land(phantom), "open water south of Cyprus")
	assert_true(Terrain.land_at(phantom) == null)
	var mistral := Vector2(-54.00676, -30.50188)
	var step := Geo.heading_to_vector(94.9) * Geo.knots_to_nm_per_s(18.0) * 0.25
	assert_eq(Terrain.constrain_step(mistral, mistral + step), mistral + step, "a ship steaming east there keeps going")
	assert_true(Terrain.is_land(Vector2(105.4, 28.2)), "the Tartus battery still stands ashore")
	Terrain.clear()


func test_terrain_state_does_not_leak_into_later_tests() -> void:
	# The whole suite runs in one process, so a coastline left loaded here would silently change
	# every sensor result in every file that runs after this one.
	Terrain.clear()
	assert_true(Terrain.is_empty(), "terrain resets")
	assert_eq(Terrain.elevation_at(Vector2.ZERO), 0.0, "and so does the raster")


func test_the_landmass_index_finds_exactly_what_the_exhaustive_search_finds() -> void:
	# The index only shrinks the work. Every line, long or short, on the chart or wandering off
	# it, must give the same land span as testing every landmass. The small charts normally skip
	# the index; it is forced on here so all five charts exercise it.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var indexed := 0
	for id in ["pacific_02_taiwan_strait", "aegis_bastion", "cold_war_03_carrier", "gulf_01_hormuz", "med_01_tartus"]:
		Terrain.load_from(ScenarioLoader.load_file("res://data/scenarios/%s.json" % id))
		if Terrain._index_cols > 0:
			indexed += 1
		else:
			Terrain._build_index(true)
		assert_true(Terrain._index_cols > 0, "%s is compared through the index" % id)
		var area := Terrain.bounds.grow(80.0)
		var mismatches := 0
		for i in 3000:
			var a := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			var reach: float = [0.5, 6.0, 40.0, 300.0][i % 4]
			var b: Vector2 = a + Vector2.from_angle(rng.randf() * TAU) * reach * rng.randf()
			if Terrain._land_span(a, b) != Terrain._land_span_exhaustive(a, b):
				mismatches += 1
		assert_eq(mismatches, 0, "%s: indexed and exhaustive spans agree" % id)
	assert_eq(indexed, 3, "only the three large charts build it on their own")
	Terrain.clear()
	assert_eq(Terrain._index_cols, 0, "and clearing the chart drops it")


func test_the_height_shortcut_never_changes_a_sight_line() -> void:
	# A sight line that clears the tallest ground on the chart is answered without walking it.
	# The answer must always be the walk's: random lines on every shipped chart, short and long,
	# from the wave tops to high altitude at either end, asked with and without the shortcut.
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var heights: Array[float] = [0.0, 4.0, 25.0, 60.0, 219.0, 221.0, 449.0, 451.0, 452.0, 900.0, 3000.0, 9000.0]
	var charts := 0
	var lines := 0
	var masked := 0
	var settled := 0
	for file in DirAccess.get_files_at("res://data/scenarios"):
		if not file.ends_with(".json"):
			continue
		Terrain.load_from(ScenarioLoader.load_file("res://data/scenarios/" + file))
		if Terrain.landmasses.is_empty():
			continue
		charts += 1
		# A fixed 60 nm margin makes the compact island exercises sample
		# almost entirely outside their charts. Scale the margin on small
		# charts and retain the full 1,500 comparisons on every mission.
		var extent := maxf(Terrain.bounds.size.x, Terrain.bounds.size.y)
		var area := Terrain.bounds.grow(minf(60.0, 0.5 * extent))
		var mismatches := 0
		for i in 1500:
			var a := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			var reach: float = [3.0, 25.0, 80.0, 250.0][i % 4]
			var b: Vector2 = a + Vector2.from_angle(rng.randf() * TAU) * reach * rng.randf()
			var ha: float = heights[rng.randi() % heights.size()] if rng.randf() < 0.7 else rng.randf_range(0.0, 12000.0)
			var hb: float = heights[rng.randi() % heights.size()] if rng.randf() < 0.7 else rng.randf_range(0.0, 12000.0)
			Terrain.height_shortcut = false
			var walked := Terrain.masks_line_of_sight(a, ha, b, hb)
			Terrain.height_shortcut = true
			if Terrain.masks_line_of_sight(a, ha, b, hb) != walked:
				mismatches += 1
			lines += 1
			masked += 1 if walked else 0
			var span := Terrain._land_span(a, b)
			if span.x <= span.y and Terrain._clears_every_hill(a.distance_to(b), span, ha, hb):
				settled += 1
		assert_eq(mismatches, 0, "%s: the shortcut gives the walk's answer" % file)
	Terrain.height_shortcut = true
	Terrain.clear()
	assert_true(charts >= 5, "every chart with a coast is tried")
	print("    %d charts, %d lines: %d masked, %d settled without a walk" % [charts, lines, masked, settled])
	# Both outcomes must be common, or the comparison proves little.
	assert_true(masked > lines / 20, "%d of %d lines are masked" % [masked, lines])
	assert_true(settled > lines / 10, "%d of %d lines are settled without a walk" % [settled, lines])


## A small chart is routed on a fine grid (Terrain.HARBOUR_SPAN_NM), because the one-mile cells and
## half-mile margin of a regional chart close any channel narrower than about two miles. Two
## headlands 24 miles from end to end leave a sound eight cables wide: the way from one side to the
## other is through it, not round the far end of either.
func test_a_narrow_sound_on_a_small_chart_is_sailed_through_not_round() -> void:
	_load([
		{"id": "north_head", "name": "North Head", "elevation_m": 120.0, "points_nm": [[-0.5, 0.4], [0.5, 0.4], [0.7, 6], [0.5, 12], [-0.5, 12], [-0.7, 6]]},
		{"id": "south_head", "name": "South Head", "elevation_m": 90.0, "points_nm": [[-0.5, -12], [0.5, -12], [0.7, -6], [0.5, -0.4], [-0.5, -0.4], [-0.7, -6]]}])
	assert_true(maxf(Terrain.bounds.size.x, Terrain.bounds.size.y) <= Terrain.HARBOUR_SPAN_NM, "a chart small enough for the harbour grid")
	var start := Vector2(-3.0, 1.5)
	var end := Vector2(3.0, 1.5)
	var straight := start.distance_to(end)
	assert_true(Terrain.first_land_contact_exhaustive(start, end) >= 0.0, "North Head is in the way")
	var course := Terrain.sea_route(start, end)
	assert_true(course.size() > 1 and course[-1] == end, "a turn through the sound")
	# Through the sound is under 7 miles; round either head is over 22.
	assert_true(Terrain.route_length_nm(start, course) < straight + 1.5, "%.1f NM for a %.1f NM crossing" % [Terrain.route_length_nm(start, course), straight])
	var at := start
	var through := false
	for p in course:
		assert_eq(Terrain.first_land_contact_exhaustive(at, p), -1.0, "clear of both headlands")
		assert_true(not Terrain.is_land_exhaustive(p))
		through = through or (absf(p.x) <= 0.7 and absf(p.y) < 0.4)
		at = p
	assert_true(through, "a turning point lies in the sound itself")
	assert_true(Terrain.sea_route(start, Vector2(0.0, 3.0)).is_empty(), "a point ashore is still refused")
	# The same both ways, and a hull given the order makes the turns and arrives.
	assert_true(Terrain.route_length_nm(end, Terrain.sea_route(end, start)) < straight + 1.5)
	var ship := _ship("BLUE", start)
	ship.heading_deg = 90.0
	ship.apply_order(Order.move(end))
	var sailed := 0.0
	for i in 12000:
		var was := ship.position
		Movement.step(ship, 0.25)
		sailed += was.distance_to(ship.position)
		assert_true(not Terrain.is_land_exhaustive(ship.position), "the hull stays afloat")
		if ship.waypoints.is_empty() and ship.speed_kn <= 0.01:
			break
	assert_true(ship.position.distance_to(end) < 0.1 and ship.speed_kn <= 0.01, "the hull arrives and stops, at %s" % ship.position)
	assert_true(sailed < straight + 2.5, "it sailed %.1f NM" % sailed)
	Terrain.clear()


## The large-chart case of the same question, on the regional grid.
func test_a_local_detour_rounds_the_island_and_every_leg_clears_land() -> void:
	# The Strait of Hormuz chart: an island four miles across lies between the two points.
	Terrain.load_from(ScenarioLoader.load_file("res://data/scenarios/gulf_01_hormuz.json"))
	var start := Vector2(-17.0, 33.5)
	var end := Vector2(-8.5, 33.5)
	assert_true(Terrain.first_land_contact_exhaustive(start, end) >= 0.0)
	var course := Terrain.sea_route(start, end)
	assert_true(course.size() > 1 and course[-1] == end, "the island still requires a turn")
	assert_true(Terrain.route_length_nm(start, course) < 2.0 * start.distance_to(end), "a turn round the island, not a tour of the strait")
	var at := start
	for p in course:
		assert_eq(Terrain.first_land_contact_exhaustive(at, p), -1.0, "clear of every shoreline")
		assert_true(not Terrain.is_land_exhaustive(p))
		at = p
	assert_true(Terrain.is_land_exhaustive(Vector2(-12.5, 33.6)))
	assert_true(Terrain.sea_route(start, Vector2(-12.5, 33.6)).is_empty(), "a point ashore is still refused")
	# There must be room to make the turns as well as a clear path between them.
	var ship := _ship("BLUE", start)
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	ship.health = ship.spec.health
	ship.heading_deg = 66.0
	ship.apply_order(Order.move(end))
	for i in 24000:
		Movement.step(ship, 0.25)
		assert_true(not Terrain.is_land_exhaustive(ship.position), "the destroyer stays afloat")
		if ship.waypoints.is_empty() and ship.speed_kn <= 0.01:
			break
	assert_true(ship.position.distance_to(end) < 0.1 and ship.speed_kn <= 0.01, "the destroyer arrives and stops")
	Terrain.clear()
