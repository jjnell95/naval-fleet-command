extends TestCase

const Art := WorldScene.LightPoints


func _scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func _carrier(model: String, id := 1) -> Unit:
	var host := Unit.new()
	host.spec = DataDB.platform(model)
	host.callsign = "USS Exercise (CVN %d)" % (68 + id)
	host.health = host.spec.health
	host.id = id
	host.faction = "BLUE"
	host.heading_deg = 52.0
	host.speed_kn = 17.0
	for aircraft: String in host.spec.default_air_wing:
		for i in int(host.spec.default_air_wing[aircraft]):
			var u := Unit.new()
			u.spec = DataDB.platform(aircraft)
			u.id = id * 100 + host.embarked.size()
			u.home = host
			u.faction = host.faction
			u.flight_state = Unit.FlightState.STOWED
			u.health = u.spec.health
			host.embarked.append(u)
	return host


func _release(host: Unit) -> void:
	for u in host.embarked:
		u.home = null
	host.embarked.clear()


func test_single_surface_per_parked_aircraft_and_deck_roll_on_every_hull() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	assert_true(Art.FLIGHT_DECKS.size() >= 8)
	for id: String in Art.FLIGHT_DECKS:
		var host := _carrier(id)
		host.flooding = 0.2
		var e := WorldPresentation.own_entry(host)
		scene.update(0.02, [e], e.key)
		var rec: Dictionary = scene._records[e.key]
		var hull: Node3D = rec.root
		var markings: Vector4 = Art.FLIGHT_DECKS[id]
		var offset := Vector3(markings.x, markings.y, markings.z)
		assert_true(deck.transform.is_equal_approx(hull.transform.translated_local(offset)), id)
		assert_eq(deck.parked.size(), mini(host.embarked.size(), deck._layout.size()), id)
		if Art.DECK_LAMPS.has(id):
			deck._light_deck(id)
			assert_eq(deck._edge.multimesh.instance_count, 48, id)
			for point: Vector3 in Art.DECK_LAMPS[id]:
				assert_true(absf(point.x) < host.spec.length_m * 0.5 and point.y > 0.0, id)
		var types := {}
		for a: Unit in deck.parked:
			types[a.spec.id] = true
			var node := deck.parked[a].node as MeshInstance3D
			assert_true(node != null and node.visible, a.spec.id)
			if node != null:
				assert_eq(node.mesh.get_surface_count(), 1, a.spec.id)
				var floor_m := (node.transform * node.get_aabb()).position.y / markings.w
				assert_near(floor_m, 0.08, 0.08, "%s sits on its wheels" % a.spec.id)
		assert_eq(types.size(), host.spec.default_air_wing.size(), "representative air wing on " + id)
		var bow := rec.bow as MeshInstance3D
		var wet: Vector3 = Art.WATER_CONTACT[id] * hull.scale.x
		var heading := WorldPresentation.heading_vector(host.heading_deg)
		assert_near(bow.position.dot(heading), (wet.x + wet.y) * 0.5, 0.001, id)
		assert_near(bow.scale.x, (wet.y - wet.x) * 1.5, 0.01, "spray follows hull, not deck edge")
		scene.reset()
		assert_true(deck.parked.is_empty() and deck.ship == null)
		_release(host)
	scene.free()


