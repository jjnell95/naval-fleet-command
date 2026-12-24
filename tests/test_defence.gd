extends TestCase

const DT := 0.25


func _platform(hp := 100.0) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "FFG Test"
	p.max_speed_kn = 30.0
	p.cruise_speed_kn = 15.0
	p.health = hp
	p.decoy_count = 12
	p.decoy_effectiveness = 0.35
	return p


func _radar(air_nm := 200.0, antenna_m := 20.0) -> SensorSpec:
	var s := SensorSpec.new()
	s.kind = "radar"
	s.range_surface_nm = 40.0
	s.range_air_nm = air_nm
	s.antenna_height_m = antenna_m
	return s


func _asm(difficulty := 1.0, altitude := 10.0, soft := 1.0) -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_asm"
	w.display_name = "Test ASM"
	w.type = "asm"
	w.max_range_nm = 70.0
	w.speed_kn = 480.0
	w.turn_rate_deg_s = 15.0
	w.seeker_range_nm = 8.0
	w.damage = 40.0
	w.base_pk = 1.0
	w.defensive_difficulty = difficulty
	w.altitude_m = altitude
	w.soft_kill_resistance = soft
	w.signature_factor = 0.15
	return w


func _sam(id: String, max_range: float, pk: float, salvo := 2, kind := "sam") -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = id
	w.display_name = id
	w.type = kind
	w.target_types = PackedStringArray(["missile"])
	w.max_range_nm = max_range
	w.min_range_nm = 0.05
	w.speed_kn = 2400.0
	w.turn_rate_deg_s = 120.0
	w.damage = 0.0
	w.base_pk = pk
	w.salvo_default = salvo
	w.launch_interval_s = 1.0
	return w


func _ship(faction: String, pos: Vector2, hp := 100.0, defensive: Array = [], rounds := 32) -> Unit:
	var u := Unit.new()
	u.spec = _platform(hp)
	u.faction = faction
	u.callsign = "%s-1" % faction
	u.position = pos
	u.health = hp
	u.decoys = 0
	u.sensors.append(_radar())
	for spec: WeaponSpec in defensive:
		u.weapons.append(spec)
		u.magazines[spec.id] = rounds
	return u


func _harness(units: Array) -> Array:
	var um := UnitManager.new()
	for u: Unit in units:
		um.add_unit(u)
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	wm.unit_manager = um
	wm.rng.seed = 11
	return [um, tm, wm]


## Hand-built inbound round, already locked onto `target`, so tests control the geometry exactly.
func _incoming(wm: WeaponManager, spec: WeaponSpec, faction: String, pos: Vector2, target: Unit, wid := 900) -> Weapon:
	var w := Weapon.new()
	w.id = wid
	w.spec = spec
	w.faction = faction
	w.position = pos
	w.acquired = target
	w.aim_point = target.position
	w.heading_deg = Geo.bearing_deg(pos, target.position)
	w.phase = Weapon.Phase.TERMINAL
	wm.in_flight.append(w)
	return w


func _run(h: Array, seconds: float, defend := true) -> void:
	var um: UnitManager = h[0]
	var tm: ThreatManager = h[1]
	var wm: WeaponManager = h[2]
	var now := 0.0
	var defence_accum := 0.0
	for i in int(seconds / DT):
		now += DT
		um.tick(DT)
		wm.tick(DT, now)
		defence_accum += DT
		if defence_accum >= 1.0:
			defence_accum -= 1.0
			# Stand in for the sensor cycle: everything in flight is seen by the other side.
			tm.begin_cycle()
			for w: Weapon in wm.in_flight:
				if w.intercept_target == null:
					for u in um.units:
						if u.faction != w.faction:
							tm.mark_detected(u.faction, w, now)
			if defend:
				# The simulation's own order: chaff and flares first, then the interceptors.
				DefensiveResponse.run_cycle(um, tm, wm)
				AirDefence.run_cycle(um, tm, wm, now)


