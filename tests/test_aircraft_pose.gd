extends TestCase

func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func _aircraft(id: String) -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(id)
	u.faction = "BLUE"
	u.health = u.spec.health
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = 600.0
	u.heading_deg = 358.0
	u.speed_kn = 160.0
	return u


func _show(scene: WorldScene, u: Unit, now: float) -> Dictionary:
	scene.sim_now = now
	var e := WorldPresentation.own_entry(u)
	scene.update(1.0 / 60.0, [e], e.key)
	return scene._records[e.key]


func test_roll_and_pitch_follow_the_flight_path_across_north_and_level_out() -> void:
	var scene := _scene()
	var u := _aircraft("usn_transport_c2a")
	var model: Node3D = _show(scene, u, 0.0).root
	assert_near(model.basis.z.y, 0.0, 0.0001)
	u.heading_deg = 2.0
	u.altitude_m += 10.0
	_show(scene, u, 1.0)
	assert_true(model.basis.z.normalized().y < -0.2, "the starboard wing dips on a right turn across north")
	assert_true(model.basis.x.normalized().y > 0.08, "nose follows the climb")
	scene.paused = true
	var frozen := model.transform
	_show(scene, u, 1.0)
	assert_eq(model.transform, frozen)
	scene.paused = false
	_show(scene, u, 5.0)
	assert_near(model.basis.z.y, 0.0, 0.001)
	assert_near(model.basis.x.y, 0.0, 0.001)
	u.heading_deg = 358.0
	u.altitude_m -= 10.0
	_show(scene, u, 6.0)
	assert_true(model.basis.z.y > 0.0 and model.basis.x.y < 0.0, "opposite signs in a descending left turn")
	scene.update(0.01, [], "")
	assert_eq(_show(scene, u, 7.0).root, model, "the pool reuses the airframe")
	assert_near(model.basis.z.y, 0.0, 0.0001, "no preceding bank is inherited")
	scene.free()


func test_only_modelled_jet_pipes_glow_and_the_lights_follow_the_aircraft() -> void:
	var scene := _scene()
	for id: String in ["usn_transport_c2a", "uscg_hc130j", "usn_aew_e2d", "usn_helo_mh60r", "usaf_aew_e3"]:
		var rec := _show(scene, _aircraft(id), 0.0)
		assert_true(rec.glow == null, id + " has no jet light")
	var u := _aircraft("usn_fighter_fa18e")
	scene.camera = Camera3D.new()
	scene.add_child(scene.camera)
	scene.camera.position = Vector3(0, 600, 80)
	var rec := _show(scene, u, 1.0)
	var first := rec.glow as MeshInstance3D
	var second := rec.get("second_glow") as MeshInstance3D
	assert_true(first != null and second != null, "two separate jet lights")
	if first != null and second != null:
		var root: Node3D = rec.root
		var local := root.transform.affine_inverse() * first.position
		assert_true(local.z > 0.0 and local.x < 0.0, "outlet position %s" % local)
		u.heading_deg += 5.0
		_show(scene, u, 2.0)
		assert_true(first.position.distance_to(root.transform * local) < 0.001, "new position %s wanted %s" % [first.position, root.transform * local])
		_show(scene, _aircraft("usn_transport_c2a"), 3.0)
		assert_true(not first.visible and not second.visible, "both lights hidden")
		assert_true(scene.effects._glow_free.has(first) and scene.effects._glow_free.has(second), "both lights pooled")
	var single := _show(scene, _aircraft("usn_fighter_f35c"), 4.0)
	assert_true(single.glow != null and single.get("second_glow") == null, "the F-35C has a single pipe")
	var eagle := _show(scene, _aircraft("usaf_fighter_f15ex"), 5.0)
	assert_true(eagle.glow != null and eagle.get("second_glow") != null, "the Eagle II has two pipes")
	var lightning := _show(scene, _aircraft("usaf_fighter_f35a"), 6.0)
	assert_true(lightning.glow != null and lightning.get("second_glow") == null, "the F-35A has one pipe")
	scene.free()


