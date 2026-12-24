extends TestCase
## Torpedo defence: acoustic decoys and anti-torpedo rounds, and chaff doing nothing to a torpedo.
## Each test builds its own geometry and forces the dice where it tests a mechanism.


func _hull(towed := false, expendables := 0, effectiveness := 0.3) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.id = "test_hull"
	p.short_name = "DDG Test"
	p.max_speed_kn = 30.0
	p.health = 100.0
	p.decoy_count = 12
	p.decoy_effectiveness = 1.0  # chaff that would always work, if chaff worked on torpedoes
	p.torpedo_decoy = "Test decoy" if towed or expendables > 0 else ""
	p.towed_torpedo_decoy = towed
	p.torpedo_decoy_count = expendables
	p.torpedo_decoy_effectiveness = effectiveness
	return p


func _ship(spec: PlatformSpec, pos := Vector2.ZERO, speed_kn := 15.0, faction := "BLUE") -> Unit:
	var u := Unit.new()
	u.spec = spec
	u.faction = faction
	u.callsign = "Test %d" % randi()
	u.position = pos
	u.health = spec.health
	u.speed_kn = speed_kn
	u.decoys = spec.decoy_count
	u.torpedo_decoys = spec.torpedo_decoy_count
	return u


func _torpedo_spec() -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_torpedo"
	w.display_name = "Test torpedo"
	w.type = "torpedo"
	w.guidance = "active_passive_acoustic"
	w.profile = "subsurface"
	w.target_types = PackedStringArray(["surface", "subsurface"])
	w.speed_kn = 50.0
	w.max_range_nm = 20.0
	w.seeker_range_nm = 2.2
	w.soft_kill_resistance = 0.7
	return w


func _harness(units: Array, seed_value := 11) -> Array:
	var um := UnitManager.new()
	for u: Unit in units:
		um.add_unit(u)
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	wm.unit_manager = um
	wm.rng.seed = seed_value
	return [um, tm, wm]


func _cleanup(h: Array) -> void:
	for node: Node in h:
		node.free()


## A torpedo already homing on `target` from `pos`, heard by `target`'s side.
func _homing(h: Array, target: Unit, pos: Vector2, wid := 700) -> Weapon:
	var w := Weapon.new()
	w.id = wid
	w.spec = _torpedo_spec()
	w.faction = "RED"
	w.position = pos
	w.acquired = target
	w.aim_point = target.position
	w.heading_deg = Geo.bearing_deg(pos, target.position)
	w.phase = Weapon.Phase.TERMINAL
	(h[2] as WeaponManager).in_flight.append(w)
	(h[1] as ThreatManager).mark_detected(target.faction, w, 0.0, target)
	return w


## A seed whose first draw is under one half, so a test that forces the odds high knows the dice agree.
func _lucky_seed() -> int:
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1, 200):
		probe.seed = seed_value
		if probe.randf() < 0.5:
			return seed_value
	return 1


func test_chaff_does_nothing_to_a_torpedo() -> void:
	var ship := _ship(_hull())
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	DefensiveResponse.run_cycle(h[0], h[1], h[2])
	assert_eq(ship.decoys, 12, "no chaff is spent on a torpedo")
	assert_eq(torp.phase, Weapon.Phase.TERMINAL, "and the torpedo keeps its lock")
	_cleanup(h)


func test_a_hull_with_no_countermeasures_has_only_its_speed() -> void:
	var ship := _ship(_hull(false, 0))
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0), 0)
	assert_eq(torp.acquired, ship)
	_cleanup(h)


func test_a_towed_decoy_can_pull_a_torpedo_off_and_never_runs_out() -> void:
	var ship := _ship(_hull(true, 0, 10.0))  # the chance caps at MAX_DECOY_CHANCE
	var h := _harness([ship], _lucky_seed())
	var torp := _homing(h, ship, Vector2(0.0, 1.5))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_true(torp.acquired == null and torp.phase == Weapon.Phase.CRUISE, "decoyed: it has lost its lock and searches again")
	assert_eq(torp.decoyed_by, ship, "the ship's decoy did it")
	assert_eq(ship.torpedo_decoys, 0, "a towed body is not a store that runs down")
	_cleanup(h)


