extends TestCase

## The near horizon, the water mesh's outer edge and the coast must agree at any
## time of day. Compare the runtime values so a forgotten update on a paused view
## shows up even if both materials happened to start with the same defaults.
func test_sky_sea_and_land_share_the_weather_across_the_horizon() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	assert_true(scene._env.sky == null, "a short-lived view allocates no sky texture before the first draw")
	var surfaces: Array[ShaderMaterial] = [scene._sky_material, scene._ocean_material, scene.land._material]
	var lights: Array = []
	for visibility: float in [25.0, 4.0, 0.75]:
		scene.set_weather(3, visibility, {"rain_intensity": clampf(1.0 - visibility / 12.0, 0.0, 1.0)})
		for sun: float in [29.0, 0.0, -17.0]:
			var direction := Vector3(cos(deg_to_rad(sun)), sin(deg_to_rad(sun)), 0.0)
			scene.set_time_of_day(direction, sun)
			var light: Variant = surfaces[0].get_shader_parameter("skyline_color")
			if not light is Color:
				assert_true(false, "a common skyline must be set on the sky")
				scene.free()
				return
			assert_true(not lights.has(light), "lighting changes without moving the eye")
			lights.append(light)
			for material in surfaces:
				assert_eq(material.get_shader_parameter("skyline_color"), light)
				assert_eq(material.get_shader_parameter("skyline_glow"), surfaces[0].get_shader_parameter("skyline_glow"))
				assert_eq(material.get_shader_parameter("sun_dir"), direction)
				assert_true(material.shader.code.contains("world_horizon.gdshaderinc"))
			assert_eq(scene.land._material.get_shader_parameter("haze_density"), WorldScene.haze_density(visibility))
			assert_eq(surfaces[0].get_shader_parameter("sky_murk"), scene._env.fog_sky_affect)
	scene.free()


func test_distant_lamps_do_not_add_a_rectangle_of_fog() -> void:
	var light: Shader = load("res://scripts/ui/world_light.gdshader")
	assert_true(light.code.contains("fog_disabled"), "fog added by the renderer brightens even a black additive pixel")
	assert_true(light.code.contains("world_haze_density"), "only the point of light fades with distance")
	assert_true(light.code.contains("world_swell_time"), "flashing lights pause with the ship")


func test_a_reused_aircraft_recovers_the_right_beacon_phase() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var jet := Unit.new()
	jet.spec = DataDB.platform("usaf_c17a")
	jet.health = jet.spec.health
	jet.faction = "BLUE"
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 700
	for id in [31, 32, 31]:
		jet.id = id
		var entry := WorldPresentation.own_entry(jet)
		scene.update(0.0, [entry], entry.key)
		var model: Node3D = scene._records[entry.key].root
		var lamps: Array = model.get_meta("lamps")
		var beacon := lamps.back() as MeshInstance3D
		var expected := float(str(entry.key).hash() % WorldScene.BEACON_PHASES) / WorldScene.BEACON_PHASES
		assert_eq(beacon.material_override.get_shader_parameter("phase"), expected)
		scene.update(0.0, [], "")
	scene.free()


func test_clouds_pass_below_the_observer_and_follow_a_moving_chart_origin() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var sky := scene._sky_material
	var deck := scene._clouds
	var tops := deck.tops
	scene.set_weather(3, 18.0, {"cloud_cover": 0.57, "cloud_base_m": 1350.0, "wind_kn": 16.0})
	scene.set_time_of_day(Vector3(0.8, 0.6, 0.0), 36.87)
	scene.camera.position = Vector3(1852.0, 90.0, -3704.0)
	scene.camera_moved()
	assert_true(not deck.visible, "a low observer only draws the sky")
	assert_eq(sky.get_shader_parameter("above_cloud"), 0.0)
	scene.camera.position.y = 1490.0
	scene.camera_moved()
	var fade: float = sky.get_shader_parameter("above_cloud")
	assert_true(deck.visible and fade > 0.0 and fade < 1.0, "the handover is gradual")
	scene.weather_time = 41252.25
	scene.camera.position.y = 6700.0
	scene.camera_moved()
	assert_eq(sky.get_shader_parameter("above_cloud"), 1.0)
	assert_eq(deck.position, Vector3(1852.0, 1350.0, -3704.0))
	for param: String in ["cloud_field", "sun_dir", "cloud_cover", "cloud_wind", "cloud_light", "cloud_shadow", "cloud_origin"]:
		assert_true(tops.get_shader_parameter(param) != null, param + " is set")
		assert_eq(tops.get_shader_parameter(param), sky.get_shader_parameter(param))
	assert_eq(tops.get_shader_parameter("weather_time"), scene.weather_time)
	var prior: Vector2 = tops.get_shader_parameter("cloud_origin")
	scene.origin_nm = Vector2(1.0, 2.0)
	scene.camera.position = Vector3(0.0, 6700.0, 0.0)
	scene.camera_moved()
	assert_eq(tops.get_shader_parameter("cloud_origin"), prior, "a floating-origin change keeps the same cloud")
	scene.set_weather(3, 25.0, {"cloud_cover": 0.0})
	scene.camera_moved()
	assert_true(not deck.visible, "clear skies have no cloud layer")
	scene.free()