func _cleanup(h: Array) -> void:
	h[1].free()
	h[2].free()
	h[0].free()


class CountingShip extends Unit:
	var lists := 0
	var roster_reads := 0

	func is_engageable() -> bool:
		roster_reads += 1
		return super.is_engageable()

	func defensive_weapons() -> Array[WeaponSpec]:
		lists += 1
		return super.defensive_weapons()


func _counting_ship(side: String) -> CountingShip:
	var ship := CountingShip.new()
	ship.spec = _platform()
	ship.health = ship.spec.health
	ship.faction = side
	ship.sensors.append(_radar())
	ship.weapons.append(_sam("essm", 25.0, 1.0))
	ship.magazines["essm"] = 8
	return ship


func test_no_reports_skip_the_roster_and_still_expire_crew_actions() -> void:
	var ship := _counting_ship("BLUE")
	var h := _harness([ship])
	ship.radar_lit_for_defence_s = 3.0
	ship.auto_air_defence = false
	ship.raid_clearance_until_s = 5.0
	var quiet := 3.0 + AirDefence.DEFENCE_RADAR_QUIET_S
	var reads := ship.roster_reads
	assert_true(AirDefence.inbound_threats(h[0], h[1], "BLUE").is_empty())
	assert_eq(ship.roster_reads, reads, "no velocity table for an empty picture")
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], quiet - DT), 0)
	assert_true(ship.radar_on and ship.raid_clearance_until_s < 0.0)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], quiet), 0)
	assert_true(not ship.radar_on and ship.radar_lit_for_defence_s < 0.0)
	assert_eq(ship.lists, 0, "no inventory work until a round is inbound")
	_cleanup(h)


func test_only_the_side_with_an_inbound_report_prepares_defence() -> void:
	var blue := _counting_ship("BLUE")
	var red := _counting_ship("RED")
	var h := _harness([blue, red])
	var missile := _incoming(h[2], _asm(), "RED", Vector2(0.0, 12.0), blue)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 0.0), 0)
	assert_eq(blue.lists + red.lists, 0, "unreported round")
	h[1].mark_detected("BLUE", missile, 1.0)
	assert_true(AirDefence.run_cycle(h[0], h[1], h[2], 1.0) > 0)
	assert_true(blue.lists > 0 and blue.magazine_count("essm") < 8)
	assert_eq(red.lists, 0)
	assert_eq(red.magazine_count("essm"), 8)
	h[1].begin_cycle()
	var previous := blue.lists
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 2.0), 0)
	assert_eq(blue.lists, previous, "no stale report carried between cycles")
	_cleanup(h)


# --- Detection ---------------------------------------------------------------------------

func test_sea_skimmer_is_detected_far_later_than_a_high_flier() -> void:
	var sensor := _radar(200.0, 20.0)
	var skimmer := Detection.weapon_detection_range_nm(sensor, _asm(1.0, 10.0))
	var high := Detection.weapon_detection_range_nm(sensor, _asm(1.0, 3000.0))
	assert_near(skimmer, 2.23 * (sqrt(20.0) + sqrt(10.0)), 0.05, "sea skimmer is horizon-limited")
	assert_near(high, 30.0, 0.05, "high flier is limited by radar power, not the horizon")
	assert_true(high > skimmer * 1.5, "altitude buys warning time")


