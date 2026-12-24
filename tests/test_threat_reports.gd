extends TestCase
## What a side knows of the weapons coming at it (ThreatReport): only what its units measured, by
## whoever measured it, going stale when nobody looks. The round's own type, target and fate stay in
## the simulation, and swapping them changes nothing anyone is shown or decides.

const DT := 0.25
var _world: Array = []


func _platform(link := true) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "FFG Test"
	p.max_speed_kn = 30.0
	p.health = 100.0
	p.has_datalink = link
	p.fire_control_channels = 2
	p.decoy_count = 12
	p.decoy_effectiveness = 0.0
	return p


func _sensor(kind: String) -> SensorSpec:
	var s := SensorSpec.new()
	s.id = "test_" + kind
	s.kind = kind
	s.antenna_height_m = 25.0
	s.bearing_accuracy_deg = 1.5
	if kind == "radar":
		s.range_air_nm = 200.0
		s.range_surface_nm = 40.0
	elif kind == "sonar":
		s.passive_sensitivity_nm = 12.0
	return s


func _strike(id := "round_a", guidance := "active_radar_homing", speed := 540.0, altitude := 10.0) -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = id
	w.display_name = "Exact " + id
	w.short_name = id
	w.type = "asm"
	w.guidance = guidance
	w.max_range_nm = 70.0
	w.speed_kn = speed
	w.seeker_range_nm = 8.0
	w.damage = 40.0
	w.base_pk = 1.0
	w.altitude_m = altitude
	w.signature_factor = 0.5
	return w


func _torpedo() -> WeaponSpec:
	var w := _strike("fish", "active_passive_acoustic", 45.0, 0.0)
	w.type = "torpedo"
	w.profile = "subsurface"
	w.max_range_nm = 20.0
	return w


func _sam(range_nm := 25.0, id := "essm") -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = id
	w.display_name = id
	w.type = "sam"
	w.target_types = PackedStringArray(["missile"])
	w.max_range_nm = range_nm
	w.min_range_nm = 0.05
	w.speed_kn = 2400.0
	w.base_pk = 0.0
	w.salvo_default = 1
	w.launch_interval_s = 1.0
	return w


func _ship(name: String, at: Vector2, sets: Array, link := true, weapons: Array = []) -> Unit:
	var u := Unit.new()
	u.spec = _platform(link)
	u.faction = "BLUE"
	u.callsign = name
	u.position = at
	u.health = 100.0
	u.decoys = 8
	for kind: String in sets:
		u.sensors.append(_sensor(kind))
	u.radar_on = sets.has("radar")
	for spec: WeaponSpec in weapons:
		u.weapons.append(spec)
		u.magazines[spec.id] = 16
	return u


## [units, threats, weapons, sensors]
func _build(units: Array) -> Array:
	var um := UnitManager.new()
	for u: Unit in units:
		um.add_unit(u)
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	wm.unit_manager = um
	wm.rng.seed = 5
	wm.weapon_defeated.connect(tm.on_weapon_defeated)
	wm.weapon_resolved.connect(tm.on_weapon_resolved)
	var sensors := SensorManager.new()
	sensors.unit_manager = um
	sensors.threat_manager = tm
	sensors.weapon_manager = wm
	_world = [um, tm, wm, sensors]
	return _world


func _done() -> void:
	for node: Node in _world:
		node.free()
	_world = []


func _fire(spec: WeaponSpec, at: Vector2, toward: Vector2, id := 500) -> Weapon:
	var w := Weapon.new()
	w.id = id
	w.spec = spec
	w.faction = "RED"
	w.position = at
	w.heading_deg = Geo.bearing_deg(at, toward)
	w.aim_point = toward
	(_world[2] as WeaponManager).in_flight.append(w)
	return w


func _step(w: Weapon, seconds: float) -> void:
	w.position += Geo.heading_to_vector(w.heading_deg) * w.speed_nm_per_s() * seconds


## Every stored field of a report but the association with the round.
func _fields(r: ThreatReport) -> Dictionary:
	var out := {}
	for name: String in SimSnapshot.script_variables(r):
		if name != "weapon_id":
			var v: Variant = r.get(name)
			out[name] = (v as Unit).callsign if v is Unit else str(v)
	return out


# --- What each set gives -------------------------------------------------------------------

func test_the_first_radar_look_places_a_round_and_the_second_gives_its_course() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 15), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_true(r.placed_now() and not r.has_kinematics, "one look is a place and no more")
	assert_true(r.arrival_s(ship.position, 1.0).is_empty(), "so there is no time to give")
	assert_eq(ThreatText.arrival(r, ship, 1.0), "time not known")
	assert_eq(r.label(), "Missile")
	assert_eq(r.number, 1)
	_step(w, 1.0)
	h[3]._detect_weapons(2.0)
	assert_eq(h[1].report_on(ship, w), r, "the same report, brought up to date")
	assert_true(r.has_kinematics)
	assert_near(r.speed_kn, 540.0, 1.0)
	assert_near(absf(Geo.heading_delta(r.course_deg, 180.0)), 0.0, 0.1)
	var arrival := r.arrival_s(ship.position, 2.0)
	assert_true(arrival[0] < arrival[1] and arrival[1] < arrival[2], "a range of times, not one: %s" % str(arrival))
	_done()


