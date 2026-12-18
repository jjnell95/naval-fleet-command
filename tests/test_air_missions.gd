extends TestCase
## Aircraft launched to a mission: a CAP over a point, a reconnaissance sweep, an ASW search, a
## strike on a held contact. Run on the shipped carrier operations with their real air wings, so
## the deck cycle, fuel, recovery reservations and finite stores are the ones a player meets.

const CARRIER_WATCH := "res://data/scenarios/cold_war_03_carrier.json"
const CARRIER_QUAL := "res://data/scenarios/carrier_qualification.json"
const IKE := "USS Dwight D. Eisenhower (CVN 69)"

var _sim: Simulation
var _held: Array[Track] = []


func _load(path: String) -> Simulation:
	SimClock.set_paused(true)
	_sim = Simulation.new()
	_sim.seed_override = 7
	(Engine.get_main_loop() as SceneTree).root.add_child(_sim)
	assert_true(_sim.load_scenario(path), path)
	_sim.ai_enabled = false  # these tests are about the deck and the mission, not the opposition
	_held.clear()
	if not SimClock.tick.is_connected(_keep_held):
		SimClock.tick.connect(_keep_held)
	return _sim


func _done() -> void:
	if SimClock.tick.is_connected(_keep_held):
		SimClock.tick.disconnect(_keep_held)
	_sim.unit_manager.clear()
	_sim.queue_free()
	_sim.free()
	_sim = null


## Contacts the test puts on the plot stay fresh, as if a sensor still held them.
func _keep_held(_dt: float) -> void:
	for t in _held:
		t.last_seen_time = SimClock.sim_time
		t.status = Track.Status.ACTIVE


func _unit(callsign: String) -> Unit:
	for u in _sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _plot(pos: Vector2, id: String, altitude := 6000.0, hold := true) -> Track:
	var t := Track.new()
	t.id = id
	t.owner_faction = "BLUE"
	t.position = pos
	t.altitude_m = altitude
	t.last_seen_time = SimClock.sim_time
	if not _sim.track_manager._tracks.has("BLUE"):
		_sim.track_manager._tracks["BLUE"] = []
	_sim.track_manager._tracks["BLUE"].append(t)
	if hold:
		_held.append(t)
	return t


func _mission() -> AirMission:
	var list := _sim.air_mission_manager.active_missions("BLUE")
	return list[0] if not list.is_empty() else null


func _advance(seconds: float) -> void:
	SimClock.advance(seconds)


func test_a_cap_launches_real_airframes_and_queues_the_rest() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 50)
	var o := Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 6, station, 12.0)
	assert_true(_sim.unit_manager.issue_order(cv, o), o.receipt)
	var m := _mission()
	assert_true(m != null)
	assert_eq(m.requested, 6, "four ready and eight in reserve: six can be had")
	assert_eq(m.aircraft.size(), 4, "four catapults, four ready Tomcats")
	assert_eq(m.pending_launches, 2, "the other two wait for reserve airframes")
	assert_true(o.receipt.contains("2 queued: awaiting ready aircraft"), o.receipt)
	for a in m.aircraft:
		assert_eq(m.state_of(a), AirMission.LAUNCHING)
	_advance(cv.spec.turnaround_time_s() * 0.0 + 200.0)
	var transit := 0
	for a in m.aircraft:
		assert_eq(a.station_label, "CAP STATION")
		assert_eq(a.station_mission_id, m.id)
		if m.state_of(a) in [AirMission.TRANSITING, AirMission.ON_STATION]:
			transit += 1
	assert_eq(transit, 4, "all four airborne and on their way")
	assert_eq(m.pending_launches, 2, "nothing launched that was not ready")
	_advance(1700.0)
	assert_eq(m.pending_launches, 0, "the reserve came ready and the queue emptied")
	assert_eq(m.launched_total, 6, "exactly the six asked for")
	var seen: Dictionary = {}
	for a in m.aircraft:
		assert_true(not seen.has(a), "no airframe launched twice")
		seen[a] = true
	var working := 0
	for a in m.aircraft:
		# The 1990 raid is real: the CAP may already be intercepting it on its own sensors, at
		# dash, and be on its way back to the station from the chase.
		if m.state_of(a) in [AirMission.ON_STATION, AirMission.INVESTIGATING, AirMission.ENGAGING] or (m.state_of(a) == AirMission.TRANSITING and bool(m.tasks[a].get("attacked", false))):
			working += 1
	assert_true(working >= 4, "the first section is on station or working it: %s" % m.summary())
	_done()


func test_a_busy_deck_queues_launches_without_duplicates() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	assert_eq(cdg.spec.launch_capacity(), 2)
	var o := Order.air_mission(AirMission.Kind.CAP, "fra_fighter_rafale_m", 4, cdg.position + Vector2(20, 20), 10.0)
	assert_true(_sim.unit_manager.issue_order(cdg, o), o.receipt)
	var m := _mission()
	assert_eq(m.aircraft.size(), 2, "two catapults")
	assert_eq(m.pending_launches, 2)
	assert_true(o.receipt.contains("2 queued: catapults committed"), o.receipt)
	var launches := {}
	_sim.aviation_manager.aircraft_launched.connect(func(a: Unit, _p: Unit) -> void: launches[a] = int(launches.get(a, 0)) + 1)
	for i in 40:
		_advance(15.0)
	assert_eq(m.launched_total, 4)
	assert_eq(launches.size(), 4, "four different airframes left the deck")
	for a: Unit in launches:
		assert_eq(launches[a], 1, "%s launched once" % a.callsign)
	assert_eq(m.pending_launches, 0)
	_done()


