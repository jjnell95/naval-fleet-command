extends TestCase

const Art := WorldScene.LightPoints
const Motion := preload("res://scripts/ui/world_carrier_motion.gd")


func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func _unit(id: int, type: String) -> Unit:
	var unit := Unit.new()
	unit.spec = DataDB.platform(type)
	unit.callsign = unit.spec.short_name
	unit.id = id
	unit.health = unit.spec.health
	unit.faction = "BLUE"
	unit.heading_deg = 73.0
	return unit


func test_deck_and_airframe_share_the_last_roll_position_and_pitch() -> void:
	var scene := _scene()
	for id: String in ["usn_cvn_nimitz", "usn_cvn_ford", "cw90_nimitz", "fra_cvn_charles_de_gaulle"]:
		var ship := _unit(1, id)
		ship.flooding = 0.18
		ship.speed_kn = 15.0
		var a := _unit(2, "usn_transport_c2a")
		a.home = ship
		a.fuel_s = a.spec.endurance_s
		a.flight_state = Unit.FlightState.LAUNCHING
		ship.embarked.append(a)
		var host := WorldPresentation.own_entry(ship)
		scene.update(0.0, [host], host.key)
		var rolling: Node3D = scene._flight_deck.parked[a].node
		var lift := scene._flight_deck.transform * rolling.transform
		a.flight_state = Unit.FlightState.AIRBORNE
		a.altitude_m = AviationManager.DEPARTURE_ALTITUDE_M
		var flight := WorldPresentation.own_entry(a)
		scene.update(0.0, [flight, host], host.key)
		var plane: Node3D = scene._records[flight.key].root
		assert_true(plane.position.distance_to(lift.origin) < 0.04, id + " rolls into the air")
		assert_true(plane.basis.is_equal_approx(lift.basis), id + " keeps pitch and roll")
		assert_true(not scene._flight_deck.parked.has(a))
		assert_eq(a.altitude_m, AviationManager.DEPARTURE_ALTITUDE_M)
		ship.embarked.clear()
		a.home = null
		scene.reset()
	scene.free()


func test_returning_plane_settles_and_decelerates_along_a_rolling_deck() -> void:
	var scene := _scene()
	var ship := _unit(1, "usn_cvn_ford")
	ship.flooding = 0.25
	ship.speed_kn = 12.0
	var a := _unit(2, "usn_transport_c2a")
	a.recovery_base = ship
	a.position = Vector2(-.022, .033)
	a.heading_deg = 197.0
	a.flight_state = Unit.FlightState.RECOVERING
	a.altitude_m = AviationManager.FINAL_APPROACH_ALTITUDE_M
	var host := WorldPresentation.own_entry(ship)
	var flight := WorldPresentation.own_entry(a)
	var mark: Vector4 = Art.LANDING_LANES[ship.spec.id]
	var from := Vector2(mark.x, mark.y)
	var to := Vector2(mark.z, mark.w)
	var direction := from.direction_to(to)
	var previous := Vector3(-INF, INF, 0.)
	var last := INF
	var deck := scene._flight_deck
	for i in range(48, -1, -1):
		a.state_timer_s = 0.25 * i
		scene.sim_now = 12.0 - a.state_timer_s
		scene.update(0.016, [flight, host], host.key)
		var body: Node3D = scene._records[flight.key].root
		var transform := deck.transform.affine_inverse() * body.transform
		var local := transform.origin / deck._deck.w
		var across := (Vector2(local.x, local.z) - from).cross(direction)
		assert_near(across, 0., 0.01, "on the dashed centreline")
		assert_true(local.x > previous.x)
		assert_true(local.y <= previous.y + 0.001)
		if i < 20:
			assert_true(local.x - previous.x <= last + 0.001, "slowing down on approach")
		if i < 9:
			assert_true(deck._shade.visible)
			var rolled := transform.basis.orthonormalized()
			assert_near(rolled.x.dot(Vector3(direction.x, 0, direction.y)), 1., .0001)
			assert_near(rolled.y.dot(Vector3.UP), 1., .0001)
		last = local.x - previous.x
		previous = local
		assert_eq(a.position, Vector2(-.022, .033))
		assert_eq(a.altitude_m, AviationManager.FINAL_APPROACH_ALTITUDE_M)
		assert_eq(a.heading_deg, 197.0)
		assert_eq(a.state_timer_s, 0.25 * i)
	assert_true(previous.x > from.x and previous.x < to.x)
	# The last fraction of a simulation tick still advances the model.
	a.state_timer_s = 2.0
	scene.update(0.0, [host, flight], host.key)
	var plane: Node3D = scene._records[flight.key].root
	var start := plane.position
	scene.lead_s = .2
	scene.update(0.0, [host, flight], host.key)
	assert_true(plane.position.distance_to(start) > 1.0)
	a.recovery_base = null
	scene.free()


