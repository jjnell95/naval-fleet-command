extends TestCase
## Aircraft exist to put a sensor somewhere other than where the ship is, and fuel is what that
## costs. These tests pin the deck cycle, the fuel clock, and the reach that altitude buys.

const DT := 0.25


func _ship_spec(capacity := 1) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "DDG Test"
	p.domain = "surface"
	p.max_speed_kn = 30.0
	p.cruise_speed_kn = 16.0
	p.health = 110.0
	p.signature_factor = 1.0
	p.mast_height_m = 30.0
	p.acoustic_signature = 1.0
	p.aircraft_capacity = capacity
	p.turnaround_s = 600.0  # short of a real deck cycle, long enough to observe
	return p


func _helo_spec(endurance := 3600.0) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "Helo Test"
	p.domain = "air"
	p.max_speed_kn = 145.0
	p.cruise_speed_kn = 110.0
	p.turn_rate_deg_s = 6.0
	p.accel_kn_s = 2.0
	p.health = 20.0
	p.signature_factor = 0.25
	p.cruise_altitude_m = 500.0
	p.max_altitude_m = 3500.0
	p.altitude_rate_m_s = 8.0
	p.endurance_s = endurance
	p.can_hover = true
	p.launch_time_s = 60.0
	p.recovery_time_s = 60.0
	p.sonobuoy_count = 4
	p.sonobuoy_sensitivity_nm = 24.0
	p.sonobuoy_life_s = 1800.0
	return p


func _boat_spec() -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "SSK Test"
	p.domain = "subsurface"
	p.max_speed_kn = 20.0
	p.cruise_speed_kn = 6.0
	p.acoustic_signature = 0.05
	p.max_depth_m = 240.0
	p.patrol_depth_m = 90.0
	p.depth_rate_m_s = 2.0
	p.health = 45.0
	return p


func _unit(spec: PlatformSpec, faction: String, pos: Vector2, speed := 0.0) -> Unit:
	var u := Unit.new()
	u.spec = spec
	u.faction = faction
	u.callsign = "%s-%d" % [faction, randi() % 1000]
	u.position = pos
	u.speed_kn = speed
	u.ordered_speed_kn = speed
	u.health = spec.health
	return u


class Harness:
	extends RefCounted
	var um: UnitManager
	var av: AviationManager
	var tm: TrackManager
	var sm: SensorManager

	func free_all() -> void:
		if sm != null:
			sm.free()
		if tm != null:
			tm.free()
		av.free()
		um.free()


func _harness(units: Array, with_sensors := false) -> Harness:
	var h := Harness.new()
	h.um = UnitManager.new()
	for u: Unit in units:
		h.um.add_unit(u)
	h.av = AviationManager.new()
	h.av.unit_manager = h.um
	if with_sensors:
		h.tm = TrackManager.new()
		h.sm = SensorManager.new()
		h.sm.unit_manager = h.um
		h.sm.track_manager = h.tm
		h.sm.aviation_manager = h.av
		h.sm.rng.seed = 4
	return h


func _embark(parent: Unit, aircraft: Unit) -> void:
	aircraft.home = parent
	aircraft.home_callsign = parent.callsign
	aircraft.fuel_s = aircraft.spec.endurance_s
	aircraft.sonobuoys = aircraft.spec.sonobuoy_count
	parent.embarked.append(aircraft)


func _run(h: Harness, seconds: float, now_start := 0.0) -> float:
	var now := now_start
	for i in int(seconds / DT):
		now += DT
		h.um.tick(DT)
		h.av.tick(DT, now)
	return now


# --- Deck cycle --------------------------------------------------------------------------

func test_a_stowed_aircraft_is_not_on_the_board() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	assert_true(not helo.is_engageable(), "a helicopter in the hangar cannot be found or hit")
	assert_true(not helo.airborne())
	assert_eq(ship.stowed_aircraft().size(), 1, "but it is available")
	var h := _harness([ship, helo])
	assert_eq(h.um.get_engageable_units("BLUE").size(), 1, "only the ship counts")
	h.free_all()


func test_every_deck_state_rides_the_moving_ship_but_final_approach_stays_in_the_air() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2(12, 5), 15.0)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, helo])
	ship.heading_deg = 90.0
	ship.ordered_heading_deg = 90.0
	helo.countermeasure_reload_s = 2.0 * DT
	for state in [Unit.FlightState.TURNAROUND, Unit.FlightState.RESERVE, Unit.FlightState.STOWED, Unit.FlightState.LAUNCHING]:
		helo.flight_state = state
		helo.speed_kn = 4.0
		helo.altitude_m = 3.0
		h.um.tick(DT)
		assert_eq(helo.position, ship.position)
		assert_eq(helo.heading_deg, ship.heading_deg)
		assert_eq(helo.speed_kn, 0.0)
		assert_eq(helo.altitude_m, 0.0)
		assert_true(not helo.is_engageable())
		if state == Unit.FlightState.TURNAROUND:
			assert_eq(helo.countermeasure_reload_s, DT, "a timer can outlive the sortie")
	assert_eq(helo.countermeasure_reload_s, 0.0)
	helo.flight_state = Unit.FlightState.RECOVERING
	helo.position = Vector2(10, 5)
	helo.altitude_m = 38.0
	h.um.tick(DT)
	assert_true(helo.in_flight() and helo.is_engageable() and not helo.airborne())
	assert_eq(helo.position, Vector2(10, 5), "only AviationManager flies final approach")
	assert_eq(helo.altitude_m, 38.0)
	h.free_all()


func test_launch_takes_time_then_puts_the_aircraft_up() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, helo])
	assert_true(h.av.launch(ship) != null, "launch accepted")
	assert_eq(helo.flight_state, Unit.FlightState.LAUNCHING)
	_run(h, 30.0)
	assert_eq(helo.flight_state, Unit.FlightState.LAUNCHING, "still on the deck at 30 s")
	_run(h, 40.0, 30.0)
	assert_true(helo.airborne(), "airborne after the launch time")
	assert_true(helo.fuel_s > helo.spec.endurance_s - 30.0, "with full tanks")
	assert_eq(helo.sonobuoys, 4)
	h.free_all()


func test_launching_an_empty_hangar_is_refused() -> void:
	var ship := _unit(_ship_spec(0), "BLUE", Vector2.ZERO)
	var h := _harness([ship])
	var reasons: Array[String] = []
	h.av.launch_rejected.connect(func(_p: Unit, r: String) -> void: reasons.append(r))
	assert_true(h.av.launch(ship) == null)
	assert_eq(reasons.size(), 1)
	assert_eq(reasons[0], "NO AIRCRAFT AVAILABLE")
	h.free_all()