func test_departing_aircraft_leaves_a_vacancy_until_its_own_return() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var host := _carrier("usn_cvn_ford")
	var e := WorldPresentation.own_entry(host)
	scene.update(0.0, [e], e.key)
	var a := host.embarked[0]
	var waiting := host.embarked[1]
	var place: Transform3D = deck.parked[a].node.transform
	var slot: int = deck.spots[a]
	a.flight_state = Unit.FlightState.LAUNCHING
	a.state_timer_s = 4.0
	waiting.flight_state = Unit.FlightState.LAUNCHING
	waiting.state_timer_s = 30.0
	scene.update(0.0, [e], e.key)
	assert_eq(deck.next_off, a)
	assert_eq(deck.parked.size(), 8)
	assert_true(deck.parked[a].moving and not deck.parked[waiting].moving)
	var roll: Node3D = deck.parked[a].node
	var start := roll.transform
	scene.paused = true
	scene.update(1.0, [e], e.key)
	assert_eq(roll.transform, start)
	scene.paused = false
	a.state_timer_s = 0.1
	scene.update(0.0, [e], e.key)
	assert_true(roll.position.x > start.origin.x)
	a.flight_state = Unit.FlightState.AIRBORNE
	a.altitude_m = 50.0
	scene.update(0.0, [e], e.key)
	assert_eq(deck.next_off, waiting)
	assert_true(not deck.parked.has(a))
	assert_eq(deck.parked.size(), 7)
	a.flight_state = Unit.FlightState.RECOVERING
	scene.update(0.0, [e], e.key)
	assert_true(not deck.parked.has(a))
	a.flight_state = Unit.FlightState.TURNAROUND
	scene.update(0.0, [e], e.key)
	assert_eq(deck.spots[a], slot)
	assert_eq(deck.parked[a].node.transform, place)
	assert_eq(deck.parked.size(), 8)
	a.alive = false
	scene.update(0.0, [e], e.key)
	assert_true(not deck.parked.has(a))
	host.departed = true
	scene.update(0.0, [e], e.key)
	assert_true(not deck.visible)
	assert_true(deck.parked.is_empty())
	scene.free()
	_release(host)


func test_deck_and_hull_paint_never_follow_a_contact_or_recycled_model() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var host := _carrier("usn_cvn_nimitz")
	var second := _carrier("usn_cvn_nimitz", 2)
	var e := WorldPresentation.own_entry(host)
	var b := WorldPresentation.own_entry(second)
	scene.update(0.0, [e, b], e.key)
	var hull: Node3D = scene._records[e.key].root
	var labels: Array = hull.get_meta("bow_numbers")
	assert_eq(labels.size(), 3)
	for board: Label3D in labels:
		assert_eq(board.text, "69")
	scene.update(0.0, [e, b], b.key)
	assert_eq(deck.ship, second)
	assert_eq(deck.parked.size(), 8)
	assert_eq(deck.get_child_count(), 8 + host.spec.default_air_wing.size() + 1, "one aircraft pool and one shadow batch across carriers")
	scene.update(0.0, [b], b.key)
	var sighted := WorldPresentation.visual_entry(host, null, false)
	scene.update(0.0, [sighted, b], sighted.key)
	assert_eq(scene._records[e.key].root, hull)
	for board: Label3D in labels:
		assert_true(not board.visible)
		assert_eq(board.text, "")
	assert_true(deck.parked.is_empty() and deck.ship == null)
	assert_true(not deck.visible)
	second.callsign = "Flight 10"
	scene.update(0.0, [b], b.key)
	for board: Label3D in scene._records[b.key].root.get_meta("bow_numbers"):
		assert_true(not board.visible)
	scene.free()
	_release(host)
	_release(second)