## A silent ship's radar gives no warning, but she is not blind: her ESM hears a missile whose own
## radar seeker is transmitting, and her lookouts see any round that is nearly on top of her.
func test_silent_ship_detects_incoming_by_intercept_and_by_eye_only() -> void:
	var u := _ship("BLUE", Vector2.ZERO)
	assert_true(Detection.best_weapon_detection_nm(u, _asm()) > 0.0)
	u.radar_on = false
	assert_near(Detection.best_weapon_detection_nm(u, _asm()), 0.0, 1e-6, "no emissions, no radar warning")
	var h := _harness([u])
	var sensors := SensorManager.new()
	sensors.unit_manager = h[0]
	sensors.threat_manager = h[1]
	sensors.weapon_manager = h[2]
	var homing := _asm()
	homing.guidance = "active_radar_homing"
	var seeking := _incoming(h[2], homing, "RED", Vector2(0.0, 10.0), u, 900)
	var heat := _asm()
	heat.guidance = "imaging_infrared"
	var silent := _incoming(h[2], heat, "RED", Vector2(10.0, 0.0), u, 901)
	sensors._detect_weapons(1.0)
	assert_true(not h[1].is_detected("BLUE", seeking), "a ship with no ESM set hears nothing ten miles out")
	var esm := SensorSpec.new()
	esm.kind = "esm"
	esm.esm_gain = 2.0
	esm.antenna_height_m = 26.0
	u.sensors.append(esm)
	sensors._detect_weapons(2.0)
	assert_true(h[1].is_detected("BLUE", seeking), "her ESM hears a radar seeker inside the radio horizon")
	assert_true(not h[1].is_detected("BLUE", silent), "a round that transmits nothing gives no such warning")
	seeking.position = Vector2(0.0, 40.0)
	sensors._detect_weapons(3.0)
	assert_true(not h[1].is_detected("BLUE", seeking), "nor does a seeker below the horizon")
	silent.position = Vector2(2.0, 0.0)
	sensors._detect_weapons(4.0)
	assert_true(h[1].is_detected("BLUE", silent), "any round two miles off is seen")
	sensors.free()
	h[1].free()
	h[2].free()
	h[0].free()


# --- Threat geometry ---------------------------------------------------------------------

func test_closest_approach_distinguishes_inbound_from_passing() -> void:
	var u := _ship("BLUE", Vector2.ZERO)
	var h := _harness([u])
	var inbound := _incoming(h[2], _asm(), "RED", Vector2(0.0, 10.0), u)
	var cpa := AirDefence.closest_approach(u, ThreatReport.exact(inbound), 0.0)
	assert_near(cpa["cpa_nm"], 0.0, 0.01, "a round aimed at the ship closes to zero")
	assert_true(cpa["time_s"] > 0.0)
	assert_eq(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(inbound)), u)

	var passing := Weapon.new()
	passing.id = 901
	passing.spec = _asm()
	passing.faction = "RED"
	passing.position = Vector2(20.0, 10.0)
	passing.heading_deg = 0.0  # heading north, 20 nm to the east
	assert_true(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(passing)) == null, "a round passing 20 nm clear is not my problem")

	# A round pointed straight at the ship from beyond its own maximum range is not inbound on
	# anything. This is what an air-to-air missile fired at an aircraft a long way off looks like
	# geometrically, and counting it fills the threat board and spends the defensive cycle on a
	# round that was never coming.
	# Spec change (observed information): its reach was the exact weapon's own, which the crew cannot
	# know. It is now what a round of that broad kind might have.
	var far_shot := Weapon.new()
	far_shot.id = 902
	far_shot.spec = _asm()
	far_shot.faction = "RED"
	far_shot.position = Vector2(0.0, AirDefence.NOMINAL_REACH_NM["missile"] + 40.0)
	far_shot.heading_deg = 180.0  # aimed right down the throat
	assert_true(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(far_shot)) == null, "a round that cannot reach me is not inbound")
	far_shot.position = Vector2(0.0, AirDefence.NOMINAL_REACH_NM["missile"] - 5.0)
	assert_eq(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(far_shot)), u, "the same round inside its own reach is")
	_cleanup(h)


