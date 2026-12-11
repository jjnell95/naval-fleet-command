extends TestCase
## Aircraft survivability: the hit model for a guided round at an aircraft, term by term; a salvo
## as one pass; the graded outcomes of a hit and what each costs in repair; the break every
## aircraft flies by itself, on every kind of task, and the switch that tells it to press on;
## expendables and their reload; the launch warning; and every new field through a save.

const HORNET := "usn_fighter_fa18e"
const SEAHAWK := "usn_helo_mh60r"
const POSEIDON := "usn_mpa_p8a"
const SCANEAGLE := "usn_uas_scaneagle"
const SM2 := "sm2_family"
const HHQ9 := "pla_hhq9b"
const SIDEWINDER := "aim9x_air"
const AMRAAM := "aim120_family"
const MISTRAL := "mistral_naval"
const PASSAGE := "res://data/scenarios/northern_passage.json"
const BASTION := "res://data/scenarios/aegis_bastion.json"


func _aircraft(platform: String, pos := Vector2.ZERO, faction := "BLUE") -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(platform)
	u.faction = faction
	u.callsign = "%s %s" % [faction, platform]
	u.position = pos
	u.health = u.spec.health
	u.decoys = u.spec.decoy_count
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = u.spec.cruise_altitude_m
	u.ordered_altitude_m = u.altitude_m
	u.speed_kn = u.spec.cruise_speed_kn
	u.ordered_speed_kn = u.speed_kn
	u.fuel_s = u.spec.endurance_s
	for sid: String in u.spec.sensor_ids:
		var sensor := DataDB.sensor(sid)
		if sensor != null:
			u.sensors.append(sensor)
	for wid: String in u.spec.weapon_loadout:
		var weapon := DataDB.weapon(wid)
		if weapon != null:
			u.weapons.append(weapon)
			u.magazines[wid] = int(u.spec.weapon_loadout[wid])
	return u


## An airframe written here, so a term can be tested with nothing else varying.
func _airframe(kind: String, turn := 7.0) -> Unit:
	var u := Unit.new()
	u.spec = PlatformSpec.new()
	u.spec.id = "test_" + kind
	u.spec.domain = "air"
	u.spec.air_target_class = kind
	u.spec.defensive_aids = 0.0
	u.spec.max_speed_kn = 150.0 if kind == "rotary" else 1000.0
	u.spec.cruise_speed_kn = 100.0 if kind == "rotary" else 480.0
	u.spec.can_hover = kind == "rotary"
	u.spec.turn_rate_deg_s = turn
	u.spec.accel_kn_s = 6.0
	u.spec.health = 30.0
	u.spec.altitude_rate_m_s = 30.0
	u.spec.max_altitude_m = 12000.0
	u.health = 30.0
	u.faction = "BLUE"
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = 8000.0
	u.ordered_altitude_m = 8000.0
	u.speed_kn = u.spec.cruise_speed_kn
	return u


func _sam(guidance := "fire_control_directed", range_nm := 40.0) -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_sam"
	w.type = "sam"
	w.guidance = guidance
	w.profile = "high"
	w.target_types = PackedStringArray(["air"])
	w.max_range_nm = range_nm
	w.min_range_nm = 1.0
	w.speed_kn = 2000.0
	w.seeker_range_nm = 5.0
	w.base_pk = 0.5
	w.damage = 40.0
	return w


## A break flown long enough to count, on its evasion course, against a round on `bearing`.
func _breaking(u: Unit, heading: float, mode := "beam") -> Unit:
	u.heading_deg = heading
	u.evasion_course_deg = heading
	u.evasion_mode = mode
	u.evasion_remaining_s = 5.0
	u.evasion_elapsed_s = 30.0
	return u


# --- The hit model, term by term ----------------------------------------------------------------

func test_the_target_term_puts_fighters_hardest_helicopters_and_drones_between_and_big_aircraft_easiest() -> void:
	var sam := _sam()
	var by_kind := {}
	for kind: String in ["fighter", "rotary", "small", "large"]:
		var terms := Combat.air_hit_terms(sam, _airframe(kind), 10.0)
		by_kind[kind] = float(terms["type"])
		assert_near(float(terms["rating"]), 0.5, 1e-6, "the weapon's rating is its own term")
		assert_near(float(terms["pk"]), 0.5 * by_kind[kind], 1e-6, "nothing else acts on a sound, unaware target well inside reach")
	assert_true(by_kind["fighter"] < by_kind["small"] and by_kind["small"] < by_kind["large"], str(by_kind))
	assert_true(by_kind["fighter"] < by_kind["rotary"] and by_kind["rotary"] < by_kind["large"], str(by_kind))


func test_the_derived_kind_of_airframe_follows_the_catalogue_entry_and_a_stored_one_overrides_it() -> void:
	assert_eq(DataDB.platform(HORNET).air_class(), "fighter")
	assert_eq(DataDB.platform(SEAHAWK).air_class(), "rotary")
	assert_eq(DataDB.platform(POSEIDON).air_class(), "large")
	assert_eq(DataDB.platform(SCANEAGLE).air_class(), "small")
	assert_eq(DataDB.platform("usn_aew_e2d").air_class(), "large")
	assert_eq(DataDB.platform("rfn_bomber_tu22m3").air_class(), "large", "a fast bomber is still a bomber")
	assert_eq(DataDB.platform("usn_ddg_arleigh_burke_iia").air_class(), "", "a ship is none of them")
	var stored := PlatformSpec.new()
	stored.domain = "air"
	stored.health = 40.0
	stored.max_speed_kn = 300.0
	assert_eq(stored.air_class(), "large")
	stored.air_target_class = "fighter"
	assert_eq(stored.air_class(), "fighter")


func test_the_energy_term_falls_with_the_reach_already_flown_and_with_a_target_that_is_opening() -> void:
	var sam := _sam()
	var jet := _airframe("fighter")
	jet.speed_kn = 900.0
	jet.heading_deg = 0.0
	var early := float(Combat.air_hit_terms(sam, jet, 10.0, 180.0)["energy"])
	var half := float(Combat.air_hit_terms(sam, jet, sam.max_range_nm * Combat.AIR_ENERGY_FULL_SHARE, 180.0)["energy"])
	var late := float(Combat.air_hit_terms(sam, jet, 34.0, 180.0)["energy"])
	var spent := float(Combat.air_hit_terms(sam, jet, 40.0, 180.0)["energy"])
	assert_near(early, 1.0, 1e-6, "all of it early in the flight")
	assert_near(half, 1.0, 1e-6)
	assert_true(late < 1.0 and spent < late, "less and less after the motor is out: %.2f %.2f" % [late, spent])
	assert_near(spent, Combat.AIR_ENERGY_AT_REACH, 1e-6, "meeting the round head-on at its limit")
	# The same jet running straight down the round's course.
	var chased := float(Combat.air_hit_terms(sam, jet, 40.0, 0.0)["energy"])
	assert_near(chased, Combat.AIR_ENERGY_AT_REACH * (1.0 - Combat.AIR_OPENING_LOSS), 1e-6, "a tail chase at the limit costs it more")
	assert_near(float(Combat.air_hit_terms(sam, jet, 10.0, 0.0)["energy"]), 1.0, 1e-6, "a round with its motor burning overhauls a runner at no cost")
	# A helicopter's hundred knots hardly troubles it, and a big aircraft cannot make it pay in full.
	var helo := _airframe("rotary")
	helo.speed_kn = 140.0
	assert_true(float(Combat.air_hit_terms(sam, helo, 40.0, 0.0)["energy"]) > chased)
	var big := _airframe("large")
	big.speed_kn = 900.0
	assert_true(float(Combat.air_hit_terms(sam, big, 40.0, 0.0)["energy"]) > chased, "a round short of energy still flies into something big")
	assert_near(float(Combat.air_hit_terms(sam, jet, -1.0)["energy"]), 1.0, 1e-6, "an unknown flight costs nothing")


func test_a_completed_break_is_worth_a_real_reduction_for_a_fighter_and_less_for_a_big_aircraft() -> void:
	var sam := _sam()
	var jet := _breaking(_airframe("fighter"), 90.0)
	# The round arrives from due north (it flies south): the jet has it abeam.
	var factor := float(Combat.air_hit_terms(sam, jet, 10.0, 180.0)["manoeuvre"])
	assert_true(factor >= 0.45 and factor <= 0.6, "a fighter's completed beam: %.2f" % factor)
	assert_near(factor, 1.0 - DefensiveResponse.air_break_benefit(jet.spec), 1e-6)
	jet.speed_kn = 200.0
	assert_near(float(Combat.air_hit_terms(sam, jet, 10.0, 180.0)["manoeuvre"]), factor, 1e-6, "no speed-over-top-speed term")
	var big := _breaking(_airframe("large", 3.0), 90.0)
	var big_factor := float(Combat.air_hit_terms(sam, big, 10.0, 180.0)["manoeuvre"])
	assert_true(big_factor > factor + 0.15 and big_factor < 1.0, "a big aircraft gains less: %.2f" % big_factor)
	var agile := _breaking(_airframe("fighter", 9.0), 90.0)
	var sluggish := _breaking(_airframe("fighter", 5.0), 90.0)
	assert_true(DefensiveResponse.evasion_factor(agile, sam, 0.0) < DefensiveResponse.evasion_factor(sluggish, sam, 0.0), "the quicker turner gains more")
	for fighter: Unit in [agile, sluggish]:
		var f := DefensiveResponse.evasion_factor(fighter, sam, 0.0)
		assert_true(f >= 0.45 and f <= 0.65, "%.2f" % f)