func test_the_towed_decoy_needs_way_on_and_waits_for_the_torpedo_to_close() -> void:
	var ship := _ship(_hull(true, 0, 10.0), Vector2.ZERO, 0.0)
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(torp.acquired, ship, "a ship lying stopped trails nothing useful")
	ship.speed_kn = 12.0
	torp.position = Vector2(0.0, DefensiveResponse.ACOUSTIC_RANGE_NM + 1.0)
	(h[1] as ThreatManager).mark_detected("BLUE", torp, 1.0, ship)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_true(not torp.acoustic_decoy_tried.has(ship.id), "outside decoy range nothing is tried yet")
	_cleanup(h)


func test_using_an_expendable_at_low_speed_preserves_the_towed_decoy_attempt() -> void:
	var ship := _ship(_hull(true, 2, 0.0), Vector2.ZERO, 2.0)  # force both attempts to miss
	var h := _harness([ship])
	var wm: WeaponManager = h[2]
	var torp := _homing(h, ship, Vector2(0, 1))
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], wm, 0.0), 1)
	assert_true(not torp.acoustic_decoy_tried.has(ship.id))
	var after_pulse := wm.rng.state
	ship.speed_kn = TorpedoDefence.TOWED_MIN_SPEED_KN
	TorpedoDefence.run_cycle(h[0], h[1], wm, 1.0)
	assert_true(torp.acoustic_decoy_tried.has(ship.id))
	var after_tow := wm.rng.state
	assert_true(after_tow != after_pulse, "the towed decoy got its chance")
	TorpedoDefence.run_cycle(h[0], h[1], wm, 2.0)
	assert_eq(wm.rng.state, after_tow, "no repeated roll against the same torpedo")
	assert_eq(ship.torpedo_decoys, 1)
	_cleanup(h)


func test_an_expendable_is_spent_only_when_the_towed_decoy_fails_and_each_ship_tries_once() -> void:
	var ship := _ship(_hull(true, 4, 0.0))  # every try fails
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0), 1, "towed decoy first, then one expendable")
	assert_eq(ship.torpedo_decoys, 3)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(ship.torpedo_decoys, 3, "a failed try is not repeated against the same torpedo")
	assert_eq(torp.acquired, ship)
	_cleanup(h)


func test_an_automatic_acoustic_pulse_covers_a_salvo_without_spending_per_torpedo() -> void:
	var ship := _ship(_hull(false, 4, 0.0))
	var h := _harness([ship])
	var first := _homing(h, ship, Vector2(0.0, 1.0), 701)
	var second := _homing(h, ship, Vector2(0.0, 1.5), 702)
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0), 1,
		"one finite acoustic pulse serves every compatible seeker in range")
	assert_eq(ship.torpedo_decoys, 3)
	assert_true(ship.countermeasure_remaining_s > 0.0)
	assert_true(ship.countermeasure_reload_s > ship.countermeasure_remaining_s)
	assert_true(not first.countermeasure_attempts.is_empty())
	assert_true(not second.countermeasure_attempts.is_empty())
	_cleanup(h)


func test_automatic_acoustic_launch_waits_for_a_manual_pulse_to_reload() -> void:
	var ship := _ship(_hull(false, 4, 0.0))
	var h := _harness([ship])
	assert_true(DefensiveResponse.deploy(ship, "radar", h[2]))
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0), 0)
	assert_eq(ship.torpedo_decoys, 4, "automatic defence obeys the same launcher reload as the player")
	DefensiveResponse.tick(ship, DefensiveResponse.RELOAD_SECONDS)
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], DefensiveResponse.RELOAD_SECONDS), 1)
	assert_eq(ship.torpedo_decoys, 3, "a blocked first encounter can respond when reload finishes")
	assert_true(not torp.countermeasure_attempts.is_empty())
	_cleanup(h)


func test_a_failed_manual_acoustic_attempt_holds_the_automatic_canister_until_the_launcher_reloads() -> void:
	var ship := _ship(_hull(false, 4, 0.0))
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 1.0))
	assert_true(DefensiveResponse.deploy(ship, "acoustic", h[2]))
	DefensiveResponse.run_cycle(h[0], h[1], h[2])
	assert_true(torp.decoy_attempted)
	DefensiveResponse.tick(ship, DefensiveResponse.RELOAD_SECONDS - 5.0)
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], DefensiveResponse.RELOAD_SECONDS - 5.0), 0)
	assert_eq(ship.torpedo_decoys, 3, "manual and automatic responses share the pulse and its reload")
	# The torpedo is still running at her: once the launcher has reloaded, the next canister goes.
	DefensiveResponse.tick(ship, 5.0)
	assert_eq(TorpedoDefence.run_cycle(h[0], h[1], h[2], DefensiveResponse.RELOAD_SECONDS), 1)
	assert_eq(ship.torpedo_decoys, 2)
	_cleanup(h)


