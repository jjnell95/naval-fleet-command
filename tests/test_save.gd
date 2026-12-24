extends TestCase
## Saved engagements: a save taken mid-battle and loaded into a fresh simulation must carry on
## exactly as the uninterrupted battle did, tick for tick, with rounds in the air, salvoes queued,
## aircraft recovering, crews on temporary tasks and a scheduled event still to come. Compared as
## the bytes of the whole tactical state, not as "it loaded".

const CARRIER_WATCH := "res://data/scenarios/cold_war_03_carrier.json"
const PASSAGE := "res://data/scenarios/northern_passage.json"
const PLAN_FIXTURE := "res://tests/fixtures/ai_plan_carrier.json"
const IKE := "USS Dwight D. Eisenhower (CVN 69)"
const SAVE_AT := 989.75  # off the one- and two-second cycle boundaries, so every phase matters
const COMPARE_AT := 2460.0  # after the follow-on raid this seed draws
## Carrier Watch is saved before its follow-on event and again inside the first hostile volley.
## Evidence-based classification and launcher handling can put that volley after the event;
## both continuations must still reach exactly the same state, including queued rounds and
## Norwegian report tasking. Neither test depends on those distinct events coinciding.
const CONTINUATION_SEED := 13

var _sim: Simulation
var _scratch := "user://test-saves-%d" % OS.get_process_id()


func _fresh(path: String, seed: int) -> Simulation:
	SimClock.set_paused(true)
	_sim = Simulation.new()
	_sim.seed_override = seed
	(Engine.get_main_loop() as SceneTree).root.add_child(_sim)
	assert_true(_sim.load_scenario(path), path)
	return _sim


func _free() -> void:
	if _sim == null:
		return
	_sim.unit_manager.clear()
	_sim.free()
	_sim = null


func _unit(callsign: String) -> Unit:
	for u in _sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _bytes() -> PackedByteArray:
	return var_to_bytes(SimSnapshot.capture(_sim))


## The commander's orders before the save, the same in both runs: a CAP with relief and an ASW
## search off the carrier, an escort sent to look at the first contact (with `keep_looking`, at the
## next one each time a look ends), and one Tomcat recalled at `recall_at` so that it is on its way
## back to the deck when the save is taken. `each_tick` is the commander's standing rule, if any,
## applied after every step.
func _play_to_save_point(save_at := SAVE_AT, each_tick := Callable(), recall_at := 540.0, keep_looking := false) -> void:
	var cv := _unit(IKE)
	var escort := _unit("USS Spruance (DD 963)")
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.CAP, "cw90_f14a", 2, cv.position + Vector2(20, 60), 12.0, null, true))
	_sim.unit_manager.issue_order(cv, Order.air_mission(AirMission.Kind.ASW, "cw90_s3a", 1, cv.position + Vector2(-20, 20), 10.0))
	var investigated := false
	var recalled := false
	while SimClock.sim_time < save_at - 0.25:
		SimClock.advance(0.25)
		if each_tick.is_valid():
			each_tick.call()
		if not investigated or (keep_looking and escort.investigation_track == null and escort.attack_track == null):
			for t: Track in _sim.track_manager.tracks_for(escort):
				if UnitManager.investigation_rejection(escort, t) == "":
					investigated = _sim.unit_manager.issue_order(escort, Order.investigate(t))
					break
		if not recalled and SimClock.sim_time >= recall_at:
			var m: AirMission = _sim.air_mission_manager.active_missions("BLUE")[0]
			for a in m.aircraft:
				if a.airborne() and not a.returning:
					recalled = _sim.unit_manager.issue_order(a, Order.return_to_base(cv))
					break
	SimClock.advance(0.25)
	if each_tick.is_valid():
		each_tick.call()


func _write_and_read(snapshot: Dictionary) -> Dictionary:
	SaveGame.root_override = _scratch
	var path := SaveGame.slot_path("continuation")
	assert_eq(SaveGame.write(path, {"label": "test"}, {"simulation": snapshot}), "")
	var back := SaveGame.read(path)
	assert_eq(back.get("error", "?"), "")
	DirAccess.remove_absolute(path)
	return back["payload"]["simulation"]


