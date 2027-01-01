extends TestCase
## Faults found in the January 2027 review: reports that two ships file in one look, bearings that
## belong to somebody else, clock comparisons late in a long watch, and a sweep's one try at a mine.


func _unit(um: UnitManager, name: String, at: Vector2) -> Unit:
	var p := PlatformSpec.new()
	p.short_name = "FFG Test"
	p.max_speed_kn = 30.0
	p.health = 100.0
	p.has_datalink = true
	p.domain = "surface"
	var u := Unit.new()
	u.spec = p
	u.faction = "BLUE"
	u.callsign = name
	u.position = at
	um.add_unit(u)
	return u


func _line(u: Unit, bearing: float, close := false) -> Dictionary:
	return {"source": "sonar", "origin": u.position, "bearing_deg": bearing, "accuracy_deg": 1.0, "close": close}


func _report(category := "torpedo") -> ThreatReport:
	var r := ThreatReport.new()
	r.category = category
	r.faction = "BLUE"
	r.picture = "BLUE"
	return r


## A torpedo circling at ten degrees a second-look, warned of by one ship or by two at once.
func _turn_seen_by(observers: int) -> float:
	var r := _report()
	var at := Vector2.ZERO
	for i in 6:
		at += Geo.heading_to_vector(i * 10.0) * 0.0125
		for k in observers:
			r.observe({"source": "torpedo_warning", "position": at, "error_nm": 0.3}, null, 10.0 + i)
	return r.turn_deg_s


func test_a_second_ships_look_does_not_hide_that_a_torpedo_is_circling() -> void:
	assert_near(_turn_seen_by(1), 10.0, 0.1)
	assert_near(_turn_seen_by(2), 10.0, 0.1, "two ships warned in one look")


func test_a_ship_turns_away_on_her_own_bearing_not_a_consorts() -> void:
	var um := UnitManager.new()
	var tm := ThreatManager.new()
	# A torpedo between two ships: their lines are one line and give no range.
	var west := _unit(um, "West", Vector2(-2, 0))
	var east := _unit(um, "East", Vector2(2, 0))
	for u in [west, east]:
		u.heading_deg = 0.0
	var w := Weapon.new()
	w.id = 7
	w.faction = "RED"
	w.spec = WeaponSpec.new()
	w.spec.type = "torpedo"
	w.spec.profile = "subsurface"
	for i in 3:
		tm.begin_cycle(1.0 + i)
		tm.mark_detected("BLUE", w, 1.0 + i, west, _line(west, 90.0, true))
		tm.mark_detected("BLUE", w, 1.0 + i, east, _line(east, 270.0, true))
	assert_true(not tm.report_on(east, w).has_place(), "bearings only")
	assert_true(DefensiveResponse.start_evasion(west, um, tm, "away"))
	assert_near(west.evasion_course_deg, 270.0, 0.1)
	assert_true(DefensiveResponse.start_evasion(east, um, tm, "away"))
	assert_near(east.evasion_course_deg, 90.0, 0.1, "away from it, not into it")
	# The opposing force turns on the same bearing.
	var ai := AIController.new()
	ai.faction = "BLUE"
	ai.unit_manager = um
	ai.threat_manager = tm
	ai._do_defend(east, ai._board(east), ai._inbound_on(east), 3.0)
	assert_near(east.ordered_heading_deg, 90.0, 0.1, "the computer's ship too")
	for node: Node in [ai, um, tm]:
		node.free()


func _seconds_held_as_hers(category: String, drift_deg_s: float) -> int:
	var um := UnitManager.new()
	var ship := _unit(um, "Ship", Vector2.ZERO)
	var r := _report(category)
	var held := 0
	for i in 80:
		r.observe(_line(ship, fposmod(90.0 + drift_deg_s * i, 360.0)), ship, 100.0 + i)
		if i >= 10 and AirDefence.assess(r, 100.0 + i, [ship] as Array[Unit]).get("unit") == ship:
			held += 1
	um.free()
	return held


func test_a_bearing_heard_for_a_long_time_is_judged_without_a_break() -> void:
	assert_eq(_seconds_held_as_hers("torpedo", 0.0), 70, "a steady one is hers all along")
	assert_eq(_seconds_held_as_hers("missile", 1.0), 0, "one going past never becomes hers")