func test_sentry_rotodome_turns_with_the_visual_clock_and_stops_on_pause() -> void:
	var scene := _scene()
	var unit := _aircraft("usaf_aew_e3")
	var root: Node3D = _show(scene, unit, 0.0).root
	var domes: Array = root.get_meta("domes", [])
	assert_eq(domes.size(), 1)
	for dome: Node3D in domes:
		var centre := dome.position
		var start := dome.rotation.y
		_show(scene, unit, 1.0)
		var after := dome.rotation.y
		assert_true(absf(after - start) > 0.001, "the stripe turns")
		assert_eq(dome.position, centre, "the bearing stays fixed")
		scene.paused = true
		_show(scene, unit, 1.0)
		assert_near(dome.rotation.y, after, 0.00001)
		WorldScene.AircraftPose.animate(root, 0.0, 0.0, false)
		assert_near(dome.rotation.y, 0.0, 0.00001, "parked aircraft reset their pose")
	scene.free()


func test_a_hover_climb_holds_the_cabin_level_and_pauses_rotor_motion() -> void:
	var scene := _scene()
	var u := _aircraft("usn_helo_mh60r")
	u.speed_kn = 0.0
	u.altitude_m = 10.0
	var rec := _show(scene, u, 0.0)
	var root: Node3D = rec.root
	u.altitude_m = 15.0
	u.heading_deg += 35.0
	_show(scene, u, 1.0)
	assert_near(root.basis.x.y, 0.0, 0.0001)
	assert_near(root.basis.z.y, 0.0, 0.0001)
	var phase: float = scene._rotor_material.get_shader_parameter("phase")
	assert_true(phase > 0.0)
	var main: Array = root.get_meta("rotors")
	var tail: Array = root.get_meta("tail_rotors")
	assert_eq(main.size(), 1)
	assert_eq(tail.size(), 1)
	for hub: Node3D in main:
		assert_near(hub.rotation.y, phase, 0.001)
	for hub: Node3D in tail:
		var axis := Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-16.0))
		assert_true(hub.basis.is_equal_approx(Basis(axis, phase * 2.0)))
	scene.paused = true
	_show(scene, u, 1.0)
	assert_eq(scene._rotor_material.get_shader_parameter("phase"), phase)
	var mark := WorldPresentation.own_entry(u)
	mark["unit"] = null
	mark["kind"] = "plotted"
	scene.update(0.01, [mark], mark.key)
	assert_true(not rec.has("pose") and not (root.get_meta("rotor_disc") as Node3D).visible)
	scene.free()


