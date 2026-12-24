extends TestCase
## The standing attack: one order closes a platform to weapon range on the held plot, chooses
## the weapon, fires, and keeps firing until the contact is destroyed or lost. The task reads
## the plot only; the one truth lookup is the manager ending every attack on a unit that sank.

const DT := 0.25


func _platform(hp := 100.0, air := false) -> PlatformSpec:
	var p := PlatformSpec.new()
	p.short_name = "Test"
	p.max_speed_kn = 28.0
	p.cruise_speed_kn = 14.0
	p.turn_rate_deg_s = 6.0
	p.accel_kn_s = 1.0
	p.health = hp
	if air:
		p.domain = "air"
		p.max_speed_kn = 400.0
		p.cruise_speed_kn = 300.0
		p.cruise_altitude_m = 3000.0
		p.max_altitude_m = 9000.0
		p.altitude_rate_m_s = 20.0
		p.endurance_s = 36000.0
		p.turn_rate_deg_s = 3.0
	return p


func _asm(max_range := 60.0, rounds_damage := 40.0) -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_asm"
	w.display_name = "Test ASM"
	w.short_name = "ASM"
	w.type = "asm"
	w.max_range_nm = max_range
	w.min_range_nm = 2.0
	w.speed_kn = 480.0
	w.turn_rate_deg_s = 30.0
	w.seeker_range_nm = 8.0
	w.damage = rounds_damage
	w.base_pk = 1.0
	w.salvo_default = 2
	w.launch_interval_s = 4.0
	return w


func _gun() -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_gun"
	w.display_name = "Test gun"
	w.short_name = "GUN"
	w.type = "gun"
	w.max_range_nm = 10.0
	w.min_range_nm = 0.0
	w.speed_kn = 1500.0
	w.seeker_range_nm = 0.0
	w.damage = 15.0
	w.base_pk = 1.0
	w.salvo_default = 4
	w.launch_interval_s = 2.0
	return w


func _torpedo() -> WeaponSpec:
	var w := WeaponSpec.new()
	w.id = "test_torpedo"
	w.display_name = "Test torpedo"
	w.type = "torpedo"
	w.target_types = PackedStringArray(["subsurface", "surface"])
	w.max_range_nm = 12.0
	w.min_range_nm = 0.5
	w.speed_kn = 50.0
	w.damage = 90.0
	w.base_pk = 1.0
	w.salvo_default = 2
	return w


func _unit(faction: String, pos: Vector2, hp := 100.0, weapons: Array = [], rounds := 8, air := false) -> Unit:
	var u := Unit.new()
	u.spec = _platform(hp, air)
	u.faction = faction
	u.callsign = "%s-%d" % [faction, randi() % 1000]
	u.position = pos
	u.health = hp
	u.heading_deg = 0.0
	u.ordered_heading_deg = 0.0
	if air:
		u.flight_state = Unit.FlightState.AIRBORNE
		u.fuel_s = u.spec.endurance_s
		u.altitude_m = u.spec.cruise_altitude_m
	for w: WeaponSpec in weapons:
		u.weapons.append(w)
		u.magazines[w.id] = rounds
	return u


func _track(target: Unit, pos: Vector2, identity := "HOSTILE") -> Track:
	var t := Track.new()
	t.id = "T1076"
	t.owner_faction = "BLUE"
	t.truth = target
	t.position = pos
	t.status = Track.Status.ACTIVE
	t.domain = target.spec.domain
	t.identity = identity
	t.classification = Track.Classification.CLASS_KNOWN if identity != "UNKNOWN" else Track.Classification.SURFACE
	t.known_class = target.spec.short_name
	return t


class Harness:
	extends RefCounted
	var um: UnitManager
	var wm: WeaponManager
	var now := 0.0
	var ended: Array = []

	# Spec change (observed information): attacks used to end on the unit's true
	# death with nobody looking. The harness has no sensors, so a stand-in lookout reports.
	func advance(seconds: float) -> void:
		var steps := int(round(seconds / 0.25))
		for i in steps:
			now += 0.25
			TestCase.keep_attacked_in_sight(um, now)
			um.tick(0.25, now)
			wm.tick(0.25, now)

	## Ticks until the predicate holds, at most `limit_s` of simulation time. Returns success.
	func until(predicate: Callable, limit_s: float) -> bool:
		var steps := int(round(limit_s / 0.25))
		for i in steps:
			if predicate.call():
				return true
			now += 0.25
			TestCase.keep_attacked_in_sight(um, now)
			um.tick(0.25, now)
			wm.tick(0.25, now)
		return predicate.call()

	func free_all() -> void:
		um.free()
		wm.free()


func _harness(units: Array) -> Harness:
	Terrain.clear()
	var h := Harness.new()
	h.um = UnitManager.new()
	for u: Unit in units:
		h.um.add_unit(u)
	h.wm = WeaponManager.new()
	h.wm.unit_manager = h.um
	h.wm.rng.seed = 7
	h.um.weapon_manager = h.wm
	h.um.attack_ended.connect(func(u: Unit, t: Track, reason: String) -> void: h.ended.append([u, t, reason]))
	return h


# --- The loop ---------------------------------------------------------------------------