func test_continuation_after_reload_matches_the_uninterrupted_battle() -> void:
	_fresh(CARRIER_WATCH, CONTINUATION_SEED)
	_play_to_save_point(SAVE_AT, Callable(), SAVE_AT - 61.75, true)
	assert_eq(SimClock.sim_time, SAVE_AT)
	assert_true(not _sim.completed_events.has("follow_on_raid"), "the first save precedes the triggered follow-on raid")
	var before_raid := _write_and_read(SimSnapshot.capture(_sim))
	var wm := _sim.weapon_manager
	# Also save during an actual enemy salvo, retaining the airborne/queued-shot assertions.
	while SimClock.sim_time < 2000.0:
		var attacking_carrier := wm.in_flight.any(func(w: Weapon) -> bool: return w.phase != Weapon.Phase.DEAD and w.faction == "RED" and w.target_track != null and w.target_track.truth == _unit(IKE))
		if attacking_carrier and not wm._pending.is_empty():
			break
		SimClock.advance(0.25)
	var volley_save_at := SimClock.sim_time
	# What the combat save has to carry, present at the moment it is taken.
	assert_true(wm.in_flight.any(func(w: Weapon) -> bool: return w.phase != Weapon.Phase.DEAD), "rounds airborne at the save")
	assert_true(not wm._pending.is_empty(), "shots queued on the launchers at the save")
	assert_true(_sim.unit_manager.units.any(func(u: Unit) -> bool: return u.alive and u.is_aircraft() and (u.returning or u.flight_state == Unit.FlightState.RECOVERING)), "an aircraft on its way back to the deck")
	assert_true(_sim.unit_manager.units.any(func(u: Unit) -> bool: return u.alive and (u.attack_track != null or u.investigation_track != null)), "a crew on a temporary task")
	assert_true(_sim.completed_events.has("cruiser_report") and _sim.mission_manager.objective("strike_slava") != null, "the contact report's tasking update is already in")
	assert_true(_sim.weapon_manager.in_flight.any(func(w: Weapon) -> bool: return w.phase != Weapon.Phase.DEAD and w.faction == "RED" and w.target_track != null and w.target_track.truth == _unit(IKE)), "the enemy's volley at the carrier is in the air")
	var latest := float(_sim.director.event("follow_on_raid")["latest_s"])
	assert_true(not _sim.air_mission_manager.active_missions("BLUE").is_empty(), "air missions flying")
	var saved := _write_and_read(SimSnapshot.capture(_sim))
	SimClock.advance(COMPARE_AT - volley_save_at)
	var expected := _bytes()
	var expected_result := _sim.mission_manager.result
	assert_true(_sim.completed_events.has("follow_on_raid"), "the uninterrupted battle saw the raid")
	assert_true(float(_sim.completed_events["follow_on_raid"]) < latest, "sent by RED's plot of the carrier, not by its latest time")
	assert_true(_sim.mission_manager.objective("strike_slava") != null, "the report added its bonus task")
	_free()
	# A different seed: the restore must replace every random stream, not continue this one's.
	_fresh(CARRIER_WATCH, 999)
	assert_eq(_sim.restore_snapshot(saved), "")
	assert_eq(SimClock.sim_time, volley_save_at, "the clock resumes at the saved tick")
	assert_true(_sim.mission_manager.objective("strike_slava") != null, "the tasking change received before the save is made again on restore")
	SimClock.advance(COMPARE_AT - volley_save_at)
	var got := _bytes()
	assert_true(_sim.completed_events.has("follow_on_raid"), "the triggered raid still arrives after a reload")
	assert_true(float(_sim.completed_events["follow_on_raid"]) < latest, "on the same trigger")
	assert_true(_sim.mission_manager.objective("strike_slava") != null, "the tasking update is made after a reload")
	assert_eq(_sim.mission_manager.result, expected_result)
	if got != expected:
		failures.append("continuation differs: %s" % _first_difference(bytes_to_var(expected), bytes_to_var(got), ""))
	_free()

	# The earlier save must recreate the trigger itself as well as its later consequences.
	_fresh(CARRIER_WATCH, 5)
	assert_eq(_sim.restore_snapshot(before_raid), "")
	assert_true(not _sim.completed_events.has("follow_on_raid"))
	SimClock.advance(COMPARE_AT - SAVE_AT)
	got = _bytes()
	assert_true(_sim.completed_events.has("follow_on_raid"), "the pending event fires after the earlier save resumes")
	if got != expected:
		failures.append("continuation across raid trigger differs: %s" % _first_difference(bytes_to_var(expected), bytes_to_var(got), ""))
	_free()


## Both sides fighting through Northern Passage, saved after hits have been taken, so the damage
## stream has moved on from its seed and fires and flooding are being fought at the save.
func test_continuation_after_damage_matches_the_uninterrupted_battle() -> void:
	# A seed whose battle draws blood early: under seed 31 the Gorshkov answers the first volley
	# and runs, and nothing is hit inside the bound.
	_fresh(PASSAGE, 13)
	_sim.ai_plays_player = true
	_sim._build_ai()
	var untouched := RandomNumberGenerator.new()
	untouched.seed = Damage.rng.seed
	# Seeker geometry, evidence and launcher arcs change the first-impact time. Save the
	# battle's actual first damage state, with a strict scenario-time bound, rather than a
	# timestamp that can precede all damage. The continuation comparison remains byte-exact.
	while SimClock.sim_time < 1500.0 and Damage.rng.state == untouched.state:
		SimClock.advance(1.0)
	SimClock.advance(0.75)
	assert_true(Damage.rng.state != untouched.state, "damage has been rolled before the save")
	assert_eq(_sim.mission_manager.result, MissionManager.Result.RUNNING, "still being fought at the save")
	var saved := _write_and_read(SimSnapshot.capture(_sim))
	SimClock.advance(300.0)
	var expected := _bytes()
	_free()
	_fresh(PASSAGE, 5)
	assert_eq(_sim.restore_snapshot(saved), "")
	SimClock.advance(300.0)
	var got := _bytes()
	if got != expected:
		failures.append("continuation differs: %s" % _first_difference(bytes_to_var(expected), bytes_to_var(got), ""))
	_free()