func test_fuel_burns_faster_at_speed() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var slow := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, slow)
	var h := _harness([ship, slow])
	h.av.launch(ship)
	var now := _run(h, 70.0)
	# Leave the short automatic departure leg. This compares two sustained speeds,
	# so neither sample should include braking and hovering at the departure point.
	assert_true(h.um.issue_order(slow, Order.move(Vector2(0, 30))))
	slow.ordered_speed_kn = slow.spec.flight_speed("patrol")
	slow.speed_kn = slow.spec.flight_speed("patrol")
	var before := slow.fuel_s
	now = _run(h, 200.0, now)
	assert_near(slow.speed_kn, slow.spec.flight_speed("patrol"))
	var patrol_burn := before - slow.fuel_s
	slow.speed_kn = slow.spec.max_speed_kn
	slow.ordered_speed_kn = slow.spec.max_speed_kn
	before = slow.fuel_s
	_run(h, 200.0, now)
	assert_near(slow.speed_kn, slow.spec.max_speed_kn)
	var dash_burn := before - slow.fuel_s
	assert_true(dash_burn > patrol_burn * 1.3, "a dash uses materially more fuel than economical forward patrol")
	h.free_all()


func test_bingo_fuel_sends_it_home_and_it_recovers() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(1800.0), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, helo])
	h.av.launch(ship)
	# GDScript lambdas capture locals by value, so a counter has to live in a reference type.
	var bingo_calls: Array[String] = []
	h.av.aircraft_bingo.connect(func(a: Unit) -> void: bingo_calls.append(a.callsign))
	var now := _run(h, 70.0)
	helo.position = Vector2(0.0, 8.0)  # out on task, six minutes from the deck
	helo.ordered_speed_kn = helo.spec.cruise_speed_kn
	# Wind the tanks down to just above bingo so the decision happens promptly.
	helo.fuel_s = helo.spec.endurance_s * 0.30
	now = _run(h, 60.0, now)
	assert_eq(bingo_calls.size(), 1, "warned once when the tanks got low")
	assert_true(helo.returning, "and turned for home")
	now = _run(h, 400.0, now)
	assert_eq(helo.flight_state, Unit.FlightState.TURNAROUND, "aboard, but being turned round")
	assert_true(helo.fuel_s < helo.spec.endurance_s, "not refuelled the instant the wheels touch")
	assert_true(ship.stowed_aircraft().is_empty(), "and not yet a sortie the ship has")
	_run(h, 700.0, now)
	assert_eq(helo.flight_state, Unit.FlightState.STOWED, "ready again once the deck has turned it")
	assert_near(helo.fuel_s, helo.spec.endurance_s, 1.0, "refuelled")
	assert_true(helo.alive)
	h.free_all()


func test_running_the_tanks_dry_loses_the_aircraft() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(200.0), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, helo])
	h.av.launch(ship)
	var lost: Array[String] = []
	h.av.aircraft_lost.connect(func(_a: Unit, r: String) -> void: lost.append(r))
	var now := _run(h, 70.0)
	helo.position = Vector2(0.0, 400.0)  # far too far to get back
	helo.home = null  # and nowhere to divert to
	_run(h, 400.0, now)
	assert_eq(lost.size(), 1)
	assert_eq(lost[0], "OUT OF FUEL")
	assert_true(not helo.alive)
	h.free_all()


func test_a_stranded_aircraft_diverts_to_another_deck() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var consort := _unit(_ship_spec(), "BLUE", Vector2(0.0, 4.0))
	consort.callsign = "Consort"
	var helo := _unit(_helo_spec(1800.0), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, consort, helo])
	h.av.launch(ship)
	var now := _run(h, 70.0)
	helo.position = Vector2(0.0, 6.0)
	helo.fuel_s = helo.spec.endurance_s * 0.30
	Damage.apply(ship, 500.0)  # the deck it came from is gone
	_run(h, 1400.0, now)
	assert_eq(helo.home, consort, "it found somewhere else to land")
	assert_eq(helo.flight_state, Unit.FlightState.STOWED)
	assert_true(helo.alive, "losing the ship should cost the sortie, not the airframe")
	h.free_all()


# --- What altitude buys ------------------------------------------------------------------

func _radar(surface := 40.0, air := 200.0, antenna := 20.0) -> SensorSpec:
	var s := SensorSpec.new()
	s.kind = "radar"
	s.range_surface_nm = surface
	s.range_air_nm = air
	s.antenna_height_m = antenna
	return s


func test_an_aircraft_at_altitude_is_seen_from_far_off() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	ship.sensors.append(_radar())
	var helo_spec := _helo_spec()
	var helo := _unit(helo_spec, "RED", Vector2(0.0, 40.0))
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 500.0
	var reach := Detection.best_radar_air_range_nm(ship, helo.spec.signature_factor, helo.altitude_m)
	assert_true(reach > 40.0, "a helicopter at 500 m is well over the horizon of a ship's mast")
	assert_true(Detection.radar_quality(ship, helo) > 0.0, "so it is detected at 40 nm")
	helo.flight_state = Unit.FlightState.STOWED
	assert_near(Detection.radar_quality(ship, helo), 0.0, 1e-6, "in a hangar it is nothing at all")


func test_an_airborne_radar_sees_ships_far_past_a_ships_horizon() -> void:
	var mpa_spec := _helo_spec()
	mpa_spec.cruise_altitude_m = 8000.0
	mpa_spec.max_altitude_m = 12000.0
	var mpa := _unit(mpa_spec, "BLUE", Vector2.ZERO)
	mpa.flight_state = Unit.FlightState.AIRBORNE
	mpa.altitude_m = 8000.0
	mpa.sensors.append(_radar(120.0, 200.0, 3.0))
	var ship := _unit(_ship_spec(), "RED", Vector2(0.0, 60.0))
	var from_air := Detection.best_radar_range_nm(mpa, 1.0, ship.spec.mast_height_m)
	var surface_ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	surface_ship.sensors.append(_radar(120.0, 200.0, 20.0))
	var from_deck := Detection.best_radar_range_nm(surface_ship, 1.0, ship.spec.mast_height_m)
	assert_true(from_air > from_deck * 3.0, "height is the whole reason to put a radar in an aeroplane")
	assert_true(Detection.radar_quality(mpa, ship) > 0.0, "60 nm is nothing from eight kilometres up")


