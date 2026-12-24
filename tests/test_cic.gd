extends TestCase

func _unit(id: String, side := "BLUE") -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(id)
	u.faction = side
	u.health = u.spec.health
	for wid in u.spec.weapon_loadout:
		u.weapons.append(DataDB.weapon(wid))
		u.magazines[wid] = u.spec.weapon_loadout[wid]
	return u

func _air_track(x: float) -> Track:
	var t := Track.new()
	t.owner_faction = "BLUE"
	t.domain = "air"
	t.altitude_m = 1000
	t.identity = "HOSTILE"
	t.position = Vector2(x, 10)
	return t

func test_disconnected_unit_has_independent_track_history() -> void:
	var ship := _unit("usn_ddg_burke_iii")
	var boat := _unit("rn_ssn_astute")
	boat.depth_m = 120
	var enemy := _unit("rfn_ffg_admiral_gorshkov", "RED")
	var tm := TrackManager.new()
	tm.observe_contact("BLUE", SensorContact.make(enemy, Vector2(5, 5), 1, 1, 1, 7, "sonar", boat), 1, 1)
	assert_eq(tm.get_tracks("BLUE").size(), 0, "local detection is not published")
	var local: Track = tm.tracks_for(boat)[0]
	tm.observe_contact("BLUE", SensorContact.make(enemy, Vector2(80, 80), 1, 1, 1, 90, "radar", ship), 2, 1)
	assert_eq(tm.tracks_for(ship).size(), 1)
	assert_true(local != tm.tracks_for(ship)[0], "separate data objects")
	assert_near(local.position.x, 5, 0.01, "remote radar cannot refine a disconnected boat's track")
	assert_true(not (tm.tracks_for(ship)[0] as Track).visible_to(boat), "deep boat cannot use shared targeting")
	boat.depth_m = 0
	tm.observe_contact("BLUE", SensorContact.make(enemy, Vector2(6, 6), 1, 1, 1, 8, "sonar", boat), 3, 1)
	assert_eq(tm.tracks_for(boat), tm.get_tracks("BLUE"), "reconnection switches to network picture")
	tm.clear()
	assert_eq(tm._local_keys.size(), 0, "restart discards observer state")
	tm.free()

func test_off_link_shooter_cannot_fire_using_shared_track() -> void:
	var boat := _unit("rn_ssn_astute")
	boat.depth_m = 100
	var t := _air_track(5)
	t.domain = "subsurface"
	assert_eq(Combat.check_engagement(boat, DataDB.weapon("spearfish"), t).reason, "TRACK NOT HELD / OFF LINK")
	t.networked = false
	t.contributors[boat] = 1.0
	assert_true(Combat.check_engagement(boat, DataDB.weapon("spearfish"), t).ok, "local torpedo solution still works")

func test_private_weapon_detection_does_not_enable_remote_defence() -> void:
	var observer := _unit("usn_ddg_burke_iii")
	observer.spec = observer.spec.duplicate()
	observer.spec.has_datalink = false
	var consort := _unit("usn_ddg_burke_iii")
	var w := Weapon.new()
	w.id = 1
	w.spec = DataDB.weapon("kalibr_asm")
	w.faction = "RED"
	var tm := ThreatManager.new()
	tm.mark_detected("BLUE", w, 1, observer)
	assert_true(tm.visible_to(observer, w), "finder can defend locally")
	assert_true(not tm.visible_to(consort, w), "private radar cannot cue another ship")
	observer.spec.has_datalink = true
	assert_true(tm.visible_to(consort, w), "linked report is usable")
	tm.begin_cycle()
	assert_true(not tm.visible_to(consort, w), "fresh detection required each cycle")
	tm.free()

func test_manual_sam_salvo_reserves_shared_channel_budget() -> void:
	var ship := _unit("usn_ddg_burke_iii")
	ship.spec = ship.spec.duplicate()
	ship.spec.fire_control_channels = 1
	var wm := WeaponManager.new()
	var t1 := _air_track(20)
	var t2 := _air_track(25)
	var sm2 := DataDB.weapon("sm2_family")
	assert_true(wm.launch(ship, sm2, t1, 2, 0), "first SAM salvo launches")
	assert_eq(wm.channel_targets(ship).size(), 1, "two rounds at one track use one channel")
	var before := ship.magazine_count(sm2.id)
	assert_true(not wm.launch(ship, sm2, t2, 1, 0), "second target refused when saturated")
	assert_eq(ship.magazine_count(sm2.id), before, "rejected shot does not spend ammunition")
	wm.in_flight.clear()
	assert_eq(wm.channel_targets(ship).size(), 1, "queued second salvo round keeps reservation")
	wm.clear()
	assert_true(wm.channel_available(ship, t2), "channel released after engagement clears")
	wm.free()