func test_the_break_counts_by_geometry_at_the_rounds_arrival_and_not_at_once() -> void:
	var sam := _sam()
	var jet := _breaking(_airframe("fighter"), 90.0)
	var abeam := DefensiveResponse.evasion_factor(jet, sam, 0.0)
	assert_near(DefensiveResponse.evasion_factor(jet, sam, 90.0), 1.0, 1e-6, "nose on to the round it is worth nothing")
	var astern := DefensiveResponse.evasion_factor(jet, sam, 270.0)
	assert_true(astern > abeam and astern < 1.0, "a straight tail chase is worth a share of it: %.2f" % astern)
	assert_near(1.0 - astern, (1.0 - abeam) * DefensiveResponse.AIR_DRAG_SHARE, 1e-6)
	# The moment it starts it is worth nothing, and its whole share once it has been flown a while.
	jet.evasion_elapsed_s = 0.0
	assert_near(DefensiveResponse.evasion_factor(jet, sam, 0.0), 1.0, 1e-6, "no immunity at the press of a button")
	jet.evasion_elapsed_s = DefensiveResponse.AIR_BREAK_SETTLE_S * 0.5
	assert_near(1.0 - DefensiveResponse.evasion_factor(jet, sam, 0.0), (1.0 - abeam) * 0.5, 1e-6)
	jet.evasion_remaining_s = 0.0
	assert_near(DefensiveResponse.evasion_factor(jet, sam, 0.0), 1.0, 1e-6, "an aircraft that is not breaking gets nothing for crossing")
	# With no bearing given, it is measured by the turn onto the evasion course.
	var turning := _breaking(_airframe("fighter"), 0.0)
	turning.evasion_course_deg = 90.0
	assert_near(DefensiveResponse.evasion_factor(turning, sam), 1.0, 1e-6)
	turning.heading_deg = 90.0
	assert_near(DefensiveResponse.evasion_factor(turning, sam), abeam, 1e-6)
	var gun := WeaponSpec.new()
	gun.type = "gun"
	assert_near(DefensiveResponse.evasion_factor(jet, gun, 0.0), 1.0, 1e-6)


func test_defensive_aids_matter_most_against_radar_and_least_against_an_imaging_seeker() -> void:
	var jet := _airframe("fighter")
	jet.spec.defensive_aids = 0.2
	var radar := float(Combat.air_hit_terms(_sam("fire_control_directed"), jet, 10.0)["aids"])
	var active := float(Combat.air_hit_terms(_sam("active_radar"), jet, 10.0)["aids"])
	var heat := float(Combat.air_hit_terms(_sam("infrared_homing"), jet, 10.0)["aids"])
	var imaging := float(Combat.air_hit_terms(_sam("imaging_infrared"), jet, 10.0)["aids"])
	assert_near(radar, 0.8, 1e-6)
	assert_near(active, 0.8, 1e-6)
	assert_true(radar < heat and heat < imaging and imaging < 1.0, "%.2f %.2f %.2f" % [radar, heat, imaging])
	var hardened := _sam()
	hardened.soft_kill_resistance = 2.0
	assert_near(float(Combat.air_hit_terms(hardened, jet, 10.0)["aids"]), 0.9, 1e-6, "a weapon's resistance to countermeasures divides it")
	jet.spec.defensive_aids = 5.0
	assert_near(float(Combat.air_hit_terms(_sam(), jet, 10.0)["aids"]), 1.0 - Combat.AIR_AIDS_MOST, 1e-6)


func test_the_derived_aids_rating_and_warning_receiver_follow_the_fit() -> void:
	var hornet := DataDB.platform(HORNET)
	var growler := DataDB.platform("usn_ea_ea18g")
	var stealth := DataDB.platform("usn_fighter_f35c")
	var legacy := DataDB.platform("cw90_f14a")
	assert_true(hornet.defensive_aids_rating() > 0.0 and hornet.defensive_aids_rating() <= 0.25)
	assert_true(growler.defensive_aids_rating() > hornet.defensive_aids_rating(), "an electronic-attack aircraft has the best")
	assert_true(stealth.defensive_aids_rating() > hornet.defensive_aids_rating(), "a small return leaves a jammer less to hide")
	assert_true(legacy.defensive_aids_rating() < hornet.defensive_aids_rating(), "a 1990 suite is worth less")
	assert_true(DataDB.platform(SEAHAWK).defensive_aids_rating() < hornet.defensive_aids_rating())
	assert_eq(DataDB.platform(SCANEAGLE).defensive_aids_rating(), 0.0, "a small drone has none")
	assert_eq(DataDB.platform("usn_transport_c2a").defensive_aids_rating(), 0.0, "nor an airframe with no expendables")
	assert_true(hornet.has_warning_receiver())
	assert_true(not DataDB.platform(SCANEAGLE).has_warning_receiver())
	assert_true(not DataDB.platform("usn_transport_c2a").has_warning_receiver())
	assert_true(not DataDB.platform("usn_ddg_arleigh_burke_iia").has_warning_receiver(), "the launch warning is an aircraft's")
	var stored := PlatformSpec.new()
	stored.domain = "air"
	stored.decoy_count = 0
	assert_true(not stored.has_warning_receiver())
	stored.warning_receiver = 1
	stored.defensive_aids = 0.17
	assert_true(stored.has_warning_receiver(), "the stored answer overrides")
	assert_near(stored.defensive_aids_rating(), 0.17, 1e-6)


func test_low_altitude_clutter_costs_a_radar_guided_round_and_not_a_heat_seeker() -> void:
	var jet := _airframe("fighter")
	var command := _sam("fire_control_directed")
	var active := _sam("active_radar")
	var heat := _sam("infrared_homing")
	jet.altitude_m = 8000.0
	for spec: WeaponSpec in [command, active, heat]:
		assert_near(float(Combat.air_hit_terms(spec, jet, 10.0)["clutter"]), 1.0, 1e-6, "none at height")
	jet.altitude_m = 60.0
	assert_near(float(Combat.air_hit_terms(command, jet, 10.0)["clutter"]), Combat.AIR_CLUTTER_ILLUMINATED, 1e-6)
	assert_near(float(Combat.air_hit_terms(active, jet, 10.0)["clutter"]), Combat.AIR_CLUTTER_ACTIVE_SEEKER, 1e-6)
	assert_near(float(Combat.air_hit_terms(heat, jet, 10.0)["clutter"]), 1.0, 1e-6)
	jet.altitude_m = (Combat.AIR_CLUTTER_FLOOR_M + Combat.AIR_CLUTTER_CEILING_M) * 0.5
	var between := float(Combat.air_hit_terms(command, jet, 10.0)["clutter"])
	assert_true(between > Combat.AIR_CLUTTER_ILLUMINATED and between < 1.0, "it fades out with height")
	var helo := _airframe("rotary")
	helo.altitude_m = 20.0
	helo.speed_kn = 60.0
	assert_near(float(Combat.air_hit_terms(command, helo, 10.0)["clutter"]), Combat.AIR_CLUTTER_ILLUMINATED * Combat.AIR_CLUTTER_SLOW, 1e-6, "a slow target down there has no speed to be told from the sea by")


func test_the_chance_is_the_product_of_its_terms_within_the_limits() -> void:
	var sam := _sam()
	var jet := _breaking(_airframe("fighter"), 90.0)
	jet.spec.defensive_aids = 0.15
	jet.altitude_m = 80.0
	var terms := Combat.air_hit_terms(sam, jet, 36.0, 180.0)
	var product := 1.0
	for term: String in ["rating", "type", "energy", "manoeuvre", "aids", "clutter"]:
		assert_true(terms.has(term), term)
		product *= float(terms[term])
	assert_near(float(terms["pk"]), product, 1e-6)
	assert_near(Combat.hit_probability(sam, jet, 36.0, false, 180.0), product, 1e-6, "the roll uses the same figure")
	var sure := _sam()
	sure.base_pk = 5.0
	assert_near(Combat.air_hit_probability(sure, _airframe("large"), 1.0), Combat.AIR_PK_MAX, 1e-6, "no shot is certain")
	var hopeless := _sam()
	hopeless.base_pk = 0.001
	assert_near(Combat.air_hit_probability(hopeless, jet, 40.0, 180.0), Combat.AIR_PK_MIN, 1e-6, "and none is hopeless")


