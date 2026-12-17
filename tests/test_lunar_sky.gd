extends TestCase
## Independent reference positions from PyEphem 4.2, observer elevation and
## pressure both zero. Angles here are geometric rather than refracted.


func test_lunar_direction_and_phase_across_theatres_and_dates() -> void:
	# UTC, latitude, longitude, altitude, azimuth, fraction illuminated
	for sample in [
		["2027-05-20T19:15:00", 12.0, 0.0, 8.2853, 118.7257, 0.9971],
		["2027-05-09T20:43:00", 12.0, 0.0, 10.5618, 295.1216, 0.1517],
		["2027-05-13T00:02:00", 12.0, 0.0, 2.7398, 284.1820, 0.4789],
		["1990-01-07T01:05:00", 67.13, 12.6, 20.9003, 277.6900, 0.783],
		["1990-01-07T01:05:00", -38.0, 151.0, -48.3629, 96.9949, 0.783],
		["2027-12-15T13:05:00", -38.0, 151.0, 17.4749, 37.6695, 0.952],
		["2027-12-15T13:05:00", 67.13, 12.6, -0.4529, 2.2259, 0.952],
	]:
		var unix := Time.get_unix_time_from_datetime_string(sample[0])
		var frame := LunarSky.equator(unix, sample[1], sample[2])
		var moon := LunarSky.direction(unix, frame)
		var sun := WorldPresentation.sun_direction(unix, sample[1], sample[2])
		var expected := WorldPresentation.sun_direction_from_angles(Vector2(sample[3], sample[4]))
		assert_true(moon.is_normalized())
		assert_true(rad_to_deg(moon.angle_to(expected)) < 0.10, str(sample))
		assert_true(absf(LunarSky.fraction(sun, moon) - sample[5]) < 0.015)


func test_star_field_turns_about_the_local_pole_and_crosses_the_date_line() -> void:
	var unix := Time.get_unix_time_from_datetime_string("2027-06-20T00:00:00")
	for latitude: float in [-90.0, -34.0, 0.0, 67.0, 90.0]:
		var first := LunarSky.equator(unix, latitude, -180.0)
		var second := LunarSky.equator(unix + 86164.09, latitude, 180.0)
		var quarter := LunarSky.equator(unix + 21541.02, latitude, 180.0)
		assert_true(first.is_equal_approx(second), "a sidereal day returns to the same stars")
		var pole := first.transposed() * Vector3.BACK
		assert_true(absf(pole.y - sin(deg_to_rad(latitude))) < 0.0001)
		assert_true(pole.is_equal_approx(quarter.transposed() * Vector3.BACK))
		assert_true(absf((first * Vector3.RIGHT).dot(quarter * Vector3.RIGHT)) < 0.0001)
		assert_true(LunarSky.direction(unix, first).is_finite())


func test_moon_clouds_and_horizon_agree_on_water_and_model_even_while_paused() -> void:
	var scene := WorldScene.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(scene)
	scene.build()
	var sun := Vector3(0.52, -0.79, 0.13).normalized()
	var moon := -sun
	scene.set_weather(2, 30.0, {"cloud_cover": 0.0})
	scene.set_time_of_day(sun, -50.0, moon)
	var power := scene._moon.light_energy
	var sky := scene._sky_material
	var sea := scene._ocean_material
	var path: float = sea.get_shader_parameter("moon_strength")
	assert_true(power > 0.0 and path > 0.0)
	assert_eq(sky.get_shader_parameter("moon_dir"), moon)
	assert_eq(sea.get_shader_parameter("moon_dir"), moon)
	assert_true(scene._moon.transform.basis.z.is_equal_approx(moon))
	assert_eq(sky.get_shader_parameter("moon_color"), sea.get_shader_parameter("moon_color"))
	scene.set_weather(2, 4.0, {"cloud_cover": 1.0})
	scene.set_time_of_day(sun, -50.0, moon)
	assert_true(scene._moon.light_energy < power * 0.1)
	assert_true(sea.get_shader_parameter("moon_strength") < path * 0.1)
	scene.set_time_of_day(sun, -50.0, Vector3.DOWN)
	assert_eq(scene._moon.light_energy, 0.0)
	assert_eq(sky.get_shader_parameter("moon_visible"), 0.0)
	assert_eq(sea.get_shader_parameter("moon_strength"), 0.0)
	scene.set_time_of_day(Vector3.UP, 90.0, Vector3.UP)
	assert_eq(scene._moon.light_energy, 0.0)
	assert_eq(sky.get_shader_parameter("moon_visible"), 0.0)
	scene.free()