func test_a_round_locked_on_an_aircraft_is_not_charged_to_a_ship() -> void:
	var ship := _ship("BLUE", Vector2.ZERO)
	var jet := _ship("BLUE", Vector2(0.0, 30.0))
	jet.spec = jet.spec.duplicate()
	jet.spec.domain = "air"
	jet.flight_state = Unit.FlightState.AIRBORNE
	var h := _harness([ship, jet])
	# Spec change (observed information): this went by the seeker's lock, which nobody can see. What
	# a radar can see is that the round is a small anti-air missile, and that is what spares the ship.
	var aam := _asm()
	aam.type = "aam"
	var shot := _incoming(h[2], aam, "RED", Vector2(0.0, 60.0), jet, 903)
	assert_eq(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(shot)), jet, "the round is after the aircraft on its course, not the ship beyond it")
	shot.position = Vector2(0.0, 200.0)
	assert_true(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(shot)) == null, "and from 200 nm it threatens nothing it could reach")
	_cleanup(h)


func test_interceptors_are_not_treated_as_threats() -> void:
	var u := _ship("BLUE", Vector2.ZERO)
	var h := _harness([u])
	var sam := Weapon.new()
	sam.id = 902
	sam.spec = _sam("essm", 25.0, 0.8)
	sam.faction = "RED"
	sam.position = Vector2(0.0, 5.0)
	sam.intercept_target = _incoming(h[2], _asm(), "RED", Vector2(0.0, 10.0), u)
	assert_true(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(sam)) == null, "SAMs are not anti-ship rounds")
	_cleanup(h)


func test_an_unlocked_air_to_air_missile_cannot_cue_a_ship_response() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 1.0)])
	var h := _harness([ship])
	var shot := Weapon.new()
	shot.id = 904
	shot.spec = _asm()
	shot.spec.type = "aam"
	shot.spec.target_types = PackedStringArray(["air"])
	shot.faction = "RED"
	shot.position = Vector2(0.0, 10.0)
	shot.heading_deg = 180.0
	(h[2] as WeaponManager).in_flight.append(shot)
	(h[1] as ThreatManager).mark_detected("BLUE", shot, 0.0, ship)
	assert_true(AirDefence.threatened_unit(h[0], "BLUE", ThreatReport.exact(shot)) == null, "the seeker cannot acquire a surface hull")
	assert_true(AirDefence.inbound_threats(h[0], h[1], "BLUE").is_empty())
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 0.0), 0, "do not waste ship SAMs")
	assert_true(not DefensiveResponse.start_evasion(ship, h[0], h[1]), "do not abandon the route")
	_cleanup(h)


# --- Interception ------------------------------------------------------------------------

func test_intercept_probability_scales_with_difficulty() -> void:
	var essm := _sam("essm", 25.0, 0.8)
	assert_near(Combat.intercept_probability(essm, _asm(1.0)), 0.8, 1e-4)
	assert_near(Combat.intercept_probability(essm, _asm(1.5)), 0.5333, 1e-3, "a harder round is harder to stop")
	assert_true(Combat.intercept_probability(essm, _asm(10.0)) >= 0.05, "probability stays clamped above zero")


func test_air_defence_stops_an_inbound_round() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 1.0)])
	var h := _harness([ship])
	var inbound := _incoming(h[2], _asm(), "RED", Vector2(0.0, 12.0), ship)
	_run(h, 120.0)
	assert_eq(inbound.phase, Weapon.Phase.DEAD)
	assert_eq(inbound.dead_reason, "INTERCEPTED")
	assert_near(ship.health, 100.0, 1e-3, "ship undamaged")
	assert_true(ship.magazine_count("essm") < 32, "interceptors were expended")
	_cleanup(h)


func test_round_gets_through_when_interception_fails() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 0.0)])
	var h := _harness([ship])
	var inbound := _incoming(h[2], _asm(), "RED", Vector2(0.0, 12.0), ship)
	_run(h, 120.0)
	assert_eq(inbound.phase, Weapon.Phase.DEAD)
	assert_near(ship.health, 60.0, 1e-3, "a leaker still does its damage")
	_cleanup(h)


