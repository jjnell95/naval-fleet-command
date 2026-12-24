extends TestCase
## Battle damage assessment from evidence: a hit or a loss does something to the ship, and only what a
## unit of ours saw, heard or measured does anything to the plot, the radio, the attack or the crew.

const HARPOON := "rgm_84_harpoon"
const BURKE := "usn_ddg_arleigh_burke_iia"
const FRIGATE := "rfn_ffg_admiral_gorshkov"

var _sim: Simulation
var _events: Array = []


func _open_sim() -> void:
	SimClock.reset(0)
	SimClock.set_paused(true)
	_sim = Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_sim)
	_sim.ai_enabled = false
	_sim.weapon_manager.rng.seed = 7
	_sim.sensor_manager.rng.seed = 7
	Damage.rng.seed = 7
	_events = []
	_sim.track_manager.assessment_changed.connect(func(faction: String, t: Track, e: Dictionary) -> void: _events.append([faction, t, e]))


func _close_sim() -> void:
	_sim.weapon_manager.clear()
	_sim.group_attack_manager.clear()
	_sim.unit_manager.clear()
	_sim.free()
	_sim = null
	SimClock.reset(0)


## A ship, silent and holding her fire unless the test says otherwise.
func _ship(platform: String, callsign: String, pos: Vector2, faction := "BLUE") -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(platform)
	u.faction = faction
	u.callsign = callsign
	u.health = u.spec.health
	u.position = pos
	u.roe = Unit.Roe.HOLD
	for sid in u.spec.sensor_ids:
		u.sensors.append(DataDB.sensor(sid))
	for wid in u.spec.weapon_loadout:
		u.weapons.append(DataDB.weapon(wid))
		u.magazines[wid] = u.spec.weapon_loadout[wid]
	_sim.unit_manager.add_unit(u)
	u.radar_on = false
	u.auto_air_defence = false
	return u


## A plot of the unit held from outside this test's ships, as over the link, without a look at it.
func _plot(u: Unit, faction := "BLUE", now := -1.0) -> Track:
	_sim.track_manager.observe(faction, u, u.position, 1.0, 1.0, SimClock.sim_time if now < 0.0 else now, 1.0, 5.0)
	var t := _sim.track_manager.find_track(faction, u)
	t.identity = "HOSTILE"
	t.domain = u.spec.domain
	return t


func _hit(u: Unit, weapon := HARPOON, faction := "BLUE") -> void:
	var spec := DataDB.weapon(weapon)
	Damage.apply(u, spec.damage * 0.5, spec.type, faction)
	_sim.weapon_manager.weapon_impact.emit(faction, spec, u, true)


func _sink(u: Unit, faction := "BLUE") -> void:
	Damage.apply(u, 1.0e6, "asm", faction)
	_sim.weapon_manager.unit_destroyed.emit(u, faction)


## Runs the clock with the plot kept fresh from outside.
func _keep_plot(u: Unit, seconds: float) -> void:
	for i in int(seconds):
		SimClock.advance(1.0)
		_sim.track_manager.observe("BLUE", u, u.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)


func _states() -> Array:
	return _events.map(func(e: Array) -> String: return e[2]["state"])


# --- Unobserved --------------------------------------------------------------------------

func test_an_unobserved_hit_hurts_the_ship_and_tells_the_plot_nothing() -> void:
	_open_sim()
	_ship(BURKE, "Shooter", Vector2(0, -80))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	t.has_kinematics = true
	t.speed_kn = 20.0
	SimClock.advance(70.0)
	assert_eq(t.status, Track.Status.STALE)
	var health := foe.health
	_hit(foe)
	var at := t.position
	SimClock.advance(10.0)
	assert_true(foe.health < health, "the ship is hurt")
	assert_eq(t.damage_estimate, 0.0)
	assert_eq(t.assessment, "")
	assert_true(t.has_kinematics and t.position.distance_to(at) > 0.01, "and the stale plot runs on")
	_sink(foe)
	SimClock.advance(10.0)
	assert_true(not t.confirmed_destroyed and t.assessment == "" and _events.is_empty(), "a loss nobody saw is no different")
	_close_sim()


## The same shot three times over, differing only in what became of the round. Everything the plot
## holds must be the same to the last field.
func test_hit_miss_and_interception_cannot_be_told_apart_when_nobody_sees() -> void:
	var records := []
	var paces := []
	for outcome: String in ["hit", "miss", "shot down"]:
		_open_sim()
		var shooter := _ship(BURKE, "Shooter", Vector2(0, -50))
		shooter.roe = Unit.Roe.FREE
		shooter.radar_on = false
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		var t := _plot(foe)
		var spec := DataDB.weapon(HARPOON).duplicate() as WeaponSpec
		spec.base_pk = 0.0 if outcome == "miss" else 5.0
		shooter.weapons.assign([spec])
		shooter.magazines = {HARPOON: 8}
		assert_true(_sim.unit_manager.issue_order(shooter, Order.attack(t, HARPOON)), UnitManager.attack_rejection(shooter, t))
		var ended := []
		_sim.unit_manager.attack_ended.connect(func(_u: Unit, _t: Track, reason: String) -> void: ended.append([SimClock.sim_time, reason]))
		# Somebody else's listening keeps the plot alive until the salvo is due, and hears no more after.
		for i in 40:
			SimClock.advance(1.0)
			_sim.track_manager.observe("BLUE", foe, foe.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)
		var due := t.attack_due_s
		assert_true(due > SimClock.sim_time + 60.0, "the salvo is due at %.0f" % due)
		if outcome == "shot down":
			for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
				_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
		var health := foe.health
		while SimClock.sim_time < due - 5.0:
			SimClock.advance(1.0)
			_sim.track_manager.observe("BLUE", foe, foe.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)
		SimClock.advance(due + 60.0 - SimClock.sim_time)
		assert_eq(foe.health < health, outcome == "hit", outcome)
		assert_eq(t.assessment, "unobserved")
		assert_eq(t.assessment_source, "weapon timing")
		assert_eq(t.damage_estimate, 0.0)
		assert_eq(_states(), ["unobserved"], "one neutral line for the salvo")
		records.append(var_to_str(SimSnapshot.fields_of(t, SimSnapshot.TRACK_SKIP, SimSnapshot.Refs.new())))
		# What is left aboard and why the attack ended: one salvo, not an emptied magazine.
		paces.append([shooter.magazines[HARPOON], ended.map(func(e: Array) -> String: return e[1])])
		assert_true(int(shooter.magazines[HARPOON]) > 0, "%s: the magazine is not emptied at a contact nobody has looked at" % outcome)
		assert_eq(ended.size(), 1, outcome)
		assert_eq(ended[0][1], UnitManager.EFFECT_NOT_OBSERVED)
		assert_true(float(ended[0][0]) >= due + UnitManager.ATTACK_ASSESS_S - 0.3, "nor does the attack end early for a round shot down early")
		_close_sim()
	assert_eq(records[0], records[1], "a hit and a miss leave the same plot")
	assert_eq(records[0], records[2], "and so does an interception")
	assert_eq(paces[0], paces[1])
	assert_eq(paces[0], paces[2])


# --- Evidence ----------------------------------------------------------------------------