func test_an_intercept_is_a_bearing_from_where_it_was_taken_with_no_range() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["esm"])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(3, 10), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_true(not r.has_place() and not r.has_kinematics)
	assert_near(absf(Geo.heading_delta(r.bearing_deg, Geo.bearing_deg(Vector2.ZERO, w.position))), 0.0, 1.51, "inside the set's accuracy")
	ship.position = Vector2(6, 0)
	assert_eq(r.bearing_origin, Vector2.ZERO, "it stays where it was taken")
	assert_true(ThreatText.place(r, 1.0).contains("from Alpha, range not known"), ThreatText.place(r, 1.0))
	assert_true(WorldPresentation.weapon_entries(h[2], h[1], "BLUE", ship).is_empty(), "nothing is drawn at a place nobody measured")
	_done()


func test_two_listeners_bearings_cross_to_give_a_place() -> void:
	var a := _ship("Alpha", Vector2.ZERO, ["esm"])
	var b := _ship("Bravo", Vector2(12, 0), ["esm"])
	var h := _build([a, b])
	var w := _fire(_strike(), Vector2(5, 12), Vector2(4, 2))
	h[3]._detect_weapons(1.0)
	var r: ThreatReport = h[1].report_on(a, w)
	assert_true(r.has_place(), "two lines meet")
	assert_true(r.position.distance_to(w.position) <= r.error_nm * 2.0 and r.error_nm > 0.1, "to within the error it owns to: %.2f of %.2f" % [r.position.distance_to(w.position), r.error_nm])
	assert_eq(r.source_text(), "crossed bearings")
	_done()


func test_a_type_is_named_only_after_its_seeker_has_been_listened_to() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar", "esm"])
	var h := _build([ship])
	var w := _fire(_strike("kh_test"), Vector2(0, 11), Vector2.ZERO)
	for second in 4:
		h[3]._detect_weapons(1.0 + second)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_true(not r.label().contains("kh_test") and not ThreatText.short_label(r).contains("kh_test"))
	for second in range(4, 13):
		h[3]._detect_weapons(1.0 + second)
	assert_eq(r.label(), "Probable kh_test")
	_done()


# --- Information equivalence ---------------------------------------------------------------

## Two rounds that fly alike, one after each ship, of different makes and seekers. Nothing the side
## stores, shows or does may differ until something a set could measure does.
func test_the_rounds_hidden_type_target_and_lock_change_nothing_the_side_has() -> void:
	var seen: Array = []
	for variant in 2:
		var near := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_sam()])
		var other := _ship("Bravo", Vector2(9, 0), ["radar"], true, [_sam()])
		var h := _build([near, other])
		var spec := _strike("round_a") if variant == 0 else _strike("round_b", "imaging_infrared")
		spec.damage = 40.0 + 60.0 * variant
		spec.seeker_range_nm = 8.0 - 5.0 * variant
		var w := _fire(spec, Vector2(0, 14), Vector2.ZERO)
		w.acquired = near if variant == 0 else other
		w.phase = Weapon.Phase.TERMINAL
		w.shooter = Unit.new()
		var board := {}
		for second in 6:
			h[3]._detect_weapons(1.0 + second)
			DefensiveResponse.run_cycle(h[0], h[1], h[2])
			board[second] = AirDefence.run_cycle(h[0], h[1], h[2], 1.0 + second)
			_step(w, 1.0)
		var r: ThreatReport = h[1].report_on(near, w)
		var entry := CommanderPicture.entry_for(CommanderPicture.inbound(h[0], h[1], "BLUE"), r)
		assert_true(not entry.has("weapon"), "the display is not handed the round")
		seen.append([_fields(r), ThreatText.card(r, entry, 6.0), entry["target"].callsign, board, near.decoys, other.decoys,
			DefenceAnswer.line(DefenceAnswer.force(h[0], h[1], h[2], r, entry["target"], 6.0)), CdsMenus.weapon_items(r, [near], true, true)[0]["text"]])
		_done()
	for i in seen[0].size():
		assert_eq(str(seen[0][i]), str(seen[1][i]), "item %d is the same whichever round it was" % i)
	assert_eq(seen[0][2], "Alpha", "she is on its course, whatever its seeker has")


func test_the_same_report_rules_serve_both_sides() -> void:
	var made: Array = []
	for side: String in ["BLUE", "RED"]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar", "esm"])
		ship.faction = side
		var h := _build([ship])
		var w := _fire(_strike(), Vector2(2, 11), Vector2.ZERO)
		w.faction = "RED" if side == "BLUE" else "BLUE"
		for second in 3:
			h[3]._detect_weapons(1.0 + second)
			_step(w, 1.0)
		var fields := _fields(h[1].report_on(ship, w))
		fields.erase("faction")
		fields.erase("picture")
		made.append(fields)
		_done()
	assert_eq(made[0], made[1])


func test_no_display_reaches_past_a_report_to_the_round() -> void:
	for path: String in DirAccess.get_files_at("res://scripts/ui"):
		if not path.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://scripts/ui/" + path)
		for forbidden: String in ["get_threats(", "round_for(", "mark_detected(", ".seeker_band()", ".acquired"]:
			assert_true(not text.contains(forbidden), "%s uses %s" % [path, forbidden])


# --- Interrupted observation ---------------------------------------------------------------