func test_a_long_watch_still_moves_its_plots() -> void:
	# Thirty hours in, a second is still a second.
	for start: float in [100.0, 108000.0]:
		var tm := TrackManager.new()
		var target := Unit.new()
		target.spec = PlatformSpec.new()
		target.spec.domain = "surface"
		target.faction = "RED"
		for i in 60:
			target.position = Vector2(i * 0.01, 0)
			tm.observe("BLUE", target, target.position, 0.5, 1.0, start + i, 1.0, 10.0)
			tm.tick(start + i, 1.0)
		var t := tm.find_track("BLUE", target)
		assert_true(t != null and t.has_kinematics, "a course is worked at %.0f s" % start)
		assert_near(t.speed_kn, 36.0, 1.0, "speed at %.0f s" % start)
		assert_near(t.position.x, target.position.x, 0.05, "the plot keeps up at %.0f s" % start)
		# An unseen contact ages from the first second it is missed.
		var error := t.error_major_nm
		tm.tick(start + 60.0, 1.0)
		assert_true(t.error_major_nm > error, "its error grows at %.0f s" % start)
		tm.free()


func test_a_towed_sweep_has_one_try_at_a_mine_and_does_not_shield_her_from_it() -> void:
	var um := UnitManager.new()
	var ship := _unit(um, "Sweeper", Vector2.ZERO)
	ship.spec = DataDB.platform("usn_lcs_independence")
	ship.mine_neutralisers = 0
	ship.heading_deg = 0.0
	ship.speed_kn = 8.0
	var mm := MineManager.new()
	mm.unit_manager = um
	mm.weapon_manager = WeaponManager.new()
	mm.rng.seed = 11
	var swept := [0]
	mm.mine_cleared.connect(func(_m: NavalMine, _u: Unit, _how: String) -> void: swept[0] += 1)
	var struck := 0
	for n in 400:
		var mine := NavalMine.new()
		mine.id = n + 1
		mine.faction = "RED"
		mine.kind = "moored"
		mine.position = Vector2(0.02, 0)
		ship.health = ship.spec.health
		ship.alive = true
		# Down one lane, a second at a time.
		for s in 280:
			ship.position = Vector2(0, -0.3 + s * 8.0 / 3600.0)
			mm._meet(ship, [mine] as Array[NavalMine])
			mm._clear(ship, [mine] as Array[NavalMine], true)
			if not mine.live():
				break
		if ship.health < ship.spec.health:
			struck += 1
	assert_near(swept[0] / 400.0, MineManager.SWEEP_CHANCE, 0.08, "one chance a pass")
	assert_true(struck > 0, "a mine the sweep leaves can still find her")
	mm.weapon_manager.free()
	mm.free()
	um.free()


func test_a_save_from_before_these_fixes_still_loads() -> void:
	var sim := Simulation.new()
	Engine.get_main_loop().root.add_child(sim)
	assert_true(sim.load_scenario("res://tests/january", {"name": "Old save", "seed": 5,
		"units": [{"platform": "usn_ddg_arleigh_burke_iia", "callsign": "Escort", "faction": "BLUE", "position_nm": [40, 40]}],
		"objectives": {"text": "Hold", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 9000, "text": "Held"}], "loss": []},
		"map": {"center_nm": [0, 0], "extent_nm": 200, "open_water": true}}))
	sim.ai_enabled = false
	var w := Weapon.new()
	w.id = 1
	w.faction = "RED"
	w.spec = DataDB.weapon("usn_mk48")
	if w.spec == null:
		w.spec = sim.unit_manager.units[0].weapons[0]
	sim.threat_manager.mark_detected("BLUE", w, 0.0, sim.unit_manager.units[0])
	var snap := sim.capture_snapshot()
	assert_eq(snap["threat_reports"].size(), 1)
	for r: Dictionary in snap["threat_reports"]:
		r.erase("_earlier_course")
	assert_eq(SimSnapshot.validate(snap), "")
	assert_eq(sim.restore_snapshot(snap), "")
	assert_eq(sim.threat_manager.all_reports().size(), 1)
	snap["threat_reports"][0]["_earlier_course"] = "north"
	assert_true(SimSnapshot.validate(snap) != "", "a damaged record is refused")
	sim.free()