func test_returning_tiltrotor_and_focused_aircraft_only_see_a_nearby_own_deck() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var host := _carrier("usn_lhd_wasp")
	var a: Unit = host.embarked.back()
	assert_eq(a.spec.id, "usn_cmv22b")
	a.flight_state = Unit.FlightState.RECOVERING
	a.altitude_m = 0.0
	var e := WorldPresentation.own_entry(host)
	a.position = Vector2(0.03, -0.01)
	var air := WorldPresentation.own_entry(a)
	scene.update(0.01, [air, e], air.key)
	assert_eq(deck.parked.size(), 3)
	var plane: Node3D = scene._records[air.key].root
	var actual := INF
	for leg: Node3D in plane.get_meta("gear"):
		for rubber: MeshInstance3D in leg.find_children("rubber*", "MeshInstance3D", true, false):
			actual = minf(actual, (rubber.global_transform * rubber.get_aabb()).position.y)
	assert_near(actual, deck.position.y, 0.2, "tiltrotor wheels touch the deck")
	assert_eq(a.altitude_m, 0.0)
	var local := deck.transform.affine_inverse() * plane.position
	assert_near(local.z / deck._deck.w, -7.65, 0.01, "aligned with Wasp's deck circles")
	assert_near(local.x, 0.0, 0.001)
	var other := _carrier("usn_cvn_ford", 4)
	other.position = Vector2(0, 18)
	a.recovery_base = other
	scene.update(0.01, [air, WorldPresentation.own_entry(other), e], air.key)
	assert_eq(deck.ship, host, "a transfer lifts from the sending deck")
	a.position = other.position
	scene.update(0.01, [WorldPresentation.own_entry(a), WorldPresentation.own_entry(other), e], air.key)
	assert_eq(deck.ship, other, "and lands on the receiving deck")
	a.recovery_base = null
	a.position = Vector2.ZERO
	_release(other)
	var sighted := WorldPresentation.visual_entry(host, null, false)
	scene.update(0.0, [sighted, air], air.key)
	assert_true(not deck.visible)
	a.position = Vector2(40, 0)
	scene.update(0.0, [e, WorldPresentation.own_entry(a)], air.key)
	assert_true(not deck.visible)
	host.embarked[0].faction = "RED"
	host.embarked[1].departed = true
	scene.update(0.0, [e], e.key)
	assert_eq(deck.parked.size(), 1)
	scene.free()
	_release(host)


func test_edge_lights_and_spot_changes_share_the_focused_deck() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var nimitz := _carrier("usn_cvn_nimitz")
	var wasp := _carrier("usn_lhd_wasp", 2)
	var e := WorldPresentation.own_entry(nimitz)
	var b := WorldPresentation.own_entry(wasp)
	scene.set_time_of_day(Vector3(1, -1, 0).normalized(), -30.0)
	scene.update(0.0, [e, b], e.key)
	var batch := deck._edge
	assert_true(batch.visible and batch.multimesh.instance_count > 0)
	var lights := batch.multimesh
	scene.update(0.0, [e, b], e.key)
	assert_eq(batch.multimesh, lights)
	scene.update(0.0, [e, b], b.key)
	assert_eq(deck._edge, batch)
	assert_true(batch.multimesh.instance_count < lights.instance_count)
	var a: Unit = wasp.embarked.pop_back()
	a.home = nimitz
	nimitz.embarked.append(a)
	scene.set_time_of_day(Vector3.UP, 90.0)
	scene.update(0.0, [e, b], b.key)
	assert_true(not batch.visible)
	assert_eq(deck.parked.size(), 3)
	assert_true(not deck.spots.has(a))
	scene.free()
	_release(wasp)
	_release(nimitz)


func test_single_helipad_is_vacated_for_launch_and_for_an_incoming_aircraft() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var escort := _carrier("usn_ddg_burke_iii")
	var e := WorldPresentation.own_entry(escort)
	scene.update(0.01, [e], e.key)
	assert_eq(deck.parked.size(), 1)
	var first := escort.embarked[0]
	var second := escort.embarked[1]
	assert_true(deck.parked.has(first))
	second.flight_state = Unit.FlightState.LAUNCHING
	scene.update(0.01, [e], e.key)
	assert_eq(deck.parked.size(), 1)
	assert_true(deck.parked.has(second) and deck.parked[second].moving)
	second.flight_state = Unit.FlightState.AIRBORNE
	second.altitude_m = 10.0
	scene.update(0.01, [e, WorldPresentation.own_entry(second)], e.key)
	assert_true(deck.parked.is_empty(), "aircraft still just above the circle")
	second.altitude_m = 120.0
	scene.update(0.01, [e, WorldPresentation.own_entry(second)], e.key)
	assert_true(deck.parked.has(first))
	var visiting := _carrier("usn_lhd_wasp", 2)
	var visitor := visiting.embarked[0]
	visiting.position = Vector2(44, 25)
	visitor.recovery_base = escort
	visitor.flight_state = Unit.FlightState.RECOVERING
	visitor.altitude_m = 0.0
	visitor.position = Vector2(0.03, 0.0)
	var landing := WorldPresentation.own_entry(visitor)
	scene.update(0.01, [landing, e], landing.key)
	assert_true(deck.parked.is_empty(), "receiving spot clears for a transfer")
	var relative := deck.transform.affine_inverse() * (scene._records[landing.key].root as Node3D).position
	assert_near(relative.x, 0.0, 0.001)
	assert_near(relative.z, 0.0, 0.001)
	scene.update(0.01, [e], e.key)
	assert_true(deck.parked.has(first))
	visitor.recovery_base = null
	scene.free()
	_release(escort)
	_release(visiting)