## An opposing force pursuing a mission plan (tests/fixtures/ai_plan_carrier.json), saved twice:
## while its scout is still looking, so the reload crosses the moment the carrier is classified and
## the strike's weapons-free window; and in the first volley, with rounds flying and queued, so it
## crosses the shared assessment that holds every striker. Each must carry on as if never saved.
func test_continuation_of_an_enemy_mission_plan_matches_the_uninterrupted_battle() -> void:
	_fresh(PLAN_FIXTURE, 11)
	var plan: AIPlan = _sim.ai_controllers["RED"].plans[0]
	SimClock.advance(150.75)
	assert_eq(plan.phase, AIPlan.Phase.RECON, "the scout is looking at the first save")
	assert_true(_unit("Backfire Scout").airborne())
	var searching := _write_and_read(SimSnapshot.capture(_sim))
	# The second save is inside the first volley, whenever this seed's strike comes: before the
	# 900 s comparison or after it. The uninterrupted battle is read at both times in order.
	var expected_found := PackedByteArray()
	var found := [-1, false]  # the plan's phase and weapons release at 900 s
	while plan.salvos == 0 and SimClock.sim_time < 3000.0:
		SimClock.advance(0.25)
		if is_equal_approx(SimClock.sim_time, 900.0):
			expected_found = _bytes()
			found = [plan.phase, plan.weapons_free]
	SimClock.advance(2.75)  # off the one- and two-second cycle boundaries
	var at := SimClock.sim_time
	assert_true(plan.salvos > 0, "the strike has fired by the second save")
	var volley := ""  # the contact whose volley is open at the save
	for id: String in plan.volley_until:
		if at < float(plan.volley_until[id]):
			volley = id
	assert_true(volley != "", "the volley is still open")
	assert_true(not _sim.weapon_manager._pending.is_empty() or not _sim.weapon_manager.in_flight.is_empty(), "rounds on the way")
	var progress := [plan.salvos, plan.weapons_free]
	var striking := SimSnapshot.capture(_sim)
	var expected_struck := PackedByteArray()
	if expected_found.is_empty():
		SimClock.advance(900.0 - SimClock.sim_time)
		expected_found = _bytes()
		found = [plan.phase, plan.weapons_free]
	assert_eq(found[0], AIPlan.Phase.ATTACK, "the carrier was found and the window has run")
	assert_true(found[1])
	assert_true(at + 500.0 >= SimClock.sim_time, "the volley's continuation ends after the search's")
	SimClock.advance(at + 500.0 - SimClock.sim_time)
	expected_struck = _bytes()
	_free()
	_fresh(PLAN_FIXTURE, 999)
	assert_eq(_sim.restore_snapshot(searching), "")
	plan = _sim.ai_controllers["RED"].plans[0]
	assert_eq(plan.phase, AIPlan.Phase.RECON)
	assert_true(plan.members.has(_unit("Otlichny")) and plan.members.has(_unit("Backfire Scout")), "members come back as the units in the list")
	SimClock.advance(900.0 - 150.75)
	var got := _bytes()
	if got != expected_found:
		failures.append("continuation from the search differs: %s" % _first_difference(bytes_to_var(expected_found), bytes_to_var(got), ""))
	_free()
	_fresh(PLAN_FIXTURE, 5)
	assert_eq(_sim.restore_snapshot(striking), "")
	plan = _sim.ai_controllers["RED"].plans[0]
	assert_true(_sim.track_manager.get_tracks("RED").has(plan.target), "the plan's target is the track in its side's own picture")
	assert_eq([plan.salvos, plan.weapons_free], progress, "the strike's progress comes back")
	assert_true(not plan.assessing(volley, at) and plan.assessing(volley, at + AIPlan.VOLLEY_S + 1.0), "the open volley, and the shared assessment after it")
	SimClock.advance(500.0)
	got = _bytes()
	if got != expected_struck:
		failures.append("continuation from the volley differs: %s" % _first_difference(bytes_to_var(expected_struck), bytes_to_var(got), ""))
	_free()


## Two coordinated attacks by Northern Passage's escorts, saved while the first waits out its shared
## look between volleys and the second has rounds queued on the launcher and rounds in the air. The
## reloaded battle must spend, wait and end each attack exactly as the uninterrupted one does.
func test_continuation_through_group_attacks_matches_the_uninterrupted_battle() -> void:
	_fresh(PASSAGE, 31)
	var truxtun := _unit("USS Truxtun (DDG 103)")
	var amundsen := _unit("HNoMS Roald Amundsen (F 311)")
	# This save-mechanics fixture controls opposing ROE while reconnaissance establishes
	# genuine reports. It does not fabricate identities, fixes, damage or weapons in flight.
	for u: Unit in _sim.unit_manager.get_faction_units("RED"):
		assert_true(_sim.unit_manager.issue_order(u, Order.set_roe(Unit.Roe.HOLD)))
	var gam := _sim.group_attack_manager
	var wm := _sim.weapon_manager
	# A silent combatant needs reconnaissance; elapsed radar time no longer reveals its type.
	assert_true(_sim.unit_manager.issue_order(truxtun, Order.launch_aircraft("usn_helo_mh60r")))
	var helo: Unit = null
	for u: Unit in _sim.unit_manager.units:
		if u.faction == "BLUE" and u.is_aircraft():
			helo = u
			break
	var recon_ordered := false
	var contacts: Array[Track] = []
	while contacts.size() < 2 and SimClock.sim_time < 1500.0:
		SimClock.advance(0.25)
		if helo != null and helo.airborne() and not recon_ordered:
			recon_ordered = _sim.unit_manager.issue_order(helo, Order.move(Vector2(29, -3)))
		contacts.assign(_sim.track_manager.tracks_for(truxtun).filter(func(t: Track) -> bool:
			return t.domain == "surface" and t.identity == "HOSTILE" and t.status == Track.Status.ACTIVE and UnitManager.attack_rejection(truxtun, t) == "" and UnitManager.attack_rejection(amundsen, t) == ""))
	assert_eq(contacts.size(), 2, "reconnaissance identifies both opposing warships")
	if contacts.size() < 2:
		_free()
		return
	# One round a volley: two that both arrive sink this target, and the save needs a look pending.
	var first := Order.group_attack([truxtun, amundsen], [contacts[0]], 4, 1)
	assert_true(_sim.unit_manager.issue_order(truxtun, first), first.receipt)
	var looking: GroupAttack = gam.groups[-1]
	while looking.target_assess_until[0] < 0.0 and looking.active and SimClock.sim_time < 1800.0:
		SimClock.advance(0.25)
	SimClock.advance(3.0)
	var second := Order.group_attack([truxtun, amundsen], [contacts[1]], 6)
	assert_true(_sim.unit_manager.issue_order(amundsen, second), second.receipt)
	var rippling: GroupAttack = gam.groups[-1]
	SimClock.advance(1.75)
	# What the save has to carry, present at the moment it is taken, off the group cycle's boundary.
	assert_true(gam._accum > 0.0, "the group cycle is part way through")
	assert_true(looking.active and looking.target_assess_until[0] > SimClock.sim_time, "a shared look pending")
	assert_true(wm.group_rounds(rippling.id, "", true) > 0, "group rounds queued on a launcher")
	assert_true(wm.group_rounds(rippling.id) > wm.group_rounds(rippling.id, "", true), "group rounds in the air")
	var looked_after := looking.fired_total
	var saved := _write_and_read(SimSnapshot.capture(_sim))
	var save_at := SimClock.sim_time
	SimClock.advance(400.0)
	assert_true(looking.fired_total > looked_after, "the first attack fired again after its look")
	var expected := _bytes()
	_free()
	_fresh(PASSAGE, 5)
	assert_eq(_sim.restore_snapshot(saved), "")
	assert_eq(SimClock.sim_time, save_at)
	gam = _sim.group_attack_manager
	assert_eq(gam.groups.size(), 2, "both attacks come back")
	if gam.groups.size() == 2:
		assert_true(gam.groups[0].target_assess_until[0] > SimClock.sim_time, "still looking")
		assert_true(_sim.weapon_manager.group_rounds(gam.groups[1].id, "", true) > 0, "still rippling")
		assert_true(gam.groups[0].members[0] == _unit("USS Truxtun (DDG 103)"), "members are the restored units themselves")
		assert_true(gam.overlapping("BLUE", [_unit("USS Truxtun (DDG 103)")], [gam.groups[1].targets[0]]) == gam.groups[1], "a restored attack still holds its platforms and contact")
	SimClock.advance(400.0)
	var got := _bytes()
	if got != expected:
		failures.append("continuation differs: %s" % _first_difference(bytes_to_var(expected), bytes_to_var(got), ""))
	_free()