func test_polar_weather_is_opt_in_reusable_and_below_the_clouds() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var tile := scene._polar
	scene.set_weather(4, 8.0, {"rain_intensity": 1.0})
	assert_true(tile.snow == null and tile.brash == null and tile.floes == null)
	assert_true(not tile.visible)
	var env := {"snowfall": 2.0, "drift_ice": 0.5, "cloud_base_m": 980.0, "wind_kn": 11}
	scene.set_weather(4, 8.0, env)
	assert_eq(scene.rain_intensity, 0.0)
	assert_true(scene.cloud_cover >= 0.96)
	assert_eq(tile.snow.multimesh.visible_instance_count, tile.SNOW_COUNT)
	assert_eq(tile.floes.multimesh.visible_instance_count * 2, tile.floes.multimesh.instance_count)
	assert_eq(tile.brash.multimesh.visible_instance_count * 2, tile.brash.multimesh.instance_count)
	var batch := tile.floes.multimesh
	var pos := Vector3(47.0, 1050.0, 90.0)
	tile.place(pos, Vector2.ZERO, 8000.0, 0.9, {}, false)
	assert_true(tile.visible and not tile.snow.visible and tile.floes.visible)
	pos.y = 150.0
	tile.place(pos, Vector2.ZERO, 8000.0, 0.9, {}, false)
	assert_true(tile.snow.visible)
	tile.place(pos, Vector2.ZERO, 8000.0, 0.9, {}, true)
	assert_true(not tile.visible)
	scene.set_weather(4, 8.0, {"snowfall": -1.0})
	assert_true(not tile.visible)
	assert_eq(tile.snow.multimesh.visible_instance_count, 0)
	scene.set_weather(4, 8.0, env)
	assert_eq(tile.floes.multimesh, batch)
	scene.reset()
	assert_true(not tile.visible)
	scene.free()


func test_ice_and_snow_stay_on_the_chart_during_pause_and_origin_changes() -> void:
	var tile := WorldScene.PolarWeather.new()
	tile.configure(1.0, 1.0, Vector2(5.0, -2.0), 980.0)
	var eye := Vector3(500., 155., -650.)
	var origin := Vector2(3., -7.)
	var now := 16484.0
	tile.place(eye, origin, now, 0.3, {}, false)
	var phase := {}
	for field: MultiMeshInstance3D in [tile.snow, tile.floes, tile.brash]:
		var mat := field.material_override as ShaderMaterial
		var extent := float(mat.get_shader_parameter("extent"))
		phase[field] = (Vector2(eye.x, eye.z) + mat.get_shader_parameter("offset_m")).posmod(extent)
	# Shift the floating origin by half a nautical mile in both directions,
	# keeping the camera at the same chart point. The fall clock has
	# already wrapped several times on this long watch.
	var shift := Vector2(0.5, -0.5)
	eye -= Vector3(shift.x, 0., -shift.y) * WorldPresentation.NM_TO_M
	origin += shift
	tile.place(eye, origin, now, 0.3, {}, false)
	assert_near(tile.snow.material_override.get_shader_parameter("clock_s"), fmod(now, 2048.), 0.001)
	for field: MultiMeshInstance3D in [tile.snow, tile.floes, tile.brash]:
		var mat := field.material_override as ShaderMaterial
		var extent := float(mat.get_shader_parameter("extent"))
		var offset: Vector2 = mat.get_shader_parameter("offset_m")
		assert_true(phase[field].distance_to((Vector2(eye.x, eye.z) + offset).posmod(extent)) < 0.01)
	tile.place(eye, origin, now + 2.0, 0.3, {}, false)
	for field: MultiMeshInstance3D in [tile.snow, tile.floes, tile.brash]:
		var mat := field.material_override as ShaderMaterial
		var extent := float(mat.get_shader_parameter("extent"))
		var offset: Vector2 = mat.get_shader_parameter("offset_m")
		assert_true(phase[field].distance_to((Vector2(eye.x, eye.z) + offset).posmod(extent)) > 0.01)
	tile.free()


func test_only_displayed_surface_hulls_disturb_ice_and_the_work_is_bounded() -> void:
	var records := {}
	for i in range(9, -1, -1):
		var ship := Node3D.new()
		ship.position = Vector3(float(i), 0., 0.)
		ship.visible = i != 2
		records[i] = {"root": ship, "entry": {"kind": "plotted" if i == 0 else "own",
				"domain": "air" if i == 1 else "surface", "length_m": 60.0}}
	var channels := WorldScene.PolarWeather.channels(Vector3.ZERO, records)
	assert_eq(channels.size(), 4)
	for i in 4:
		assert_eq(channels[i], Vector4(i + 3.0, 0.0, 30.0, 0.0))
	for rec: Dictionary in records.values():
		rec.root.free()