## An overall bounding box can touch the deck while one of the tires
## hangs in mid-air. Measure the actual forward and aft contact points.
func test_parked_and_departing_helicopters_rest_on_both_sets_of_wheels() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	for id: String in ["cw90_sh60b", "usn_helo_mh60r", "usn_helo_mh60s", "usaf_hh60w", "uscg_mh60t"]:
		var host := _carrier("usn_ddg_burke_iii")
		host.flooding = 0.33
		var a := host.embarked[0]
		a.spec = DataDB.platform(id)
		var e := WorldPresentation.own_entry(host)
		for state in [Unit.FlightState.STOWED, Unit.FlightState.LAUNCHING]:
			a.flight_state = state
			scene.update(0.01, [e], e.key)
			var node: Node3D = deck.parked[a].node
			_check_wheels([node] if node is MeshInstance3D else node.get_meta("model_meshes"), deck, id)
		a.flight_state = Unit.FlightState.RECOVERING
		a.position = host.position
		a.altitude_m = 0.0
		var air := WorldPresentation.own_entry(a)
		scene.update(0.01, [e, air], air.key)
		var model: Node3D = scene._records[air.key].root
		_check_wheels(model.get_meta("model_meshes"), deck, id + " on return")
		scene.reset()
		_release(host)
	scene.free()


func _check_wheels(parts: Array, deck: Node3D, id: String) -> void:
	var forward := INF
	var aft := INF
	var local := deck.global_transform.affine_inverse()
	for part: MeshInstance3D in parts:
		var transform := local * part.global_transform
		for i in part.mesh.get_surface_count():
			for point: Vector3 in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var p := transform * point
				var above: float = p.y / deck._deck.w
				if p.x > 0.0:
					forward = minf(forward, above)
				else:
					aft = minf(aft, above)
	assert_near(forward, 0.0, 0.04, id + " front wheels")
	assert_near(aft, 0.0, 0.04, id + " aft wheels")