func test_defence_is_automatic_without_any_order() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 1.0)])
	var h := _harness([ship])
	_incoming(h[2], _asm(), "RED", Vector2(0.0, 15.0), ship)
	# No Order is ever issued in this test.
	_run(h, 60.0)
	assert_true(ship.magazine_count("essm") < 32, "the ship defended itself unprompted")
	_cleanup(h)


func test_undefended_ship_takes_the_hit() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [])
	var h := _harness([ship])
	_incoming(h[2], _asm(), "RED", Vector2(0.0, 12.0), ship)
	_run(h, 120.0)
	assert_near(ship.health, 60.0, 1e-3, "no interceptors, no defence")
	_cleanup(h)


func test_empty_defensive_magazine_cannot_engage() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 1.0)], 0)
	var h := _harness([ship])
	_incoming(h[2], _asm(), "RED", Vector2(0.0, 12.0), ship)
	_run(h, 120.0)
	assert_near(ship.health, 60.0, 1e-3, "an empty launcher defends nothing")
	assert_eq(ship.magazine_count("essm"), 0)
	_cleanup(h)


func test_outer_layer_shoots_first() -> void:
	var long_sam := _sam("long", 25.0, 0.0)  # always misses, so the inner layer still gets a turn
	var ciws := _sam("ciws", 1.2, 1.0, 3, "ciws")
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [long_sam, ciws])
	var h := _harness([ship])
	var inbound := _incoming(h[2], _asm(), "RED", Vector2(0.0, 20.0), ship)
	# One cycle at 20 nm: only the long-range layer is in range.
	var tm: ThreatManager = h[1]
	tm.mark_detected("BLUE", inbound, 0.0)
	AirDefence.run_cycle(h[0], tm, h[2], 0.0)
	assert_true(ship.magazine_count("long") < 32, "outer layer engaged")
	assert_eq(ship.magazine_count("ciws"), 32, "close-in layer held its fire at 20 nm")
	# Let it run in: the outer layer misses and the close-in layer finishes the job.
	_run(h, 200.0)
	assert_eq(inbound.dead_reason, "INTERCEPTED")
	assert_true(ship.magazine_count("ciws") < 32, "close-in layer engaged once the round closed")
	assert_near(ship.health, 100.0, 1e-3)
	_cleanup(h)


func test_decoy_can_defeat_a_seeker() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [])
	ship.decoys = 4
	ship.spec.decoy_effectiveness = 1.0  # forced success, to test the mechanism not the dice
	var h := _harness([ship])
	var inbound := _incoming(h[2], _asm(1.0, 10.0, 1.0), "RED", Vector2(0.0, 2.0), ship)
	_run(h, 60.0)
	assert_eq(inbound.dead_reason, "DECOYED")
	assert_eq(ship.decoys, 3, "one decoy salvo consumed")
	assert_near(ship.health, 100.0, 1e-3)
	_cleanup(h)


func test_decoy_only_attempted_once_per_round() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [])
	ship.decoys = 4
	ship.spec.decoy_effectiveness = 0.0  # always fails
	var h := _harness([ship])
	_incoming(h[2], _asm(), "RED", Vector2(0.0, 2.0), ship)
	_run(h, 60.0)
	assert_eq(ship.decoys, 3, "a failed decoy is not retried against the same round")
	assert_near(ship.health, 60.0, 1e-3)
	_cleanup(h)


# --- Data --------------------------------------------------------------------------------

func test_shipped_defensive_data_loads() -> void:
	for wid in ["sm2_family", "essm_family", "phalanx_ciws", "redut_family", "ak630_ciws"]:
		var w := DataDB.weapon(wid)
		assert_true(w != null, "%s loads" % wid)
		if w != null:
			assert_true(w.is_interceptor(), "%s is an interceptor" % wid)
			assert_true(w.target_types.has("missile"), "%s engages missiles" % wid)
			assert_true(w.max_range_nm > 0.0 and w.base_pk > 0.0)
	var burke := DataDB.platform("usn_ddg_arleigh_burke_iia")
	assert_true(burke != null)
	if burke != null:
		assert_true(burke.weapon_loadout.has("essm_family"), "Burke carries a medium layer")
		assert_true(burke.weapon_loadout.has("phalanx_ciws"), "Burke carries a close-in layer")
		assert_true(burke.decoy_count > 0)
	var nansen := DataDB.platform("rnon_ffg_fridtjof_nansen")
	if nansen != null:
		assert_true(not nansen.weapon_loadout.has("phalanx_ciws"), "Nansen deliberately has no close-in layer")


