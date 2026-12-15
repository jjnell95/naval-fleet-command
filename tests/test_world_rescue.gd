extends TestCase
## The observer follows the active passenger booking. No clock of its own,
## no position or course changes, no extra information about a contact.

const Rescue := preload("res://scripts/ui/world_rescue.gd")


func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	scene.sim_now = 124.5
	scene.paused = true
	return scene


func _unit(id: int, model: String) -> Unit:
	var u := Unit.new()
	u.id = id
	u.spec = DataDB.platform(model)
	u.health = u.spec.health
	u.faction = "BLUE"
	u.speed_kn = 11.0
	u.heading_deg = 35.0
	u.callsign = model
	return u


func _rescue(ship: Unit, model := "uscg_mh60t", number := 2) -> Unit:
	var a := _unit(number, model)
	a.flight_state = Unit.FlightState.AIRBORNE
	a.position = RescueFlight.pickup_point(ship)
	a.altitude_m = RescueFlight.HOVER_M
	a.rescue_ship = ship
	a.rescue_slot = 0
	a.rescue_party = a.spec.rescue_seats
	ship.awaiting_rescue = a.rescue_party
	_phase(a, 0.5)
	return a


func _phase(a: Unit, part: float) -> void:
	a.rescue_elapsed_s = RescueFlight.transfer_time(a.rescue_party) * part / a.rescue_party


func _show(scene: WorldScene, a: Unit, key := "u:2") -> void:
	# Deliberately ask for the aircraft first.
	scene.update(1.0 / 60.0, [WorldPresentation.own_entry(a), WorldPresentation.own_entry(a.rescue_ship)], key)


func test_each_rescue_model_lowers_onto_the_moving_deck_and_carries_a_passenger() -> void:
	var scene := _scene()
	var lift := scene.rescue
	assert_eq(Rescue.HOOKS.size(), 11)
	var hosts := ["usns_tao_kaiser", "usns_epf_spearhead", "usns_take_lewis_clark", "usns_tao_john_lewis",
			"uscg_wagb_storis", "uscg_wagb_polar_star", "uscg_wagb_healy", "cw90_polar"]
	var n := 0
	for model: String in Rescue.HOOKS:
		var ship := _unit(1, hosts[n % hosts.size()])
		var a := _rescue(ship, model)
		var original := a.position
		var altitude := a.altitude_m
		ship.flooding = 0.24
		_show(scene, a)
		var host: Dictionary = scene._records["u:1"]
		var deck := Rescue.deck_point(host, 0)
		var aircraft: Node3D = scene._records["u:2"].root
		var socket: Vector3 = aircraft.transform * Rescue.HOOKS[model] + aircraft.basis.z.normalized() * Rescue.arm_length(model)
		assert_true(lift.visible and lift.aircraft == a and lift.rider.visible, model)
		assert_near(lift.basket.position.distance_to(deck), 0.0, 0.002, model)
		assert_true(lift.basket.basis.y.is_equal_approx(host.root.basis.y.normalized()), "follows the deck slope")
		var top := lift.cable.transform * Vector3(0, 0.5, 0)
		assert_near(top.distance_to(socket), 0.0, 0.002, "line meets the aircraft")
		assert_near(Vector2(deck.x - socket.x, deck.z - socket.z).length(), 0.0, 0.002, "above the marking")
		_phase(a, 0.76)
		_show(scene, a, "u:1")
		assert_true(lift.basket.position.y > deck.y + 4.0 and lift.rider.visible, "loaded and climbing")
		var held := lift.basket.transform
		_show(scene, a)
		assert_true(lift.basket.transform.is_equal_approx(held), "pause and switch observer")
		scene.reset()
		_show(scene, a)
		assert_true(lift.basket.transform.is_equal_approx(held), "recreated from the saved state")
		_phase(a, 1.15)
		_show(scene, a)
		assert_eq(lift.index, 2)
		assert_true(lift.rider.feet[0].global_position.y < lift.basket.position.y - 2.0, "waiting below the empty basket")
		assert_eq(a.position, original)
		assert_eq(a.altitude_m, altitude)
		assert_eq(ship.awaiting_rescue, a.rescue_party)
		assert_eq(a.people_aboard, 0)
		a.rescue_ship = null
		scene.reset()
		n += 1
	scene.free()


func test_lift_needs_both_friendly_entries_and_an_active_booking() -> void:
	var scene := _scene()
	var ship := _unit(1, "usns_tao_kaiser")
	var a := _rescue(ship)
	_show(scene, a)
	assert_true(scene.rescue.visible)
	scene.update(0.02, [WorldPresentation.own_entry(a)], "u:2")
	assert_true(not scene.rescue.visible, "off the observer")
	assert_true(not scene.focus_frame("u:2").has("pickup"))
	var plotted := WorldPresentation.own_entry(ship)
	plotted.kind = "plotted"
	assert_true(Rescue.align(a, scene._records["u:2"].root, {"u:1": {"entry": plotted}}, {}).is_empty())
	_show(scene, a, "u:3")
	assert_true(not scene.rescue.visible, "watching another flight")
	a.rescue_slot = 1
	_show(scene, a)
	assert_true(not scene.rescue.visible, "next in line")
	assert_true(not scene.focus_frame("u:2").has("pickup"))
	a.rescue_slot = 0
	a.people_aboard = a.rescue_party
	_show(scene, a)
	assert_true(not scene.rescue.visible, "returning")
	a.people_aboard = 0
	ship.faction = "RED"
	assert_true(Rescue.align(a, scene._records["u:2"].root, scene._records, {}).is_empty())
	assert_true(Rescue.destination(a) == null)
	scene.reset()
	assert_true(scene.rescue.aircraft == null)
	a.rescue_ship = null
	scene.free()