func test_hinged_legs_extend_for_recovery_and_retract_on_a_wave_off() -> void:
	var scene := _scene()
	var extra_hinges := {"usaf_c5m": 2, "usaf_c17a": 2, "cw90_kc10a": 1, "cw90_sh3h": -1, "usmc_fighter_av8b": 1}
	for id in ["cw90_f14a", "cw90_s3a", "cw90_e2c", "usn_aew_e2d", "fra_aew_e2c",
			"usn_fighter_fa18e", "usn_fighter_fa18f", "usn_ea_ea18g",
			"usn_fighter_f35c", "rn_fighter_f35b", "jasdf_fighter_f35b", "usmc_fighter_f35b", "fra_fighter_rafale_m",
			"rn_helo_merlin_hm2", "rn_aew_crowsnest", "nato_helo_nh90_nfh", "fra_helo_panther",
			"usn_cmv22b", "usmc_mv22b", "usaf_cv22b", "usaf_hc130j", "uscg_hc144b",
			"usn_mh53e", "usmc_ch53k", "uscg_mh65e", "cw90_hh65a", "usmc_kc130j", "pla_helo_z9c",
			"cw90_c9a", "cw90_c9b", "usaf_c37a", "usn_c37b",
			"cw90_c130h", "cw90_c141b", "cw90_kc10a", "cw90_hh3f", "usaf_lc130h", "uscg_c27j",
			"usaf_aew_e3", "usaf_fighter_f15ex", "usaf_fighter_f35a",
			"usn_uav_mq25", "usn_uav_mq4c", "rfn_uav_orion", "usmc_fighter_av8b",
			"fra_mpa_atlantic2", "rfn_mpa_il38n", "jmsdf_mpa_p1", "pla_aew_kj500", "pla_mpa_y8q",
			"cw90_sh3h", "rfn_aew_ka31", "usaf_c5m", "usaf_c17a", "usaf_kc46a", "usaf_kc135r", "usaf_c130j30",
			"uscg_hc130j", "usn_c40a", "usn_transport_c2a"]:
		var u := _aircraft(id)
		var root: Node3D = _show(scene, u, 0.0).root
		var legs: Array = root.get_meta("gear")
		assert_eq(legs.size(), 3 + int(extra_hinges.get(id, 0)), id + " gear hinges")
		for leg: Node3D in legs:
			assert_true(not leg.visible, "gear stowed in cruise")
		u.flight_state = Unit.FlightState.RECOVERING
		_show(scene, u, 1.5)
		for leg: Node3D in legs:
			assert_true(leg.visible)
			assert_near(leg.rotation.z, (-1.0 if leg.name.begins_with("LandingGearPivotNose") else 1.0) * PI * 0.25, 0.001)
		_show(scene, u, 3.0)
		for leg: Node3D in legs:
			assert_near(leg.rotation.z, 0.0, 0.001)
		u.flight_state = Unit.FlightState.AIRBORNE
		_show(scene, u, 6.0)
		for leg: Node3D in legs:
			assert_true(not leg.visible, "wave-off retracts gear")
	scene.free()


func test_recovery_uses_the_displayed_own_deck_height_without_changing_altitude() -> void:
	var scene := _scene()
	var ship := Unit.new()
	ship.id = 19
	ship.spec = DataDB.platform("cw90_nimitz")
	ship.health = ship.spec.health
	ship.faction = "BLUE"
	var u := _aircraft("cw90_f14a")
	u.home = ship
	u.flight_state = Unit.FlightState.RECOVERING
	u.altitude_m = 0.5
	var air := WorldPresentation.own_entry(u)
	var host := WorldPresentation.own_entry(ship)
	scene.update(0.01, [host, air], air.key)
	var deck := (scene._records[host.key].root as Node3D).find_child("flight_deck", true, false) as MeshInstance3D
	assert_true(deck != null)
	if deck != null:
		var record: Dictionary = scene._records[air.key]
		var bottom: float = record.root.position.y + record.bounds.position.y * record.root.scale.y
		assert_true(bottom >= (deck.global_transform * deck.get_aabb()).end.y - 0.5, "the aircraft clears the flight deck")
		assert_eq(u.altitude_m, 0.5)
	scene.free()


func test_tiltrotor_converts_from_hover_to_cruise_and_back_on_recovery() -> void:
	for id in ["usn_cmv22b", "usmc_mv22b", "usaf_cv22b"]:
		_check_conversion(id)