# --- Dipping sonar and buoys -------------------------------------------------------------

func _dipping_set() -> SensorSpec:
	var s := SensorSpec.new()
	s.kind = "sonar"
	s.passive_sensitivity_nm = 38.0
	s.active_range_nm = 11.0
	s.bearing_accuracy_deg = 1.0
	s.self_noise_tolerance = 0.95
	s.requires_hover = true
	return s


func test_a_dipping_set_only_works_after_deployment() -> void:
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.sensors.append(_dipping_set())
	var boat := _unit(_boat_spec(), "RED", Vector2(0.0, 3.0), 6.0)
	boat.depth_m = 90.0

	helo.speed_kn = 110.0
	helo.altitude_m = 500.0
	assert_true(not helo.is_hovering())
	assert_near(Detection.best_passive_sonar(helo, boat)["range_nm"], 0.0, 1e-6, "a set in the air hears nothing")

	helo.speed_kn = 0.0
	helo.altitude_m = 50.0
	assert_true(helo.is_hovering())
	assert_near(Detection.best_passive_sonar(helo, boat)["range_nm"], 0.0, 1e-6, "hover alone never deploys the array")
	helo.apply_order(Order.deploy_dipping_sonar())
	for second in 100:
		Movement.step(helo, 1.0)
	assert_true(Detection.best_passive_sonar(helo, boat)["range_nm"] > 3.0, "and then it hears the boat")


func test_buoy_orders_and_automatic_spacing_use_live_friendly_drops_over_water() -> void:
	var a := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	a.sonobuoys = 1
	var h := _harness([a])
	var order := Order.deploy_sonobuoy()
	assert_true(not UnitManager.can_accept_order(a, order))
	a.flight_state = Unit.FlightState.AIRBORNE
	Terrain.load_from({"terrain": {"land": [{"points_nm": [[-2, -2], [2, -2], [2, 2], [-2, 2]]}]}})
	assert_true(CdsMenus.buoy_item([a]).disabled)
	assert_true(not h.um.issue_order(a, order))
	assert_eq(h.av.deploy_sonobuoy(a, 1.25), null)
	assert_eq(a.sonobuoys, 1)
	Terrain.clear()
	var wing := _unit(_helo_spec(), "BLUE", Vector2.ONE)
	wing.flight_state = Unit.FlightState.AIRBORNE
	assert_true(not CdsMenus.buoy_item([wing, a]).disabled)
	assert_true(UnitManager.can_accept_order(a, order))
	var b := h.av.deploy_sonobuoy(a, 1.25)
	assert_eq(a.sonobuoys, 0)
	assert_true(CdsMenus.buoy_item([a]).disabled)
	assert_true(h.av.buoy_near(wing, 4.0, b.expires_at - DT))
	assert_true(not h.av.buoy_near(wing, 4.0, b.expires_at))
	wing.faction = "RED"
	assert_true(not h.av.buoy_near(wing, 4.0, 2.0))
	h.free_all()


func test_one_buoy_gives_a_bearing_and_crossed_buoys_give_a_position() -> void:
	var boat := _unit(_boat_spec(), "RED", Vector2.ZERO, 6.0)
	boat.depth_m = 90.0
	var ship := _unit(_ship_spec(), "BLUE", Vector2(0.0, 200.0))  # far away, contributing nothing
	var h := _harness([ship, boat], true)

	var b1 := Sonobuoy.new()
	b1.id = 1
	b1.faction = "BLUE"
	b1.position = Vector2(1.0, 0.0)
	b1.sensitivity_nm = 24.0
	b1.expires_at = 9999.0
	h.av.sonobuoys.append(b1)
	h.sm.run_cycle(1.0)
	var t: Track = h.tm.get_tracks("BLUE")[0]
	assert_eq(t.source, "sonobuoy")
	var single_error := t.error_major_nm
	assert_true(single_error > 1.5, "one directional buoy gives no range")

	var b2 := Sonobuoy.new()
	b2.id = 2
	b2.faction = "BLUE"
	b2.position = Vector2(0.0, 1.0)
	b2.sensitivity_nm = 24.0
	b2.expires_at = 9999.0
	h.av.sonobuoys.append(b2)
	h.sm.run_cycle(2.0)
	assert_true(t.error_major_nm < single_error, "usefully crossed measured bearings resolve position")
	assert_true(t.position.distance_to(boat.position) < 2.0, "close to the truth")
	h.free_all()


func test_buoys_only_report_contacts_in_the_water() -> void:
	var b := Sonobuoy.new()
	b.faction = "BLUE"
	b.expires_at = 60.0
	var ship := _unit(_ship_spec(), "RED", Vector2(0, 1), 10.0)
	var site := _unit(_ship_spec(), "RED", Vector2(1, 0))
	site.spec.domain = "land"
	var h := _harness([site, ship], true)
	h.av.sonobuoys.append(b)
	h.sm.run_cycle(1.0)
	assert_eq(b.reach_against(site), 0.0)
	assert_eq(b.reach_against(_unit(_helo_spec(), "RED", Vector2.ZERO)), 0.0)
	assert_true(h.tm.find_track("BLUE", site) == null)
	assert_true(h.tm.find_track("BLUE", ship) != null)
	h.free_all()


func test_buoys_stop_listening_when_they_expire() -> void:
	var b := Sonobuoy.new()
	b.expires_at = 100.0
	assert_true(b.alive_at(50.0))
	assert_true(not b.alive_at(150.0))


func test_a_buoy_hears_a_fast_boat_further_than_a_slow_one() -> void:
	var b := Sonobuoy.new()
	b.sensitivity_nm = 24.0
	var slow := _unit(_boat_spec(), "RED", Vector2.ZERO, 4.0)
	slow.depth_m = 90.0
	var fast := _unit(_boat_spec(), "RED", Vector2.ZERO, 16.0)
	fast.depth_m = 90.0
	assert_true(b.reach_against(fast) > b.reach_against(slow) * 1.5, "the same acoustics as everything else")


# --- What can shoot what -----------------------------------------------------------------

func test_air_defence_can_engage_aircraft_but_torpedoes_cannot() -> void:
	var sam := DataDB.weapon("essm_family")
	var torp := DataDB.weapon("mk54_lwt")
	assert_true(sam != null and torp != null)
	if sam == null or torp == null:
		return
	var helo := _unit(_helo_spec(), "RED", Vector2.ZERO)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 500.0
	assert_true(WeaponManager.can_target(sam, helo), "a surface-to-air missile is for exactly this")
	assert_true(not WeaponManager.can_target(torp, helo), "a torpedo is not")
	assert_true(sam.damage > 0.0, "and it has to actually do damage, not just intercept")