func test_an_unseen_round_coasts_with_growing_error_goes_stale_and_is_dropped() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_sam()])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 16), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	_step(w, 1.0)
	h[3]._detect_weapons(2.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	var error := r.error_at(2.0)
	w.position = Vector2(300, 300)  # out of everyone's sight
	var lost: Array = []
	h[1].threat_lost.connect(func(_side: String, dropped: ThreatReport) -> void: lost.append(dropped))
	h[3]._detect_weapons(7.0)
	assert_eq(r.status, ThreatReport.Status.COASTING)
	assert_near(r.position_at(7.0).y, r.position.y - 5.0 * w.speed_nm_per_s(), 0.01, "carried along its last course")
	assert_true(r.error_at(7.0) > error * 2.0, "less and less surely")
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 7.0), 0, "nobody fires at a round he has lost")
	assert_eq(ship.decoys, 8)
	assert_eq(CommanderPicture.inbound(h[0], h[1], "BLUE").size(), 1, "the commander still has it")
	assert_eq(DefenceAnswer.force(h[0], h[1], h[2], r, ship, 7.0)["state"], "lost")
	h[3]._detect_weapons(20.0)
	assert_eq(r.status, ThreatReport.Status.STALE)
	assert_eq(r.position_at(20.0), r.position_at(40.0), "carried no further than the coasting time")
	h[3]._detect_weapons(2.0 + ThreatReport.LOST_S["missile"] + 1.0)
	assert_eq(lost, [r])
	assert_true(h[1].reports("BLUE").is_empty())
	_done()


func test_a_round_found_again_takes_up_its_report() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"])
	var h := _build([ship])
	var opened: Array = []
	h[1].threat_detected.connect(func(_side: String, r: ThreatReport) -> void: opened.append(r))
	var w := _fire(_strike(), Vector2(0, 16), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	var at := w.position
	w.position = Vector2(300, 300)
	h[3]._detect_weapons(15.0)
	w.position = at + Vector2(0, -2)
	h[3]._detect_weapons(16.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_eq(opened, [r], "one report, one call")
	assert_true(r.active() and not r.has_kinematics, "its old course is not taken to have held through the gap")
	assert_eq(r.first_seen_s, 1.0)
	_done()


## The unseen death of a round is not an event for anyone.
func test_a_round_that_dies_unseen_leaves_the_same_picture_as_one_that_flies_on() -> void:
	var pictures: Array = []
	for dies: bool in [false, true]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar"])
		var h := _build([ship])
		var w := _fire(_strike(), Vector2(0, 16), Vector2.ZERO)
		h[3]._detect_weapons(1.0)
		_step(w, 1.0)
		h[3]._detect_weapons(2.0)
		w.position = Vector2(300, 300)
		h[3]._detect_weapons(3.0)
		var closed: Array = []
		h[1].threat_closed.connect(func(_s: String, _r: ThreatReport, _o: String, _u: Unit) -> void: closed.append(1))
		if dies:
			h[2].defeat_weapon(w, "INTERCEPTED", ship)
		var steps: Array = []
		for second in [4, 9, 14, 30, 60]:
			h[3]._detect_weapons(float(second))
			steps.append(h[1].reports("BLUE").map(func(r: ThreatReport) -> Dictionary: return _fields(r)))
		pictures.append(steps)
		assert_true(closed.is_empty(), "nobody is told")
		_done()
	assert_eq(str(pictures[0]), str(pictures[1]))


func test_a_round_seen_to_end_closes_its_report_with_what_was_seen() -> void:
	for reason: String in ["INTERCEPTED", "DECOYED", "MISS"]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar"])
		var h := _build([ship])
		var w := _fire(_strike(), Vector2(0, 12), Vector2.ZERO)
		h[3]._detect_weapons(1.0)
		var closed: Array = []
		h[1].threat_closed.connect(func(_s: String, _r: ThreatReport, outcome: String, _u: Unit) -> void: closed.append(outcome))
		h[2].defeat_weapon(w, reason, ship)
		h[1].on_weapon_resolved(w)
		assert_eq(closed, [{"INTERCEPTED": "intercepted", "DECOYED": "decoyed", "MISS": "ended"}[reason]], "once")
		assert_true(h[1].reports("BLUE").is_empty())
		_done()


## What of ours is in the air at a round, and everything shown of it, does not change at the moment the
## round dies or drops its torpedo where nobody can see.
func test_our_own_interceptors_do_not_give_away_an_unseen_end() -> void:
	var told: Array = []
	for fate: String in ["flies on", "dies", "drops its torpedo"]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_guided_sam()])
		var h := _build([ship])
		h[2].threat_manager = h[1]
		var w := _fire(_strike(), Vector2(0, 16), Vector2.ZERO)
		for second in 3:
			h[3]._detect_weapons(1.0 + second)
			_step(w, 1.0)
		w.position = (h[1].report_on(ship, w) as ThreatReport).position
		assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 3.0), 1)
		w.position = Vector2(300, 300)
		h[3]._detect_weapons(4.0)
		if fate == "dies":
			h[2].defeat_weapon(w, "DECOYED")
		elif fate == "drops its torpedo":
			h[1].on_payload_delivered(w)
			w.delivery_spec = w.spec
			w.spec = _torpedo()
		var r: ThreatReport = h[1].reports("BLUE")[0]
		var seen: Array = [ThreatText.seen(r, 4.0), AirDefence.engaging_units(h[2], r).size(), h[2].channel_loads().get(ship, 0), h[1].report_chased(h[2].in_flight[-1]) == r]
		for step in 60:
			for own: Weapon in h[2].in_flight.duplicate():
				if own.faction == "BLUE" and own.phase != Weapon.Phase.DEAD:
					h[2]._step_interceptor(own, 0.5)
			if step % 2 == 0:
				h[3]._detect_weapons(5.0 + step / 2)
			seen.append([h[2].in_flight.filter(func(o: Weapon) -> bool: return o.faction == "BLUE" and o.phase != Weapon.Phase.DEAD).map(func(o: Weapon) -> Vector2: return o.position.snapped(Vector2(0.01, 0.01))),
				h[2].channel_loads().get(ship, 0), ThreatText.seen(r, 5.0 + step / 2)])
		told.append(str(seen))
		_done()
	assert_eq(told[0], told[1], "a round shot down out of sight")
	assert_eq(told[0], told[2], "a rocket that has dropped its torpedo out of sight")