func test_confirmed_loss_retires_contact_and_refuses_followup_orders() -> void:
	var spec := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [spec])
	var target := _unit("RED", Vector2(0, 20))
	var h := _harness([shooter, target])
	var tm := TrackManager.new()
	tm.observe("BLUE", target, target.position, 1.0, 1.0, 1.0, 1.0, 20.0)
	var t := tm.find_track("BLUE", target)
	t.domain = "surface"
	t.identity = "HOSTILE"
	t.damage_estimate = 100.0
	assert_true(h.um.issue_order(shooter, Order.attack(t)), "a damage estimate is not a kill report")
	assert_true(h.wm.engagement_check(shooter, spec, t, 1.0).ok)
	# Spec change (observed information): the loss itself used to end the attack and mark
	# the plot. It now leaves both alone until somebody reports it.
	h.wm.unit_destroyed.connect(tm.on_unit_destroyed)
	h.wm.unit_destroyed.emit(target, "BLUE")
	assert_eq(shooter.attack_track, t, "nobody has seen it go down")
	assert_true(not t.confirmed_destroyed)
	see_destroyed(t, 1.0)
	h.um.tick(0.25, 1.25)
	assert_eq(shooter.attack_track, null)
	assert_true(t.confirmed_destroyed)
	assert_eq(TacticalMap.default_contact_verb(t), "")
	assert_eq(UnitManager.attack_rejection(shooter, t), "Target destroyed")
	assert_true(not h.um.issue_order(shooter, Order.attack(t)))
	var retry := Order.engage(t, spec.id, 1)
	assert_true(not h.um.issue_order(shooter, retry))
	assert_eq(retry.receipt, "target destroyed")
	tm.tick(1.0, 0.25)
	assert_true(tm.get_tracks("BLUE").is_empty())
	assert_eq(tm.find_track("BLUE", target), null)
	assert_eq(t.status, Track.Status.LOST)
	tm.free()
	h.free_all()


func test_attack_order_plots_the_intercept_then_closes_and_fires_without_further_orders() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 80))
	var t := _track(target, Vector2(0, 80))
	var h := _harness([shooter, target])
	assert_true(h.um.issue_order(shooter, Order.attack(t)), "a classified hostile is a legal attack even out of range")
	assert_eq(shooter.attack_track, t, "the task is recorded without a simulation tick")
	assert_eq(shooter.attack_phase, "Intercept track")
	assert_eq(shooter.waypoints.size(), 1, "the intercept leg is plotted while still paused")
	assert_near(shooter.waypoints[0].distance_to(t.position), 48.0, 0.01, "to a standoff inside the envelope, not its edge")
	assert_eq(shooter.magazines[asm.id], 8, "nothing is fired out of range")
	assert_near(shooter.ordered_speed_kn, 0.85 * shooter.spec.max_speed_kn, 0.01, "a ship that has to close does not dawdle at cruise")
	h.um.issue_order(shooter, Order.set_speed(28.0))
	var fired := h.until(func() -> bool: return shooter.attack_rounds_fired > 0, 3600.0)
	assert_true(fired, "the ship closes and fires on its own")
	assert_true(shooter.position.distance_to(t.position) <= 60.5, "the salvo goes as soon as the contact is in range")
	assert_true(shooter.position.distance_to(t.position) > 55.0, "not after a needless run to the standoff")
	assert_eq(shooter.magazines[asm.id], 6, "one salvo of the weapon's default size")
	assert_true(shooter.attack_phase.begins_with("Engaging track"), shooter.attack_phase)
	assert_true(h.ended.is_empty(), "the task is still running while rounds are away")
	var destroyed := h.until(func() -> bool: return not h.ended.is_empty(), 1800.0)
	assert_true(destroyed, "the attack keeps firing until the target is sunk")
	assert_eq(h.ended.size(), 1, "one completion report per task")
	assert_eq(h.ended[0], [shooter, t, "Target destroyed"])
	assert_eq(shooter.attack_track, null)
	assert_eq(shooter.attack_result, "Target destroyed")
	assert_eq(shooter.attack_track_id, t.id, "the result stays readable against the track it concerned")
	assert_true(not target.alive)
	assert_eq(shooter.magazines[asm.id], 4, "a second salvo was needed; nothing beyond it")
	var left: int = shooter.magazines[asm.id]
	h.advance(120.0)
	assert_eq(shooter.magazines[asm.id], left, "a finished attack spends nothing more")
	assert_true(shooter.waypoints.is_empty(), "the ship holds where the attack ended")
	h.free_all()


func test_in_range_attack_fires_at_once_holds_station_and_assesses_between_salvos() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 500.0)
	var t := _track(target, Vector2(0, 30))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	assert_true(shooter.waypoints.is_empty(), "inside the envelope there is no intercept leg")
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 2, "the first salvo goes on the first tick")
	assert_eq(shooter.ordered_speed_kn, 0.0, "the ship holds station inside the envelope")
	assert_eq(shooter.attack_phase, "Engaging track")
	h.advance(DT)
	# Spec change (observed information): the line counted the rounds still flying ("2 rounds away"),
	# which told of each one as it ended. It gives what was fired and when it is due.
	assert_true(shooter.attack_phase.begins_with("Engaging track · 1 round fired, ") and shooter.attack_phase.contains("due in "), shooter.attack_phase)
	var arrived := h.until(func() -> bool: return h.wm.in_flight.all(func(w: Weapon) -> bool: return w.phase == Weapon.Phase.DEAD), 900.0)
	assert_true(arrived, "the salvo resolves")
	# Spec change (observed information): the look used to open as the last round ended. It opens when
	# the salvo was due, a second later here.
	h.advance(maxf(shooter.salvo_due_s - h.now, 0.0) + DT)
	assert_eq(shooter.attack_rounds_fired, 2, "no second salvo until the plot has been read")
	assert_eq(shooter.attack_phase, "Engaging track · assessing")
	h.advance(UnitManager.ATTACK_ASSESS_S + DT)
	assert_eq(shooter.attack_rounds_fired, 4, "then the next salvo goes")
	assert_true(target.alive and target.health < 500.0, "the target is hurt, not sunk, so the attack continues")
	assert_true(h.ended.is_empty())
	assert_true(shooter.position.length() < 0.5, "the ship never moved: it was in range from the start")
	h.free_all()


