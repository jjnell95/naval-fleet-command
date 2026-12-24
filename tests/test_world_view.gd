extends TestCase
## The world view's rules: what may be shown, where and as what; the solar model; and the axis
## conventions. All headless over hand-built managers, with no viewport anywhere.

const ENV := {"visibility_nm": 10.0}


func _unit(pid: String, faction: String, pos: Vector2, callsign := "") -> Unit:
	var spec := DataDB.platform(pid)
	var u := Unit.new()
	u.spec = spec
	u.faction = faction
	u.callsign = callsign if callsign != "" else "%s %s" % [faction, pid]
	u.position = pos
	u.health = spec.health
	for sid in spec.sensor_ids:
		var s := DataDB.sensor(sid)
		if s != null:
			u.sensors.append(s)
	return u


func _managers(units: Array) -> Dictionary:
	var um := UnitManager.new()
	for u in units:
		um.add_unit(u)
	return {"um": um, "tm": TrackManager.new()}


func _free_all(m: Dictionary) -> void:
	m["um"].free()
	m["tm"].free()


func _hold(tm: TrackManager, id: String, truth: Unit, position: Vector2, classification: int, domain := "surface") -> Track:
	var t := Track.new()
	t.id = id
	t.owner_faction = "BLUE"
	t.truth = truth
	t.position = position
	t.status = Track.Status.ACTIVE
	t.classification = classification as Track.Classification
	t.domain = domain
	t.identity = "HOSTILE"
	if classification >= Track.Classification.CLASS_KNOWN:
		t.known_class = truth.spec.short_name
	var list: Array = tm._tracks.get("BLUE", [])
	list.append(t)
	tm._tracks["BLUE"] = list
	return t


func _find(entries: Array, key: String) -> Dictionary:
	for e in entries:
		if e["key"] == key:
			return e
	return {}


func _unix(text: String) -> float:
	return float(Time.get_unix_time_from_datetime_string(text))


# --- Sun ---------------------------------------------------------------------------------

func test_sun_is_up_and_south_at_noon_in_march_at_sixty_north() -> void:
	var a := WorldPresentation.sun_angles(_unix("1990-03-21T12:00:00"), 60.0, 0.0)
	assert_true(a.x > 24.0 and a.x < 36.0, "equinox noon at 60N is about 30 degrees up, got %.1f" % a.x)
	assert_true(absf(a.y - 180.0) < 12.0, "the noon sun bears roughly south, got %.1f" % a.y)
	var d := WorldPresentation.sun_direction(_unix("1990-03-21T12:00:00"), 60.0, 0.0)
	assert_true(d.y > 0.4, "the direction toward the sun points up")
	assert_true(d.z > 0.5, "south is +Z, so the noon sun lies toward +Z")
	assert_true(absf(d.x) < 0.25, "and hardly east or west")


func test_sun_is_below_the_horizon_at_local_midnight() -> void:
	var a := WorldPresentation.sun_angles(_unix("1990-03-21T00:00:00"), 60.0, 0.0)
	assert_true(a.x < -20.0, "equinox midnight at 60N is well below the horizon, got %.1f" % a.x)
	assert_true(WorldPresentation.sun_direction(_unix("1990-03-21T00:00:00"), 60.0, 0.0).y < 0.0)


func test_sun_direction_uses_the_same_angles_the_sky_reads() -> void:
	for date: String in ["1990-03-21T12:00:00", "1990-12-21T00:00:00", "1990-06-21T06:30:00"]:
		var unix := _unix(date)
		var angles := WorldPresentation.sun_angles(unix, 60.0, 12.0)
		var direction := WorldPresentation.sun_direction_from_angles(angles)
		assert_true(direction.is_equal_approx(WorldPresentation.sun_direction(unix, 60.0, 12.0)), "the shared solar calculation preserves the sun direction")
		assert_near(direction.length(), 1.0)


func test_sun_follows_longitude() -> void:
	var east := WorldPresentation.sun_angles(_unix("1990-03-21T06:00:00"), 60.0, 90.0).x
	var prime := WorldPresentation.sun_angles(_unix("1990-03-21T06:00:00"), 60.0, 0.0).x
	assert_true(east > 24.0, "06:00Z is local noon at 90E, got %.1f" % east)
	assert_true(prime < 6.0, "and only dawn on the meridian, got %.1f" % prime)


func test_midnight_sun_stands_north() -> void:
	var a := WorldPresentation.sun_angles(_unix("1990-06-21T00:00:00"), 78.0, 0.0)
	assert_true(a.x > 5.0, "June midnight at 78N is still daylight, got %.1f" % a.x)
	assert_true(minf(a.y, 360.0 - a.y) < 15.0, "and the sun stands to the north, got %.1f" % a.y)


# --- What may be shown -------------------------------------------------------------------

func test_own_units_are_always_present() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var jet := _unit("cw90_f14a", "BLUE", Vector2(30, 5))
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 6000.0
	var boat := _unit("cw90_los_angeles", "BLUE", Vector2(-20, 0))
	boat.depth_m = 150.0
	var stowed := _unit("cw90_f14a", "BLUE", Vector2.ZERO)
	var m := _managers([ship, jet, boat, stowed])
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(entries.size(), 3, "every engageable own unit and nothing else")
	for e in entries:
		assert_eq(e["kind"], "own")
	assert_eq(_find(entries, "u:%d" % jet.id)["height_m"], 6000.0, "aircraft fly at their altitude")
	assert_eq(_find(entries, "u:%d" % boat.id)["height_m"], -150.0, "boats sit at minus their depth")
	assert_eq(_find(entries, "u:%d" % ship.id)["model"], "cw90_ticonderoga")
	assert_true(_find(entries, "u:%d" % stowed.id).is_empty(), "an airframe in the hangar is not on the board")
	_free_all(m)


func test_hostile_beyond_visual_range_without_a_track_is_absent() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	var m := _managers([own, red])
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(entries.size(), 1, "the enemy is neither seen nor plotted")
	assert_eq(entries[0]["key"], "u:%d" % own.id)
	_free_all(m)


func test_bearing_only_track_is_absent() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	var m := _managers([own, red])
	var t := _hold(m["tm"], "T1001", red, Vector2(38, 2), Track.Classification.SURFACE)
	t.bearing_only = true
	t.tma_quality = 0.1
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(entries.size(), 1, "a bearing has no range to put a contact at")
	t.tma_quality = 0.9
	entries = WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(entries.size(), 2, "a bearing with a range solution is plotted")
	_free_all(m)


func test_firm_track_is_a_generic_marker_at_the_plot_not_the_truth() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	red.heading_deg = 225.0
	var m := _managers([own, red])
	var t := _hold(m["tm"], "T1001", red, Vector2(38, 2), Track.Classification.SURFACE)
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	var e := _find(entries, "t:T1001")
	assert_true(not e.is_empty(), "an active firm track is shown")
	assert_eq(e["kind"], "plotted")
	assert_eq(e["model"], "", "below CLASS_KNOWN there is no class geometry")
	assert_eq(e["position"], t.position, "the contact stands where the plot says")
	assert_true(e["position"] != red.position, "and not where the enemy really is")
	assert_true(not e["has_heading"], "no kinematics, no heading")
	assert_eq(e["color"], TacticalMap.COL_HOSTILE)
	assert_eq(e["label"], "T1001")
	assert_eq(e["sublabel"], "SURFACE CONTACT")
	t.has_kinematics = true
	t.course_deg = 100.0
	e = _find(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV), "t:T1001")
	assert_true(e["has_heading"])
	assert_eq(e["heading_deg"], 100.0, "the estimated course, never the true heading")
	_free_all(m)


func test_class_known_track_carries_the_class_model() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	var m := _managers([own, red])
	var t := _hold(m["tm"], "T1001", red, Vector2(38, 2), Track.Classification.CLASS_KNOWN)
	var e := _find(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV), "t:T1001")
	assert_eq(e["model"], "rfn_cg_slava", "a known class uses its public representative, not its hidden era variant")
	assert_eq(e["position"], t.position, "still at the plotted position")
	assert_eq(e["length_m"], DataDB.platform("rfn_cg_slava").length_m)
	_free_all(m)


func test_unit_inside_visual_range_is_shown_as_truth_once() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(5, 0))
	red.heading_deg = 300.0
	var m := _managers([own, red])
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	var e := _find(entries, "u:%d" % red.id)
	assert_eq(e["kind"], "visual")
	assert_eq(e["model"], "cw90_slava")
	assert_eq(e["position"], red.position)
	assert_eq(e["heading_deg"], 300.0)
	assert_eq(e["label"], "SIGHTED", "eyes give no callsign")
	_hold(m["tm"], "T1001", red, Vector2(5.5, 0.5), Track.Classification.SURFACE)
	entries = WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(entries.size(), 2, "a sighted unit that is also plotted is shown once")
	assert_true(_find(entries, "t:T1001").is_empty(), "as what it is, not as its plot")
	assert_eq(_find(entries, "u:%d" % red.id)["label"], "T1001", "labelled with what the plot knows")
	_free_all(m)


func test_visual_range_is_the_lesser_of_weather_and_horizon() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(8, 0))
	assert_near(WorldPresentation.visual_range_nm(own, red, {"visibility_nm": 3.0}), 3.0, 0.001, "thick weather caps the range")
	assert_near(WorldPresentation.visual_range_nm(own, red, {"visibility_nm": 100.0}), Detection.radar_horizon_nm(27.0, 27.0), 0.001, "clear weather leaves the horizon")
	assert_near(WorldPresentation.visual_range_nm(own, red, {}), 10.0, 0.001, "the default visibility is 10 nm")
	var m := _managers([own, red])
	assert_eq(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", {"visibility_nm": 3.0}).size(), 1, "8 nm away in 3 nm visibility is unseen")
	assert_eq(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV).size(), 2, "and seen in 10")
	_free_all(m)


func test_submerged_hostile_two_miles_away_is_absent() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var boat := _unit("cw90_victor3", "RED", Vector2(2, 0))
	boat.depth_m = 100.0
	var m := _managers([own, boat])
	assert_eq(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV).size(), 1, "nothing to see under the water")
	boat.depth_m = 0.0
	assert_eq(WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV).size(), 2, "surfaced, it is a ship like any other")
	boat.depth_m = 100.0
	assert_true(not WorldPresentation.in_visual_range([boat], own, ENV), "a deep submarine is not a surface lookout either")
	assert_eq(WorldPresentation.witness_point(own.position, [boat], [], ENV), Vector2.INF, "unassociated visual effects are not sighted through the water")
	boat.depth_m = 8.0
	assert_true(WorldPresentation.in_visual_range([boat], own, ENV), "at periscope depth it can see above water within the horizon")
	_free_all(m)


func test_weapons_follow_the_threat_picture() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(60, 0))
	var wm := WeaponManager.new()
	var thm := ThreatManager.new()
	var ours := Weapon.new()
	ours.id = 1
	ours.spec = DataDB.weapon("cw90_harpoon")
	ours.faction = "BLUE"
	ours.shooter = own
	ours.position = Vector2(10, 0)
	wm.in_flight.append(ours)
	var theirs := Weapon.new()
	theirs.id = 2
	theirs.spec = DataDB.weapon("cw90_kh22")
	theirs.faction = "RED"
	theirs.shooter = red
	theirs.position = Vector2(20, 0)
	wm.in_flight.append(theirs)
	var entries := WorldPresentation.weapon_entries(wm, thm, "BLUE", own)
	assert_eq(entries.size(), 1, "an undetected hostile round is invisible")
	assert_eq(entries[0]["key"], "w:1")
	assert_true(entries[0]["own"])
	assert_eq(entries[0]["height_m"], 10.0, "a sea-skimmer at its cruise altitude")
	thm.mark_detected("BLUE", theirs, 10.0, own)
	entries = WorldPresentation.weapon_entries(wm, thm, "BLUE", own)
	assert_eq(entries.size(), 2, "detected, it appears")
	var seen := _find(entries, "threat:1")
	assert_eq(seen["color"], TacticalMap.COL_MISSILE_HOSTILE)
	assert_eq(seen["height_m"], 12000.0, "the height the radar measured")
	# Spec change (observed information): the entry carried the round and its exact model.
	assert_true(seen["weapon"] == null and seen["model"] == "", "an unidentified round is drawn as a generic one")
	assert_eq(WorldPresentation.weapon_entries(wm, thm, "BLUE", null).size(), 1, "with no reference unit only our own rounds show")
	wm.free()
	thm.free()


func test_weapon_heights() -> void:
	var torpedo := Weapon.new()
	torpedo.spec = DataDB.weapon("cw90_mk46")
	assert_eq(WorldPresentation.weapon_height_m(torpedo), -WorldPresentation.TORPEDO_DEPTH_M, "a torpedo runs a few metres down")
	assert_near(WorldPresentation.ballistic_height_m(0.0, 200.0), 0.0, 0.001)
	assert_true(WorldPresentation.ballistic_height_m(100.0, 200.0) > WorldPresentation.ballistic_height_m(50.0, 200.0), "a ballistic round climbs to mid-course")
	assert_true(WorldPresentation.ballistic_height_m(150.0, 200.0) < WorldPresentation.ballistic_height_m(100.0, 200.0), "and comes down again")
	# Spec change (observed information): it climbed to the round's own height, held or not. It
	# climbs to the height reported for the round.
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var threats := ThreatManager.new()
	var threat := Weapon.new()
	threat.faction = "RED"
	threat.spec = DataDB.weapon("cw90_kh22")
	var sam := Weapon.new()
	sam.spec = DataDB.weapon("cw90_sm2mr")
	sam.intercept_target = threat
	sam.faction = "BLUE"
	sam.shooter = own
	threats.mark_detected("BLUE", threat, 0.0, own)
	sam.time_alive_s = 0.0
	var low := WorldPresentation.weapon_height_m(sam, 0.0, threats)
	sam.time_alive_s = WorldPresentation.INTERCEPTOR_CLIMB_S
	assert_true(WorldPresentation.weapon_height_m(sam, 0.0, threats) > low, "an interceptor climbs toward what it chases")
	assert_near(WorldPresentation.weapon_height_m(sam, 0.0, threats), 12000.0, 0.001)
	threats.free()


# --- Focus, culling, axes ----------------------------------------------------------------

func test_focus_prefers_hooked_unit_then_hooked_contact_then_force_centre() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2(3, 4))
	var escort := _unit("cw90_ticonderoga", "BLUE", Vector2(7, 4))
	var jet := _unit("cw90_f14a", "BLUE", Vector2(30, 5))
	jet.flight_state = Unit.FlightState.AIRBORNE
	var stowed := _unit("cw90_f14a", "BLUE", Vector2(3, 4))
	stowed.home = ship
	var m := _managers([jet, ship, escort, stowed])
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	var t := _hold(m["tm"], "T1001", red, Vector2(38, 2), Track.Classification.SURFACE)
	var own: Array = m["um"].get_faction_units("BLUE")
	assert_eq(WorldPresentation.choose_focus([jet], t, own)["key"], "u:%d" % jet.id, "the hooked own unit wins")
	assert_eq(WorldPresentation.choose_focus([stowed], t, own)["key"], "u:%d" % ship.id, "a deck-bound airframe stands for its ship")
	var hooked := WorldPresentation.choose_focus([], t, own)
	assert_eq(hooked["key"], "t:T1001", "then the hooked contact")
	assert_eq(hooked["position"], t.position, "where the plot holds it")
	var force := WorldPresentation.choose_focus([], null, own)
	assert_eq(force["key"], "force", "with nothing hooked, the force centre")
	assert_eq(force["position"], Vector2(5, 4), "the centre of the ships, not pulled out by the aircraft")
	assert_true(float(force["length_m"]) >= WorldPresentation.FORCE_MIN_FRAME_M, "framed to take in the group")
	t.bearing_only = true
	assert_eq(WorldPresentation.choose_focus([], t, own)["key"], "force", "a bearing cannot be looked at")
	assert_true(WorldPresentation.choose_focus([], null, []).is_empty())
	_free_all(m)


func test_force_centre_reads_only_own_units_and_falls_back_to_aircraft() -> void:
	var jet := _unit("cw90_f14a", "BLUE", Vector2(30, 10))
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.heading_deg = 90.0
	jet.speed_kn = 400.0
	var force := WorldPresentation.force_focus([jet])
	assert_eq(force["position"], Vector2(30, 10), "only aircraft left: they are the force")
	assert_near(float(force["heading_deg"]), 90.0, 0.01, "facing the way they fly")
	var dead := _unit("cw90_ticonderoga", "BLUE", Vector2(-50, -50))
	dead.alive = false
	force = WorldPresentation.force_focus([jet, dead])
	assert_eq(force["position"], Vector2(30, 10), "a sunk ship is not part of the force")
	var far := _unit("cw90_ticonderoga", "BLUE", Vector2(0, 0))
	var near := _unit("cw90_ticonderoga", "BLUE", Vector2(40, 0))
	force = WorldPresentation.force_focus([far, near])
	assert_near(float(force["length_m"]), clampf(20.0 * WorldPresentation.NM_TO_M * 0.7, WorldPresentation.FORCE_MIN_FRAME_M, WorldPresentation.FORCE_MAX_FRAME_M), 0.01, "a spread group is framed by its spread")


func test_hooked_contact_in_sight_is_followed_as_the_sighted_unit() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(5, 0))
	var m := _managers([own, red])
	var t := _hold(m["tm"], "T1001", red, Vector2(5.5, 0.5), Track.Classification.SURFACE)
	var entries := WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	var focus := WorldPresentation.choose_focus([], t, [own])
	assert_eq(WorldPresentation.resolve_focus_key(entries, focus), "u:%d" % red.id, "drawn once, as the ship a lookout sees, so followed as that")
	red.position = Vector2(30, 0)
	entries = WorldPresentation.unit_entries(m["um"], m["tm"], "BLUE", ENV)
	assert_eq(WorldPresentation.resolve_focus_key(entries, focus), "t:T1001", "out of sight it is the plotted contact again")
	assert_eq(WorldPresentation.resolve_focus_key(entries, WorldPresentation.choose_focus([own], null, [own])), "u:%d" % own.id, "an own unit is itself")
	_free_all(m)