func test_a_seeker_falling_silent_is_not_a_kill() -> void:
	var a := _ship("Alpha", Vector2.ZERO, ["esm"])
	var b := _ship("Bravo", Vector2(12, 0), ["esm"])
	var h := _build([a, b])
	var w := _fire(_strike(), Vector2(5, 12), Vector2(4, 2))
	h[3]._detect_weapons(1.0)
	assert_true(h[1].report_on(a, w).has_place(), "placed by crossed bearings")
	var closed: Array = []
	h[1].threat_closed.connect(func(_s: String, _r: ThreatReport, o: String, _u: Unit) -> void: closed.append(o))
	h[2].defeat_weapon(w, "INTERCEPTED", a)
	assert_true(closed.is_empty() and h[1].reports("BLUE").size() == 1, "all they know is that it stopped")
	_done()


# --- Local and shared pictures, and self-defence -------------------------------------------

func test_a_ship_off_the_link_defends_herself_and_tells_nobody_until_she_is_back() -> void:
	var alone := _ship("Alpha", Vector2.ZERO, ["radar"], false, [_sam()])
	var force := _ship("Bravo", Vector2(4, -60), ["radar"], true, [_sam(130.0)])
	var h := _build([alone, force])
	var w := _fire(_strike(), Vector2(0, 14), Vector2.ZERO)
	for second in 2:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	assert_eq(h[1].report_on(force, w), null, "the force has not been told")
	assert_true(h[1].reports_for(force).is_empty())
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 2.0), 1)
	assert_eq(alone.magazine_count("essm"), 15, "she answers it herself")
	assert_eq(force.magazine_count("essm"), 16, "her consort does not fire at what it has not been told of")
	var mine: ThreatReport = h[1].report_on(alone, w)
	alone.spec.has_datalink = true
	w.position = Vector2(300, 300)
	h[3]._detect_weapons(5.0)
	assert_eq(h[1].report_on(force, w), mine, "back in touch, she passes on what she had")
	assert_eq(mine.last_seen_s, 2.0, "with the time she last saw it, not now")
	assert_true(not mine.active())
	_done()


func test_a_silent_boats_detections_leave_no_gap_and_no_signal_until_she_reports() -> void:
	var boat := _ship("Boat", Vector2(0, 0), ["sonar"])
	boat.spec.domain = "subsurface"
	boat.spec.has_datalink = true
	boat.comms_enabled = true
	boat.depth_m = 150.0
	var force := _ship("Alpha", Vector2(100, 0), ["radar"])
	var h := _build([boat, force])
	var heard: Array = []
	h[1].threat_detected.connect(func(_s: String, r: ThreatReport) -> void: heard.append(r.number))
	var fish := _fire(_torpedo(), Vector2(0, 5), Vector2.ZERO, 601)
	h[3]._detect_weapons(1.0)
	assert_true(h[1].report_on(boat, fish).number < 0 and heard.is_empty(), "nothing outside the hull is told")
	assert_true(CommanderPicture.threats(h[1], "BLUE").is_empty())
	var shot := _fire(_strike(), Vector2(100, 12), Vector2(100, 0), 602)
	h[3]._detect_weapons(2.0)
	assert_eq(h[1].report_on(force, shot).number, 1, "the force's first is its number one: no gap says otherwise")
	boat.depth_m = SubmarineComms.DEPTH_M
	h[3]._detect_weapons(3.0)
	assert_eq(heard, [1, 2], "her torpedo is told of when she reports, once")
	assert_eq(CommanderPicture.threats(h[1], "BLUE").size(), 2)
	_done()


func test_a_round_held_on_two_pictures_is_told_once_and_shown_at_its_best() -> void:
	var merchant := _ship("Merchant", Vector2.ZERO, ["radar"], false)
	var escort := _ship("Escort", Vector2(0, -8), ["radar"])
	var h := _build([merchant, escort])
	var signals: Array = []
	h[1].threat_detected.connect(func(_s: String, r: ThreatReport) -> void: signals.append("seen %d" % r.number))
	h[1].threat_closed.connect(func(_s: String, r: ThreatReport, o: String, _u: Unit) -> void: signals.append("%s %d" % [o, r.number]))
	h[1].threat_lost.connect(func(_s: String, r: ThreatReport) -> void: signals.append("lost %d" % r.number))
	var w := _fire(_strike(), Vector2(0, 12), Vector2.ZERO)
	for second in 3:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	assert_eq(signals, ["seen 1"], "two pictures, one round")
	escort.radar_on = false
	for second in range(3, 60):
		h[3]._detect_weapons(1.0 + second)
	assert_true(h[1].report_on(escort, w) == null, "the force has given it up")
	var shown := CommanderPicture.threats(h[1], "BLUE")
	assert_true(shown.size() == 1 and shown[0].active() and shown[0].holder == merchant, "the commander is shown the report of the ship still watching")
	assert_eq(signals, ["seen 1"], "and nobody tells him it is lost")
	h[2].defeat_weapon(w, "INTERCEPTED", escort)
	h[1].on_weapon_resolved(w)
	assert_eq(signals, ["seen 1", "intercepted 1"])
	_done()