func test_the_chance_against_the_catalogues_aircraft_sits_in_the_intended_bands() -> void:
	for wid: String in [SM2, HHQ9, AMRAAM, "essm_family", "aster30_family", "shtil1", "pla_pl15", "r77_family"]:
		var spec := DataDB.weapon(wid)
		var hornet := _aircraft(HORNET)
		var unaware := Combat.air_hit_probability(spec, hornet, spec.max_range_nm * 0.3, 180.0)
		assert_true(unaware >= 0.35 and unaware <= 0.75, "%s at an unalerted fighter well inside reach: %.2f" % [wid, unaware])
		_breaking(hornet, 90.0)
		var mid := Combat.air_hit_probability(spec, hornet, spec.max_range_nm * 0.5, 180.0)
		assert_true(mid >= 0.2 and mid <= 0.45, "%s at a breaking fighter mid-envelope: %.2f" % [wid, mid])
		var edge := Combat.air_hit_probability(spec, hornet, spec.max_range_nm * 0.95, 180.0)
		assert_true(edge >= 0.08 and edge <= 0.3, "%s at a breaking fighter near the edge of reach: %.2f" % [wid, edge])
		var poseidon := _aircraft(POSEIDON)
		var big := Combat.air_hit_probability(spec, poseidon, spec.max_range_nm * 0.5, 180.0)
		assert_true(big >= 0.4 and big <= 0.85, "%s at a patrol aircraft: %.2f" % [wid, big])
		assert_true(big > unaware, "%s: the big aircraft is the easier target" % wid)
	var heat := DataDB.weapon(SIDEWINDER)
	assert_true(Combat.air_hit_probability(heat, _aircraft(HORNET), 2.0, 180.0) <= 0.85)


func test_a_close_in_burst_and_gunfire_are_not_missiles() -> void:
	var burst := WeaponSpec.new()
	burst.type = "ciws"
	burst.guidance = "radar_directed"
	burst.target_types = PackedStringArray(["air", "missile"])
	burst.max_range_nm = 1.2
	burst.base_pk = 0.4
	var jet := _airframe("fighter")
	jet.spec.defensive_aids = 0.3
	jet.altitude_m = 50.0
	var terms := Combat.air_hit_terms(burst, jet, 1.2, 0.0)
	assert_near(float(terms["energy"]), 1.0, 1e-6)
	assert_near(float(terms["aids"]), 1.0, 1e-6)
	assert_near(float(terms["clutter"]), 1.0, 1e-6)
	assert_near(float(terms["pk"]), 0.4 * float(Combat.AIR_CLASS_FACTOR["fighter"]), 1e-6)
	var gun := WeaponSpec.new()
	gun.type = "gun"
	gun.max_range_nm = 10.0
	gun.base_pk = 0.5
	assert_true(Combat.hit_probability(gun, jet, 5.0) < 0.1, "gunfire at a jet keeps its own falling-off with range and speed")


func test_the_no_escape_floor_is_low_enough_that_a_runner_is_not_shot_at_for_nothing() -> void:
	assert_true(Combat.AIR_ESCAPE_FLOOR <= 0.4, "was 0.6")
	var sam := DataDB.weapon(HHQ9)
	var runner := Track.new()
	runner.domain = "air"
	runner.position = Vector2(0, 60)
	runner.has_kinematics = true
	runner.speed_kn = 950.0
	runner.course_deg = 0.0  # straight away from a shooter at the origin
	var reach := Combat.air_no_escape_range_nm(sam, runner, Vector2.ZERO)
	assert_true(reach < 60.0, "a jet running at 950 kn from 60 nm is beyond what the round can run down: %.1f" % reach)
	runner.course_deg = 180.0
	assert_true(Combat.air_no_escape_range_nm(sam, runner, Vector2.ZERO) > 60.0, "the same jet coming in is not")


# --- A salvo is one pass ------------------------------------------------------------------------

func _round_at(target: Unit, spec: WeaponSpec, id := 1) -> Weapon:
	var w := Weapon.new()
	w.id = id
	w.spec = spec
	w.faction = "RED" if target.faction == "BLUE" else "BLUE"
	w.acquired = target
	w.phase = Weapon.Phase.TERMINAL
	w.position = target.position + Vector2(0, 1)
	w.heading_deg = 180.0
	return w


func _certain(damage := 40.0) -> WeaponSpec:
	var spec := _sam()
	spec.base_pk = 5.0  # clamped to the model's ceiling; the roll is forced with the seed below
	spec.damage = damage
	return spec


## Seeds a generator so that its next draw falls in [low, high).
func _next_draw(rng: RandomNumberGenerator, low: float, high: float) -> void:
	var probe := RandomNumberGenerator.new()
	for candidate in range(1, 100000):
		probe.seed = candidate
		var draw := probe.randf()
		if draw >= low and draw < high:
			rng.seed = candidate
			return


## A weapon manager whose next hit roll succeeds.
func _wm() -> WeaponManager:
	var wm := WeaponManager.new()
	_next_draw(wm.rng, 0.0, 0.02)
	return wm


func test_the_partner_round_of_a_salvo_belongs_to_the_pass_that_has_already_hit() -> void:
	var wm := _wm()
	var jet := _airframe("fighter")
	var outcomes := []
	wm.aircraft_hit.connect(func(_a: Unit, _s: WeaponSpec, outcome: int) -> void: outcomes.append(outcome))
	var impacts := []
	wm.weapon_impact.connect(func(_f: String, _s: WeaponSpec, _t: Unit, hit: bool) -> void: impacts.append(hit))
	# A light warhead, and a draw that leaves the jet flying.
	var spec := _certain(3.0)
	_next_draw(Damage.rng, 0.9, 0.99)
	wm.now_s = 100.0
	var first := _round_at(jet, spec, 1)
	wm._resolve_impact(first)
	assert_eq(first.dead_reason, "HIT")
	assert_true(first.roll_pk > 0.0, "the chance it was rolled against is on the round")
	assert_true(jet.alive and jet.air_damage != Unit.AirDamage.NONE)
	assert_near(jet.air_pass_until_s, 100.0 + WeaponManager.AIR_PASS_WINDOW_S, 1e-6)
	var state := jet.air_damage
	var health := jet.health
	# Its partner, two seconds behind: the same pass, already resolved.
	wm.now_s = 102.0
	var partner := _round_at(jet, spec, 2)
	wm._resolve_impact(partner)
	assert_eq(partner.dead_reason, "MISS")
	assert_true(partner.same_pass)
	assert_near(partner.roll_pk, -1.0, 1e-6, "it never rolled")
	assert_eq(jet.air_damage, state)
	assert_near(jet.health, health, 1e-6)
	assert_eq(outcomes.size(), 1, "one pass, one outcome")
	assert_eq(impacts, [true, false])
	# A later pass is judged on the state the first left.
	wm.now_s = 100.0 + WeaponManager.AIR_PASS_WINDOW_S + 1.0
	_next_draw(wm.rng, 0.0, 0.02)
	var later := _round_at(jet, spec, 3)
	wm._resolve_impact(later)
	assert_eq(later.dead_reason, "HIT")
	assert_true(not later.same_pass)
	assert_eq(outcomes.size(), 2)
	assert_true(not jet.alive or jet.air_damage == Unit.AirDamage.MISSION_KILL, "a second pass never leaves it better than a mission kill")
	wm.free()


func test_a_round_that_misses_leaves_its_partner_its_own_chance() -> void:
	var wm := WeaponManager.new()
	var jet := _airframe("fighter")
	var spec := _sam()
	spec.base_pk = 0.0001
	_next_draw(wm.rng, 0.5, 0.9)
	wm.now_s = 50.0
	var first := _round_at(jet, spec, 1)
	wm._resolve_impact(first)
	assert_eq(first.dead_reason, "MISS")
	assert_true(jet.air_pass_until_s < 0.0, "a miss opens no pass")
	var partner := _round_at(jet, _certain(3.0), 2)
	_next_draw(wm.rng, 0.0, 0.02)
	wm.now_s = 52.0
	wm._resolve_impact(partner)
	assert_eq(partner.dead_reason, "HIT", "two rounds are two chances of one hit")
	wm.free()


func test_gunfire_and_ships_are_outside_the_pass_rule() -> void:
	var wm := _wm()
	var jet := _airframe("fighter")
	jet.air_pass_until_s = 1000.0
	var shell := WeaponSpec.new()
	shell.type = "gun"
	shell.base_pk = 50.0
	shell.max_range_nm = 10.0
	shell.damage = 3.0
	jet.speed_kn = 0.0
	wm.now_s = 10.0
	var round := _round_at(jet, shell)
	wm._resolve_impact(round)
	assert_eq(round.dead_reason, "HIT", "a shell is not a partner round")
	assert_near(jet.health, 27.0, 1e-6, "and it wears the airframe down as it always did")
	assert_eq(jet.air_damage, Unit.AirDamage.NONE)
	var ship := Unit.new()
	ship.spec = PlatformSpec.new()
	ship.spec.domain = "surface"
	ship.spec.health = 100.0
	ship.health = 100.0
	ship.air_pass_until_s = 1000.0
	var asm := _certain(10.0)
	asm.type = "asm"
	asm.base_pk = 0.99
	_next_draw(wm.rng, 0.0, 0.02)
	var at_ship := _round_at(ship, asm)
	wm._resolve_impact(at_ship)
	assert_eq(at_ship.dead_reason, "HIT")
	assert_near(ship.health, 90.0, 1e-6)
	wm.free()


