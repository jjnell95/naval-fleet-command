extends TestCase
## The noise in the 3D view's wake and rain must stay random hours into a mission: both scroll
## with mission seconds, so the lattice cells they hash grow without bound.


func _hash_body(code: String, name: String) -> String:
	var at := code.find("float %s(" % name)
	if at < 0:
		return ""
	return code.substr(at, code.find("}", at) - at)


func test_wake_and_rain_hash_their_lattice_in_integers() -> void:
	# A float hash, fract(p * vec2(123.34, 456.21)), of cells whose row index grows with mission
	# seconds gives neighbouring rows the same value: after half an hour the rain was a comb of
	# identical dashes and after a few hours the wake's foam ran in fixed streaks.
	for path: String in ["res://scripts/ui/world_wake.gdshader", "res://scripts/ui/world_rain.gdshader"]:
		var shader: Shader = load(path)
		assert_true(shader.get_shader_uniform_list().size() > 0, "%s compiles" % path)
		var code := shader.code
		assert_true(not code.contains("hash21") and not code.contains("123.34"), "%s has no float lattice hash" % path)
		assert_true(code.contains("world_noise(") or code.contains("world_hash("), "%s hashes with world_hash" % path)
	var rain: String = (load("res://scripts/ui/world_rain.gdshader") as Shader).code
	var body := _hash_body(rain, "world_hash")
	assert_true(body.contains("uvec2") and not body.contains("fract("), "the rain's copy of the hash is the integer one")
	assert_true(rain.contains("mod(weather_time"), "and its scroll is wrapped, so a cell keeps its precision late in a mission")