func test_only_land_attack_rounds_can_strike_a_shore_station() -> void:
	var base := DataDB.platform("shore_air_station")
	assert_true(base != null)
	if base == null:
		return
	assert_eq(base.domain, "land")
	var station := _unit(base, "RED", Vector2.ZERO)
	for wid in ["rgm_84_harpoon", "mk48_adcap", "essm_family", "kalibr_asm"]:
		var w := DataDB.weapon(wid)
		if w != null:
			assert_true(not WeaponManager.can_target(w, station), "%s cannot strike a land target" % wid)
	for wid in ["tomahawk_block_v", "nsm_strike_missile", "tomahawk_tlam_v"]:
		var w := DataDB.weapon(wid)
		if w != null:
			assert_true(WeaponManager.can_target(w, station), "%s is a land-attack round" % wid)


# --- Movement ----------------------------------------------------------------------------

func test_altitude_changes_at_the_stated_rate() -> void:
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.apply_order(Order.set_altitude(800.0))
	for i in int(50.0 / DT):
		Movement.step(helo, DT)
	assert_near(helo.altitude_m, 400.0, 1.0, "8 m/s for 50 s")
	helo.apply_order(Order.set_altitude(99999.0))
	assert_near(helo.ordered_altitude_m, helo.spec.max_altitude_m, 1e-6, "clamped to the ceiling")


func test_a_stowed_aircraft_rides_with_its_ship() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	ship.position = Vector2(10.0, 5.0)
	Movement.step(helo, DT)
	assert_eq(helo.position, ship.position, "it goes where the ship goes")
	assert_near(helo.altitude_m, 0.0, 1e-6)
	# This standalone fixture has no UnitManager to break the reciprocal deck links.
	helo.home = null
	ship.embarked.clear()


# --- Shipped data ------------------------------------------------------------------------

func test_shipped_aviation_data_loads() -> void:
	for pid in ["usn_helo_mh60r", "usn_mpa_p8a", "rfn_strike_su30sm"]:
		var p := DataDB.platform(pid)
		assert_true(p != null, "%s loads" % pid)
		if p == null:
			continue
		assert_eq(p.domain, "air")
		assert_true(p.endurance_s > 0.0, "%s has fuel" % pid)
		assert_true(p.cruise_altitude_m > 0.0 and p.altitude_rate_m_s > 0.0, "%s can climb" % pid)
		for sid in p.sensor_ids:
			assert_true(DataDB.sensor(sid) != null, "%s uses a real sensor" % pid)
		for wid in p.weapon_loadout:
			assert_true(DataDB.weapon(wid) != null, "%s carries a real weapon" % pid)
	var helo := DataDB.platform("usn_helo_mh60r")
	if helo != null:
		assert_true(helo.can_hover, "a helicopter can stop")
		assert_true(helo.sonobuoy_count > 0)
	var mpa := DataDB.platform("usn_mpa_p8a")
	if mpa != null:
		assert_true(not mpa.can_hover, "a Poseidon cannot")
		assert_true(mpa.sonobuoy_count > helo.sonobuoy_count, "but it carries far more buoys")
	var dipping := DataDB.sensor("an_aqs_22")
	assert_true(dipping != null and dipping.requires_hover, "the dipping set is flagged as such")


func test_ships_that_operate_helicopters_have_somewhere_to_put_them() -> void:
	for pid in ["usn_ddg_arleigh_burke_iia", "rnon_ffg_fridtjof_nansen"]:
		var p := DataDB.platform(pid)
		assert_true(p != null and p.aircraft_capacity > 0, "%s has a hangar" % pid)


# --- Tanking ------------------------------------------------------------------------------
## A tanker is what turns a strike radius into an operating radius. These pin the part that
## matters: a receiver at bingo takes fuel instead of the deck, and cannot drain a tanker dry.

## A deck that can work fixed-wing aircraft. A helicopter deck cannot, which is the rule these
## tests kept tripping over before the fixture admitted what it was.
func _carrier_spec(capacity := 8) -> PlatformSpec:
	var p := _ship_spec(capacity)
	p.short_name = "CVN Test"
	p.category = "carrier"
	p.aviation_facility = "catobar"
	p.launch_spots = 4
	p.recovery_spots = 1
	p.turnaround_s = 600.0
	return p


func _tanker_spec() -> PlatformSpec:
	var p := _helo_spec(20000.0)
	p.short_name = "Tanker Test"
	p.can_hover = false
	p.cruise_speed_kn = 280.0
	p.max_speed_kn = 320.0
	p.cruise_altitude_m = 8000.0
	p.tanker_offload_s = 6000.0
	p.launch_requirement = "catobar"
	return p


func _receiver_spec() -> PlatformSpec:
	var p := _helo_spec(3600.0)
	p.short_name = "Receiver Test"
	p.can_hover = false
	p.cruise_speed_kn = 400.0
	p.max_speed_kn = 900.0
	p.cruise_altitude_m = 9000.0
	p.can_refuel = true
	p.launch_requirement = "catobar"
	return p


func test_a_thirsty_aircraft_takes_the_basket_instead_of_the_deck() -> void:
	var ship := _unit(_carrier_spec(4), "BLUE", Vector2.ZERO)
	var jet := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 40.0))
	var tanker := _unit(_tanker_spec(), "BLUE", Vector2(0.0, 42.0))
	_embark(ship, jet)
	_embark(ship, tanker)
	var h := _harness([ship, jet, tanker])
	h.av.launch(ship)
	h.av.launch(ship)
	var now := _run(h, 70.0)
	# Both airborne and well out on task; put the tanker where it belongs and run the jet down.
	jet.flight_state = Unit.FlightState.AIRBORNE
	tanker.flight_state = Unit.FlightState.AIRBORNE
	tanker.position = Vector2(0.0, 42.0)
	tanker.fuel_s = tanker.spec.endurance_s
	tanker.tanker_offload_s = tanker.spec.tanker_offload_s
	jet.position = Vector2(0.0, 40.0)
	jet.fuel_s = jet.spec.endurance_s * 0.29
	var joined: Array[String] = []
	h.av.aircraft_tanking.connect(func(a: Unit, _t: Unit) -> void: joined.append(a.callsign))
	now = _run(h, 120.0, now)
	assert_eq(joined.size(), 1, "it went looking for give before it went looking for the deck")
	assert_true(not jet.returning, "and did not turn for home")
	var before := jet.fuel_s
	_run(h, 240.0, now)
	assert_true(jet.fuel_s > before, "took fuel on the basket")
	assert_true(tanker.tanker_offload_s < tanker.spec.tanker_offload_s, "which came out of the tanker")
	h.free_all()