func test_parallel_departures_and_a_visitor_each_have_their_own_circle() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var ship := _carrier("usn_esb_puller")
	var entry := WorldPresentation.own_entry(ship)
	var a := ship.embarked[0]
	var b := ship.embarked[1]
	scene.update(0.01, [entry], entry.key)
	var layout: Array = Art.LANDING_OFFSETS[ship.spec.id]
	assert_eq(deck.parked.size(), 4)
	assert_eq(layout.size(), 4)
	for i in ship.embarked.size():
		var parked: Node3D = deck.parked[ship.embarked[i]].node
		assert_near(parked.position.x / deck._deck.w, layout[i].x, 0.001)
		assert_near(parked.position.z / deck._deck.w, layout[i].y, 0.001)
		for j in i:
			assert_true(layout[i].distance_to(layout[j]) >= 25.0, "opposing tiltrotors have space to turn")
	# Two preparations, then one cancellation. The second aircraft
	# returns to its single-mesh parked model without a lingering rotor.
	a.flight_state = Unit.FlightState.LAUNCHING
	b.flight_state = Unit.FlightState.LAUNCHING
	scene.update(0.01, [entry], entry.key)
	assert_true(deck.parked[a].moving and deck.parked[b].moving)
	assert_true(deck.parked[a].node.position != deck.parked[b].node.position)
	b.flight_state = Unit.FlightState.STOWED
	scene.update(0.01, [entry], entry.key)
	assert_true(deck.parked[a].moving and not deck.parked[b].moving, "only active departures animate")
	var donor := _carrier("uscg_wmsl_legend", 2)
	donor.position = Vector2(10., 10.)
	var visitor := donor.embarked[0]
	visitor.recovery_base = ship
	visitor.flight_state = Unit.FlightState.RECOVERING
	visitor.position = ship.position
	visitor.altitude_m = 0.
	var guest := WorldPresentation.own_entry(visitor)
	scene.update(0.01, [guest, entry], entry.key)
	assert_eq(deck.parked.size(), 3)
	assert_true(deck.parked.has(a) and deck.parked[a].moving)
	assert_true(not deck.parked.has(b))
	# The incoming aircraft and the departing one must remain separate
	# through the handoff to airborne presentation, even in reverse order.
	a.flight_state = Unit.FlightState.AIRBORNE
	a.altitude_m = 1.
	a.position = ship.position
	var air := WorldPresentation.own_entry(a)
	for entries in [[air, guest, entry], [entry, guest, air]]:
		scene.update(0.01, entries, entry.key)
		var pos1: Vector3 = scene._records[air.key].root.position
		var pos2: Vector3 = scene._records[guest.key].root.position
		assert_true(pos1.distance_to(pos2) > 10., "no coincident rotors")
		var local := deck.transform.affine_inverse() * pos2 / deck._deck.w
		assert_near(local.x, layout[1].x, 0.001, "visitor keeps the same circle")
		assert_near(local.z, layout[1].y, 0.001)
		assert_true(not deck.parked.has(a) and not deck.parked.has(b))
		assert_eq(deck.parked.size(), 2)
	visitor.recovery_base = null
	scene.update(0.01, [entry], entry.key)
	assert_true(deck.parked.has(b) and not deck.parked[b].moving)
	scene.free()
	_release(donor)
	_release(ship)


func test_service_ship_deck_lights_and_crew_posts_follow_each_host() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var extra := {"usn_esb_puller": 4, "usn_lpd_san_antonio": 2, "usn_lsd_whidbey_island": 2, "usn_lsd_harpers_ferry": 2}
	assert_true(Art.HELIPADS.size() >= 21)
	for id: String in Art.HELIPADS:
		var host := _carrier(id)
		var entry := WorldPresentation.own_entry(host)
		scene.update(0.01, [entry], entry.key)
		assert_eq(deck.ship, host, id)
		assert_eq(Art.POSTS[id].size(), 3)
		assert_true(Art.BOW_MARKS.has(id) and Art.ENSIGNS.has(id))
		var circle: Vector4 = Art.HELIPADS[id]
		var root: Node3D = scene._records[entry.key].root
		assert_true(deck.transform.is_equal_approx(root.transform.translated_local(Vector3(circle.x, circle.y, circle.z))))
		deck._light_deck(id)
		assert_eq(deck._edge.multimesh.instance_count, Art.DECK_LAMPS[id].size())
		var posts: int = deck._edge.multimesh.instance_count
		assert_true(posts >= 14, id)
		if id in ["usn_lpd_san_antonio", "usn_esb_puller", "usns_ah_mercy", "usn_lcc_blue_ridge",
				"usns_take_lewis_clark", "usns_tao_john_lewis", "usns_epf_spearhead"]:
			assert_true(posts >= 16, id)
		assert_eq(deck._layout.size(), extra.get(id, 1), id)
		scene.reset()
		_release(host)
	scene.free()