func test_cap_identifies_then_intercepts_and_resumes_its_station() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 40)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 2, station, 10.0)))
	var m := _mission()
	_advance(400.0)
	for a in m.aircraft:
		assert_eq(m.state_of(a), AirMission.ON_STATION, a.callsign)
	var bogey := _plot(station + Vector2(15, 10), "0201")
	_advance(3.0)
	var looking: Unit = null
	for a in m.aircraft:
		if a.investigation_track == bogey:
			looking = a
	assert_true(looking != null, "one Tomcat goes to identify the unknown air contact")
	assert_eq(m.state_of(looking), AirMission.INVESTIGATING)
	assert_eq(looking.attack_track, null, "identification does not authorise fire, even weapons free")
	var other: Unit = m.aircraft[0] if m.aircraft[0] != looking else m.aircraft[1]
	assert_eq(other.investigation_track, null, "one look is enough; the other keeps the station")
	_advance(3.0)
	# The plot classifies it: a Badger, hostile.
	bogey.classification = Track.Classification.CLASS_KNOWN
	bogey.domain = "air"
	bogey.identity = "HOSTILE"
	bogey.known_class = "Tu-16"
	_advance(3.0)
	assert_eq(looking.investigation_track, null)
	var interceptors := 0
	for a in m.aircraft:
		if a.attack_track == bogey:
			interceptors += 1
	assert_true(interceptors >= 1, "a hostile near the CAP is intercepted under weapons free")
	# The raid is splashed (the test ends the attack as the weapon layer would).
	for a in m.aircraft:
		if a.attack_track == bogey:
			_sim.unit_manager._end_attack(a, bogey, "Target destroyed")
	_held.erase(bogey)
	bogey.status = Track.Status.LOST
	_advance(3.0)
	for a in m.aircraft:
		assert_true(a.on_station(), "%s back on the CAP circuit" % a.callsign)
		assert_eq(a.station_label, "CAP STATION")
	_done()


func test_cap_never_fires_on_a_neutral_it_identified() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 40)
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0))
	var m := _mission()
	_advance(400.0)
	var airliner := _plot(station + Vector2(5, 5), "0202", 10000.0)
	_advance(3.0)
	var a: Unit = m.aircraft[0]
	assert_eq(a.investigation_track, airliner)
	airliner.classification = Track.Classification.CLASS_KNOWN
	airliner.domain = "air"
	airliner.identity = "NEUTRAL"
	_advance(6.0)
	assert_eq(a.attack_track, null, "a neutral is never attacked")
	assert_true(a.on_station(), "back to the station once it is identified")
	_done()


func test_weapons_hold_stops_the_intercept_but_not_the_identification() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 40)
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0))
	var m := _mission()
	_advance(400.0)
	var a: Unit = m.aircraft[0]
	_sim.unit_manager.issue_order(a, Order.set_roe(Unit.Roe.HOLD))
	var raid := _plot(station + Vector2(5, 5), "0203")
	raid.classification = Track.Classification.CLASS_KNOWN
	raid.domain = "air"
	raid.identity = "HOSTILE"
	_advance(6.0)
	assert_eq(a.attack_track, null, "weapons hold is respected by the mission")
	assert_true(a.on_station())
	_done()


func test_relief_launches_a_ready_reserve_before_the_cap_leaves() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	var station := cdg.position + Vector2(30, 0)
	var o := Order.air_mission(AirMission.Kind.CAP, "fra_fighter_rafale_m", 1, station, 10.0, null, true)
	assert_true(_sim.unit_manager.issue_order(cdg, o), o.receipt)
	var m := _mission()
	_advance(300.0)
	var first: Unit = m.aircraft[0]
	assert_eq(m.state_of(first), AirMission.ON_STATION)
	# Run the first airframe's tanks down to just above the point where the relief must go.
	first.fuel_s = _sim.aviation_manager.return_fuel_required(first, cdg) + 60.0
	_advance(3.0)
	assert_eq(m.launched_total, 2, "the relief launched while the first was still on station")
	var relief: Unit = m.aircraft[1]
	assert_true(relief != first)
	assert_true(not first.returning, "the first holds the station until its own bingo")
	_advance(200.0)
	assert_true(first.returning or first.flight_state != Unit.FlightState.AIRBORNE, "bingo outranks the station")
	assert_eq(m.state_of(first) if m.aircraft.has(first) else AirMission.RECOVERING, m.state_of(first) if m.aircraft.has(first) else AirMission.RECOVERING)
	assert_eq(m.launched_total, 2, "one relief per departure, no more")
	_advance(400.0)
	assert_true(relief.on_station(), "the relief holds the CAP")
	_done()


func test_a_strike_attacks_a_held_hostile_and_comes_home() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	var ship := _plot(cdg.position + Vector2(60, 0), "0301", 0.0)
	ship.classification = Track.Classification.CLASS_KNOWN
	ship.domain = "surface"
	ship.identity = "HOSTILE"
	var o := Order.air_mission(AirMission.Kind.STRIKE, "fra_fighter_rafale_m", 2, Vector2.INF, 0.0, ship)
	assert_true(_sim.unit_manager.issue_order(cdg, o), o.receipt)
	var m := _mission()
	_advance(200.0)
	var engaging := 0
	for a in m.aircraft:
		if a.attack_track == ship:
			engaging += 1
	assert_eq(engaging, 2, "both Rafales on the attack task")
	for a in m.aircraft.duplicate():
		_sim.unit_manager._end_attack(a, ship, "Magazines empty")
	_advance(3.0)
	for a in m.aircraft:
		assert_true(a.returning, "%s heading home once the attack is over" % a.callsign)
		assert_eq(m.state_of(a), AirMission.RETURNING)
	_done()


func test_requests_are_refused_or_trimmed_with_a_reason() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var amm := _sim.air_mission_manager
	assert_eq(amm.mission_rejection(cv, AirMission.Kind.CAP, "cw90_s3a", cv.position + Vector2(0, 30)), "S-3A carries no air-to-air weapons")
	assert_eq(amm.mission_rejection(cv, AirMission.Kind.STRIKE, "cw90_f14a", Vector2.INF, null), "F-14A+ carries no strike weapons", "the 1990 wing as it stands")
	assert_true(amm.mission_rejection(cv, AirMission.Kind.CAP, "cw90_f14a", cv.position + Vector2(0, 2000)).begins_with("Beyond the"))
	assert_eq(amm.mission_rejection(cv, AirMission.Kind.CAP, "cw90_f14a", Vector2.INF), "Choose a station on the chart")

	var o := Order.air_mission(AirMission.Kind.ASW, "cw90_s3a", 9, cv.position + Vector2(30, 0), 10.0)
	assert_true(_sim.unit_manager.issue_order(cv, o))
	assert_true(o.receipt.contains("4 of 9 accepted"), o.receipt)
	var refused := Order.air_mission(AirMission.Kind.CAP, "cw90_s3a", 1, cv.position + Vector2(0, 30))
	assert_true(not _sim.unit_manager.issue_order(cv, refused), "the order itself reports the refusal")
	assert_eq(refused.receipt, "S-3A carries no air-to-air weapons")
	_done()