func test_a_receiver_with_no_tanker_still_goes_home() -> void:
	var ship := _unit(_carrier_spec(2), "BLUE", Vector2.ZERO)
	var jet := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, jet)
	var h := _harness([ship, jet])
	h.av.launch(ship)
	var now := _run(h, 70.0)
	jet.position = Vector2(0.0, 20.0)
	jet.fuel_s = jet.spec.endurance_s * 0.29
	_run(h, 120.0, now)
	assert_true(jet.returning, "no basket in the sky means the deck is the only option")
	h.free_all()


# --- Off-map basing -----------------------------------------------------------------------

func test_an_aircraft_with_no_deck_flies_off_the_chart_rather_than_running_dry() -> void:
	var raider := _unit(_receiver_spec(), "RED", Vector2(0.0, 60.0))
	raider.flight_state = Unit.FlightState.AIRBORNE
	raider.fuel_s = raider.spec.endurance_s * 0.29
	raider.ordered_speed_kn = raider.spec.cruise_speed_kn
	var h := _harness([raider])
	h.av.map_center = Vector2.ZERO
	h.av.map_extent_nm = 160.0
	var gone: Array[String] = []
	h.av.aircraft_departed.connect(func(a: Unit) -> void: gone.append(a.callsign))
	var now := _run(h, 120.0)
	assert_true(raider.returning, "it turned for home even though home is not on the plot")
	assert_true(not raider.waypoints.is_empty(), "and steered for an edge")
	_run(h, 700.0, now)
	assert_eq(gone.size(), 1, "it left the chart")
	assert_true(not raider.alive, "and is off the board")
	h.free_all()


func test_losing_the_tanker_sends_the_receiver_home() -> void:
	var ship := _unit(_carrier_spec(4), "BLUE", Vector2.ZERO)
	var jet := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 40.0))
	var tanker := _unit(_tanker_spec(), "BLUE", Vector2(0.0, 42.0))
	_embark(ship, jet)
	_embark(ship, tanker)
	var h := _harness([ship, jet, tanker])
	h.av.launch(ship)
	h.av.launch(ship)
	var now := _run(h, 70.0)
	jet.flight_state = Unit.FlightState.AIRBORNE
	tanker.flight_state = Unit.FlightState.AIRBORNE
	tanker.tanker_offload_s = tanker.spec.tanker_offload_s
	jet.position = Vector2(0.0, 40.0)
	tanker.position = Vector2(0.0, 42.0)
	jet.fuel_s = jet.spec.endurance_s * 0.29
	now = _run(h, 120.0, now)
	assert_true(jet.tanking_on == tanker, "joined on the tanker")
	Damage.apply(tanker, 500.0)  # the tanker is shot down mid-join
	_run(h, 10.0, now)
	assert_true(jet.tanking_on == null, "unplugged")
	assert_true(jet.returning, "and turned for the deck rather than carrying on below bingo")
	h.free_all()


# --- Selected aircraft and recovery destinations -------------------------------------------

func _airfield_spec(capacity := 8) -> PlatformSpec:
	var p := _carrier_spec(capacity)
	p.domain = "land"
	p.short_name = "Air Station Test"
	p.aviation_facility = "airfield"
	p.max_speed_kn = 0.0
	p.cruise_speed_kn = 0.0
	return p