# --- Graded outcomes ----------------------------------------------------------------------------

func test_a_big_area_defence_round_is_far_more_lethal_than_a_short_range_one() -> void:
	var hornet := _aircraft(HORNET)
	var big := Damage.air_hit_odds(hornet, DataDB.weapon(HHQ9))
	var small := Damage.air_hit_odds(hornet, DataDB.weapon(MISTRAL))
	var heat := Damage.air_hit_odds(hornet, DataDB.weapon(SIDEWINDER))
	for odds: Dictionary in [big, small, heat]:
		assert_near(float(odds["shot_down"]) + float(odds["mission_kill"]) + float(odds["damaged"]), 1.0, 1e-6)
	assert_true(float(big["shot_down"]) >= 0.5, "an area-defence round destroys most of what it hits: %.2f" % float(big["shot_down"]))
	assert_true(float(small["shot_down"]) <= 0.4, "a short-range one cripples more than it kills: %.2f" % float(small["shot_down"]))
	assert_true(float(big["shot_down"]) > float(small["shot_down"]) * 1.7)
	assert_true(float(small["damaged"]) > float(big["damaged"]))
	assert_true(float(heat["shot_down"]) < float(big["shot_down"]))
	# The same round against a tougher airframe.
	var bomber := _aircraft("rfn_bomber_tu22m3")
	assert_true(float(Damage.air_hit_odds(bomber, DataDB.weapon(HHQ9))["shot_down"]) < float(big["shot_down"]))


func test_an_air_to_air_missile_carries_a_smaller_warhead_than_its_listed_damage() -> void:
	var amraam := DataDB.weapon(AMRAAM)
	var hhq9 := DataDB.weapon(HHQ9)
	assert_eq(amraam.type, "aam")
	assert_near(amraam.damage_to_airframe(), amraam.damage * WeaponSpec.AAM_AIRFRAME_SHARE, 1e-6, "derived for an air-to-air missile")
	assert_near(hhq9.damage_to_airframe(), hhq9.damage, 1e-6, "a surface-to-air missile's is its damage")
	# The catalogue lists the two alike; against an airframe they are not.
	var hornet := _aircraft(HORNET)
	var from_the_air := float(Damage.air_hit_odds(hornet, amraam)["shot_down"])
	var from_the_ship := float(Damage.air_hit_odds(hornet, hhq9)["shot_down"])
	assert_true(from_the_air < from_the_ship - 0.1, "%.2f against %.2f" % [from_the_air, from_the_ship])
	assert_true(from_the_air >= 0.25 and from_the_air <= 0.45, "a beyond-visual-range hit destroys a fighter rather more than one time in three: %.2f" % from_the_air)
	assert_true(float(Damage.air_hit_odds(hornet, DataDB.weapon(SIDEWINDER))["shot_down"]) < from_the_air, "and a dogfight missile less often still")
	# A stored figure overrides the derived one.
	var written := _sam()
	written.type = "aam"
	written.damage = 40.0
	assert_near(written.damage_to_airframe(), 28.0, 1e-6)
	written.airframe_damage = 55.0
	assert_near(written.damage_to_airframe(), 55.0, 1e-6)


func test_a_small_drone_dies_to_one_hit_of_anything() -> void:
	var drone := _aircraft(SCANEAGLE)
	assert_near(float(Damage.air_hit_odds(drone, DataDB.weapon(MISTRAL))["shot_down"]), 1.0, 1e-6)
	for seed in 12:
		Damage.rng.seed = seed
		var another := _aircraft(SCANEAGLE)
		assert_eq(Damage.apply_air_hit(another, DataDB.weapon(MISTRAL), "RED"), Damage.AIR_SHOT_DOWN)
		assert_true(not another.alive)


func test_an_airframe_already_hit_has_less_left_to_lose() -> void:
	var hornet := _aircraft(HORNET)
	var sound := Damage.air_hit_odds(hornet, DataDB.weapon(SM2))
	hornet.air_damage = Unit.AirDamage.DAMAGED
	var damaged := Damage.air_hit_odds(hornet, DataDB.weapon(SM2))
	hornet.air_damage = Unit.AirDamage.MISSION_KILL
	var crippled := Damage.air_hit_odds(hornet, DataDB.weapon(SM2))
	assert_true(float(damaged["shot_down"]) > float(sound["shot_down"]))
	assert_true(float(crippled["shot_down"]) > float(damaged["shot_down"]))
	assert_near(float(damaged["damaged"]), 0.0, 1e-6, "never merely damaged again")
	assert_near(float(crippled["damaged"]), 0.0, 1e-6)


func test_each_outcome_leaves_the_aircraft_in_its_state() -> void:
	var spec := DataDB.weapon(MISTRAL)
	var seen := {}
	for seed in 200:
		Damage.rng.seed = seed
		var jet := _aircraft(HORNET)
		var outcome := Damage.apply_air_hit(jet, spec, "RED")
		seen[outcome] = true
		assert_eq(jet.last_attacker, "RED")
		match outcome:
			Damage.AIR_SHOT_DOWN:
				assert_true(not jet.alive)
				assert_near(jet.health, 0.0, 1e-6)
			Unit.AirDamage.DAMAGED:
				assert_true(jet.alive)
				assert_eq(jet.air_damage, Unit.AirDamage.DAMAGED)
				assert_near(jet.health, jet.spec.health * Damage.AIR_HEALTH_DAMAGED, 1e-6)
				var degraded := 0
				for part: String in Unit.COMPONENTS:
					if jet.component(part) < 1.0:
						degraded += 1
						assert_true(jet.component(part) >= Damage.AIR_DAMAGED_SYSTEM.x and jet.component(part) <= Damage.AIR_DAMAGED_SYSTEM.y)
				assert_eq(degraded, 1, "flyable, with one system degraded")
				assert_true(jet.can_fire(), "it can still fight")
				assert_eq(Damage.condition_text(jet), "DAMAGED")
			Unit.AirDamage.MISSION_KILL:
				assert_true(jet.alive)
				assert_eq(jet.air_damage, Unit.AirDamage.MISSION_KILL)
				assert_near(jet.health, jet.spec.health * Damage.AIR_HEALTH_MISSION_KILL, 1e-6)
				assert_true(not jet.can_fire() or jet.component("sensors") <= Damage.AIR_MISSION_KILL_SENSORS, "weapons or sensors out")
				assert_true(jet.effective_max_speed() >= jet.spec.max_speed_kn * 0.75, "it can still get home at a fair speed")
				assert_eq(Damage.condition_text(jet), "MISSION KILL")
		if seen.size() == 3:
			break
	assert_eq(seen.size(), 3, "all three outcomes occur: %s" % str(seen.keys()))


func test_the_draw_follows_the_odds() -> void:
	var spec := DataDB.weapon(SM2)
	var odds := Damage.air_hit_odds(_aircraft(HORNET), spec)
	var counts := {Damage.AIR_SHOT_DOWN: 0, Unit.AirDamage.DAMAGED: 0, Unit.AirDamage.MISSION_KILL: 0}
	Damage.rng.seed = 4242
	var n := 2000
	for i in n:
		counts[Damage.apply_air_hit(_aircraft(HORNET), spec)] += 1
	assert_near(float(counts[Damage.AIR_SHOT_DOWN]) / n, float(odds["shot_down"]), 0.04)
	assert_near(float(counts[Unit.AirDamage.MISSION_KILL]) / n, float(odds["mission_kill"]), 0.04)
	assert_near(float(counts[Unit.AirDamage.DAMAGED]) / n, float(odds["damaged"]), 0.04)


func test_gunfire_wears_an_airframe_into_the_same_states() -> void:
	var jet := _aircraft(HORNET)
	jet.health = jet.spec.health * 0.9
	Damage.grade_air_health(jet)
	assert_eq(jet.air_damage, Unit.AirDamage.NONE, "a nick is not a state")
	jet.health = jet.spec.health * 0.6
	Damage.grade_air_health(jet)
	assert_eq(jet.air_damage, Unit.AirDamage.DAMAGED)
	jet.health = jet.spec.health * 0.2
	Damage.grade_air_health(jet)
	assert_eq(jet.air_damage, Unit.AirDamage.MISSION_KILL)
	jet.health = jet.spec.health
	Damage.grade_air_health(jet)
	assert_eq(jet.air_damage, Unit.AirDamage.MISSION_KILL, "it never lowers the state")