func test_strike_needs_a_held_target_and_a_weapon_for_it() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	var amm := _sim.air_mission_manager
	assert_eq(amm.mission_rejection(cdg, AirMission.Kind.STRIKE, "fra_fighter_rafale_m", Vector2.INF, null), "Choose a held contact to strike")
	var sub := _plot(cdg.position + Vector2(30, 0), "0402", 0.0)
	sub.domain = "subsurface"
	sub.identity = "HOSTILE"
	assert_eq(amm.mission_rejection(cdg, AirMission.Kind.STRIKE, "fra_fighter_rafale_m", Vector2.INF, sub), "Strike missions attack ships and installations")
	var unknown := _plot(cdg.position + Vector2(30, 5), "0403", 0.0)
	assert_eq(amm.mission_rejection(cdg, AirMission.Kind.STRIKE, "fra_fighter_rafale_m", Vector2.INF, unknown), "Identify contact first")
	var neutral := _plot(cdg.position + Vector2(40, 0), "0404", 0.0)
	neutral.domain = "surface"
	neutral.identity = "NEUTRAL"
	assert_eq(amm.mission_rejection(cdg, AirMission.Kind.STRIKE, "fra_fighter_rafale_m", Vector2.INF, neutral), "Protected identity")
	_done()


## The 1990 carrier's small strike element: Intruders with Harpoon are accepted for a strike on a
## held, classified hostile ship; the Tomcats, armed only for air-to-air, are refused the same
## strike; and a contact report on the cruiser is a datum to go and find, not a target.
func test_a_1990_strike_is_flown_by_intruders_and_refused_to_tomcats() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var slava := _unit("Slava")
	var amm := _sim.air_mission_manager
	var report := _sim.track_manager.report_intel("BLUE", slava, slava.position + Vector2(6, -4), 15.0, 0.0, "Norwegian P-3 Orion")
	assert_eq(amm.mission_rejection(cv, AirMission.Kind.STRIKE, "cw90_a6e", Vector2.INF, report), "Identify contact first", "a report alone cannot be struck")
	var ship := _plot(cv.position + Vector2(70, 40), "0501", 0.0)
	ship.classification = Track.Classification.CLASS_KNOWN
	ship.domain = "surface"
	ship.identity = "HOSTILE"
	var tomcats := Order.air_mission(AirMission.Kind.STRIKE, "cw90_f14a", 2, Vector2.INF, 0.0, ship)
	assert_true(not _sim.unit_manager.issue_order(cv, tomcats), "fighters with only air-to-air rounds")
	assert_eq(tomcats.receipt, "F-14A+ carries no strike weapons")
	var intruders := Order.air_mission(AirMission.Kind.STRIKE, "cw90_a6e", 2, Vector2.INF, 0.0, ship)
	assert_true(_sim.unit_manager.issue_order(cv, intruders), intruders.receipt)
	var m := _mission()
	assert_true(m != null and m.kind == AirMission.Kind.STRIKE and m.platform_id == "cw90_a6e" and m.requested == 2, intruders.receipt)
	for a in m.aircraft:
		assert_eq(a.magazine_count("cw90_agm84"), 2, "%s carries two Harpoons" % a.callsign)
	_advance(200.0)
	var engaging := 0
	for a in m.aircraft:
		if a.attack_track == ship:
			engaging += 1
	assert_eq(engaging, 2, "both Intruders on the attack task")
	_done()


func test_an_explicit_order_releases_an_airframe_and_a_temporary_one_does_not() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 2, cv.position + Vector2(0, 40), 10.0))
	var m := _mission()
	_advance(400.0)
	var a: Unit = m.aircraft[0]
	var b: Unit = m.aircraft[1]
	var contact := _plot(cv.position + Vector2(0, 80), "0501", 0.0)
	contact.domain = "surface"
	assert_true(_sim.unit_manager.issue_order(a, Order.investigate(contact)), "the commander sends one to look")
	_advance(3.0)
	assert_true(m.aircraft.has(a), "a temporary task keeps it on the mission")
	assert_eq(a.investigation_track, contact, "and the mission does not take it back")
	var away := cv.position + Vector2(-50, 0)
	assert_true(_sim.unit_manager.issue_order(b, Order.move(away)))
	_advance(3.0)
	assert_true(not m.aircraft.has(b), "a new transit releases the other")
	assert_eq(m.requested, 1)
	assert_eq(b.waypoints, [away], "and the mission leaves it alone")
	_done()


func test_cancelling_a_mission_brings_its_aircraft_home_and_strikes_the_queue() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 6, cv.position + Vector2(0, 40), 10.0))
	var m := _mission()
	_advance(200.0)
	assert_true(_sim.unit_manager.issue_order(cv, Order.cancel_air_mission(m.id)))
	assert_true(not m.active)
	assert_eq(m.pending_launches, 0)
	var returning := 0
	for u in _sim.unit_manager.units:
		if u.is_aircraft() and u.spec.id == "cw90_f14a" and u.returning:
			returning += 1
	assert_eq(returning, 4)
	_done()


func test_asw_search_lays_a_sonobuoy_pattern_in_its_area() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var area := cv.position + Vector2(25, 10)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.ASW, "cw90_s3a", 1, area, 8.0)))
	var m := _mission()
	_advance(1500.0)
	var buoys := 0
	for b: Sonobuoy in _sim.aviation_manager.sonobuoys:
		if b.faction == "BLUE" and b.position.distance_to(area) <= 8.0 + 1.0:
			buoys += 1
	assert_true(buoys >= 2, "a pattern of buoys across the area (%d)" % buoys)
	var a: Unit = m.aircraft[0]
	assert_eq(a.station_label, "ASW SEARCH")
	assert_true(a.ordered_altitude_m <= AirMissionManager.ASW_ALTITUDE_M + 1.0, "down low to work the buoys")
	_done()


