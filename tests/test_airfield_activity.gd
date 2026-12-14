extends TestCase

const Field := preload("res://scripts/ui/world_airfield.gd")
const Deck := preload("res://scripts/ui/world_carrier_deck.gd")


func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func _base(id := Field.MODERN) -> Unit:
	var field := Unit.new()
	field.id = 1
	field.faction = "BLUE"
	field.spec = DataDB.platform(id)
	field.health = field.spec.health
	field.heading_deg = 117.0
	field.position = Vector2(2.0, 1.5)
	return field


func _assign(field: Unit, id: String) -> Unit:
	var plane := Unit.new()
	plane.spec = DataDB.platform(id)
	plane.id = field.embarked.size() + 2
	plane.health = plane.spec.health
	plane.faction = field.faction
	plane.heading_deg = field.heading_deg
	plane.position = field.position
	plane.home = field
	field.embarked.append(plane)
	return plane


func _release(field: Unit) -> void:
	for a: Unit in field.embarked:
		a.home = null
		a.recovery_base = null
	field.embarked.clear()


## Use the actual parked geometry with gear extended and rotors at rest.
## The largest aircraft must clear the adjacent bay, crates and taxiway.
func test_parked_aircraft_fit_the_painted_stands_in_both_periods() -> void:
	var deck := Deck.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(deck)
	var widest := 0.0
	var count := 0
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain != "air":
			continue
		var plane := Unit.new()
		plane.spec = spec
		var model := deck._airframe(plane, false)
		var mesh: MeshInstance3D = model.node
		var bounds := mesh.get_aabb()
		var to_metres := Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * model.scale), Vector3.ZERO)
		var parked := to_metres * bounds
		widest = maxf(widest, parked.size.x)
		assert_true(maxf(absf(parked.position.x), parked.end.x) < 46.0, spec.id + " within the bay lines")
		assert_true(parked.position.z - 96.0 > -151.0 and parked.end.z - 96.0 < -36.0, spec.id + " clear fore and aft")
		assert_near(parked.position.y, model.bottom * model.scale, 0.09, spec.id + " wheels on the concrete")
		deck.parked[plane] = model
		deck._store(plane)
		count += 1
	assert_true(count >= 87 and widest > 60.0)
	for id: String in [Field.MODERN, Field.PERIOD]:
		var spots := Field.stands(id)
		assert_eq(spots.size(), 14 if id == Field.MODERN else 11)
		var left := -855 if id == Field.MODERN else -740
		var right := 810 if id == Field.MODERN else 538
		for stand: Vector3 in spots:
			assert_eq((int(stand.x) - left - 64) % 112, 0, "a painted stop line")
			assert_true(stand.x - 46.0 > left and stand.x + 46.0 < right)
			assert_eq(stand.y, -96.0)
			for other in spots:
				if stand != other:
					assert_true(absf(stand.x - other.x) > widest)
	deck.free()


func test_the_last_launch_frame_and_first_flying_frame_match() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	for id: String in ["usaf_c5m", "usaf_c17a", "usaf_hh60w", "usmc_mv22b", "cw90_c141b", "cw90_hh3f",
			"cw90_c9a", "cw90_c9b", "usaf_c37a", "usn_c37b"]:
		var field := _base(Field.PERIOD if id.begins_with("cw90") else Field.MODERN)
		var a := _assign(field, id)
		a.flight_state = Unit.FlightState.LAUNCHING
		var e := WorldPresentation.own_entry(field)
		a.state_timer_s = 12.0
		scene.update(0.01, [e], e.key)
		var first: Vector3 = deck.parked[a].node.global_position
		a.state_timer_s = 0.0
		scene.update(0.01, [e], e.key)
		var release: Transform3D = deck.parked[a].node.global_transform
		assert_true(is_equal_approx(first.distance_to(release.origin), 0.0) if a.spec.can_hover else first.distance_to(release.origin) > 800.0)
		a.flight_state = Unit.FlightState.AIRBORNE
		a.fuel_s = a.spec.endurance_s
		a.altitude_m = 0.0 if a.spec.can_hover else AviationManager.DEPARTURE_ALTITUDE_M
		var flight := WorldPresentation.own_entry(a)
		scene.update(0.01, [flight, e], e.key)
		var model: Node3D = scene._records[flight.key].root
		assert_true(deck.parked.is_empty())
		assert_true(release.origin.distance_to(model.global_position) < 0.08, id + " release position")
		assert_true(release.basis.is_equal_approx(model.global_basis), id + " release attitude")
		scene.update(0.01, [], "")
		_release(field)
	scene.free()


func _local(frame: Node3D, model: Node3D) -> Vector3:
	return frame.basis.orthonormalized().transposed() * (model.position - frame.position)


