extends TestCase

const DT := 0.25


func _make(speed: float, heading := 0.0) -> Unit:
	var spec := PlatformSpec.new()
	spec.max_speed_kn = 30.0
	spec.cruise_speed_kn = 15.0
	spec.turn_rate_deg_s = 3.0
	spec.accel_kn_s = 0.25
	var u := Unit.new()
	u.spec = spec
	u.speed_kn = speed
	u.ordered_speed_kn = speed
	u.heading_deg = heading
	u.ordered_heading_deg = heading
	return u


func _run(u: Unit, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		Movement.step(u, DT)
		t += DT


func test_straight_north() -> void:
	var u := _make(10.0, 0.0)
	_run(u, 3600.0)
	assert_near(u.position.y, 10.0, 0.01, "10 kn for 1 h = 10 nm north (float32 drift ok)")
	assert_near(u.position.x, 0.0, 0.01)


func test_straight_east() -> void:
	var u := _make(20.0, 90.0)
	_run(u, 1800.0)
	assert_near(u.position.x, 10.0, 1e-3, "20 kn for 30 min = 10 nm east")


func test_open_water_clears_the_coast_timer_and_releases_a_hull_under_way() -> void:
	Terrain.clear()
	var u := _make(0.0)
	u.spec.domain = "surface"
	u.coast_blocked_s = Movement.COAST_BLOCKED_S
	u.coast_blocked = true
	Movement.step(u, DT)
	assert_eq(u.coast_blocked_s, 0.0)
	assert_true(u.coast_blocked, "a stopped ship retains its report")
	u.ordered_speed_kn = 10.0
	_run(u, 5.0)
	assert_true(u.speed_kn >= 1.0 and not u.coast_blocked, "making way clears the report")


func test_turn_rate() -> void:
	var u := _make(10.0, 0.0)
	u.apply_order(Order.set_course(90.0))
	_run(u, 10.0)
	assert_near(u.heading_deg, 30.0, 1e-3, "3 deg/s for 10 s")
	_run(u, 60.0)
	assert_near(u.heading_deg, 90.0, 1e-3, "settles on ordered course")


func test_a_steady_course_still_wraps_and_obeys_a_new_speed_cap() -> void:
	var ship := _make(15.0, -90.0)
	ship.formation_speed_cap_kn = 8.0
	Movement.step(ship, DT)
	assert_eq(ship.heading_deg, 270.0)
	assert_near(ship.speed_kn, 15.0 - ship.spec.accel_kn_s * DT)
	ship.ordered_heading_deg = 270.0
	ship.components["propulsion"] = 0.0
	ship.formation_speed_cap_kn = INF
	_run(ship, 60.0)
	assert_eq(ship.heading_deg, 270.0)
	assert_near(ship.speed_kn, ship.effective_max_speed())


func test_shortest_turn() -> void:
	var u := _make(10.0, 350.0)
	u.apply_order(Order.set_course(10.0))
	_run(u, 5.0)
	assert_near(u.heading_deg, 5.0, 1e-3, "turns through north, not the long way")


func test_speed_clamp_and_accel() -> void:
	var u := _make(0.0)
	u.apply_order(Order.set_speed(999.0))
	assert_near(u.ordered_speed_kn, 30.0, 1e-6, "clamped to max")
	_run(u, 20.0)
	assert_near(u.speed_kn, 5.0, 1e-3, "0.25 kn/s for 20 s")


func test_waypoint_arrival_stops() -> void:
	var u := _make(0.0, 0.0)
	u.apply_order(Order.move(Vector2(0.0, 5.0)))
	assert_near(u.ordered_speed_kn, 15.0, 1e-6, "MOVE from stop uses cruise speed")
	_run(u, 3600.0)
	assert_true(u.waypoints.is_empty(), "waypoint consumed")
	assert_near(u.position.y, 5.0, 0.3, "stops near waypoint")
	assert_near(u.speed_kn, 0.0, 1e-3, "all stop after final waypoint")


func test_waypoint_append() -> void:
	var u := _make(10.0, 0.0)
	u.apply_order(Order.move(Vector2(0.0, 5.0)))
	u.apply_order(Order.move(Vector2(5.0, 5.0), true))
	assert_eq(u.waypoints.size(), 2)
	u.apply_order(Order.move(Vector2(9.0, 9.0)))
	assert_eq(u.waypoints.size(), 1, "non-append replaces route")


func test_final_leg_allows_for_stopping_distance() -> void:
	Terrain.clear()
	for id in ["usn_cvn_ford", "usn_helo_mh60r"]:
		var u := Unit.new()
		u.spec = DataDB.platform(id)
		if u.is_aircraft():
			u.flight_state = Unit.FlightState.AIRBORNE
		u.speed_kn = u.spec.max_speed_kn
		u.ordered_speed_kn = u.speed_kn
		var end := Vector2(0, 4)
		u.apply_order(Order.move(Vector2(0, 1)))
		u.apply_order(Order.move(end, true))
		_run(u, 3600.0 / u.speed_kn)
		assert_near(u.speed_kn, u.spec.max_speed_kn, 0.01, "no braking for an intermediate waypoint")
		_run(u, 900)
		assert_true(u.waypoints.is_empty(), id)
		assert_near(u.speed_kn, 0, 0.001, id)
		assert_near(u.position.distance_to(end), 0, Movement.ARRIVAL_MIN_NM, id + " should stop at its destination")


func test_route_can_reach_a_waypoint_inside_its_turning_circle() -> void:
	Terrain.clear()
	for side in [-1, 1]:
		var u := _make(20)
		u.spec.length_m = 300
		var corner := Vector2(side * 0.4, 0)
		u.apply_order(Order.move(corner))
		u.apply_order(Order.move(Vector2(0, -3), true))
		var nearest := INF
		for i in 4800:
			Movement.step(u, DT)
			nearest = minf(nearest, u.position.distance_to(corner))
			if u.waypoints.size() < 2:
				break
		assert_true(nearest <= Movement.ARRIVAL_MIN_NM, "the close waypoint is visited, not skipped")
		assert_eq(u.waypoints, [Vector2(0, -3)], "the route advances without circling forever")


func test_close_turn_does_not_keep_steaming_straight_into_a_coast() -> void:
	Terrain.load_from({"terrain": {"land": [{"points_nm": [[-10, 0.2], [10, 0.2], [10, 20], [-10, 20]]}]}})
	var u := _make(20)
	u.spec.length_m = 300
	u.apply_order(Order.move(Vector2(0.4, 0)))
	u.apply_order(Order.move(Vector2(0, -3), true))
	_run(u, 650)
	assert_eq(u.waypoints, [Vector2(0, -3)])
	assert_true(not Terrain.is_land(u.position))
	assert_true(u.position.y < 0 and not u.coast_blocked, "the hull has turned away from the coast")
	_run(u, 300)
	assert_true(u.waypoints.is_empty() and u.speed_kn == 0.0)
	assert_true(u.position.distance_to(Vector2(0, -3)) <= Movement.ARRIVAL_MIN_NM, "stopped at the final waypoint")
	Terrain.clear()
