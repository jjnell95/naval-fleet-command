extends TestCase
## The scene, the ocean shader and the camera share weather and a waterline.


func _build_scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func test_waterline_and_wake_follow_ship_and_speed() -> void:
	_check_waterline_and_wake("civ_fishing_trawler", true)
	_check_waterline_and_wake("cw90_perry", true)
	_check_waterline_and_wake("cw90_merchant", true)
	_check_waterline_and_wake("cw90_udaloy", false)


func _check_waterline_and_wake(id: String, authored: bool) -> void:
	var scene := _build_scene()
	scene.paused = true
	var ship := Unit.new()
	ship.spec = DataDB.platform(id)
	ship.speed_kn = 3.0
	ship.health = ship.spec.health
	var entry := WorldPresentation.own_entry(ship)
	scene.update(0.01, [entry], entry.key)
	var record: Dictionary = scene._records[entry.key]
	var model: Node3D = record.root
	var bounds: AABB = record.bounds
	var metadata := preload("res://tools/art/bake_light_points.gd").surface_data()
	if authored:
		assert_true(metadata.has(id), id + " carries an authored waterline")
		assert_near(model.position.y + float(metadata[id].waterline_y) * model.scale.y, 0.0, 0.01,
				id + " rests at its authored waterline in calm water")
	else:
		assert_true(not metadata.has(id), "an older model exercises the standard waterline")
		assert_near(model.position.y, WorldPresentation.hull_lift_m(bounds.size.y, model.scale.y), 0.01,
				"in calm water the hull floats at the standard waterline")
	var mesh: ImmediateMesh = record.wake.mesh
	var slow: Color = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
	ship.speed_kn = 18.0
	scene.update(0.01, [entry], entry.key)
	var fast: Color = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
	assert_true(fast.a > slow.a, "slow harbour manoeuvres stir less foam")
	ship.speed_kn = 0.0
	scene.update(0.01, [entry], entry.key)
	assert_true(not scene._trails.has(entry.key), "a new wake cannot bridge a stopped interval")
	scene.free()


func test_calm_water_is_flat_and_lower_clouds_move_faster_across_the_sky() -> void:
	var scene := _build_scene()
	var sea: Vector4 = scene._swell
	assert_eq(sea.x, 0.0)
	assert_eq(sea.z, 0.0)
	assert_eq(scene.swell_at(Vector3.ONE), 0.0)
	scene.set_weather(4, 10.0, {"cloud_base_m": 1800.0})
	var high: Vector2 = scene._sky_material.get_shader_parameter("cloud_wind")
	scene.set_weather(4, 10.0, {"cloud_base_m": 690.0})
	var low: Vector2 = scene._sky_material.get_shader_parameter("cloud_wind")
	assert_true(low.length() > high.length())
	assert_eq(scene._swell, WorldPresentation.swell_params(4))
	assert_near(scene.swell_at(Vector3.ONE), WorldPresentation.swell_height(Vector2.ONE, scene.weather_time, scene._swell, scene._wind, scene._wind2), 0.00001)
	scene.free()


func test_fictional_islands_use_authored_relief_instead_of_a_shared_plateau() -> void:
	Bathymetry.clear()
	Terrain.load_from({"terrain": {"land": [
		{"points_nm": [[1, 1], [4, 1], [4, 4], [1, 4]], "elevation_m": 510},
		{"points_nm": [[-1, 1], [-4, 1], [-4, 4], [-1, 4]], "elevation_m": 22},
	]}})
	var land := WorldLand.new()
	var fell := land.height_at(Vector2(2, 2))
	assert_true(fell > 200.0 and fell <= 510.0 + WorldLand.BASE_M)
	assert_true(absf(fell - land.height_at(Vector2(3, 2))) > 1.0)
	assert_near(land.height_at(Vector2(-2, 2)), 22.0 + WorldLand.BASE_M)
	assert_eq(land.height_at(Vector2.ZERO), 0.0)
	land.free()
	Terrain.clear()


func test_waterplanes_follow_the_rendered_hull_not_the_ends_of_an_overhanging_deck() -> void:
	var gaps := PackedStringArray()
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.domain == "surface" and not WorldScene.LightPoints.WATER_CONTACT.has(spec.id):
			gaps.append(spec.id)
	assert_true(gaps.is_empty(), "%d surface models have no water contact" % gaps.size())
	var scene := _build_scene()
	scene.paused = true
	for id: String in ["uscg_wagb_polar_star", "usn_ddg_burke_iii", "usns_epf_spearhead"]:
		var ship := Unit.new()
		ship.spec = DataDB.platform(id)
		ship.speed_kn = 18.0
		ship.heading_deg = 211.0
		ship.health = ship.spec.health
		var entry := WorldPresentation.own_entry(ship)
		scene.update(0.01, [entry], entry.key)
		var rec: Dictionary = scene._records[entry.key]
		var bow: MeshInstance3D = rec.bow
		var scale := (rec.root as Node3D).scale.x
		var along := WorldPresentation.heading_vector(ship.heading_deg)
		var stem := (bow.position.dot(along) + bow.scale.x / 3.0) / scale
		if id == "uscg_wagb_polar_star":
			assert_near(stem, 4.055, 0.01, "icebreaker spray begins well behind the deck tip")
		elif id == "usn_ddg_burke_iii":
			assert_near(stem, 4.608, 0.01, "fine bow")
		else:
			assert_near(rec.bow_beam / scale, 2.718, 0.01, "use the wide twin hulls")
		scene.reset()
	scene.free()