func test_sam_and_point_defence_channels_are_distinct() -> void:
	var ship := _unit("usn_ddg_burke_iii")
	ship.spec = ship.spec.duplicate()
	ship.spec.fire_control_channels = 1
	var wm := WeaponManager.new()
	assert_true(wm.launch(ship, DataDB.weapon("sm2_family"), _air_track(20), 1, 0))
	var threat := Weapon.new()
	threat.spec = DataDB.weapon("kalibr_asm")
	threat.faction = "RED"
	threat.position = Vector2(1,0)
	assert_eq(wm.launch_interceptor(ship, DataDB.weapon("essm_family"), threat, 1, 0), 0, "manual SAM shot blocks new guided target")
	assert_true(wm.launch_interceptor(ship, DataDB.weapon("phalanx_ciws"), threat, 1, 0) > 0, "CIWS is self-contained")
	assert_eq(wm.channel_targets(ship).size(), 1, "CIWS does not consume guidance")
	wm.free()

func test_exoatmospheric_interceptor_requires_high_target() -> void:
	var w := Weapon.new()
	w.spec = DataDB.weapon("kinzhal_family").duplicate()
	var sm3 := DataDB.weapon("sm3_family")
	assert_true(not AirDefence._can_intercept(sm3, w), "40 km aero-ballistic profile is below SM-3 gate")
	w.spec.altitude_m = 150000
	assert_true(AirDefence._can_intercept(sm3, w), "synthetic exo target satisfies gate")
	assert_true(not AirDefence._can_intercept(DataDB.weapon("sm6_family"), w), "terminal interceptor is not exoatmospheric")

func test_neutral_identity_and_tight_roe_are_enforced() -> void:
	var ship := _unit("usn_ddg_burke_iii")
	var t := _air_track(10)
	t.identity = "NEUTRAL"
	assert_eq(Combat.check_engagement(ship, DataDB.weapon("sm2_family"), t).reason, "PROTECTED IDENTITY")
	t.identity = "UNKNOWN"
	ship.roe = Unit.Roe.TIGHT
	assert_true(not Combat.check_engagement(ship, DataDB.weapon("sm2_family"), t).ok)
	t.identity = "HOSTILE"
	assert_true(Combat.check_engagement(ship, DataDB.weapon("sm2_family"), t).ok)

func test_flight_deck_compatibility() -> void:
	var qe := DataDB.platform("rn_cvf_queen_elizabeth")
	var ford := DataDB.platform("usn_cvn_ford")
	var frigate := DataDB.platform("rn_ffg_type26")
	assert_true(qe.can_operate(DataDB.platform("rn_fighter_f35b")))
	assert_true(not qe.can_operate(DataDB.platform("usn_fighter_f35c")), "no catapult on STOVL deck")
	assert_true(not qe.can_operate(DataDB.platform("usn_aew_e2d")))
	assert_true(ford.can_operate(DataDB.platform("usn_aew_e2d")))
	assert_true(not ford.can_operate(DataDB.platform("usn_mpa_p8a")), "P-8 needs runway")
	assert_true(frigate.can_operate(DataDB.platform("rn_helo_merlin_hm2")))
	assert_true(not frigate.can_operate(DataDB.platform("fra_fighter_rafale_m")))

func test_a_big_deck_works_several_spots_and_a_small_one_does_not() -> void:
	# A carrier is not a frigate with a bigger hangar. It gets a section off together; a ship with
	# one spot gets one airframe off and then has to wait.
	var cvn := _unit("usn_cvn_ford")
	var wing: Array[Unit] = []
	for i in 6:
		var f := _unit("usn_fighter_fa18e")
		f.callsign = "Raven %d" % (i + 1)
		f.home = cvn
		wing.append(f)
	cvn.embarked.assign(wing)
	var am := AviationManager.new()
	var section := am.launch_flight(cvn, 6)
	assert_eq(section.size(), cvn.spec.launch_capacity(), "as many as there are catapults, at once")
	assert_true(section.size() > 1, "and that is more than one")

	var ddg := _unit("usn_ddg_arleigh_burke_iia")
	var h1 := _unit("usn_helo_mh60r")
	var h2 := _unit("usn_helo_mh60r")
	h1.callsign = "Warhawk 610"
	h2.callsign = "Warhawk 611"
	h1.home = ddg
	h2.home = ddg
	ddg.embarked.assign([h1, h2])
	assert_eq(am.launch_flight(ddg, 2).size(), 1, "one spot means one airframe at a time")
	am.free()
	for a in wing:
		a.home = null
	cvn.embarked.clear()
	h1.home = null
	h2.home = null
	ddg.embarked.clear()