func test_repair_time_at_turnaround_depends_on_the_state_and_restores_it() -> void:
	var av := AviationManager.new()
	var jet := _aircraft(HORNET)
	assert_near(AviationManager.repair_time_s(jet), 0.0, 1e-6)
	jet.air_damage = Unit.AirDamage.DAMAGED
	var damaged := AviationManager.repair_time_s(jet)
	jet.air_damage = Unit.AirDamage.MISSION_KILL
	var crippled := AviationManager.repair_time_s(jet)
	assert_true(damaged >= 1200.0, "a damaged airframe is in the hangar a good while: %.0f" % damaged)
	assert_true(crippled >= damaged * 3.0, "a mission kill far longer: %.0f" % crippled)
	# Still in the hangar with the repair running: nothing is restored yet.
	jet.flight_state = Unit.FlightState.TURNAROUND
	jet.state_timer_s = 1800.0 + crippled
	jet.health = jet.spec.health * Damage.AIR_HEALTH_MISSION_KILL
	jet.components["weapons"] = 0.0
	jet.components["propulsion"] = 0.7
	jet.decoys = 0
	jet.air_pass_until_s = 500.0
	av._step_turnaround(jet, 1800.0)
	assert_eq(jet.flight_state, Unit.FlightState.TURNAROUND, "an ordinary turnaround does not make it a sortie")
	assert_eq(jet.air_damage, Unit.AirDamage.MISSION_KILL)
	assert_near(jet.component("weapons"), 0.0, 1e-6)
	av._step_turnaround(jet, crippled + 1.0)
	assert_eq(jet.flight_state, Unit.FlightState.STOWED)
	assert_eq(jet.air_damage, Unit.AirDamage.NONE)
	assert_near(jet.health, jet.spec.health, 1e-6)
	assert_near(jet.component("weapons"), 1.0, 1e-6)
	assert_near(jet.component("propulsion"), 1.0, 1e-6)
	assert_eq(jet.decoys, jet.spec.decoy_count, "chaff and flares are reloaded with the rest")
	assert_true(jet.air_pass_until_s < 0.0)
	av.free()


# --- The automatic defence ----------------------------------------------------------------------

## A unit manager, a threat picture and a weapon manager, with no simulation round them.
func _harness() -> Array:
	Terrain.clear()
	var um := UnitManager.new()
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	wm.unit_manager = um
	um.weapon_manager = wm
	return [um, tm, wm]


func _clean(h: Array) -> void:
	h[2].clear()
	h[2].free()
	h[1].free()
	h[0].free()


## A round in flight at `target` from `from`, held by the target's side as seen by the target.
func _inbound(h: Array, target: Unit, spec: WeaponSpec, from: Vector2, id := 500, flown := 0.0) -> Weapon:
	var track := Track.new()
	track.id = "T%d" % id
	track.owner_faction = "RED"
	track.truth = target
	track.domain = "air"
	track.position = target.position
	track.status = Track.Status.ACTIVE
	var w := Weapon.new()
	w.id = id
	w.spec = spec
	w.faction = "RED"
	w.target_track = track
	w.position = from
	w.heading_deg = Geo.bearing_deg(from, target.position)
	w.aim_point = target.position
	w.distance_flown_nm = flown
	h[2].in_flight.append(w)
	h[1].mark_detected(target.faction, w, 0.0, target)
	return w


func _fly(h: Array, seconds: float, per_cycle := Callable()) -> void:
	var t := 0.0
	while t < seconds:
		for i in 4:
			h[0].tick(0.25)
		DefensiveResponse.run_air_cycle(h[0], h[1])
		if per_cycle.is_valid():
			per_cycle.call()
		t += 1.0


func test_an_aircraft_on_a_plain_move_breaks_from_a_round_it_is_warned_of_and_takes_up_its_route_again() -> void:
	var h := _harness()
	var jet := _aircraft(HORNET, Vector2(0, -15))
	h[0].add_unit(jet)
	assert_true(h[0].issue_order(jet, Order.move(Vector2(0, 100))))
	var route := jet.waypoints.duplicate()
	var began := DefensiveResponse.run_air_cycle(h[0], h[1])
	assert_true(began.is_empty() and jet.evasion_remaining_s <= 0.0, "nothing inbound, nothing to break from")
	var w := _inbound(h, jet, DataDB.weapon(SM2), Vector2.ZERO)
	began = DefensiveResponse.run_air_cycle(h[0], h[1])
	assert_eq(began, [jet], "it breaks, and says so once")
	assert_true(jet.evasion_remaining_s > 0.0 and jet.evasion_automatic)
	assert_eq(jet.evasion_mode, "beam", "a round with most of its reach in hand is put on the beam")
	assert_near(absf(Geo.heading_delta(jet.evasion_course_deg, Geo.bearing_deg(jet.position, w.position))), 90.0, 1e-3)
	assert_true(jet.evasion_altitude_m >= 0.0 and jet.evasion_altitude_m < jet.altitude_m, "and it goes down")
	var height := jet.altitude_m
	_fly(h, 12.0)
	assert_true(DefensiveResponse.run_air_cycle(h[0], h[1]).is_empty(), "the break is held, not begun again")
	assert_true(jet.altitude_m < height, "descending")
	assert_true(jet.speed_kn > jet.spec.cruise_speed_kn, "at full power")
	assert_near(absf(Geo.heading_delta(jet.heading_deg, Geo.bearing_deg(jet.position, w.position))), 90.0, 12.0, "the round held abeam as its bearing moves")
	assert_true(DefensiveResponse.evasion_factor(jet, w.spec, Geo.bearing_deg(jet.position, w.position)) < 0.65, "and the break counts")
	assert_eq(jet.waypoints, route, "the route survives it")
	# The round is gone: the break lapses and the route is flown again.
	h[2].in_flight.erase(w)
	h[1].forget(w)
	_fly(h, DefensiveResponse.AIR_DEFENCE_HOLD_S + 2.0)
	assert_eq(jet.evasion_remaining_s, 0.0)
	assert_eq(jet.evasion_mode, "")
	assert_true(not jet.evasion_automatic)
	_fly(h, 40.0)
	assert_near(absf(Geo.heading_delta(jet.heading_deg, Geo.bearing_deg(jet.position, route[0]))), 0.0, 5.0, "back on its way")
	assert_true(jet.altitude_m > height - 1500.0 or jet.ordered_altitude_m == height, "and climbing back to the height it was ordered")
	assert_near(jet.ordered_altitude_m, height, 1e-6, "the ordered height was never touched")
	_clean(h)


func test_every_kind_of_task_breaks_and_is_resumed() -> void:
	var h := _harness()
	var sam := DataDB.weapon(SM2)
	# On a patrol circuit.
	var patrol := _aircraft(HORNET, Vector2(0, -15))
	h[0].add_unit(patrol)
	var circuit: Array[Vector2] = [Vector2(20, -15), Vector2(0, -35), Vector2(-20, -15)]
	assert_true(h[0].issue_order(patrol, Order.patrol(circuit)), UnitManager.patrol_rejection(patrol, circuit))
	# On an attack, closing a contact far beyond its weapons.
	var striker := _aircraft(HORNET, Vector2(30, -15))
	h[0].add_unit(striker)
	var target := Track.new()
	target.id = "T7001"
	target.owner_faction = "BLUE"
	target.networked = true
	target.domain = "air"
	target.identity = "HOSTILE"
	target.status = Track.Status.ACTIVE
	target.position = Vector2(30, 400)
	assert_true(h[0].issue_order(striker, Order.attack(target)), UnitManager.attack_rejection(striker, target))
	# Going home.
	var returning := _aircraft(HORNET, Vector2(-30, -15))
	returning.returning = true
	returning.waypoints.assign([Vector2(-30, -200)])
	h[0].add_unit(returning)
	# An anti-submarine helicopter in the hover, and a patrol aircraft on its track.
	var helo := _aircraft(SEAHAWK, Vector2(10, -12))
	helo.altitude_m = 60.0
	helo.ordered_altitude_m = 60.0
	helo.speed_kn = 0.0
	helo.ordered_speed_kn = 0.0
	h[0].add_unit(helo)
	var mpa := _aircraft(POSEIDON, Vector2(-10, -20))
	mpa.waypoints.assign([Vector2(-10, 80)])
	h[0].add_unit(mpa)
	var all := [patrol, striker, returning, helo, mpa]
	var rounds := []
	for i in all.size():
		rounds.append(_inbound(h, all[i], sam, Vector2(0, 2), 600 + i))
	var began := DefensiveResponse.run_air_cycle(h[0], h[1])
	assert_eq(began.size(), all.size(), "each of them breaks")
	for a: Unit in all:
		assert_true(a.evasion_remaining_s > 0.0 and a.evasion_automatic, a.callsign)
	assert_eq(helo.evasion_mode, "away", "a helicopter turns away")
	assert_near(helo.evasion_altitude_m, Unit.MIN_ALTITUDE_ROTARY_M, 1e-6, "and gets down among the waves")
	assert_near(absf(Geo.heading_delta(helo.evasion_course_deg, Geo.bearing_deg(Vector2(0, 2), helo.position))), 0.0, 1e-3)
	_fly(h, 8.0)
	assert_true(helo.altitude_m < 60.0 and helo.speed_kn > 10.0, "it is moving and descending: %.0f m, %.0f kn" % [helo.altitude_m, helo.speed_kn])
	# Each task is still there under the break.
	assert_true(patrol.patrol_active and patrol.station_kind == "patrol", "the patrol stands")
	assert_eq(striker.attack_track, target, "the attack stands: %s" % striker.attack_result)
	assert_true(returning.returning and returning.waypoints == [Vector2(-30, -200)], "the way home stands")
	assert_eq(mpa.waypoints, [Vector2(-10, 80)], "the track stands")
	for w: Weapon in rounds:
		h[2].in_flight.erase(w)
		h[1].forget(w)
	_fly(h, DefensiveResponse.AIR_DEFENCE_HOLD_S + 2.0)
	for a: Unit in all:
		assert_eq(a.evasion_remaining_s, 0.0, "%s is back on task" % a.callsign)
	assert_true(patrol.patrol_active and not patrol.waypoints.is_empty(), "the patrol is flown again")
	assert_eq(striker.attack_track, target, "the attack takes up again")
	assert_true(returning.returning)
	_clean(h)