func test_twin_hulls_keep_the_channel_open_at_either_end_and_share_their_profile() -> void:
	var scene := _build_scene()
	scene.paused = true
	var entries: Array[Dictionary] = []
	for i in 3:
		var ship := Unit.new()
		ship.id = 1 + i
		ship.spec = DataDB.platform("usns_epf_spearhead" if i < 2 else "cw90_merchant")
		ship.speed_kn = 19.0
		ship.position = Vector2(0.0, 0.7 * i)
		ship.health = ship.spec.health
		entries.append(WorldPresentation.own_entry(ship))
	scene.update(0.016, entries, entries[0].key)
	var first: Texture2D
	for i in entries.size():
		var rec: Dictionary = scene._records[entries[i].key]
		var material: ShaderMaterial = rec.bow.material_override
		var tex: Texture2D = material.get_shader_parameter("hull_sections")
		assert_eq(tex.get_width(), 96)
		var stem: float = material.get_shader_parameter("stem_offset")
		var mesh: ImmediateMesh = rec.wake.mesh
		var data := mesh.surface_get_arrays(0)
		var foam: Color = data[Mesh.ARRAY_COLOR][0]
		var positions: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var stern := (positions[0] + positions[1]) * 0.5
		var offset: Vector3 = stern - WorldPresentation.to_world(rec.nm, scene.origin_nm, 0.0)
		var contact: Vector3 = WorldScene.LightPoints.WATER_CONTACT[rec.model_id]
		assert_near(offset.dot(WorldPresentation.heading_vector(0.0)), contact.x * rec.root.scale.x, 0.001, "wash starts at the actual stern")
		if i < 2:
			assert_true(stem > 0.31 and stem < 0.44, "water between separate stems")
			assert_true(foam.r > 0.31 and foam.r < 0.44 and foam.g < 0.2, "two narrow lanes of turbulence")
			if i == 0:
				first = tex
			else:
				assert_eq(tex, first, "a second ship uses the same section data")
		else:
			assert_eq(stem, 0.0)
			assert_eq(foam.r, 0.0, "a merchant has a single strip of disturbed water")
	var lead: Dictionary = scene._records[entries[0].key]
	entries[0].unit.speed_kn = 0.0
	scene.update(0.016, entries, entries[0].key)
	assert_true(not lead.wake.visible and lead.bow.visible, "only the soft water shading remains at rest")
	assert_eq(lead.bow.material_override.get_shader_parameter("hull_speed"), 0.0)
	scene.free()


func test_the_sea_shades_only_the_ship_in_close_up() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var um := UnitManager.new()
	var ships: Array[Unit] = []
	for i in 2:
		var u := Unit.new()
		u.spec = DataDB.platform("usn_ddg_arleigh_burke_iia")
		u.faction = "BLUE"
		u.callsign = "Ship %d" % i
		u.position = Vector2(i * 0.5, 0)
		u.heading_deg = 90.0
		um.add_unit(u)
		ships.append(u)
	var tm := TrackManager.new()
	var entries: Array = WorldPresentation.unit_entries(um, tm, "BLUE", {}, PackedStringArray(), Vector2.ZERO)
	var size := func() -> Vector4: return scene._ocean_material.get_shader_parameter("hull_size")
	scene.update(0.1, entries, "u:%d" % ships[1].id)
	assert_near(size.call().x * 2.0, ships[1].spec.length_m, ships[1].spec.length_m * 0.1, "about her length")
	assert_true(size.call().y > 5.0 and size.call().z > 15.0, "with a beam and a height")
	var place: Vector4 = scene._ocean_material.get_shader_parameter("hull_place")
	assert_near(place.x, 926.0, 20.0, "where she is")
	assert_near(place.z, 1.0, 0.01, "pointing east")
	scene.subject_detail = false
	scene.update(0.1, entries, "u:%d" % ships[1].id)
	assert_eq(size.call(), Vector4.ZERO, "not at reduced quality")
	scene.subject_detail = true
	scene.update(0.1, entries, "u:%d" % ships[0].id)
	assert_true(size.call().x > 0.0)
	scene.update(0.1, [], "")
	assert_eq(size.call(), Vector4.ZERO, "nor once she has gone")
	root.remove_child(scene)
	scene.free()
	um.free()
	tm.free()