func test_a_deck_taking_an_aircraft_aboard_cannot_launch_and_rejects_wrong_airframes() -> void:
	var parent := _unit("rn_cvf_queen_elizabeth")
	var a := _unit("rn_fighter_f35b")
	var b := _unit("rn_fighter_f35b")
	a.callsign = "First"
	b.callsign = "Second"
	a.home = parent
	b.home = parent
	parent.embarked.assign([a, b])
	var am := AviationManager.new()
	a.flight_state = Unit.FlightState.RECOVERING
	assert_true(am.launch(parent, "Second") == null, "the same run of deck cannot do both")
	a.flight_state = Unit.FlightState.AIRBORNE
	b.spec = DataDB.platform("usn_fighter_f35c")
	assert_true(am.launch(parent, "Second") == null, "a CATOBAR jet cannot use a ski jump")
	am.free()
	a.home = null
	b.home = null
	parent.embarked.clear()


func test_an_airframe_that_lands_is_not_immediately_a_sortie_again() -> void:
	var cvn := _unit("usn_cvn_ford")
	var jet := _unit("usn_fighter_fa18e")
	cvn.embarked.assign([jet])
	jet.flight_state = Unit.FlightState.TURNAROUND
	assert_true(cvn.stowed_aircraft().is_empty(), "being turned round is not being ready")
	assert_eq(cvn.turnaround_aircraft().size(), 1)
	assert_true(cvn.spec.turnaround_time_s() > 0.0, "a big deck takes real time to turn a jet")

## The .tres files under a data directory, subdirectories included.
func _resource_files(dir: String) -> int:
	var count := 0
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".tres"):
			count += 1
	for sub in DirAccess.get_directories_at(dir):
		count += _resource_files(dir.path_join(sub))
	return count


func test_all_catalogue_resources_resolve_and_cells_fit() -> void:
	# One entry per file: a file that fails to load, or two that share an id, would come up short.
	var platform_files := _resource_files("res://data/platforms")
	var weapon_files := _resource_files("res://data/weapons")
	assert_true(platform_files > 100 and weapon_files > 100, "the catalogue directories were read")
	assert_eq(DataDB.all_platforms().size(), platform_files, "all shipped platform entries are registered")
	assert_eq(DataDB.all_weapons().size(), weapon_files, "all shipped weapon entries are registered")
	for p: PlatformSpec in DataDB.all_platforms():
		for sid in p.sensor_ids:
			assert_true(DataDB.sensor(sid) != null, p.id + " sensor " + sid)
		for wid in p.weapon_loadout:
			assert_true(DataDB.weapon(wid) != null, p.id + " weapon " + wid)
		if p.vls_cells > 0:
			assert_true(p.occupied_vls_cells() <= p.vls_cells, p.id + " magazine fits physical cells")
	assert_eq(DataDB.weapon("essm_family").vls_pack, 4, "ESSM is quad-packed")
	assert_true(DataDB.platform("usn_fighter_fa18e").sensor_ids.has("an_alr_67"))
	assert_true(not DataDB.platform("usn_fighter_fa18e").sensor_ids.has("an_alq_240"))
	assert_eq(DataDB.platform("usn_uav_mq4c").weapon_loadout.size(), 0)
	# An unmanned tanker exists to give fuel away, and carries no weapons to do it with.
	var mq25 := DataDB.platform("usn_uav_mq25")
	assert_true(mq25.tanker_offload_s > 0.0, "the tanker has give")
	assert_eq(mq25.weapon_loadout.size(), 0, "and nothing to shoot with")
	assert_true(DataDB.platform("usn_fighter_fa18e").can_refuel, "and the fighters can take it")