func test_events_are_drawn_only_where_the_player_could_witness_them() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	var m := _managers([own, red])
	assert_eq(WorldPresentation.witness_point(Vector2(6, 0), [own], [], ENV), Vector2(6, 0), "inside visibility of one of ours: seen where it happens")
	assert_eq(WorldPresentation.witness_point(Vector2(40, 0), [own], [], ENV), Vector2.INF, "far off and not on the plot: not drawn at all")
	var t := _hold(m["tm"], "T1001", red, Vector2(39.4, 0.6), Track.Classification.SURFACE)
	t.position_error_nm = 0.5
	var tracks: Array = m["tm"].get_tracks("BLUE")
	assert_eq(WorldPresentation.witness_point(Vector2(40, 0), [own], tracks, ENV), t.position, "a hit on a held contact is drawn where the plot has it, not at the truth")
	t.bearing_only = true
	t.tma_quality = 0.1
	assert_eq(WorldPresentation.witness_point(Vector2(40, 0), [own], tracks, ENV), Vector2.INF, "a bearing is not a place")
	_free_all(m)


func test_an_event_on_a_unit_is_seen_only_if_a_lookout_could_see_that_unit() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var boat := _unit("cw90_victor3", "RED", Vector2(4, 0))
	boat.depth_m = 150.0
	var ship := _unit("cw90_slava", "RED", Vector2(30, 0))
	var m := _managers([own, boat, ship])
	assert_eq(WorldPresentation.witness_point(boat.position, [own], [], ENV, boat), Vector2.INF, "the kill of a deep boat nobody holds is not drawn, 4 nm from one of ours or not")
	boat.alive = false
	assert_eq(WorldPresentation.witness_point(boat.position, [own], [], ENV, boat), Vector2.INF, "nor once it is dead")
	var t := _hold(m["tm"], "T1002", boat, Vector2(4.3, 0.2), Track.Classification.UNKNOWN, "subsurface")
	var tracks: Array = m["tm"].get_tracks("BLUE")
	assert_eq(WorldPresentation.witness_point(boat.position, [own], tracks, ENV, boat), t.position, "held, it is drawn where the plot has it")
	t.status = Track.Status.STALE
	assert_eq(WorldPresentation.witness_point(boat.position, [own], tracks, ENV, boat), Vector2.INF, "a stale track puts nothing on the view to draw it at")
	boat.depth_m = 0.0
	assert_eq(WorldPresentation.witness_point(boat.position, [own], [], ENV, boat), boat.position, "surfaced within sight, it is seen where it happens")
	var clear := {"visibility_nm": 100.0}
	assert_true(Detection.radar_horizon_nm(27.0, 27.0) < 30.0, "fixture: 30 nm is over the horizon between two masts")
	assert_eq(WorldPresentation.witness_point(ship.position, [own], [], clear, ship), Vector2.INF, "a ship over the horizon is not seen however clear the day")
	assert_eq(WorldPresentation.witness_point(ship.position, [own], [], {"visibility_nm": 3.0}, ship), Vector2.INF, "nor one beyond the murk")
	ship.position = Vector2(2, 0)
	assert_eq(WorldPresentation.witness_point(ship.position, [own], [], {"visibility_nm": 3.0}, ship), ship.position, "but one inside it is")
	var sub := _unit("cw90_los_angeles", "BLUE", Vector2(-3, 0))
	sub.depth_m = 150.0
	assert_eq(WorldPresentation.witness_point(sub.position, [own, sub], [], ENV, sub), sub.position, "a miss on one of ours is seen where it is, even a boat of ours running deep")
	_free_all(m)


func test_gun_rounds_are_flagged_and_drawn_as_tracers() -> void:
	var own := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var wm := WeaponManager.new()
	var shell := Weapon.new()
	shell.id = 3
	shell.spec = DataDB.weapon("cw90_mk45")
	shell.faction = "BLUE"
	shell.shooter = own
	shell.position = Vector2(1, 0)
	wm.in_flight.append(shell)
	var missile := Weapon.new()
	missile.id = 4
	missile.spec = DataDB.weapon("cw90_harpoon")
	missile.faction = "BLUE"
	missile.shooter = own
	missile.position = Vector2(2, 0)
	wm.in_flight.append(missile)
	var entries := WorldPresentation.weapon_entries(wm, null, "BLUE", own)
	assert_true(_find(entries, "w:3")["gun"], "a gun round is a gun round")
	assert_eq(_find(entries, "w:3")["length_m"], WorldPresentation.TRACER_LENGTH_M, "drawn as its tracer streak")
	assert_true(not _find(entries, "w:4")["gun"], "a missile is not")
	wm.free()


func test_cull_keeps_the_nearest_within_range_and_caps_the_count() -> void:
	var entries: Array = []
	for i in 70:
		entries.append({"key": "u:%d" % i, "position": Vector2(float(69 - i) * 0.5, 0.0)})
	entries.append({"key": "far", "position": Vector2(100, 0)})
	var kept := WorldPresentation.cull(entries, Vector2.ZERO, "far")
	assert_eq(kept.size(), WorldPresentation.MAX_ENTITIES, "capped at the entity budget")
	assert_eq(kept[0]["key"], "far", "the focus is kept even beyond the range, and first")
	var last := 0.0
	for e in kept.slice(1):
		var d: float = (e["position"] as Vector2).length()
		assert_true(d <= WorldPresentation.MAX_RANGE_NM, "everything else lies within 40 nm")
		assert_true(d >= last, "nearest first")
		last = d
	assert_eq(WorldPresentation.cull(entries, Vector2(200, 0), "").size(), 0, "nothing near a distant focus")


func test_heading_and_axis_conventions() -> void:
	var north := WorldPresentation.heading_vector(0.0)
	assert_near(north.z, -1.0, 1e-6, "north is -Z")
	assert_near(north.x, 0.0, 1e-6)
	var east := WorldPresentation.heading_vector(90.0)
	assert_near(east.x, 1.0, 1e-6, "east is +X")
	assert_near(east.z, 0.0, 1e-6)
	assert_near(WorldPresentation.heading_vector(180.0).z, 1.0, 1e-6, "south is +Z")
	assert_near(WorldPresentation.heading_vector(270.0).x, -1.0, 1e-6, "west is -X")
	for h in [0.0, 45.0, 90.0, 200.0, 315.0]:
		var bow := Basis(Vector3.UP, WorldPresentation.heading_to_yaw(h)).x
		var want := WorldPresentation.heading_vector(h)
		assert_near(bow.x, want.x, 1e-5, "a +X bow yawed for heading %d points down the heading" % int(h))
		assert_near(bow.z, want.z, 1e-5)
	var w := WorldPresentation.to_world(Vector2(1, 2), Vector2.ZERO, 30.0)
	assert_near(w.x, 1852.0, 1e-3, "one mile east is 1852 m of +X")
	assert_near(w.y, 30.0, 1e-6)
	assert_near(w.z, -3704.0, 1e-3, "two miles north is 3704 m of -Z")
	assert_eq(WorldPresentation.to_world(Vector2(5, 5), Vector2(5, 5), 0.0), Vector3.ZERO, "the focus sits at the origin")


func test_scale_and_waterline() -> void:
	assert_near(WorldPresentation.model_scale(332.8), 33.28, 1e-6, "a 333 m carrier scales a 10-unit model by 33.28")
	var lift := WorldPresentation.hull_lift_m(3.0, 10.0)
	var bottom := -1.5 * 10.0 + lift
	assert_near(bottom, -0.2 * 30.0, 1e-6, "a fifth of the hull's height sits below the waterline")
	var d := WorldPresentation.length_of(DataDB.platform("cw90_ticonderoga"))
	assert_near(d, 172.8, 1e-6)
	var spec := PlatformSpec.new()
	spec.domain = "air"
	assert_near(WorldPresentation.length_of(spec), 15.0, 1e-6, "an airframe with no length falls back to 15 m")


# --- Scene -------------------------------------------------------------------------------

func test_broad_wing_aircraft_keeps_its_length_and_fits_the_camera() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var aircraft := _unit("usn_uav_mq4c", "BLUE", Vector2.ZERO)
	var entry := WorldPresentation.own_entry(aircraft)
	scene.update(0.016, [entry], entry.key)
	var record: Dictionary = scene._records[entry.key]
	var bounds: AABB = record.bounds
	var model: Node3D = record.root
	assert_true(bounds.size.z > bounds.size.x * 2.0)
	assert_near(model.scale.x * bounds.size.x, aircraft.spec.length_m, 0.001)
	assert_near(scene.focus_frame(entry.key).length, model.scale.x * bounds.size.z, 0.001)
	scene.free()


func test_scene_pools_models_and_keeps_a_lost_hull_while_it_sinks() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	ship.id = 7
	ship.speed_kn = 18.0
	var own := WorldPresentation.own_entry(ship)
	scene.update(0.016, [own], own["key"])
	assert_true(scene._records.has("u:7"), "a shown unit has a record")
	assert_eq(scene._records["u:7"]["model_id"], "cw90_ticonderoga", "drawn as its class")
	assert_true(scene._records["u:7"]["wake"] != null, "a hull under way lays a wake from its first frame")
	assert_eq(scene.anchors().size(), 1, "and offers one label anchor")
	assert_true(not scene.focus_frame("u:7").is_empty())
	ship.alive = false
	scene.update(0.016, [], "")
	assert_true(scene._records.has("u:7"), "a hull that died on screen is kept while it sinks")
	assert_true(float(scene._records["u:7"]["dying_since"]) >= 0.0)
	assert_true(scene.anchors().is_empty(), "but no longer labelled")
	scene.anim += WorldPresentation.SINK_DURATION_S + 1.0
	scene.update(0.016, [], "")
	assert_true(not scene._records.has("u:7"), "and released once it has gone under")
	var t := Track.new()
	t.id = "T1"
	t.status = Track.Status.ACTIVE
	t.position = Vector2(10, 0)
	t.domain = "surface"
	t.identity = "HOSTILE"
	var plotted := WorldPresentation.plotted_entry(t)
	scene.update(0.016, [plotted], "")
	assert_eq(scene._records["t:T1"]["model_id"], "marker:surface", "an unclassified contact is a generic marker")
	assert_true(scene._records["t:T1"]["ring"] != null, "with a ring on the water")
	scene.update(0.016, [], "")
	assert_true(not scene._records.has("t:T1"), "a contact that drops off the plot goes at once")
	root.remove_child(scene)
	scene.free()


# --- Camera --------------------------------------------------------------------------------

func _frame(pos: Vector3, heading: float, length := 150.0, speed := 9.0) -> Dictionary:
	return {"position": pos, "length": length, "heading": heading, "domain": "surface", "speed_mps": speed}


func test_camera_modes_cycle_and_name_themselves() -> void:
	var cam := WorldCamera.new()
	assert_eq(cam.mode, WorldCamera.TETHER, "Tether is the default")
	var names: Array[String] = []
	for i in 5:
		names.append(cam.mode_name())
		cam.cycle_mode()
	assert_eq(names, ["Tether", "Fly-by", "Action", "Detached", "Tether"] as Array[String], "T cycles the four modes in order")
	cam.set_mode(99)
	assert_eq(cam.mode, WorldCamera.DETACHED, "out-of-range modes clamp")


func test_tether_sits_behind_and_above_and_keeps_the_players_orbit() -> void:
	var cam := WorldCamera.new()
	var ship := _frame(Vector3.ZERO, 0.0)
	var shot := cam.update(0.016, Vector2.ZERO, ship, Callable())
	var eye: Vector3 = shot["eye"]
	assert_true(shot["cut"], "the first shot is a cut")
	assert_true(eye.z > 0.0, "a ship heading north is watched from the south: astern")
	assert_true(eye.x < 0.0, "off the port quarter by default")
	assert_true(eye.y > 0.0, "and above the water")
	assert_near(eye.length(), WorldCamera.tether_distance(150.0, 1.0), 0.01, "at the tether range")
	assert_eq(shot["look"], Vector3.ZERO, "looking at the subject")
	cam.orbit(-100.0, 40.0)
	cam.zoom_by(2.0)
	var az := cam.orbit_az
	var pitch := cam.orbit_pitch
	cam.cut()
	shot = cam.update(0.016, Vector2.ZERO, _frame(Vector3(500, 0, 0), 90.0, 40.0), Callable())
	assert_eq(cam.orbit_az, az, "a new subject keeps the player's orbit")
	assert_eq(cam.orbit_pitch, pitch)
	assert_near((shot["eye"] - Vector3(500, 0, 0)).length(), WorldCamera.tether_distance(40.0, 2.0), 0.01, "and zoom, scaled to the new subject")
	cam.zoom_by(1000.0)
	assert_eq(cam.zoom, WorldCamera.MAX_ZOOM, "zoom is bounded")
	cam.orbit(0.0, 1.0e6)
	assert_eq(cam.orbit_pitch, WorldCamera.MAX_PITCH, "and so is pitch")


func test_tether_follows_a_turn_smoothly_not_in_one_jump() -> void:
	var cam := WorldCamera.new()
	cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 0.0), Callable())
	var shot := cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 90.0), Callable())
	var want := WorldCamera.orbit_offset(90.0 + WorldCamera.DEFAULT_AZ, WorldCamera.DEFAULT_PITCH, WorldCamera.tether_distance(150.0, 1.0))
	assert_true(not shot["cut"], "following is not a cut")
	assert_true((shot["eye"] as Vector3).distance_to(want) > 50.0, "one frame after a turn the camera has not snapped round")
	for i in 400:
		shot = cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 90.0), Callable())
	assert_true((shot["eye"] as Vector3).distance_to(want) < 1.0, "a few seconds later it has swung astern again")


func test_tether_horizon_stays_in_frame_when_the_pane_is_wide() -> void:
	var cam := WorldCamera.new()
	var ratios: Array[float] = []
	for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 2.6]:
		cam.viewport_aspect = aspect
		cam.cut()
		var shot := cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 0.0), Callable())
		var eye: Vector3 = shot["eye"]
		var vertical_half := tan(deg_to_rad(float(shot["fov"])) * 0.5) / aspect
		var pitch_tangent := eye.y / Vector2(eye.x, eye.z).length()
		ratios.append(pitch_tangent / vertical_half)
	assert_near(ratios[0], ratios[1], 1e-5, "widening to the expanded pane retains the horizon's position")
	assert_near(ratios[0], ratios[2], 1e-5, "the short lower pane keeps the same share of sky")
	assert_true(ratios[2] < 0.6, "the horizon remains below the top fifth of the frame")
	assert_eq(WorldCamera.framed_pitch(85.0, 2.6), 85.0, "a deliberate overhead orbit still reaches overhead")


func test_tether_can_zoom_in_on_a_small_airframe() -> void:
	var cam := WorldCamera.new()
	var subject := _frame(Vector3.ZERO, 0.0, 16.0)
	var first := cam.update(0.016, Vector2.ZERO, subject, Callable())
	cam.zoom_by(0.87)
	var closer := cam.update(0.016, Vector2.ZERO, subject, Callable())
	assert_true((closer["eye"] as Vector3).length() < (first["eye"] as Vector3).length(), "the first wheel notch brings even a small aircraft closer")


func test_aircraft_tether_clears_its_own_deck_then_returns_to_airframe_scale() -> void:
	var aircraft := _frame(Vector3(0, 8, 0), 90.0, 16.0, 1.0)
	aircraft["domain"] = "air"
	aircraft["own_deck"] = {"position": Vector3.ZERO, "length": 155.0, "height": 35.0}
	var cam := WorldCamera.new()
	cam.viewport_aspect = 2.6
	var shot := cam.update(0.016, Vector2.ZERO, aircraft, Callable())
	assert_true((shot["eye"] as Vector3).length() > 155.0 * 0.65, "at liftoff the eye stands outside the known host hull")
	assert_eq(shot["look"], aircraft["position"], "the aircraft remains the camera subject")
	cam.zoom = WorldCamera.MIN_ZOOM
	cam.cut()
	shot = cam.update(0.016, Vector2.ZERO, aircraft, Callable())
	assert_true((shot["eye"] as Vector3).length() > 155.0 * 0.65, "even close zoom keeps the eye out of the deck")
	var orbit := WorldCamera.orbit_offset(90.0 + cam.orbit_az, WorldCamera.framed_pitch(cam.orbit_pitch, cam.viewport_aspect), 1.0)
	assert_near(((shot["eye"] - shot["look"]) as Vector3).normalized().dot(orbit), 1.0, 1e-5, "the player's orbit direction is retained")
	aircraft["position"] = Vector3(1852.0, 500.0, 0.0)
	cam.zoom = 1.0
	cam.cut()
	shot = cam.update(0.016, Vector2.ZERO, aircraft, Callable())
	assert_near(((shot["eye"] - shot["look"]) as Vector3).length(), WorldCamera.tether_distance(16.0, 1.0), 0.01, "ordinary flight uses the unmodified airframe tether")


func test_known_plotted_hull_is_provisional_without_observed_damage_or_wake() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var red := _unit("cw90_slava", "RED", Vector2(40, 0))
	red.fire = 0.8
	red.speed_kn = 25.0
	var managers := _managers([red])
	var t := _hold(managers["tm"], "T1", red, Vector2(38, 2), Track.Classification.CLASS_KNOWN)
	var entry := WorldPresentation.plotted_entry(t)
	scene.update(0.016, [entry], entry["key"])
	var rec: Dictionary = scene._records[entry["key"]]
	assert_true(str(rec["tint"]).begins_with("tint:"), "a class representation is visibly distinct from a sighted hull")
	assert_true(rec["ring"] != null, "its sensor-estimate uncertainty ring remains")
	assert_true(rec["fire"] == null and rec["wake"] == null and not rec["lamps_on"], "unobserved damage, speed wake and lights are not invented")
	assert_eq(rec["nm"], t.position, "the class model remains at the sensor estimate")
	assert_true(not scene.focus_frame(entry["key"]).has("own_deck"), "a plotted contact gets no own-deck context")
	root.remove_child(scene)
	scene.free()
	_free_all(managers)