func test_air_patrol_reloads_the_buoy_field_and_continues_with_the_same_drops() -> void:
	_fresh("res://data/scenarios/training_asw.json", 31)
	# An empty patrol leg keeps the crew laying the field instead of pursuing the exercise boat.
	_unit("Exercise Submarine").position = Vector2(-25, 0)
	var a := _unit("Seahawk Practice")
	a.patrol_route = [a.position, Vector2(20, 0)]
	_sim.ai_plays_player = true
	_sim._build_ai(false)
	SimClock.advance(2.25)
	var saved := _write_and_read(SimSnapshot.capture(_sim))
	assert_eq(saved.sonobuoys.size(), 1)
	var controller: AIController = _sim.ai_controllers["BLUE"]
	assert_true(controller._board(a).has("last_buoy_position"))
	SimClock.advance(260.0)
	assert_true(_sim.aviation_manager.sonobuoys.size() >= 2, "the saved patrol extends the field")
	var expected := _bytes()
	assert_eq(_sim.restore_snapshot(saved), "")
	SimClock.advance(260.0)
	assert_true(_bytes() == expected, "same ids, settings, AI orders and deployment times")
	for key in ["position", "expires_at", "id"]:
		var broken := saved.duplicate(true)
		broken.sonobuoys[0][key] = {"position": Vector2.INF, "expires_at": NAN, "id": saved.managers.AviationManager._next_buoy_id}[key]
		assert_true(_sim.restore_snapshot(broken).contains("sonobuoy"), key)
		assert_true(_bytes() == expected, "a damaged listener leaves the running patrol intact")
	_free()


func test_restore_into_the_same_simulation_is_an_identity() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(612.75)  # off the one- and two-second cycle boundaries
	var first := SimSnapshot.capture(_sim)
	assert_eq(_sim.restore_snapshot(first), "")
	assert_true(var_to_bytes(SimSnapshot.capture(_sim)) == var_to_bytes(first), "captured again, nothing changed")
	_free()


## A snapshot kept in memory (never written out) stays what it was when it was taken. A track's
## observation window is a packed array, which a Variant shares rather than copies; held by
## reference, the snapshot went on changing with the battle, and a restored battle wrote back
## into it, so loading it a second time gave a different engagement.
func test_a_snapshot_held_in_memory_does_not_change_with_the_battle() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(120.0)
	var snapshot := SimSnapshot.capture(_sim)
	var taken := var_to_bytes(snapshot)
	SimClock.advance(30.0)
	assert_true(var_to_bytes(snapshot) == taken, "unchanged by the battle going on")
	assert_eq(_sim.restore_snapshot(snapshot), "")
	SimClock.advance(30.0)
	assert_true(var_to_bytes(snapshot) == taken, "unchanged by the restored battle going on")
	_free()


func test_restore_emits_no_simulation_events() -> void:
	_fresh(CARRIER_WATCH, 31)
	SimClock.advance(400.0)
	var snapshot := SimSnapshot.capture(_sim)
	var heard := []
	_sim.track_manager.track_added.connect(func(_f: String, _t: Track) -> void: heard.append("track"))
	_sim.threat_manager.threat_detected.connect(func(_f: String, _w: Weapon) -> void: heard.append("threat"))
	_sim.unit_manager.unit_added.connect(func(_u: Unit) -> void: heard.append("unit"))
	_sim.aviation_manager.aircraft_launched.connect(func(_a: Unit, _p: Unit) -> void: heard.append("launch"))
	assert_eq(_sim.restore_snapshot(snapshot), "")
	assert_eq(heard, [], "nothing is detected, added or launched a second time")
	_free()


func test_references_come_back_as_the_same_objects() -> void:
	_fresh(CARRIER_WATCH, 31)
	_play_to_save_point()
	assert_eq(_sim.restore_snapshot(SimSnapshot.capture(_sim)), "")
	var by_id := {}
	for u in _sim.unit_manager.units:
		by_id[u.id] = u
	for u in _sim.unit_manager.units:
		if u.home != null:
			assert_true(by_id[u.home.id] == u.home, "%s home is the unit in the list" % u.callsign)
			assert_true(u.home.embarked.has(u) or not u.alive, "%s is in its home's air wing" % u.callsign)
		if u.attack_track != null:
			var held := false
			for list: Array in _sim.track_manager._tracks.values():
				held = held or list.has(u.attack_track)
			assert_true(held or u.attack_track.status == Track.Status.LOST, "an attack follows the plotted track object itself")
	for w: Weapon in _sim.weapon_manager.in_flight:
		if w.shooter != null:
			assert_true(by_id[w.shooter.id] == w.shooter)
	for m: AirMission in _sim.air_mission_manager.missions:
		for a in m.aircraft:
			assert_true(_sim.air_mission_manager.mission_for(a) == m, "mission ownership survives")
	_free()