func _check_conversion(id: String) -> void:
	var scene := _scene()
	var u := _aircraft(id)
	u.speed_kn = 0.0
	var rec := _show(scene, u, 0.0)
	var root: Node3D = rec.root
	var rotors: Array = root.get_meta("tilt_rotors", [])
	var pods: Array = root.get_meta("tilt_pods", [])
	assert_eq(rotors.size(), 2, "both wingtip rotors present")
	assert_eq(pods.size(), 2, "both nacelles present")
	assert_true(not root.has_meta("rotor_disc"), "no helicopter disc above the cabin")
	if rotors.size() == 2 and pods.size() == 2:
		for rotor: Node3D in rotors:
			assert_near(rotor.basis.x.y, 1.0, 0.001, "hover")
			assert_true(rotor.get_node("Sweep").visible)
		u.speed_kn = u.spec.cruise_speed_kn
		_show(scene, u, 1.0)
		assert_true(pods[0].basis.x.y > 0 and pods[0].basis.x.y < 1, "nacelles move gradually")
		_show(scene, u, 6.0)
		assert_near(rotors[0].basis.x.x, 1.0, 0.001, "cruise")
		assert_near(rotors[0].basis.y.z, -rotors[1].basis.y.z, 0.001, "opposite rotation")
		scene.paused = true
		var stopped: Basis = rotors[0].basis
		_show(scene, u, 6.0)
		assert_eq(rotors[0].basis, stopped)
		scene.paused = false
		u.flight_state = Unit.FlightState.RECOVERING
		_show(scene, u, 11.0)
		assert_near(rotors[0].basis.x.y, 1.0, 0.001)
		assert_near(pods[1].basis.x.y, 1.0, 0.001)
		var mark := WorldPresentation.own_entry(u)
		mark["unit"] = null
		mark["kind"] = "plotted"
		scene.update(0.01, [mark], mark.key)
		assert_true(not rotors[0].get_node("Sweep").visible)
		assert_eq(rotors[1].basis, Basis.IDENTITY)
		assert_eq(pods[0].basis, Basis.IDENTITY)
	scene.free()


func test_support_rotors_turn_in_their_own_planes_and_freeze_on_pause() -> void:
	for id in ["usaf_hh60w", "uscg_mh60t", "uscg_mh65e", "cw90_hh65a", "usmc_ch53k", "usn_mh53e", "cw90_sh60b",
			"rn_helo_merlin_hm2", "rn_aew_crowsnest", "nato_helo_nh90_nfh", "rn_helo_wildcat", "fra_helo_panther",
			"deu_uas_skeldar", "usn_uav_mq8c", "jmsdf_helo_sh60k", "cw90_sh3h",
			"pla_helo_z9c", "pla_helo_z20f", "pla_aew_z18j", "pla_helo_z18f"]:
		var scene := _scene()
		var u := _aircraft(id)
		scene.paused = false
		var model: Node3D = _show(scene, u, 0.0).root
		var mains: Array = model.get_meta("rotors", [])
		var tails: Array = model.get_meta("tail_rotors", [])
		assert_eq(mains.size(), 1, id)
		assert_eq(tails.size(), 1, id)
		var main: Node3D = mains[0]
		var tail: Node3D = tails[0]
		var initial := tail.basis
		_show(scene, u, 0.03)
		assert_true(tail.basis != initial)
		assert_eq(main.basis.y, Vector3.UP)
		if id not in ["usaf_hh60w", "uscg_mh60t", "cw90_sh60b", "jmsdf_helo_sh60k", "pla_helo_z20f"]:
			assert_near(tail.basis.z.dot(Vector3.BACK), 1.0, 0.0001, id)
		else:
			assert_true(tail.basis.z.distance_to(Vector3.BACK) > 0.001, id)
		scene.paused = true
		var frozen := [main.transform, tail.transform]
		_show(scene, u, 0.03)
		assert_eq([main.transform, tail.transform], frozen, id)
		scene.free()