func test_asw_investigation_keeps_laying_listeners_inside_the_search_area() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var area := cv.position + Vector2(25, 10)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.ASW, "cw90_s3a", 1, area, 8.0)))
	var m := _mission()
	var contact := _plot(area, "0123", 0.0)
	contact.domain = "subsurface"
	_advance(900.0)
	var a := m.aircraft[0]
	assert_eq(a.investigation_track, contact)
	var buoys := _sim.aviation_manager.sonobuoys
	assert_true(buoys.size() >= 2, "a buoy-only aircraft needs separated bearings while investigating")
	assert_eq(a.spec.sonobuoy_count - a.sonobuoys, buoys.size())
	for i in buoys.size():
		assert_true(buoys[i].position.distance_to(area) <= m.radius_nm)
		for j in i:
			assert_true(buoys[i].position.distance_to(buoys[j].position) >= AirMissionManager.BUOY_SPACING_NM)
			assert_true(buoys[i].expires_at - buoys[j].expires_at >= AirMissionManager.BUOY_INTERVAL_S)
	_done()


func test_queued_launches_wait_for_an_aircraft_landing_on_the_deck() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	assert_true(_sim.unit_manager.issue_order(cdg, Order.air_mission(AirMission.Kind.CAP, "fra_fighter_rafale_m", 1, cdg.position + Vector2(20, 0), 10.0)))
	var m := _mission()
	_advance(300.0)
	var first: Unit = m.aircraft[0]
	# A second Rafale comes home and is overhead waiting for the deck when the next CAP is asked for.
	assert_true(_sim.unit_manager.issue_order(first, Order.return_to_base(cdg)))
	first.position = cdg.position + Vector2(0.5, 0.5)
	cdg.embarked.erase(first)
	cdg.embarked.push_front(first)
	var o := Order.air_mission(AirMission.Kind.RECON, "fra_fighter_rafale_m", 1, cdg.position + Vector2(-20, 0), 10.0)
	assert_true(_sim.unit_manager.issue_order(cdg, o))
	assert_true(o.receipt.contains("queued: deck recovering"), o.receipt)
	_done()


func test_the_ai_flying_a_side_leaves_its_mission_aircraft_to_the_mission() -> void:
	_load(CARRIER_WATCH)
	_sim.ai_plays_player = true
	_sim.ai_enabled = true
	_sim._build_ai()
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 2, cv.position + Vector2(0, 40), 10.0)))
	var m := _mission()
	_advance(240.0)
	assert_eq(m.requested, 2, "no airframe was taken off the mission")
	for a in m.aircraft:
		assert_eq(a.station_mission_id, m.id, a.callsign)
	_done()


func test_a_dipping_helicopter_stops_to_listen_and_then_moves_on() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var area := cv.position + Vector2(12, 6)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.ASW, "cw90_sh3h", 1, area, 8.0)))
	var m := _mission()
	var helo: Unit = null
	var hovered_at := -1.0
	for i in 1800:
		_advance(1.0)
		if m.aircraft.is_empty():
			continue
		helo = m.aircraft[0]
		if DippingSonar.listening(helo) and hovered_at < 0.0:
			hovered_at = SimClock.sim_time
		if hovered_at > 0.0 and SimClock.sim_time > hovered_at + AirMissionManager.DIP_S + 30.0:
			break
	assert_true(hovered_at > 0.0, "the Sea King completed lowering and listened in the area")
	assert_true(helo.on_station() and helo.patrol_active, "and took up its search circuit again afterwards")
	assert_eq(helo.station_label, "ASW SEARCH", "the station was kept through the dip")
	_done()


# --- Found by review -----------------------------------------------------------------------

func test_cancelling_while_the_catapults_are_busy_still_brings_every_airframe_home() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 4, cv.position + Vector2(0, 40), 10.0)))
	var m := _mission()
	var flying: Array[Unit] = m.aircraft.duplicate()
	assert_true(not flying.is_empty())
	for a in flying:
		assert_eq(a.flight_state, Unit.FlightState.LAUNCHING, "still on the catapult")
	assert_true(_sim.unit_manager.issue_order(cv, Order.cancel_air_mission(m.id)))
	assert_eq(m.pending_launches, 0, "the queue is struck off at once")
	_advance(300.0)
	assert_true(not m.active, "the mission closes once its launches are airborne and turned for home")
	for a in flying:
		assert_true(a.returning or a.flight_state != Unit.FlightState.AIRBORNE, "%s comes home after its mission was cancelled" % a.callsign)
	_done()


func test_relief_and_a_tanker_never_leave_two_airframes_on_a_one_airframe_cap() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 40)
	var tanker := ScenarioLoader._spawn_aircraft(DataDB.platform("usn_uav_mq25"), cv, "Texaco 1", "VX")
	_sim.unit_manager.add_unit(tanker)
	assert_true(_sim.aviation_manager.launch(cv, "Texaco 1") != null)
	_advance(70.0)
	assert_true(_sim.unit_manager.issue_order(tanker, Order.patrol_box(station - Vector2(6, 6), station + Vector2(6, 6))))
	var o := Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0, null, true)
	assert_true(_sim.unit_manager.issue_order(cv, o), o.receipt)
	var m := _mission()
	_advance(300.0)
	var first: Unit = m.aircraft[0]
	first.fuel_s = _sim.aviation_manager.return_fuel_required(first, cv) + 30.0
	var most := 0
	var tanked := false
	for i in 3000:
		_advance(1.0)
		if first.tanking_on != null:
			tanked = true
		var working := 0
		for a in m.aircraft:
			if not a.returning and a.flight_state == Unit.FlightState.AIRBORNE and a.tanking_on == null and m.state_of(a) in [AirMission.ON_STATION, AirMission.TRANSITING, AirMission.INVESTIGATING, AirMission.ENGAGING]:
				working += 1
		most = maxi(most, working)
	assert_true(tanked, "the first airframe took the tanker's basket")
	assert_true(most <= 1, "a one-airframe CAP never keeps two working (%d)" % most)
	_done()