func test_selected_aircraft_type_and_callsign_are_strict() -> void:
	var ship := _unit(_carrier_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	var jet := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	helo.spec.id = "helicopter"
	jet.spec.id = "fighter"
	jet.callsign = "Fighter One"
	_embark(ship, helo)
	_embark(ship, jet)
	var h := _harness([ship, helo, jet])
	assert_eq(h.av.launch_rejection_reason(ship, "missing"), "REQUESTED AIRCRAFT NOT READY")
	assert_true(h.av.launch(ship, "missing") == null, "missing selection cannot silently launch the helicopter")
	assert_true(helo.ready_to_launch() and jet.ready_to_launch(), "rejection changes neither aircraft")
	assert_eq(h.av.launch(ship, "Fighter One"), jet, "exact airframe selection")
	assert_true(h.av.launch(ship, "fighter") == null, "busy selected type cannot fall back to another type")
	assert_true(helo.ready_to_launch())
	h.free_all()


func test_launch_flight_only_launches_selected_type() -> void:
	var ship := _unit(_carrier_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	var jet1 := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	var jet2 := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	helo.spec.id = "helicopter"
	jet1.spec.id = "fighter"
	jet2.spec.id = "fighter"
	jet1.callsign = "Fighter One"
	jet2.callsign = "Fighter Two"
	for a in [helo, jet1, jet2]:
		_embark(ship, a)
	var h := _harness([ship, helo, jet1, jet2])
	var launched := h.av.launch_flight(ship, 4, "fighter")
	assert_eq(launched.size(), 2, "only two fighters are ready")
	assert_true(launched.has(jet1) and launched.has(jet2))
	assert_true(helo.ready_to_launch(), "section does not fill its spare slots with a helicopter")
	h.free_all()


func test_explicit_return_cancels_tanking_and_formation_and_lands_at_selected_field() -> void:
	var ship := _unit(_carrier_spec(), "BLUE", Vector2.ZERO)
	var field := _unit(_airfield_spec(), "BLUE", Vector2(0.0, 2.0))
	field.callsign = "Shore Field"
	var jet := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 3.0))
	var tanker := _unit(_tanker_spec(), "BLUE", Vector2(0.0, 20.0))
	_embark(ship, jet)
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 500.0
	jet.tanking_on = tanker
	jet.formation_leader = tanker
	jet.waypoints.append(Vector2(50.0, 50.0))
	var h := _harness([ship, field, jet, tanker])
	var order := Order.return_to_base(field)
	assert_eq(order.recovery_base, field)
	assert_eq(order.describe(), "RETURN TO Shore Field")
	assert_true(h.av.request_return(jet, order.recovery_base))
	assert_true(jet.tanking_on == null and jet.formation_leader == null)
	assert_eq(jet.waypoints, [field.position], "new landing command immediately replaces old navigation")
	assert_eq(jet.completed_sorties, 0, "an airborne or initially parked aircraft has not completed a sortie")
	assert_eq(jet.home, ship, "home remains accurate until the aircraft lands")
	assert_eq(jet.recovery_base, field, "destination is separately reserved")
	_run(h, 200.0)
	assert_eq(jet.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(jet.home, field)
	assert_true(field.embarked.has(jet) and not ship.embarked.has(jet))
	assert_true(field.inbound_aircraft.is_empty() and jet.recovery_base == null)
	assert_eq(jet.position, field.position)
	assert_eq(jet.completed_sorties, 1)
	assert_eq(jet.completed_sorties_by_facility, {"airfield": 1})
	_run(h, 700.0, 200.0)
	assert_eq(jet.completed_sorties, 1, "turnaround does not count a second landing")
	h.free_all()


func test_recovery_choices_reject_hostile_incompatible_and_full_bases() -> void:
	var jet := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	jet.flight_state = Unit.FlightState.AIRBORNE
	var field := _unit(_airfield_spec(), "BLUE", Vector2(0.0, 4.0))
	var hostile := _unit(_airfield_spec(), "RED", Vector2(0.0, 1.0))
	var helo_deck := _unit(_ship_spec(), "BLUE", Vector2(0.0, 2.0))
	var full := _unit(_airfield_spec(1), "BLUE", Vector2(0.0, 3.0))
	var parked := _unit(_receiver_spec(), "BLUE", full.position)
	_embark(full, parked)
	var h := _harness([jet, field, hostile, helo_deck, full, parked])
	assert_eq(h.av.recovery_rejection_reason(jet, hostile), "BASE NOT FRIENDLY")
	assert_eq(h.av.recovery_rejection_reason(jet, helo_deck), "INCOMPATIBLE FLIGHT FACILITY")
	assert_eq(h.av.recovery_rejection_reason(jet, full), "NO AIRCRAFT CAPACITY")
	assert_eq(h.av.available_recovery_bases(jet), [field])
	assert_true(not h.av.request_return(jet, hostile), "invalid explicit destination cannot become an automatic different landing")
	assert_true(not jet.returning and jet.recovery_base == null)
	h.free_all()


func test_incoming_aircraft_reserve_capacity_before_landing() -> void:
	var field := _unit(_airfield_spec(1), "BLUE", Vector2.ZERO)
	var jet1 := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 10.0))
	var jet2 := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 11.0))
	jet1.flight_state = Unit.FlightState.AIRBORNE
	jet2.flight_state = Unit.FlightState.AIRBORNE
	var h := _harness([field, jet1, jet2])
	assert_true(h.av.request_return(jet1, field))
	assert_eq(h.av.recovery_rejection_reason(jet1, field), "", "the aircraft's own reservation is not double counted")
	assert_true(not h.av.request_return(jet2, field), "one free space cannot accept two simultaneous diversions")
	jet1.alive = false
	assert_true(h.av.request_return(jet2, field), "a lost aircraft releases its reserved capacity")
	h.free_all()


func test_recovery_is_a_fuel_burning_visible_approach_not_a_teleport() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 2.0))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 500.0
	var h := _harness([ship, helo])
	h.av.request_return(helo)
	_run(h, 1.0)
	assert_eq(helo.flight_state, Unit.FlightState.RECOVERING)
	var start_pos := helo.position
	var start_alt := helo.altitude_m
	var start_fuel := helo.fuel_s
	_run(h, 10.0, 1.0)
	assert_true(helo.is_engageable(), "an aircraft on approach remains visible and vulnerable")
	assert_true(helo.in_flight())
	ship.sensors.append(_radar())
	assert_true(Detection.radar_quality(ship, helo) > 0.0, "approach still has an aircraft radar signature")
	assert_true(WeaponManager.can_target(DataDB.weapon("essm_family"), helo), "air defence can engage an aircraft on approach")
	assert_true(not WeaponManager.can_target(DataDB.weapon("mk54_lwt"), helo), "being low on approach does not make an aircraft a torpedo target")
	assert_true(helo.position.distance_to(ship.position) > 1.0, "still on approach, not snapped onto deck")
	assert_true(helo.position.distance_to(ship.position) < start_pos.distance_to(ship.position), "closing with the deck")
	assert_near(helo.altitude_m, start_alt - helo.spec.altitude_rate_m_s * 10.0, 0.01)
	assert_true(helo.fuel_s < start_fuel, "recovery does not stop the fuel clock")
	assert_true(not h.um.issue_order(helo, Order.move(Vector2(50.0, 50.0))), "normal steering cannot interrupt controlled recovery")
	_run(h, 200.0, 11.0)
	assert_eq(helo.flight_state, Unit.FlightState.TURNAROUND)
	assert_eq(helo.position, ship.position)
	h.free_all()


func test_recovery_tracks_a_moving_carrier_until_touchdown() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO, 20.0)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 2.0))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 300.0
	var h := _harness([ship, helo])
	h.av.request_return(helo)
	_run(h, 220.0)
	assert_eq(helo.flight_state, Unit.FlightState.TURNAROUND)
	assert_true(ship.position.y > 1.0, "the deck has moved since the approach began")
	assert_eq(helo.position, ship.position, "touchdown and subsequent movement use the actual carrier position")
	h.free_all()


func test_loss_of_recovery_base_causes_go_around_and_diversion() -> void:
	var ship := _unit(_carrier_spec(), "BLUE", Vector2.ZERO)
	var field := _unit(_airfield_spec(), "BLUE", Vector2(0.0, 4.0))
	var jet := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 2.0))
	_embark(ship, jet)
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 300.0
	var h := _harness([ship, field, jet])
	h.av.request_return(jet)
	_run(h, 1.0)
	assert_eq(jet.flight_state, Unit.FlightState.RECOVERING)
	ship.alive = false
	_run(h, 1.0, 1.0)
	assert_true(jet.alive and jet.airborne(), "aircraft already flying goes around instead of landing on a wreck")
	assert_eq(jet.recovery_base, field)
	assert_true(ship.inbound_aircraft.is_empty())
	_run(h, 200.0, 2.0)
	assert_eq(jet.home, field)
	assert_eq(jet.flight_state, Unit.FlightState.TURNAROUND)
	h.free_all()