func test_attack_falls_to_the_next_weapon_when_a_magazine_empties() -> void:
	var asm := _asm(60.0)
	var gun := _gun()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm, gun], 20)
	shooter.magazines[asm.id] = 2
	var target := _unit("RED", Vector2(0, 20), 800.0)
	var t := _track(target, Vector2(0, 20))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.um.issue_order(shooter, Order.set_speed(28.0))
	assert_eq(shooter.attack_track, t, "a speed order supports the attack rather than replacing it")
	h.advance(DT)
	assert_eq(shooter.magazines[asm.id], 0, "the missiles go first: longest reach, guns last")
	var closing := h.until(func() -> bool: return shooter.attack_phase == "Intercept track", 1200.0)
	assert_true(closing, "with the missiles gone the ship closes to gun range")
	assert_eq(shooter.waypoints.size(), 1)
	assert_near(shooter.waypoints[0].distance_to(t.position), 8.0, 0.01, "to the gun's standoff")
	assert_eq(shooter.ordered_speed_kn, 28.0, "at the speed the commander chose")
	var gunfire := h.until(func() -> bool: return shooter.magazines[gun.id] < 20, 4000.0)
	assert_true(gunfire, "and opens fire with the gun")
	assert_eq(shooter.magazines[gun.id], 16, "a gun salvo of its default size")
	assert_true(shooter.position.distance_to(t.position) <= 10.5, "fired as soon as the gun reaches")
	h.free_all()


func test_magazines_empty_ends_the_task_with_a_report() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm], 2)
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	var done := h.until(func() -> bool: return not h.ended.is_empty(), 1200.0)
	assert_true(done)
	assert_eq(h.ended[0][2], "Magazines empty")
	assert_eq(shooter.attack_result, "Magazines empty")
	h.free_all()


func test_the_last_salvo_is_followed_until_it_resolves_before_returning_to_station() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm], 2)
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, target.position)
	var h := _harness([shooter, target])
	assert_true(h.um.issue_order(shooter, Order.patrol_box(Vector2(-5, -5), Vector2(5, 5))))
	shooter.auto_return = true
	assert_true(h.um.issue_order(shooter, Order.attack(t)))
	h.advance(5.0)
	assert_eq(shooter.magazine_count(asm.id), 0)
	assert_true(h.wm.committed_rounds(shooter, asm, t) > 0, "the final salvo is still in flight")
	assert_eq(shooter.attack_track, t, "the crew still supports and observes its final salvo")
	assert_true(shooter.on_station(), "in reach from her circuit, she fires from it and never leaves it")
	assert_true(h.ended.is_empty(), "empty magazines are not a completed engagement while rounds are away")
	assert_true(h.until(func() -> bool: return not h.ended.is_empty(), 900.0))
	assert_eq(h.wm.committed_rounds(shooter, asm, t), 0)
	assert_eq(h.ended[0][2], "Magazines empty")
	assert_true(shooter.on_station())
	h.free_all()


func test_a_reported_kill_cannot_start_or_continue_a_standing_attack() -> void:
	var asm := _asm()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 80))
	var t := _track(target, target.position)
	var h := _harness([shooter, target])
	assert_true(h.um.issue_order(shooter, Order.attack(t)))
	t.confirmed_destroyed = true  # reported by another platform, while this ship is closing
	t.damage_estimate = 100.0
	h.advance(DT)
	assert_eq(shooter.attack_track, null)
	assert_eq(shooter.attack_result, "Target destroyed")
	assert_true(not h.um.issue_order(shooter, Order.attack(t)), "a second right-click must not restart it")
	assert_eq(shooter.magazine_count(asm.id), 8)
	h.free_all()


# --- Rejections -------------------------------------------------------------------------