func test_coming_back_on_the_link_adds_to_what_the_force_has() -> void:
	var alone := _ship("Alpha", Vector2.ZERO, ["esm"], false)
	var force := _ship("Bravo", Vector2(4, 0), ["radar"])
	var h := _build([alone, force])
	var w := _fire(_strike(), Vector2(0, 11), Vector2.ZERO)
	for second in 4:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	force.radar_on = false
	h[3]._detect_weapons(5.0)
	alone.spec.has_datalink = true
	h[3]._detect_weapons(6.0)
	var r: ThreatReport = h[1].report_on(force, w)
	assert_true(r.has_place() and r.has_kinematics, "a bearing does not wipe out a place")
	assert_true(r.bearing_s >= 5.0, "and is not lost either")
	# What the force has seen the end of is not raised again by someone who had not heard.
	alone.spec.has_datalink = false
	force.radar_on = true
	h[3]._detect_weapons(7.0)
	w.position = Vector2(300, 300)
	alone.sensors.clear()
	h[3]._detect_weapons(8.0)
	w.position = Vector2(0, 9)
	h[3]._detect_weapons(9.0)
	h[2].defeat_weapon(w, "INTERCEPTED", force)
	alone.spec.has_datalink = true
	h[3]._detect_weapons(10.0)
	assert_true(h[1].reports("BLUE").is_empty(), "it stays shot down")
	_done()


func test_a_ship_that_goes_off_the_link_keeps_what_she_was_last_told() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, [])
	var force := _ship("Bravo", Vector2(4, 0), ["radar"])
	var h := _build([ship, force])
	var w := _fire(_strike(), Vector2(0, 14), Vector2.ZERO)
	for second in 3:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	ship.spec.has_datalink = false
	h[3]._detect_weapons(4.0)
	h[3]._detect_weapons(5.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_true(r != null and r.has_kinematics and not r.active() and r.holder == ship, "as it stood, growing old")
	assert_true(h[1].report_on(force, w).active() and h[1].report_on(force, w) != r)
	_done()


## Which ship is listed first in the scenario decides nothing.
func test_the_order_ships_are_listed_in_changes_neither_the_target_nor_the_type() -> void:
	for turned: bool in [false, true]:
		var a := _ship("Alpha", Vector2(1.2, 4), ["esm"])
		var b := _ship("Bravo", Vector2.ZERO, ["esm", "radar"])
		b.radar_on = false
		var h := _build([b, a] if turned else [a, b])
		var w := _fire(_strike("kh_test"), Vector2(0, 11), Vector2.ZERO)
		for second in 12:
			h[3]._detect_weapons(1.0 + second)
			if second >= 6 and not h[1].report_on(a, w).has_place():
				assert_eq(AirDefence.threatened_unit(h[0], "BLUE", h[1].report_on(a, w), h[1].now_s), b, "the steady bearing is hers, turned=%s t=%d" % [turned, second])
			_step(w, 1.0)
		assert_eq(h[1].report_on(a, w).type_name, "kh_test")
		_done()


func test_a_long_watch_still_measures_a_course() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 14), Vector2.ZERO)
	for second in 3:
		h[3]._detect_weapons(200000.0 + second)
		_step(w, 1.0)
	assert_true(h[1].report_on(ship, w).has_kinematics)
	_done()


## Chaff goes out by what is seen, so a round after someone else draws no more and no less of it.
func test_the_lock_does_not_decide_how_much_chaff_is_spent() -> void:
	var spent: Array = []
	for lock: String in ["her", "nobody", "consort"]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar", "esm"])
		var consort := _ship("Bravo", Vector2(8, 0), ["radar"])
		var h := _build([ship, consort])
		var w := _fire(_strike("slow", "active_radar_homing", 120.0), Vector2(0, 2.4), Vector2.ZERO)
		w.phase = Weapon.Phase.TERMINAL
		w.acquired = {"her": ship, "nobody": null, "consort": consort}[lock]
		for second in 60:
			h[3]._detect_weapons(1.0 + second)
			DefensiveResponse.run_cycle(h[0], h[1], h[2])
			DefensiveResponse.tick(ship, 1.0)
			_step(w, 1.0)
		spent.append([ship.decoys, consort.decoys])
		_done()
	assert_eq(spent, [[7, 8], [7, 8], [7, 8]])


func test_a_circling_torpedo_draws_no_canister_until_it_runs_in_again() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["sonar"])
	ship.spec.torpedo_decoy_count = 4
	ship.torpedo_decoys = 4
	var h := _build([ship])
	var w := _fire(_torpedo(), Vector2(0, 1.5), Vector2.ZERO)
	for second in 4:
		w.heading_deg = 180.0 + 12.0 * second
		_step(w, 1.0)
		h[1].begin_cycle(1.0 + second)
		if second == 1:
			ship.torpedo_decoys = 4
			ship.countermeasure_remaining_s = 0.0
			ship.countermeasure_reload_s = 0.0
		TorpedoDefence.run_cycle(h[0], h[1], h[2], 1.0 + second)
	assert_true(absf(h[1].report_on(ship, w).turn_deg_s) > 1.0, "its course is seen to swing")
	assert_eq(ship.torpedo_decoys, 3, "none after the one laid while it still seemed to run in")
	_done()


func test_a_ship_answers_a_seeker_she_only_hears() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar", "esm"], true, [_guided_sam()])
	ship.radar_on = false
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 9), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	assert_true(not h[1].report_on(ship, w).has_place())
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 1.0), 0, "a bearing is nothing to shoot along")
	assert_true(ship.radar_on, "but it is reason enough to light the radar")
	for second in 2:
		_step(w, 1.0)
		h[3]._detect_weapons(2.0 + second)
	assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 3.0), 1, "and then she shoots")
	_done()