func test_stale_attack_grace_period_survives_a_reload_and_older_saves_default_safely() -> void:
	_fresh(PASSAGE, 31)
	var shooter := _unit("USS Truxtun (DDG 103)")
	var t := Track.new()
	t.id = "T9998"
	t.owner_faction = "BLUE"
	t.domain = "surface"
	t.identity = "HOSTILE"
	t.status = Track.Status.STALE
	t.position = shooter.position + Vector2(0, 200)
	_sim.track_manager._tracks["BLUE"] = [t]
	assert_true(_sim.unit_manager.issue_order(shooter, Order.attack(t)))
	_sim.unit_manager._step_attack(shooter, UnitManager.ATTACK_STALE_S - 1.0)
	var saved := SimSnapshot.capture(_sim)
	assert_eq(_sim.restore_snapshot(saved), "")
	shooter = _unit("USS Truxtun (DDG 103)")
	assert_near(shooter.attack_stale_s, UnitManager.ATTACK_STALE_S - 1.0, 0.001)
	_sim.unit_manager._step_attack(shooter, 2.0)
	assert_eq(shooter.attack_result, "Contact stale: no fresh plot to fire on")
	for record: Dictionary in saved["units"]:
		record.erase("attack_stale_s")
	assert_eq(_sim.restore_snapshot(saved), "")
	shooter = _unit("USS Truxtun (DDG 103)")
	assert_eq(shooter.attack_stale_s, 0.0, "older saves have a full grace period")
	assert_true(shooter.attack_track != null)
	_free()


func test_the_sea_floor_cache_survives_a_reload() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(300.0)
	var before := {}
	for u in _sim.unit_manager.units:
		before[u.id] = [u.bottom_depth_m, u.bottom_sampled_at, u.bottom_generation == Bathymetry.generation]
	assert_eq(_sim.restore_snapshot(SimSnapshot.capture(_sim)), "")
	for u in _sim.unit_manager.units:
		var b: Array = before[u.id]
		assert_eq([u.bottom_depth_m, u.bottom_sampled_at, u.bottom_generation == Bathymetry.generation], b, u.callsign)
	_free()


func test_damaged_foreign_and_newer_saves_are_refused_and_the_battle_is_untouched() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(200.0)
	var good := SimSnapshot.capture(_sim)
	var units_before := _sim.unit_manager.units.size()
	var time_before := SimClock.sim_time
	var cases := {
		"not a dictionary": [[], "Not a saved engagement"],
		"foreign format": [{"format": "something else"}, "Not a saved engagement (unknown format)"],
	}
	var newer := good.duplicate(true)
	newer["version"] = SimSnapshot.VERSION + 1
	cases["newer"] = [newer, "Saved by a newer version of the game"]
	var tampered := good.duplicate(true)
	tampered["scenario"]["name"] = "SOMETHING ELSE"
	cases["damaged"] = [tampered, "Saved engagement is damaged"]
	var unknown := good.duplicate(true)
	unknown["units"][0]["spec"] = {"$p": "no_such_platform"}
	cases["unknown platform"] = [unknown, "Saved engagement uses platform 'no_such_platform'"]
	var incomplete := good.duplicate(true)
	incomplete.erase("weapons")
	cases["incomplete"] = [incomplete, "Saved engagement is incomplete"]
	# Structural damage that passed earlier checks and stopped a restore half-way.
	var garbage := good.duplicate(true)
	garbage["units"][3] = "garbage"
	cases["garbage record"] = [garbage, "Saved engagement is damaged (a record in units)"]
	var dangling := good.duplicate(true)
	dangling["units"][0]["formation_leader"] = {"$u": 999}
	cases["dangling unit"] = [dangling, "Saved engagement is damaged (unit 999 missing)"]
	var lost_track := good.duplicate(true)
	lost_track["managers"]["TrackManager"]["_tracks"]["BLUE"] = [{"$t": 100000}]
	cases["dangling track"] = [lost_track, "Saved engagement is damaged (track 100000 missing)"]
	var twin := good.duplicate(true)
	twin["units"][1]["id"] = twin["units"][0]["id"]
	cases["duplicate id"] = [twin, "Saved engagement is damaged (two units"]
	var bad_stream := good.duplicate(true)
	bad_stream["rng"]["damage"] = ["x"]
	cases["random stream"] = [bad_stream, "Saved engagement is damaged (random stream damage)"]
	var nested := good.duplicate(true)
	nested["units"][0]["other"] = [[{"$p": "unknown_in_nested_array"}]]
	cases["nested reference"] = [nested, "Saved engagement uses platform 'unknown_in_nested_array'"]
	var object_key := good.duplicate(true)
	object_key["units"][0]["other"] = [{RefCounted.new(): 5}]
	cases["object key"] = [object_key, "Saved engagement uses an object reference"]
	var broken_version := good.duplicate(true)
	broken_version["version"] = []
	cases["broken version"] = [broken_version, "Saved engagement is damaged (version)"]
	var broken_errors := good.duplicate(true)
	broken_errors["errors"] = {}
	cases["broken errors"] = [broken_errors, "Saved engagement is damaged (errors)"]
	var broken_result := good.duplicate(true)
	broken_result["managers"]["MissionManager"]["result"] = {}
	cases["broken result"] = [broken_result, "Saved engagement is damaged (mission result)"]
	for name: String in cases:
		var why := _sim.restore_snapshot(cases[name][0])
		assert_eq(_sim.restore_snapshot(SimSnapshot.Checked.new(cases[name][0])), why, name)
		assert_true(why.begins_with(str(cases[name][1])), "%s: %s" % [name, why])
		assert_eq(_sim.unit_manager.units.size(), units_before, name)
		assert_eq(SimClock.sim_time, time_before, name)
	_free()