func test_concurrent_arrivals_keep_their_spaces_and_do_not_change_chart_state() -> void:
	var scene := _scene()
	var base := _base()
	var entry := WorldPresentation.own_entry(base)
	var flights: Array[Dictionary] = []
	for id: String in ["usaf_c5m", "usaf_c17a", "usaf_c130j30"]:
		var a := _assign(base, id)
		a.recovery_base = base
		a.flight_state = Unit.FlightState.RECOVERING
		a.state_timer_s = 1.0
		a.position += Vector2(0.04, 0.03)
		flights.append(WorldPresentation.own_entry(a))
	scene.update(0.0, [flights[2], entry, flights[0], flights[1]], entry.key)
	var batch := scene._flight_deck._shade.multimesh
	assert_eq(batch.visible_instance_count, 19, "ground marks beneath all three flights on final")
	var field: Node3D = scene._records[entry.key].root
	var present: Array[Vector3] = []
	for e: Dictionary in flights:
		var a: Unit = e.unit
		var model: Node3D = scene._records[e.key].root
		var pos := _local(field, model)
		assert_near(pos.z, Field.STRIP_Z, 0.01)
		assert_true(pos.x > 350.0 and pos.x < 1100.0)
		for other in present:
			assert_true(absf(other.x - pos.x) > 90.0)
		present.append(pos)
		assert_eq(a.altitude_m, 0.0)
		assert_eq(a.position, base.position + Vector2(0.04, 0.03))
		assert_eq(a.state_timer_s, 1.0)
		assert_eq(a.flight_state, Unit.FlightState.RECOVERING)
	scene.update(0.0, [entry, flights[1], flights[2]], flights[2].key)
	assert_eq(batch.visible_instance_count, 12, "clear marks for a departed flight")
	for i in [1, 2]:
		var model: Node3D = scene._records[flights[i].key].root
		assert_true(present[i].is_equal_approx(_local(field, model)), "no jump to a vacated space")
	scene.free()
	_release(base)


func test_a_visiting_helicopter_lands_clear_of_the_parked_row_and_hidden_fields_do_not_affect_it() -> void:
	var scene := _scene()
	var base := _base()
	var home := _base()
	home.id = 30
	home.position.x += 32.0
	var a := _assign(home, "usaf_hh60w")
	a.recovery_base = base
	a.position = base.position + Vector2(0.02, -0.05)
	a.flight_state = Unit.FlightState.RECOVERING
	var e := WorldPresentation.own_entry(base)
	var flight := WorldPresentation.own_entry(a)
	_assign(base, "usaf_c17a")
	scene.update(0.0, [e, flight], flight.key)
	var rec: Dictionary = scene._records[e.key]
	var model: Node3D = scene._records[flight.key].root
	var at := _local(rec.root, model)
	assert_near(at.z, Field.TAXI_Z, 0.01)
	assert_true(at.x > 80.0 and at.x < 450.0)
	assert_eq(scene._flight_deck.ship, base)
	assert_eq(scene._flight_deck.parked.size(), 1)
	var actual := INF
	for part: MeshInstance3D in model.get_meta("model_meshes"):
		# A rotated bounding box puts the empty corner under the ground
		# when the nose is raised. Measure the wheel vertices themselves.
		for i in part.mesh.get_surface_count():
			for point: Vector3 in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				actual = minf(actual, (part.global_transform * point).y)
	assert_near(actual, scene._flight_deck.position.y + Field.TAXI - Field.APRON, 0.04)
	var seen := WorldPresentation.visual_entry(base, null, false)
	scene.update(0.0, [seen, flight], flight.key)
	assert_eq(scene._flight_deck.ship, null)
	assert_true(scene._flight_deck.parked.is_empty())
	assert_true(model.position.is_equal_approx(WorldPresentation.to_world(a.position, scene.origin_nm, 0.0)))
	scene.free()
	_release(home)
	_release(base)


func test_only_the_observed_airfield_lights_its_apron_at_night() -> void:
	var scene := _scene()
	var base := _base()
	var entry := WorldPresentation.own_entry(base)
	var deck := scene._flight_deck
	scene.set_time_of_day(Vector3(0.3, 0.65, 0.7).normalized(), 40.0)
	scene.update(0.0, [entry], entry.key)
	assert_true(deck._floods == null)
	scene.set_time_of_day(Vector3(0.3, -0.65, 0.7).normalized(), -40.0)
	scene.update(0.0, [entry], entry.key)
	var lamps := deck._floods
	assert_true(lamps != null and lamps.is_visible_in_tree())
	if lamps != null:
		assert_eq(lamps.get_child_count(), 6)
		var lamp: SpotLight3D = lamps.get_child(2)
		var strength := lamp.light_energy
		assert_true(strength > 0.0 and not lamp.shadow_enabled)
		scene.set_time_of_day(Vector3(0.3, 0.0, 0.7).normalized(), 0.0)
		scene.update(0.0, [entry], entry.key)
		assert_true(lamp.light_energy < strength and lamp.light_energy > 0.0)
		var old := _base(Field.PERIOD)
		old.id = 7
		var other := WorldPresentation.own_entry(old)
		scene.update(0.0, [entry, other], other.key)
		assert_true(deck._floods == lamps and lamps.visible)
		assert_eq(lamps.get_child_count(), 6)
		assert_true(not lamps.get_child(5).visible)
		scene.set_time_of_day(Vector3(0.3, 0.65, 0.7).normalized(), 40.0)
		scene.update(0.0, [other], other.key)
		assert_true(not lamps.is_visible_in_tree())
		scene.update(0.0, [], "")
		assert_true(deck.ship == null)
	scene.free()