func test_sea_knight_has_two_opposed_sweeps_held_when_paused_and_hidden_when_parked() -> void:
	var scene := _scene()
	var u := _aircraft("cw90_ch46d")
	var root: Node3D = _show(scene, u, .08).root
	var rotors: Array = root.get_meta("rotors")
	assert_eq(rotors.size(), 2)
	if rotors.size() != 2:
		scene.free()
		return
	var forward: Node3D = rotors[0] if rotors[0].position.x > rotors[1].position.x else rotors[1]
	var aft: Node3D = rotors[1] if forward == rotors[0] else rotors[0]
	assert_true(aft.position.y > forward.position.y and aft.position.x < 0 and forward.position.x > 0)
	assert_true(not root.has_meta("rotor_disc"), "no phantom third disc")
	assert_true(absf(aft.rotation.y) > .01)
	assert_near(aft.rotation.y, -forward.rotation.y, .001)
	for hub: Node3D in rotors:
		var sweep: MeshInstance3D = hub.get_meta("sweep")
		assert_true(sweep.visible and sweep.get_parent() == hub and sweep.scale.x > 2.7)
		assert_near(sweep.position.x, 0.)
	var phase := forward.rotation.y
	scene.paused = true
	_show(scene, u, .08)
	assert_near(forward.rotation.y, phase)
	var mark := WorldPresentation.own_entry(u)
	mark["unit"] = null
	mark["kind"] = "plotted"
	scene.update(0.01, [mark], mark.key)
	for hub: Node3D in rotors:
		assert_true(not hub.get_meta("sweep").visible)
	scene.free()


func test_coaxial_helicopters_counter_rotate_on_a_single_mast() -> void:
	for id in ["cw90_ka27", "rfn_helo_ka27", "rfn_aew_ka31"]:
		var scene := _scene()
		var u := _aircraft(id)
		var root: Node3D = _show(scene, u, .1).root
		var hubs: Array = root.get_meta("rotors", [])
		assert_eq(hubs.size(), 2, id)
		assert_true(not root.has_meta("rotor_disc"), "no phantom third sweep")
		assert_true(root.get_meta("tail_rotors", []).is_empty(), id)
		if hubs.size() == 2:
			var a: Node3D = hubs[0]
			var b: Node3D = hubs[1]
			assert_near(a.position.x, b.position.x, .001, id)
			assert_near(a.position.z, b.position.z, .001, id)
			assert_true(absf(a.position.y - b.position.y) > .1, id + " stacked heads")
			assert_true(absf(a.rotation.y) > .01, id)
			assert_near(a.rotation.y, -b.rotation.y, .001, id)
			var pose := [a.basis, b.basis]
			scene.paused = true
			_show(scene, u, .1)
			assert_eq([a.basis, b.basis], pose, id)
			for hub: Node3D in hubs:
				var disc: MeshInstance3D = hub.get_meta("sweep")
				assert_true(disc.get_parent() == hub and disc.visible, id)
				assert_near(disc.scale.x, 5., .25, id)
			WorldScene.AircraftPose.animate(root, .5, 0., false)
			for hub: Node3D in hubs:
				assert_true(not hub.get_meta("sweep").visible, id)
		scene.free()


func test_single_rotor_blur_follows_blade_count_motion_and_pause() -> void:
	var profiles := {"deu_uas_skeldar": 2, "usn_uav_mq8c": 4, "cw90_hh3f": 5,
			"cw90_sh3h": 5, "jmsdf_helo_sh60k": 4,
			"pla_helo_z9c": 4, "pla_helo_z20f": 5, "pla_aew_z18j": 6, "pla_helo_z18f": 6,
			"rn_helo_merlin_hm2": 5, "rn_aew_crowsnest": 5, "usn_mh53e": 7, "usmc_ch53k": 7}
	var scene := _scene()
	var by_size := {}
	for id: String in profiles:
		var u := _aircraft(id)
		scene.paused = false
		var root: Node3D = _show(scene, u, 0.0).root
		var disc := root.get_meta("rotor_disc") as MeshInstance3D
		var sweep := disc.material_override as ShaderMaterial
		var count: int = profiles[id]
		if by_size.has(count):
			assert_eq(sweep, by_size[count], id + " shares the material")
		by_size[count] = sweep
		assert_eq(sweep.get_shader_parameter("blades"), float(count), id + " blade streaks")
		var hubs: Array = root.get_meta("rotors")
		assert_eq(hubs.size(), 1, id)
		assert_near(disc.position.x, hubs[0].position.x, 0.001)
		assert_near(disc.position.z, hubs[0].position.z, 0.001)
		_show(scene, u, 0.1)
		var phase: float = sweep.get_shader_parameter("phase")
		assert_true(phase > 0 and disc.visible)
		assert_true(hubs[0].basis.is_equal_approx(Basis(Vector3.UP, phase)))
		scene.paused = true
		_show(scene, u, 0.1)
		assert_eq(sweep.get_shader_parameter("phase"), phase, id + " paused")
		WorldScene.AircraftPose.animate(root, phase, 0, false)
		assert_true(not disc.visible and hubs[0].basis == Basis.IDENTITY)
	scene.free()


