extends TestCase
## The scene, the ocean shader and the camera share weather and a waterline.


func _build_scene() -> WorldScene:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	return scene


func test_authored_draft_and_wake_follow_ship_and_speed() -> void:
	var scene := _build_scene()
	scene.paused = true
	var ship := Unit.new()
	ship.spec = DataDB.platform("ex_cutter_breakwater")
	ship.speed_kn = 3.0
	ship.health = ship.spec.health
	var entry := WorldPresentation.own_entry(ship)
	scene.update(0.01, [entry], entry.key)
	var record: Dictionary = scene._records[entry.key]
	var model: Node3D = record.root
	var bounds: AABB = record.bounds
	assert_near(model.position.y + bounds.position.y * model.scale.y, -ship.spec.draft_m, 0.01)
	assert_near(WorldScene._hull_lift(bounds, 2.0, -1.0), WorldPresentation.hull_lift_m(bounds.size.y, 2.0))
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


func test_marked_rafts_ride_the_sea_clear_of_the_pickup_ship_and_retire() -> void:
	var scene := _build_scene()
	var missions := MissionManager.new()
	var task := MissionObjective.from_dict({"type": "hold_area", "scene_marker": "liferafts", "center_nm": [0.03, 0.04], "callsigns": ["Cutter"], "radius_nm": 0.31, "seconds": 45})
	missions.victory_objectives.append(task)
	var ship := Unit.new()
	ship.spec = DataDB.platform("ex_cutter_breakwater")
	ship.callsign = "Cutter"
	ship.heading_deg = 90.0
	ship.health = ship.spec.health
	var entry := WorldPresentation.own_entry(ship)
	scene.set_weather(4, 10, {})
	scene.update(0.0, [entry], entry.key)
	task.unlocked = false
	scene.update_liferafts(missions)
	assert_true(scene._rafts.is_empty())
	task.unlocked = true
	ship.speed_kn = 18.0
	task.center = Vector2(0.2, 0.0)
	scene.update_liferafts(missions)
	assert_eq(scene._rafts.size(), 2)
	for raft in scene._rafts:
		assert_near(raft.position.x, 0.2 * WorldPresentation.NM_TO_M, 12.0, "the pair waits near the station on approach")
	ship.speed_kn = 0.0
	task.center = Vector2(0.03, 0.04)
	scene.update_liferafts(missions)
	for raft in scene._rafts:
		assert_true(raft.visible and raft.position.z < -10.0, "alongside to port, outside the cutter's beam")
		assert_near(raft.position.y, scene.swell_at(raft.position))
		var pose := raft.transform
		scene.update_liferafts(missions)
		assert_eq(raft.transform, pose, "paused pickup keeps the same motion")
	task.complete = true
	scene.update_liferafts(missions)
	for raft in scene._rafts:
		assert_true(not raft.visible)
	missions.free()
	scene.free()
