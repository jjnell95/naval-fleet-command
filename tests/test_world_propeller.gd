extends TestCase
## The propellers of the 3D view must stay readable under time compression: they turn in real
## seconds, not at the mission clock's pace.


func _airborne_scene(pid: String) -> Array:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	var spec := DataDB.platform(pid)
	var u := Unit.new()
	u.spec = spec
	u.faction = "BLUE"
	u.callsign = pid
	u.health = spec.health
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = 3000.0
	u.speed_kn = 250.0
	var entry := WorldPresentation.own_entry(u)
	return [scene, entry]


func _angle(scene: WorldScene, key: String) -> float:
	var pivots: Array = (scene._records[key]["root"] as Node3D).get_meta("propellers", [])
	return (pivots[0] as Node3D).rotation.x


## The turn of one frame, wrapped into the gap between two of `blades` blades: what the eye sees.
func _apparent(step: float, blades: int) -> float:
	var gap := TAU / blades
	return fposmod(step + gap * 0.5, gap) - gap * 0.5


func test_propellers_turn_forward_and_readably_at_every_clock_rate() -> void:
	var made := _airborne_scene("usn_transport_c2a")
	var scene: WorldScene = made[0]
	var entry: Dictionary = made[1]
	var key: String = entry["key"]
	scene.paused = false
	scene.update(1.0 / 60.0, [entry], key)
	var pivots: Array = (scene._records[key]["root"] as Node3D).get_meta("propellers", [])
	assert_true(not pivots.is_empty(), "the C-2A has propeller pivots")
	var frame := 1.0 / 60.0
	for rate: float in SimClock.SPEEDS:
		scene.time_rate = rate
		var before := _angle(scene, key)
		scene.sim_now += frame * rate
		scene.update(frame, [entry], key)
		var step := _apparent(_angle(scene, key) - before, 8)
		assert_true(step > 0.0, "at %sx the eight blades turn forward (apparent %.3f rad a frame)" % [rate, step])
		assert_true(step <= PI / 8.0 * 0.5, "at %sx a frame turns at most a quarter of a blade gap (%.3f rad)" % [rate, step])
		assert_true(absf(_apparent(_angle(scene, key) - before, 6)) <= PI / 6.0 * 0.5, "and so do six")
	scene.paused = true
	var held := _angle(scene, key)
	scene.sim_now += 30.0
	scene.update(0.5, [entry], key)
	assert_eq(_angle(scene, key), held, "a paused clock stops the blades")
	scene.reset()
	scene.sim_now = 0.5
	scene.lead_s = 0.0
	scene.update(frame, [entry], key)
	assert_near(_angle(scene, key), 0.5 * WorldScene.PROPELLER_RAD_S, 1e-5, "a reopened scene starts them from the mission time")
	scene.free()


func test_super_hercules_has_four_independent_propeller_pivots() -> void:
	for id in ["usaf_c130j30", "usmc_kc130j"]:
		_check_four_pivots(id)


func _check_four_pivots(id: String) -> void:
	var made := _airborne_scene(id)
	var scene: WorldScene = made[0]
	var entry: Dictionary = made[1]
	scene.paused = false
	scene.update(0.01, [entry], entry.key)
	var pivots: Array = (scene._records[entry.key].root as Node3D).get_meta("propellers", [])
	assert_eq(pivots.size(), 4)
	var first := {}
	for pivot: Node3D in pivots:
		first[pivot.position] = pivot.rotation.x
	assert_eq(first.size(), 4)
	scene.update(0.04, [entry], entry.key)
	for pivot: Node3D in pivots:
		assert_true(first[pivot.position] != pivot.rotation.x)
		first[pivot.position] = pivot.rotation.x
	scene.paused = true
	scene.update(0.2, [entry], entry.key)
	for pivot: Node3D in pivots:
		assert_eq(first[pivot.position], pivot.rotation.x)
	scene.free()