func test_attack_is_refused_for_protected_lost_unidentified_and_unarmed_cases() -> void:
	var asm := _asm()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30))
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30), "NEUTRAL")), "Protected identity")
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30), "FRIENDLY")), "Protected identity")
	var lost := _track(target, Vector2(0, 30))
	lost.status = Track.Status.LOST
	assert_eq(UnitManager.attack_rejection(shooter, lost), "Contact lost")
	var unknown := _track(target, Vector2(0, 30), "UNKNOWN")
	unknown.domain = ""
	unknown.classification = Track.Classification.UNKNOWN
	assert_eq(UnitManager.attack_rejection(shooter, unknown), "Identify contact first")
	unknown.domain = "surface"
	assert_eq(UnitManager.attack_rejection(shooter, unknown), "", "weapons free may attack an unidentified surface contact")
	shooter.roe = Unit.Roe.TIGHT
	assert_eq(UnitManager.attack_rejection(shooter, unknown), "Identify contact first (weapons tight)")
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30))), "", "weapons tight may attack a hostile")
	shooter.roe = Unit.Roe.HOLD
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30))), "Weapons hold")
	shooter.roe = Unit.Roe.FREE
	var sub := _unit("RED", Vector2(0, 5))
	sub.spec.domain = "subsurface"
	var sub_track := _track(sub, Vector2(0, 5))
	assert_eq(UnitManager.attack_rejection(shooter, sub_track), "No suitable weapon aboard", "an anti-ship missile cannot attack a submarine")
	shooter.magazines[asm.id] = 0
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30))), "Magazines empty")
	shooter.magazines[asm.id] = 8
	var bearing := _track(target, Vector2(0, 30))
	bearing.bearing_only = true
	bearing.tma_quality = 0.0
	assert_eq(UnitManager.attack_rejection(shooter, bearing), "Contact range unresolved", "a missile needs a range")
	var boat := _unit("BLUE", Vector2.ZERO, 100.0, [_torpedo()])
	assert_eq(UnitManager.attack_rejection(boat, bearing), "", "a torpedo may run down a bearing")
	assert_eq(UnitManager.attack_rejection(shooter, _track(target, Vector2(0, 30)), "test_gun"), "Weapon not aboard")
	assert_eq(UnitManager.attack_rejection(shooter, sub_track, "test_asm"), "Wrong weapon for contact")
	var unarmed := _unit("BLUE", Vector2.ZERO)
	assert_eq(UnitManager.attack_rejection(unarmed, _track(target, Vector2(0, 30))), "No weapons aboard")
	var um := UnitManager.new()
	um.add_unit(shooter)
	assert_true(not um.issue_order(shooter, Order.attack(_track(target, Vector2(0, 30), "NEUTRAL"))), "a refused attack is refused at the order")
	assert_eq(shooter.attack_track, null)
	um.free()


func test_weapons_hold_and_navigation_end_or_replace_the_attack() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 56), 800.0)
	var t := _track(target, Vector2(0, 56))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(1.0)
	h.um.issue_order(shooter, Order.set_roe(Unit.Roe.HOLD))
	h.advance(DT)
	assert_eq(h.ended.size(), 1, "weapons hold ends the attack")
	assert_eq(h.ended[0][2], "Weapons hold")
	assert_true(shooter.waypoints.is_empty(), "and the intercept leg is dropped")
	h.um.issue_order(shooter, Order.set_roe(Unit.Roe.FREE))
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(1.0)
	assert_eq(shooter.attack_track, t)
	h.um.issue_order(shooter, Order.move(Vector2(-30, 0)))
	assert_eq(shooter.attack_track, null, "a transit order replaces the attack")
	assert_eq(shooter.attack_result, "", "silently: the commander changed his mind")
	assert_eq(shooter.waypoints, [Vector2(-30, 0)])
	h.advance(1.0)
	assert_eq(h.ended.size(), 1, "no completion report for a replaced task")
	var unknown := _track(target, Vector2(0, 56), "UNKNOWN")
	h.um.issue_order(shooter, Order.attack(unknown))
	assert_eq(shooter.attack_track, unknown, "weapons free may attack an unidentified surface contact")
	assert_true(h.um.issue_order(shooter, Order.investigate(unknown)))
	assert_eq(shooter.attack_track, null, "investigate replaces attack")
	assert_eq(shooter.investigation_track, unknown)
	h.um.issue_order(shooter, Order.attack(unknown))
	assert_eq(shooter.investigation_track, null, "and attack replaces investigate")
	h.free_all()


func test_stale_plot_holds_fire_and_a_lost_contact_ends_the_task() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	t.status = Track.Status.STALE
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(2.0)
	assert_eq(shooter.attack_rounds_fired, 0, "never shoot at a stale plot")
	assert_eq(shooter.attack_phase, "Intercept track · contact stale")
	assert_true(not shooter.waypoints.is_empty() or shooter.ordered_speed_kn == 0.0)
	t.status = Track.Status.ACTIVE
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 2, "a fresh plot is fired on")
	t.status = Track.Status.LOST
	h.advance(DT)
	assert_eq(h.ended.size(), 1)
	assert_eq(h.ended[0][2], "Contact lost")
	h.free_all()


func test_evasion_suspends_the_attack_and_hands_back() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 90), 800.0)
	var t := _track(target, Vector2(0, 90))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(1.0)
	shooter.evasion_remaining_s = 30.0
	shooter.evasion_course_deg = 180.0
	shooter.waypoints.clear()
	h.advance(1.0)
	assert_true(shooter.waypoints.is_empty(), "evasion steers; the attack waits")
	assert_eq(shooter.attack_track, t)
	shooter.evasion_remaining_s = 0.0
	h.advance(DT)
	assert_eq(shooter.waypoints.size(), 1, "the intercept resumes afterwards")
	h.free_all()