func _guided_sam() -> WeaponSpec:
	var spec := _sam(25.0, "sm_test")
	spec.guidance = "fire_control_directed"
	spec.defence_layer = "area"
	return spec


func test_decoys_follow_what_was_heard_of_the_seeker() -> void:
	for guidance: String in ["active_radar_homing", "imaging_infrared"]:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar", "esm"])
		var h := _build([ship])
		var w := _fire(_strike("x", guidance), Vector2(0, 2.4), Vector2.ZERO)
		w.phase = Weapon.Phase.TERMINAL
		h[3]._detect_weapons(1.0)
		_step(w, 0.5)
		h[3]._detect_weapons(1.5)
		DefensiveResponse.run_cycle(h[0], h[1], h[2])
		assert_eq(ship.decoys, 7, guidance)
		assert_eq(ship.countermeasure_kind, "radar" if guidance == "active_radar_homing" else "infrared")
		_done()


func test_a_torpedo_heard_on_a_bearing_turns_the_ship_and_keeps_her_rounds_until_it_is_close() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["sonar"])
	ship.spec.torpedo_decoy_count = 4
	ship.torpedo_decoys = 4
	ship.speed_kn = 10.0
	var h := _build([ship])
	var w := _fire(_torpedo(), Vector2(0, 6), Vector2.ZERO)
	h[3]._detect_weapons(1.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	assert_true(r != null and not r.has_place(), "a hydrophone gives a bearing")
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 1.0)
	assert_true(ship.evasion_remaining_s <= 0.0, "a first hearing does not say whom it is for")
	for second in range(1, 7):
		_step(w, 1.0)
		h[3]._detect_weapons(1.0 + second)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 7.0)
	assert_true(ship.evasion_remaining_s > 0.0, "a bearing that does not move does: she runs from it")
	assert_eq(ship.torpedo_decoys, 4, "with no range she keeps her canisters")
	assert_true(w.heard_by.has(ship.id))
	w.position = Vector2(0, 1.8)
	h[3]._detect_weapons(2.0)
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 2.0)
	assert_true(h[1].report_on(ship, w).placed_now(), "her torpedo-defence set places it close in")
	assert_eq(ship.torpedo_decoys, 3)
	_done()


## A frigate on her way to a submarine hears it fire at the ships behind her, and goes on.
func test_a_ship_does_not_run_from_a_torpedo_meant_for_somebody_else() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["sonar"])
	var h := _build([ship])
	var w := _fire(_torpedo(), Vector2(0, 6), Vector2(7, -4))
	for second in 60:
		h[3]._detect_weapons(1.0 + second)
		TorpedoDefence.run_cycle(h[0], h[1], h[2], 1.0 + second)
		_step(w, 1.0)
	assert_true(h[1].report_on(ship, w) != null and ship.evasion_remaining_s <= 0.0, "she hears it and holds her course")
	_done()


## Close in, a weave or the ship's own turn moves the bearing. She goes on running all the same, and so
## does a consort that hears it as loud.
func test_a_torpedo_heard_loud_is_run_from_whatever_its_bearing_does() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["sonar"])
	var consort := _ship("Bravo", Vector2(0.4, 0.0), ["sonar"])
	var far := _ship("Charlie", Vector2(0.0, -9.0), ["sonar"])
	var h := _build([ship, consort, far])
	var w := _fire(_torpedo(), Vector2(0, 2.4), Vector2(9, 2.4))
	for second in 12:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	r.position = Vector2.INF
	r.fix_s = -1.0
	assert_true(not r.has_place() and r.drift_deg_s(ship.id) > AirDefence.STEADY_BEARING_DEG_S["torpedo"], "a bearing, and moving")
	assert_true(AirDefence.heard_loud(r, ship) and AirDefence.heard_loud(r, consort) and not AirDefence.heard_loud(r, far))
	TorpedoDefence.run_cycle(h[0], h[1], h[2], 13.0)
	assert_true(ship.evasion_remaining_s > 0.0 and consort.evasion_remaining_s > 0.0, "both run")
	assert_true(far.evasion_remaining_s <= 0.0, "the one that hears it faintly does not")
	_done()


# --- Reasons -------------------------------------------------------------------------------