func test_plotted_class_and_altitude_are_independent_of_hidden_truth() -> void:
	var t := Track.new()
	t.id = "T1"
	t.classification = Track.Classification.CLASS_KNOWN
	t.known_class = DataDB.platform("cw90_slava").short_name
	t.known_category = DataDB.platform("cw90_slava").category
	t.position = Vector2(38, 2)
	t.domain = "surface"
	var report := WorldPresentation.plotted_entry(t)
	assert_eq(report["model"], "rfn_cg_slava", "held class works even without a truth association")
	t.truth = _unit("civ_merchant_bulk", "NEUTRAL", Vector2(-90, 14))
	assert_eq(WorldPresentation.plotted_entry(t), report, "hidden class, dimensions and position cannot change a report")
	t.domain = "air"
	t.altitude_m = 830.0
	assert_eq(WorldPresentation.plotted_entry(t)["height_m"], 830.0, "use the measured altitude, not catalogue cruise altitude")
	t.altitude_m = -1.0
	assert_true(WorldPresentation.contact_caption(t, false).contains("altitude unmeasured"))
	t.status = Track.Status.STALE
	assert_true(WorldPresentation.contact_caption(t, false).begins_with("NO CURRENT FIX"))
	assert_true(WorldPresentation.contact_caption(t, true).begins_with("SIGHTED"), "eyes and a stale sensor report are different evidence")


func test_an_island_blocks_visual_truth_in_the_world_view() -> void:
	Terrain.load_from({"terrain": {"land": [{"id": "ridge", "elevation_m": 300.0, "points_nm": [[-1, -1], [1, -1], [1, 1], [-1, 1]]}]}})
	var blue := _unit("cw90_ticonderoga", "BLUE", Vector2(-3, 0))
	var red := _unit("cw90_slava", "RED", Vector2(3, 0))
	assert_true(not WorldPresentation.in_visual_range([blue], red, ENV), "a nearby ship behind high ground is not sighted")
	Terrain.clear()
	assert_true(WorldPresentation.in_visual_range([blue], red, ENV), "the same range over clear sea permits a sighting")


func test_flyby_waits_ahead_and_beside_then_moves_on_once_passed() -> void:
	var station := WorldCamera.flyby_station(Vector2.ZERO, 0.0, 10.0, 150.0, "surface")
	assert_true(station.y > 0.0, "ahead of a ship heading north")
	assert_true(station.x > 0.0, "and off its starboard side")
	assert_near(station.y * WorldPresentation.NM_TO_M, maxf(10.0 * WorldCamera.FLYBY_LEAD_S, 150.0 * WorldCamera.FLYBY_LEAD_LENGTHS), 0.5, "far enough ahead to watch it come")
	assert_true(station.z > 0.0 and station.z < 60.0, "low over the water")
	assert_true(not WorldCamera.flyby_passed(station, Vector2.ZERO, 0.0, 150.0), "not passed while approaching")
	var beyond := Vector2(0.0, station.y + 150.0 * (WorldCamera.FLYBY_PAST_LENGTHS + 0.5) / WorldPresentation.NM_TO_M)
	assert_true(WorldCamera.flyby_passed(station, beyond, 0.0, 150.0), "passed once it has run on by a few lengths")
	assert_true(WorldCamera.flyby_passed(station, Vector2(-5, 0), 180.0, 150.0), "or when it has gone far off the other way")
	var air := WorldCamera.flyby_station(Vector2.ZERO, 90.0, 250.0, 20.0, "air", 3000.0)
	assert_true(air.z > 3000.0, "an aircraft is met at its own height")
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.FLYBY)
	var first := cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 0.0), Callable())
	var still := cam.update(0.016, Vector2(0, 0.05), _frame(Vector3.ZERO, 0.0), Callable())
	assert_true(not still["cut"], "the camera holds its station while the ship comes on")
	assert_near((WorldCamera.to_chart(first["eye"], Vector2.ZERO) - WorldCamera.to_chart(still["eye"], Vector2(0, 0.05))).length(), 0.0, 1e-6, "fixed in the chart as the origin slides")
	var moved := cam.update(0.016, beyond, _frame(Vector3.ZERO, 0.0), Callable())
	assert_true(moved["cut"], "once passed, it cuts to a new station")


func test_flyby_holds_its_station_for_a_fast_jet_until_it_has_flown_past() -> void:
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.FLYBY)
	var speed := 450.0 * 0.5144  # an F-14 at 450 kn, 19 m long, heading north at 3000 m
	var jet := {"position": Vector3(0, 3000, 0), "length": 19.0, "heading": 0.0, "domain": "air", "speed_mps": speed}
	var dt := 1.0 / 60.0
	var cuts := 0
	for i in 120:
		var shot := cam.update(dt, Vector2(0.0, speed * dt * i / WorldPresentation.NM_TO_M), jet, Callable())
		cuts += 1 if shot["cut"] else 0
	assert_eq(cuts, 1, "the camera waits kilometres ahead of a fast jet instead of re-stationing every frame")
	var first_pass := -1.0
	cuts = 0
	for i in 120:
		var t := 2.0 + i * 0.25
		var shot := cam.update(0.25, Vector2(0.0, speed * t / WorldPresentation.NM_TO_M), jet, Callable())
		if shot["cut"]:
			cuts += 1
			if first_pass < 0.0:
				first_pass = t
	assert_eq(cuts, 1, "in the next half minute it moves on once, after the jet has gone by")
	assert_true(first_pass > WorldCamera.FLYBY_LEAD_S and first_pass < WorldCamera.FLYBY_LEAD_S + 1.0, "about twenty seconds after the station was placed, got %.2f s" % first_pass)
	var station := WorldCamera.flyby_station(Vector2.ZERO, 0.0, speed, 19.0, "air", 3000.0)
	var start := Vector2(station.x, station.y).length() * WorldPresentation.NM_TO_M
	var west_of := func(k: float) -> Vector2: return Vector2(station.x, station.y) + Vector2(-k * start / WorldPresentation.NM_TO_M, 0.0)
	assert_true(not WorldCamera.flyby_passed(station, west_of.call(1.2), 90.0, 19.0, start), "a jet that has turned across its course is still waited for a little beyond the station's range")
	assert_true(WorldCamera.flyby_passed(station, west_of.call(1.6), 90.0, 19.0, start), "and given up once it is well beyond it")
	assert_true(WorldCamera.flyby_passed(station, west_of.call(1.2), 90.0, 19.0), "without the station's range, the old fixed give-up distance")


func test_detached_freezes_the_eye_and_keeps_looking() -> void:
	var cam := WorldCamera.new()
	var shot := cam.update(0.016, Vector2.ZERO, _frame(Vector3.ZERO, 0.0), Callable())
	var eye_chart := WorldCamera.to_chart(shot["eye"], Vector2.ZERO)
	cam.set_mode(WorldCamera.DETACHED)
	var origin := Vector2(0.0, 0.5)
	var later := cam.update(0.016, origin, _frame(Vector3.ZERO, 0.0), Callable())
	assert_near(WorldCamera.to_chart(later["eye"], origin).distance_to(eye_chart), 0.0, 1e-6, "the eye stays where it was when detached")
	assert_eq(later["look"], Vector3.ZERO, "while it keeps looking at the subject as it moves away")


func test_action_cuts_to_events_holds_then_returns_to_the_tether() -> void:
	var cam := WorldCamera.new()
	cam.notify("hit", Vector3(1, 1, 9))
	assert_true(cam.action().is_empty(), "outside Action, events are ignored")
	cam.set_mode(WorldCamera.ACTION)
	var ship := _frame(Vector3.ZERO, 0.0)
	cam.update(0.016, Vector2.ZERO, ship, Callable())
	cam.notify("launch", Vector3(0, 0, 10), "w:5")
	var round := {"position": Vector3(0, 30, -200), "length": 6.0, "heading": 0.0, "domain": "weapon"}
	var lookup := func(key: String) -> Dictionary: return round if key == "w:5" else {}
	var shot := cam.update(0.016, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action()["kind"], "launch", "a launch of ours is shown")
	assert_true(shot["cut"], "with a cut")
	assert_eq(shot["look"], round["position"], "following the round")
	assert_eq(cam.mode_name(), "Action", "the mode stays Action throughout")
	cam.notify("destroyed", Vector3(0.5, 0.5, 9))
	shot = cam.update(WorldCamera.MIN_SHOT_S + 0.1, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action()["kind"], "destroyed", "a kill cuts away from a launch once the launch has been seen a moment")
	assert_true((shot["look"] as Vector3).distance_to(WorldCamera.to_world(Vector3(0.5, 0.5, 9), Vector2.ZERO)) < 10.0, "and watches the point")
	for i in int(WorldCamera.ACTION_HOLD_S / 0.25) + 2:
		shot = cam.update(0.25, Vector2.ZERO, ship, lookup)
	assert_true(cam.action().is_empty(), "about six seconds later it is over")
	assert_near((shot["eye"] as Vector3).length(), WorldCamera.tether_distance(150.0, 1.0), 1.0, "and the camera is back on the tether")


func test_action_drops_stale_events_and_lets_a_lost_round_go() -> void:
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.ACTION)
	var ship := _frame(Vector3.ZERO, 0.0)
	cam.notify("hit", Vector3(1, 1, 9))
	cam.notify("launch", Vector3(0, 0, 9), "w:1")
	cam.update(0.016, Vector2.ZERO, ship, func(_k: String) -> Dictionary: return {})
	assert_eq(cam.action()["kind"], "hit", "the higher priority event goes first")
	for i in 30:
		cam.update(0.25, Vector2.ZERO, ship, func(_k: String) -> Dictionary: return {})
	assert_true(cam.action().is_empty(), "the launch waited too long to be worth a cut")
	cam.notify("launch", Vector3(0, 0, 9), "w:2")
	cam.update(0.016, Vector2.ZERO, ship, func(_k: String) -> Dictionary: return {})
	assert_eq(cam.action()["kind"], "launch")
	for i in 12:
		cam.update(0.25, Vector2.ZERO, ship, func(_k: String) -> Dictionary: return {})
	assert_true(cam.action().is_empty(), "a round that has gone is watched briefly, not for the full follow")
	for i in 10:
		cam.notify("launch", Vector3(0, 0, 9), "w:%d" % (10 + i))
	assert_true(cam._queue.size() <= WorldCamera.ACTION_QUEUE, "the queue is bounded")
	cam.orbit(50.0, 0.0)
	var az := cam.orbit_az
	cam.reset()
	assert_true(cam._queue.is_empty() and cam.action().is_empty(), "a new scenario forgets the last one's events")
	assert_eq(cam.mode, WorldCamera.ACTION, "but keeps the player's mode")
	assert_eq(cam.orbit_az, az, "and orbit")


func test_watch_station_stands_off_along_the_line_of_sight() -> void:
	var at := Vector3(0, 0, 10)
	var from := Vector3(0, -1, 100)
	var st := WorldCamera.watch_station(at, from, "hit")
	assert_true(st.y < 0.0, "on the side the camera was already looking from")
	assert_near(Vector2(st.x, st.y).length() * WorldPresentation.NM_TO_M, 650.0, 0.5, "close enough to see a hit")
	assert_true(st.z > at.z, "and a little above it")
	var chart := Vector3(1.5, -2.0, 30.0)
	var back := WorldCamera.to_chart(WorldCamera.to_world(chart, Vector2(3, 3)), Vector2(3, 3))
	assert_near(back.distance_to(chart), 0.0, 1e-6, "chart and world coordinates round-trip")


# --- Land and effects ----------------------------------------------------------------------

func test_land_climates_and_filter_weights() -> void:
	assert_eq(WorldLand.climate("arabian_sea", 12.0), "arid", "the Red Sea is desert")
	assert_eq(WorldLand.climate("north_atlantic", 68.0), "boreal", "Lofoten is boreal")
	assert_eq(WorldLand.climate("west_pacific", 10.0), "tropical")
	assert_eq(WorldLand.climate("mediterranean", 32.0), "arid", "the Libyan shore is desert")
	assert_eq(WorldLand.climate("mediterranean", 43.0), "mediterranean")
	for t in [0.0, 0.3, 0.77, 1.0]:
		var sum := 0.0
		for i in 4:
			sum += WorldLand.bspline_weight(t, i)
		assert_near(sum, 1.0, 1e-5, "B-spline weights sum to one at %.2f" % t)
	var mesh := WorldLand.grid_mesh()
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), (WorldLand.MESH_CELLS + 1) * (WorldLand.MESH_CELLS + 1), "one static grid")
	var n := WorldLand.MESH_CELLS + 1
	var centre_step: float = verts[n / 2 + 1].x - verts[n / 2].x
	var edge_step: float = verts[n - 1].x - verts[n - 2].x
	assert_true(centre_step < edge_step * 0.2, "dense at the focus, sparse at the edge")
	assert_near(verts[n - 1].x, WorldLand.MESH_HALF_NM * WorldPresentation.NM_TO_M, 0.5, "reaching the edge of the window")


func test_land_follows_the_chart_coast_and_heights() -> void:
	var sc := {"map": {"anchor_lat": 68.8, "anchor_lon": 13.5, "chart_region": "north_atlantic"}, "terrain": {"land": [{"id": "isle", "points_nm": [[0, 0], [4, 0], [4, 4], [0, 4]], "elevation_m": 200}]}}
	Bathymetry.load_for(sc)
	Terrain.load_from(sc)
	var land := WorldLand.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(land)
	land.build()
	land.update(Vector2(2, 2))
	var coast: WorldLand.CoastPatch = land._polygons.get_child(0)
	assert_eq(coast.outline[2], Vector2(4, -4), "north points up on the coast mask")
	assert_near(coast.relief.r, 1.0)
	assert_near(coast.relief.g * coast.relief.g * WorldLand.HEIGHT_SCALE_M, 200.0, 0.001)
	assert_true(land.is_land(Vector2(2, 2)), "inside the coastline is land")
	assert_true(not land.is_land(Vector2(-3, 2)), "outside it is sea, whatever the raster says")
	assert_eq(land.height_at(Vector2(-3, 2)), 0.0, "and has no ground")
	assert_true(land.height_at(Vector2(2, 2)) >= WorldLand.BASE_M + WorldLand.MIN_INLAND_M - 0.01, "land stands above the water")
	assert_true(land.height_at(Vector2(2, 2), 10.0) < land.height_at(Vector2(2, 2), 3000.0), "and rises inland from the beach")
	assert_true(land._mesh.visible, "the grid is drawn when there is land in the window")
	land.update(Vector2(500, 500))
	land.update(Vector2(500, 500))
	assert_true(not land._mesh.visible, "and not over open ocean")
	root.remove_child(land)
	land.free()
	Terrain.clear()
	Bathymetry.clear()


## The Action camera can take the view 100 nm in one frame. The coast masks are redrawn for the
## new place before the grid moves there, so in between the grid is hidden rather than drawn with
## a coast that belongs somewhere else; sliding a few miles keeps it.
func test_land_hides_rather_than_misplaces_its_coast_while_the_view_jumps() -> void:
	var sc := {"map": {"anchor_lat": 68.8, "anchor_lon": 13.5, "chart_region": "north_atlantic"}, "terrain": {"land": [
		{"id": "near", "points_nm": [[0, 0], [4, 0], [4, 4], [0, 4]], "elevation_m": 200},
		{"id": "far", "points_nm": [[100, 100], [104, 100], [104, 104], [100, 104]], "elevation_m": 200},
	]}}
	Bathymetry.load_for(sc)
	Terrain.load_from(sc)
	var land := WorldLand.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(land)
	land.build()
	land.update(Vector2(2, 2))
	assert_true(land._mesh.visible)
	land.update(Vector2(7, 2))
	assert_true(land._mesh.visible, "a slide of a few miles keeps the land in view while it recentres")
	land.update(Vector2(7, 2))
	land.update(Vector2(102, 102))
	assert_true(not land._mesh.visible, "a jump hides the old grid while the new coast is drawn")
	land.update(Vector2(102, 102))
	assert_true(land._mesh.visible, "and shows the land again once the grid is there")
	assert_eq(land._centre, Vector2(102, 102))
	assert_near(land._mesh.position.length(), 0.0, 0.01, "centred on the new origin")
	root.remove_child(land)
	land.free()
	Terrain.clear()
	Bathymetry.clear()


func test_smoke_trails_linger_after_the_round_and_then_go() -> void:
	var fx := WorldEffects.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(fx)
	fx.eye = Vector3(0, 50, 500)
	var seed := PackedVector3Array([Vector3(0, 0, 12), Vector3(0, 0, 80)])
	fx.trail_extend("w:1", Vector2(0, 0.1), 200.0, 30.0, seed)
	for i in 20:
		fx.tick(0.1)
		fx.trail_extend("w:1", Vector2(0, 0.1 + i * 0.02), 200.0, 30.0)
		fx.draw_trails()
	assert_true(fx.has_trail("w:1"), "a flying round lays a trail")
	var pts: PackedVector4Array = fx._trails["w:1"]["pts"]
	assert_eq(Vector2(pts[0].x, pts[0].y), Vector2.ZERO, "starting at the launcher")
	assert_true(pts.size() <= WorldEffects.TRAIL_SAMPLES, "with a bounded number of samples")
	fx.trail_release("w:1")
	fx.tick(WorldEffects.TRAIL_LIFE_S * 0.5)
	fx.draw_trails()
	assert_true(fx.has_trail("w:1"), "the smoke lingers after the round has gone")
	fx.rate = 0.0
	fx.tick(WorldEffects.TRAIL_LIFE_S * 2.0)
	fx.draw_trails()
	assert_true(fx.has_trail("w:1"), "and holds still while the simulation is paused")
	fx.rate = 1.0
	fx.tick(WorldEffects.TRAIL_LIFE_S)
	fx.draw_trails()
	assert_true(not fx.has_trail("w:1"), "then fades out and is released")
	for i in WorldEffects.MAX_TRAILS + 6:
		fx.trail_extend("w:%d" % (100 + i), Vector2(i, 0), 10.0, 30.0)
		fx.trail_release("w:%d" % (100 + i))
	assert_true(fx.trail_count() <= WorldEffects.MAX_TRAILS, "the number of trails is bounded")
	root.remove_child(fx)
	fx.free()