func test_fixed_wing_aircraft_holds_off_after_release_and_holds_where_the_attack_ends() -> void:
	var asm := _asm(60.0)
	var strike := _unit("BLUE", Vector2.ZERO, 100.0, [asm], 2, true)
	strike.speed_kn = strike.spec.cruise_speed_kn
	strike.ordered_speed_kn = strike.spec.cruise_speed_kn
	var target := _unit("RED", Vector2(0, 46), 800.0)
	var t := _track(target, Vector2(0, 46))
	var h := _harness([strike, target])
	assert_true(h.um.issue_order(strike, Order.attack(t)))
	h.advance(DT)
	assert_eq(strike.attack_rounds_fired, 2, "in range, it releases at once")
	var released_at := strike.position.distance_to(target.position)
	var closest := [released_at]
	var slowest := [strike.speed_kn]
	var done := h.until(func() -> bool:
		closest[0] = minf(closest[0], strike.position.distance_to(target.position))
		slowest[0] = minf(slowest[0], strike.speed_kn)
		return not h.ended.is_empty(), 1200.0)
	assert_true(done)
	assert_eq(h.ended[0][2], "Magazines empty")
	assert_true(closest[0] >= 0.7 * released_at, "it never flies in on the target after release: closest %.1f of %.1f nm" % [closest[0], released_at])
	assert_true(slowest[0] >= strike.spec.flight_speed("patrol") * Movement.MIN_FLYING_FRACTION, "and never stops flying")
	assert_true(strike.holding(), "when the attack ends it holds, with no station or route to go back to")
	var ended_at := strike.position
	h.advance(1200.0)
	assert_true(strike.position.distance_to(ended_at) < 25.0, "and is still there twenty minutes later, not on a straight line to bingo")
	h.free_all()


func test_a_sunk_target_ends_every_attack_on_it_even_by_another_shooter() -> void:
	var asm := _asm(60.0)
	var one := _unit("BLUE", Vector2(-10, 0), 100.0, [asm])
	var two := _unit("BLUE", Vector2(10, 0), 100.0, [asm])
	var target := _unit("RED", Vector2(0, 56), 100.0)
	var t := _track(target, Vector2(0, 56))
	var h := _harness([one, two, target])
	h.um.issue_order(one, Order.attack(t))
	h.um.issue_order(two, Order.attack(t))
	h.advance(1.0)
	Damage.apply(target, 1000.0, "asm", "GREEN")
	h.wm.unit_destroyed.emit(target, "GREEN")
	# Spec change (observed information): the attacks used to end at the kill, unseen.
	assert_true(h.ended.is_empty(), "not before it is seen")
	h.advance(0.25)
	assert_eq(h.ended.size(), 2, "both attacks end")
	assert_eq(h.ended[0][2], "Target destroyed")
	assert_eq(one.attack_track, null)
	assert_eq(two.attack_track, null)
	h.free_all()


func test_unit_manager_clear_drops_attack_tasks() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 56))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(_track(target, Vector2(0, 56))))
	h.um.clear()
	assert_eq(shooter.attack_track, null)
	assert_eq(shooter.attack_track_id, "")
	h.free_all()


func test_cancel_fire_on_the_contact_ends_the_attack_and_counts_as_carried_out() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	var other := _track(_unit("RED", Vector2(10, 30)), Vector2(10, 30))
	other.id = "T1099"
	var h := _harness([shooter, target])
	var receipts: Array = []
	h.um.order_issued.connect(func(_u: Unit, o: Order) -> void:
		if o.type == Order.Type.CANCEL_FIRE:
			o.execution_accepted = h.wm.cancel_salvo(_u, o.track) > 0 or o.stopped_attack
			receipts.append(o.execution_accepted))
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 2)
	h.um.issue_order(shooter, Order.cancel_fire(other))
	assert_eq(shooter.attack_track, t, "cancelling fire on another contact leaves this attack alone")
	h.um.issue_order(shooter, Order.cancel_fire(t))
	assert_eq(shooter.attack_track, null, "cancelling fire on the contact under attack ends the attack")
	assert_eq(shooter.attack_result, "Fire cancelled")
	assert_eq(receipts[-1], true, "and the cancel reports as carried out")
	var left: int = shooter.magazines[asm.id]
	h.advance(120.0)
	assert_eq(shooter.magazines[asm.id], left, "nothing more is fired after the assessment")
	assert_true(h.ended.is_empty(), "a commander's cancel is not reported back as a completion")
	h.free_all()


func test_repeating_the_attack_order_keeps_the_task_and_its_assessment() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 2)
	var arrived := h.until(func() -> bool: return h.wm.in_flight.all(func(w: Weapon) -> bool: return w.phase == Weapon.Phase.DEAD), 900.0)
	assert_true(arrived)
	# Spec change (observed information): the look opens when the salvo was due, not as it ends.
	h.advance(maxf(shooter.salvo_due_s - h.now, 0.0) + DT)
	assert_eq(shooter.attack_phase, "Engaging track · assessing")
	assert_true(h.um.issue_order(shooter, Order.attack(t)), "a second right-click is accepted")
	assert_eq(shooter.attack_rounds_fired, 2, "without resetting the task's count")
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 2, "or skipping the assessment pause")
	h.free_all()


func test_inside_minimum_range_the_platform_opens_out_and_then_fires() -> void:
	var asm := _asm(60.0)
	asm.min_range_nm = 6.0
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 3), 800.0)
	var t := _track(target, Vector2(0, 3))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(shooter.attack_phase, "Opening to range")
	assert_eq(shooter.waypoints.size(), 1, "the ship steers out, not to a halt")
	assert_true(shooter.waypoints[0].distance_to(t.position) > 6.0)
	var fired := h.until(func() -> bool: return shooter.attack_rounds_fired > 0, 1800.0)
	assert_true(fired, "and fires once it is outside the minimum range")
	h.free_all()