func test_support_aircraft_have_their_own_basing_requirements() -> void:
	var transport := DataDB.platform("usn_transport_c2a")
	var search_aircraft := DataDB.platform("uscg_hc130j")
	var landing_ship := DataDB.platform("usn_lpd_san_antonio")
	var hospital := DataDB.platform("usns_ah_mercy")
	for spec: PlatformSpec in [transport, search_aircraft, landing_ship, hospital]:
		assert_true(spec != null, "all four support platforms are available")
		if spec == null:
			return
	var carrier := DataDB.platform("usn_cvn_nimitz")
	var airfield := DataDB.platform("shore_air_station")
	var helicopter := DataDB.platform("usn_helo_mh60r")
	assert_true(carrier.can_operate(transport), "the C-2A can use a carrier deck")
	assert_true(airfield.can_operate(search_aircraft), "the HC-130J can use a shore runway")
	assert_true(not carrier.can_operate(search_aircraft), "the HC-130J cannot use a carrier deck")
	assert_true(not landing_ship.can_operate(transport), "the C-2A needs a compatible fixed-wing deck")
	assert_true(landing_ship.can_operate(helicopter) and hospital.can_operate(helicopter), "both surface support ships can receive helicopters")
	assert_true(hospital.weapon_loadout.is_empty(), "the hospital ship has no fitted weapons")
	var scenario := ScenarioLoader.load_file("res://data/scenarios/northern_passage.json")
	for faction in ["BLUE", "RED"]:
		assert_eq(scenario.recognition_affiliations[faction].get(hospital.id), "NEUTRAL", "both sides recognize the hospital ship as a relief vessel")

func test_every_carrier_aircraft_declares_the_deck_it_needs() -> void:
	# A carrier aircraft that forgets to declare itself quietly becomes a land-based one and
	# nothing fails until a scenario refuses to launch it, so the catalogue is checked directly:
	# anything a carrier in the catalogue is meant to fly must be operable from one.
	var decks: Array[PlatformSpec] = []
	for p: PlatformSpec in DataDB.all_platforms():
		if p.flight_facility() in ["catobar", "stovl"]:
			decks.append(p)
	assert_true(decks.size() >= 2, "the catalogue has carriers")
	for deck: PlatformSpec in decks:
		var operable := 0
		for pid in deck.default_air_wing:
			var air := DataDB.platform(str(pid))
			assert_true(air != null, deck.id + " air wing entry " + str(pid) + " exists")
			if air != null:
				assert_true(deck.can_operate(air), "%s can operate %s" % [deck.id, air.id])
				operable += 1
		assert_true(operable > 0, deck.id + " sails with an air wing")
	# And a helicopter deck is not a carrier: a fixed-wing jet must not fit on a frigate.
	var frigate := DataDB.platform("rnon_ffg_fridtjof_nansen")
	assert_true(not frigate.can_operate(DataDB.platform("usn_fighter_fa18e")), "no jets off a frigate")
	assert_true(frigate.can_operate(DataDB.platform("nato_helo_nh90_nfh")), "but its own helicopter fits")
	assert_true(frigate.can_operate(DataDB.platform("usn_uav_mq8c")), "and a rotary drone does too")


func test_every_shipped_aircraft_has_compatible_home_and_capacity() -> void:
	for entry: Dictionary in ScenarioIndex.list_all():
		if entry.custom:
			continue
		var um := UnitManager.new()
		var sc := ScenarioLoader.load_file(entry.path)
		Terrain.load_from(sc)
		ScenarioLoader.populate(um, sc)
		for u in um.units:
			if u.is_aircraft():
				# An aircraft need not have a deck on the chart: a raid flown from a field four
				# hundred miles inland is a real thing a 200-mile plot has to be able to show.
				# What it must never have is a home it cannot actually use.
				if u.home != null:
					assert_true(u.home.spec.can_operate(u.spec), entry.name + " / " + u.callsign + " usable home")
					assert_true(u.home.embarked.size() <= u.home.spec.aircraft_capacity, entry.name + " / " + u.callsign + " within capacity")
				else:
					assert_true(u.flight_state == Unit.FlightState.STOWED or u.airborne(),
						entry.name + " / " + u.callsign + " off-map based")
			elif u.spec.domain == "surface":
				assert_true(not Terrain.is_land(u.position), u.callsign + " afloat")
		um.free()
	Terrain.clear()