## The reason shown is the reason the cycle acts on: whatever stops the shot is named, and with it
## removed the ship fires.
func test_the_reason_given_for_no_shot_is_the_one_that_stops_it() -> void:
	var cases := {
		"MAGAZINE EMPTY": [func(u: Unit) -> void: u.magazines["sm_test"] = 0, func(u: Unit) -> void: u.magazines["sm_test"] = 4],
		"RADAR SILENT": [func(u: Unit) -> void: u.emcon = Unit.Emcon.SILENT, func(u: Unit) -> void: u.emcon = Unit.Emcon.FREE],
		"X TO ENGAGE": [func(u: Unit) -> void: u.auto_air_defence = false, func(u: Unit) -> void: u.auto_air_defence = true],
		"WEAPONS HOLD": [func(u: Unit) -> void:
			u.auto_air_defence = false
			u.roe = Unit.Roe.HOLD, func(u: Unit) -> void: u.auto_air_defence = true],
		"CHANNELS FULL": [func(u: Unit) -> void: u.spec.fire_control_channels = 0, func(u: Unit) -> void: u.spec.fire_control_channels = 2],
		"LAUNCHERS OUT": [func(u: Unit) -> void: u.components["weapons"] = 0.0, func(u: Unit) -> void: u.components["weapons"] = 1.0],
	}
	for expected: String in cases:
		var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_guided_sam()])
		var h := _build([ship])
		var w := _fire(_strike(), Vector2(0, 12), Vector2.ZERO)
		for second in 3:
			h[3]._detect_weapons(1.0 + second)
			_step(w, 1.0)
		w.position = (h[1].report_on(ship, w) as ThreatReport).position
		(cases[expected][0] as Callable).call(ship)
		var r: ThreatReport = h[1].report_on(ship, w)
		var before := var_to_str(ship.magazines)
		var answer := DefenceAnswer.force(h[0], h[1], h[2], r, ship, 3.0)
		assert_eq(answer["short"], expected, str(answer["text"]))
		assert_eq(var_to_str(ship.magazines), before, "asking fires nothing")
		assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 3.0), 0, "%s: the cycle does not fire" % expected)
		(cases[expected][1] as Callable).call(ship)
		assert_eq(DefenceAnswer.force(h[0], h[1], h[2], r, ship, 3.0)["state"], "ready", expected)
		assert_eq(AirDefence.run_cycle(h[0], h[1], h[2], 3.0), 1, "%s: put right, it does" % expected)
		assert_eq(DefenceAnswer.force(h[0], h[1], h[2], r, ship, 3.0)["state"], "engaging")
		_done()


## The close-in gun always has the round "in reach soon". It must not hide why the missiles wait.
func test_a_gun_in_waiting_does_not_hide_why_the_missiles_hold() -> void:
	var gun := _sam(1.0, "gun_test")
	gun.type = "ciws"
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_guided_sam(), gun])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 12), Vector2.ZERO)
	for second in 3:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	ship.emcon = Unit.Emcon.SILENT
	var r: ThreatReport = h[1].report_on(ship, w)
	var answer := DefenceAnswer.force(h[0], h[1], h[2], r, ship, 3.0)
	assert_eq(answer["short"], "RADAR SILENT")
	assert_true(str(answer["text"]).contains("gun_test"), "and the gun is mentioned after it: %s" % answer["text"])
	_done()


func test_a_ballistic_round_still_too_high_is_waited_for_and_its_missiles_are_kept_for_it() -> void:
	var both := _guided_sam()
	both.target_types = PackedStringArray(["missile", "ballistic"])
	both.max_range_nm = 200.0
	both.intercept_max_altitude_m = 30000.0
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_sam(), both])
	ship.magazines["sm_test"] = 4
	var h := _build([ship])
	var high := _strike("df", "ballistic", 5000.0, 90000.0)
	high.profile = "ballistic"
	var w := _fire(high, Vector2(0, 90), Vector2.ZERO, 700)
	var cruise := _fire(_strike(), Vector2(0, 16), Vector2.ZERO, 701)
	for second in 3:
		h[3]._detect_weapons(1.0 + second)
	var answer := DefenceAnswer.force(h[0], h[1], h[2], h[1].report_on(ship, w), ship, 3.0)
	assert_eq(answer["short"], "TOO HIGH YET", str(answer["text"]))
	ship.magazines["essm"] = 4
	for spec: WeaponSpec in ship.weapons:
		if spec.id == "essm":
			spec.max_range_nm = 5.0
	answer = DefenceAnswer.force(h[0], h[1], h[2], h[1].report_on(ship, cruise), ship, 3.0)
	assert_true(not str(answer["text"]).begins_with("sm_test ready"), "the ballistic missile is not promised to a cruise missile: %s" % answer["text"])
	_done()


func test_a_round_out_of_reach_is_given_the_time_it_comes_into_it() -> void:
	var ship := _ship("Alpha", Vector2.ZERO, ["radar"], true, [_sam(6.0)])
	var h := _build([ship])
	var w := _fire(_strike(), Vector2(0, 12), Vector2.ZERO)
	for second in 2:
		h[3]._detect_weapons(1.0 + second)
		_step(w, 1.0)
	var r: ThreatReport = h[1].report_on(ship, w)
	var answer := DefenceAnswer.force(h[0], h[1], h[2], r, ship, 2.0)
	assert_eq(answer["state"], "queued")
	assert_near(answer["wait_s"], (r.position.y - 6.0) / w.speed_nm_per_s(), 0.1)
	assert_true(str(answer["text"]).contains("nominal"), "a catalogue reach is called one: %s" % answer["text"])
	_done()


# --- Reading changes nothing; saves; time --------------------------------------------------

const RAID := "res://data/scenarios/gulf_01_hormuz.json"


func _raid(seed: int) -> Simulation:
	SimClock.set_paused(true)
	var sim := Simulation.new()
	sim.seed_override = seed
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(RAID))
	return sim


func _advance_to_raid(sim: Simulation) -> void:
	for step in 400:
		SimClock.advance(5.0)
		if sim.threat_manager.reports("BLUE").size() >= 2:
			return


func _free_sim(sim: Simulation) -> void:
	sim.unit_manager.clear()
	sim.free()


func test_reading_the_threat_picture_changes_nothing_in_the_battle() -> void:
	var sim := _raid(4)
	_advance_to_raid(sim)
	assert_true(sim.threat_manager.reports("BLUE").size() >= 2, "a raid is held")
	var before := var_to_bytes(SimSnapshot.capture(sim))
	var now := SimClock.sim_time
	for repeat in 3:
		var entries := CommanderPicture.inbound(sim.unit_manager, sim.threat_manager, "BLUE")
		for entry: Dictionary in entries:
			var r: ThreatReport = entry["report"]
			var answer := DefenceAnswer.force(sim.unit_manager, sim.threat_manager, sim.weapon_manager, r, entry["target"], now)
			ThreatText.card(r, entry, now, DefenceAnswer.line(answer))
			CdsMenus.weapon_items(r, [entry["target"]], true, true)
		for u: Unit in sim.unit_manager.get_engageable_units("BLUE"):
			WorldPresentation.weapon_entries(sim.weapon_manager, sim.threat_manager, "BLUE", u)
	assert_true(var_to_bytes(SimSnapshot.capture(sim)) == before)
	_free_sim(sim)