func test_helicopters_clear_the_superstructure_before_settling_on_either_end_of_a_ship() -> void:
	var scene := _scene()
	scene.paused = true
	var donor := _carrier("cw90_polar", 2)
	var visitor := donor.embarked[0]
	donor.position = Vector2(5, 4)
	for id: String in ["uscg_wagb_storis", "uscg_wagb_polar_star", "uscg_wagb_healy", "cw90_polar"]:
		var host := _carrier(id)
		var e := WorldPresentation.own_entry(host)
		var a := visitor if host.embarked.is_empty() else host.embarked[0]
		a.recovery_base = host
		a.flight_state = Unit.FlightState.RECOVERING
		# Recover from the opposite end of the hull. The simulation permits
		# this offset through touchdown. The observer should close it above
		# the bridge, then show the last 30 metres directly over the pad.
		var pad: Vector4 = Art.HELIPADS[id]
		assert_eq(pad.x > 0.0, id == "uscg_wagb_storis", id)
		var offset := Vector2(0.0, -signf(pad.x) * 0.06)
		a.position = host.position + offset
		var last_height := INF
		for h: float in [90., 75., 60., 45., 30., 20., 10., 5., 0.]:
			a.altitude_m = h
			var air := WorldPresentation.own_entry(a)
			scene.update(0.01, [air, e], e.key)
			var model: Node3D = scene._records[air.key].root
			var delta := model.position - scene._flight_deck.position
			assert_true(delta.y < last_height, id + " descends")
			last_height = delta.y
			if h <= AviationManager.FINAL_APPROACH_ALTITUDE_M:
				assert_true(Vector2(delta.x, delta.z).length() < 0.5, id + " over the circle at %d m" % h)
				assert_true(delta.y >= h, id + " above the landing surface")
			assert_eq(a.position, host.position + offset)
			assert_eq(a.altitude_m, h)
		a.recovery_base = null
		scene.reset()
		_release(host)
	scene.free()
	_release(donor)


func test_masks_cover_each_landing_spot_through_roll_and_a_change_of_origin() -> void:
	var deck := preload("res://scripts/ui/world_apron_shadow.gd").new()
	var ids := Art.HELIPADS.merged(Art.FLIGHT_DECKS)
	for id: String in ids:
		var span: float = ids[id].w
		var axis := Basis.from_euler(Vector3(0.06, -2.24, -0.11)).scaled(Vector3.ONE / span)
		for shift in [Vector3.ZERO, Vector3(238, -2, -470)]:
			var host := Transform3D(axis, shift)
			deck.follow(id, host, span)
			var texture: Texture2D = deck._paint.get_shader_parameter("deck_mask")
			assert_true(texture != null, id)
			if texture == null:
				continue
			var image := texture.get_image()
			var projection: Transform3D = deck._paint.get_shader_parameter("world_to_deck")
			var seats: Array = Art.LANDING_OFFSETS.get(id, [Vector3.ZERO])
			for spot: Vector3 in seats:
				var point := projection * (host * (Vector3(spot.x, 0, spot.y) * span))
				var pixel := Vector2(point.x, point.z) * texture.get_size()
				var centre := texture.get_size() * 0.5
				assert_near(pixel.x, centre.x + spot.x * deck.MASK_DENSITY, 0.01, id)
				assert_near(pixel.y, centre.y + spot.y * deck.MASK_DENSITY, 0.01, id)
				assert_true(image.get_pixelv(Vector2i(pixel)).r > 0.96, id + " inside")
			assert_eq(image.get_pixel(0, 0).r, 0.0)
			assert_eq(image.get_pixel(image.get_width() - 1, image.get_height() - 1).r, 0.0)
	deck.clear()
	assert_eq(deck._paint.get_shader_parameter("deck_mask"), null)
	deck.free()