func test_a_lookout_reports_a_hit_and_a_sinking() -> void:
	_open_sim()
	var nansen := _ship("rnon_ffg_fridtjof_nansen", "Nansen", Vector2(9, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	round_due(t, HARPOON, 1.0)
	_hit(foe)
	SimClock.advance(2.0)
	assert_eq(t.assessment, "hit")
	assert_eq([t.assessment_source, t.assessment_by, t.assessment_confidence], ["lookout", "Nansen", "high"])
	assert_near(t.damage_estimate, 100.0 * DataDB.weapon(HARPOON).damage / TrackManager.assessed_health(t, HARPOON), 0.01, "sized from the plot's class, not the ship")
	assert_true(not t.confirmed_destroyed)
	_sink(foe)
	SimClock.advance(1.0)
	assert_eq(t.assessment, "destroyed")
	assert_true(t.confirmed_destroyed)
	assert_eq(t.damage_estimate, 100.0)
	assert_eq(_states(), ["hit", "destroyed"])
	assert_eq(_sim.track_manager.find_track("BLUE", foe), null, "and it leaves the plot")
	assert_true(nansen.alive)
	_close_sim()


func test_distance_light_weather_and_the_ground_limit_a_lookout() -> void:
	_open_sim()
	var watch := _ship(BURKE, "Watch", Vector2(9, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	_plot(foe)
	_hit(foe)
	var effect: Dictionary = _sim.track_manager.pending_effects[0]
	assert_true(Detection.effect_seen(watch, effect, true, 0.0))
	watch.position = Vector2(Detection.EFFECT_SIGHTING_NM + 0.5, 0)
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "too far")
	watch.position = Vector2(9, 0)
	Detection.light = Detection.NIGHT_VISUAL_FACTOR
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "too dark")
	Detection.light = 1.0
	Detection.environment = {"visibility_nm": 5.0}
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "too thick")
	Detection.environment = {}
	Terrain.load_from({"terrain": {"land": [{"id": "ridge", "height_m": 900, "points_nm": [[3, -9], [5, -9], [5, 9], [3, 9]]}]}})
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "a ridge between")
	Terrain.clear()
	Detection.environment = {"cloud_cover": 1.0, "cloud_base_m": 500.0}
	effect["height_m"] = 3000.0
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "above the cloud")
	Detection.environment = {}
	effect["height_m"] = 20.0
	assert_true(Detection.effect_seen(watch, effect, true, 0.0))
	var boat := {"kind": "sunk", "submerged": true, "airborne": false, "height_m": 0.0, "position": Vector2(8, 0), "time": 0.0}
	assert_true(not Detection.effect_seen(watch, boat, false, Detection.DEBRIS_RISES_S - 1.0), "a boat's debris takes time to rise")
	assert_true(Detection.effect_seen(watch, boat, false, Detection.DEBRIS_RISES_S))
	watch.depth_m = 60.0
	assert_true(not Detection.effect_seen(watch, effect, true, 0.0), "and nobody looks out of a submerged boat")
	_close_sim()


func test_a_radar_says_nothing_of_a_hit_and_only_that_a_return_has_gone_of_a_loss() -> void:
	_open_sim()
	var watch := _ship(BURKE, "Watch", Vector2(17, 0))
	for s in watch.sensors.filter(func(x: SensorSpec) -> bool: return x.kind == "sonar"):
		watch.sensors.erase(s)
	watch.radar_on = true
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	SimClock.advance(6.0)
	var t := _sim.track_manager.find_track("BLUE", foe)
	assert_true(t != null and t.radar_looks.has(watch), "held on her own radar")
	if t == null:
		_close_sim()
		return
	_hit(foe)
	SimClock.advance(3.0)
	assert_eq(t.assessment, "", "a radar shows a ship, not what has been done to her")
	assert_eq(t.damage_estimate, 0.0)
	_sink(foe)
	SimClock.advance(1.0)
	assert_eq([t.assessment, t.assessment_source, t.assessment_confidence], ["probable_loss", "radar", "medium"])
	assert_true(not t.confirmed_destroyed, "a vanished return is not a wreck")
	_close_sim()


func test_a_radar_that_was_not_holding_the_ship_has_nothing_to_miss() -> void:
	_open_sim()
	var watch := _ship(BURKE, "Watch", Vector2(17, 0))
	watch.sensors.assign(watch.sensors.filter(func(x: SensorSpec) -> bool: return x.kind == "radar"))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	_sink(foe)
	watch.radar_on = true
	SimClock.advance(3.0)
	assert_eq(t.assessment, "")
	# Nor has one that had her a while ago, nor one that has been shut down since.
	var effect: Dictionary = _sim.track_manager.pending_effects[0]
	_sim.track_manager.tick(100.0, 0.0)
	var again := _plot(foe, "BLUE", 100.0)
	again.radar_looks[watch] = 90.0
	assert_true(not _sim.track_manager.held_on_radar(watch, foe, 100.0), "ten seconds is an old look")
	again.radar_looks[watch] = 99.0
	assert_true(_sim.track_manager.held_on_radar(watch, foe, 100.0))
	assert_eq(Detection.effect_evidence(watch, effect, true, true, 0.0).get("state", ""), "probable_loss")
	watch.radar_on = false
	assert_eq(Detection.effect_evidence(watch, effect, true, true, 0.0), {}, "a silent radar shows nothing")
	_close_sim()


func test_an_aircraft_is_seen_to_fall_on_radar() -> void:
	_open_sim()
	var watch := _ship(BURKE, "Watch", Vector2(40, 0))
	watch.radar_on = true
	var jet := _ship("fra_fighter_rafale_m", "Bandit", Vector2.ZERO, "RED")
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.fuel_s = 9000.0
	jet.altitude_m = 6000.0
	jet.ordered_altitude_m = 6000.0
	jet.speed_kn = 400.0
	SimClock.advance(6.0)
	var t := _sim.track_manager.find_track("BLUE", jet)
	assert_true(t != null, "held")
	_sink(jet)
	SimClock.advance(1.0)
	if t != null:
		assert_eq([t.assessment, t.assessment_source], ["destroyed", "radar"])
	_close_sim()


func test_sonar_and_buoys_hear_a_torpedo_strike_and_a_hull_breaking_up() -> void:
	for ear: String in ["sonar", "buoy"]:
		_open_sim()
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		if ear == "sonar":
			_ship(BURKE, "Listener", Vector2(14, 0)).depth_m = 0.0
		else:
			var b := Sonobuoy.new()
			b.id = 1
			b.faction = "BLUE"
			b.position = Vector2(6, 0)
			b.expires_at = 9999.0
			_sim.aviation_manager.sonobuoys.append(b)
		var t := _plot(foe)
		_hit(foe)  # a missile: nothing to hear under water
		notice(_sim)
		SimClock.advance(2.0)
		assert_eq(t.assessment, "", ear)
		_hit(foe, "mk48_adcap" if DataDB.weapon("mk48_adcap") != null else "cw90_mk46")
		SimClock.advance(1.0)
		notice(_sim)
		assert_eq([t.assessment, t.assessment_source, t.assessment_confidence], ["possible", "sonar", "medium"], ear)
		assert_true(t.damage_estimate > 0.0)
		_sink(foe)
		SimClock.advance(1.0)
		assert_eq([t.assessment, t.assessment_source], ["probable_loss", "sonar"], ear)
		assert_true(not t.confirmed_destroyed)
		_close_sim()