## Pictures are read in the order they were filed. One that emptied and filled again has to stand where
## a reloaded game would put it, or the two go on in different orders.
func test_a_picture_that_emptied_keeps_no_place_a_save_would_lose() -> void:
	var first := _ship("Alpha", Vector2.ZERO, ["radar"], false)
	var second := _ship("Bravo", Vector2(4, 0), ["radar"], false)
	var h := _build([first, second])
	var tm: ThreatManager = h[1]
	tm.mark_detected("BLUE", _fire(_strike(), Vector2(0, 9), Vector2.ZERO, 501), 1.0, first)
	tm._drop(tm.all_reports()[0])
	tm.mark_detected("BLUE", _fire(_strike(), Vector2(1, 9), Vector2.ZERO, 502), 2.0, second)
	tm.mark_detected("BLUE", _fire(_strike(), Vector2(2, 9), Vector2.ZERO, 503), 3.0, first)
	var before := tm.all_reports().map(func(r: ThreatReport) -> int: return r.weapon_id)
	tm.restore_reports(tm.all_reports())
	tm.mark_detected("BLUE", _fire(_strike(), Vector2(3, 9), Vector2.ZERO, 504), 4.0, second)
	assert_eq(before, [502, 503], "in the order they were filed")
	assert_eq(tm.all_reports().map(func(r: ThreatReport) -> int: return r.weapon_id), [502, 504, 503])
	_done()


func test_a_save_keeps_reports_held_coasting_and_private() -> void:
	var sim := _raid(4)
	_advance_to_raid(sim)
	var tm := sim.threat_manager
	var r: ThreatReport = tm.reports("BLUE")[0]
	r.status = ThreatReport.Status.STALE
	var ship: Unit = sim.unit_manager.get_engageable_units("BLUE")[0]
	var snap := SimSnapshot.capture(sim)
	assert_eq(SimSnapshot.validate(snap), "")
	assert_eq(sim.restore_snapshot(snap), "")
	var again := SimSnapshot.capture(sim)
	for key: String in snap:
		assert_true(var_to_bytes(again[key]) == var_to_bytes(snap[key]), "%s restored to the byte" % key)
	assert_eq(sim.threat_manager.reports("BLUE")[0].status, ThreatReport.Status.STALE)
	for damage: Callable in [
		func(d: Dictionary) -> void: d["number"] = 0,
		func(d: Dictionary) -> void: d["number"] = 100000,
		func(d: Dictionary) -> void: d["category"] = "teapot",
		func(d: Dictionary) -> void: d["position"] = Vector2(NAN, 0),
		func(d: Dictionary) -> void: d["last_seen_s"] = "late",
		func(d: Dictionary) -> void: d["_fixes"] = [3, 4],
		func(d: Dictionary) -> void: d["turn_deg_s"] = NAN,
		func(d: Dictionary) -> void: d["listeners"] = {1: "loud"},
		func(d: Dictionary) -> void: d["picture"] = "nowhere"]:
		var bad: Dictionary = snap.duplicate(true)
		damage.call(bad["threat_reports"][0])
		assert_true(SimSnapshot.validate(bad) != "", "a damaged report is refused")
	for book: Array in [["_next_number", {"BLUE": []}], ["_numbers", {"BLUE": 5}], ["_payloads", {"x": "y"}], ["_closed", {"BLUE": {1: "x"}}], ["now_s", NAN]]:
		var bad: Dictionary = snap.duplicate(true)
		bad["managers"]["ThreatManager"][book[0]] = book[1]
		assert_true(SimSnapshot.validate(bad) != "", "%s is checked" % book[0])
	# A save from before there were reports: the cycle's detections are taken up quietly.
	var old: Dictionary = snap.duplicate(true)
	old.erase("threat_reports")
	for key: String in ["_numbers", "_next_number", "_next_private", "_closed", "_dropped", "_payloads", "_on_link", "now_s"]:
		(old["managers"]["ThreatManager"] as Dictionary).erase(key)
	assert_eq(SimSnapshot.validate(old), "")
	var calls: Array = []
	sim.threat_manager.threat_detected.connect(func(_s: String, _r: ThreatReport) -> void: calls.append(1))
	assert_eq(sim.restore_snapshot(old), "")
	assert_eq(sim.threat_manager.get_threats("BLUE").size() > 0, not sim.threat_manager.reports("BLUE").is_empty())
	assert_true(calls.is_empty(), "nothing is announced over again")
	assert_true(ship != null)
	_free_sim(sim)


func test_compression_and_pauses_do_not_change_what_is_reported() -> void:
	var states: Array = []
	for step: float in [0.25, 5.0]:
		var sim := _raid(4)
		_advance_to_raid(sim)
		for i in int(60.0 / step):
			SimClock.advance(step)
			if step < 1.0 and i % 40 == 0:
				CommanderPicture.inbound(sim.unit_manager, sim.threat_manager, "BLUE")
		states.append(var_to_bytes(SimSnapshot.capture(sim)))
		_free_sim(sim)
	assert_true(states[0] == states[1])