func test_default_orbit_shows_both_ends_of_the_line_over_a_wide_and_a_narrow_pane() -> void:
	var scene := _scene()
	var rig := WorldCamera.new()
	var ship := _unit(1, "usns_tao_kaiser")
	for id: String in Rescue.HOOKS:
		var a := _rescue(ship, id)
		_show(scene, a)
		var subject := scene.focus_frame("u:2")
		var relative: Vector3 = subject.pickup.spot - subject.position
		for aspect in [1.33, 1.78, 2.65, 3.4]:
			rig.viewport_aspect = aspect
			for az in range(0, 360, 30):
				rig.orbit_az = az
				rig.cut()
				var shot := rig.frame_shot(0.016, Vector2.ZERO, subject, Callable())
				var eye: Vector3 = shot.eye
				var back: Vector3 = (eye - shot.look).normalized()
				var right := Vector3.UP.cross(back).normalized()
				var above := back.cross(right)
				var bounds := 0.0
				for point: Vector3 in subject.airframe + [subject.attitude.inverse() * relative]:
					var offset: Vector3 = subject.position + subject.attitude * point - eye
					var half := -back.dot(offset) * tan(deg_to_rad(WorldCamera.FOV_DEG * 0.5))
					if half < 0.1:
						bounds = INF
						break
					bounds = maxf(bounds, maxf(absf(offset.dot(right)), absf(offset.dot(above)) * aspect) / half)
				assert_true(bounds <= 0.78, "%s aspect %.2f at %d° fills %.2f" % [id, aspect, az, bounds])
		a.rescue_ship = null
	scene.free()


func test_player_can_follow_a_lift_save_the_view_and_return_to_the_previous_orbit() -> void:
	Terrain.clear()
	var sim := Simulation.new()
	sim.unit_manager = UnitManager.new()
	sim.track_manager = TrackManager.new()
	var ship := _unit(1, "usns_take_lewis_clark")
	var a := _rescue(ship, "usmc_ch53k")
	sim.unit_manager.add_unit(ship)
	sim.unit_manager.add_unit(a)
	var chart := TacticalMap.new()
	chart.simulation = sim
	chart.unit_manager = sim.unit_manager
	chart.track_manager = sim.track_manager
	var view := WorldView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(584, 220)
	view.map = chart
	view.simulation = sim
	chart.select_units([a])
	view.set_orbit(136.0, 12.0, 1.2)
	view._process(0.016)
	assert_true(view._lift_button.visible and not view._board_button.visible)
	assert_eq(view._lift_button.text, "Hoist")
	view._lift_button.pressed.emit()
	view._zoom_by(0.77)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = view.size * 0.5
	press.pressed = true
	view._gui_input(press)
	var release := press.duplicate() as InputEventMouseButton
	release.position += Vector2(28, 14)
	release.pressed = false
	view._gui_input(release)
	assert_near(view._lift.pan, 8.12)
	assert_near(view._lift.pitch, 3.5)
	view._process(0.016)
	assert_eq(view._lift_button.text, "Orbit")
	assert_true(view._motion_label.text.contains("Lift 1 of 8"))
	var previous := view._scene.camera.transform
	var saved := view.capture_camera_view()
	assert_near(view.rig.zoom, 1.2)
	assert_near(view.rig.orbit_az, 136.0)
	view.set_camera_mode(WorldCamera.FLYBY)
	assert_true(view._lift.flight == null)
	view.restore_camera_view(saved)
	view._process(0.016)
	assert_true(view._lift.flight == a)
	assert_true(previous.is_equal_approx(view._scene.camera.transform))
	view._lift_button.pressed.emit()
	view._process(0.016)
	assert_true(view._lift.flight == null and not view.capture_camera_view().has("lift"))
	assert_near(view.rig.zoom, 1.2)
	view._lift_button.pressed.emit()
	a.people_aboard = a.rescue_party
	a.rescue_slot = -1
	view._process(0.016)
	assert_true(view._lift.flight == null and not view._lift_button.visible, "handover complete")
	view.restore_camera_view(saved)
	assert_true(view._lift.flight == null)
	assert_true(chart.selected == [a])
	a.rescue_ship = null
	view.free()
	chart.free()
	sim.unit_manager.free()
	sim.track_manager.free()
	sim.free()


func test_ankles_and_boot_tops_stay_together_as_feet_cross_the_rail() -> void:
	var scene := _scene()
	var ship := _unit(1, "usns_tao_kaiser")
	var a := _rescue(ship)
	_show(scene, a)
	var lift := scene.rescue
	var separation := 0.0
	var stretch := 0.0
	for i in 101:
		var phase := float(i) / 100.0
		lift.rider.board(Transform3D.IDENTITY, phase)
		lift.handler.guide(Basis.IDENTITY, Vector3.ZERO, phase)
		for person: Node3D in [lift.rider, lift.handler]:
			for side in 2:
				var ankle: Node3D = person.legs[side][1]
				var tip := ankle.transform * Vector3(0, -0.420, 0)
				separation = maxf(separation, tip.distance_to(person.feet[side].position))
				for part: Node3D in person.legs[side] + person.arms[side]:
					stretch = maxf(stretch, absf(part.scale.y - 1.0))
	assert_near(separation, 0.0, 0.0001)
	assert_near(stretch, 0.0, 0.0001)
	a.rescue_ship = null
	scene.free()