func test_scene_draws_launches_from_fresh_rounds_and_offers_them_to_action() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	ship.id = 11
	var own := WorldPresentation.own_entry(ship)
	scene.update(0.016, [own], own["key"])
	var wm := WeaponManager.new()
	var sam := Weapon.new()
	sam.id = 21
	sam.spec = DataDB.weapon("cw90_sm2mr")
	sam.faction = "BLUE"
	sam.shooter = ship
	sam.position = Vector2(0.01, 0.0)
	sam.time_alive_s = 0.25
	var shell := Weapon.new()
	shell.id = 22
	shell.spec = DataDB.weapon("cw90_phalanx")
	shell.faction = "BLUE"
	shell.shooter = ship
	shell.position = Vector2(0.02, 0.0)
	shell.time_alive_s = 0.25
	wm.in_flight.append(sam)
	wm.in_flight.append(shell)
	var entries: Array = [own]
	entries.append_array(WorldPresentation.weapon_entries(wm, null, "BLUE", ship))
	scene.update(0.016, entries, own["key"])
	assert_eq(scene._records["w:22"]["model_id"], "marker:tracer", "a gun round is drawn as a tracer")
	assert_true(scene.effects._flashes.size() >= 2, "a launch flash and a muzzle flash")
	assert_true(scene.effects.has_trail("w:21"), "the missile lays smoke")
	assert_true(not scene.effects.has_trail("w:22"), "the shell does not")
	var pts: PackedVector4Array = scene.effects._trails["w:21"]["pts"]
	assert_near(Vector2(pts[0].x, pts[0].y).distance_to(ship.position), 0.0, 0.01, "from the launcher")
	var events := scene.take_events()
	assert_eq(events.size(), 1, "one launch of ours for the Action camera; a gun burst is not an event")
	assert_eq(events[0]["key"], "w:21")
	assert_true(scene.take_events().is_empty(), "events are handed over once")
	scene.update(0.016, [own], own["key"])
	assert_true(not scene._records.has("w:21"), "the round has gone")
	assert_true(scene.effects.has_trail("w:21"), "but its smoke has not")
	var late := Weapon.new()
	late.id = 23
	late.spec = DataDB.weapon("cw90_sm2mr")
	late.faction = "BLUE"
	late.shooter = ship
	late.position = Vector2(3.0, 0.0)
	late.time_alive_s = 60.0
	wm.in_flight.append(late)
	entries = [own]
	entries.append_array(WorldPresentation.weapon_entries(wm, null, "BLUE", ship))
	scene.update(0.016, entries, own["key"])
	var late_pts: PackedVector4Array = scene.effects._trails["w:23"]["pts"]
	assert_near(Vector2(late_pts[0].x, late_pts[0].y).distance_to(late.position), 0.0, 0.01, "a round first seen mid-flight starts its smoke where it was seen, not at a launcher it was not seen leaving")
	wm.free()
	root.remove_child(scene)
	scene.free()


func _kinds(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["kind"])


func test_action_is_offered_both_the_launch_and_the_recovery_of_one_sortie() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var cv := _unit("cw90_nimitz", "BLUE", Vector2.ZERO)
	cv.id = 1
	var jet := _unit("cw90_f14a", "BLUE", Vector2(0.3, 0.0))
	jet.id = 2
	jet.home = cv
	var cv_e := WorldPresentation.own_entry(cv)
	scene.update(0.016, [cv_e], cv_e["key"])
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 300.0
	scene.update(0.016, [cv_e, WorldPresentation.own_entry(jet)], cv_e["key"])
	assert_eq(_kinds(scene.take_events()), ["air_launch"], "the jet leaving the deck is offered")
	jet.position = Vector2(20.0, 0.0)
	for i in 10:
		scene.update(0.016, [cv_e, WorldPresentation.own_entry(jet)], cv_e["key"])
	assert_true(scene.take_events().is_empty(), "nothing while it is out on CAP inside the view")
	jet.position = Vector2(1.0, 0.0)
	jet.flight_state = Unit.FlightState.RECOVERING
	for i in 10:
		scene.update(0.016, [cv_e, WorldPresentation.own_entry(jet)], cv_e["key"])
	assert_eq(_kinds(scene.take_events()), ["recovery"], "and coming back aboard the same sortie is offered too, once")
	jet.flight_state = Unit.FlightState.AIRBORNE
	for i in 10:
		scene.update(0.016, [cv_e, WorldPresentation.own_entry(jet)], cv_e["key"])
	assert_true(scene.take_events().is_empty(), "a wave-off after the recovery was shown is not a new launch")
	root.remove_child(scene)
	scene.free()


func test_poor_visibility_closes_in_the_sea_and_the_sky_but_a_clear_day_does_not() -> void:
	var clear := WorldPresentation.DEFAULT_VISIBILITY_NM
	assert_eq(WorldScene.sea_fog_density(clear), 0.0, "a clear day leaves the sea dark to the horizon")
	assert_eq(WorldScene.sea_fog_density(clear * 2.0), 0.0, "and a better one too")
	assert_eq(WorldScene.sky_murk(clear), 0.0, "and the sky as it is")
	assert_true(WorldScene.sea_fog_density(5.0) > 0.0 and WorldScene.sky_murk(5.0) > 0.0, "5 nm visibility closes both in")
	assert_true(WorldScene.sea_fog_density(1.0) > WorldScene.sea_fog_density(5.0) and WorldScene.sky_murk(1.0) > WorldScene.sky_murk(5.0), "and 1 nm more so")
	var two_nm := 1.0 - exp(-2.0 * WorldPresentation.NM_TO_M * WorldScene.sea_fog_density(1.0))
	assert_true(two_nm > 0.3, "in 1 nm visibility the sea 2 nm out is well into the murk, got %.2f" % two_nm)
	assert_true(WorldScene.sea_fog_density(1.0) <= WorldScene.haze_density(1.0), "never thicker than what hulls and land fade into")
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	scene.set_weather(3, 1.0, {})
	assert_near(float(scene._ocean_material.get_shader_parameter("fog_density")), WorldScene.sea_fog_density(1.0), 1e-9, "the sea is handed its fog")
	assert_near(scene._env.fog_sky_affect, WorldScene.sky_murk(1.0), 1e-6, "and the sky washed toward it")
	assert_near(scene._env.fog_density, WorldScene.haze_density(1.0), 1e-9)
	scene.set_weather(3, clear, {})
	assert_eq(float(scene._ocean_material.get_shader_parameter("fog_density")), 0.0, "clearing weather clears the sea")
	assert_eq(scene._env.fog_sky_affect, 0.0)
	scene.set_time_of_day(Vector3(0.3, 0.6, 0.7).normalized(), 35.0)
	assert_eq(scene._ocean_material.get_shader_parameter("fog_color"), scene._env.fog_light_color, "the sea fades into the fog's own colour")
	assert_eq(scene._ocean_material.get_shader_parameter("far_color"), scene._sky_material.get_shader_parameter("below_color"), "sea and sky meet at the same horizon colour")
	root.remove_child(scene)
	scene.free()


func test_ocean_shader_compiles_takes_its_fog_and_hashes_its_noise_in_integers() -> void:
	var shader: Shader = load("res://scripts/ui/world_ocean.gdshader")
	var names: Array = shader.get_shader_uniform_list().map(func(p: Dictionary) -> String: return p["name"])
	assert_true(names.has("fog_density") and names.has("fog_color"), "the shader compiles, with its own fog")
	var code := shader.code
	assert_true(code.contains("world_sea_height(w, CAMERA_POSITION_WORLD)"), "sea, wakes and waterlines share their surface height")
	var water: ShaderInclude = load("res://scripts/ui/world_swell.gdshaderinc")
	var at := water.code.find("float world_hash(")
	assert_true(at >= 0, "the lattice hash is there")
	var body := water.code.substr(at, water.code.find("}", at) - at)
	assert_true(body.contains("uvec2") and not body.contains("fract("), "and hashes in integers: a float fract of a large product goes flat tens of kilometres from the origin")
	assert_true(code.contains("fog_density") and code.substr(code.find("void fragment()")).contains("fog_density"), "the sea applies its fog in the fragment")
	var calm := WorldPresentation.swell_params(0)
	assert_true(calm.x == 0.0 and calm.z == 0.0, "a calm sea has the same flat surface as its hulls and wakes")


func test_weather_follows_explicit_rain_and_wind_changes_without_a_sea_state_change() -> void:
	assert_eq(WorldScene.weather_profile({"sea_state": 6, "visibility_nm": 1.0})["rain_intensity"], 0.0, "rough or foggy conditions alone never imply rainfall")
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	scene.set_weather(3, 9.0, {"wind_kn": 12.0, "cloud_cover": 0.2})
	var old_wind := scene.effects.wind.length()
	scene.set_weather(3, 9.0, {"wind_kn": 24.0, "cloud_cover": 0.65, "rain_intensity": 0.12, "cloud_base_m": 1100.0})
	assert_near(scene.effects.wind.length(), old_wind * 2.0, 0.01, "a wind-only change invalidates the weather cache")
	assert_eq(scene.cloud_cover, 0.65)
	assert_eq(scene.rain_intensity, 0.12)
	assert_eq(scene.cloud_base_m, 1100.0)
	assert_eq(float(scene._sky_material.get_shader_parameter("cloud_cover")), 0.65, "the sky receives the scenario's cloud cover")
	assert_eq(float(scene._ocean_material.get_shader_parameter("cloud_cover")), 0.65, "the water reflects the same overcast sky")
	scene.paused = false
	scene.sim_now = 240.25
	scene.update(0.25, [], "")
	var clock := scene.weather_time
	scene.paused = true
	scene.update(2.0, [], "")
	assert_eq(scene.weather_time, clock, "paused weather does not drift while the camera can still orbit")
	scene.reset()
	assert_eq(scene.weather_time, 0.0, "new operations reset the weather animation")
	root.remove_child(scene)
	scene.free()


func test_water_hull_and_sky_use_the_same_mission_time_after_pause_and_restore() -> void:
	var environment := Detection.environment
	var sea := Detection.sea_state
	var light := Detection.light
	var time := SimClock.sim_time
	var remainder := SimClock._accum
	var paused := SimClock.paused
	var f := _live_view([_unit("cw90_perry", "BLUE", Vector2.ZERO)])
	var view: WorldView = f.view
	Detection.set_environment({"sea_state": 4, "wind_from_deg": 270.0, "wind_kn": 18.0, "rain_intensity": 0.5})
	SimClock.paused = false
	SimClock.sim_time = 512.0
	SimClock._accum = 0.125
	view._process(0.016)
	var scene := view._scene
	var position := Vector3(13.0, 0.0, 27.0)
	assert_eq(scene.weather_time, 512.125, "the rendered sea includes the fractional time between ticks")
	var expected := WorldPresentation.swell_height(Vector2(position.x, position.z), scene.weather_time, scene._swell, scene._wind, scene._wind2)
	assert_near(scene.swell_at(position), expected, 0.00001, "the water surface follows fractional time")
	assert_eq(scene._sky_material.get_shader_parameter("weather_time"), scene.weather_time)
	assert_eq(view._rain_material.get_shader_parameter("weather_time"), scene.weather_time)
	var lean: Variant = view._rain_material.get_shader_parameter("crosswind")
	assert_true(lean is float and is_equal_approx(lean, scene.effects.wind.dot(scene.camera.global_basis.x)), "rain blows across the view with the same wind as the sky")
	assert_true((scene._sky_material.get_shader_parameter("cloud_wind") as Vector2).x > 0.0, "wind from the west travels east in the sky")
	SimClock.sim_time += 8.0
	SimClock._accum = 0.0
	SimClock.paused = true
	view._process(1.0)
	var frozen := scene.swell_at(position)
	expected = WorldPresentation.swell_height(Vector2(position.x, position.z), 520.0, scene._swell, scene._wind, scene._wind2)
	assert_near(frozen, expected, 0.00001, "the hull rides the water at elapsed mission time")
	view._process(3.0)
	assert_near(scene.swell_at(position), frozen, 0.00001, "paused render time cannot move the hull")
	view.reset_presentation()
	view._process(0.016)
	assert_eq(scene.weather_time, 520.0, "reopening the scene at the restored time rebuilds the same weather")
	assert_eq(scene._sky_material.get_shader_parameter("weather_time"), 520.0)
	assert_near(scene.swell_at(position), frozen, 0.00001)
	_free_view(f)
	Detection.environment = environment
	Detection.sea_state = sea
	Detection.light = light
	SimClock.sim_time = time
	SimClock._accum = remainder
	SimClock.paused = paused


func test_paused_sun_cache_relights_when_cloud_cover_changes() -> void:
	var view := WorldView.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(view)
	var noon := _unix("1990-03-21T12:00:00")
	var chart := {"anchor_lat": 0.0, "anchor_lon": 0.0}
	view._scene.set_weather(3, 9.0, {"cloud_cover": 0.0})
	view._update_sun(noon, chart)
	var clear_energy := view._scene._sun.light_energy
	assert_true(clear_energy > 1.0, "the clear noon scene is directly lit")
	view._scene.set_weather(3, 9.0, {"cloud_cover": 1.0})
	assert_true(view._scene.sunlight_needs_update(), "weather invalidates the scene's lighting")
	view._update_sun(noon, chart)
	assert_true(view._scene._sun.light_energy < clear_energy * 0.5, "unchanged paused time still applies cloud attenuation")
	assert_true(not view._scene.sunlight_needs_update(), "the updated lighting is cached again")
	view._scene.set_weather(3, 9.0, {"cloud_cover": 0.0})
	view._update_sun(noon, chart)
	assert_near(view._scene._sun.light_energy, clear_energy, 0.001, "clearing weather restores light without a clock tick")
	root.remove_child(view)
	view.free()


func test_suspended_observer_builds_once_when_command_is_taken() -> void:
	var view := WorldView.new()
	view.set_suspended(true)
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(702, 282)
	assert_true(view.find_children("*", "SubViewport", true, false).is_empty(), "the desk and briefing need no observer render targets")
	view.set_camera_mode(WorldView.CAM_DETACHED)
	view.set_orbit(142.0, 29.0, 1.3)
	view.reset_presentation()
	view.set_suspended(false)
	var viewport := view._viewport
	var scene := view._scene
	assert_true(viewport != null and scene != null and scene.camera != null, "taking command installs the camera and its renderer")
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	assert_eq(view.camera_mode(), WorldView.CAM_DETACHED)
	assert_near(view.rig.orbit_az, 142.0)
	view.set_suspended(true)
	view.hide()
	view.set_suspended(false)
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED, "a hidden pane stays stopped after closing the modal")
	view.show()
	assert_true(view._scene == scene and view._viewport == viewport, "the same camera and render targets resume")
	root.remove_child(view)
	view.free()


func test_world_view_fills_its_slot_names_its_cameras_and_stops_behind_a_modal() -> void:
	var view := WorldView.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(view)
	var seen: Array[int] = []
	view.camera_mode_changed.connect(func(m: int) -> void: seen.append(m))
	assert_eq(view.camera_mode_name(), "Tether", "Tether by default")
	view.cycle_camera_mode()
	assert_eq(view.camera_mode_name(), "Fly-by")
	view.set_camera_mode(WorldView.CAM_DETACHED)
	assert_eq(view.camera_mode_name(), "Detached")
	view.set_camera_mode(WorldView.CAM_ACTION)
	view.set_camera_mode(WorldView.CAM_ACTION)
	assert_eq(seen, [WorldView.CAM_FLYBY, WorldView.CAM_DETACHED, WorldView.CAM_ACTION] as Array[int], "each change is announced once")
	assert_eq(view.anchor_right, 1.0, "the pane fills its parent")
	assert_eq(view.anchor_bottom, 1.0)
	# A slot of the bottom strip's size: pin the anchors to the corner so the size is the pane's own.
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(702, 282)
	assert_true(view.visible and view.is_processing(), "in the tree, it renders")
	assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	view.set_suspended(true)
	assert_true(not view.is_processing(), "behind a modal screen it stops")
	assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	view.set_suspended(false)
	assert_true(view.is_processing(), "and starts again after")
	view.hide()
	assert_true(not view.is_processing(), "hidden, nothing renders")
	view.show()
	view.add_effect(Vector2.ZERO, "hit", true)
	view.reset_presentation()
	root.remove_child(view)
	view.free()


# --- The pane over a simulation --------------------------------------------------------------

## A live pane over hand-built managers, with a chart that only holds the hook.
func _live_view(units: Array) -> Dictionary:
	var sim := Simulation.new()
	sim.unit_manager = UnitManager.new()
	sim.track_manager = TrackManager.new()
	for u in units:
		sim.unit_manager.add_unit(u)
	var map := TacticalMap.new()
	map.simulation = sim
	map.unit_manager = sim.unit_manager
	map.track_manager = sim.track_manager
	var view := WorldView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(640, 360)
	view.map = map
	view.simulation = sim
	Detection.environment = {}
	return {"view": view, "map": map, "sim": sim, "tm": sim.track_manager}


func _free_view(f: Dictionary) -> void:
	var view: WorldView = f["view"]
	view.get_parent().remove_child(view)
	view.free()
	(f["map"] as Node).free()
	var sim: Simulation = f["sim"]
	sim.unit_manager.free()
	sim.track_manager.free()
	sim.free()


func _model_centre(view: WorldView, key: String) -> Vector3:
	var rec: Dictionary = view._scene._records[key]
	return (rec.root as Node3D).global_transform * (rec.bounds as AABB).get_center()