func test_failed_replacement_and_interrupted_publish_preserve_the_previous_save() -> void:
	SaveGame.root_override = _scratch.path_join("replacement")
	var path := SaveGame.slot_path(SaveGame.QUICKSAVE)
	var first := {"simulation": {"step": 1}}
	var second := {"simulation": {"step": 2}}
	assert_eq(SaveGame.write(path, {"label": "first"}, first), "")
	var strategies := [true] if OS.has_feature("windows") else [false, true]
	for protect_existing: bool in strategies:
		# The staged file disappeared before the final rename.
		assert_true(SaveGame.StagedFile.publish(path + ".missing", path, protect_existing) != OK)
		assert_eq(SaveGame.read(path).get("payload"), first)
	# Recreate the on-disk state of a process interrupted between the two Windows renames.
	assert_eq(DirAccess.rename_absolute(path, path + SaveGame.PREVIOUS), OK)
	var surviving := SaveGame.slot_path(SaveGame.QUICKSAVE)
	assert_true(FileAccess.file_exists(surviving), "the quickload shortcut can still find the slot")
	assert_eq(SaveGame.read(path).get("payload"), first)
	assert_eq(SaveGame.read_header(path).get("label"), "first")
	var listed := SaveGame.list_saves()
	assert_eq(listed.size(), 1)
	if not listed.is_empty():
		assert_eq(listed[0]["slot"], SaveGame.QUICKSAVE)
		assert_eq(SaveGame.read(listed[0]["path"]).get("payload"), first)
	assert_eq(SaveGame.write(surviving, {"label": "second"}, second), "")
	assert_eq(SaveGame.read(path).get("payload"), second)
	assert_true(not FileAccess.file_exists(path + SaveGame.PREVIOUS))
	assert_eq(SaveGame.write(path, {"label": "first"}, first), "")
	assert_eq(SaveGame.read(path).get("payload"), first)
	assert_eq(DirAccess.rename_absolute(path, path + SaveGame.PREVIOUS), OK)
	SaveGame.remove(SaveGame.slot_path(SaveGame.QUICKSAVE))
	assert_true(SaveGame.list_saves().is_empty())
	DirAccess.remove_absolute(SaveGame.root())
	SaveGame.root_override = ""


func test_save_files_reject_garbage_and_stay_in_their_own_storage() -> void:
	SaveGame.root_override = _scratch
	DirAccess.make_dir_recursive_absolute(_scratch)
	var junk := _scratch.path_join("junk." + SaveGame.EXTENSION)
	var f := FileAccess.open(junk, FileAccess.WRITE)
	f.store_string("not a save at all")
	f.close()
	assert_true(not str(SaveGame.read(junk)["error"]).is_empty(), "plain text is not a save")
	assert_eq(SaveGame.read(_scratch.path_join("missing." + SaveGame.EXTENSION))["error"], "No saved engagement there")
	DirAccess.remove_absolute(junk)
	assert_true(SaveGame.root().begins_with("user://test-saves"), "tests never write to a player's saves")
	# Autosaves keep a bounded history.
	for i in SaveGame.AUTOSAVE_KEEP + 3:
		var slot := SaveGame.next_autosave_slot()
		assert_eq(SaveGame.write(SaveGame.slot_path(slot), {"serial": SaveGame.next_serial(), "label": slot}, {"simulation": {}}), "")
		SaveGame.prune_autosaves()
	var autos := SaveGame.list_saves().filter(func(h: Dictionary) -> bool: return str(h["slot"]).begins_with(SaveGame.AUTOSAVE_PREFIX))
	assert_eq(autos.size(), SaveGame.AUTOSAVE_KEEP, "only the newest autosaves are kept")
	assert_eq(str(autos[0]["slot"]), SaveGame.AUTOSAVE_PREFIX + str(SaveGame.AUTOSAVE_KEEP + 3), "newest first")
	for h in SaveGame.list_saves():
		DirAccess.remove_absolute(str(h["path"]))
	DirAccess.remove_absolute(_scratch)
	SaveGame.root_override = ""


## Bytes changed on disk inside a well-formed compressed stream must not load as a different
## battle: the header carries a checksum of the engagement.
func test_a_save_damaged_on_disk_never_loads_as_a_different_battle() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(120.0)
	SaveGame.root_override = _scratch
	var path := SaveGame.slot_path("flipped")
	assert_eq(SaveGame.write(path, {"label": "test"}, {"simulation": SimSnapshot.capture(_sim)}), "")
	var original := var_to_bytes(SaveGame.read(path)["payload"])
	var raw := FileAccess.get_file_as_bytes(path)
	var accepted_changed := 0
	var refused := 0
	for i in 60:
		var damaged := raw.duplicate()
		var at := 8 + int(float(i) / 60.0 * float(raw.size() - 9))
		damaged[at] = damaged[at] ^ 0x5A
		var copy := FileAccess.open(path, FileAccess.WRITE)
		copy.store_buffer(damaged)
		copy.close()
		var back := SaveGame.read(path)
		if str(back.get("error", "")) != "":
			refused += 1
		elif var_to_bytes(back["payload"]) != original:
			accepted_changed += 1
	assert_eq(accepted_changed, 0, "no damaged file loads as a different battle")
	assert_true(refused > 0)
	# Cut short anywhere, including inside the magic and the checksum, or emptied: refused.
	for keep in [0, 3, 15, 40, raw.size() / 2, raw.size() - 1]:
		var short := FileAccess.open(path, FileAccess.WRITE)
		short.store_buffer(raw.slice(0, keep))
		short.close()
		assert_true(str(SaveGame.read(path).get("error", "")) != "", "a file cut to %d bytes is refused" % keep)
		assert_true(SaveGame.read_header(path).is_empty(), "and is not listed")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(_scratch)
	SaveGame.root_override = ""
	_free()


## Loading from the list can happen over any operation, or none: the save brings its own world.
func test_a_save_restores_over_a_different_operation() -> void:
	_fresh(PASSAGE, 31)
	SimClock.advance(300.75)
	var saved := _write_and_read(SimSnapshot.capture(_sim))
	SimClock.advance(120.0)
	var expected := _bytes()
	_free()
	_fresh(CARRIER_WATCH, 7)
	SimClock.advance(50.0)
	assert_eq(_sim.restore_snapshot(saved), "")
	assert_eq(_sim.scenario_name, str(saved["scenario"].get("name", "")))
	SimClock.advance(120.0)
	var got := _bytes()
	if got != expected:
		failures.append("restored over another operation, the battle differs: %s" % _first_difference(bytes_to_var(expected), bytes_to_var(got), ""))
	_free()