func test_an_opening_target_is_chased_rather_than_held_off() -> void:
	var torpedo := _torpedo()
	var boat := _unit("BLUE", Vector2.ZERO, 100.0, [torpedo])
	boat.spec.max_speed_kn = 35.0
	var target := _unit("RED", Vector2(0, 11), 800.0)
	var t := _track(target, Vector2(0, 11))
	t.has_kinematics = true
	t.course_deg = 0.0
	t.speed_kn = 20.0
	var h := _harness([boat, target])
	h.um.issue_order(boat, Order.attack(t))
	h.um.issue_order(boat, Order.set_speed(35.0))
	h.advance(DT)
	assert_eq(boat.attack_phase, "Intercept track", "the lead point is beyond a slow weapon's reach")
	assert_eq(boat.waypoints.size(), 1)
	assert_true(boat.waypoints[0].distance_to(t.position) < 11.0 * 0.6, "so the boat keeps closing, well inside the usual standoff")
	h.free_all()


func test_land_in_the_line_of_fire_moves_the_ship_to_open_water_or_ends_the_attack() -> void:
	var asm := _asm(60.0)
	asm.profile = "sea_skimming"
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	var h := _harness([shooter, target])
	Terrain.load_from({"terrain": {"land": [{"id": "isle", "name": "Isle", "elevation_m": 80.0, "points_nm": [[-3, 12], [3, 12], [3, 18], [-3, 18]]}]}})
	assert_true(Terrain.blocks_path(shooter.position, t.position), "the fixture puts an island in the way")
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(shooter.attack_phase, "Intercept track · clearing the line of fire")
	assert_eq(shooter.waypoints.size(), 1)
	assert_true(not Terrain.blocks_path(shooter.waypoints[0], t.position), "to a point with an open line")
	var fired := h.until(func() -> bool: return shooter.attack_rounds_fired > 0, 3600.0)
	assert_true(fired, "and fires from there")
	assert_eq(UnitManager.ATTACK_STALL_S > 0.0, true)
	Terrain.clear()
	h.free_all()


func test_a_bearing_only_attack_closes_to_torpedo_range_not_rocket_range() -> void:
	var torpedo := _torpedo()
	var rocket := WeaponSpec.new()
	rocket.id = "test_rocket"
	rocket.display_name = "Test ASW rocket"
	rocket.type = "asw_rocket"
	rocket.target_types = PackedStringArray(["subsurface"])
	rocket.max_range_nm = 25.0
	rocket.min_range_nm = 1.0
	rocket.speed_kn = 600.0
	var ship := _unit("BLUE", Vector2.ZERO, 100.0, [rocket, torpedo])
	var sub := _unit("RED", Vector2(0, 30), 800.0)
	sub.spec.domain = "subsurface"
	var t := _track(sub, Vector2(0, 30))
	t.bearing_only = true
	t.tma_quality = 0.0
	var h := _harness([ship, sub])
	assert_true(h.um.issue_order(ship, Order.attack(t)), "a torpedo aboard can run down a bearing")
	h.advance(DT)
	assert_eq(ship.waypoints.size(), 1)
	assert_near(ship.waypoints[0].distance_to(t.position), 12.0 * UnitManager.ATTACK_STANDOFF_FRACTION, 0.01, "the torpedo's standoff, not the rocket's")
	h.free_all()


func test_an_attack_that_can_neither_fire_nor_move_ends_with_the_reason() -> void:
	var asm := _asm(60.0)
	asm.type = "sam"
	asm.guidance = "semi_active_radar"
	assert_true(asm.requires_radar_support(), "the fixture's weapon needs the ship's radar to guide")
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	shooter.radar_on = false
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(shooter.attack_rounds_fired, 0, "with its radar off the ship cannot guide the round")
	# Spec change (observed information): the reason now names which part of the guidance is missing.
	assert_eq(shooter.attack_phase, "Attack track · radar guidance unavailable: radar off")
	assert_true(shooter.waypoints.is_empty(), "it is inside the envelope, so it holds")
	h.advance(UnitManager.ATTACK_STALL_S - 10.0)
	assert_true(h.ended.is_empty(), "a passing problem gets time to clear")
	var ended := h.until(func() -> bool: return not h.ended.is_empty(), 20.0)
	assert_true(ended, "but the task does not park the ship forever")
	assert_eq(h.ended[0][2], "Cannot engage: radar guidance unavailable: radar off")
	h.free_all()


func test_an_attack_held_on_a_stale_plot_gives_it_back_with_the_reason() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 30), 800.0)
	var t := _track(target, Vector2(0, 30))
	t.status = Track.Status.STALE
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(UnitManager.ATTACK_STALE_S - 5.0)
	assert_true(h.ended.is_empty(), "still closing on the plot")
	assert_eq(shooter.attack_rounds_fired, 0)
	h.advance(10.0)
	assert_eq(h.ended.size(), 1, "the crew does not park on a plot nobody refreshes")
	assert_eq(h.ended[0][2], "Contact stale: no fresh plot to fire on")
	h.free_all()


func test_a_stale_plot_expires_even_while_out_of_range_or_without_guidance() -> void:
	for gap in [30.0, 80.0]:
		var asm := _asm(60.0)
		asm.type = "sam"
		asm.guidance = "semi_active_radar"
		var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
		var target := _unit("RED", Vector2(0, gap))
		var t := _track(target, target.position)
		t.status = Track.Status.STALE
		var h := _harness([shooter, target])
		assert_true(h.um.issue_order(shooter, Order.attack(t)))
		h.advance(UnitManager.ATTACK_STALE_S - 1.0)
		assert_eq(shooter.attack_track, t, "allow time to reacquire the contact")
		h.advance(2.0)
		assert_eq(shooter.attack_track, null, "range and radar availability must not reset stale time")
		assert_eq(shooter.attack_result, "Contact stale: no fresh plot to fire on")
		assert_eq(shooter.magazine_count(asm.id), 8)
		h.free_all()


