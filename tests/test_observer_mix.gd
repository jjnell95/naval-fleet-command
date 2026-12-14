extends TestCase

const Mix := preload("res://scripts/ui/observer_mix.gd")


func _unit(id: String) -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform(id)
	u.faction = "BLUE"
	u.health = u.spec.health
	u.speed_kn = u.spec.max_speed_kn * 0.6
	if u.is_aircraft():
		u.flight_state = Unit.FlightState.AIRBORNE
		u.altitude_m = 600.0
	return u


func test_motors_and_wash_follow_the_observed_motion_and_camera() -> void:
	var mix := Mix.new()
	var prop := _unit("usn_transport_c2a")
	var jet := _unit("usn_fighter_fa18e")
	var helo := _unit("usn_helo_mh60r")
	var boat := _unit("usn_ssn_virginia")
	boat.depth_m = 90.0
	for u: Unit in [prop, jet, helo, boat]:
		assert_true(mix.follow(u, Vector3.FORWARD * 20.0, 15.0, u == boat, false))
		assert_eq(mix.motor, {prop: "engine", jet: "jet", helo: "rotor", boat: "boat"}[u])
		var before := mix.pitch.y
		var close := mix.levels
		u.speed_kn *= 0.5
		mix.follow(u, Vector3.FORWARD * 200.0, 15.0, u == boat, false)
		assert_true(mix.pitch.y < before and mix.levels.y < close.y)
	mix.follow(prop, Vector3.FORWARD, 10.0, false, true)
	var approach := mix.pitch
	mix.follow(prop, Vector3.BACK, 10.0, false, true)
	assert_true(mix.pitch.y < approach.y, "a pass drops in pitch")
	boat.comms_enabled = true
	assert_true(not mix.follow(boat, Vector3.ZERO, 80.0, true, false))
	assert_eq(SoundFx.hum_for(boat), "")
	prop.flight_state = Unit.FlightState.TURNAROUND
	assert_true(not mix.follow(prop, Vector3.ZERO, 10.0, false, false))


func test_only_the_large_live_camera_drives_the_ambient_pair() -> void:
	var fx: Node = SoundFx
	var saved := [fx.enabled, fx.ambient_enabled, fx._ambient_active, fx._sea_state, fx._hum, fx._speech_active, SimClock.paused]
	fx.enabled = true
	fx.set_ambient_enabled(true, false)
	fx.set_ambient(true, 2, "engine")
	fx.set_crew_speaking(false)
	SimClock.set_paused(false)
	var sim := Simulation.new()
	sim.unit_manager = UnitManager.new()
	sim.track_manager = TrackManager.new()
	var prop := _unit("usn_transport_c2a")
	var boat := _unit("usn_ssn_virginia")
	boat.depth_m = 90.0
	sim.unit_manager.add_unit(prop)
	sim.unit_manager.add_unit(boat)
	var map := TacticalMap.new()
	map.simulation = sim
	map.unit_manager = sim.unit_manager
	map.track_manager = sim.track_manager
	var view := WorldView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(900, 520)
	view.simulation = sim
	view.map = map
	map.select_units([prop])
	view._process(0.02)
	assert_true(not fx._observing, "the chart retains its ordinary mix in the small layout")
	view.set_layout_state(false, true)
	view._process(0.02)
	fx._process(0.5)
	assert_true(fx._observing and fx.ambient_playing())
	assert_eq(fx._sea_player.stream, fx._ambient.rotor)
	var normal: Vector2 = fx.ambient_targets()
	fx.set_crew_speaking(true)
	assert_near(normal.y - fx.ambient_targets().y, fx.DUCK_DB)
	fx.set_crew_speaking(false)
	SimClock.set_paused(true)
	assert_true(not fx._observing and not fx.ambient_playing(), "pause clears the observer immediately")
	SimClock.set_paused(false)
	view._process(0.02)
	view.hide()
	assert_true(not fx._observing)
	view.show()
	view._process(0.02)
	view.set_suspended(true)
	assert_true(not fx._observing)
	view.set_suspended(false)
	view.set_layout_state(true, false)
	map.select_units([boat])
	view._process(0.02)
	assert_true(fx._observing and fx._observer.motor == "boat")
	boat.comms_enabled = true
	view._process(0.02)
	assert_true(not fx._observing and not fx.ambient_playing(), "loss of a report stops the live sound")
	map.select_units([prop])
	view._process(0.02)
	fx.set_ambient(false, 2, "")
	view._process(0.02)
	assert_true(not fx._observing, "no observer on the desk or in replay")
	fx.set_ambient(true, 2, "engine")
	view._process(0.02)
	fx.set_ambient_enabled(false, false)
	assert_true(not fx._observing and not fx.ambient_playing())
	fx.set_ambient_enabled(true, false)
	view._process(0.02)
	fx.toggle()
	assert_true(not fx._observing and not fx.ambient_playing(), "master mute silences both layers")
	fx.toggle()
	view._process(0.02)
	view.set_layout_state(false, false)
	assert_true(not fx._observing)
	view.free()
	map.free()
	sim.unit_manager.free()
	sim.track_manager.free()
	sim.free()
	fx.enabled = saved[0]
	fx.set_ambient_enabled(saved[1], false)
	fx.set_ambient(saved[2], saved[3], saved[4])
	fx.set_crew_speaking(saved[5])
	SimClock.set_paused(saved[6])


func test_aircraft_with_animated_propellers_use_the_propeller_sound() -> void:
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain != "air":
			continue
		var model := (load("res://assets/models/%s.glb" % spec.id) as PackedScene).instantiate()
		var motor := Mix.aircraft_motor(_unit(spec.id))
		if spec.can_hover:
			assert_eq(motor, "rotor", spec.id)
		elif model.find_child("PropellerPivot*", true, false) != null:
			assert_eq(motor, "engine", spec.id)
		model.free()