func test_shadow_returns_with_the_flight_and_releases_the_mask_on_land_or_loss_of_focus() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	var host := _carrier("usn_ddg_burke_iii")
	var jet := _carrier("usn_cvn_ford", 2)
	var shore := _carrier("shore_air_station", 3)
	var shuttle := Unit.new()
	shuttle.spec = DataDB.platform("usaf_c5m")
	shuttle.id = 309
	shuttle.home = shore
	shuttle.health = shuttle.spec.health
	shuttle.faction = shore.faction
	shuttle.flight_state = Unit.FlightState.STOWED
	shore.embarked.append(shuttle)
	var entries := [host, jet, shore]
	var pool: MultiMesh
	for base: Unit in entries:
		var e := WorldPresentation.own_entry(base)
		var a := base.embarked[0]
		var sea := base != shore
		base.flooding = 0.28 if sea else 0.0
		scene.update(0.01, [e], e.key)
		var shade := deck._shade
		if pool == null:
			pool = shade.multimesh
		assert_eq(pool, shade.multimesh)
		assert_eq(shade._paint.get_shader_parameter("deck_mask") != null, sea)
		assert_eq(shade._paint.get_shader_parameter("afloat"), sea)
		var all := pool.visible_instance_count
		assert_true(all > 0)
		if not sea:
			continue
		a.flight_state = Unit.FlightState.LAUNCHING
		a.state_timer_s = 5.0
		scene.update(0.01, [e], e.key)
		assert_eq(pool.visible_instance_count, all, "one imprint per aircraft")
		a.flight_state = Unit.FlightState.RECOVERING
		a.altitude_m = 60.0
		var incoming := WorldPresentation.own_entry(a)
		scene.update(0.02, [e, incoming], e.key)
		var away := pool.visible_instance_count
		assert_true(away < all, base.spec.id)
		a.altitude_m = 0.0
		incoming = WorldPresentation.own_entry(a)
		scene.update(0.02, [incoming, e], incoming.key)
		assert_eq(pool.visible_instance_count, all, base.spec.id + " on return")
		scene.update(0.02, [e], e.key)
		assert_eq(pool.visible_instance_count, away, "no trace of a flight outside the picture")
		var sighted := WorldPresentation.visual_entry(base, null, false)
		scene.update(0.01, [sighted], sighted.key)
		assert_eq(pool.visible_instance_count, 0)
		assert_eq(shade._paint.get_shader_parameter("deck_mask"), null)
	scene.free()
	for base: Unit in entries:
		_release(base)


func test_parked_aircraft_keep_all_their_wheels_on_the_deck() -> void:
	var scene := _scene()
	var deck := scene._flight_deck
	for id: String in Art.FLIGHT_DECKS:
		var ship := _carrier(id)
		var entry := WorldPresentation.own_entry(ship)
		scene.update(0.016, [entry], entry.key)
		if deck.parked.is_empty():
			_release(ship)
			continue
		var mask: Texture2D = deck._shade._paint.get_shader_parameter("deck_mask")
		var image := mask.get_image()
		for a: Unit in deck.parked:
			var rec: Dictionary = deck.parked[a]
			var plane: Node3D = rec.node
			for tyre: Vector4 in rec.tyres:
				var spot := (plane.transform * Vector3(tyre.x, 0.0, tyre.y)) / deck._deck.w
				var pixel := mask.get_size() * .5 + Vector2(spot.x, spot.z) * deck._shade.MASK_DENSITY
				var inside := Rect2(Vector2.ZERO, mask.get_size()).has_point(pixel)
				assert_true(inside and image.get_pixelv(Vector2i(pixel)).r > .55,
						"%s on %s at %s" % [a.spec.id, id, spot])
		_release(ship)
	scene.free()


func test_follow_flight_tracks_a_specific_visible_aircraft_even_if_another_goes_first() -> void:
	var scene := _scene()
	var host := _carrier("usn_cvn_ford")
	var e := WorldPresentation.own_entry(host)
	var a := host.embarked[0]
	var waiting := host.embarked[1]
	a.flight_state = Unit.FlightState.LAUNCHING
	a.state_timer_s = 3.0
	waiting.flight_state = Unit.FlightState.LAUNCHING
	waiting.state_timer_s = 20.0
	scene.update(0.0, [e], e.key)
	var deck := scene._flight_deck
	assert_eq(deck.next_off, a)
	var ordinary := scene.focus_frame(e.key)
	var frame := scene.follow_frame(e.key, waiting, ordinary)
	var parent: Transform3D = deck.transform
	var spot: Transform3D = parent * deck.parked[waiting].node.transform
	assert_true(frame.get("follow_flight", false) and frame.has("own_deck"))
	assert_eq(frame.position, spot.origin)
	assert_eq(frame.attitude, spot.basis)
	assert_true(not ordinary.has("follow_flight"))
	assert_near(frame.own_deck.length, host.spec.length_m, 0.01)
	assert_true(frame.position != scene.follow_frame(e.key, a, ordinary).position)
	waiting.faction = "RED"
	assert_eq(scene.follow_frame(e.key, waiting, ordinary), ordinary)
	waiting.faction = host.faction
	waiting.flight_state = Unit.FlightState.STOWED
	assert_eq(scene.follow_frame(e.key, waiting, ordinary), ordinary)
	assert_eq(scene.follow_frame("t:T1000", a, ordinary), ordinary)
	a.flight_state = Unit.FlightState.AIRBORNE
	a.altitude_m = 50.0
	var air := WorldPresentation.own_entry(a)
	scene.update(0.0, [e, air], air.key)
	frame = scene.follow_frame(air.key, a, scene.focus_frame(air.key))
	assert_true(frame.get("follow_flight", false) and frame.has("airframe"))
	assert_true(not scene.focus_frame(air.key).has("follow_flight"))
	assert_eq(scene.follow_frame(e.key, a, ordinary), ordinary)
	_release(host)
	scene.free()