func test_an_aircraft_runs_from_a_round_at_the_end_of_its_reach_and_beams_one_with_energy_in_hand() -> void:
	var h := _harness()
	var sam := DataDB.weapon(HHQ9)
	# Head-on at 70 nm of a 108 nm round: turning away, it would be caught only at the very limit.
	var far := _aircraft(HORNET, Vector2(0, -70))
	far.heading_deg = 0.0
	h[0].add_unit(far)
	var long_shot := _inbound(h, far, sam, Vector2.ZERO, 700)
	assert_true(DefensiveResponse.catch_share(far, long_shot) >= DefensiveResponse.AIR_RUN_FROM_SHARE)
	# At 20 nm the same round has everything left.
	var near := _aircraft(HORNET, Vector2(200, -20))
	near.heading_deg = 0.0
	h[0].add_unit(near)
	var short_shot := _inbound(h, near, sam, Vector2(200, 0), 701)
	assert_true(DefensiveResponse.catch_share(near, short_shot) < DefensiveResponse.AIR_RUN_FROM_SHARE)
	assert_true(not DefensiveResponse.can_outrun(near, short_shot))
	DefensiveResponse.run_air_cycle(h[0], h[1])
	assert_eq(far.evasion_mode, "away")
	assert_near(absf(Geo.heading_delta(far.evasion_course_deg, 180.0)), 0.0, 1e-3, "straight away from it")
	assert_eq(near.evasion_mode, "beam")
	# Already going away fast at the edge of a short round's reach, it simply outruns it.
	var runner := _aircraft(HORNET, Vector2(-200, -22))
	runner.heading_deg = 180.0
	runner.speed_kn = 900.0
	h[0].add_unit(runner)
	var spent := _inbound(h, runner, DataDB.weapon("shtil1"), Vector2(-200, -12), 702, 12.0)
	assert_true(DefensiveResponse.can_outrun(runner, spent))
	assert_true(DefensiveResponse.catch_share(runner, spent) > 1.0)
	_clean(h)


func test_the_switch_tells_an_aircraft_to_press_on() -> void:
	var h := _harness()
	var jet := _aircraft(HORNET, Vector2(0, -15))
	h[0].add_unit(jet)
	h[0].issue_order(jet, Order.move(Vector2(0, 100)))
	_inbound(h, jet, DataDB.weapon(SM2), Vector2.ZERO)
	assert_true(jet.auto_evade, "on unless told otherwise")
	assert_eq(DefensiveResponse.run_air_cycle(h[0], h[1]), [jet])
	# Told to press on while breaking: the break ends with the order, and is not begun again.
	assert_true(h[0].issue_order(jet, Order.set_auto_evade(false)))
	assert_true(not jet.auto_evade)
	assert_eq(jet.evasion_remaining_s, 0.0)
	assert_true(DefensiveResponse.run_air_cycle(h[0], h[1]).is_empty())
	assert_eq(jet.evasion_remaining_s, 0.0, "it presses on regardless")
	# It can still be ordered to evade, and that order runs its own time.
	h[0].order_issued.connect(func(u: Unit, o: Order) -> void:
		if o.type == Order.Type.EVADE:
			o.execution_accepted = DefensiveResponse.start_evasion(u, h[0], h[1], o.evasion_mode))
	assert_true(h[0].issue_order(jet, Order.evade()))
	assert_near(jet.evasion_remaining_s, DefensiveResponse.AIR_EVADE_SECONDS, 1e-6)
	assert_true(not jet.evasion_automatic)
	jet.end_evasion()
	assert_true(h[0].issue_order(jet, Order.set_auto_evade(true)))
	assert_eq(DefensiveResponse.run_air_cycle(h[0], h[1]), [jet], "and back on, it defends itself again")
	assert_eq(Order.set_auto_evade(false).describe(), "MISSILE BREAK PRESS ON")
	var ship := Unit.new()
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	assert_true(not UnitManager.can_accept_order(ship, Order.set_auto_evade(false)), "the switch is an aircraft's")
	_clean(h)


func test_orders_given_during_the_break_are_taken_and_do_not_cancel_it() -> void:
	var h := _harness()
	var jet := _aircraft(HORNET, Vector2(0, -15))
	h[0].add_unit(jet)
	h[0].issue_order(jet, Order.move(Vector2(0, 100)))
	_inbound(h, jet, DataDB.weapon(SM2), Vector2.ZERO)
	DefensiveResponse.run_air_cycle(h[0], h[1])
	_fly(h, 6.0)
	var elapsed := jet.evasion_elapsed_s
	assert_true(elapsed >= 6.0)
	# The crew's own steering: an air mission's move, course and speed.
	for order: Order in [Order.move(Vector2(50, 50)), Order.set_course(10.0), Order.set_speed(400.0)]:
		order.origin = "crew"
		assert_true(h[0].issue_order(jet, order))
		assert_true(jet.evasion_remaining_s > 0.0, "a crew %s leaves the break alone" % order.describe())
	# The commander's (and the opposing commander's) too, while a round is still coming: the order
	# is taken and flown afterwards.
	assert_true(h[0].issue_order(jet, Order.move(Vector2(-60, 40))))
	assert_true(h[0].issue_order(jet, Order.set_speed(450.0)))
	assert_true(jet.evasion_remaining_s > 0.0 and jet.evasion_automatic)
	assert_eq(jet.waypoints, [Vector2(-60, 40)], "the new route is the one it will fly")
	assert_near(jet.evasion_elapsed_s, elapsed, 1e-6, "and the break keeps what it has built")
	# Renewed each cycle, the break never goes back to worth nothing.
	var w: Weapon = h[2].in_flight[0]
	var before := DefensiveResponse.evasion_factor(jet, w.spec, Geo.bearing_deg(jet.position, w.position))
	DefensiveResponse.run_air_cycle(h[0], h[1])
	var after := DefensiveResponse.evasion_factor(jet, w.spec, Geo.bearing_deg(jet.position, w.position))
	assert_true(before < 0.7 and after < 0.7, "%.2f then %.2f" % [before, after])
	# An evasion the commander ordered is his to end.
	jet.end_evasion()
	jet.auto_evade = false
	jet.evasion_remaining_s = 20.0
	assert_true(h[0].issue_order(jet, Order.move(Vector2(0, 90))))
	assert_eq(jet.evasion_remaining_s, 0.0)
	_clean(h)


func test_a_ships_evasion_keeps_its_start_when_it_is_ordered_again() -> void:
	var h := _harness()
	var ship := Unit.new()
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	ship.faction = "BLUE"
	ship.health = ship.spec.health
	ship.speed_kn = 20.0
	h[0].add_unit(ship)
	var w := Weapon.new()
	w.id = 800
	w.spec = DataDB.weapon("kalibr_asm")
	w.faction = "RED"
	w.acquired = ship
	w.phase = Weapon.Phase.TERMINAL
	w.position = Vector2(0, 6)
	w.heading_deg = 180.0
	h[1].mark_detected("BLUE", w, 0.0, ship)
	assert_true(DefensiveResponse.start_evasion(ship, h[0], h[1]))
	assert_near(ship.evasion_start_heading_deg, 0.0, 1e-6)
	ship.heading_deg = 70.0
	assert_true(DefensiveResponse.start_evasion(ship, h[0], h[1]))
	assert_near(ship.evasion_start_heading_deg, 0.0, 1e-6, "ordered again while it runs, the turn is still measured from where it began")
	_clean(h)


func test_the_opposing_commander_does_not_steer_an_aircraft_out_of_its_break() -> void:
	var h := _harness()
	var ai := AIController.new()
	ai.faction = "BLUE"
	ai.unit_manager = h[0]
	ai.threat_manager = h[1]
	ai.weapon_manager = h[2]
	var jet := _aircraft(HORNET, Vector2(0, -15))
	h[0].add_unit(jet)
	h[0].issue_order(jet, Order.move(Vector2(0, 100)))
	var route := jet.waypoints.duplicate()
	var w := _inbound(h, jet, DataDB.weapon(SM2), Vector2.ZERO)
	DefensiveResponse.run_air_cycle(h[0], h[1])
	var course := jet.evasion_course_deg
	ai._do_defend(jet, ai._board(jet), [{"weapon": w, "target": jet, "time_s": 20.0}], 10.0)
	assert_true(jet.evasion_remaining_s > 0.0, "its own break stands")
	assert_near(jet.evasion_course_deg, course, 1e-6)
	assert_eq(jet.waypoints, route, "and its route is not replaced by a course away")
	ai.free()
	_clean(h)