func test_a_fresh_report_resets_the_stale_pursuit_timeout() -> void:
	var asm := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [asm])
	var target := _unit("RED", Vector2(0, 80))
	var t := _track(target, target.position)
	t.status = Track.Status.STALE
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(UnitManager.ATTACK_STALE_S - 5.0)
	t.status = Track.Status.ACTIVE
	h.advance(DT)
	t.status = Track.Status.STALE
	h.advance(10.0)
	assert_eq(shooter.attack_track, t, "a new loss of contact starts a fresh grace period")
	h.advance(UnitManager.ATTACK_STALE_S)
	assert_eq(shooter.attack_result, "Contact stale: no fresh plot to fire on")
	h.free_all()


func test_an_attack_closes_inside_the_air_targets_usable_weapon_envelope() -> void:
	var sam := _asm(45.0)
	sam.type = "sam"
	sam.target_types = PackedStringArray(["air"])
	sam.speed_kn = 2100.0
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [sam])
	var target := _unit("RED", Vector2(0, 34), 100.0, [], 0, true)
	var t := _track(target, target.position)
	t.has_kinematics = true
	t.speed_kn = 900.0
	t.course_deg = 90.0  # crossing: within nominal reach, outside the no-escape envelope
	var h := _harness([shooter, target])
	assert_eq(Combat.check_engagement(shooter, sam, t).reason, "TARGET CAN OUTRUN THE SHOT")
	assert_true(h.um.issue_order(shooter, Order.attack(t)))
	assert_true(shooter.has_route(), "the paused attack already plots a useful closing leg")
	h.advance(DT)
	assert_true(shooter.has_route(), "the ship must not stop outside the range at which it can fire")
	assert_true(shooter.ordered_speed_kn > 0.0)
	if shooter.has_route():
		assert_true(shooter.waypoints[0].distance_to(t.position) < Combat.air_no_escape_range_nm(sam, t, shooter.position))
	h.free_all()


func test_optional_aircraft_initiative_only_uses_the_idle_flights_current_plot() -> void:
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	sim.player_faction = "BLUE"
	var a := _unit("BLUE", Vector2.ZERO, 100, [_asm()], 4, true)
	a.spec.has_datalink = true
	var other := _unit("RED", Vector2(0, 12))
	sim.unit_manager.add_unit(a)
	sim.unit_manager.add_unit(other)
	var t := _track(other, other.position)
	sim.track_manager._tracks["BLUE"] = [t]
	var issued: Array = []
	sim.unit_manager.order_issued.connect(func(u: Unit, o: Order) -> void:
		if u == a and o.type == Order.Type.ENGAGE:
			issued.append(o))
	sim._crew_choices()
	assert_true(issued.is_empty())
	assert_true(sim.unit_manager.issue_order(a, Order.set_air_initiative(true)))
	assert_true(not sim.unit_manager.issue_order(other, Order.set_air_initiative(true)))
	for id in ["UNKNOWN", "FRIENDLY", "NEUTRAL"]:
		t.identity = id
		sim._crew_choices()
	t.identity = "HOSTILE"
	t.status = Track.Status.STALE
	sim._crew_choices()
	t.status = Track.Status.ACTIVE
	t.reported = true
	sim._crew_choices()
	t.reported = false
	t.bearing_only = true
	sim._crew_choices()
	t.bearing_only = false
	a.roe = Unit.Roe.HOLD
	sim._crew_choices()
	a.roe = Unit.Roe.TIGHT
	a.returning = true
	sim._crew_choices()
	a.returning = false
	a.station_identify_only = true
	sim._crew_choices()
	a.station_identify_only = false
	a.waypoints.append(Vector2(0, -24))
	sim._crew_choices()
	a.waypoints.clear()
	sim.track_manager._tracks["BLUE"] = []
	sim._crew_choices()
	assert_true(issued.is_empty(), "no crew engagement during a task, on a protected contact or outside the current plot")
	sim.track_manager._tracks["BLUE"] = [t]
	var generation := a.player_order_generation
	sim._crew_choices()
	assert_eq(issued.size(), 1, "a free flight acts on an eligible contact")
	if not issued.is_empty():
		assert_eq(issued[0].origin, "crew")
		assert_eq(issued[0].track, t)
	assert_eq(a.player_order_generation, generation)
	assert_true(a.waypoints.is_empty())
	assert_eq(sim.mission_manager.orders_given, 0)
	sim._crew_choices()
	assert_eq(issued.size(), 1, "a committed action is not repeated")
	assert_true(sim.unit_manager.issue_order(a, Order.cancel_fire()))
	assert_true(a.initiative_paused)
	sim._crew_choices()
	assert_eq(issued.size(), 1)
	sim.free()
	SimClock.set_paused(true)


# --- From the review of the command loop --------------------------------------------------------

func _site(pos: Vector2, status := Track.Status.STALE) -> Array:
	var site := _unit("RED", pos, 800.0)
	site.spec.domain = "land"
	site.spec.max_speed_kn = 0.0
	var t := _track(site, pos)
	t.domain = "land"
	t.status = status
	return [site, t]


func _cruise() -> WeaponSpec:
	var w := _asm(60.0)
	w.target_types = PackedStringArray(["land"])
	return w