func test_defensive_weapons_are_ordered_outermost_first() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("ciws", 1.2, 0.5, 3, "ciws"), _sam("long", 45.0, 0.7), _sam("medium", 25.0, 0.78)])
	var order := ship.defensive_weapons()
	assert_eq(order.size(), 3)
	assert_eq(order[0].id, "long")
	assert_eq(order[1].id, "medium")
	assert_eq(order[2].id, "ciws")
	assert_true(ship.offensive_weapons().is_empty(), "interceptors never appear as strike options")


func test_escort_defends_a_consort() -> void:
	# A well-armed escort in company with a thin-skinned ship that has no interceptors at all.
	var escort := _ship("BLUE", Vector2(2.0, 0.0), 110.0, [_sam("essm", 25.0, 1.0)])
	var consort := _ship("BLUE", Vector2.ZERO, 85.0, [])
	var h := _harness([escort, consort])
	var inbound := _incoming(h[2], _asm(), "RED", Vector2(0.0, 14.0), consort)
	_run(h, 140.0)
	assert_eq(inbound.dead_reason, "INTERCEPTED", "the escort shot down a round aimed at its consort")
	assert_true(escort.magazine_count("essm") < 32, "the escort spent the interceptors")
	assert_near(consort.health, 85.0, 1e-3, "consort undamaged")
	_cleanup(h)


func test_rounds_threatening_nobody_are_ignored() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100.0, [_sam("essm", 25.0, 1.0)])
	var h := _harness([ship])
	var passing := Weapon.new()
	passing.id = 950
	passing.spec = _asm()
	passing.faction = "RED"
	passing.position = Vector2(15.0, 0.0)
	passing.heading_deg = 90.0  # heading due east, straight away from the ship
	passing.aim_point = Vector2(70.0, 0.0)
	h[2].in_flight.append(passing)
	_run(h, 60.0)
	assert_eq(ship.magazine_count("essm"), 32, "no interceptors wasted on a round going elsewhere")
	_cleanup(h)


func test_the_point_layer_takes_a_round_it_will_reach_in_time_and_the_area_layer_holds() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100, [_sam("area", 50, 0), _sam("point", 12, 1)])
	var h := _harness([ship])
	var incoming := _incoming(h[2], _asm(), "RED", Vector2(0, 20), ship)
	_run(h, 180)
	assert_eq(incoming.dead_reason, "INTERCEPTED")
	assert_eq(ship.magazine_count("area"), 32, "no area missile is spent on a round the point layer has time to take twice")
	assert_eq(ship.magazine_count("point"), 31, "one point-defence missile, and a look before any second")
	assert_near(ship.health, 100, 0.01)
	_cleanup(h)


func test_a_layer_that_keeps_missing_keeps_shooting_until_the_round_is_dead() -> void:
	var ship := _ship("BLUE", Vector2.ZERO, 100, [_sam("point", 12, 0.5)])
	var h := _harness([ship])
	h[2].rng.seed = 5
	var incoming := _incoming(h[2], _asm(), "RED", Vector2(0, 20), ship)
	_run(h, 180)
	assert_eq(incoming.dead_reason, "INTERCEPTED", "an even chance a shot, and as many shots as the round's flight allows")
	assert_near(ship.health, 100, 0.01)
	_cleanup(h)