## Every script variable on the saved classes is either saved or listed as transient with a
## reason, so state added later cannot silently fall out of a save.
func test_every_simulation_field_is_saved_or_declared_transient() -> void:
	_fresh(CARRIER_WATCH, 31)
	for pair: Array in [[Unit.new(), SimSnapshot.UNIT_SKIP], [Track.new(), SimSnapshot.TRACK_SKIP], [Weapon.new(), SimSnapshot.WEAPON_SKIP], [AirMission.new(), SimSnapshot.MISSION_SKIP], [Sonobuoy.new(), SimSnapshot.BUOY_SKIP], [AIPlan.new(), SimSnapshot.PLAN_SKIP], [ThreatReport.new(), SimSnapshot.THREAT_SKIP], [GroupAttack.new(), SimSnapshot.GROUP_SKIP]]:
		# Reflective classes: everything is saved except what the skip list names, and the skip
		# list names only real fields.
		var names := SimSnapshot.script_variables(pair[0])
		for skipped: String in (pair[1] as Dictionary):
			assert_true(names.has(skipped), "%s skip list names a field that exists" % skipped)
	var managers: Array = [_sim.unit_manager, _sim.track_manager, _sim.sensor_manager, _sim.threat_manager, _sim.weapon_manager, _sim.aviation_manager, _sim.air_mission_manager, _sim.group_attack_manager, _sim.mission_manager, _sim.director]
	managers.append_array(_sim.ai_controllers.values())
	for node: Object in managers:
		var name: String = node.get_script().get_global_name()
		var saved: Array = SimSnapshot.MANAGER_FIELDS.get(name, [])
		var transient: Array = SimSnapshot.MANAGER_TRANSIENT.get(name, [])
		for field: String in SimSnapshot.script_variables(node):
			assert_true(saved.has(field) or transient.has(field), "%s.%s is neither saved nor declared transient" % [name, field])
	_free()


## Legacy M36 Classic, now Custom: preserve auto-attack after identification and manual SAMs
## across a saved battle. Today's Classic defaults must never rewrite these stored rules.
func _classic_doctrine() -> void:
	var um := _sim.unit_manager
	um.set_engage_on_hostile_id("BLUE", true)
	for u in um.get_faction_units("BLUE"):
		assert_true(um.issue_order(u, Order.set_air_defence_mode(false)), u.callsign)


## The commander's rule under manual missile defence, the same in both runs: each inbound round
## the side holds that no ship has been ordered to engage goes to the ship it is closing on, or
## failing that to the first ship of the force that can take it.
func _intercept_inbound() -> void:
	var um := _sim.unit_manager
	for entry: Dictionary in AirDefence.inbound_threats(um, _sim.threat_manager, "BLUE"):
		var w: Weapon = entry["weapon"]
		if not w.intercept_cleared.is_empty():
			continue
		var ships: Array = [entry["target"]]
		ships.append_array(um.get_faction_units("BLUE"))
		for u: Unit in ships:
			if AirDefence.intercept_rejection(u) == "" and AirDefence.threat_rejection(u, _sim.threat_manager.report_on(u, w), _sim.threat_manager) == "" and um.issue_order(u, Order.intercept(w)):
				break


func _play_classic(seconds: float) -> void:
	var until := SimClock.sim_time + seconds
	while SimClock.sim_time < until - 1e-6:
		SimClock.advance(0.25)
		_intercept_inbound()


## A manual defensive command has reached a launcher and both rounds are still airborne.
func _manual_interception_active() -> bool:
	for w: Weapon in _sim.weapon_manager.in_flight:
		if w.phase == Weapon.Phase.DEAD or w.faction != "BLUE" or w.intercept_target == null:
			continue
		var target := w.intercept_target
		if target.phase != Weapon.Phase.DEAD and not target.intercept_cleared.is_empty():
			return true
	return false


## The Classic options in play across a reload. Saved twice in the same battle: once while the
## escort's look is still running, so its hostile identification becomes the crew's attack only
## after the reload; once with a round the commander ordered intercepted still in the air, the
## ship's SAMs on it and every other ship holding its own. Each continuation must match the
## uninterrupted battle tick for tick.
func test_continuation_under_classic_options_matches_the_uninterrupted_battle() -> void:
	# Sensor evidence and economical patrol profiles change when the raid is detected. Take
	# the defensive save on an actual manually cleared interception, not a historical second.
	for looking: bool in [true, false]:
		_fresh(CARRIER_WATCH, 31)
		_classic_doctrine()
		_play_to_save_point(200.75 if looking else 600.75, _intercept_inbound)
		if not looking:
			while SimClock.sim_time < 2700.0 and not _manual_interception_active():
				_play_classic(0.25)
		var save_at := SimClock.sim_time
		var escort := _unit("USS Spruance (DD 963)")
		if looking:
			assert_true(escort.investigation_track != null and escort.attack_track == null, "the escort is still looking at the save")
		else:
			var cleared := _sim.weapon_manager.in_flight.filter(func(w: Weapon) -> bool: return w.phase != Weapon.Phase.DEAD and not w.intercept_cleared.is_empty())
			assert_true(not cleared.is_empty(), "a round the commander ordered intercepted is in the air at the save")
			assert_true(_sim.weapon_manager.in_flight.any(func(w: Weapon) -> bool: return w.phase != Weapon.Phase.DEAD and w.faction == "BLUE" and cleared.has(w.intercept_target)), "with our SAMs on it")
		var saved := _write_and_read(SimSnapshot.capture(_sim))
		_play_classic(400.0)
		var expected := _bytes()
		_free()
		_fresh(CARRIER_WATCH, 999)
		assert_eq(_sim.restore_snapshot(saved), "")
		assert_eq(_sim.unit_manager.engage_on_hostile_id, {"BLUE": true}, "the side still engages what it identifies")
		assert_true(_sim.unit_manager.get_faction_units("BLUE").all(func(u: Unit) -> bool: return not u.auto_air_defence), "its ships are still on manual missile defence")
		assert_true(_sim.unit_manager.get_faction_units("RED").all(func(u: Unit) -> bool: return u.auto_air_defence), "the other side still defends itself")
		var crew_attacks: Array = []
		_sim.unit_manager.order_issued.connect(func(u: Unit, o: Order) -> void:
			if o.type == Order.Type.ATTACK and o.origin == "crew" and u.callsign == "USS Spruance (DD 963)":
				crew_attacks.append(SimClock.sim_time))
		_play_classic(400.0)
		if looking:
			assert_true(not crew_attacks.is_empty(), "the identification became the crew's attack after the reload")
		var got := _bytes()
		if got != expected:
			failures.append("Classic continuation from %.2f s differs: %s" % [save_at, _first_difference(bytes_to_var(expected), bytes_to_var(got), "")])
		_free()
	DirAccess.remove_absolute(_scratch)
	SaveGame.root_override = ""