func _double_click_world(view: WorldView, at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.double_click = true
	click.pressed = true
	click.position = at
	view._gui_input(click)


func test_double_click_inspects_only_current_held_contacts_and_keeps_command_selection() -> void:
	Terrain.clear()
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var sighted := _unit("cw90_slava", "RED", Vector2(1, 0))
	var f := _live_view([ship, sighted])
	var view: WorldView = f.view
	var map: TacticalMap = f.map
	var visual := _hold(f.tm, "T1", sighted, sighted.position, Track.Classification.CLASS_KNOWN)
	var marker := _hold(f.tm, "T2", null, Vector2(-2, 0), Track.Classification.UNKNOWN)
	map.select_units([ship])
	view._process(0.016)
	var camera := view._scene.camera
	for key: String in ["u:%d" % sighted.id, "t:T2"]:
		var centre := _model_centre(view, key)
		camera.look_at_from_position(centre + Vector3(0, 100, 400), centre)
		_double_click_world(view, camera.unproject_position(centre))
		assert_eq(map.inspection_track(), visual if key.begins_with("u:") else marker)
		assert_eq(map.selected, [ship])
	map.select_track(null)
	map.show_hostiles = false
	var at := camera.unproject_position(_model_centre(view, "t:T2"))
	_double_click_world(view, at)
	assert_eq(map.selected_track, null, "filtered contacts cannot be inspected from the pane")
	map.show_hostiles = true
	f.tm._tracks["BLUE"].erase(marker)
	_double_click_world(view, at)
	assert_eq(map.selected_track, null, "a rendered record can outlast the commander's report")
	map.select_units([])
	var own_centre := _model_centre(view, "u:%d" % ship.id)
	camera.look_at_from_position(own_centre + Vector3(0, 100, 400), own_centre)
	_double_click_world(view, camera.unproject_position(own_centre))
	assert_eq(map.selected, [ship], "the own-platform gesture still works")
	_free_view(f)


func test_contact_pick_cannot_pass_through_a_model_or_land_or_pick_behind_the_camera() -> void:
	Terrain.clear()
	Bathymetry.clear()
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2(-2, 0))
	var sighted := _unit("cw90_slava", "RED", Vector2.ZERO)
	var f := _live_view([ship, sighted])
	var view: WorldView = f.view
	var marker := _hold(f.tm, "T3", null, Vector2(0, 1), Track.Classification.UNKNOWN)
	f.map.select_units([ship])
	view._process(0.016)
	var camera := view._scene.camera
	var front := _model_centre(view, "u:%d" % sighted.id)
	var back := _model_centre(view, "t:T3")
	var eye := front + (front - back).normalized() * 250.0
	camera.look_at_from_position(eye, back)
	var at := camera.unproject_position(back)
	_double_click_world(view, at)
	assert_eq(f.map.selected_track, null, "an unlabelled nearer hull blocks the contact")
	view._scene._records["u:%d" % sighted.id].root.hide()
	Terrain.load_from({"terrain": {"land": [{"id": "island", "points_nm": [[-0.3, 0.3], [0.3, 0.3], [0.3, 0.7], [-0.3, 0.7]]}]}})
	_double_click_world(view, at)
	assert_eq(f.map.selected_track, null, "land between the camera and marker blocks inspection")
	Terrain.clear()
	camera.look_at(eye + (eye - back))
	_double_click_world(view, at)
	assert_eq(f.map.selected_track, null, "the contact is now behind the viewer")
	camera.look_at(back)
	_double_click_world(view, Vector2(-1, at.y))
	assert_eq(f.map.selected_track, null, "a point outside the pane never picks a model")
	_double_click_world(view, at)
	assert_eq(f.map.selected_track, marker, "the same held marker can be inspected in clear view")
	_free_view(f)


func test_overhead_tether_keeps_the_hull_in_frame_and_does_not_roll_over() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).select_units([ship])
	view.size = Vector2(780, 300)
	var camera := view._scene.camera
	for azimuth in [0.0, 90.0, 180.0]:
		view.set_orbit(azimuth, 84.0)
		view._process(0.016)
		var right := camera.global_basis.x
		view.set_orbit(azimuth, 85.0)
		view._process(0.016)
		assert_true(camera.global_basis.x.dot(right) > 0.999, "the view keeps its orientation through the last degree of orbit")
		var hull: Dictionary = view._scene._records[view._focus_key]
		var bounds: AABB = hull["bounds"]
		for end in [-0.5, 0.5]:
			var point: Vector3 = (hull["root"] as Node3D).to_global(bounds.get_center() + Vector3.RIGHT * bounds.size.x * end)
			assert_true(camera.is_position_in_frustum(point), "the default zoom fits both ends of the hull in the short, wide pane")
	_free_view(f)


func _camera_press(view: WorldView, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	view._gui_input(event)


func test_camera_gestures_change_the_visible_mode_without_disturbing_the_tether() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).select_units([ship])
	view.set_orbit(135.0, 21.0, 1.2)
	view._process(0.016)
	var camera := view._scene.camera
	for mode in [WorldView.CAM_FLYBY, WorldView.CAM_DETACHED, WorldView.CAM_ACTION]:
		view.set_camera_mode(mode)
		if mode == WorldView.CAM_ACTION:
			view.rig.notify("recovery", Vector3(0, 0, 8))
		view._process(0.016)
		var eye := camera.global_position
		_camera_press(view, MOUSE_BUTTON_WHEEL_UP)
		_camera_press(view, MOUSE_BUTTON_LEFT)
		var move := InputEventMouseMotion.new()
		move.relative = Vector2(80, 40)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		view._gui_input(move)
		view._process(0.016)
		assert_true(camera.fov < WorldCamera.FOV_DEG, "the wheel zooms the current %s shot" % view.camera_mode_name())
		assert_true(eye.distance_to(camera.global_position) < 0.05, "the camera keeps its station while zooming")
		assert_eq(view.rig.zoom, 1.2, "wheel gestures leave the saved tether alone")
		assert_eq(view.rig.orbit_az, 135.0, "dragging a stationary view does not spin the hidden tether")
		_camera_press(view, MOUSE_BUTTON_MIDDLE)
		view._process(0.016)
		assert_near(camera.fov, WorldCamera.FOV_DEG, 0.001, "middle click resets the lens")
	view.set_camera_mode(WorldView.CAM_TETHER)
	assert_eq(view.rig.zoom, 1.2)
	_camera_press(view, MOUSE_BUTTON_MIDDLE)
	assert_eq(view.rig.zoom, 1.0)
	assert_eq(view.rig.orbit_az, WorldCamera.DEFAULT_AZ)
	assert_eq(view.rig.orbit_pitch, WorldCamera.DEFAULT_PITCH)
	_free_view(f)


func test_double_click_hooks_the_whole_hull_but_never_a_sinking_one() -> void:
	Terrain.clear()
	Bathymetry.clear()
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).select_units([ship])
	view.set_orbit(90.0, 12.0)
	view._process(0.016)
	var scene := view._scene
	var hull: Dictionary = scene._records[view._focus_key]
	var bounds: AABB = hull["bounds"]
	var model: Node3D = hull["root"]
	var bow := scene.camera.unproject_position(model.to_global(bounds.get_center() + Vector3.RIGHT * bounds.size.x * 0.37))
	var centre := scene.camera.unproject_position(model.global_position)
	assert_true(bow.distance_to(centre) > 30.0, "the bow lies outside the old centre-only picking radius")
	view.map.select_units([])
	_double_click_world(view, bow)
	assert_eq(view.map.selected, [ship], "a click on the bow counts")
	view.map.select_units([])
	ship.alive = false
	scene.update(0.016, [], "")
	assert_true(scene.is_dying(view._focus_key))
	_double_click_world(view, centre)
	assert_true(view.map.selected.is_empty(), "a sinking hull cannot be hooked again")
	_free_view(f)


func test_paused_world_updates_detected_and_forgotten_missiles() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var sim: Simulation = f["sim"]
	sim.weapon_manager = WeaponManager.new()
	sim.threat_manager = ThreatManager.new()
	var w := Weapon.new()
	w.id = 42
	w.spec = DataDB.weapon("cw90_kh22")
	w.faction = "RED"
	w.position = Vector2(4, 0)
	sim.weapon_manager.in_flight.append(w)
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	view._process(0.016)
	assert_true(not view._scene.has_record("threat:1"), "an undetected missile is absent")
	sim.threat_manager.mark_detected("BLUE", w, SimClock.sim_time, ship)
	view._process(0.016)
	assert_true(view._scene.has_record("threat:1"), "a detection appears without waiting for another simulation tick")
	sim.threat_manager.forget(w)
	view._process(0.016)
	assert_true(not view._scene.has_record("threat:1"), "a forgotten missile disappears while paused")
	sim.weapon_manager.free()
	sim.threat_manager.free()
	_free_view(f)
	SimClock.paused = saved_paused


func test_paused_world_updates_fired_and_cleared_weapons() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var sim: Simulation = f["sim"]
	sim.weapon_manager = WeaponManager.new()
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	view._process(0.016)
	var track := Track.new()
	track.position = Vector2(10, 0)
	sim.weapon_manager._fire_round(ship, DataDB.weapon("cw90_harpoon"), track)
	view._process(0.016)
	assert_true(view._scene.has_record("w:1"), "an own launch appears immediately while paused")
	sim.weapon_manager.clear()
	view._process(0.016)
	assert_true(not view._scene.has_record("w:1"), "cleared weapons leave the paused pane immediately")
	sim.weapon_manager.free()
	_free_view(f)
	SimClock.paused = saved_paused


func test_paused_world_drops_shared_missiles_when_reference_goes_off_the_link() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var boat := _unit("cw90_los_angeles", "BLUE", Vector2.ZERO)
	boat.spec = boat.spec.duplicate() as PlatformSpec
	boat.spec.has_datalink = true
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2(1, 0))
	var f := _live_view([boat, ship])
	var sim: Simulation = f["sim"]
	sim.weapon_manager = WeaponManager.new()
	sim.threat_manager = ThreatManager.new()
	var w := Weapon.new()
	w.id = 42
	w.spec = DataDB.weapon("cw90_kh22")
	w.faction = "RED"
	w.position = Vector2(4, 0)
	sim.weapon_manager.in_flight.append(w)
	sim.threat_manager.mark_detected("BLUE", w, SimClock.sim_time, ship)
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [boat] as Array[Unit]
	view._process(0.016)
	assert_true(view._scene.has_record("threat:1"), "the surfaced boat receives its escort's detection")
	boat.depth_m = 100.0
	view._process(0.016)
	assert_true(not view._scene.has_record("threat:1"), "going off the link removes another observer's missile from the paused pane")
	sim.weapon_manager.free()
	sim.threat_manager.free()
	_free_view(f)
	SimClock.paused = saved_paused


func test_clearing_a_paused_hook_reculls_around_the_force_centre() -> void:
	var first := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var second := _unit("cw90_perry", "BLUE", Vector2(70, 0))
	var f := _live_view([first, second])
	var view: WorldView = f["view"]
	var map: TacticalMap = f["map"]
	map.selected = [first] as Array[Unit]
	view._process(0.016)
	assert_true(not view._scene.has_record("u:%d" % second.id), "the distant escort starts outside the hooked ship's view")
	map.selected.clear()
	view._process(0.016)
	assert_eq(view._focus_key, "force", "clearing the hook follows the force centre")
	assert_true(view._scene.has_record("u:%d" % second.id), "both ships are drawn around the new focus without waiting for a tick")
	_free_view(f)


func test_inspected_3d_contact_uses_the_same_picture_as_the_chart() -> void:
	var escort := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var patrol := _unit("cw90_perry", "BLUE", Vector2.ZERO)
	patrol.spec = patrol.spec.duplicate() as PlatformSpec
	patrol.spec.has_datalink = false
	var near_plot := _unit("cw90_slava", "RED", Vector2(26, 0))
	var far_plot := _unit("cw90_udaloy", "RED", Vector2(34, 0))
	var f := _live_view([escort, patrol, near_plot, far_plot])
	var tm: TrackManager = f["tm"]
	var map: TacticalMap = f["map"]
	map.track_manager = tm
	var view: WorldView = f["view"]
	var shared := _hold(tm, "T8000", far_plot, Vector2(32, 0), Track.Classification.SURFACE)
	var report := SensorContact.make(near_plot, Vector2(25, 1), 1.0, 0.8, 0.1, 26.0, "radar", patrol)
	tm.observe_contact("BLUE", report, SimClock.sim_time, 1.0)
	var local: Track = tm.tracks_for(patrol)[0]
	map.select_units([patrol])
	map.select_track(local)
	view._process(0.016)
	assert_eq(view._origin_nm, local.position)
	assert_true(view._scene.has_record("t:" + local.id), "the inspected local report is rendered")
	assert_true(view._scene.has_record("t:" + shared.id), "the shared plot remains visible alongside the local report")
	map.select_units([escort])
	view._process(0.016)
	assert_true(view._scene.has_record("t:" + local.id), "changing the hook keeps the reported contact in the common picture")
	map.select_units([patrol])
	map.select_track(local)
	local.status = Track.Status.LOST
	map._prune_selection()
	view._process(0.016)
	assert_eq(view._focus_key, "u:%d" % patrol.id, "dropping the inspected contact returns the camera to the retained platform")
	assert_true(not view._scene.has_record("t:" + local.id), "the lost estimate leaves the rendered picture")
	_free_view(f)


func test_a_new_hook_takes_the_camera_off_a_ship_that_is_going_down() -> void:
	var first := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var second := _unit("cw90_perry", "BLUE", Vector2(3, 0))
	var f := _live_view([first, second])
	var view: WorldView = f["view"]
	var map: TacticalMap = f["map"]
	map.selected = [first] as Array[Unit]
	view._process(0.016)
	assert_eq(view._focus_key, "u:%d" % first.id, "the hooked ship is the subject")
	first.alive = false
	map.selected = [] as Array[Unit]  # the chart prunes the loss from the hook
	view.refocus()
	for i in 3:
		view._process(0.016)
	assert_eq(view._focus_key, "u:%d" % first.id, "a lost ship is watched as it goes down")
	assert_true(view._scene.is_dying(view._focus_key))
	map.selected = [second] as Array[Unit]
	view.refocus()
	view._process(0.016)
	assert_eq(view._focus_key, "u:%d" % second.id, "but the player hooking another ship takes the camera there at once")
	for i in 3:
		view._process(0.016)
	assert_eq(view._focus_key, "u:%d" % second.id, "and it stays there")
	_free_view(f)


func test_picking_in_3d_hooks_the_last_reported_platform_and_ignores_a_wreck() -> void:
	Terrain.clear()
	var boat := _unit("cw90_los_angeles", "BLUE", Vector2(15, 0))
	boat.depth_m = 100.0
	var f := _live_view([boat])
	var map: TacticalMap = f["map"]
	var view: WorldView = f["view"]
	map.unit_manager.configure_submarine_comms("BLUE", true)
	boat.position = Vector2(22, 0)
	map.size = Vector2(800, 600)
	map.ppn = 50.0
	view._process(0.016)
	var centre := _model_centre(view, "u:%d" % boat.id)
	view._scene.camera.look_at_from_position(centre + Vector3(0, 100, 400), centre)
	var screen := view._scene.camera.unproject_position(centre)
	_double_click_world(view, screen)
	assert_eq(map.selected, [boat], "the model at the last report can be hooked while the boat is silent")
	assert_eq(map.center_nm, Vector2(15, 0), "the chart pans to that same report")
	boat.alive = false
	map.clear_selection()
	_double_click_world(view, screen)
	assert_true(map.selected.is_empty(), "a rendered model cannot bring a lost platform back into the hook")
	_free_view(f)


func test_hooking_a_contact_beside_the_ship_leaves_a_detached_eye_where_it_is() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	ship.heading_deg = 0.0
	var other := _unit("cw90_perry", "BLUE", Vector2(3, 0))
	var red := _unit("cw90_slava", "RED", Vector2(30, 0))
	var f := _live_view([ship, other, red])
	var view: WorldView = f["view"]
	var map: TacticalMap = f["map"]
	map.selected = [ship] as Array[Unit]
	view._process(0.016)
	view.set_camera_mode(WorldView.CAM_DETACHED)
	view._process(0.016)
	var eye := WorldCamera.to_chart(view._scene.camera.global_position, view._origin_nm)
	ship.position = Vector2(0.0, 0.5)
	view._process(0.016)
	map.selected_track = _hold(f["tm"], "T1001", red, Vector2(29, 1), Track.Classification.SURFACE)
	view.refocus()
	view._process(0.016)
	var after := WorldCamera.to_chart(view._scene.camera.global_position, view._origin_nm)
	assert_near(Vector2(after.x, after.y).distance_to(Vector2(eye.x, eye.y)) * WorldPresentation.NM_TO_M, 0.0, 1.0, "the subject is still the ship, so the detached eye does not jump")
	map.selected = [ship] as Array[Unit]
	view.refocus()
	assert_true(not view.rig._cut, "hooking the same ship again is no new subject either")
	map.selected = [other] as Array[Unit]
	view.refocus()
	assert_true(view.rig._cut, "hooking another ship is")
	_free_view(f)


func test_action_cuts_to_witnessed_events_anywhere_on_the_plot() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var far := _unit("cw90_perry", "BLUE", Vector2(60, 0))
	var near := _unit("cw90_perry", "BLUE", Vector2(8, 0))
	var f := _live_view([ship, far, near])
	var view: WorldView = f["view"]
	var map: TacticalMap = f["map"]
	map.selected = [ship] as Array[Unit]
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	view.add_effect(far.position, "hit", true)
	assert_eq(view.rig._queue.size(), 1, "a hit on one of ours 60 nm off is cut to: the view goes there")
	assert_eq(int(view.rig._queue[0]["priority"]), WorldCamera.EVENT_PRIORITY["hit"] + WorldCamera.OWN_LOSS_BONUS, "as a hit on one of ours")
	view.add_effect(near.position, "hit", true)
	assert_eq(view.rig._queue.size(), 2, "and so is one 8 nm off")
	view._process(0.016)
	assert_eq(view._origin_nm, far.position, "the origin moves to the event Action shows")
	assert_true(view._scene.has_record("u:%d" % far.id), "and what it happened to is drawn there")
	assert_true(view._scene.camera.global_position.length() < 3000.0, "with the eye beside it, not 60 nm from the origin")
	_free_view(f)


