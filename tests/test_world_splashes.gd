extends TestCase


func _effects() -> WorldEffects:
	var fx := WorldEffects.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	return fx


func test_spray_and_foam_share_a_batch_and_move_only_with_time_or_origin() -> void:
	var fx := _effects()
	var at := Vector2(500.0, 199.0)
	fx.origin_nm = at
	fx.burst("splash", at, 0.0)
	fx.tick(1.0)
	var pool := fx.splashes
	var batch := pool.multimesh
	assert_true(pool.visible)
	assert_eq(batch.visible_instance_count, 1)
	assert_eq(batch.mesh.get_surface_count(), 2, "one sheet and one surface of foam")
	# The dummy renderer does not implement MultiMesh readback. Inspect
	# the data uploaded to it, plus the real buffer under the GPU runner.
	var frozen := pool._buffer[12]
	assert_near(frozen, 1.0 / pool.LIFE_S, 0.002)
	fx.rate = 0.0
	fx.tick(8.0)
	assert_eq(pool._buffer[12], frozen)
	fx.origin_nm = at + Vector2(-1, 2)
	fx.tick(1.0)
	var shift := Vector3(pool._buffer[3], pool._buffer[7], pool._buffer[11])
	assert_eq(shift, WorldPresentation.to_world(at, fx.origin_nm, 0.0))
	assert_eq(pool._buffer[12], frozen, "moving the camera cannot age the splash")
	if DisplayServer.get_name() != "headless":
		assert_eq(batch.get_instance_transform(0).origin, shift)
		assert_near(batch.get_instance_custom_data(0).r, frozen, 0.002)
	fx.rate = 4.0
	fx.tick(1.0)
	assert_near(pool._buffer[12], 5.0 / pool.LIFE_S, 0.002)
	fx.tick(1.5)
	assert_true(not pool.visible and pool.patches.is_empty())
	assert_eq(batch.visible_instance_count, 0)
	fx.burst("miss", at, 1.0)
	fx.tick(0.0)
	assert_eq(pool.multimesh, batch, "reuse between impacts")
	fx.reset()
	assert_true(not pool.visible and pool.patches.is_empty())
	fx.free()


func test_only_sea_events_churn_water_and_the_oldest_splash_gives_way_first() -> void:
	var fx := _effects()
	var pool := fx.splashes
	for kind: String in ["hit", "miss", "intercept", "destroyed", "refused"]:
		fx.burst(kind, Vector2.ZERO, 4600.0)
	fx.tick(0.2)
	assert_true(pool.patches.is_empty() and pool.multimesh == null)
	fx.burst("hit", Vector2.ZERO, 2.0)
	fx.burst("destroyed", Vector2.ONE, 9.0)
	assert_eq(pool.patches.size(), 2)
	for i in 45:
		fx.burst("miss", Vector2(i, 0), -1.0, 0.3 if i % 2 else 4.0)
	fx.tick(0.01)
	assert_eq(pool.patches.size(), pool.MAX_SPLASHES)
	assert_eq(pool.patches.front().nm, Vector2(45 - pool.MAX_SPLASHES, 0))
	assert_eq(pool.multimesh.visible_instance_count, pool.MAX_SPLASHES)
	assert_eq(pool.multimesh.instance_count, pool.MAX_SPLASHES)
	fx.tick(pool.LIFE_S + 0.1)
	assert_true(pool.patches.is_empty() and not pool.visible)
	fx.free()


func test_released_smoke_keeps_its_last_displayed_tip_and_does_not_twist_on_a_bend() -> void:
	var fx := _effects()
	var key := "demo"
	var seed := PackedVector3Array([Vector3(0.01, 0, 4), Vector3(0.01, 0.03, 4)])
	fx.eye = Vector3(0.0, 4.0, -60.0)
	fx.trail_extend(key, Vector2(-0.02, 0.03), 4.0, 19.0, seed)
	fx.tick(0.25)
	var last := Vector2(-0.021, 0.031)
	fx.trail_extend(key, last, 4.0, 19.0)
	fx.draw_trails()
	var line: Dictionary = fx._trails[key]
	var mesh: ImmediateMesh = line.mi.mesh
	var path: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(path.size(), 8)
	var right := path[1] - path[0]
	for i in range(2, path.size(), 2):
		var side := path[i + 1] - path[i]
		assert_true(side.dot(right) >= -0.001, "the edges retain their order")
		right = side
	assert_eq(line.pts.size(), 3, "incomplete last section")
	fx.trail_release(key)
	fx.trail_release(key)
	assert_eq(line.pts.size(), 4, "last section fixed in place once")
	assert_eq(Vector2(line.pts[-1].x, line.pts[-1].y), last)
	fx.draw_trails()
	var frozen: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(frozen, path, "no visible jump on release")
	fx.free()


func test_vapour_continues_to_expand_as_it_thins() -> void:
	var fx := _effects()
	fx.launch_puff(Vector2.ZERO, 12.0)
	var cloud := fx._busy.front() as CPUParticles3D
	var width := cloud.scale_amount_curve
	var colour := cloud.color_ramp
	assert_true(width.sample(0.92) > width.sample(0.6), "late billows have room to spread")
	assert_true(colour.sample(0.94).a < colour.sample(0.6).a)
	fx.free()