# --- Expendables --------------------------------------------------------------------------------

func test_an_aircrafts_programme_is_short_covers_both_bands_and_is_soon_ready_again() -> void:
	var h := _harness()
	var jet := _aircraft(HORNET)
	var carried := jet.decoys
	assert_true(DefensiveResponse.deploy(jet, "radar", h[2]))
	assert_eq(jet.decoys, carried - 1, "one programme is one of its stock")
	assert_eq(jet.countermeasure_kind, DefensiveResponse.AIR_PROGRAMME_KIND)
	assert_near(jet.countermeasure_remaining_s, DefensiveResponse.AIR_PROGRAMME_ACTIVE_S, 1e-6)
	assert_true(DefensiveResponse.covers_band(jet, "radar") and DefensiveResponse.covers_band(jet, "infrared"), "chaff and flares together")
	assert_true(not DefensiveResponse.covers_band(jet, "acoustic"))
	assert_true(DefensiveResponse.AIR_PROGRAMME_ACTIVE_S < DefensiveResponse.ACTIVE_SECONDS, "not a ship's chaff mortar")
	DefensiveResponse.tick(jet, DefensiveResponse.AIR_PROGRAMME_ACTIVE_S)
	assert_true(not DefensiveResponse.can_deploy(jet, "infrared"), "the dispenser is not ready at once")
	DefensiveResponse.tick(jet, DefensiveResponse.AIR_PROGRAMME_READY_S)
	assert_true(DefensiveResponse.can_deploy(jet, "infrared"))
	assert_true(DefensiveResponse.AIR_PROGRAMME_ACTIVE_S + DefensiveResponse.AIR_PROGRAMME_READY_S < DefensiveResponse.RELOAD_SECONDS)
	# A heat seeker meets the programme the radar warning started.
	DefensiveResponse.deploy(jet, "radar", h[2])
	var heat := _round_at(jet, DataDB.weapon(SIDEWINDER), 901)
	heat.position = jet.position + Vector2(0, 1)
	heat.faction = "RED"
	DefensiveResponse.try_active(jet, heat, h[2])
	assert_eq(heat.countermeasure_attempts.size(), 1, "it gets its roll")
	# A ship's pulse is still one band, on a ship's timings.
	var ship := Unit.new()
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	ship.health = ship.spec.health
	ship.decoys = 4
	assert_true(DefensiveResponse.deploy(ship, "radar", h[2]))
	assert_eq(ship.countermeasure_kind, "radar")
	assert_near(ship.countermeasure_remaining_s, DefensiveResponse.ACTIVE_SECONDS, 1e-6)
	assert_true(not DefensiveResponse.covers_band(ship, "infrared"))
	_clean(h)


func test_chaff_is_not_halved_against_a_command_guided_round_for_an_aircraft_but_still_is_for_a_ship() -> void:
	var command := _sam("fire_control_directed")
	var active := _sam("active_radar")
	var trials := 4000
	var counts := {}
	for target_kind: String in ["aircraft", "ship"]:
		for spec: WeaponSpec in [command, active]:
			var h := _harness()
			h[2].rng.seed = 91
			var decoyed := 0
			for i in trials:
				var u: Unit
				if target_kind == "aircraft":
					u = _aircraft(HORNET)
				else:
					u = Unit.new()
					u.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
					u.health = u.spec.health
					u.decoys = 4
				assert_true(DefensiveResponse.deploy(u, "radar", h[2]))
				var w := _round_at(u, spec, i + 1)
				w.position = u.position + Vector2(0, 1)
				if DefensiveResponse.try_active(u, w, h[2]):
					decoyed += 1
			counts["%s %s" % [target_kind, spec.guidance]] = float(decoyed) / trials
			_clean(h)
	assert_near(counts["aircraft fire_control_directed"], counts["aircraft active_radar"], 0.04, "an aircraft's chaff works the same on both: %s" % str(counts))
	assert_near(counts["aircraft active_radar"], DataDB.platform(HORNET).decoy_effectiveness, 0.04)
	assert_near(counts["ship fire_control_directed"], counts["ship active_radar"] * 0.5, 0.04, "a ship's still loses half to a fire-control radar: %s" % str(counts))


func test_a_helicopter_comes_down_in_a_hurry_in_a_break_and_climbs_back_at_its_working_rate() -> void:
	var h := _harness()
	var helo := _aircraft(SEAHAWK, Vector2(15, 0))
	helo.altitude_m = 500.0
	helo.ordered_altitude_m = 500.0
	h[0].add_unit(helo)
	var mpa := _aircraft(POSEIDON, Vector2(-15, 0))
	h[0].add_unit(mpa)
	var mpa_height := mpa.altitude_m
	var rounds := [_inbound(h, helo, DataDB.weapon(SM2), Vector2.ZERO, 700), _inbound(h, mpa, DataDB.weapon(SM2), Vector2.ZERO, 701)]
	DefensiveResponse.run_air_cycle(h[0], h[1])
	_fly(h, 10.0)
	var rate := helo.spec.altitude_rate_m_s
	assert_near(500.0 - helo.altitude_m, rate * DefensiveResponse.AIR_BREAK_DESCENT_ROTARY * 10.0, rate * 0.5, "the helicopter drops at twice its working rate")
	assert_near(mpa_height - mpa.altitude_m, mpa.spec.altitude_rate_m_s * 10.0, mpa.spec.altitude_rate_m_s * 0.5, "a fixed-wing aircraft at the rate it has")
	_fly(h, 30.0)
	assert_near(helo.altitude_m, Unit.MIN_ALTITUDE_ROTARY_M, 1e-3, "down among the waves well inside half a minute more")
	assert_true(Combat.air_hit_terms(DataDB.weapon(SM2), helo, 10.0)["clutter"] < 0.6, "where the sea hides it from the radar that guides the round")
	for w: Weapon in rounds:
		h[2].in_flight.erase(w)
		h[1].forget(w)
	_fly(h, DefensiveResponse.AIR_DEFENCE_HOLD_S + 2.0)
	var low := helo.altitude_m
	_fly(h, 10.0)
	assert_near(helo.altitude_m - low, rate * 10.0, rate * 0.5, "and back up at the working rate when the round is dealt with")
	_clean(h)


# --- The launch warning -------------------------------------------------------------------------

func test_a_guided_on_aircraft_with_a_warning_receiver_is_warned_from_the_rail() -> void:
	var jet := _aircraft(HORNET, Vector2(0, -30))
	var track := Track.new()
	track.truth = jet
	track.domain = "air"
	var w := Weapon.new()
	w.spec = DataDB.weapon(SM2)
	w.faction = "RED"
	w.target_track = track
	assert_true(w.spec.requires_radar_support())
	assert_eq(SensorManager.warned_aircraft(w, false), jet, "a command-guided round rides a radar held on the aircraft")
	w.unguided_s = 1.0
	assert_eq(SensorManager.warned_aircraft(w, false), null, "no guidance, no warning")
	w.unguided_s = 0.0
	jet.components["sensors"] = 0.0
	assert_eq(SensorManager.warned_aircraft(w, false), null, "a wrecked receiver warns nobody")
	# A mission kill with its sensors out still has its receiver: the aircraft going home hurt is
	# the one that most needs to be told.
	jet.components["sensors"] = Damage.AIR_MISSION_KILL_SENSORS
	assert_eq(SensorManager.warned_aircraft(w, false), jet, "the receiver outlives the mission fit")
	jet.components["sensors"] = 1.0
	# An airframe with no receiver hears nothing.
	var drone := _aircraft(SCANEAGLE, Vector2(0, -30))
	track.truth = drone
	assert_eq(SensorManager.warned_aircraft(w, false), null)
	track.truth = jet
	# A round with its own radar seeker is silent until the seeker is on.
	var active := Weapon.new()
	active.spec = DataDB.weapon(AMRAAM)
	active.faction = "RED"
	active.target_track = track
	assert_eq(SensorManager.warned_aircraft(active, false), null)
	assert_eq(SensorManager.warned_aircraft(active, true), jet)
	# A heat seeker gives no warning at all, and a round is never a warning to its own side.
	var heat := Weapon.new()
	heat.spec = DataDB.weapon(SIDEWINDER)
	heat.faction = "RED"
	heat.target_track = track
	assert_eq(SensorManager.warned_aircraft(heat, false), null)
	w.faction = "BLUE"
	assert_eq(SensorManager.warned_aircraft(w, false), null)


var _sim: Simulation