func test_a_torpedo_decoyed_onto_a_consort_meets_the_consorts_own_countermeasures() -> void:
	# Spec change (observed information): the consort answered because the torpedo's seeker had her.
	# She answers when its course is seen to run on her.
	var first := _ship(_hull(false, 2, 10.0), Vector2.ZERO, 0.0)
	var second := _ship(_hull(false, 2, 10.0), Vector2(0.9, -0.4), 0.0)
	var h := _harness([first, second], _lucky_seed())
	var torp := _homing(h, first, Vector2(0.0, 1.2))
	torp.acoustic_decoy_tried[first.id] = true  # the first ship has had its try
	torp.acquired = second
	torp.heading_deg = Geo.bearing_deg(torp.position, second.position)
	(h[1] as ThreatManager).mark_detected("BLUE", torp, 0.0, second)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_true(torp.acoustic_decoy_tried.has(second.id), "the new target gets its own try")
	assert_eq(second.torpedo_decoys, 1, "the second ship actually fired an expendable")
	assert_eq(first.torpedo_decoys, 2, "and the first ship spends nothing more on it")
	_cleanup(h)


## Spec change (observed information): the consort used to answer in the same cycle, on the lock alone.
func test_a_seeker_retargeted_onto_a_consort_is_answered_once_it_turns_on_her() -> void:
	var first := _ship(_hull(false, 2, 10.0), Vector2.ZERO, 0.0)
	var second := _ship(_hull(false, 2, 10.0), Vector2(0.9, -0.4), 0.0)
	var retarget_seed := 1
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1, 200):
		probe.seed = seed_value
		if probe.randf() < TorpedoDefence.MAX_DECOY_CHANCE and probe.randf() < WeaponManager.SEDUCED_REACQUIRE_P:
			retarget_seed = seed_value
			break
	var h := _harness([first, second], retarget_seed)
	var torp := _homing(h, first, Vector2(0.0, 1.2))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(first.torpedo_decoys, 1)
	assert_eq(torp.acquired, second, "it has the consort now")
	assert_eq(second.torpedo_decoys, 2, "which nobody aboard either ship can know")
	torp.heading_deg = Geo.bearing_deg(torp.position, second.position)
	(h[1] as ThreatManager).begin_cycle(20.0)
	(h[1] as ThreatManager).mark_detected("BLUE", torp, 20.0, second)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 20.0)
	assert_eq(second.torpedo_decoys, 1, "until it is seen to come on at her")
	_cleanup(h)


## Beyond the reach of the ship's own torpedo-defence fit only her sonar could hear the torpedo,
## and it did not this cycle: nothing aboard answers it.
func test_a_torpedo_nobody_hears_gets_no_answer() -> void:
	var ship := _ship(_hull(true, 4, 10.0))
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, TorpedoDefence.TDS_WARNING_NM + 0.5))
	(h[1] as ThreatManager).begin_cycle()  # heard last cycle, not this one
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_true(torp.heard_by.is_empty() and ship.evasion_remaining_s <= 0.0, "countermeasures are cued by sonar, not by truth")
	_cleanup(h)


func test_paket_nk_fires_at_a_torpedo_homing_on_the_ship_inside_its_reach() -> void:
	var paket := DataDB.weapon("paket_nk")
	assert_true(paket != null and paket.target_types.has("torpedo"), "Paket-NK lists torpedoes among its targets")
	var ship := _ship(_hull())
	ship.weapons.append(paket)
	ship.magazines[paket.id] = 8
	var h := _harness([ship])
	var torp := _homing(h, ship, Vector2(0.0, 3.0))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(ship.magazine_count(paket.id), 8, "not yet: it is launched only once the torpedo is close")
	torp.position = Vector2(0.0, 1.2)
	(h[1] as ThreatManager).mark_detected("BLUE", torp, 1.0, ship)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(ship.magazine_count(paket.id), 7, "one anti-torpedo round")
	var round_out: Weapon = null
	for w in (h[2] as WeaponManager).in_flight:
		if w.intercept_target == torp:
			round_out = w
	assert_true(round_out != null and round_out.spec.is_torpedo(), "it runs out through the water to the torpedo")
	_cleanup(h)