func test_no_projected_run_on_an_unseen_or_unfriendly_ship_or_a_distant_flight() -> void:
	var a := _unit(3, "usn_transport_c2a")
	var host := _unit(4, "usn_cvn_nimitz")
	a.flight_state = Unit.FlightState.RECOVERING
	a.home = host
	a.state_timer_s = 4.
	var plane := Node3D.new()
	var deck := Node3D.new()
	plane.position = Vector3(31., 30., 30.)
	var start := plane.transform
	var entries := {"u:4": {"root": deck, "model_id": host.spec.id, "entry": WorldPresentation.visual_entry(host, null, true)}}
	WorldScene.AircraftPose.settle(a, entries, plane, 3.)
	assert_eq(plane.transform, start)
	host.faction = "RED"
	entries["u:4"].entry = WorldPresentation.own_entry(host)
	WorldScene.AircraftPose.settle(a, entries, plane, 3.)
	assert_eq(plane.transform, start)
	host.faction = "BLUE"
	a.position = Vector2(Motion.RANGE_NM + .01, 0.)
	WorldScene.AircraftPose.settle(a, entries, plane, 3.)
	assert_eq(plane.transform, start)
	plane.free()
	deck.free()


func test_transfer_camera_uses_the_visible_friendly_deck_under_the_flight() -> void:
	var scene := _scene()
	var start := _unit(1, "usn_cvn_nimitz")
	var end := _unit(2, "usn_cvn_ford")
	end.position = Vector2(0.8, 0.)
	var a := _unit(3, "usn_transport_c2a")
	a.home = start
	a.recovery_base = end
	a.flight_state = Unit.FlightState.AIRBORNE
	a.fuel_s = a.spec.endurance_s
	a.altitude_m = AviationManager.DEPARTURE_ALTITUDE_M
	var start_entry := WorldPresentation.own_entry(start)
	var end_entry := WorldPresentation.own_entry(end)
	var flight := WorldPresentation.own_entry(a)
	scene.update(.01, [flight, start_entry, end_entry], flight.key)
	var frame := scene.focus_frame(flight.key)
	assert_eq(frame.own_deck.position, scene._records[start_entry.key].root.position)
	a.flight_state = Unit.FlightState.RECOVERING
	a.position = end.position
	flight = WorldPresentation.own_entry(a)
	scene.update(.01, [flight, start_entry, end_entry], flight.key)
	frame = scene.focus_frame(flight.key)
	assert_eq(frame.own_deck.position, scene._records[end_entry.key].root.position)
	end.faction = "RED"
	assert_true(not scene.focus_frame(flight.key).has("own_deck"))
	end.faction = "BLUE"
	var different := _unit(end.id, "usn_cvn_ford")
	different.position = a.position
	a.recovery_base = different
	assert_true(not scene.focus_frame(flight.key).has("own_deck"))
	a.home = null
	a.recovery_base = null
	scene.free()