## The options an engagement is fought under travel in its save, with its header naming them.
func test_a_save_carries_the_gameplay_options_it_was_played_under() -> void:
	SaveGame.root_override = _scratch
	var path := SaveGame.slot_path("options")
	var classic := GameOptions.classic()
	assert_eq(SaveGame.write(path, {"label": "test", "gameplay": classic.label()}, {"simulation": {}, "presentation": {"options": classic.to_dict()}}), "")
	assert_eq(str(SaveGame.read_header(path).get("gameplay", "")), "CLASSIC 8×")
	var back := SaveGame.read(path)
	DirAccess.remove_absolute(path)
	assert_eq(back.get("error", "?"), "")
	var restored := GameOptions.from_dict(back["payload"]["presentation"]["options"])
	assert_true(restored.equals(classic), "a Classic save restores Classic")
	assert_eq(Array(restored.time_scales), Array(GameOptions.CLASSIC_SCALES))
	DirAccess.remove_absolute(_scratch)
	SaveGame.root_override = ""


## The path to the first difference between two snapshots, for a readable failure.
func _first_difference(a: Variant, b: Variant, path: String) -> String:
	if typeof(a) != typeof(b):
		return "%s: %s vs %s" % [path, a, b]
	match typeof(a):
		TYPE_DICTIONARY:
			for k in a:
				if not b.has(k):
					return "%s/%s missing" % [path, k]
				var d := _first_difference(a[k], b[k], "%s/%s" % [path, k])
				if d != "":
					return d
			for k in b:
				if not a.has(k):
					return "%s/%s extra" % [path, k]
			return ""
		TYPE_ARRAY:
			if a.size() != b.size():
				return "%s: %d vs %d entries" % [path, a.size(), b.size()]
			for i in a.size():
				var d := _first_difference(a[i], b[i], "%s[%d]" % [path, i])
				if d != "":
					return d
			return ""
	return "" if var_to_bytes(a) == var_to_bytes(b) else "%s: %s vs %s" % [path, a, b]


func test_dipping_sonar_saves_continue_exactly_in_each_handling_phase() -> void:
	for phase: int in [DippingSonar.Phase.LOWERING, DippingSonar.Phase.LISTENING, DippingSonar.Phase.RAISING]:
		_fresh(PASSAGE, 31)
		_sim.ai_enabled = false
		var helo: Unit
		for u in _sim.unit_manager.units:
			if u.faction == "BLUE" and DippingSonar.capable(u): helo = u
		assert_true(helo != null)
		if helo == null:
			_free()
			return
		assert_true(_sim.unit_manager.issue_order(helo.home, Order.launch_aircraft(helo.spec.id)))
		assert_near(helo.state_timer_s, AviationManager.launch_time(helo.spec, helo.home), 0.001, "the first slot uses the current deck time")
		SimClock.advance(ceilf(helo.state_timer_s) + 1.0)
		assert_true(_sim.unit_manager.issue_order(helo, Order.deploy_dipping_sonar(60.0)))
		for step in 1600:
			SimClock.advance(0.25)
			if helo.dip_phase == phase: break
		assert_eq(helo.dip_phase, phase)
		SimClock.advance(1.25)
		var saved := _write_and_read(SimSnapshot.capture(_sim))
		SimClock.advance(97.75)
		var expected := _bytes()
		_free()
		_fresh(PASSAGE, 999)
		assert_eq(_sim.restore_snapshot(saved), "")
		SimClock.advance(97.75)
		assert_eq(_bytes(), expected, "whole simulation continues identically from sonar phase %d" % phase)
		_free()


func test_repair_priority_survives_reload_and_defaults_in_an_older_save() -> void:
	_fresh(PASSAGE, 31)
	var u := _unit("HNoMS Roald Amundsen (F 311)")
	assert_true(_sim.unit_manager.issue_order(u, Order.set_repair_priority("sensors")))
	var saved := SimSnapshot.capture(_sim)
	assert_eq(_sim.restore_snapshot(saved), "")
	assert_eq(_unit("HNoMS Roald Amundsen (F 311)").repair_priority, "sensors")
	for record: Dictionary in saved["units"]:
		record.erase("repair_priority")
	assert_eq(_sim.restore_snapshot(saved), "")
	assert_eq(_unit("HNoMS Roald Amundsen (F 311)").repair_priority, "balanced")
	_free()


func test_older_save_without_dipping_fields_defaults_to_stowed() -> void:
	_fresh(PASSAGE, 31)
	var saved := SimSnapshot.capture(_sim)
	for u: Dictionary in saved["units"]:
		u.erase("dip_phase")
		u.erase("dip_timer_s")
		u.erase("dip_listen_s")
	assert_eq(_sim.restore_snapshot(saved), "")
	for u in _sim.unit_manager.units:
		assert_eq(u.dip_phase, DippingSonar.Phase.STOWED)
		assert_near(u.dip_timer_s, 0.0)
	_free()


func test_parked_aircraft_wake_after_restoring_over_a_warm_roster() -> void:
	_fresh(CARRIER_WATCH, CONTINUATION_SEED)
	var um := _sim.unit_manager
	var old := um.tick_roster()
	assert_true(not old.parked.is_empty())
	var snapshot := _sim.capture_snapshot()
	assert_eq(_sim.restore_snapshot(snapshot), "")
	var fleet := um.tick_roster()
	assert_eq(fleet.indices, old.indices)
	assert_true(not old.parked.has(fleet.parked[0]))
	var a := fleet.parked[0]
	a.flight_state = Unit.FlightState.LAUNCHING
	assert_true(um.tick_roster().aircraft.has(a))
	a.flight_state = Unit.FlightState.STOWED
	assert_true(um.tick_roster().parked.has(a))
	a.home.alive = false
	assert_true(um.tick_roster().aircraft.has(a), "the next aviation cycle must resolve the loss")
	_free()