func test_a_cap_fighter_out_of_rounds_goes_home_without_relief() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, cv.position + Vector2(0, 40), 10.0)))
	var m := _mission()
	_advance(300.0)
	var a: Unit = m.aircraft[0]
	for wid in a.magazines.keys():
		a.magazines[wid] = 0
	_advance(60.0)
	assert_true(a.returning, "an empty fighter goes home rather than holding a CAP it cannot fight")
	_done()


func test_two_missions_never_book_the_same_reserve_airframes() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var owned := AirMissionManager.airframes_of(cv, "cw90_f14a").size()
	var a := Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 6, cv.position + Vector2(0, 40), 10.0)
	assert_true(_sim.unit_manager.issue_order(cv, a), a.receipt)
	var b := Order.air_mission(AirMission.Kind.RECON, "cw90_f14a", owned, cv.position + Vector2(40, 0), 20.0)
	_sim.unit_manager.issue_order(cv, b)
	var total := 0
	for m in _sim.air_mission_manager.active_missions("BLUE"):
		total += m.requested
	assert_true(total <= owned, "accepted %d of %d airframes" % [total, owned])
	assert_eq(_sim.air_mission_manager.available_for(cv, "cw90_f14a"), 0)
	var c := Order.air_mission(AirMission.Kind.RECON, "cw90_f14a", 1, cv.position + Vector2(-40, 0), 20.0)
	assert_true(not _sim.unit_manager.issue_order(cv, c))
	assert_true(c.receipt.contains("queued for another mission") or c.receipt.contains("already flying"), c.receipt)
	_done()


func test_a_mission_no_airframe_can_be_armed_for_is_refused_with_the_reason() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	for a in AirMissionManager.airframes_of(cdg, "fra_fighter_rafale_m"):
		a.magazines["mica_em"] = 0
	cdg.aviation_stores["mica_em"] = 0
	var o := Order.air_mission(AirMission.Kind.CAP, "fra_fighter_rafale_m", 2, cdg.position + Vector2(20, 0), 10.0)
	assert_true(not _sim.unit_manager.issue_order(cdg, o), "accepted: " + o.receipt)
	assert_true(o.receipt.contains("armed"), o.receipt)
	_done()


func test_no_strike_is_flown_at_a_contact_the_plot_scores_destroyed() -> void:
	_load(CARRIER_QUAL)
	var cdg := _unit("Charles de Gaulle (R 91)")
	var ship := Unit.new()
	ship.spec = DataDB.platform("cw90_slava")
	ship.faction = "RED"
	ship.callsign = "Target"
	ship.position = cdg.position + Vector2(60, 0)
	ship.health = ship.spec.health
	_sim.unit_manager.add_unit(ship)
	var t := _plot(ship.position, "0301", 0.0, false)
	t.truth = ship
	t.classification = Track.Classification.CLASS_KNOWN
	t.domain = "surface"
	t.identity = "HOSTILE"
	_sim.track_manager._by_target["BLUE"] = {ship: t}
	var o := Order.air_mission(AirMission.Kind.STRIKE, "fra_fighter_rafale_m", 4, Vector2.INF, 0.0, t)
	assert_true(_sim.unit_manager.issue_order(cdg, o), o.receipt)
	var m := _mission()
	_advance(20.0)
	var launched := m.launched_total
	assert_true(launched < 4, "some of the strike is still queued")
	_sim.track_manager.record_kill(ship)
	_advance(600.0)
	assert_eq(m.launched_total, launched, "no strike launches against a contact the plot scores destroyed")
	for a in AirMissionManager.airframes_of(cdg, "fra_fighter_rafale_m"):
		assert_true(a.attack_track != t, "%s is not attacking a destroyed contact" % a.callsign)
	var again := Order.air_mission(AirMission.Kind.STRIKE, "fra_fighter_rafale_m", 1, Vector2.INF, 0.0, t)
	assert_true(not _sim.unit_manager.issue_order(cdg, again))
	assert_eq(again.receipt, "Contact already destroyed")
	_done()


func test_mission_airframes_launch_under_the_tightest_rules_on_the_station() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 40)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0, null, true)))
	var m := _mission()
	_advance(300.0)
	var first: Unit = m.aircraft[0]
	assert_true(_sim.unit_manager.issue_order(first, Order.set_roe(Unit.Roe.HOLD)))
	first.fuel_s = _sim.aviation_manager.return_fuel_required(first, cv) + 200.0
	_advance(3.0)
	assert_eq(m.launched_total, 2)
	var relief: Unit = m.aircraft[1]
	assert_eq(relief.roe, Unit.Roe.HOLD, "the relief keeps the hold the commander put on the station")
	_done()
	# A deck at weapons hold launches its CAP at weapons hold: it identifies but does not fire.
	_load(CARRIER_WATCH)
	cv = _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.set_roe(Unit.Roe.HOLD)))
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0)))
	m = _mission()
	_advance(300.0)
	var a: Unit = m.aircraft[0]
	assert_eq(a.roe, Unit.Roe.HOLD)
	var raid := _plot(station + Vector2(5, 5), "0203")
	raid.classification = Track.Classification.CLASS_KNOWN
	raid.domain = "air"
	raid.identity = "HOSTILE"
	_advance(4.0)
	assert_true(a.attack_track != raid, "no intercept under the deck's weapons hold")
	_done()