func test_aircraft_post_prefers_the_current_departure_then_the_nearest_visible_return() -> void:
	const Shot := preload("res://scripts/ui/world_flight_camera.gd")
	var scene := _scene()
	var base := _unit(1, "usn_cvn_nimitz")
	var a := _unit(2, "usn_transport_c2a")
	var b := _unit(3, "usn_transport_c2a")
	var c := _unit(4, "usn_transport_c2a")
	for u: Unit in [a, b, c]:
		u.home = base
		u.state_timer_s = 3.
		u.flight_state = Unit.FlightState.RECOVERING
	a.flight_state = Unit.FlightState.AIRBORNE
	a.fuel_s = a.spec.endurance_s - 2.
	a.altitude_m = 43.
	var host := WorldPresentation.own_entry(base)
	var entries := [host, WorldPresentation.own_entry(a), WorldPresentation.own_entry(c), WorldPresentation.own_entry(b)]
	scene.update(.01, entries, host.key)
	var deck := scene._flight_deck
	var records := scene._records
	assert_eq(Shot.subject(deck, records).unit, a)
	a.fuel_s -= 6.
	assert_eq(Shot.subject(deck, records).unit, b)
	c.state_timer_s -= 1.
	assert_eq(Shot.subject(deck, records).unit, c)
	records["u:4"].root.visible = false
	assert_eq(Shot.subject(deck, records).unit, b)
	records["u:3"].entry = WorldPresentation.visual_entry(b, null, true)
	assert_true(Shot.subject(deck, records).is_empty())
	scene.free()


func test_vertical_flights_use_the_same_painted_spot_for_launch_and_landing() -> void:
	var scene := _scene()
	var expected := {
		"usn_lha_america": Vector2(15.438, -7.0),
		"usn_lhd_wasp": Vector2(0.0, -7.65),
		"fra_lhd_mistral": Vector2(15.92, -2.0),
		"rn_cvf_queen_elizabeth": Vector2(33.6, -20.0),
	}
	for id: String in expected:
		var ship := _unit(1, id)
		ship.speed_kn = 12.0
		ship.flooding = 0.1
		var a := _unit(2, "usn_helo_mh60r")
		a.home = ship
		ship.embarked.append(a)
		a.flight_state = Unit.FlightState.LAUNCHING
		a.state_timer_s = 1.0
		var host := WorldPresentation.own_entry(ship)
		scene.update(0.016, [host], host.key)
		var deck := scene._flight_deck
		var launch: Vector3 = deck.parked[a].node.position / deck._deck.w
		assert_true(Vector2(launch.x, launch.z).distance_to(expected[id]) < 0.01, id)
		for state in [Unit.FlightState.AIRBORNE, Unit.FlightState.RECOVERING]:
			a.flight_state = state
			a.recovery_base = ship if state == Unit.FlightState.RECOVERING else null
			var air := WorldPresentation.own_entry(a)
			scene.update(0.016, [air, host], air.key)
			var body: Node3D = scene._records[air.key].root
			var spot: Vector3 = (deck.transform.affine_inverse() * body.position) / deck._deck.w
			assert_true(Vector2(spot.x, spot.z).distance_to(expected[id]) < 0.01, "%s / %s" % [id, spot])
			assert_eq(a.position, ship.position)
			assert_eq(a.altitude_m, 0.0)
		a.recovery_base = null
		ship.embarked.clear()
		a.home = null
		scene.reset()
	scene.free()


func test_follow_flight_keeps_the_hovering_aircraft_in_front_of_the_island() -> void:
	var scene := _scene()
	var cam := WorldCamera.new()
	cam.viewport_aspect = 1.78
	for id: String in ["usn_lha_america", "usn_lhd_wasp", "fra_lhd_mistral", "rn_cvf_queen_elizabeth", "usn_cvn_ford", "usn_cvn_nimitz", "cw90_nimitz", "fra_cvn_charles_de_gaulle", "usn_ddg_burke_iii"]:
		var ship := _unit(1, id)
		var a := _unit(2, "usn_helo_mh60r")
		a.home = ship
		a.recovery_base = ship
		a.flight_state = Unit.FlightState.RECOVERING
		var host := WorldPresentation.own_entry(ship)
		var blocked: Array = []
		for height in [0.0, 7.0, 18.0]:
			a.altitude_m = height
			var air := WorldPresentation.own_entry(a)
			scene.update(0.016, [air, host], air.key)
			var deck: Dictionary = scene._records[host.key]
			var body: Node3D = scene._records[air.key].root
			var frame := scene.follow_frame(air.key, a, scene.focus_frame(air.key))
			var hull: Node3D = deck.root
			for az in range(0, 360, 10):
				cam.orbit_az = az
				cam.orbit_pitch = 6.0
				cam.cut()
				var shot := cam.update(0.016, Vector2.ZERO, frame, Callable())
				var eye: Vector3 = shot.eye
				var hit := WorldScene._aboard_hit(deck, hull.global_transform.affine_inverse(), eye, eye.direction_to(body.global_position))
				if not hit.is_empty() and eye.distance_to(hull.global_transform * hit.position) < eye.distance_to(body.global_position) - 0.5:
					blocked.append([height, az])
		assert_true(blocked.is_empty(), "%s bridge blocks %s" % [id, blocked])
		a.home = null
		a.recovery_base = null
		scene.reset()
	scene.free()