func test_elevated_island_does_not_skip_the_first_seconds_of_climb() -> void:
	var scene := _scene()
	var base := _base()
	var aircraft := _assign(base, "usaf_c5m")
	var field := WorldPresentation.own_entry(base)
	aircraft.flight_state = Unit.FlightState.LAUNCHING
	scene.update(0.01, [field], field.key)
	# Reproduce the Marianas height difference on a headless renderer.
	scene._ground[field.key][1] = 106.0
	scene.paused = true
	scene.update(0.01, [field], field.key)
	var last_roll: Vector3 = scene._flight_deck.parked[aircraft].node.global_position
	aircraft.flight_state = Unit.FlightState.AIRBORNE
	aircraft.fuel_s = aircraft.spec.endurance_s
	aircraft.speed_kn = 150.0
	aircraft.altitude_m = 455.0
	var flight := WorldPresentation.own_entry(aircraft)
	scene.update(0.01, [flight, field], field.key)
	var rec: Dictionary = scene._records[flight.key]
	assert_true(last_roll.distance_to(rec.root.global_position) < 0.08)
	assert_eq(aircraft.altitude_m, 455.0)
	assert_eq(rec.pose.gear, 1.0)
	var previous: float = rec.root.position.y
	for tick in range(1, 50):
		aircraft.altitude_m += 20.0
		aircraft.fuel_s -= 1.0
		aircraft.position += Geo.heading_to_vector(base.heading_deg) * 0.055
		flight = WorldPresentation.own_entry(aircraft)
		scene.sim_now = tick
		scene.update(0.01, [field, flight], field.key)
		var climb: float = rec.root.position.y - previous
		assert_true(climb > 0.0 and climb < 50.0, "at %ds the model climbed %.2fm" % [tick, climb])
		if tick == 4:
			assert_eq(rec.pose.gear, 0.0, "single steps advance the climb animation")
		previous = rec.root.position.y
	assert_near(previous, aircraft.altitude_m, 0.01)
	aircraft.fuel_s = aircraft.spec.endurance_s
	aircraft.position = base.position
	flight = WorldPresentation.own_entry(aircraft)
	scene.update(0.01, [flight], flight.key)
	assert_near(rec.root.position.y, aircraft.altitude_m, 0.01, "no hidden field correction")
	scene.free()
	_release(base)


func test_apron_shadows_follow_the_wheels_through_takeoff_and_field_changes() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var field := _base()
	var e := WorldPresentation.own_entry(field)
	var aircraft := _assign(field, "usaf_c5m")
	aircraft.flight_state = Unit.FlightState.STOWED
	scene.update(0.01, [e], e.key)
	var shade := deck._shade
	assert_true(shade != null and shade.visible)
	if shade != null:
		var batch := shade.multimesh
		var tyre_marks: Array = deck.parked[aircraft].tyres
		assert_eq(tyre_marks.size(), 5, "one for the nose and each of the four main trucks")
		assert_eq(batch.visible_instance_count, 7, "cabin, wings and five wheel groups")
		var plane: MeshInstance3D = deck.parked[aircraft].node
		var floor_frame := Deck.ApronShadow.on_pavement(plane.transform, Field.APRON, deck._deck.w)
		for i in tyre_marks.size():
			var tyre: Vector4 = tyre_marks[i]
			var under := plane.transform * Vector3(tyre.x, 0, tyre.y)
			var ink := floor_frame * Vector3(tyre.x, 0, tyre.y)
			# The dummy renderer does not support MultiMesh readback.
			if DisplayServer.get_name() != "headless":
				assert_true(batch.get_instance_transform(i + 2).origin.is_equal_approx(ink))
				assert_true(batch.get_instance_color(i + 2).a > 0.6)
			assert_near(ink.x, under.x, 0.0001)
			assert_near(ink.z, under.z, 0.0001)
		aircraft.flight_state = Unit.FlightState.LAUNCHING
		aircraft.state_timer_s = 10.0
		scene.update(0.01, [e], e.key)
		assert_eq(batch.visible_instance_count, 7, "retire the parked imprint during the roll")
		if DisplayServer.get_name() != "headless":
			assert_near(batch.get_instance_transform(0).origin.z, Field.STRIP_Z * deck._deck.w, 0.0001)
		aircraft.state_timer_s = 0.0
		scene.update(0.01, [e], e.key)
		assert_eq(batch.visible_instance_count, 0, "clear the runway at liftoff")
		scene.update(0.01, [], "")
		assert_true(not shade.visible)
		var old := _base(Field.PERIOD)
		var other := WorldPresentation.own_entry(old)
		_assign(old, "cw90_kc10a").flight_state = Unit.FlightState.STOWED
		scene.update(0.01, [other], other.key)
		assert_eq(deck._shade, shade, "one pool for both periods")
		assert_eq(batch.visible_instance_count, 6, "the KC-10A has a centreline gear unit")
		_release(old)
	scene.free()
	_release(field)