## The Action camera's subject is our round for its whole flight, however far it goes; the view's
## origin goes with it, and the impact holds the camera for a few seconds after.
func test_action_pursues_our_round_to_a_target_90_nm_off_and_then_holds_on_the_impact() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = false  # a stopped clock holds the shot; no tick runs inside a test
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(90, 0))
	var f := _live_view([ship, red])
	var sim: Simulation = f["sim"]
	sim.weapon_manager = WeaponManager.new()
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	var held := _hold(f["tm"], "T1003", red, Vector2(90.2, 0.1), Track.Classification.SURFACE)
	sim.weapon_manager._fire_round(ship, DataDB.weapon("cw90_harpoon"), held)
	var w: Weapon = sim.weapon_manager.in_flight[-1]
	view._process(0.016)
	view._process(0.016)
	assert_eq(view.rig.action_subject_key(), "w:%d" % w.id, "the launch of our round is cut to and followed")
	assert_true(view.rig.action()["pursue"], "as a pursuit")
	w.position = Vector2(60, 0)
	sim.weapon_manager.revision += 1
	for i in int(WorldCamera.ACTION_FOLLOW_S / 0.25) + 8:
		view._process(0.25)
	assert_eq(view.rig.action_subject_key(), "w:%d" % w.id, "well past the old follow time and 60 nm out it is still the subject")
	assert_eq(view._origin_nm, w.position, "the floating origin has gone with it")
	assert_true(view._scene.has_record("w:%d" % w.id), "it is drawn")
	assert_true(view._scene.has_record("t:T1003"), "and so is the contact it is flying at, as the plot holds it")
	var eye: Vector3 = view._scene.camera.global_position
	assert_true(eye.length() < 1000.0, "the eye is close behind the round, near the origin, where the sea is drawn")
	var sea: Vector3 = view._scene._ocean.position
	assert_near(Vector2(sea.x, sea.z).distance_to(Vector2(eye.x, eye.z)), 0.0, 0.01, "the ocean is under the eye")
	assert_true(view._scene.has_record("u:%d" % ship.id), "the hooked ship is kept, so the tether finds it again")
	# The round arrives: it is gone from the air, and the hit is reported where the plot has it.
	w.position = Vector2(90.15, 0.0)
	sim.weapon_manager.revision += 1
	view._process(0.016)
	w.phase = Weapon.Phase.DEAD
	sim.weapon_manager.in_flight.erase(w)
	sim.weapon_manager.revision += 1
	view.add_effect(red.position, "hit", false, -1.0, red)
	view._process(0.016)
	var a := view.rig.action()
	assert_eq(a.get("kind", ""), "hit", "the run ends in the hit")
	assert_true(not a["follow"], "the camera holds on it")
	assert_true(view.rig._queue.is_empty(), "and the hold stands in for a separate cut to the same hit")
	view._process(0.016)
	assert_eq(view._origin_nm, held.position, "the origin is at the impact as the plot holds it")
	assert_eq(view._subject_label.text, "Weapon impact · Track 1003")
	for i in int((WorldCamera.ACTION_IMPACT_HOLD_S - 1.0) / 0.25):
		view._process(0.25)
	assert_eq(view.rig.action().get("kind", ""), "hit", "the impact holds for a few seconds")
	for i in 8:
		view._process(0.25)
	assert_true(view.rig.action().is_empty(), "and then it is over")
	assert_eq(view._origin_nm, ship.position, "the camera is back on the hooked ship")
	assert_eq(view._subject_label.text, ship.callsign)
	sim.weapon_manager.free()
	_free_view(f)
	SimClock.paused = saved_paused


func test_a_pursuit_gives_way_only_to_a_hit_on_one_of_ours() -> void:
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.ACTION)
	var ship := _frame(Vector3.ZERO, 0.0)
	var round := {"position": Vector3(0, 30, -2000), "length": 6.0, "heading": 0.0, "domain": "weapon"}
	var lookup := func(key: String) -> Dictionary: return round if key == "w:7" else {}
	cam.notify("launch", Vector3(0, 0, 10), "w:7", {"pursue": true})
	cam.update(0.016, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action_subject_key(), "w:7")
	cam.notify("destroyed", Vector3(5, 5, 9))
	cam.update(WorldCamera.MIN_SHOT_S + 0.1, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action_subject_key(), "w:7", "someone else's loss does not take the camera off our round")
	for i in int(WorldCamera.ACTION_FOLLOW_S / 0.25) + 4:
		cam.update(0.25, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action_subject_key(), "w:7", "nor does the clock")
	cam.notify("hit", Vector3(0.1, 0.1, 9), "", {"own": true, "label": "USS Example"})
	cam.update(0.1, Vector2.ZERO, ship, lookup)
	assert_eq(cam.action().get("kind", ""), "hit", "a hit on one of ours does")
	assert_true(cam.action()["own"])
	cam.set_mode(WorldCamera.TETHER)
	cam.set_mode(WorldCamera.ACTION)
	cam.notify("launch", Vector3(0, 0, 10), "w:8", {"pursue": true})
	cam.update(0.016, Vector2.ZERO, ship, func(_k: String) -> Dictionary: return {})
	assert_eq(cam.action().get("kind", ""), "lost", "a round that vanishes with nothing reported is held on as lost")
	assert_near(float(cam.action()["until"]) - cam._clock, WorldCamera.ACTION_IMPACT_HOLD_S, 0.01)


## Seen from an aircraft of ours, a hit far beyond the hooked ship's horizon may be watched.
func test_action_cuts_to_a_hit_120_nm_off_that_an_aircraft_of_ours_witnesses() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var jet := _unit("cw90_f14a", "BLUE", Vector2(118, 0))
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 6000.0
	var red := _unit("cw90_slava", "RED", Vector2(120, 0))
	var f := _live_view([ship, jet, red])
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	view.add_effect(red.position, "hit", false, -1.0, red)
	assert_eq(view.rig._queue.size(), 1, "the aircraft's lookout sees it")
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "hit", "it is cut to")
	assert_eq(view._origin_nm, red.position, "the view goes 120 nm to it")
	assert_true(view._scene.has_record("u:%d" % red.id), "the ship hit is drawn as the aircraft sees it")
	assert_true(view._scene.has_record("u:%d" % jet.id), "and so is the aircraft")
	assert_true(view._scene.camera.global_position.length() < 3000.0, "the eye is at the event, not 120 nm off")
	assert_eq(view._subject_label.text, "Weapon impact")
	_free_view(f)


func test_an_undetected_enemy_round_never_becomes_an_action_event() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var sim: Simulation = f["sim"]
	sim.weapon_manager = WeaponManager.new()
	sim.threat_manager = ThreatManager.new()
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	var w := Weapon.new()
	w.id = 42
	w.spec = DataDB.weapon("cw90_kh22")
	w.faction = "RED"
	w.position = Vector2(20, 0)
	w.heading_deg = 270.0
	w.time_alive_s = 0.5
	sim.weapon_manager.in_flight.append(w)
	sim.weapon_manager.revision += 1
	for i in 12:
		view._process(0.25)
	assert_true(view.rig._queue.is_empty() and view.rig.action().is_empty(), "an enemy round nobody of ours holds is never an Action event")
	assert_true(not view._scene.has_record("threat:1"), "nor drawn")
	view.set_camera_mode(WorldView.CAM_TETHER)
	for i in 4:
		view._process(0.25)
	assert_eq(view._subject_label.text, ship.callsign, "nor named in the tether's caption")
	view.set_camera_mode(WorldView.CAM_ACTION)
	sim.threat_manager.mark_detected("BLUE", w, SimClock.sim_time, ship)
	view._process(0.016)
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "inbound", "once the plot holds it, it is an inbound launch")
	assert_eq(view.rig.action_subject_key(), "threat:1", "followed while it is held")
	sim.threat_manager.forget(w)
	view._process(0.016)
	view._process(0.016)
	assert_true(not view._scene.has_record("threat:1"), "and gone from the view when the plot loses it")
	assert_eq(view.rig.action_subject_key(), "", "the camera stops following it")
	sim.weapon_manager.free()
	sim.threat_manager.free()
	_free_view(f)
	SimClock.paused = saved_paused


func test_tether_names_an_event_out_of_frame_and_stays_on_the_hooked_ship() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var red := _unit("cw90_slava", "RED", Vector2(100, 0))
	var f := _live_view([ship, red])
	var view: WorldView = f["view"]
	(f["map"] as TacticalMap).selected = [ship] as Array[Unit]
	var held := _hold(f["tm"], "T1003", red, Vector2(100.3, 0.0), Track.Classification.SURFACE)
	for i in 3:
		view._process(0.016)
	assert_eq(view.camera_mode(), WorldView.CAM_TETHER)
	assert_eq(view._subject_label.text, ship.callsign)
	view.add_effect(ship.position, "hit", true, -1.0, ship)
	view._process(0.016)
	assert_eq(view._subject_label.text, ship.callsign, "a hit on the ship in the frame needs no pointer")
	view.add_effect(red.position, "hit", false, -1.0, red)
	view._process(0.016)
	assert_eq(view._subject_label.text, "Weapon impact · Track 1003 · F12 to watch", "the caption points to the Action camera")
	assert_true(view.rig.action().is_empty(), "the camera does not cut")
	assert_eq(view._focus_key, "u:%d" % ship.id, "the hooked ship stays the subject")
	assert_eq(view._origin_nm, ship.position, "and the view stays round it")
	assert_true(view._scene.camera.global_position.length() < 2000.0, "with the eye on the tether")
	for i in int(WorldView.HINT_S / 0.25) + 2:
		view._process(0.25)
	assert_eq(view._subject_label.text, ship.callsign, "after about three seconds the caption names the ship again")
	view.add_effect(red.position, "destroyed", false, -1.0, red)
	view._process(0.016)
	assert_true(view._subject_label.text.begins_with("Target destroyed · Track 1003"))
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "destroyed", "pressing F12 then shows the event it named")
	assert_eq(view._origin_nm, held.position, "where the plot holds it")
	_free_view(f)


func test_action_never_cuts_to_the_kill_of_a_boat_nobody_holds() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var boat := _unit("cw90_victor3", "RED", Vector2(4, 0))
	boat.depth_m = 150.0
	var surface := _unit("cw90_slava", "RED", Vector2(0, 5))
	var f := _live_view([ship, boat, surface])
	var view: WorldView = f["view"]
	var map: TacticalMap = f["map"]
	map.selected = [ship] as Array[Unit]
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	var flashes := view._scene.effects._flashes.size()
	boat.alive = false
	view.add_effect(boat.position, "destroyed", false)
	view.add_effect(boat.position, "miss")
	assert_true(view.rig._queue.is_empty(), "no cut to a deep boat that is not on the plot, 4 nm from one of ours or not")
	assert_eq(view._scene.effects._flashes.size(), flashes, "and nothing drawn over it")
	view.add_effect(surface.position, "hit", false)
	assert_eq(view.rig._queue.size(), 1, "a hit on a ship in plain sight is cut to")
	_free_view(f)


## The chart keeps the same rule as the 3D view: a hit, miss or kill on another side's unit
## flashes only where the player could know of it.
func test_chart_flashes_only_what_the_player_could_know() -> void:
	var saved := Detection.environment
	Detection.environment = ENV
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO)
	var boat := _unit("cw90_victor3", "RED", Vector2(4, 0))
	boat.depth_m = 150.0
	var surface := _unit("cw90_slava", "RED", Vector2(0, 5))
	var far := _unit("cw90_slava", "RED", Vector2(60, 0))
	var m := _managers([ship, boat, surface, far])
	var map := TacticalMap.new()
	map.unit_manager = m["um"]
	map.track_manager = m["tm"]
	map.player_faction = "BLUE"
	boat.alive = false
	map.add_effect(boat.position, "destroyed", false, boat)
	map.add_effect(boat.position, "hit", false, boat)
	map.add_effect(boat.position, "miss", false, boat)
	assert_true(map._effects.is_empty(), "no flash for a deep boat nobody holds, 4 nm from one of ours or not")
	var t := _hold(m["tm"], "T1002", boat, Vector2(4.6, 0.3), Track.Classification.UNKNOWN, "subsurface")
	map.add_effect(boat.position, "destroyed", false, boat)
	assert_eq(map._effects.size(), 1, "a kill the plot holds is flashed")
	assert_eq(map._effects[-1]["pos"], t.position, "where the plot has it, not where it happened")
	map.add_effect(far.position, "destroyed", false, far)
	assert_eq(map._effects.size(), 1, "nothing for a ship over the horizon that is not on the plot")
	map.add_effect(surface.position, "hit", false, surface)
	assert_eq(map._effects[-1]["pos"], surface.position, "a hit on a ship in plain sight shows where it is")
	map.add_effect(ship.position, "hit", true, ship)
	assert_eq(map._effects[-1]["pos"], ship.position, "a hit on one of ours shows where it is")
	map.add_effect(Vector2(40, 40), "refused")
	assert_eq(map._effects[-1]["pos"], Vector2(40, 40), "a refused order marks the player's own point")
	map.free()
	_free_all(m)
	Detection.environment = saved


# --- Finishes -------------------------------------------------------------------------------

## Every material name the shipped models use has a finish in the 3D view; a new name would keep
## its flat authored colour there without anyone noticing.
func test_every_model_material_has_a_world_finish() -> void:
	var unknown := {}
	var models := 0
	for spec in DataDB.all_platforms() + DataDB.all_weapons():
		var path := "res://assets/models/%s.glb" % spec.id
		if not ResourceLoader.exists(path):
			continue
		var node := (load(path) as PackedScene).instantiate()
		models += 1
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				var material_name := m.resource_name if m != null else ""
				if not WorldMaterials.TABLE.has(material_name):
					unknown[material_name] = spec.id
		node.free()
	assert_true(models > 250, "the whole catalogue was looked at (%d models)" % models)
	assert_eq(unknown, {}, "material names with no finish, and a model that uses each")


func test_dressing_swaps_finishes_by_navy_and_a_tint_lifts_back_to_them() -> void:
	var burke := (load("res://assets/models/usn_ddg_burke_iii.glb") as PackedScene).instantiate()
	var slava := (load("res://assets/models/rfn_cg_slava.glb") as PackedScene).instantiate()
	WorldMaterials.dress(burke, "usn_ddg_burke_iii")
	WorldMaterials.dress(slava, "rfn_cg_slava")
	var paint_of := func(root: Node) -> ShaderMaterial:
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(i) as ShaderMaterial
				if m != null and m.resource_name == "naval_paint":
					return m
		return null
	var us: ShaderMaterial = paint_of.call(burke)
	var russian: ShaderMaterial = paint_of.call(slava)
	assert_true(us != null and russian != null, "hull paint is dressed on both")
	assert_true(us != russian, "each navy has its own paint")
	assert_eq(us.shader.resource_path, WorldMaterials.HULL_SHADER)
	assert_true(us == WorldMaterials.material_for("naval_paint", "USA"), "materials are shared, not one per instance")
	var mi: MeshInstance3D = burke.find_children("*", "MeshInstance3D", true, false)[0]
	var dressed := mi.get_surface_override_material(0)
	mi.set_surface_override_material(0, StandardMaterial3D.new())
	WorldMaterials.restore(mi)
	assert_eq(mi.get_surface_override_material(0), dressed, "lifting a tint restores the finish, not the flat import")
	burke.free()
	slava.free()


func test_transport_propellers_start_from_mission_time_only_on_sighted_or_friendly_airframes() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var counts := {"usn_transport_c2a": 2, "uscg_hc130j": 4}
	for id: String in counts:
		var aircraft := _unit(id, "BLUE", Vector2.ZERO)
		aircraft.flight_state = Unit.FlightState.AIRBORNE
		aircraft.altitude_m = 1000.0
		var entry := WorldPresentation.own_entry(aircraft)
		scene.reset()
		scene.sim_now = 0.0
		scene.lead_s = 0.125
		scene.update(0.016, [entry], entry.key)
		var model: Node3D = scene._records[entry.key].root
		var pivots: Array = model.get_meta("propellers", [])
		assert_eq(pivots.size(), counts[id], id + " has one shaft per engine")
		for pivot: Node3D in pivots:
			assert_near(pivot.rotation.x, 0.125 * WorldScene.PROPELLER_RAD_S, 1e-5)
			assert_true(pivot.basis.x.is_equal_approx(Vector3.RIGHT), "the shaft stays on its axis")
		scene.paused = true
		scene.update(3.0, [entry], entry.key)
		for pivot: Node3D in pivots:
			assert_near(pivot.rotation.x, 0.125 * WorldScene.PROPELLER_RAD_S, 1e-5, "paused wall time has no effect")
		scene.update(0.016, [], "")
		assert_true(not model.visible, "releasing a model hides the propellers with the airframe")
		scene.paused = false
		var track := Track.new()
		track.id = "T1000"
		track.domain = "air"
		track.classification = Track.Classification.CLASS_KNOWN
		track.known_class = aircraft.spec.short_name
		var estimate := WorldPresentation.plotted_entry(track)
		scene.update(0.016, [estimate], estimate.key)
		assert_eq(scene._records[estimate.key].root, model, "the class estimate reused the aircraft instance")
		for pivot: Node3D in pivots:
			assert_eq(pivot.rotation, Vector3.ZERO, "a class estimate shows parked blades")
			var blade := pivot.get_child(0) as MeshInstance3D
			assert_true(blade.get_active_material(0) != blade.get_meta("finish")[0], "the class-estimate tint reaches its blades")
		scene.reset()
		scene.update(0.016, [entry], entry.key)
		for pivot: Node3D in pivots:
			assert_near(pivot.rotation.x, 0.125 * WorldScene.PROPELLER_RAD_S, 1e-5, "reopening at the same mission time restores the phase")
			var blade := pivot.get_child(0) as MeshInstance3D
			assert_eq(blade.get_active_material(0), blade.get_meta("finish")[0], "reacquiring a sighted aircraft restores its blade paint")
		scene.update(0.016, [], "")
	scene.free()