func _on_final(id: int, type: String, ship: Unit) -> Unit:
	var a := _unit(id, type)
	a.recovery_base = ship
	a.position = ship.position + Vector2(.024, -.037)
	a.flight_state = Unit.FlightState.RECOVERING
	a.altitude_m = AviationManager.FINAL_APPROACH_ALTITUDE_M
	return a


func _over_deck(scene: WorldScene, key: String) -> Vector3:
	var deck := scene._flight_deck
	var jet: Node3D = scene._records[key].root
	return (deck.transform.affine_inverse() * jet.position) / deck._deck.w


func _vectors(jet: Node3D, expected: float) -> void:
	var ports: Array = jet.get_meta("vector_ports")
	assert_eq(ports.size(), 2, "one hinge for each pair")
	for hinge: Node3D in ports:
		var aft := hinge.basis * Vector3.LEFT
		assert_near(aft.x, -cos(expected), 0.0001, "aft thrust")
		assert_near(aft.y, -sin(expected), 0.0001, "downward thrust")


func test_harrier_brakes_abeam_and_settles_vertically_on_a_rolling_spot() -> void:
	var scene := _scene()
	var ship := _unit(1, "usn_lha_america")
	ship.speed_kn = 12.0
	ship.flooding = .22
	var a := _on_final(2, "usmc_fighter_av8b", ship)
	var host := WorldPresentation.own_entry(ship)
	var flight := WorldPresentation.own_entry(a)
	var pad := Vector2(15.438, -7.0)
	var previous := Vector3(-INF, INF, -INF)
	var at_hover := 0.0
	var history: Array = [a.position, a.altitude_m, a.heading_deg, a.fuel_s]
	for i in range(80, -1, -1):
		a.state_timer_s = 0.25 * i
		scene.sim_now = 20.0 - a.state_timer_s
		scene.update(0.016, [flight, host], flight.key)
		var jet: Node3D = scene._records[flight.key].root
		var local := _over_deck(scene, flight.key)
		assert_true(local.y <= previous.y + 0.001, "continuous descent")
		if i == 80:
			assert_true(local.z < -40.0 and local.x < -45.0, "clear the parked aircraft")
		if a.state_timer_s <= Motion.DESCENT_S:
			_vectors(jet, PI * 0.5)
			assert_true(Vector2(local.x, local.z).distance_to(pad) < .01)
			var deck := scene._flight_deck
			var attitude := (deck.transform.affine_inverse() * jet.transform).basis.orthonormalized()
			assert_near(1.0, attitude.y.dot(Vector3.UP), .0001)
			if a.state_timer_s == Motion.DESCENT_S:
				at_hover = local.y
			else:
				assert_true(local.y < previous.y)
		else:
			assert_true(local.z >= previous.z - .001 and local.x >= previous.x - .001)
		previous = local
		assert_eq(a.state_timer_s, 0.25 * i)
		assert_eq([a.position, a.altitude_m, a.heading_deg, a.fuel_s], history)
	assert_near(at_hover - previous.y, 15.0, .3)
	var plane: Node3D = scene._records[flight.key].root
	var lowest := WorldScene.AircraftPose.standing_bottom(plane) * plane.scale.x
	assert_near(previous.y * scene._flight_deck.scale.x * scene._flight_deck._deck.w + lowest, .01, .02)
	var held := plane.transform
	scene.paused = true
	scene.update(.25, [host, flight], host.key)
	assert_true(held.is_equal_approx(plane.transform), "pause holds landing and deck")
	_vectors(plane, PI * 0.5)
	ship.fire = AviationManager.DECK_FIRE_LIMIT + .01
	scene.update(.1, [host, flight], host.key)
	_vectors(plane, 0.0)
	assert_near(plane.position.y, a.altitude_m, .001, "no projection on a closed deck")
	ship.fire = 0.0
	scene.update(.1, [flight], flight.key)
	_vectors(plane, 0.0)
	assert_near(plane.position.y, a.altitude_m, .001, "no projection on a missing deck")
	scene.free()