func _load(path: String, seed := 5) -> void:
	SimClock.set_paused(true)
	_sim = Simulation.new()
	_sim.seed_override = seed
	_sim.ai_enabled = false
	(Engine.get_main_loop() as SceneTree).root.add_child(_sim)
	assert_true(_sim.load_scenario(path), path)


func _done() -> void:
	_sim.unit_manager.clear()
	_sim.free()
	_sim = null


func _named(callsign: String) -> Unit:
	for u in _sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


## A scenario's first airframe of a platform, put in the air at `pos`.
func _airborne(platform: String, faction: String, pos: Vector2, heading := 0.0) -> Unit:
	for u in _sim.unit_manager.units:
		if u.spec.id == platform and u.faction == faction and u.alive and u.flight_state == Unit.FlightState.STOWED:
			u.flight_state = Unit.FlightState.AIRBORNE
			u.position = pos
			u.heading_deg = heading
			u.ordered_heading_deg = heading
			u.altitude_m = u.spec.cruise_altitude_m
			u.ordered_altitude_m = u.altitude_m
			u.speed_kn = u.spec.cruise_speed_kn
			u.ordered_speed_kn = u.speed_kn
			u.fuel_s = u.spec.endurance_s
			return u
	return null


## In the whole simulation: a destroyer fires a command-guided missile at a fighter 30 nm off with
## its own radar silent. The warning receiver tells it from launch, and it breaks.
func test_in_the_simulation_a_launch_warning_starts_the_break_and_a_hit_sends_the_aircraft_home() -> void:
	_load(BASTION)
	var shooter: Unit = null
	for u in _sim.unit_manager.units:
		if u.faction == "BLUE" and u.alive and not u.is_aircraft() and u.get_weapon(SM2) != null:
			shooter = u
			break
	assert_true(shooter != null, "an SM-2 ship in the scenario")
	var jet := _airborne("rfn_fighter_su35s", "RED", shooter.position + Vector2(0, 30), 180.0)
	assert_true(jet != null, "a Flanker in the scenario")
	jet.radar_on = false
	_sim.unit_manager.issue_order(jet, Order.move(shooter.position + Vector2(0, -80)))
	var track := Track.new()
	track.id = "T8001"
	track.owner_faction = "BLUE"
	track.truth = jet
	track.domain = "air"
	track.identity = "HOSTILE"
	track.classification = Track.Classification.CLASS_KNOWN
	track.status = Track.Status.ACTIVE
	track.position = jet.position
	track.altitude_m = jet.altitude_m
	track.has_kinematics = true
	track.course_deg = jet.heading_deg
	track.speed_kn = jet.speed_kn
	track.networked = true
	if not _sim.track_manager._tracks.has("BLUE"):
		_sim.track_manager._tracks["BLUE"] = []
	_sim.track_manager._tracks["BLUE"].append(track)
	assert_true(_sim.weapon_manager.launch(shooter, shooter.get_weapon(SM2), track, 1, SimClock.sim_time), "the SM-2 is away")
	var broke_at := -1.0
	var started := SimClock.sim_time
	var said: Array = []
	_sim.aircraft_breaking.connect(func(a: Unit) -> void: said.append(a))
	for i in 12:
		SimClock.advance(1.0)
		track.position = jet.position
		if jet.evasion_remaining_s > 0.0 and broke_at < 0.0:
			broke_at = SimClock.sim_time - started
	assert_true(broke_at >= 0.0 and broke_at <= 4.0, "warned and breaking within seconds of the launch, 30 nm off: %.1f" % broke_at)
	assert_true(jet.evasion_automatic)
	assert_eq(said, [jet], "an aircraft on no mission says it is breaking, once for the break and not each cycle of it")
	# A hit that leaves it flying sends it home.
	jet.end_evasion()
	jet.air_damage = Unit.AirDamage.DAMAGED
	_sim.aviation_manager.return_for_repairs(jet)
	assert_true(jet.returning, "a damaged aircraft goes home")
	_done()


func test_the_defence_menu_offers_the_switch_for_aircraft_only() -> void:
	var jet := _aircraft(HORNET)
	var ship := Unit.new()
	ship.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
	ship.health = ship.spec.health
	var found: Dictionary = {}
	for entry: Dictionary in CdsMenus.defence_items([jet], true):
		if entry.get("text", "") == "Missile break":
			found = entry
	assert_true(not found.is_empty(), "an aircraft's defence menu has the switch")
	var children: Array = found["children"]
	assert_eq(children[0]["text"], "Automatic")
	assert_eq(children[0]["checked"], 1, "on as it comes")
	assert_eq(children[1]["text"], "Press on")
	var order: Order = children[1]["action"]["order"]
	assert_eq(order.type, Order.Type.SET_AUTO_EVADE)
	assert_true(not order.automatic)
	jet.auto_evade = false
	for entry: Dictionary in CdsMenus.defence_items([jet], true):
		if entry.get("text", "") == "Missile break":
			assert_eq(entry["children"][1]["checked"], 1)
	for entry: Dictionary in CdsMenus.defence_items([ship], true):
		assert_true(entry.get("text", "") != "Missile break", "a ship has no such switch")


# --- Scenario authors and saves -----------------------------------------------------------------

func test_a_scenario_can_send_an_aircraft_out_with_the_switch_off() -> void:
	Terrain.clear()
	var um := UnitManager.new()
	var scenario := {"units": [
		{"platform": HORNET, "callsign": "Presser", "faction": "BLUE", "position_nm": [0, 0], "auto_evade": false},
		{"platform": HORNET, "callsign": "Careful", "faction": "BLUE", "position_nm": [5, 0]},
		{"platform": "usn_cvn_nimitz", "callsign": "Deck", "faction": "BLUE", "position_nm": [0, -50],
			"air_wing": [{"platform": HORNET, "count": 1, "callsign": "Wing", "auto_evade": false}]}]}
	ScenarioLoader.populate(um, scenario)
	var by_name := {}
	for u in um.units:
		by_name[u.callsign] = u
	assert_true(not by_name["Presser"].auto_evade)
	assert_true(by_name["Careful"].auto_evade)
	assert_true(not by_name["Wing 1"].auto_evade, "an air wing entry can say so too")
	um.clear()
	um.free()


func test_every_new_field_survives_a_save() -> void:
	_load(PASSAGE, 31)
	var jet: Unit = null
	for u in _sim.unit_manager.units:
		if u.is_aircraft() and u.alive:
			jet = u
			break
	assert_true(jet != null)
	var callsign := jet.callsign
	jet.auto_evade = false
	jet.air_damage = Unit.AirDamage.MISSION_KILL
	jet.air_pass_until_s = 321.5
	jet.evasion_remaining_s = 3.5
	jet.evasion_elapsed_s = 17.25
	jet.evasion_mode = "away"
	jet.evasion_altitude_m = 30.0
	jet.evasion_threat_id = 44
	jet.evasion_automatic = true
	jet.evasion_course_deg = 123.0
	var w := Weapon.new()
	w.id = 9001
	w.spec = DataDB.weapon(SM2)
	w.faction = "RED"
	w.roll_pk = 0.27
	w.same_pass = true
	_sim.weapon_manager.in_flight.append(w)
	var saved := SimSnapshot.capture(_sim)
	jet.auto_evade = true
	jet.air_damage = Unit.AirDamage.NONE
	jet.end_evasion()
	assert_eq(_sim.restore_snapshot(saved), "")
	jet = _named(callsign)
	assert_true(not jet.auto_evade)
	assert_eq(jet.air_damage, Unit.AirDamage.MISSION_KILL)
	assert_near(jet.air_pass_until_s, 321.5, 1e-6)
	assert_near(jet.evasion_remaining_s, 3.5, 1e-6)
	assert_near(jet.evasion_elapsed_s, 17.25, 1e-6)
	assert_eq(jet.evasion_mode, "away")
	assert_near(jet.evasion_altitude_m, 30.0, 1e-6)
	assert_eq(jet.evasion_threat_id, 44)
	assert_true(jet.evasion_automatic)
	var restored: Weapon = null
	for round: Weapon in _sim.weapon_manager.in_flight:
		if round.id == 9001:
			restored = round
	assert_true(restored != null)
	assert_near(restored.roll_pk, 0.27, 1e-6)
	assert_true(restored.same_pass)
	assert_true(var_to_bytes(SimSnapshot.capture(_sim)) == var_to_bytes(saved), "captured again, nothing changed")
	# A save from before these fields existed loads with the defaults.
	for record: Dictionary in saved["units"]:
		for field: String in ["auto_evade", "air_damage", "air_pass_until_s", "evasion_elapsed_s", "evasion_mode", "evasion_altitude_m", "evasion_threat_id", "evasion_automatic"]:
			record.erase(field)
	assert_eq(_sim.restore_snapshot(saved), "")
	jet = _named(callsign)
	assert_true(jet.auto_evade, "an older save's aircraft defend themselves")
	assert_eq(jet.air_damage, Unit.AirDamage.NONE)
	assert_true(jet.air_pass_until_s < 0.0)
	_done()
