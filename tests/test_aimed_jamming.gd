extends TestCase
## A jammer aimed at one contact's radar: what it does to that radar, what it stops doing to the
## others, when it ends, and that the plot is all the order is judged on.


func _sim(extra := []) -> Simulation:
	var sim := Simulation.new()
	Engine.get_main_loop().root.add_child(sim)
	var units: Array = [
		{"platform": "usn_ea_ea18g", "callsign": "Growler", "faction": "BLUE", "position_nm": [0, 0], "heading_deg": 90, "speed_kn": 300},
		{"platform": "pla_ddg_type055", "callsign": "Near", "faction": "RED", "position_nm": [50, 0], "speed_kn": 0},
		{"platform": "pla_ddg_type052d", "callsign": "Other", "faction": "RED", "position_nm": [0, 50], "speed_kn": 0}]
	units.append_array(extra)
	assert_true(sim.load_scenario("res://tests/jam", {"name": "Jam", "seed": 5, "units": units, "map": {"center_nm": [0, 0], "extent_nm": 200, "open_water": true},
		"objectives": {"text": "Hold", "victory": [{"id": "hold", "type": "time_elapsed", "seconds": 90000, "text": "Held"}], "loss": []}}))
	sim.ai_enabled = false
	return sim


func _run(sim: Simulation, seconds: float) -> void:
	for i in int(seconds / SimClock.TICK_DT):
		SimClock.sim_time += SimClock.TICK_DT
		sim._on_tick(SimClock.TICK_DT)


