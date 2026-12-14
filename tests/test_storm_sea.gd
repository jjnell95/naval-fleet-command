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