func test_paket_nk_is_not_fired_at_a_missile() -> void:
	var paket := DataDB.weapon("paket_nk")
	var missile := Weapon.new()
	missile.spec = DataDB.weapon("rgm_84_harpoon")
	assert_true(not AirDefence._can_intercept(paket, missile), "an anti-torpedo round is no use in the air")
	var torpedo := Weapon.new()
	torpedo.spec = _torpedo_spec()
	assert_true(AirDefence._can_intercept(paket, torpedo))


func test_the_decoy_odds_follow_the_torpedos_resistance() -> void:
	var hull := _hull(true, 0, 0.3)
	var torp := _torpedo_spec()
	assert_near(TorpedoDefence.decoy_chance(hull, torp), 0.3 / 0.7, 1e-6)
	torp.soft_kill_resistance = 1.5
	assert_near(TorpedoDefence.decoy_chance(hull, torp), 0.2, 1e-6, "a torpedo with better counter-countermeasures is harder to fool")


func test_which_navies_fit_what() -> void:
	for id in ["usn_ddg_arleigh_burke_iia", "usn_ddg_burke_iii", "usn_cg_ticonderoga", "usn_cvn_nimitz", "usn_cvn_ford", "usn_lha_america", "usn_lpd_san_antonio", "cw90_perry", "cw90_spruance", "cw90_ticonderoga", "cw90_nimitz"]:
		var p := DataDB.platform(id)
		assert_true(p != null and p.torpedo_decoy == "AN/SLQ-25 Nixie" and p.towed_torpedo_decoy, "%s streams Nixie" % id)
	for id in ["rn_ddg_type45", "rn_ffg_type26"]:
		var p := DataDB.platform(id)
		assert_true(p.towed_torpedo_decoy and p.torpedo_decoy_count == 16, "%s: Sonar 2170, a towed body and sixteen expendables" % id)
	assert_eq(DataDB.platform("fra_ffg_fremm").torpedo_decoy, "CANTO")
	for id in ["rfn_ffg_admiral_gorshkov", "rfn_fsg_steregushchiy"]:
		assert_true(DataDB.platform(id).weapon_loadout.has("paket_nk"), "%s carries Paket-NK" % id)
	# A submarine's countermeasures are acoustic; it carries no chaff that matters under water.
	for p: PlatformSpec in DataDB.all_platforms():
		if p.domain != "subsurface":
			continue
		assert_eq(p.decoy_count, 0, "%s carries no chaff" % p.id)
		if p.id in ["cw90_dolphin", "cw90_nr1", "cw90_mystic", "us_hov_alvin"]:
			assert_true(p.weapon_loadout.is_empty(), "%s is an unarmed research or rescue vessel" % p.id)
			assert_eq(p.torpedo_decoy_count, 0, p.id)
		elif p.id != "irn_ssm_ghadir":
			assert_true(p.torpedo_decoy_count > 0 and p.torpedo_decoy_effectiveness > 0.0, "%s has countermeasure canisters" % p.id)


func test_the_defence_board_says_what_a_ship_has_against_a_torpedo() -> void:
	var says := func(ship: Unit, range_nm := 1.2) -> String:
		var h := _harness([ship])
		_homing(h, ship, Vector2(0.0, range_nm))
		var short: String = DefenceAnswer.force(h[0], h[1], h[2], (h[1] as ThreatManager).reports("BLUE")[0], ship, 0.0)["state"] + " " \
				+ DefenceAnswer.force(h[0], h[1], h[2], (h[1] as ThreatManager).reports("BLUE")[0], ship, 0.0)["short"]
		_cleanup(h)
		return short
	assert_eq(says.call(_ship(_hull(false, 0))), "blocked EVADE", "nothing but her speed")
	assert_eq(says.call(_ship(_hull(true, 0))), "ready DECOY")
	assert_eq(says.call(_ship(_hull(false, 2)), 2.8), "queued DECOY", "too far off yet")
	var by_hand := _ship(_hull(false, 2))
	by_hand.auto_countermeasures = false
	assert_eq(says.call(by_hand), "awaiting DECOY ON ORDER", "on manual countermeasures it is the commander's to give")
	var ship := _ship(_hull(false, 0))
	var paket := DataDB.weapon("paket_nk")
	ship.weapons.append(paket)
	ship.magazines[paket.id] = 8
	assert_eq(says.call(ship), "ready ATT")
	assert_eq(says.call(ship, 1.8), "queued ATT", "judged by her own round's reach, not the decoys'")
	ship.magazines[paket.id] = 0
	assert_eq(says.call(ship), "blocked EVADE", "an empty magazine is no answer")