func _lift_system(plane: Node3D, angle: float, lid: float) -> void:
	var port: Node3D = plane.get_meta("exhaust_pivot")
	var door: Node3D = plane.get_meta("lift_door")
	assert_eq(plane.get_meta("vector_ports").size(), 1)
	assert_near(port.rotation.z, angle, .001)
	assert_near(door.rotation.z, lid, .001)


func test_lightning_opens_before_rotation_and_keeps_its_pose_at_release() -> void:
	var scene := _scene()
	var ship := _unit(1, "usn_lha_america")
	var a := _unit(2, "usmc_fighter_f35b")
	a.home = ship
	ship.embarked.append(a)
	a.flight_state = Unit.FlightState.LAUNCHING
	a.fuel_s = a.spec.endurance_s
	var host := WorldPresentation.own_entry(ship)
	a.state_timer_s = 8.0
	scene.update(.1, [host], host.key)
	var roll: Node3D = scene._flight_deck.parked[a].node
	_lift_system(roll, 0.0, 0.0)
	a.state_timer_s = WorldScene.FlightDeck.ROLL_TIME_S * .5
	scene.update(.1, [host], host.key)
	_lift_system(roll, 0.0, Motion.LID_OPEN)
	a.state_timer_s = 0.0
	scene.update(.1, [host], host.key)
	_lift_system(roll, Motion.ROLL_VECTOR, Motion.LID_OPEN)
	var takeoff := scene._flight_deck.transform * roll.transform
	a.flight_state = Unit.FlightState.AIRBORNE
	a.altitude_m = AviationManager.DEPARTURE_ALTITUDE_M
	var flight := WorldPresentation.own_entry(a)
	scene.update(.0, [host, flight], flight.key)
	var released: Node3D = scene._records[flight.key].root
	_lift_system(released, Motion.ROLL_VECTOR, Motion.LID_OPEN)
	assert_true(released.position.distance_to(takeoff.origin) < .04)
	assert_true(released.basis.is_equal_approx(takeoff.basis))
	a.fuel_s -= 8.0
	scene.update(.1, [flight, host], flight.key)
	_lift_system(released, 0.0, 0.0)
	ship.embarked.clear()
	a.home = null
	scene.free()


func test_lightning_exhaust_follows_the_nozzle_and_resets_on_wave_off() -> void:
	var scene := _scene()
	scene.camera = Camera3D.new()
	scene.add_child(scene.camera)
	var ship := _unit(1, "usn_lha_america")
	var host := WorldPresentation.own_entry(ship)
	for id: String in ["usmc_fighter_f35b", "rn_fighter_f35b", "jasdf_fighter_f35b"]:
		var a := _on_final(2, id, ship)
		a.state_timer_s = Motion.DESCENT_S
		var flight := WorldPresentation.own_entry(a)
		scene.camera.position = Vector3(0, -600, 0)
		scene.update(.1, [host, flight], flight.key)
		var record: Dictionary = scene._records[flight.key]
		var jet: Node3D = record.root
		_lift_system(jet, PI * .5, Motion.LID_OPEN)
		var fan: Node3D = jet.get_meta("lift_fan")
		var fan_angle := fan.rotation.y
		scene.update(.1, [flight, host], flight.key)
		assert_true(not is_equal_approx(fan_angle, fan.rotation.y), "lift fan turns")
		var port: Node3D = jet.get_meta("exhaust_pivot")
		var glow := record.glow as MeshInstance3D
		assert_true(glow != null and record.get("second_glow") == null)
		if glow != null:
			assert_true(glow.visible)
			var rim := (jet.transform * port.transform).affine_inverse() * glow.position
			assert_true(rim.x < 0.0 and Vector2(rim.y, rim.z).length() < .001, str(rim))
			scene.camera.position = Vector3(0, 600, 0)
			scene.update(.1, [flight, host], flight.key)
			assert_true(not glow.visible, "no light through the upper fuselage")
		a.flight_state = Unit.FlightState.AIRBORNE
		a.recovery_base = null
		scene.update(.1, [flight, host], flight.key)
		_lift_system(jet, 0.0, 0.0)
		scene.reset()
	scene.free()