func test_maritime_patrol_propellers_turn_and_the_kj500_dome_stays_fixed() -> void:
	var motors := {"fra_mpa_atlantic2": 2, "rfn_mpa_il38n": 4, "jmsdf_mpa_p1": 0,
			"pla_aew_kj500": 4, "pla_mpa_y8q": 4}
	var scene := _scene()
	for id: String in motors:
		var u := _aircraft(id)
		assert_true(not u.spec.recognition_note.is_empty(), id)
		var root: Node3D = _show(scene, u, 0.0).root
		var hubs: Array = root.get_meta("propellers")
		assert_eq(hubs.size(), motors[id], id)
		assert_true(root.get_meta("domes").is_empty(), id + " has no rotating radome")
		assert_true(root.get_meta("rotors").is_empty(), id + " has no helicopter rotor")
		_show(scene, u, 0.25)
		for hub: Node3D in hubs:
			assert_true(hub.basis != Basis.IDENTITY and hub.basis.x == Vector3.RIGHT, id)
		scene.paused = true
		var phase := scene.prop_phase
		_show(scene, u, 0.25)
		for hub: Node3D in hubs:
			assert_true(hub.basis.is_equal_approx(Basis(Vector3.RIGHT, phase)), id + " paused")
		scene.paused = false
	scene.free()


func test_uncrewed_aircraft_have_their_own_silhouettes_and_moving_parts() -> void:
	var drones := ["deu_uas_skeldar", "usn_uav_mq8c", "usn_uav_mq25", "usn_uav_mq4c",
			"usn_uas_scaneagle", "irn_uav_mohajer6", "rfn_uav_orion", "rfn_uav_orlan10"]
	var scene := _scene()
	for id: String in drones:
		var u := _aircraft(id)
		assert_true(not u.spec.recognition_note.is_empty(), id)
		var rec := _show(scene, u, 0.0)
		var model: Node3D = rec.root
		var props: Array = model.get_meta("propellers")
		var has_propeller := id in ["usn_uas_scaneagle", "irn_uav_mohajer6", "rfn_uav_orion", "rfn_uav_orlan10"]
		assert_eq(props.size(), int(has_propeller), id)
		_show(scene, u, 0.13)
		for prop: Node3D in props:
			assert_true(prop.basis.is_equal_approx(Basis(Vector3.RIGHT, scene.prop_phase)), id)
			assert_eq(prop.position.x > 0, id == "rfn_uav_orlan10", id + " nose or pusher")
		if id in ["usn_uav_mq25", "usn_uav_mq4c"]:
			var span: float = rec.bounds.size.z / rec.bounds.size.x * u.spec.length_m
			assert_near(span, 39.9 if id == "usn_uav_mq4c" else 22.9, 0.2, id + " span")
		if u.spec.can_hover:
			assert_eq(model.get_meta("rotors").size(), 1, id)
			assert_eq(model.get_meta("tail_rotors").size(), 1, id)
		WorldScene.AircraftPose.animate(model, scene.prop_phase, 0.0, false)
		for prop: Node3D in props:
			assert_eq(prop.basis, Basis.IDENTITY, id + " at rest")
	scene.free()