func test_weapon_trails_do_not_reveal_unobserved_history() -> void:
	var observer := _unit("usn_ddg_burke_iii")
	observer.spec = observer.spec.duplicate()
	observer.spec.has_datalink = false
	var other := _unit("usn_ddg_burke_iii")
	var map := TacticalMap.new()
	var tm := ThreatManager.new()
	var wm := WeaponManager.new()
	var w := Weapon.new()
	w.id = 12
	w.spec = DataDB.weapon("kalibr_asm")
	w.faction = "RED"
	wm.in_flight.append(w)
	map.weapon_manager = wm
	map.threat_manager = tm
	map.selected = [observer]
	map._record_weapon_trails()
	assert_true(map._weapon_trails.is_empty(), "undetected weapon history is not recorded")
	w.position = Vector2(12, 8)
	tm.mark_detected("BLUE", w, 1, observer)
	map._record_weapon_trails()
	assert_eq(map._weapon_trails["#1"].size(), 1, "first detection has one observed point")
	assert_eq(map._weapon_trails["#1"][0], w.position, "no pre-detection launch position appears")
	map.selected = [other]
	map._record_weapon_trails()
	# Spec change (observed information): the trail went with the console. The unlinked ship still
	# talks to the commander, so his chart shows her report whatever is hooked, as the banner does.
	assert_true(map._weapon_trails.has("#1"), "a round the commander has been told of is on every console")
	map.selected = [observer]
	map._record_weapon_trails()
	tm.begin_cycle()
	map._record_weapon_trails()
	# Spec change (observed information): the trail used to vanish the second a round was not seen,
	# which also said the moment one died unseen. It now stops growing and goes with its report.
	w.position = Vector2(12, 6)
	SimClock.sim_time += 1.0
	map._record_weapon_trails()
	assert_eq(map._weapon_trails["#1"].size(), 1, "a round nobody sees leaves no new mark")
	tm.begin_cycle(1.0 + ThreatReport.LOST_S["missile"] + 1.0)
	map._record_weapon_trails()
	assert_true(map._weapon_trails.is_empty(), "a dropped report takes its trail with it")
	map.free()
	tm.free()
	wm.free()


func test_sparse_local_reports_keep_fleet_priority_and_follow_communications() -> void:
	var tm := TrackManager.new()
	var um := UnitManager.new()
	var ship := _unit("usn_ddg_burke_iii")
	var first := _unit("rn_ssn_astute")
	var second := _unit("rn_ssn_astute")
	var other := _unit("rfn_ffg_admiral_gorshkov", "RED")
	first.depth_m = 100.0
	second.depth_m = 100.0
	for u: Unit in [ship, first, second, other]:
		um.add_unit(u)
	for i in 24:
		um.add_unit(_unit("usn_ddg_burke_iii"))
	var report := tm.report_intel("BLUE", other, Vector2.ZERO, 2.0, 0.0, "Brief")
	# Second boat reports first. Priority for the same track is fleet
	# order, even when our compact list was built in the other order.
	for source: Unit in [second, first]:
		tm.observe_contact("BLUE", SensorContact.make(other, Vector2(source.id, 0), 1, 1, 1, 7, "sonar", source), 1, 1)
	var a := tm.find_for(first, other)
	var b := tm.find_for(second, other)
	assert_true(a != null and b != null and a != b)
	assert_eq(tm.local_candidates(um.units), [first, second])
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [a])
	assert_eq(tm.get_tracks("BLUE"), [report], "the actual shared plot was not edited")
	first.comms_enabled = true
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [b])
	second.alive = false
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [report], "no report from a silent or lost boat")
	second.alive = true
	first.comms_enabled = false
	um.units.reverse()
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [b], "honour an explicitly reordered fleet")
	um.units.erase(second)
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [a], "the detached boat no longer reports")
	tm.observe_contact("BLUE", SensorContact.make(other, Vector2(6, 7), 1, 1, 1, 7, "radar", ship), 2, 1)
	var shared := tm.find_track("BLUE", other)
	assert_true(shared != null and not shared.reported)
	assert_eq(CommanderPicture.tracks(tm, um, "BLUE"), [shared])
	tm.clear()
	tm.free()
	um.clear()
	um.free()


func test_lookup_accepts_a_partly_indexed_plot_and_tracks_its_expiry() -> void:
	var tm := TrackManager.new()
	var left := _unit("rfn_ffg_admiral_gorshkov", "RED")
	var right := _unit("rfn_ffg_admiral_gorshkov", "RED")
	left.id = 51
	right.id = 52
	tm.observe("BLUE", left, Vector2.ZERO, 1, 1, 1, 1, 5)
	assert_eq(tm.find_track("BLUE", right), null)
	var extra := Track.new()
	extra.truth = right
	extra.owner_faction = "BLUE"
	extra.id = "T5002"
	tm.get_tracks("BLUE").append(extra)
	assert_eq(tm.find_track("BLUE", right), extra, "a hand-built entry still joins the lookup")
	extra.confirmed_destroyed = true
	tm.tick(2.0, 1.0)
	assert_eq(tm.find_track("BLUE", right), null)
	assert_true(tm.find_track("BLUE", left) != null)
	tm.clear()
	tm.free()