func test_follow_lens_keeps_the_aircraft_readable_above_the_hull_and_returns_to_normal_at_altitude() -> void:
	var scene := _scene()
	var cam := WorldCamera.new()
	for id: String in ["usn_cvn_ford", "usn_lha_america", "usn_ddg_burke_iii"]:
		var host := _carrier(id)
		var e := WorldPresentation.own_entry(host)
		var a := host.embarked[0]
		if id == "usn_lha_america":
			a.spec = DataDB.platform("usn_helo_mh60r")
		a.flight_state = Unit.FlightState.RECOVERING
		a.recovery_base = host
		a.position = host.position
		a.altitude_m = 5.0
		var air := WorldPresentation.own_entry(a)
		scene.update(0.0, [e, air], air.key)
		var frame := scene.follow_frame(air.key, a, scene.focus_frame(air.key))
		assert_true(frame.has("own_deck") and frame.has("airframe"), id)
		var deck: Dictionary = frame.own_deck
		for aspect: float in [1.33, 1.778, 2.6]:
			cam.viewport_aspect = aspect
			for az: float in [0.0, 87.0, 202.0, 271.0]:
				cam.orbit_az = az
				cam.zoom = 1.0
				cam.cut()
				var shot := cam.update(0.016, Vector2.ZERO, frame, Callable())
				var margin := _flight_fill(frame, shot, aspect)
				assert_true(margin > 0.16 and margin < 0.86, "%s / %.1f / %.2f / fill %.3f" % [id, az, aspect, margin])
				assert_true(shot.eye.distance_to(deck.position) > deck.length * 0.65)
				cam.zoom = 0.7
				cam.cut()
				var close := cam.update(0.016, Vector2.ZERO, frame, Callable())
				assert_true(_flight_fill(frame, close, aspect) > margin, "the wheel still brings the aircraft closer")
				assert_true(close.eye.distance_to(deck.position) > deck.length * 0.65)
		frame.position = Vector3(220.0, 420.0, -130.0)
		cam.cut()
		var away := cam.update(0.016, Vector2.ZERO, frame, Callable())
		frame.erase("follow_flight")
		cam.cut()
		var usual := cam.update(0.016, Vector2.ZERO, frame, Callable())
		assert_eq(away, usual, "same orbit outside the deck area")
		a.recovery_base = null
		_release(host)
	scene.free()


## Largest horizontal or vertical extent of the drawn silhouette as
## a fraction of the distance from screen centre to the nearest edge.
func _flight_fill(frame: Dictionary, shot: Dictionary, aspect: float) -> float:
	var ray: Vector3 = (shot.eye - shot.look).normalized()
	var right := Vector3.UP.cross(ray).normalized()
	var up := ray.cross(right)
	var tangent := tan(deg_to_rad(shot.fov * 0.5))
	var result := 0.0
	for p: Vector3 in frame.airframe:
		var delta: Vector3 = frame.position + frame.attitude * p - shot.eye
		var width := -delta.dot(ray) * tangent
		result = maxf(result, maxf(absf(delta.dot(right)), absf(delta.dot(up)) * aspect) / width)
	return result