func test_paket_nk_is_not_fired_through_land() -> void:
	# The terrain grid is a mile to the cell, so the land has to be wider than that to register.
	Terrain.load_from({"terrain": {"land": [{"id": "test_headland", "name": "Test Headland", "elevation_m": 10.0, "points_nm": [[-3, 0.15], [3, 0.15], [3, 1.4], [-3, 1.4]]}]}})
	var ship := _ship(_hull())
	var paket := DataDB.weapon("paket_nk")
	ship.weapons.append(paket)
	ship.magazines[paket.id] = 8
	var h := _harness([ship])
	_homing(h, ship, Vector2(0.0, 1.55))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(ship.magazine_count(paket.id), 8, "a round cannot run through the headland to a torpedo heard beyond it")
	Terrain.clear()
	_cleanup(h)


func test_only_expendable_decoys_count_as_spent() -> void:
	var ship := _ship(_hull(true, 4, 10.0))
	var h := _harness([ship], _lucky_seed())
	var spent: Array = [0]
	(h[2] as WeaponManager).decoys_spent.connect(func(_u: Unit, n: int) -> void: spent[0] += n)
	var torp := _homing(h, ship, Vector2(0.0, 1.5))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 0.0)
	assert_eq(torp.decoyed_by, ship, "decoyed")
	assert_eq(spent[0], 0, "the towed body did it, and nothing was used up")
	var second := _ship(_hull(false, 4, 0.0))
	var h2 := _harness([second])
	var spent2: Array = [0]
	(h2[2] as WeaponManager).decoys_spent.connect(func(_u: Unit, n: int) -> void: spent2[0] += n)
	_homing(h2, second, Vector2(0.0, 1.0))
	TorpedoDefence.run_cycle(h2[0], h2[1], h2[2], 0.0)
	assert_eq(spent2[0], 1, "an expendable that failed was still spent")
	_cleanup(h)
	_cleanup(h2)


func test_the_ai_keeps_paket_nk_rounds_back_for_torpedoes() -> void:
	var ship := _ship(_hull())
	var paket := DataDB.weapon("paket_nk")
	var harpoon := DataDB.weapon("rgm_84_harpoon")
	ship.weapons.append(paket)
	ship.weapons.append(harpoon)
	ship.magazines[paket.id] = 8
	ship.magazines[harpoon.id] = 8
	assert_eq(AIController._offensive_rounds(ship, paket), 8 - AIController.ANTI_TORPEDO_RESERVE)
	assert_eq(AIController._offensive_rounds(ship, harpoon), 8, "a weapon that cannot stop a torpedo keeps nothing back")
	ship.magazines[paket.id] = AIController.ANTI_TORPEDO_RESERVE
	assert_true(AIController._offensive_rounds(ship, paket) <= 0, "the last rounds are for defence")


func test_an_anti_torpedo_round_is_not_a_submarine_datum() -> void:
	var ship := _ship(_hull(), Vector2.ZERO, 15.0, "RED")
	var h := _harness([ship])
	var ai := AIController.new()
	ai.faction = "BLUE"
	ai.threat_manager = h[1]
	var listener := _ship(_hull(), Vector2(0.0, 3.0))
	var round_out := Weapon.new()
	round_out.id = 900
	round_out.spec = DataDB.weapon("paket_nk")
	round_out.faction = "RED"
	round_out.position = Vector2(0.0, 1.0)
	round_out.intercept_target = Weapon.new()
	(h[1] as ThreatManager).mark_detected("BLUE", round_out, 0.0, listener)
	var b := {}
	ai._note_torpedo_datum(listener, b, 10.0)
	assert_true(not b.has("last_contact"), "it says where a surface ship is, not a submarine")
	var torp := _homing(h, listener, Vector2(0.0, 2.0))
	(h[1] as ThreatManager).mark_detected("BLUE", torp, 10.0, listener)
	ai._note_torpedo_datum(listener, b, 10.0)
	assert_eq(b.get("last_contact"), torp.position, "a torpedo running at us is")
	ai.free()
	_cleanup(h)