func test_launcher_cadence_applies_across_multiple_inbounds() -> void:
	var sam := _sam("area", 50, 1)
	sam.launch_interval_s = 4
	var ship := _ship("BLUE", Vector2.ZERO, 100, [sam])
	var h := _harness([ship])
	var first := _incoming(h[2], _asm(), "RED", Vector2(0, 20), ship)
	var second := _incoming(h[2], _asm(), "RED", Vector2(1, 20), ship, 901)
	assert_eq(h[2].launch_interceptor(ship, sam, first, 2, 0), 1, "one SAM leaves at a time")
	assert_eq(h[2].launch_interceptor(ship, sam, second, 2, 1), 0, "new target cannot bypass cadence")
	assert_eq(h[2].launch_interceptor(ship, sam, second, 2, 4), 1)
	assert_eq(ship.magazine_count("area"), 30, "rejected launch consumes nothing")
	_cleanup(h)


func test_radar_dependent_sam_loses_support_but_active_seeker_does_not() -> void:
	var sam := _sam("supported", 50, 1)
	sam.guidance = "fire_control_directed"
	var active := _sam("active", 50, 1)
	var ship := _ship("BLUE", Vector2.ZERO, 100, [sam, active])
	var h := _harness([ship])
	var incoming := _incoming(h[2], _asm(), "RED", Vector2(0, 10), ship)
	ship.radar_on = false
	assert_eq(h[2].launch_interceptor(ship, sam, incoming, 1, 0), 0)
	ship.radar_on = true
	assert_eq(h[2].launch_interceptor(ship, sam, incoming, 1, 0), 1)
	var guided: Weapon = h[2].in_flight.back()
	assert_eq(h[2].launch_interceptor(ship, active, incoming, 1, 0), 1)
	var autonomous: Weapon = h[2].in_flight.back()
	ship.radar_on = false
	h[2].tick(0.25, 0.25)
	assert_true(guided.phase != Weapon.Phase.DEAD, "one missed look is not a lost missile: it coasts on its last solution")
	var now := 0.25
	while now < 0.25 + WeaponManager.INTERCEPT_COAST_S + 0.5 and guided.phase != Weapon.Phase.DEAD:
		now += 0.25
		h[2].tick(0.25, now)
	assert_eq(guided.dead_reason, "GUIDANCE LOST", "with its fire control off for good, it is lost")
	assert_true(autonomous.phase != Weapon.Phase.DEAD or autonomous.dead_reason != "GUIDANCE LOST")
	_cleanup(h)


func test_every_close_in_gun_in_reach_fires_each_time_it_has_cycled() -> void:
	var ciws := _sam("ciws", 2, 0, 3, "ciws")
	var first := _ship("BLUE", Vector2.ZERO, 100, [ciws])
	var second := _ship("BLUE", Vector2(0.1, 0), 100, [ciws])
	var h := _harness([first, second])
	var incoming := _incoming(h[2], _asm(), "RED", Vector2(0, 1.5), first)
	h[1].mark_detected("BLUE", incoming, 0)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 0), 6, "both ships' guns fire a burst")
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 0.5), 0, "a mount that has not cycled does not fire")
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 1), 6, "and each fires again once it has: no allowance of bursts runs out")
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 2), 6)
	assert_true(AirDefence.interceptors_airborne(h[2], h[1], "BLUE").is_empty(), "gun bursts are not missiles in the air")
	_cleanup(h)


func test_remote_detection_cannot_illuminate_below_own_radar_horizon() -> void:
	Terrain.clear()
	var sam := _sam("supported", 80, 1)
	sam.guidance = "fire_control_directed"
	var ship := _ship("BLUE", Vector2.ZERO, 100, [sam])
	var h := _harness([ship])
	var incoming := _incoming(h[2], _asm(), "RED", Vector2(0, 40), ship)
	h[1].mark_detected("BLUE", incoming, 0)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 0), 0, "cue does not remove local horizon")
	incoming.position = Vector2(0, 10)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 1), 1)
	_cleanup(h)