func test_the_rotor_disc_sits_at_the_blades() -> void:
	var node := (load("res://assets/models/usn_helo_mh60r.glb") as PackedScene).instantiate()
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	var bounds := AABB()
	var first := true
	for mi: MeshInstance3D in meshes:
		var box := mi.get_aabb()
		var part: Node3D = mi
		while part != node:
			box = part.transform * box
			part = part.get_parent_node_3d()
		bounds = box if first else bounds.merge(box)
		first = false
	var plane := WorldModels.rotor_plane("usn_helo_mh60r", meshes, bounds)
	assert_true(plane.y > bounds.get_center().y, "the blades are above the cabin")
	assert_true(plane.y <= bounds.end.y + 1e-4, "and not above the model")
	assert_true(plane.w > bounds.size.x * 0.3 and plane.w < bounds.size.x * 0.55, "the disc spans the blades: radius %.2f of %.2f" % [plane.w, bounds.size.x])
	node.free()


func test_navigation_light_arcs_follow_the_rules_of_the_road() -> void:
	for arc: Vector4 in [WorldScene.LAMP_MASTHEAD, WorldScene.LAMP_PORT, WorldScene.LAMP_STARBOARD, WorldScene.LAMP_STERN]:
		assert_near(Vector3(arc.x, arc.y, arc.z).length(), 1.0, 1e-3, "an arc's centre is a direction")
	assert_near(rad_to_deg(acos(WorldScene.LAMP_MASTHEAD.w)) * 2.0, 225.0, 0.1, "masthead over 225 degrees")
	assert_near(rad_to_deg(acos(WorldScene.LAMP_PORT.w)) * 2.0, 112.5, 0.1, "each sidelight over 112.5 degrees")
	assert_near(rad_to_deg(acos(WorldScene.LAMP_STERN.w)) * 2.0, 135.0, 0.1, "stern light over 135 degrees")
	assert_true(WorldScene.LAMP_PORT.z < 0.0 and WorldScene.LAMP_STARBOARD.z > 0.0, "red to port (-Z), green to starboard (+Z)")


func test_no_world_shader_spends_the_instance_uniform_buffer() -> void:
	# Each instance that carries instance uniforms takes 16 of the 4096 slots WebGL allows the
	# buffer, so about 255 instances in all; a carrier group's meshes and lamps would run out of them.
	for file in DirAccess.get_files_at("res://scripts/ui"):
		if file.ends_with(".gdshader") or file.ends_with(".gdshaderinc"):
			var code := FileAccess.get_file_as_string("res://scripts/ui/" + file)
			var declares := false
			for line in code.split("\n"):
				if line.strip_edges().begins_with("instance uniform"):
					declares = true
			assert_true(not declares, "%s declares an instance uniform" % file)


func test_a_hull_wears_its_way_as_shared_variants_and_a_tint_lifts_back_to_it() -> void:
	assert_eq(WorldMaterials.way_for(0.0), 0, "stopped")
	assert_eq(WorldMaterials.way_for(4.9), 2, "about ten knots")
	assert_eq(WorldMaterials.way_for(30.0), WorldMaterials.WAY_BANDS.size() - 1, "flank speed and beyond")
	var aloft := WorldMaterials.material_for("naval_paint", "UK")
	assert_eq(float(aloft.get_shader_parameter("at_sea")), 0.0, "the default is aloft or ashore")
	var node := (load("res://assets/models/rn_ddg_type45.glb") as PackedScene).instantiate()
	WorldMaterials.dress(node, "rn_ddg_type45")
	var mi: MeshInstance3D = null
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if m.has_meta("finish"):
			mi = m
			break
	WorldMaterials.set_way(mi, 3)
	var dressed := mi.get_surface_override_material(0) as ShaderMaterial
	assert_eq(float(dressed.get_shader_parameter("at_sea")), 1.0)
	assert_near(float(dressed.get_shader_parameter("hull_speed")), WorldMaterials.WAY_BANDS[3], 1e-6)
	assert_true(dressed == WorldMaterials.material_for(dressed.resource_name, "UK", 3), "one variant per way, shared")
	var tint := StandardMaterial3D.new()
	mi.set_surface_override_material(0, tint)
	WorldMaterials.set_way(mi, 1, false)
	assert_eq(mi.get_surface_override_material(0), tint, "a tinted hull keeps its tint while its way changes")
	WorldMaterials.restore(mi)
	var lifted := mi.get_surface_override_material(0) as ShaderMaterial
	assert_near(float(lifted.get_shader_parameter("hull_speed")), WorldMaterials.WAY_BANDS[1], 1e-6, "and comes back at the way it has now")
	node.free()


func test_detached_after_an_action_pursuit_comes_back_to_the_hook() -> void:
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.ACTION)
	var ship := _frame(Vector3.ZERO, 0.0)
	var round := {"position": Vector3(0, 30, -2000), "length": 6.0, "heading": 0.0, "domain": "weapon"}
	var lookup := func(key: String) -> Dictionary: return round if key == "w:9" else {}
	cam.notify("launch", Vector3(0, 0, 10), "w:9", {"pursue": true})
	var far := Vector2(200, 100)
	cam.update(0.016, far, ship, lookup)
	assert_eq(cam.action_subject_key(), "w:9", "Action is out with the round, 200 nm off")
	cam.set_mode(WorldCamera.DETACHED)
	var shot := cam.update(0.016, Vector2.ZERO, ship, Callable())
	assert_true((shot["eye"] as Vector3).distance_to(shot["look"]) <= WorldCamera.TETHER_MAX_M, "the detached eye starts beside the hooked ship, not where the round was")


func test_a_pursued_round_takes_a_hit_drawn_at_an_uncertain_plot() -> void:
	var cam := WorldCamera.new()
	cam.set_mode(WorldCamera.ACTION)
	var ship := _frame(Vector3.ZERO, 0.0)
	var round := {"position": Vector3(0, 30, -2000), "length": 6.0, "heading": 0.0, "domain": "weapon"}
	var flying := func(key: String) -> Dictionary: return round if key == "w:3" else {}
	var gone := func(_key: String) -> Dictionary: return {}
	cam.notify("launch", Vector3(0, 0, 10), "w:3", {"pursue": true})
	cam.update(0.016, Vector2.ZERO, ship, flying)
	cam.notify("hit", Vector3(4.0, 0.0, 9), "", {"label": "Track 1004", "radius": 4.5})
	cam.update(0.016, Vector2.ZERO, ship, gone)
	assert_eq(cam.action().get("kind", ""), "hit", "a hit 4 nm off, drawn at a plot uncertain by 3 nm, is how the round ended")
	assert_eq(cam.action().get("label", ""), "Track 1004")
	cam.set_mode(WorldCamera.TETHER)
	cam.set_mode(WorldCamera.ACTION)
	cam.notify("launch", Vector3(0, 0, 10), "w:3", {"pursue": true})
	cam.update(0.016, Vector2.ZERO, ship, flying)
	cam.update(0.016, Vector2.ZERO, ship, gone)
	assert_eq(cam.action().get("kind", ""), "lost", "with nothing reported the round is held as lost")
	cam.notify("hit", Vector3(9.0, 0.0, 9), "", {"label": "Track 1005"})
	cam.update(WorldCamera.MIN_SHOT_S + 0.1, Vector2.ZERO, ship, gone)
	assert_eq(cam.action().get("kind", ""), "hit", "and a hit reported a moment later can still take over")


func test_saved_engagement_restores_the_observer_and_underlying_swapped_layout() -> void:
	var old_root := SaveGame.root_override
	SaveGame.root_override = "user://test-saved-camera-%d" % Time.get_ticks_usec()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.start_scenario("res://data/scenarios/training_missile_defence.json")
	main._on_briefing_start()
	SimClock.set_paused(true)
	var view := main._world_view
	main._swap_views()
	main._toggle_world_full()
	# The synchronous suite does not yield a frame for the parent containers' layout.
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(640, 360)
	view.set_orbit(127.0, 34.0, 0.65)
	view.set_camera_mode(WorldCamera.DETACHED)
	view.rig.zoom_by(0.5)
	view._process(0.016)
	var saved := view.capture_camera_view()
	var saved_fov := view._scene.camera.fov
	assert_true(saved.has("eye_chart"), "the detached observer has taken its station")
	assert_eq(main.save_engagement("camera", "manual", "Observer"), "")
	var path := SaveGame.slot_path("camera")
	main._toggle_world_full()
	main._swap_views()
	view.rig.reset_framing()
	view.set_camera_mode(WorldCamera.TETHER)
	view.set_orbit(240.0, 15.0, 2.0)
	assert_eq(main.load_engagement(path), "")
	view._process(0.016)
	assert_eq(view.capture_camera_view(), saved, "mode, orbit, zoom and fixed chart eye survive a real save")
	assert_near(view._scene.camera.fov, saved_fov, 0.001, "the detached lens returns with the saved observer")
	assert_eq(view._camera_select.selected, WorldCamera.DETACHED)
	assert_true(main._world_full and main._views_swapped and not main.map.visible, "full observer layout restored")
	main._toggle_world_full()
	assert_true(main._views_swapped and view.get_parent() == main._upper and main.map.visible, "Back returns to the swapped chart")

	# Earlier engagements carry no observer snapshot. Their established behaviour is to open
	# on the chart and keep the local session's camera preferences.
	var legacy := SaveGame.read(path)
	for key in ["camera", "world_full", "views_swapped"]:
		legacy.payload.presentation.erase(key)
	assert_eq(SaveGame.write(path, legacy.header, legacy.payload), "")
	view.set_camera_mode(WorldCamera.ACTION)
	view.set_orbit(221.0, 43.0, 0.9)
	assert_eq(main.load_engagement(path), "")
	assert_true(not main._world_full and not main._views_swapped and main.map.visible)
	assert_eq(view.camera_mode(), WorldCamera.ACTION)
	assert_eq(view.rig.orbit_az, 221.0)
	assert_eq(view.rig.zoom, 0.9)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(SaveGame.root_override)
	SaveGame.root_override = old_root
	main.free()


func test_fixed_flyby_station_requires_the_same_subject_in_the_restored_picture() -> void:
	var frame := {"position": Vector3.ZERO, "length": 90.0, "heading": 40.0, "domain": "surface"}
	var rig := WorldCamera.new()
	rig.set_mode(WorldCamera.FLYBY)
	rig.update(0.016, Vector2(40.0, 16.0), frame, Callable())
	var saved := rig.capture_view("u:17")
	assert_true(saved.has("eye_chart") and saved.has("station_range_m"))
	rig.reset()
	rig.restore_station(saved, "u:17")
	assert_eq(rig.capture_view("u:17"), saved, "the matching fly-by keeps its chart coordinates and starting distance")
	rig.reset()
	rig.restore_station(saved, "force")
	assert_true(not rig.capture_view("force").has("eye_chart"), "a fallback subject receives a fresh camera station")
	rig.update(0.016, Vector2(-60.0, 23.0), frame, Callable())
	assert_true(rig.capture_view("force").get("eye_chart") != saved.get("eye_chart"))


func test_dive_is_only_for_the_connected_boat_even_when_the_clock_stops() -> void:
	var boat := _unit("usn_ssn_virginia", "BLUE", Vector2(15, 0))
	boat.depth_m = 82.0
	boat.speed_kn = 10.0
	var f := _live_view([boat])
	var map: TacticalMap = f.map
	var view: WorldView = f.view
	var scene := view._scene
	var mask := scene.camera.cull_mask
	var near := scene.camera.near
	map.selected = [boat] as Array[Unit]
	view._process(0.016)
	var key := "u:%d" % boat.id
	assert_eq(scene.dive.key, key)
	assert_eq(scene.camera.cull_mask, WorldScene.DiveObserver.LAYER)
	assert_true(scene.camera.position.y < -1.0)
	assert_true(view._dive_button.visible)
	var first := scene.camera.transform
	view._process(0.25)
	assert_true(first.is_equal_approx(scene.camera.transform))
	# Same hook, reference and simulation time, but the desk lost the link.
	map.unit_manager.configure_submarine_comms("BLUE", true)
	boat.position = Vector2(40, 10)
	boat.depth_m = 202.0
	view._process(0.016)
	assert_eq(scene.dive.key, "")
	assert_eq(scene.camera.cull_mask, mask)
	assert_near(scene.camera.near, near)
	assert_true(scene.camera.environment == null and scene.camera.position.y > 0.0)
	assert_true(not view._dive_button.visible and not view._waterline.visible)
	assert_true(view._motion_label.text.begins_with("LAST REPORT"))
	assert_eq(view._origin_nm, Vector2(15, 0))
	assert_true(scene._records[key].entry.unit == null)
	assert_true(not scene._records[key].has("dive"))
	assert_near(scene._records[key].entry.height_m, -82.0)
	map.unit_manager.configure_submarine_comms("BLUE", false)
	view._process(0.016)
	assert_eq(view._origin_nm, boat.position)
	assert_eq(scene.dive.key, key)
	assert_near(scene._records[key].root.rotation.z, 0.0)
	view.reset_presentation()
	assert_eq(scene.camera.cull_mask, mask)
	assert_eq(scene.dive.key, "")
	_free_view(f)


func test_work_lights_follow_the_two_baked_lenses_and_clear_when_leaving_a_submersible() -> void:
	var alvin := _unit("us_hov_alvin", "BLUE", Vector2(10, 2))
	var mystic := _unit("cw90_mystic", "BLUE", Vector2(15, 8))
	var boat := _unit("cw90_dolphin", "BLUE", Vector2(21, 6))
	for u: Unit in [alvin, mystic, boat]:
		u.depth_m = 35.0
	var f := _live_view([alvin, mystic, boat])
	var map: TacticalMap = f.map
	var view: WorldView = f.view
	var dive := view._scene.dive
	var first: MeshInstance3D
	for u: Unit in [alvin, boat, mystic, alvin]:
		map.selected = [u] as Array[Unit]
		view._process(0.016)
		assert_eq(dive.key, "u:%d" % u.id)
		assert_eq(dive._lenses.size(), 2)
		if first == null:
			first = dive._lenses[0]
		assert_eq(dive._lenses[0], first, "only two lens sprites across the whole fleet")
		var axis: Vector3 = dive._water_material.get_shader_parameter("lamp_axis")
		if u == boat:
			assert_true(axis.is_zero_approx() and not first.visible)
			continue
		assert_near(axis.length(), 1.0, .0001)
		assert_true(axis.y < 0.0, "the lights rake downwards")
		var sockets: Array = dive.Art.DIVE_LAMPS[u.spec.id]
		for i in 2:
			var lens: MeshInstance3D = dive._lenses[i]
			assert_true(lens.visible and lens.layers == WorldScene.DiveObserver.LAYER)
			var offset: Vector3 = sockets[i]
			assert_true(lens.position.is_equal_approx(dive._hull.transform * offset))
			var point: Vector3 = dive._water_material.get_shader_parameter("lamp_left" if i == 0 else "lamp_right")
			assert_true(point.is_equal_approx(lens.position))
		var before := first.transform
		view._process(0.25)
		assert_true(first.transform.is_equal_approx(before), "no motion on a paused frame")
	# Move between reports and verify that the lights do not reveal the new position.
	map.unit_manager.configure_submarine_comms("BLUE", true)
	alvin.position = Vector2(10., 2.01)
	alvin.depth_m = 68.
	view._process(0.016)
	assert_eq(dive.key, "")
	assert_true(not first.visible)
	_free_view(f)


func test_named_observer_views_point_at_the_chosen_side_and_keep_wingtips_and_hulls_in_frame() -> void:
	var boat := _unit("usn_sub_ohio", "BLUE", Vector2.ZERO)
	boat.depth_m = 28.0
	boat.heading_deg = 62.0
	var plane := _unit("usaf_c17a", "BLUE", Vector2(55, 10))
	plane.heading_deg = 204.0
	plane.flight_state = Unit.FlightState.AIRBORNE
	plane.altitude_m = 700.0
	plane.speed_kn = 214.0
	var trawler := _unit("civ_fishing_trawler", "BLUE", Vector2(30, 10))
	trawler.heading_deg = 126.0
	var base := _unit("shore_air_station", "BLUE", Vector2(70, 10))
	# A ridge behind the runway raises the eye above the requested pitch.
	Terrain.load_from({"terrain": {"land": [{"id": "ridge", "elevation_m": 850.0,
		"points_nm": [[68, 6], [72, 6], [72, 9.0], [68, 9.0]]}]}})
	var f := _live_view([boat, plane, trawler, base])
	var view: WorldView = f.view
	var camera := view._scene.camera
	var menu := view._angles.get_popup()
	for aspect: float in [16.0 / 9.0, 3.5]:
		view.size = Vector2(768.0, 768.0 / aspect)
		for u: Unit in [boat, plane, base, trawler]:
			f.map.selected = [u] as Array[Unit]
			view._process(0.016)
			var subject := view._scene.focus_frame(view._focus_key, true)
			assert_eq(menu.get_item_text(ObserverAngles.ABOVE), "High view" if u == boat else "Overhead")
			assert_eq(menu.get_item_text(0), "Left side" if u == base else "Port side")
			var points: Array = subject.get("model_corners", subject.get("hull_outline", subject.get("airframe", [])))
			assert_true(not points.is_empty())
			for id in ObserverAngles.VIEWS.size():
				menu.id_pressed.emit(id)
				view._process(0.016)
				var context := "%s %s in a %.2f:1 pane" % [u.spec.id, menu.get_item_text(id), aspect]
				if u == boat:
					assert_true(camera.position.y < -1.0, context)
				if u == base and id == 3:
					var floor_m := view._scene.ground_at(camera.position)
					assert_true(floor_m > 100.0 and camera.position.y >= floor_m + 9.99, context + " clears the ridge")
				var ray := camera.global_basis.z
				ray.y = 0.0
				var expected := WorldPresentation.heading_vector(u.heading_deg + [270, 90, 0, 180, 180][id])
				assert_true(ray.normalized().dot(expected) > 0.999, context + " must follow the chosen direction")
				var margin := 1.0
				var width := 2.0 * tan(deg_to_rad(camera.fov * 0.5))
				var local := camera.global_transform.affine_inverse()
				for v: Vector3 in points:
					var pt: Vector3 = local * (subject.position + subject.attitude * v)
					margin = minf(margin, 0.5 - maxf(absf(pt.x), absf(pt.y) * aspect) / maxf(-width * pt.z, 0.01))
				assert_true(margin > 0.02, "%s margin %.3f" % [context, margin])
	Terrain.clear()
	_free_view(f)