func test_two_vertical_returns_keep_their_spots_when_the_first_lands() -> void:
	var scene := _scene()
	for example: Array in [
			["usn_lha_america", "usmc_fighter_av8b", "usmc_fighter_av8b", Vector2(41.168, -7.0)],
			["usn_lhd_wasp", "usn_helo_mh60r", "usmc_fighter_av8b", Vector2(27.0, -7.65)],
			["rn_cvf_queen_elizabeth", "rn_fighter_f35b", "jasdf_fighter_f35b", Vector2(-50.4, -20.0)],
			["fra_lhd_mistral", "usn_helo_mh60r", "usn_helo_mh60r", Vector2(-7.96, -2.0)],
			["usn_cvn_ford", "usn_helo_mh60r", "usmc_fighter_av8b", Vector2(30.0, -8.0)]]:
		var ship := _unit(1, example[0])
		var a := _on_final(2, example[1], ship)
		var b := _on_final(3, example[2], ship)
		a.altitude_m = 0.0
		b.altitude_m = 0.0
		var host := WorldPresentation.own_entry(ship)
		var first := WorldPresentation.own_entry(a)
		var second := WorldPresentation.own_entry(b)
		scene.update(.016, [second, host, first], host.key)
		var previous := _over_deck(scene, second.key)
		assert_true(previous.distance_to(_over_deck(scene, first.key)) > 22.0, ship.spec.id)
		assert_true(Vector2(previous.x, previous.z).distance_to(example[3]) < .01, ship.spec.id)
		scene.update(.016, [host, second], second.key)
		assert_true(previous.distance_to(_over_deck(scene, second.key)) < .01, "no jump to the vacated stand")
		scene.reset()
	scene.free()


func test_harrier_launch_passes_the_nozzle_angle_to_the_airborne_view() -> void:
	var scene := _scene()
	var ship := _unit(1, "usn_lhd_wasp")
	var a := _unit(2, "usmc_fighter_av8b")
	a.fuel_s = a.spec.endurance_s
	a.home = ship
	ship.embarked.append(a)
	a.flight_state = Unit.FlightState.LAUNCHING
	a.state_timer_s = 5.0
	var host := WorldPresentation.own_entry(ship)
	scene.update(0.0, [host], host.key)
	var deck := scene._flight_deck
	_vectors(deck.parked[a].node, 0.0)
	a.state_timer_s = 0.0
	scene.update(0.0, [host], host.key)
	var rolling: Node3D = deck.parked[a].node
	var lift := deck.transform * rolling.transform
	_vectors(rolling, Motion.ROLL_VECTOR)
	a.flight_state = Unit.FlightState.AIRBORNE
	a.altitude_m = AviationManager.DEPARTURE_ALTITUDE_M
	var flight := WorldPresentation.own_entry(a)
	scene.update(0.0, [host, flight], host.key)
	var jet: Node3D = scene._records[flight.key].root
	_vectors(jet, Motion.ROLL_VECTOR)
	assert_true(jet.position.distance_to(lift.origin) < .04)
	assert_true(jet.basis.is_equal_approx(lift.basis))
	a.fuel_s -= 8.0
	scene.update(0.0, [flight, host], flight.key)
	_vectors(jet, 0.0)
	ship.embarked.clear()
	a.home = null
	scene.free()