func test_an_old_plot_of_a_site_ashore_gets_one_salvo_and_no_more() -> void:
	var weapon := _cruise()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [weapon])
	var made := _site(Vector2(0, 40))
	var h := _harness([shooter, made[0]])
	assert_true(h.um.issue_order(shooter, Order.attack(made[1])))
	assert_true(h.until(func() -> bool: return shooter.attack_rounds_fired > 0, 30.0), "a site stays where it was plotted: %s" % shooter.attack_phase)
	assert_true(h.until(func() -> bool: return not h.ended.is_empty(), 3000.0), "and the task ends")
	h.advance(600.0)
	assert_eq(shooter.magazines[weapon.id], 6, "after one salvo, with nobody to say what it did")
	assert_eq(h.ended[0][2], UnitManager.NO_ASSESSMENT)
	h.free_all()


func test_a_ship_may_close_an_old_plot_of_a_site_for_as_long_as_it_takes() -> void:
	var weapon := _cruise()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [weapon])
	var made := _site(Vector2(0, 80))
	var h := _harness([shooter, made[0]])
	h.um.issue_order(shooter, Order.attack(made[1]))
	h.advance(UnitManager.ATTACK_STALE_S + 60.0)
	assert_true(h.ended.is_empty(), "nothing is lost by the wait: %s" % [h.ended])
	assert_true(h.until(func() -> bool: return shooter.attack_rounds_fired > 0, 3600.0), "she fires once in reach")
	h.free_all()


func test_a_group_attack_takes_an_old_plot_of_a_site_ashore_and_still_not_of_a_ship() -> void:
	var weapon := _cruise()
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [weapon])
	var made := _site(Vector2(0, 40))
	assert_eq(GroupAttackManager._posture_rejection(shooter, made[1]), "")
	(made[1] as Track).domain = "surface"
	assert_eq(GroupAttackManager._posture_rejection(_unit("BLUE", Vector2.ZERO, 100.0, [_asm()]), made[1]), "contact stale")


func test_plot_noise_at_the_edge_of_reach_does_not_halve_a_salvo() -> void:
	var weapon := _asm(60.0)
	var strike := _unit("BLUE", Vector2.ZERO, 100.0, [weapon], 2, true)
	strike.speed_kn = 300.0
	strike.ordered_speed_kn = 300.0
	var target := _unit("RED", Vector2(0, 61), 800.0)
	var t := _track(target, Vector2(0, 61))
	var h := _harness([strike, target])
	var dropped := []
	h.wm.queued_round_dropped.connect(func(_u: Unit, _s: WeaponSpec, _t: Track, _g: int, _b: bool, why: String) -> void: dropped.append(why))
	h.um.issue_order(strike, Order.attack(t))
	var away := h.until(func() -> bool: return strike.attack_rounds_fired > 0, 120.0)
	assert_true(away)
	t.position.y = strike.position.y + 61.1  # the next report puts her a little further out
	h.advance(5.0)
	assert_true(dropped.is_empty(), "the second round waits for the plot: %s" % [dropped])
	assert_eq(h.wm.in_flight.size(), 1, "and does not leave beyond its reach")
	t.position.y = strike.position.y + 59.5
	h.advance(1.0)
	assert_eq(h.wm.in_flight.size(), 2, "the whole salvo goes")
	h.free_all()


func test_a_round_really_out_of_reach_still_goes_back_aboard_at_once() -> void:
	var weapon := _asm(60.0)
	var shooter := _unit("BLUE", Vector2.ZERO, 100.0, [weapon])
	var target := _unit("RED", Vector2(0, 59), 800.0)
	var t := _track(target, Vector2(0, 59))
	var h := _harness([shooter, target])
	h.um.issue_order(shooter, Order.attack(t))
	h.advance(DT)
	assert_eq(h.wm.in_flight.size(), 1)
	t.position.y = 70.0
	h.advance(DT)
	assert_eq(shooter.magazines[weapon.id], 7, "the second round is back in the magazine")
	assert_eq(shooter.attack_rounds_fired, 1, "and is not counted as fired")
	h.free_all()


func test_the_perrys_area_missile_waits_for_the_captains_word() -> void:
	assert_eq(DataDB.weapon("cw90_sm1mr").defensive_layer(), "area")
	assert_eq(DataDB.weapon("essm").defensive_layer() if DataDB.weapon("essm") != null else "point", "point", "a short-range missile is still the ship's own business")


func test_an_escort_keeps_her_station_when_the_plot_goes_stale() -> void:
	for status: Track.Status in [Track.Status.ACTIVE, Track.Status.STALE]:
		var guide := _unit("BLUE", Vector2.ZERO)
		var escort := _unit("BLUE", Vector2(0, 2), 100.0, [_gun()])
		guide.ordered_speed_kn = 12.0
		guide.ordered_heading_deg = 90.0
		var target := _unit("RED", Vector2(0, 40), 800.0)
		var t := _track(target, target.position)
		var h := _harness([guide, escort, target])
		h.um.issue_order(escort, Order.form_up(guide, Vector2(0, 2)))
		t.status = status
		h.um.issue_order(escort, Order.attack(t))
		h.advance(200.0)
		assert_true(escort.position.distance_to(guide.position) < 2.6, "%s: she is %.1f nm from the guide, %s" % [status, escort.position.distance_to(guide.position), escort.attack_phase])
		h.free_all()
