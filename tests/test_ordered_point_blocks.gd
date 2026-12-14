extends TestCase
## A broad phase may return extra items but never omit one in range or
## change the order in which the consumer sees them.


func _filter(points: PackedVector2Array, ids: PackedInt32Array, at: Vector2, radius: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i in ids:
		if points[i].distance_to(at) <= radius:
			found.append(i)
	return found


func test_broad_phase_preserves_order_at_boundaries_and_on_scattered_maps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1079
	for n: int in [0, 1, 47, 48, 49, 72, 97, 500, 1000]:
		var points := PackedVector2Array()
		var ids := PackedInt32Array()
		for i in n:
			var center := Vector2(-120.5, 19) if i % 91 < 48 else Vector2(240, -290.25)
			var offset := Vector2(rng.randf_range(-57, 57), rng.randf_range(-49, 49))
			points.append(center + offset)
			ids.append(n-1-i)
		var blocks := OrderedPointBlocks.new(points, ids)
		assert_eq(blocks.query(Vector2.ZERO, INF), ids)
		assert_eq(blocks.query(Vector2.ZERO, 1e6), ids)
		if n == 0:
			continue
		for k in 20:
			var c := points[rng.randi_range(0, n - 1)]
			var d := c.distance_to(points[rng.randi_range(0, n - 1)])
			for r: float in [0.0, maxf(d - .0001, 0.0), d, d + .0001]:
				var partial := _filter(points, blocks.query(c, r), c, r)
				assert_eq(partial, _filter(points, ids, c, r), "%d points, draw %d, radius %f" % [n, k, r])


func test_blocks_prune_disjoint_runs_without_losing_an_end_or_duplicate() -> void:
	var points := PackedVector2Array()
	var ids := PackedInt32Array()
	for i in 113:
		points.append(Vector2(10, 25) if i < 24 or i >= 96 else Vector2(1000, 800))
		ids.append(i)
	ids.append(0)
	var blocks := OrderedPointBlocks.new(points, ids)
	assert_eq(blocks.query(Vector2(10, 25), 0.0), ids.slice(0, 24) + ids.slice(96))
	assert_eq(blocks.query(Vector2(500, 500), 5.0).size(), 0)
	assert_eq(blocks.query(Vector2(1000, 800), 1.0), ids.slice(24, 96))


func test_wide_fleet_keeps_the_same_saved_state_as_the_unbatched_loop() -> void:
	var sc := ScenarioWorkshop.generate({"seed": 83, "blue_ships": 64, "red_ships": 64,
			"blue_carriers": 0, "red_carriers": 0, "blue_subs": 2, "red_subs": 2})
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	sim.seed_override = 83
	SimClock.set_paused(true)
	assert_true(sim.load_scenario("res://work/wide-test.json", sc))
	var start := sim.capture_snapshot()
	var expected := PackedByteArray()
	for reference: bool in [true, false]:
		assert_eq(sim.restore_snapshot(start), "")
		sim.sensor_manager.reference_path = reference
		SimClock.advance(2.0)
		var bytes := var_to_bytes(sim.capture_snapshot())
		if reference:
			expected = bytes
		else:
			assert_true(bytes == expected, "all saved fields and random streams match across the two runs")
	sim.unit_manager.clear()
	sim.free()