func test_an_effect_miles_from_the_plot_is_not_put_down_to_it() -> void:
	_open_sim()
	_ship(BURKE, "Watch", Vector2(10, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	t.position = Vector2(-40, 0)
	_hit(foe)
	_sim.sensor_manager._effects_pass(0.0)
	assert_eq(t.assessment, "")
	_close_sim()


# --- Off the link ------------------------------------------------------------------------

func test_a_boat_out_of_touch_keeps_her_assessment_until_she_reports() -> void:
	_open_sim()
	var boat := _ship("usn_ssn_virginia", "Boat", Vector2(8, 0))
	boat.depth_m = 120.0
	boat.ordered_depth_m = 120.0
	_sim.unit_manager.configure_submarine_comms("BLUE", true)
	boat.comms_next_check_s = 1.0e6
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var shared := _plot(foe)
	var c := SensorContact.make(foe, foe.position, 0.3, 1.0, 1.0, 8.0, "sonar_active", boat)
	_sim.track_manager.observe_contact("BLUE", c, 0.0, 1.0)
	var own: Track = _sim.track_manager.tracks_for(boat)[0]
	assert_true(own != shared)
	_sink(foe)
	SimClock.advance(2.0)
	assert_eq(own.assessment, "probable_loss", "she heard it")
	assert_eq(shared.assessment, "", "and nobody else knows")
	assert_true(_events.size() == 1 and _events[0][2]["local"], "the report is marked as hers alone")
	SimClock.advance(700.0)
	assert_eq(_sim.track_manager.find_track("BLUE", foe), null, "the shared plot has long since dropped the contact")
	assert_eq(_sim.track_manager._private_reports.size(), 1)
	boat.depth_m = SubmarineComms.DEPTH_M
	boat.ordered_depth_m = SubmarineComms.DEPTH_M
	SimClock.advance(1.0)
	assert_eq(_events.size(), 2)
	var told: Dictionary = _events[1][2]
	assert_true(not told["local"] and told["delayed"] and told["state"] == "probable_loss", str(told))
	assert_eq((_events[1][1] as Track).id, shared.id, "under the number the plot knew it by")
	assert_true(Main.assessment_line(_events[1][1], told, SimClock.sim_time).ends_with("ago"))
	SimClock.advance(5.0)
	assert_eq(_events.size(), 2, "told once")
	_close_sim()


func test_check_in_raises_the_shared_plot_and_a_firm_look_since_overrules_a_loss() -> void:
	for held_since: bool in [false, true]:
		_open_sim()
		var boat := _ship("usn_ssn_virginia", "Boat", Vector2(300, 0))
		boat.depth_m = 120.0
		_sim.unit_manager.configure_submarine_comms("BLUE", true)
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		_sim.track_manager.observe_contact("BLUE", SensorContact.make(foe, foe.position, 0.3, 1.0, 1.0, 8.0, "sonar_active", boat), 0.0, 1.0)
		var own: Track = _sim.track_manager.tracks_for(boat)[0]
		_sim.track_manager.enter_assessment("local:%d" % boat.id, own, "probable_loss", "sonar", "Boat", "medium", "breaking-up noises", 1.0)
		var shared := _plot(foe, "BLUE", 20.0 if held_since else 0.5)
		boat.depth_m = SubmarineComms.DEPTH_M
		_sim.track_manager.tick(21.0, 1.0)
		assert_eq(shared.assessment, "possible" if held_since else "probable_loss")
		_close_sim()


# --- Later looks -------------------------------------------------------------------------

func test_a_lookout_describes_a_damaged_ship_and_may_lower_the_estimate() -> void:
	_open_sim()
	_ship(BURKE, "Watch", Vector2(4, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	t.damage_estimate = 95.0
	foe.fire = 0.3
	foe.health = foe.spec.health * 0.1
	SimClock.advance(2.0)
	assert_eq([t.assessment, t.assessment_note, t.damage_estimate], ["damaged", "smoke or fire seen", 35.0], "smoke is what shows; the hull's true state is not")
	foe.fire = 0.9
	SimClock.advance(1.0)
	assert_eq([t.assessment_note, t.damage_estimate], ["heavy damage seen", 70.0])
	SimClock.advance(10.0)
	assert_eq(_states().count("damaged"), 2, "said once for each change, not at every look")
	round_due(t, HARPOON, SimClock.sim_time)
	foe.health = foe.spec.health
	_hit(foe)
	SimClock.advance(3.0)
	assert_true(foe.alive)
	assert_near(t.damage_estimate, 99.0, 0.01, "a hit seen while the description stands is added to it")
	assert_eq([t.assessment, t.assessment_note], ["damaged", "heavy damage seen"])
	var boat := _ship("usn_ssn_virginia", "Boat", Vector2(50, 0))
	boat.flooding = 1.0
	assert_eq(Detection.visible_damage(boat), "", "never of a boat")
	_close_sim()


func test_a_ship_sent_to_look_finds_the_wreck() -> void:
	_open_sim()
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var scout := _ship(BURKE, "Scout", Vector2(40, 0))
	var t := _plot(foe)
	t.classification = Track.Classification.CLASS_KNOWN
	_sink(foe)
	SimClock.advance(70.0)
	assert_eq(t.assessment, "")
	_sim.track_manager.enter_assessment("BLUE", t, "unobserved", "weapon timing", "", "low", "", SimClock.sim_time)
	assert_eq(UnitManager.investigation_rejection(scout, t), "", "a classified contact is worth another look when its fate is in doubt")
	scout.position = Vector2(5, 0)
	SimClock.advance(1.0)
	assert_eq(t.assessment, "unobserved", "too far off to find wreckage")
	assert_true(_sim.unit_manager.issue_order(scout, Order.investigate(t)))
	SimClock.advance(400.0)
	assert_eq([t.assessment, t.assessment_note], ["destroyed", "wreckage found"])
	assert_eq(scout.investigation_result, "Target destroyed")
	assert_true(_sim.track_manager.pending_effects.is_empty(), "and there is no more to find")
	_close_sim()


func test_a_contact_reckoned_lost_and_held_again_was_not_lost() -> void:
	var tm := TrackManager.new()
	var foe := Unit.new()
	foe.spec = DataDB.platform(FRIGATE)
	foe.faction = "RED"
	tm.observe("BLUE", foe, Vector2.ZERO, 1.0, 1.0, 0.0, 1.0, 5.0)
	var t := tm.find_track("BLUE", foe)
	tm.enter_assessment("BLUE", t, "probable_loss", "radar", "Watch", "medium", "radar contact gone", 1.0)
	assert_true(t.presumed_lost())
	tm.observe("BLUE", foe, Vector2.ZERO, 1.0, 1.0, 2.0, 1.0, 5.0)
	assert_eq(t.assessment, "probable_loss", "a last echo in the same moment proves nothing")
	tm.observe("BLUE", foe, Vector2.ZERO, 1.0, 1.0, 30.0, 1.0, 5.0)
	assert_eq([t.assessment, t.assessment_note], ["possible", "contact held again"])
	assert_eq(t.assessment_log.size(), 2)
	tm.free()


func test_a_ship_that_slows_after_an_attack_may_have_been_hit() -> void:
	for kind: String in ["slows", "steams on", "bearing only"]:
		var tm := TrackManager.new()
		var foe := Unit.new()
		foe.spec = DataDB.platform(FRIGATE)
		foe.faction = "RED"
		var at := Vector2.ZERO
		for s in 500:
			at += Vector2(0, Geo.knots_to_nm_per_s(20.0 if s < 200 or kind != "slows" else 2.0))
			tm.observe("BLUE", foe, at, 1.0, 1.0, float(s), 1.0, 1.0)
			var t := tm.find_track("BLUE", foe)
			if s == 150:
				t.attack_open = true
				t.attack_launch_s = 150.0
				t.attack_due_s = 200.0
				t.attack_baseline_speed_kn = t.speed_kn
			if kind == "bearing only":
				t.bearing_only = true
			tm.tick(float(s), 1.0)
		var held := tm.find_track("BLUE", foe)
		assert_eq(held.assessment, "possible" if kind == "slows" else "unobserved", kind)
		if kind == "slows":
			assert_eq([held.assessment_source, held.assessment_confidence], ["track behaviour", "low"])
		tm.free()


func test_a_new_attack_on_a_damaged_contact_logs_its_unseen_result_and_lowers_nothing() -> void:
	var tm := TrackManager.new()
	var foe := Unit.new()
	foe.spec = DataDB.platform(FRIGATE)
	foe.faction = "RED"
	tm.observe("BLUE", foe, Vector2.ZERO, 1.0, 1.0, 0.0, 1.0, 5.0)
	var t := tm.find_track("BLUE", foe)
	tm.enter_assessment("BLUE", t, "hit", "lookout", "Watch", "high", "hit seen", 1.0)
	t.attack_open = true
	t.attack_launch_s = 5.0
	t.attack_due_s = 20.0
	tm.tick(31.0, 1.0)
	assert_eq(t.assessment, "hit")
	assert_eq(t.assessment_log.map(func(e: Dictionary) -> String: return e["state"]), ["hit", "unobserved"])
	for i in 40:
		tm.enter_assessment("BLUE", t, "hit", "lookout", "Watch", "high", "hit seen", 40.0 + i)
	assert_eq(t.assessment_log.size(), Track.ASSESSMENT_LOG_LENGTH)
	tm.free()


# --- What reads it -----------------------------------------------------------------------

func test_a_probable_loss_ends_an_attack_but_does_not_refuse_a_new_one() -> void:
	_open_sim()
	var shooter := _ship(BURKE, "Shooter", Vector2(0, -50))
	shooter.roe = Unit.Roe.FREE
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	assert_true(_sim.unit_manager.issue_order(shooter, Order.attack(t)))
	SimClock.advance(20.0)
	assert_true(shooter.attack_rounds_fired > 0)
	for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
		_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
	_sim.weapon_manager.cancel_salvo(shooter, t)
	_sim.track_manager.enter_assessment("BLUE", t, "probable_loss", "sonar", "Shooter", "medium", "breaking-up noises", SimClock.sim_time)
	SimClock.advance(1.0)
	assert_eq(shooter.attack_track, null)
	assert_eq(shooter.attack_result, UnitManager.PROBABLE_LOSS)
	assert_eq(UnitManager.attack_rejection(shooter, t), "", "the commander may still order fire at it")
	_close_sim()


func test_the_enemy_works_from_its_own_sides_assessment() -> void:
	_open_sim()
	var red := _ship(FRIGATE, "Raider", Vector2.ZERO, "RED")
	red.roe = Unit.Roe.FREE
	var blue := _ship(BURKE, "Prey", Vector2(0, 40))
	var ours := _plot(blue, "RED")
	ours.classification = Track.Classification.CLASS_KNOWN
	var theirs := _plot(red)
	var ai := AIController.new()
	ai.faction = "RED"
	ai.unit_manager = _sim.unit_manager
	ai.track_manager = _sim.track_manager
	ai.threat_manager = _sim.threat_manager
	ai.weapon_manager = _sim.weapon_manager
	_sim.add_child(ai)
	var plan := AIPlan.new()
	plan.objective = Vector2.ZERO
	assert_eq(ai._plan_target(plan), ours, "a target while it is thought afloat")
	_sim.track_manager.enter_assessment("BLUE", theirs, "probable_loss", "radar", "Prey", "medium", "", 1.0)
	assert_true(not ai._pick_engagement(red, {"engaged": {}}, [ours], 0.0).is_empty(), "and something to shoot at")
	assert_eq(ai._plan_target(plan), ours, "what the other side believes is nothing to it")
	_sim.track_manager.enter_assessment("RED", ours, "probable_loss", "radar", "Raider", "medium", "", 1.0)
	assert_eq(ai._plan_target(plan), null, "it does not go on striking what it reckons sunk")
	assert_true(ai._pick_engagement(red, {"engaged": {}}, [ours], 0.0).is_empty(), "nor shooting at it, though the plot is still fresh")
	# RED reads evidence by the same rule as BLUE.
	red.position = Vector2(0, 34)
	_events.clear()
	ours.assessment = ""
	_hit(blue, HARPOON, "RED")
	notice(_sim)
	assert_true(_events.any(func(e: Array) -> bool: return e[0] == "RED" and e[2]["state"] == "hit"))
	_close_sim()


# --- Saving, looking and telling ---------------------------------------------------------

func test_a_pending_effect_and_a_private_report_survive_a_save() -> void:
	_open_sim()
	assert_true(_sim.load_scenario("res://data/scenarios/northern_passage.json"))
	var foe: Unit = _sim.unit_manager.get_faction_units("RED").filter(func(u: Unit) -> bool: return u.spec.domain == "surface")[0]
	var t := _plot(foe)
	_sim.track_manager.enter_assessment("BLUE", t, "hit", "lookout", "Watch", "high", "hit seen", 0.0)
	_sink(foe)
	# And a contact dropped with a salvo on its way.
	var gone: Unit = _sim.unit_manager.get_faction_units("RED").filter(func(u: Unit) -> bool: return u != foe)[0]
	var dropped := _plot(gone)
	dropped.attack_open = true
	round_due(dropped, HARPOON, 500.0)
	dropped.last_seen_time = -10000.0
	_sim.track_manager.tick(SimClock.sim_time, 1.0)
	_sim.track_manager._known_destroyed["BLUE:999"] = true
	var keeper: Unit = _sim.unit_manager.get_faction_units("BLUE")[0]
	_sim.track_manager._file_private_report(keeper, t, true)
	var saved := SimSnapshot.capture(_sim)
	var bytes := var_to_bytes(saved)
	assert_eq(SimSnapshot.validate(saved), "")
	assert_eq(_sim.restore_snapshot(bytes_to_var(bytes)), "")
	assert_true(var_to_bytes(SimSnapshot.capture(_sim)) == bytes, "saved, loaded and saved again it is the same to the byte")
	assert_eq(_sim.track_manager.pending_effects.size(), 1)
	assert_true(_sim.track_manager.pending_effects[0]["unit"] is Unit)
	assert_eq(_sim.track_manager.now_s, SimClock.sim_time)
	# Each kind of damage to the record is refused before anything is replaced.
	var breaks: Array[Callable] = [
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["pending_effects"][0]["position"] = Vector2(NAN, 0),
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["pending_effects"][0]["unit"] = 4,
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["pending_effects"][0]["kind"] = "gone",
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["_private_reports"] = {"x": 1},
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["_known_destroyed"] = 3,
		func(d: Dictionary) -> void: d["managers"]["TrackManager"]["_dropped_ids"].values()[0]["known"]["attack_due_s"] = "soon",
		func(d: Dictionary) -> void: d["tracks"][0]["assessment"] = "vaporised",
		func(d: Dictionary) -> void: d["tracks"][0]["assessment_log"] = [{"time": "noon"}],
		func(d: Dictionary) -> void: d["tracks"][0]["attack_due_s"] = "soon",
	]
	for i in breaks.size():
		var bad: Dictionary = bytes_to_var(bytes)
		breaks[i].call(bad)
		assert_true(SimSnapshot.validate(bad).contains("damaged"), "break %d is refused" % i)
	_close_sim()


func test_the_read_out_gives_state_source_and_age_and_never_a_percentage() -> void:
	var t := Track.new()
	t.id = "T1003"
	assert_eq(DataDisplay.damage_text(t, 0.0), "not assessed")
	var tm := TrackManager.new()
	var said := []
	for step: Array in [["unobserved", "weapon timing", "", "low", ""], ["possible", "sonar", "Nansen", "medium", "underwater explosion"], ["hit", "lookout", "Nansen", "high", "hit seen"],
			["probable_loss", "radar", "Nansen", "medium", "radar contact gone"], ["destroyed", "lookout", "Nansen", "high", "seen to go down"]]:
		t.attack_launch_s = 1.0
		tm.enter_assessment("", t, step[0], step[1], step[2], step[3], step[4], 100.0)
		said.append(Main.assessment_line(t, t.assessment_log[-1], 100.0))
		var text := DataDisplay.damage_text(t, 220.0)
		assert_true(not text.contains("%") and (step[0] == "unobserved" or text.contains("(%s, 2m)" % step[1])), text)
	assert_eq(said, ["Salvo on track 1003 due, result not observed", "Possible hit on track 1003 (sonar, Nansen)", "Hit seen on track 1003 (lookout, Nansen)",
		"Track 1003: probable loss, radar contact gone (radar, Nansen)", "Track 1003 destroyed, seen to go down (lookout, Nansen)"])
	tm.free()


func test_reading_the_plot_changes_nothing() -> void:
	_open_sim()
	var watch := _ship(BURKE, "Watch", Vector2(8, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	_hit(foe)
	var rng := _sim.sensor_manager.rng.state
	var before := var_to_bytes(SimSnapshot.manager_fields(_sim.track_manager, SimSnapshot.Refs.new())) + var_to_bytes(SimSnapshot.fields_of(t, {}, SimSnapshot.Refs.new()))
	DataDisplay.damage_text(t, 5.0)
	DataDisplay.track_rows(t, watch, 5.0)
	t.presumed_lost()
	t.effect_evidence_since(0.0)
	UnitManager.attack_rejection(watch, t)
	UnitManager.investigation_rejection(watch, t)
	_sim.track_manager.sides_holding(foe)
	Detection.effect_evidence(watch, _sim.track_manager.pending_effects[0], true, false, 0.0)
	assert_true(var_to_bytes(SimSnapshot.manager_fields(_sim.track_manager, SimSnapshot.Refs.new())) + var_to_bytes(SimSnapshot.fields_of(t, {}, SimSnapshot.Refs.new())) == before)
	_sim.sensor_manager._effects_pass(0.0)
	assert_eq(_sim.sensor_manager.rng.state, rng, "noticing an effect draws no numbers")
	_close_sim()


# --- The command screen ------------------------------------------------------------------

func _open_main() -> Main:
	SaveGame.root_override = "user://test-damage-assessment"
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.start_scenario("res://data/scenarios/northern_passage.json")
	main._on_briefing_start(true)
	SimClock.set_paused(true)
	return main


func test_radio_board_and_debrief_tell_what_was_observed_apart_from_what_happened() -> void:
	var root := SaveGame.root_override
	var main := _open_main()
	var sim := main.simulation
	sim.ai_enabled = false
	var foes := sim.unit_manager.get_faction_units("RED").filter(func(u: Unit) -> bool: return u.spec.domain == "surface")
	var foe: Unit = foes[0]
	sim.track_manager.observe("BLUE", foe, foe.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)
	var t := sim.track_manager.find_track("BLUE", foe)
	t.identity = "HOSTILE"
	for u: Unit in sim.unit_manager.get_faction_units("BLUE"):
		u.position = foe.position + Vector2(60, 0)
	var from := main.radio.journal.size()
	var rate := SimClock.speeds().size() - 1
	SimClock.set_speed_index(rate)
	sim.weapon_manager.weapon_impact.emit("BLUE", DataDB.weapon(HARPOON), foe, true)
	Damage.apply(foe, 1.0e6, "asm", "BLUE")
	sim.weapon_manager.unit_destroyed.emit(foe, "BLUE")
	notice(sim)
	assert_eq(main.radio.journal.size(), from, "nothing is said of a kill nobody saw")
	assert_eq(SimClock.speed_index, rate, "the clock does not give it away")
	assert_true(main._reported_kills.is_empty() and main._kills.size() == 1)
	sim.track_manager.enter_assessment("BLUE", t, "probable_loss", "radar", "Truxtun", "medium", "radar contact gone", SimClock.sim_time)
	assert_true(str(main.radio.journal[-1]).contains("probable loss, radar contact gone (radar, Truxtun)"), str(main.radio.journal[-1]))
	assert_eq(SimClock.speed_index, 0)
	var board := main._battle_assessment()
	assert_eq([board.kills.size(), board.probable.size()], [0, 1])
	main.status_boards.open_board(StatusBoards.BOARD_ASSESSMENT)
	assert_true(main.status_boards._assessment.get_parsed_text().contains("PROBABLE LOSSES  1"))
	var screen: Dictionary = bytes_to_var(var_to_bytes(main._capture_presentation()))
	assert_eq(Main.SavedPresentation.validate(screen), "")
	main._reported_probable.clear()
	main._observed_effects.clear()
	main._restore_presentation(screen)
	assert_eq([main._reported_probable.size(), main._observed_effects.size()], [1, 1])
	var event: Dictionary = main._report._record.events[-1]
	assert_true(str(event.label).contains("probable loss") and (event.position as Vector2).distance_to(t.position) < 0.01, "and Chart Replay has it, where the plot had her")
	main._on_mission_ended("VICTORY", "End of watch")
	var debrief := main._report._timeline.get_parsed_text()
	var observed := debrief.find("OBSERVED DURING THE ACTION")
	var settled := debrief.find("POST-MISSION ADJUDICATION")
	assert_true(observed >= 0 and settled > observed, debrief)
	assert_true(debrief.substr(observed, settled - observed).contains("Seen destroyed  none") and debrief.substr(observed, settled - observed).contains("Probable losses  "), debrief)
	assert_true(debrief.substr(settled).contains("Destroyed: "), "the referee names the ship nobody saw go down")
	main.free()
	SaveGame.root_override = root
	SimClock.set_speed_index(0)


func test_an_own_round_is_accounted_for_only_when_somebody_could_tell() -> void:
	var root := SaveGame.root_override
	var main := _open_main()
	var own: Unit = main.simulation.unit_manager.get_engageable_units("BLUE")[0]
	var t := Track.new()
	t.id = "T1050"
	var w := Weapon.new()
	w.spec = DataDB.weapon(HARPOON)
	w.faction = "BLUE"
	w.shooter = own
	w.target_track = t
	for reason: String in Main.ROUND_LOSS_WORDS:
		w.dead_reason = reason
		w.position = own.position + Vector2(200, 200)
		assert_eq(main._round_end_known(w), reason == "GUIDANCE LOST", "%s, far out of sight" % reason)
	w.dead_reason = "INTERCEPTED"
	w.position = own.position + Vector2(1, 0)
	assert_true(main._round_end_known(w), "seen from the bridge")
	main.free()
	SaveGame.root_override = root


# --- Told apart from the referee ---------------------------------------------------------

## One ship's guns are paced by her own shells, not by a consort's missile still minutes off.
func test_a_gun_ship_does_not_wait_for_a_consorts_missile() -> void:
	var fired := []
	for consort: bool in [false, true]:
		_open_sim()
		var gun := _ship(BURKE, "Gunner", Vector2(0, -6))
		gun.roe = Unit.Roe.FREE
		var far := _ship(BURKE, "Far", Vector2(0, -60))
		far.roe = Unit.Roe.FREE
		far.weapons.append(DataDB.weapon(HARPOON))
		far.magazines[HARPOON] = 8
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		foe.spec = foe.spec.duplicate()
		foe.spec.health = 1.0e7
		foe.health = 1.0e7
		var t := _plot(foe)
		var gun_id: String = gun.weapons.filter(func(w: WeaponSpec) -> bool: return w.is_gun() and w.target_types.has("surface"))[0].id
		if consort:
			assert_true(_sim.weapon_manager.launch(far, DataDB.weapon(HARPOON), t, 1, SimClock.sim_time))
		SimClock.advance(1.0)
		assert_true(_sim.unit_manager.issue_order(gun, Order.attack(t, gun_id)))
		_keep_plot(foe, 200.0)
		assert_true(not consort or t.attack_due_s > SimClock.sim_time, "the missile is still on its way")
		fired.append(gun.attack_rounds_fired)
		_close_sim()
	assert_true(fired[0] > 6, str(fired))
	assert_eq(fired[1], fired[0], "the guns fire as they would alone")


## The same evidence, with only the true firer changed, must leave the same plot.
func test_whose_weapon_it_was_is_worked_out_and_never_read() -> void:
	var records := []
	for by: String in ["BLUE", "RED"]:
		for due: bool in [false, true]:
			_open_sim()
			_ship(BURKE, "Listener", Vector2(14, 0))
			var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
			var t := _plot(foe)
			if due:
				round_due(t, "mk48_adcap", 0.0)
			_hit(foe, "mk48_adcap", by)
			notice(_sim)
			assert_eq(t.assessment, "possible")
			assert_eq(_events[-1][2]["by_us"], due, "ours only when ours was due")
			_sink(foe, by)
			_sim.track_manager.pending_effects[0]["time"] = -900.0
			_ship(BURKE, "Finder", Vector2(2, 0))
			notice(_sim)
			assert_eq([t.assessment_note, _events[-1][2]["by_us"]], ["wreckage found", false], "a wreck does not say who sank her")
			records.append(var_to_str([_events.map(func(e: Array) -> Dictionary: return e[2]), t.damage_estimate]))
			_close_sim()
	assert_eq(records[0], records[2], "with nothing of ours due")
	assert_eq(records[1], records[3], "and with a round due")


func test_a_round_due_at_another_contact_near_by_may_have_strayed() -> void:
	_open_sim()
	_ship(BURKE, "Watch", Vector2(9, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var other := _ship(FRIGATE, "Other", Vector2(0, 6), "RED")
	var t := _plot(foe)
	var aimed := _plot(other)
	round_due(aimed, HARPOON, 0.0)
	_hit(foe)
	notice(_sim)
	assert_eq([_events[-1][1], _events[-1][2]["by_us"], _events[-1][2]["stray"]], [t, true, true])
	aimed.position = Vector2(0, 40)
	_hit(foe)
	notice(_sim)
	assert_eq([_events[-1][2]["by_us"], _events[-1][2]["stray"]], [false, false], "not from forty miles off")
	_close_sim()


func test_a_ship_heard_and_then_seen_hit_is_hit_once_and_her_own_side_reports_nothing() -> void:
	_open_sim()
	_ship(BURKE, "Listener", Vector2(14, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	_ship(FRIGATE, "Consort", Vector2(3, 0), "RED")
	var t := _plot(foe)
	_plot(foe, "RED")
	round_due(t, "mk48_adcap", 0.0)
	_hit(foe, "mk48_adcap")
	notice(_sim)
	var heard := t.damage_estimate
	assert_eq(t.assessment, "possible")
	_ship(BURKE, "Watch", Vector2(8, 0))
	notice(_sim)
	assert_eq(t.assessment, "hit")
	assert_true(heard < 99.0)
	assert_near(t.damage_estimate, minf(heard * 2.0, 99.0), 0.01, "one hit, however many noticed it")
	assert_true(_events.all(func(e: Array) -> bool: return e[0] == "BLUE"), "a side does not assess its own ships")
	_close_sim()


func test_a_helicopter_with_her_sonar_up_hears_nothing() -> void:
	_open_sim()
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	_plot(foe)
	_hit(foe, "mk48_adcap")
	var helo := _ship(BURKE, "Dipper", Vector2(14, 0))
	assert_eq(Detection.effect_evidence(helo, _sim.track_manager.pending_effects[0], true, false, 0.0).get("state", ""), "possible")
	var sonar: SensorSpec = helo.sensors.filter(func(s: SensorSpec) -> bool: return s.kind == "sonar" and s.passive_sensitivity_nm > 0.0)[0].duplicate()
	sonar.requires_hover = true
	helo.sensors.assign([sonar])
	assert_eq(Detection.effect_evidence(helo, _sim.track_manager.pending_effects[0], true, false, 0.0), {})
	_close_sim()


# --- The attack clock through a break in the plot ----------------------------------------

func test_a_salvo_is_still_due_when_the_plot_has_dropped_its_target() -> void:
	for refound: bool in [false, true]:
		_open_sim()
		var shooter := _ship(BURKE, "Shooter", Vector2(0, -60))
		shooter.roe = Unit.Roe.FREE
		shooter.weapons.append(DataDB.weapon(HARPOON))
		shooter.magazines[HARPOON] = 8
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		var t := _plot(foe)
		_sim.track_manager.enter_assessment("BLUE", t, "hit", "lookout", "Watch", "high", "hit seen", -60.0)
		assert_true(_sim.weapon_manager.launch(shooter, DataDB.weapon(HARPOON), t, 1, SimClock.sim_time))
		var due := t.attack_due_s
		SimClock.advance(5.0)
		t.last_seen_time = -10000.0
		SimClock.advance(1.0)
		assert_eq(t.status, Track.Status.LOST)
		var held := t
		if refound:
			held = _plot(foe)
			assert_true(held != t and held.id == t.id)
			assert_eq([held.attack_open, held.attack_due_s, held.attack_weapon, held.attack_rounds], [true, due, HARPOON, 1], "the clock is kept with the number")
			assert_eq([held.assessment, held.assessment_log.size()], ["hit", 1], "and so is what was known of her")
		for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
			_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
		SimClock.advance(due - SimClock.sim_time)
		assert_eq(_states(), ["hit"], "nothing before it is due")
		SimClock.advance(TrackManager.UNOBSERVED_GRACE_S + 2.0)
		assert_eq(_states(), ["hit", "unobserved"], "then it is said to have been due, once: refound %s" % refound)
		assert_eq((_events[-1][1] as Track).id, t.id)
		SimClock.advance(60.0)
		assert_eq(_states().size(), 2)
		_close_sim()


func test_a_true_hit_on_a_refound_contact_is_not_called_a_stray() -> void:
	_open_sim()
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	round_due(t, HARPOON, 20.0)
	t.last_seen_time = -10000.0
	SimClock.advance(2.0)
	_ship(BURKE, "Watch", Vector2(9, 0))
	SimClock.advance(17.0)
	_plot(foe).identity = "UNKNOWN"
	_hit(foe)
	notice(_sim)
	assert_eq([_events[-1][2]["state"], _events[-1][2]["by_us"], _events[-1][2]["stray"]], ["hit", true, false])
	_close_sim()


# --- What the orders line gives away -----------------------------------------------------

func test_the_orders_line_reads_the_same_when_a_round_is_shot_down_unseen() -> void:
	var said := []
	for lost: bool in [false, true]:
		_open_sim()
		var shooter := _ship(BURKE, "Shooter", Vector2(0, -50))
		shooter.roe = Unit.Roe.FREE
		shooter.weapons.append(DataDB.weapon(HARPOON))
		shooter.magazines[HARPOON] = 8
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		var t := _plot(foe)
		assert_true(_sim.unit_manager.issue_order(shooter, Order.attack(t, HARPOON)))
		var lines := []
		for i in 90:
			SimClock.advance(1.0)
			_sim.track_manager.observe("BLUE", foe, foe.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)
			if i == 60 and lost:
				_sim.weapon_manager.defeat_weapon(_sim.weapon_manager.in_flight[0], "INTERCEPTED", foe)
			if i == 75 and lost:
				for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
					_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
			lines.append(DataDisplay.orders_text(shooter, _sim.weapon_manager))
		assert_true(str(lines[-1]).contains("rounds fired, due in "), str(lines[-1]))
		# The commander giving the order over again learns nothing by it.
		shooter.clear_attack()
		_sim.unit_manager.issue_order(shooter, Order.attack(t, HARPOON))
		SimClock.advance(5.0)
		lines.append([DataDisplay.orders_text(shooter, _sim.weapon_manager), shooter.magazines[HARPOON]])
		said.append(lines)
		_close_sim()
	assert_eq(said[0], said[1])


## A volley of a group, told three ways: it arrives, it is shot down unseen, or it is reported.
func test_a_group_volley_shows_and_paces_the_same_whatever_becomes_of_it() -> void:
	var said := []
	for outcome: String in ["hit", "shot down"]:
		_open_sim()
		var one := _ship(BURKE, "One", Vector2(0, -50))
		var two := _ship(BURKE, "Two", Vector2(4, -50))
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		var spec := DataDB.weapon(HARPOON).duplicate() as WeaponSpec
		spec.base_pk = 5.0
		for u: Unit in [one, two]:
			u.roe = Unit.Roe.FREE
			u.weapons.assign([spec])
			u.magazines = {HARPOON: 8}
		var t := _plot(foe)
		var o := Order.group_attack([one, two], [t], 8, 4)
		assert_true(_sim.unit_manager.issue_order(one, o), o.receipt)
		var g: GroupAttack = _sim.group_attack_manager.groups[-1]
		var record := []
		_keep_plot(foe, 60.0)
		var due := t.attack_due_s
		if outcome == "shot down":
			for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
				_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
		while SimClock.sim_time < due - 60.0:
			SimClock.advance(1.0)
			_sim.track_manager.observe("BLUE", foe, foe.position, 1.0, 1.0, SimClock.sim_time, 1.0, 5.0)
			record.append(_sim.group_attack_manager.summary(g))
			assert_true(g.active and g.fired_total == 4, "%s at %.0f: %s" % [outcome, SimClock.sim_time, record[-1]])
		assert_true(str(record[-1]).contains("away 4 · salvo of 4 due in 1m"), str(record[-1]))
		SimClock.advance(60.0 + UnitManager.ATTACK_ASSESS_S - 2.0)
		assert_true(g.active, "not before the look is over")
		SimClock.advance(30.0)
		record.append([g.ended_reason, g.fired_total])
		assert_eq(record[-1], [UnitManager.EFFECT_NOT_OBSERVED, 4], "and no second volley at a contact nobody has looked at")
		said.append(record)
		_close_sim()
	assert_eq(said[0], said[1])


## A volley short of rounds goes on being filled until its first is due. To stop as one was shot down
## would be to know of it.
func test_a_group_goes_on_filling_a_volley_when_a_round_is_lost_unseen() -> void:
	for lost: bool in [false, true]:
		_open_sim()
		var one := _ship(BURKE, "One", Vector2(0, -50))
		one.roe = Unit.Roe.FREE
		one.weapons.assign([DataDB.weapon(HARPOON)])
		one.magazines = {HARPOON: 1}
		var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
		var t := _plot(foe)
		assert_true(_sim.unit_manager.issue_order(one, Order.group_attack([one], [t], 3, 3)))
		var g: GroupAttack = _sim.group_attack_manager.groups[-1]
		_keep_plot(foe, 20.0)
		assert_eq(g.fired_total, 1)
		if lost:
			_sim.weapon_manager.defeat_weapon(_sim.weapon_manager.in_flight[0], "INTERCEPTED", foe)
		_keep_plot(foe, 5.0)
		one.magazines[HARPOON] = 2
		_keep_plot(foe, 40.0)
		assert_eq(g.fired_total, 3, "lost %s" % lost)
		var saved: Dictionary = SimSnapshot.fields_of(g, {}, SimSnapshot.Refs.new())
		assert_eq(saved["target_salvo"].size(), 1, "what it has on the way is saved with it")
		_close_sim()


func test_a_group_leaves_a_contact_it_reckons_lost() -> void:
	_open_sim()
	var one := _ship(BURKE, "One", Vector2(0, -50))
	one.roe = Unit.Roe.FREE
	one.weapons.assign([DataDB.weapon(HARPOON)])
	one.magazines = {HARPOON: 8}
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	assert_true(_sim.unit_manager.issue_order(one, Order.group_attack([one], [t], 8, 2)))
	var g: GroupAttack = _sim.group_attack_manager.groups[-1]
	SimClock.advance(20.0)
	for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
		_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
	SimClock.advance(t.attack_due_s - SimClock.sim_time + 2.0)
	assert_true(g.active)
	_sim.track_manager.enter_assessment("BLUE", t, "probable_loss", "sonar", "One", "medium", "breaking-up noises", SimClock.sim_time)
	SimClock.advance(1.0)
	assert_eq([g.active, g.ended_reason, g.fired_total], [false, UnitManager.PROBABLE_LOSS, 2])
	_close_sim()


func test_an_attack_with_empty_racks_waits_to_see_what_the_last_round_did() -> void:
	_open_sim()
	var shooter := _ship(BURKE, "Shooter", Vector2(0, -50))
	shooter.roe = Unit.Roe.FREE
	shooter.weapons.assign([DataDB.weapon(HARPOON)])
	shooter.magazines = {HARPOON: 1}
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	var t := _plot(foe)
	assert_true(_sim.unit_manager.issue_order(shooter, Order.attack(t, HARPOON)))
	SimClock.advance(20.0)
	for w: Weapon in _sim.weapon_manager.in_flight.duplicate():
		_sim.weapon_manager.defeat_weapon(w, "INTERCEPTED", foe)
	_keep_plot(foe, t.attack_due_s - SimClock.sim_time - 5.0)
	assert_eq(shooter.attack_track, t, "still taken to be on its way")
	_keep_plot(foe, 6.0)
	assert_eq(shooter.attack_track, t, "and given a moment")
	SimClock.advance(UnitManager.ATTACK_LAST_LOOK_S)
	assert_eq(shooter.attack_track, null)
	assert_true(shooter.attack_result.begins_with("Magazine"), shooter.attack_result)
	_close_sim()


func test_a_salvo_that_does_nothing_in_plain_sight_is_said_to() -> void:
	_open_sim()
	_ship(BURKE, "Watch", Vector2(4, 0))
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	SimClock.advance(3.0)
	var t := _sim.track_manager.find_track("BLUE", foe)
	round_due(t, HARPOON, SimClock.sim_time)
	t.attack_open = true
	SimClock.advance(TrackManager.UNOBSERVED_GRACE_S + 2.0)
	assert_eq(_events[-1][2]["note"], "salvo due, no effect seen")
	assert_true(Main.assessment_line(t, _events[-1][2], 0.0).ends_with("due, no effect seen"))
	assert_eq(DataDisplay.damage_text(t, 0.0), "attacked, no effect seen")
	_close_sim()


func test_an_unseen_salvo_reported_late_adds_nothing_to_a_hit_already_known() -> void:
	_open_sim()
	var boat := _ship("usn_ssn_virginia", "Boat", Vector2(300, 0))
	boat.depth_m = 120.0
	_sim.unit_manager.configure_submarine_comms("BLUE", true)
	var foe := _ship(FRIGATE, "Target", Vector2.ZERO, "RED")
	_sim.track_manager.observe_contact("BLUE", SensorContact.make(foe, foe.position, 0.3, 1.0, 1.0, 8.0, "sonar_active", boat), 0.0, 1.0)
	_sim.track_manager.enter_assessment("local:%d" % boat.id, _sim.track_manager.tracks_for(boat)[0], "unobserved", "weapon timing", "", "low", "", 5.0)
	var shared := _plot(foe)
	_sim.track_manager.enter_assessment("BLUE", shared, "hit", "lookout", "Watch", "high", "hit seen", 1.0)
	boat.depth_m = SubmarineComms.DEPTH_M
	_sim.track_manager.tick(21.0, 1.0)
	assert_true(_sim.track_manager._private_reports.is_empty())
	assert_eq([shared.assessment, shared.assessment_log.size()], ["hit", 1])
	_close_sim()


## A boat that only heard a ship go down reports it after a lookout has watched her sink.
func test_a_late_report_does_not_bring_back_a_contact_seen_destroyed() -> void:
	var root := SaveGame.root_override
	var main := _open_main()
	_sim = main.simulation
	_sim.ai_enabled = false
	var foe: Unit = _sim.unit_manager.get_faction_units("RED").filter(func(u: Unit) -> bool: return u.spec.domain == "surface")[0]
	for u: Unit in _sim.unit_manager.get_faction_units("BLUE"):
		u.position = foe.position + Vector2(60, 0)
	var boat := _ship("usn_ssn_virginia", "Boat", foe.position + Vector2(8, 0))
	boat.depth_m = 120.0
	boat.ordered_depth_m = 120.0
	_sim.unit_manager.configure_submarine_comms("BLUE", true)
	boat.comms_next_check_s = 1.0e6
	_plot(foe)
	_sim.track_manager.observe_contact("BLUE", SensorContact.make(foe, foe.position, 0.3, 1.0, 1.0, 8.0, "sonar_active", boat), SimClock.sim_time, 1.0)
	put_lookout_by(_sim, foe)
	_sink(foe)
	SimClock.advance(5.0)
	assert_eq([main._reported_kills.size(), main._reported_probable.size()], [1, 0])
	assert_eq(_sim.track_manager._private_reports.size(), 1, "she has it to tell")
	var lines := main._observed_effects.size()
	boat.depth_m = SubmarineComms.DEPTH_M
	boat.ordered_depth_m = SubmarineComms.DEPTH_M
	SimClock.advance(3.0)
	assert_true(_sim.track_manager._private_reports.is_empty(), "and has told it")
	assert_eq([main._reported_kills.size(), main._reported_probable.size()], [1, 0], "a confirmed kill stays one kill")
	assert_eq(main._observed_effects.size(), lines, "and nothing is said of it")
	_sim = null
	main.free()
	SaveGame.root_override = root


## A weaker report from earlier on leaves the plot, and so the board, as it stands. News that is old
## makes no flash.
func test_an_old_report_neither_clears_a_probable_loss_nor_flashes() -> void:
	var root := SaveGame.root_override
	var main := _open_main()
	_sim = main.simulation
	_sim.ai_enabled = false
	var foe: Unit = _sim.unit_manager.get_faction_units("RED").filter(func(u: Unit) -> bool: return u.spec.domain == "surface")[0]
	var t := _plot(foe)
	var tm := _sim.track_manager
	var now := SimClock.sim_time
	tm.enter_assessment("BLUE", t, "probable_loss", "radar", "Truxtun", "medium", "radar contact gone", now)
	tm.enter_assessment("BLUE", t, "possible", "sonar", "Boat", "low", "underwater explosion", now - 300.0, {"delayed": true})
	assert_eq([t.assessment, main._reported_probable.size()], ["probable_loss", 1])
	var flashes := main.map._effects.size()
	tm.enter_assessment("BLUE", t, "destroyed", "lookout", "Boat", "high", "seen to go down", now - 300.0, {"delayed": true})
	assert_eq([main.map._effects.size(), main._reported_probable.size(), main._reported_kills.size()], [flashes, 0, 1])
	_sim = null
	main.free()
	SaveGame.root_override = root


## Only a salvo every round of which was seen to fail needs no line when it is due, before and after a save.
func test_a_salvo_seen_to_fail_is_not_reported_twice() -> void:
	var root := SaveGame.root_override
	var main := _open_main()
	var own: Unit = main.simulation.unit_manager.get_engageable_units("BLUE")[0]
	var t := Track.new()
	t.id = "T1050"
	round_due(t, HARPOON, SimClock.sim_time)
	t.attack_rounds = 2
	var w := Weapon.new()
	w.spec = DataDB.weapon(HARPOON)
	w.faction = "BLUE"
	w.shooter = own
	w.target_track = t
	w.dead_reason = "INTERCEPTED"
	w.position = own.position + Vector2(1, 0)
	var due := {"time": 0.0, "state": "unobserved", "source": "weapon timing", "by": "", "confidence": "low", "note": "salvo due, result not observed"}
	main._on_own_round_resolved(w)
	main._on_assessment_changed("BLUE", t, due)
	assert_eq(main._observed_effects.size(), 1, "one round is still unaccounted for")
	main._on_own_round_resolved(w)
	var screen: Dictionary = bytes_to_var(var_to_bytes(main._capture_presentation()))
	assert_eq(Main.SavedPresentation.validate(screen), "")
	main._rounds_told.clear()
	main._restore_presentation(screen)
	main._on_assessment_changed("BLUE", t, due)
	assert_eq(main._observed_effects.size(), 1, "both were seen to fail, and that has been said")
	screen["rounds_told"] = {"T1050": {"launch": "noon", "count": 1}}
	assert_true(Main.SavedPresentation.validate(screen) != "")
	main.free()
	SaveGame.root_override = root