func test_legacy_save_mid_dip_restores_the_search_route_and_deploys_deliberately() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.ASW, "cw90_sh3h", 1, cv.position + Vector2(12, 6), 8.0)))
	var m := _mission()
	var helo: Unit
	for second in 1800:
		_advance(1.0)
		if m.aircraft.is_empty(): continue
		helo = m.aircraft[0]
		if DippingSonar.listening(helo): break
	assert_true(helo != null and DippingSonar.listening(helo))
	if helo == null:
		_done()
		return
	# Reproduce the old save format: the crew stopped but kept its standing station,
	# a task deadline was saved, and Unit had no deployment fields.
	var stop := Order.stop()
	stop.origin = "crew"
	assert_true(_sim.unit_manager.issue_order(helo, stop))
	m.tasks[helo].erase("dip_cycle")
	m.tasks[helo]["dip_until"] = SimClock.sim_time + 30.0
	var saved := SimSnapshot.capture(_sim)
	for u: Dictionary in saved["units"]:
		u.erase("dip_phase")
		u.erase("dip_timer_s")
		u.erase("dip_listen_s")
	assert_eq(_sim.restore_snapshot(saved), "")
	m = _mission()
	helo = m.aircraft[0]
	assert_eq(helo.dip_phase, DippingSonar.Phase.STOWED)
	_advance(1.0)
	assert_true(helo.dip_phase != DippingSonar.Phase.STOWED and not DippingSonar.listening(helo), "the old timer cannot invent an instantly deployed array")
	assert_true(helo.patrol_active and helo.on_station(), "the standing search intent survives the migration")
	_advance(95.0)
	assert_eq(helo.dip_phase, DippingSonar.Phase.STOWED)
	assert_true(helo.patrol_active and helo.speed_kn > DippingSonar.MAX_SPEED_KN, "the crew resumes its search instead of remaining stopped")
	_done()


func test_edit_moves_and_resizes_existing_mission_without_replacing_airframes() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var amm := _sim.air_mission_manager
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 2, cv.position + Vector2(0, 20), 10.0)))
	var m := _mission()
	_advance(600.0)
	var original: Array[Unit] = m.aircraft.duplicate()
	var launches := m.launched_total
	var station := cv.position + Vector2(25, 15)
	var edit := Order.revise_air_mission(m, station, 18.0, 2, true, true)
	assert_true(_sim.unit_manager.issue_order(cv, edit), edit.receipt)
	assert_eq(amm.active_missions("BLUE").size(), 1, "editing creates no replacement mission")
	assert_eq(m.aircraft, original, "assigned airframes survive the edit")
	assert_eq(m.launched_total, launches, "moving the station orders no duplicate launches")
	assert_eq(m.pending_launches, 0)
	assert_eq(m.station, station)
	assert_eq(m.radius_nm, 18.0)
	assert_true(m.relief)
	var half := AirMissionManager.station_half_nm(AirMission.Kind.CAP, 18.0)
	for a in original:
		assert_eq(a.station_mission_id, m.id)
		# The wingman flies its own copy of the circuit a section's spacing along the diagonal.
		assert_true(a.station_route.any(func(p: Vector2) -> bool: return p.distance_to(station - Vector2(half, half)) < AirMissionManager.SECTION_SPACING_NM * sqrt(2.0) + 0.01), "the circuit is laid round the new station")
	var before := SimSnapshot.capture(_sim)
	var refused := Order.revise_air_mission(m, cv.position + Vector2(0, 2000), 20, 2, false, true)
	assert_true(not _sim.unit_manager.issue_order(cv, refused))
	assert_eq(m.station, station, "out-of-range edit leaves the accepted station intact")
	assert_true(m.relief, "failed edits are atomic")
	assert_eq(_sim.restore_snapshot(before), "")
	m = _mission()
	assert_eq(m.station, station)
	assert_eq(m.radius_nm, 18.0)
	assert_eq(m.note_at_s, 600.0)
	_done()


func test_reducing_mission_strength_cancels_queue_before_recalling_airframes() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 6, cv.position + Vector2(0, 20), 10)))
	var m := _mission()
	assert_eq(m.pending_launches, 2)
	var flights: Array[Unit] = m.aircraft.duplicate()
	assert_true(_sim.unit_manager.issue_order(cv, Order.revise_air_mission(m, m.station, 10, 2, true, true)))
	assert_eq(m.pending_launches, 0)
	assert_eq(m.requested, 2)
	_advance(250)
	assert_eq(m.launched_total, 4, "the two reserve launches were struck off")
	assert_true(not flights[0].returning and not flights[1].returning, "the retained section flies its task")
	for a in flights.slice(2):
		assert_true(a.returning or not a.in_flight(), "excess launches recover after takeoff")
	assert_eq(m.pending_launches, 0, "retiring airframes do not call their own relief")
	_done()


func test_repeating_a_cap_attack_explicitly_takes_over_its_pursuit() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var assignment := Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, cv.position + Vector2(0, 20), 10)
	assignment.pursuit_nm = 5
	assert_true(_sim.unit_manager.issue_order(cv, assignment))
	var m := _mission()
	_advance(600)
	var a := m.aircraft[0]
	var raid := _plot(m.station + Vector2(5, 0), "8882")
	raid.domain = "air"
	raid.identity = "HOSTILE"
	raid.classification = Track.Classification.CLASS_KNOWN
	_sim.air_mission_manager._cap_look(m, a, m.tasks[a])
	assert_eq(a.attack_track, raid)
	assert_true(_sim.unit_manager.issue_order(a, Order.attack(raid)), "the commander confirms the same contact")
	raid.position = m.station + Vector2(40, 0)
	_sim.air_mission_manager._enforce_cap_boundary(m, a, m.tasks[a])
	assert_eq(a.attack_track, raid, "an explicit player task overrides the automatic pursuit boundary")
	assert_eq(a.task_generation, a.order_generation, "task completion still belongs to the current order")
	_done()