func test_destroyed_launch_base_cannot_launch_surviving_ghost_aircraft() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, helo)
	var h := _harness([ship, helo])
	h.av.launch(ship)
	ship.alive = false
	var lost: Array[String] = []
	h.av.aircraft_lost.connect(func(_a: Unit, reason: String) -> void: lost.append(reason))
	_run(h, 90.0)
	assert_true(not helo.alive)
	assert_eq(lost, ["BASE LOST"], "airframe is lost once, with its deck, before it can launch")
	h.free_all()


func test_distant_aircraft_returns_with_fuel_for_transit_and_landing_reserve() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 60.0))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.fuel_s = helo.spec.endurance_s * 0.60
	var h := _harness([ship, helo])
	assert_true(h.av.return_fuel_required(helo, ship) > helo.fuel_s, "28% would be far too late at this radius")
	_run(h, 1.0)
	assert_true(helo.returning, "distance reserve starts return well before fixed bingo")
	assert_eq(helo.recovery_base, ship)
	h.free_all()


func test_aircraft_loaded_below_bingo_returns_without_crossing_threshold() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 10.0))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.fuel_s = helo.spec.endurance_s * 0.20
	var h := _harness([ship, helo])
	_run(h, 1.0)
	assert_true(helo.returning, "initial fuel already below bingo still triggers return")
	h.free_all()


func test_recovery_can_exhaust_fuel_before_touchdown() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 2.0))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 500.0
	helo.fuel_s = 3.0
	var h := _harness([ship, helo])
	var lost: Array[String] = []
	h.av.aircraft_lost.connect(func(_a: Unit, reason: String) -> void: lost.append(reason))
	h.av.request_return(helo)
	_run(h, 10.0)
	assert_true(not helo.alive, "starting recovery does not make a fuel-starved aircraft immortal")
	assert_eq(helo.completed_sorties, 0, "failed recovery does not complete a sortie")
	assert_eq(lost, ["OUT OF FUEL"])
	assert_true(ship.inbound_aircraft.is_empty())
	h.free_all()


func test_incoming_recovery_occupies_the_selected_carriers_deck() -> void:
	var origin := _unit(_carrier_spec(), "BLUE", Vector2(0.0, 50.0))
	var destination := _unit(_carrier_spec(3), "BLUE", Vector2.ZERO)
	var jet1 := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 2.0))
	var jet2 := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 1.5))
	var parked := _unit(_receiver_spec(), "BLUE", Vector2.ZERO)
	_embark(origin, jet1)
	_embark(origin, jet2)
	_embark(destination, parked)
	for a in [jet1, jet2]:
		a.flight_state = Unit.FlightState.AIRBORNE
		a.altitude_m = 300.0
	var h := _harness([origin, destination, jet1, jet2, parked])
	assert_true(h.av.request_return(jet1, destination))
	assert_true(h.av.request_return(jet2, destination))
	_run(h, 1.0)
	assert_eq(destination.recovery_spots_busy(), 1, "incoming airframes occupy destination groove before home changes")
	assert_eq(origin.recovery_spots_busy(), 0, "old home is free to fly its other aircraft")
	assert_eq(jet1.flight_state, Unit.FlightState.RECOVERING)
	assert_eq(jet2.flight_state, Unit.FlightState.AIRBORNE, "second arrival waits for the single recovery spot")
	assert_eq(h.av.launch_rejection_reason(destination, parked.callsign), "DECK RECOVERING")
	assert_true(h.av.launch(destination, parked.callsign) == null)
	for i in 200:
		_run(h, 1.0, float(i + 1))
		assert_true(destination.recovery_spots_busy() <= 1, "one angled deck never lands two airframes simultaneously")
	assert_eq(jet1.completed_sorties + jet2.completed_sorties, 2)
	h.free_all()


func test_tanker_ordered_to_land_stops_accepting_receivers() -> void:
	var ship := _unit(_carrier_spec(), "BLUE", Vector2.ZERO)
	var tanker := _unit(_tanker_spec(), "BLUE", Vector2(0.0, 20.0))
	var jet := _unit(_receiver_spec(), "BLUE", Vector2(0.0, 21.0))
	_embark(ship, tanker)
	_embark(ship, jet)
	tanker.flight_state = Unit.FlightState.AIRBORNE
	tanker.tanker_offload_s = tanker.spec.tanker_offload_s
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.fuel_s = jet.spec.endurance_s * 0.20
	jet.tanking_on = tanker
	var h := _harness([ship, tanker, jet])
	assert_true(h.av.request_return(tanker))
	assert_true(h.av._find_tanker(jet) == null, "a returning tanker is not an available refuelling destination")
	_run(h, 1.0)
	assert_true(jet.tanking_on == null and jet.returning, "receiver leaves the basket and gets its own landing clearance")
	assert_eq(jet.recovery_base, ship)
	h.free_all()


func test_recovery_keeps_clear_of_the_surface_until_touchdown() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var helo := _unit(_helo_spec(), "BLUE", Vector2(0.0, 2.4))
	_embark(ship, helo)
	helo.flight_state = Unit.FlightState.AIRBORNE
	helo.altitude_m = 150.0
	var h := _harness([ship, helo])
	h.av.request_return(helo)
	_run(h, 90.0)
	assert_eq(helo.flight_state, Unit.FlightState.RECOVERING)
	assert_true(helo.position.distance_to(ship.position) > 0.5, "slow helicopter approach still has horizontal distance to cover")
	assert_near(helo.altitude_m, AviationManager.FINAL_APPROACH_ALTITUDE_M, 0.01, "aircraft must not descend to sea level short of the deck")
	var landed := false
	for i in 150:
		_run(h, 1.0, 90.0 + i)
		if helo.flight_state == Unit.FlightState.TURNAROUND:
			landed = true
			break
		assert_true(helo.altitude_m > 0.0, "remains above the surface until actual touchdown")
	assert_true(landed)
	assert_near(helo.altitude_m, 0.0)
	assert_eq(helo.position, ship.position)
	assert_eq(helo.completed_sorties, 1)
	h.free_all()


