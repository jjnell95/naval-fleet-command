extends TestCase

## The near horizon, the water mesh's outer edge and the coast must agree at any
## time of day. Compare the runtime values so a forgotten update on a paused view
## shows up even if both materials happened to start with the same defaults.
func test_sky_sea_and_land_share_the_weather_across_the_horizon() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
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