func _unit(sim: Simulation, callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _held(sim: Simulation, callsign: String) -> Track:
	return sim.track_manager.find_track("BLUE", _unit(sim, callsign))


func test_aiming_blinds_one_radar_deeply_and_frees_the_other() -> void:
	var sim := _sim()
	var growler := _unit(sim, "Growler")
	var near := _unit(sim, "Near")
	var other := _unit(sim, "Other")
	_run(sim, 5)
	var behind := growler.position  # on the jammer's own bearing from either ship
	var barrage := Detection.jam_penalty(near, behind)
	assert_true(barrage < 0.5 and Detection.jam_penalty(other, behind) < 0.5, "left alone it covers both")
	var astern := near.position + Vector2(20, 0)
	assert_near(Detection.jam_penalty(near, astern), 1.0, 1e-6, "and only on its own bearing")
	var t := _held(sim, "Near")
	assert_true(t != null, "the ship is on the plot")
	assert_true(sim.unit_manager.issue_order(growler, Order.jam(t)))
	assert_true(Detection.jam_penalty(near, behind) < barrage * 0.6, "far deeper on the one")
	assert_true(Detection.jam_penalty(near, astern) < 0.9, "and some of it all round")
	assert_near(Detection.jam_penalty(other, behind), 1.0, 1e-6, "the other radar is clear")
	assert_true(sim.unit_manager.issue_order(growler, Order.jam()))
	assert_near(Detection.jam_penalty(near, behind), barrage, 1e-6, "back to all of them")
	sim.free()


func test_only_an_aimed_jammer_breaks_missile_guidance_and_close_in_the_radar_burns_through() -> void:
	var sim := _sim()
	var growler := _unit(sim, "Growler")
	var near := _unit(sim, "Near")
	_run(sim, 5)
	var far := near.position + Vector2(-48, 0)
	assert_true(not Detection.guidance_jammed(near, far, 0.2), "barrage leaves guidance alone")
	sim.unit_manager.issue_order(growler, Order.jam(_held(sim, "Near")))
	assert_true(Detection.guidance_jammed(near, far, 0.2), "a small target at range is lost")
	assert_true(not Detection.guidance_jammed(near, near.position + Vector2(-2, 0), 0.2), "close in it is held again")
	assert_true(not Detection.guidance_jammed(_unit(sim, "Other"), far, 0.2), "the other ship still guides")
	var spec := DataDB.weapon("sm2_family")
	for w in near.weapons:
		if w.requires_radar_support():
			spec = w
	var round_in := Weapon.new()
	round_in.spec = DataDB.weapon("agm_158c_lrasm") if DataDB.weapon("agm_158c_lrasm") != null else spec
	round_in.position = near.position + Vector2(-12, 0)
	if spec.requires_radar_support():
		assert_true(not WeaponManager.interceptor_support_available(near, spec, round_in), "so her missiles cannot be guided onto a round there")
	sim.free()


func test_the_order_is_refused_from_the_plot_with_a_reason() -> void:
	var sim := _sim([{"platform": "usn_fighter_fa18e", "callsign": "Hornet", "faction": "BLUE", "position_nm": [5, 5], "heading_deg": 90, "speed_kn": 300}])
	_run(sim, 5)
	var growler := _unit(sim, "Growler")
	var t := _held(sim, "Near")
	assert_eq(UnitManager.jam_rejection(_unit(sim, "Hornet"), t), "No jammer aboard")
	assert_eq(UnitManager.jam_rejection(growler, null), "Already jamming every radar in reach")
	assert_eq(UnitManager.jam_rejection(growler, t), "")
	growler.position = Vector2(-200, 0)
	assert_true(UnitManager.jam_rejection(growler, t).begins_with("Out of jamming reach"))
	growler.position = Vector2.ZERO
	sim.track_manager.designate("BLUE", t, "NEUTRAL")
	assert_eq(UnitManager.jam_rejection(growler, t), "Contact is not hostile")
	sim.free()


func test_a_radar_that_is_switched_off_is_not_given_away() -> void:
	var sim := _sim()
	_run(sim, 5)
	var t := _held(sim, "Near")
	_unit(sim, "Near").radar_on = false
	assert_eq(UnitManager.jam_rejection(_unit(sim, "Growler"), t), "", "the commander is not told the truth by a refusal")
	sim.free()


func test_aiming_radiates_and_silence_or_a_lost_contact_ends_it() -> void:
	var sim := _sim()
	_run(sim, 5)
	var growler := _unit(sim, "Growler")
	var t := _held(sim, "Near")
	var ended := []
	sim.unit_manager.jamming_ended.connect(func(_u: Unit, _t: Track, why: String) -> void: ended.append(why))
	sim.unit_manager.issue_order(growler, Order.set_emcon(true))
	assert_true(not growler.jamming())
	assert_true(sim.unit_manager.issue_order(growler, Order.jam(t)))
	assert_true(growler.jamming() and growler.emcon == Unit.Emcon.FREE, "told to jam, she transmits")
	sim.unit_manager.issue_order(growler, Order.set_emcon(true))
	_run(sim, 1)
	assert_true(growler.jam_track == null and ended.is_empty(), "silence is the commander's own doing and needs no report")
	sim.unit_manager.issue_order(growler, Order.jam(t))
	t.status = Track.Status.LOST
	sim.unit_manager._step_jamming(growler)
	assert_eq(ended, ["Contact lost"])
	assert_true(growler.jam_track == null and growler.jamming(), "and she goes back to covering everything")
	sim.free()


func test_an_aimed_jammer_survives_a_save() -> void:
	var sim := _sim()
	_run(sim, 5)
	sim.unit_manager.issue_order(_unit(sim, "Growler"), Order.jam(_held(sim, "Near")))
	_run(sim, 5)
	var before := Detection.jam_penalty(_unit(sim, "Near"), Vector2.ZERO)
	var snap: Dictionary = bytes_to_var(var_to_bytes(sim.capture_snapshot()))
	assert_eq(sim.restore_snapshot(snap), "")
	assert_eq(_unit(sim, "Growler").jam_track, _held(sim, "Near"))
	assert_near(Detection.jam_penalty(_unit(sim, "Near"), Vector2.ZERO), before, 1e-6)
	sim.free()


func test_the_contact_menu_offers_it_to_jammers_only() -> void:
	var sim := _sim([{"platform": "usn_fighter_fa18e", "callsign": "Hornet", "faction": "BLUE", "position_nm": [5, 5], "heading_deg": 90, "speed_kn": 300}])
	_run(sim, 5)
	var t := _held(sim, "Near")
	var growler := _unit(sim, "Growler")
	var names := func(units: Array) -> Array: return CdsMenus.engage_items(units, t, true).map(func(i: Dictionary) -> String: return str(i.get("text", "")))
	assert_true(names.call([growler, _unit(sim, "Hornet")]).has("Jam this radar"))
	assert_true(not names.call([_unit(sim, "Hornet")]).has("Jam this radar"))
	sim.unit_manager.issue_order(growler, Order.jam(t))
	assert_true(DataDisplay.sensors_text(growler).contains("Jamming track"))
	sim.free()