func test_submerged_orbit_flattens_at_the_surface_and_seabed_without_reversing() -> void:
	const Dive := WorldScene.DiveObserver
	var boat := _unit("usn_sub_ohio", "BLUE", Vector2.ZERO)
	var f := _live_view([boat])
	var view: WorldView = f.view
	f.map.selected = [boat] as Array[Unit]
	Bathymetry.load_for({"environment": {"bottom_m": 96.0}})
	for depth: float in [6., 55., 91.]:
		boat.depth_m = depth
		view._process(0.016)
		var subject := view._scene.focus_frame(view._focus_key)
		assert_true(not subject.hull_outline.is_empty())
		for aspect: float in [16./9., 3.5]:
			var last := -INF
			for pitch in range(2, 86, 2):
				var shot := {"eye": subject.position + WorldCamera.orbit_offset(70., pitch, subject.length)}
				Dive.frame(shot, subject, Vector2.ZERO, aspect)
				assert_true(shot.eye.y <= -Dive.MIN_CLEARANCE and shot.eye.y >= Dive.MIN_CLEARANCE - 96.0)
				assert_true(shot.eye.distance_to(subject.position) > subject.length * 0.97)
				var ray: Vector3 = (shot.eye - shot.look).normalized()
				assert_true(ray.y >= last - 0.001, "tilting up must never pull the eye back down")
				last = maxf(last, ray.y)
	view.set_orbit(0., 9., 1.0)
	view._process(0.016)
	var at: Vector3 = view._scene.focus_frame(view._focus_key).position
	var home := view._scene.camera.position.distance_to(at)
	view.set_orbit(0., 9., 0.6)
	view._process(0.016)
	assert_true(view._scene.camera.position.distance_to(at) < home * 0.84, "deliberate close-up still works")
	Bathymetry.clear()
	_free_view(f)


func test_waterline_toggle_roundtrips_and_survives_close_orbits() -> void:
	var boat := _unit("usn_ssn_virginia", "BLUE", Vector2.ZERO)
	boat.depth_m = 8.0
	var f := _live_view([boat])
	var view: WorldView = f.view
	f.map.selected = [boat] as Array[Unit]
	view.set_orbit(90, 85, 0.3)
	view._process(0.016)
	var scene := view._scene
	var subject := scene.focus_frame(view._focus_key)
	assert_true(scene.camera.position.distance_to(subject.position) >= subject.length * 0.58)
	assert_true(scene.camera.position.y <= -WorldScene.DiveObserver.MIN_CLEARANCE)
	var underwater := view.capture_camera_view()
	view._dive_button.pressed.emit()
	view._process(0.016)
	assert_eq(scene.dive.key, "")
	var surface := view.capture_camera_view()
	view.restore_camera_view(underwater)
	view._process(0.016)
	assert_true(scene.dive.key != "")
	view.restore_camera_view(surface)
	view._process(0.016)
	assert_eq(scene.dive.key, "")
	assert_eq(view._dive_button.text, "Dive")
	_free_view(f)


func test_dive_attitude_levels_after_a_change_and_cuts_across_gaps() -> void:
	var rec := {}
	var dive := WorldScene.DiveObserver
	assert_eq(dive.attitude(rec, 0, 1, 10, Vector3.ONE), Vector3.ONE)
	dive.attitude(rec, 18, 20, 10, Vector3.ONE)
	var diving := dive.attitude(rec, 20, 21, 10, Vector3.ONE)
	assert_true(diving.y < -0.02 and diving.x == 0.0 and diving.z == 0.0)
	assert_eq(dive.attitude(rec, 20, 21, 10, Vector3.ONE), diving)
	assert_near(dive.attitude(rec, 20, 24, 10, Vector3.ONE).y, 0.0, 0.003)
	assert_true(dive.attitude(rec, 18, 25, 10, Vector3.ONE).y > 0.02)
	assert_eq(dive.attitude(rec, 102, 120, 10, Vector3.ONE), Vector3.ZERO)
	assert_eq(dive.attitude(rec, 30, 18, 10, Vector3.ONE), Vector3.ZERO)


func test_shipboard_eyes_are_authored_in_the_moving_model_frame() -> void:
	var posts := WorldView.DeckCamera.Art.POSTS
	assert_true(posts.size() >= 12)
	for id: String in posts:
		var ship := _unit(id, "BLUE", Vector2.ZERO)
		var f := _live_view([ship])
		var view: WorldView = f.view
		f.map.selected = [ship] as Array[Unit]
		ship.heading_deg = 115.0
		view._process(0.016)
		assert_true(view._board_button.visible, id)
		view._board_button.pressed.emit()
		view._process(0.016)
		var extra := 1 if WorldView.DeckCamera.Flight.available(id) else 0
		assert_eq(posts[id].size() + extra, view._posts.item_count)
		for i in posts[id].size():
			view._posts.item_selected.emit(i)
			view._process(0.016)
			assert_eq(view._deck.ship, ship)
			assert_eq(view._deck.post, i)
			assert_eq(view._board_button.text, "Orbit")
			assert_true(view._posts.visible and not view._camera_select.visible)
			var root: Node3D = view._scene._records[view._focus_key].root
			var eye := root.transform * (posts[id][i][0] as Vector3)
			var cam := view._scene.camera
			assert_true(cam.position.distance_to(eye) < 0.001, id + " " + str(i) + " stays on the hull")
			assert_true(cam.near < 0.5, "close handrails remain in view on " + id)
			assert_true(cam.basis.is_finite() and is_finite(view._deck.bearing))
		_free_view(f)


func test_shipboard_controls_round_trip_independently_of_orbit() -> void:
	var ship := _unit("usn_cvn_ford", "BLUE", Vector2.ZERO)
	var f := _live_view([ship])
	var view: WorldView = f.view
	f.map.selected = [ship] as Array[Unit]
	view.set_orbit(123.0, 14.0, 0.78)
	view._process(0.016)
	var orbit := view.capture_camera_view()
	view._board_button.pressed.emit()
	view._posts.item_selected.emit(2)
	view._process(0.016)
	_camera_press(view, MOUSE_BUTTON_LEFT)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(110.0, -30.0)
	drag.position = drag.relative
	view._gui_input(drag)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = drag.position
	view._gui_input(release)
	_camera_press(view, MOUSE_BUTTON_WHEEL_UP)
	view._process(0.016)
	assert_true(view._deck.lens < 1.0 and view._deck.pan.x > 0.0 and view._deck.pan.y > 0.0)
	var saved := view.capture_camera_view()
	var camera := view._scene.camera.transform
	_camera_press(view, MOUSE_BUTTON_MIDDLE)
	assert_eq(view._deck.post, 2)
	assert_eq(view._deck.pan, Vector2.ZERO)
	assert_eq(view._deck.lens, 1.0)
	view._board_button.pressed.emit()
	view._process(0.016)
	assert_true(view._camera_select.visible and not view._posts.visible)
	assert_eq(view._board_button.text, "On deck")
	assert_near(view._scene.camera.near, WorldScene.CAMERA_NEAR_M, 0.001)
	assert_eq(view.capture_camera_view(), orbit)
	view.restore_camera_view(saved)
	view._process(0.016)
	assert_true(camera.is_equal_approx(view._scene.camera.transform))
	assert_eq(view.capture_camera_view().aboard, saved.aboard)
	view.set_camera_mode(WorldView.CAM_FLYBY)
	view._process(0.016)
	assert_true(view._deck.ship == null and not view._board_button.visible)
	_free_view(f)


func test_shipboard_view_requires_the_same_own_live_ship_and_valid_post() -> void:
	var a := _unit("usn_lhd_wasp", "BLUE", Vector2.ZERO)
	var b := _unit("usn_lsd_harpers_ferry", "BLUE", Vector2(0.5, 0))
	var f := _live_view([a, b])
	var view: WorldView = f.view
	f.map.selected = [a] as Array[Unit]
	view._process(0.016)
	view._board_button.pressed.emit()
	view._process(0.016)
	var saved := view.capture_camera_view()
	for bad in [{"x": NAN}, {"lens": INF}, {"y": "left"}, {"post": 4}, {"id": "wrong"}]:
		var copy := saved.duplicate(true)
		copy.aboard.merge(bad, true)
		view.restore_camera_view(copy)
		assert_true(view._deck.ship == null)
	view.restore_camera_view(saved)
	assert_eq(view._deck.ship, a)
	var rec: Dictionary = view._scene._records[view._focus_key].duplicate()
	rec.entry = {"kind": "visual", "unit": a}
	assert_true(WorldView.DeckCamera.available(rec, view._focus) == null)
	f.map.selected = [b] as Array[Unit]
	view._process(0.016)
	assert_true(view._deck.ship == null)
	view.restore_camera_view(saved)
	assert_true(view._deck.ship == null)
	view._board_button.pressed.emit()
	view._process(0.016)
	assert_eq(view._deck.ship, b)
	b.alive = false
	view._process(0.016)
	assert_true(view._deck.ship == null)
	_free_view(f)


func test_bridge_pick_can_reach_another_ship_but_not_through_the_deck() -> void:
	var a := _unit("usn_ddg_burke_iii", "BLUE", Vector2.ZERO)
	var b := _unit("usn_lhd_wasp", "BLUE", Vector2(0, 0.21))
	var f := _live_view([a, b])
	var view: WorldView = f.view
	f.map.selected = [a] as Array[Unit]
	view._process(0.016)
	view._board_button.pressed.emit()
	view._process(0.016)
	var cam := view._scene.camera
	var there := cam.unproject_position(_model_centre(view, "u:%d" % b.id))
	assert_eq(view._pick_entry(there).get("unit"), b)
	view._deck.drag(0.0, 200.0)
	view._process(0.016)
	assert_eq(view._pick_entry(view.size / 2).get("unit"), a)
	_free_view(f)


func test_friendly_airfields_offer_three_ground_posts_and_restore_the_sight_line() -> void:
	const Field := preload("res://scripts/ui/world_airfield.gd")
	for id: String in [Field.MODERN, Field.PERIOD]:
		var base := _unit(id, "BLUE", Vector2.ZERO)
		var ship := _unit("usn_cvn_ford", "BLUE", Vector2(1, 1))
		var f := _live_view([base, ship])
		var view: WorldView = f.view
		f.map.selected = [base] as Array[Unit]
		base.heading_deg = 37.0
		view._process(0.016)
		assert_true(view._board_button.visible)
		assert_eq(view._board_button.text, "At base")
		var orbit := view.capture_camera_view()
		view._board_button.pressed.emit()
		for i in 3:
			view._posts.item_selected.emit(i)
			view._process(0.016)
			assert_eq(view._posts.get_item_text(i), Field.POSTS[i])
			assert_eq(view._deck.ship, base)
			var rec: Dictionary = view._scene._records[view._focus_key]
			var here: Vector3 = rec.root.transform * Field.anchor(id, i, rec.bounds)[0]
			assert_true(here.distance_to(view._scene.camera.position) < 0.01)
		view._deck.drag(-39.0, 30.0)
		view._deck.zoom_by(0.61)
		view._process(0.016)
		var camera := view._scene.camera.transform
		var saved := view.capture_camera_view()
		view._board_button.pressed.emit()
		view._process(0.016)
		assert_eq(view.capture_camera_view(), orbit)
		view.restore_camera_view(saved)
		view._process(0.016)
		assert_true(camera.is_equal_approx(view._scene.camera.transform))
		assert_eq(view.capture_camera_view().aboard, saved.aboard)
		f.map.selected = [ship] as Array[Unit]
		view._process(0.016)
		assert_true(view._deck.ship == null and not view._posts.visible)
		assert_eq(view._board_button.text, "On deck")
		view._board_button.pressed.emit()
		view._process(0.016)
		assert_eq(view._posts.get_item_text(0), "Bridge")
		_free_view(f)


func test_watch_aircraft_keeps_the_ship_selected_and_remembers_its_lens() -> void:
	for id: String in ["usn_cvn_ford", "usn_lhd_wasp", "usn_ddg_burke_iii", "shore_air_station"]:
		var host := _unit(id, "BLUE", Vector2.ZERO)
		var type := "usn_transport_c2a" if id == "usn_cvn_ford" else "usn_helo_mh60s"
		var a := _unit(type, "BLUE", Vector2.ZERO, "Harbour 01")
		var other := _unit("civ_merchant_bulk", "BLUE", Vector2(.3, 0.))
		a.flight_state = Unit.FlightState.STOWED
		a.home = host
		host.embarked.append(a)
		var f := _live_view([host, a, other])
		f.map.selected = [host] as Array[Unit]
		var view: WorldView = f.view
		view._process(.01)
		var orbit := view.capture_camera_view()
		view._board_button.pressed.emit()
		view._process(.01)
		assert_eq(view._posts.get_item_text(3), "Aircraft")
		view._posts.item_selected.emit(3)
		view._process(.01)
		var cam := view._scene.camera
		var deck := view._scene._flight_deck
		var parked: Node3D = deck.parked[a].node
		var dist := cam.position.distance_to(parked.global_position)
		assert_true(dist > 10.0 and dist < 80.0, id + " close view")
		assert_true(view._motion_label.text.contains("Harbour 01"))
		assert_true(cam.position.y > parked.global_position.y)
		assert_eq(f.map.selected, [host])
		_camera_press(view, MOUSE_BUTTON_WHEEL_UP)
		view._deck.drag(17., -4.)
		view._process(.01)
		assert_true(cam.fov < WorldCamera.FOV_DEG)
		var saved := view.capture_camera_view()
		var pose := cam.transform
		view._board_button.pressed.emit()
		view._process(.01)
		assert_eq(view.capture_camera_view(), orbit)
		view.restore_camera_view(saved)
		view._process(.01)
		assert_eq(view._deck.post, 3)
		assert_true(cam.transform.is_equal_approx(pose))
		a.flight_state = Unit.FlightState.LAUNCHING
		a.state_timer_s = 3.0
		view._process(.01)
		assert_true(view._motion_label.text.begins_with("Departure"))
		f.map.selected = [other] as Array[Unit]
		view._process(.01)
		assert_true(view._deck.ship == null)
		view._board_button.pressed.emit()
		view._process(.01)
		assert_eq(view._posts.item_count, 3)
		var invalid := view.capture_camera_view()
		invalid.aboard.post = 3
		view.restore_camera_view(invalid)
		view._process(.01)
		assert_true(view._deck.ship == null, "no aircraft view on a freighter")
		host.embarked.clear()
		a.home = null
		_free_view(f)


func _still(view: WorldView) -> void:
	for i in 20:
		view._process(0.2)
	assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED, "an unmoving paused picture keeps the last texture")
	assert_true(view.is_processing(), "controls and label updates continue")


func _fresh(view: WorldView) -> void:
	view._process(0.2)
	assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "a change requests a fresh frame")
	_still(view)


func test_the_paused_picture_updates_on_each_input_and_rests_between_changes() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var ship := _unit("usn_cvn_ford", "BLUE", Vector2.ZERO)
	var base := _unit("shore_air_station", "BLUE", Vector2(3, 1))
	var f := _live_view([ship, base])
	f.map.selected = [ship] as Array[Unit]
	var view: WorldView = f.view
	view.set_quality(ObserverQuality.FULL, false)
	_fresh(view)
	view._board_button.pressed.emit()
	_fresh(view)
	view._posts.item_selected.emit(3)
	_fresh(view)
	view._deck.drag(50., -30.)
	_fresh(view)
	view._deck.zoom_by(0.6)
	_fresh(view)
	view._board_button.pressed.emit()
	_fresh(view)
	view.sun_offset_s += 3600.0
	_fresh(view)
	view.set_quality(ObserverQuality.PERFORMANCE, false)
	_fresh(view)
	f.map.selected = [base] as Array[Unit]
	_fresh(view)
	var stamp := SimClock.sim_time
	SimClock.sim_time += .25
	_fresh(view)
	SimClock.sim_time = stamp
	_fresh(view)
	view.set_suspended(true)
	view.set_suspended(false)
	_fresh(view)
	SimClock.paused = false
	for i in 4:
		view._process(.01)
		assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS)
	SimClock.paused = saved_paused
	_free_view(f)


func test_relighting_a_paused_picture_or_switching_the_dive_layer_draws_a_new_frame() -> void:
	var saved_paused := SimClock.paused
	SimClock.paused = true
	var boat := _unit("usn_ssn_virginia", "BLUE", Vector2(15, 0))
	boat.depth_m = 82.0
	var f := _live_view([boat])
	f.map.selected = [boat] as Array[Unit]
	var view: WorldView = f.view
	_fresh(view)
	assert_eq(view._scene.dive.key, "u:%d" % boat.id)
	view._dive_button.pressed.emit()
	_fresh(view)
	assert_true(view._scene.dive.key.is_empty())
	Detection.environment = {"rain_intensity": .72, "cloud_cover": .98, "wind_kn": 15.}
	_fresh(view)
	view.size = Vector2(805, 540)
	_fresh(view)
	view._dive_button.pressed.emit()
	_fresh(view)
	assert_eq(view._scene.dive.key, "u:%d" % boat.id)
	Detection.environment = {}
	SimClock.paused = saved_paused
	_free_view(f)