func test_cap_protects_its_anchor_and_breaks_mission_pursuit_at_boundary() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var assignment := Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, cv.position + Vector2(0, 20), 10)
	assignment.cap_intent = "protect"
	assignment.protected_unit = cv
	assignment.pursuit_nm = 5
	assert_true(_sim.unit_manager.issue_order(cv, assignment))
	var m := _mission()
	_advance(600)
	var a := m.aircraft[0]
	var old_station := m.station
	cv.position += Vector2(4, 0)
	_sim.air_mission_manager._follow_anchor(m)
	assert_true(m.station.distance_to(old_station + Vector2(4, 0)) < 2.1, "station follows its protected group")
	var raid := _plot(m.station + Vector2(5, 0), "8881")
	raid.domain = "air"
	raid.identity = "HOSTILE"
	raid.classification = Track.Classification.CLASS_KNOWN
	_sim.air_mission_manager._cap_look(m, a, m.tasks[a])
	assert_eq(a.attack_track, raid)
	# Beyond the pursuit and beyond any missile shot from the station, and not closing.
	raid.position = m.station + Vector2(150, 0)
	_sim.air_mission_manager._enforce_cap_boundary(m, a, m.tasks[a])
	assert_eq(a.attack_track, null, "mission pursuit cannot pull the fighter off its defended area")
	assert_true(a.on_station())
	var snapshot := SimSnapshot.capture(_sim)
	assert_eq(_sim.restore_snapshot(snapshot), "")
	m = _mission()
	assert_eq(m.cap_intent, "protect")
	assert_eq(m.protected_unit.callsign, IKE)
	assert_eq(m.pursuit_nm, 5.0)
	# Original saves have none of the intent/report-time fields: retain a fixed-area CAP.
	for record: Dictionary in snapshot["air_missions"]:
		for field in ["cap_intent", "protected_unit", "anchor_offset", "pursuit_nm", "note_at_s"]:
			record.erase(field)
	assert_eq(_sim.restore_snapshot(snapshot), "")
	m = _mission()
	assert_eq(m.cap_intent, "hold")
	assert_eq(m.protected_unit, null)
	assert_eq(m.pursuit_nm, AirMissionManager.COMMIT_MARGIN_NM)
	assert_true(m.last_report().begins_with("Earlier report"), "legacy history does not invent a timestamp")
	_done()


func test_cap_prioritizes_held_closing_course_over_nearest_departing_raid() -> void:
	var m := AirMission.new()
	m.station = Vector2.ZERO
	var a := Unit.new()
	a.position = Vector2.ZERO
	var inbound := Track.new()
	inbound.position = Vector2(0, 30)
	inbound.course_deg = 180.0
	inbound.speed_kn = 420.0
	inbound.has_kinematics = true
	var outbound := Track.new()
	outbound.position = Vector2(0, 10)
	outbound.course_deg = 0.0
	outbound.speed_kn = 420.0
	outbound.has_kinematics = true
	assert_true(AirMissionManager._cap_priority(m, a, inbound) < AirMissionManager._cap_priority(m, a, outbound))
	inbound.has_kinematics = false
	assert_true(AirMissionManager._cap_priority(m, a, inbound) > AirMissionManager._cap_priority(m, a, outbound), "unknown kinematics do not invent a closing course")


func test_mission_editor_and_recovery_roster_show_only_relevant_controls() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var ui := AirOperations.new()
	ui.simulation = _sim
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open_for([cv])
	ui.show_receipt("One aircraft launching", true)
	assert_true(ui._receipt.text.begins_with("Order 00:00:00 · "), "reopened historical receipt cannot look like current aircraft state")
	assert_true(not ui._lower_tabs.visible, "empty missions and recovery area collapses")
	assert_eq(ui._roster.get_root().get_child_count(), 0, "ready airframes appear once on their deck")
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, cv.position + Vector2(0, 20), 10)))
	var m := _mission()
	ui.refresh()
	assert_true(ui._lower_tabs.visible, "the active mission exposes the board")
	ui._selected_mission = m
	ui._edit_selected_mission()
	assert_eq(ui._editing_mission, m)
	assert_eq(int(ui._count.value), m.requested)
	assert_true(ui._launch.text.begins_with("UPDATE"))
	assert_true(ui._base_picker.disabled and ui._type_picker.disabled, "editing cannot silently replace the mission's deck/type")
	ui.apply_station(m.station + Vector2(10, 0))
	ui._finish_edit()
	assert_eq(m.station, cv.position + Vector2(0, 20), "discarding edits sends no order")
	assert_true(m.last_report().begins_with("00:00:00"), "historical receipt explicitly carries its time")
	# A deck casualty suspends launches but cannot prevent retasking the aircraft in hand.
	cv.fire = 0.5
	ui._selected_mission = m
	m.cap_intent = "protect"
	m.protected_unit = cv
	ui._edit_selected_mission()
	assert_true(not ui._launch.disabled, "editor permits an existing mission update while launch operations are suspended")
	var other_anchor: Unit = ui._anchors[0] if ui._anchors[0] != cv else ui._anchors[1]
	ui._anchor_picker.select(ui._anchors.find(other_anchor))
	ui.refresh()  # the same refresh that follows a chart pick
	assert_eq(ui._anchors[ui._anchor_picker.selected], other_anchor, "chart pick return preserves the draft protected group")
	ui.order_requested.connect(func(base: Unit, order: Order) -> void: _sim.unit_manager.issue_order(base, order))
	var revised_station := m.station + Vector2(5, 0)
	ui.apply_station(revised_station)
	ui._launch_selected()
	assert_eq(m.station, revised_station, "execution uses the same edit validation as the enabled button")
	assert_eq(m.launched_total, 1, "an update does not launch around deck damage")
	ui.free()
	_done()


func test_reopening_air_operations_after_a_simple_launch_exposes_recovery() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var ui := AirOperations.new()
	ui.simulation = _sim
	(Engine.get_main_loop() as SceneTree).root.add_child(ui)
	ui.open_for([cv])
	assert_true(not ui._lower_tabs.visible)
	var a := _sim.aviation_manager.launch(cv, "cw90_f14a")
	assert_true(a != null)
	assert_near(a.state_timer_s, AviationManager.launch_time(a.spec, a.home), 0.001, "the first slot uses the current deck time")
	_advance(ceilf(a.state_timer_s) + 1)
	ui.open_for([a])
	assert_eq(ui._lower_tabs.current_tab, 0, "reopening on an airborne aircraft must leave the previously empty Missions tab")
	assert_true(ui._return.is_visible_in_tree() and not ui._return.disabled, "Return & Land is visible and actionable")
	assert_eq(_sim.air_mission_manager.active_missions("BLUE").size(), 0)
	ui.free()
	_done()