func test_difficult_conditions_change_deck_times_for_both_commanders() -> void:
	for side: String in ["BLUE", "RED"]:
		Detection.set_environment({})
		var ship := _unit(_ship_spec(), side, Vector2.ZERO)
		var aircraft := _unit(_helo_spec(), side, Vector2.ZERO)
		_embark(ship, aircraft)
		var h := _harness([ship, aircraft])
		var calm := AviationManager.turnaround_for(aircraft, ship)
		assert_eq(calm, ship.spec.turnaround_s)
		Detection.set_environment({"sea_state": 6})
		var rough := AviationManager.turnaround_for(aircraft, ship)
		assert_true(rough > calm, "a rough sea slows the ship's deck")
		Detection.set_environment({"sea_state": 6, "rain_intensity": 1.0, "visibility_nm": 2})
		var rain := AviationManager.turnaround_for(aircraft, ship)
		assert_true(rain > rough, "weather changes the cycle independently")
		Detection.set_sun_elevation(-18)
		assert_true(AviationManager.turnaround_for(aircraft, ship) > rain, "darkness also changes it")
		assert_eq(h.av.launch(ship), aircraft)
		assert_true(aircraft.state_timer_s > aircraft.spec.launch_time_s)
		h.av._step_launch(aircraft, aircraft.state_timer_s)
		assert_true(h.av.request_return(aircraft))
		h.av._step_airborne(aircraft, 1.0)
		assert_eq(aircraft.flight_state, Unit.FlightState.RECOVERING)
		assert_true(aircraft.state_timer_s > aircraft.spec.recovery_time_s)
		h.free_all()
	Detection.set_environment({})


func test_a_closed_flight_deck_suspends_departures_and_diverts_an_approach() -> void:
	Detection.set_environment({})
	var home := _unit(_ship_spec(), "BLUE", Vector2.ZERO)
	var alternate := _unit(_ship_spec(), "BLUE", Vector2(1, 1))
	var aircraft := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(home, aircraft)
	var h := _harness([home, alternate, aircraft])
	assert_eq(h.av.launch(home), aircraft)
	var initial := aircraft.state_timer_s
	home.components.flight_deck = 0.0
	h.av._step_launch(aircraft, 15)
	assert_eq(aircraft.state_timer_s, initial, "a closure pauses an in-progress launch")
	home.components.flight_deck = 1.0
	h.av._step_launch(aircraft, initial)
	assert_true(h.av.request_return(aircraft))
	h.av._step_airborne(aircraft, 1.0)
	assert_eq(aircraft.flight_state, Unit.FlightState.RECOVERING)
	home.components.flight_deck = 0.0
	assert_true(not AviationManager.deck_can_recover(home, aircraft))
	assert_true(h.av.launch_rejection_reason(home).contains("DECK"))
	assert_true(not h.av.available_recovery_bases(aircraft).has(home))
	h.av._step_recovery(aircraft, 1.0)
	assert_eq(aircraft.flight_state, Unit.FlightState.AIRBORNE)
	assert_eq(aircraft.recovery_base, alternate)
	assert_true(not home.inbound_aircraft.has(aircraft) and alternate.inbound_aircraft.has(aircraft))
	assert_true(h.um.issue_order(home, Order.set_repair_priority("flight_deck")))
	Damage.tick([home], 1200)
	assert_true(home.component("flight_deck") > 0.0 and AviationManager.deck_can_recover(home))
	h.free_all()


func test_parked_airframes_only_ride_the_deck_until_departure_or_base_loss() -> void:
	var ship := _unit(_ship_spec(2), "BLUE", Vector2(2, 3), 15.0)
	var first := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	var second := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, first)
	_embark(ship, second)
	var h := _harness([ship, first, second])
	var before := h.um.tick_roster()
	assert_eq(before.active, [ship])
	assert_eq(before.parked, [first, second])
	for i in 4:
		h.um.tick(DT)
		assert_eq(second.position, ship.position)
		assert_true(is_same(before, h.um.tick_roster()))
	assert_eq(h.av.launch(ship, second.callsign), second)
	assert_eq(h.um.tick_roster().active, [ship, second])
	assert_eq(h.um.tick_roster().indices, PackedInt32Array([0, 2]))
	assert_eq(h.um.tick_roster().aircraft, [second])
	second.state_timer_s = AviationManager.CYCLE_DT
	h.av.tick(AviationManager.CYCLE_DT, 2.0)
	assert_true(second.airborne())
	var losses := []
	h.av.aircraft_lost.connect(func(a: Unit, reason: String) -> void: losses.append([a, reason]))
	ship.alive = false
	h.av.tick(AviationManager.CYCLE_DT, 3.0)
	assert_eq(losses, [[first, "BASE LOST"]])
	assert_true(second.alive)
	assert_eq(h.um.units, [ship, first, second], "roster order and ids survive")
	h.free_all()


func test_the_tick_roster_rebuilds_for_a_new_wing_and_handles_a_plane_before_its_home() -> void:
	var h := _harness([])
	for pass_index in 2:
		var ship := _unit(_ship_spec(2), "BLUE", Vector2(2, 3), 15.0)
		var early := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
		var late := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
		_embark(ship, early)
		_embark(ship, late)
		h.um.add_unit(early)
		h.um.add_unit(ship)
		h.um.add_unit(late)
		assert_eq(h.um.tick_roster().parked, [late])
		var start := ship.position
		h.um.tick(DT)
		assert_eq(early.position, start)
		assert_eq(late.position, ship.position)
		var reserve := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
		reserve.home = ship
		reserve.flight_state = Unit.FlightState.RESERVE
		reserve.state_timer_s = AviationManager.CYCLE_DT
		h.um.add_unit(reserve)
		assert_eq(h.um.tick_roster().indices, PackedInt32Array([0, 1, 3]))
		h.av.tick(AviationManager.CYCLE_DT, 1.0)
		assert_eq(h.um.tick_roster().parked, [late, reserve])
		h.um.clear()
	h.free_all()


func test_a_parked_aircraft_finishes_its_last_timer_then_leaves_the_active_list() -> void:
	var ship := _unit(_ship_spec(), "BLUE", Vector2(2, 3), 15.0)
	var a := _unit(_helo_spec(), "BLUE", Vector2.ZERO)
	_embark(ship, a)
	a.countermeasure_reload_s = 2.0 * DT
	var h := _harness([ship, a])
	h.um.tick(DT)
	assert_eq(a.countermeasure_reload_s, DT)
	assert_eq(h.um.tick_roster().active, [ship, a])
	h.um.tick(DT)
	assert_eq(a.countermeasure_reload_s, 0.0)
	assert_eq(h.um.tick_roster().active, [ship])
	assert_eq(a.position, ship.position)
	assert_eq(h.um.get_faction_units("BLUE"), [ship, a])
	assert_eq(h.um.get_engageable_units("BLUE"), [ship])
	a.flight_state = Unit.FlightState.AIRBORNE
	assert_eq(h.um.get_engageable_units("BLUE"), [ship, a])
	h.free_all()