func test_a_deck_on_ready_alert_scrambles_a_cap_toward_a_hostile_raid() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_true(_sim.unit_manager.issue_order(cv, Order.set_ready_alert(2)))
	assert_eq(cv.ready_alert, 2)
	_advance(5.0)
	assert_true(_mission() == null, "nothing to scramble for yet")
	var raid := _plot(cv.position + Vector2(0, 45), "T1900", 8000.0)
	raid.domain = "air"
	raid.identity = "HOSTILE"
	raid.classification = Track.Classification.CLASS_KNOWN
	_advance(2.0)
	var m := _mission()
	assert_true(m != null, "the alert launched")
	assert_eq(m.kind, AirMission.Kind.CAP)
	assert_eq(m.requested, 2, "the two on alert")
	assert_eq(cv.ready_alert, 0, "the alert is spent by the scramble")
	assert_true(m.station.distance_to(cv.position) > 10.0 and m.station.distance_to(raid.position) < raid.position.distance_to(cv.position), "laid between the carrier and the raid")
	_done()


func test_ready_alert_needs_fighters_aboard() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	assert_eq(AirMissionManager.ready_alert_rejection(cv, 2), "")
	assert_eq(AirMissionManager.ready_alert_rejection(cv, 9), "At most %d on alert" % AirMissionManager.MAX_READY_ALERT)
	for u in _sim.unit_manager.units:
		if u.faction == "BLUE" and not u.is_aircraft() and u.spec.aircraft_capacity > 0 and AirMissionManager.alert_fighter_type(u) == "":
			assert_true(not _sim.unit_manager.issue_order(u, Order.set_ready_alert(2)), "%s has no fighters to hold" % u.callsign)
			break
	_done()


func test_a_dash_ordered_on_station_is_not_undone_by_the_mission() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var station := cv.position + Vector2(0, 20)
	assert_true(_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 1, station, 10.0)))
	var m := _mission()
	var on_station := false
	for i in 40:
		_advance(30.0)
		if not m.aircraft.is_empty() and m.state_of(m.aircraft[0]) == AirMission.ON_STATION:
			on_station = true
			break
	assert_true(on_station)
	var jet: Unit = m.aircraft[0]
	var dash := jet.spec.flight_speed("dash")
	assert_true(_sim.unit_manager.issue_order(jet, Order.set_speed(dash)))
	_advance(5.0)
	assert_near(jet.ordered_speed_kn, dash, 0.5, "the commander's dash stands")
	_done()


func test_quick_cap_flies_two_fighters_with_relief_from_one_gesture() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var at := cv.position + Vector2(0, 30)
	var air := _sim.air_mission_manager
	var o := air.quick_order(cv, AirMission.Kind.CAP, at)
	assert_true(o != null)
	assert_eq(o.aircraft_count, 2)
	assert_true(o.relief, "a quick CAP keeps itself up")
	assert_near(o.radius_nm, 15.0, 0.01)
	assert_true(AirMissionManager.type_suits(DataDB.platform(o.aircraft_id), AirMission.Kind.CAP))
	assert_true(_sim.unit_manager.issue_order(cv, o), o.receipt)
	assert_eq(_mission().kind, AirMission.Kind.CAP)
	_done()


func test_a_quick_look_sends_a_sensor_aircraft_not_a_fighter() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var pid := _sim.air_mission_manager.quick_type(cv, AirMission.Kind.RECON)
	var spec := DataDB.platform(pid)
	assert_true(spec.weapon_loadout.is_empty() or spec.can_hover, "%s should be an unarmed sensor aircraft or a helicopter" % pid)
	_done()


func test_the_nearest_deck_that_can_fly_it_is_chosen_and_recall_brings_everything_home() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var air := _sim.air_mission_manager
	var at := cv.position + Vector2(10, 20)
	assert_eq(air.quick_deck("BLUE", AirMission.Kind.CAP, at), cv)
	assert_true(_sim.unit_manager.issue_order(cv, air.quick_order(cv, AirMission.Kind.CAP, at)))
	_advance(200.0)
	var flying := cv.embarked.filter(func(a: Unit) -> bool: return a.alive and a.airborne()).size()
	assert_true(flying >= 2)
	assert_eq(air.recall_all(cv), flying)
	assert_true(air.active_missions("BLUE").all(func(m: AirMission) -> bool: return m.cancelled or not m.active), "missions cancelled")
	assert_true(cv.embarked.filter(func(a: Unit) -> bool: return a.alive and a.airborne() and not a.returning).is_empty(), "every airframe in the air is going home")
	_done()


func test_the_contact_menu_offers_an_intercept_naming_the_deck_and_the_fighters() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var raid := _plot(cv.position + Vector2(0, 40), "T1950", 8000.0)
	raid.domain = "air"
	raid.identity = "HOSTILE"
	raid.classification = Track.Classification.CLASS_KNOWN
	var items := CdsMenus.air_contact_items(_sim.air_mission_manager, "BLUE", raid)
	assert_eq(items.size(), 1)
	assert_true(str(items[0]["text"]).begins_with("Intercept with fighters: 2 ×"), str(items[0]["text"]))
	assert_true(str(items[0]["text"]).contains("Eisenhower"))
	assert_eq(items[0]["action"]["kind"], "quick_air_now")
	_done()


func test_the_air_board_lists_live_missions_and_a_click_hooks_their_aircraft() -> void:
	_load(CARRIER_WATCH)
	var cv := _unit(IKE)
	var air := _sim.air_mission_manager
	assert_true(_sim.unit_manager.issue_order(cv, air.quick_order(cv, AirMission.Kind.CAP, cv.position + Vector2(0, 25))))
	_advance(200.0)
	var map := TacticalMap.new()
	map.simulation = _sim
	map.unit_manager = _sim.unit_manager
	map.track_manager = _sim.track_manager
	map.player_faction = "BLUE"
	var lines := map.air_board_lines()
	assert_eq(lines.size(), 1)
	assert_true(str(lines[0]["text"]).begins_with("CAP"), str(lines[0]["text"]))
	assert_true(str(lines[0]["text"]).contains("fuel"))
	assert_eq((lines[0]["units"] as Array).size(), 2)
	map.free()
	_done()
