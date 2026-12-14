extends TestCase

## Keep the generated table small and in step with the imported art. Doing this only
## in the art tool avoids reading model vertices in a frame during a busy battle.
func test_baked_points_match_every_ship_and_aircraft() -> void:
	var parent := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(parent)
	var measured := preload("res://tools/art/bake_light_points.gd").measure_all(parent)
	parent.free()
	var baked := WorldScene.LightPoints.ANCHORS
	assert_true(measured.size() > 100)
	assert_eq(baked.size(), measured.size())
	for id: String in measured:
		var fixed: Array = baked.get(id, [])
		assert_eq(fixed.size(), 4, id)
		for i in fixed.size():
			assert_true(fixed[i].distance_to(measured[id][i]) < 0.001, "%s light %d needs baking" % [id, i])


## A carrier's island is off center, and a swept wing ends aft of its midpoint.
## Check the anchors against the imported models after adding and removing them.
func test_lamps_sit_on_the_model_rather_than_in_empty_space() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	scene.set_weather(3, 12.0, {})
	scene.set_time_of_day(Vector3.DOWN, -35.0)
	for id: String in ["cw90_nimitz", "usn_esb_puller", "usns_take_lewis_clark", "usaf_kc46a", "usn_cmv22b"]:
		var u := Unit.new()
		u.spec = DataDB.platform(id)
		u.faction = "BLUE"
		u.health = u.spec.health
		if u.spec.domain == "air":
			u.altitude_m = 350.0
			u.flight_state = Unit.FlightState.AIRBORNE
		var entry := WorldPresentation.own_entry(u)
		scene.update(0.0, [entry], entry.key)
		var rec: Dictionary = scene._records[entry.key]
		var root := rec.root as Node3D
		var lamps: Array = root.get_meta("lamps", [])
		assert_eq(lamps.size(), 4)
		var distances := [INF, INF, INF, INF]
		var inv := root.global_transform.affine_inverse()
		for mi: MeshInstance3D in rec.meshes:
			var to_root := inv * mi.global_transform
			for surface in mi.mesh.get_surface_count():
				var vertices: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				for vertex in vertices:
					var p := to_root * vertex
					for i in lamps.size():
						distances[i] = minf(distances[i], p.distance_to(lamps[i].position))
		for i in lamps.size():
			assert_true(distances[i] < 0.03, "%s lamp %d floats %.3f units from the closest vertex" % [id, i, distances[i]])
		if u.spec.domain == "surface":
			assert_near(lamps[0].position.y, rec.bounds.end.y, 0.026)
			assert_true(lamps[1].position.z < 0.0 and lamps[2].position.z > 0.0)
		else:
			assert_true(lamps[0].position.z < 0.0 and lamps[1].position.z > 0.0)
		scene.update(0.0, [], "")
	scene.free()


func test_ocean_rings_under_a_tethered_ship_sample_the_swell() -> void:
	var points: PackedVector3Array = WorldMeshes.ocean().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var previous := 0.0
	var max_spacing := 0.0
	for j in WorldMeshes.OCEAN_RINGS:
		var r := points[1 + j * WorldMeshes.OCEAN_SEGMENTS].x
		assert_true(r > previous)
		if previous < 1000.0:
			max_spacing = maxf(max_spacing, r - previous)
		previous = r
	assert_true(max_spacing <= 16.0, "first kilometre has %.1f m between rings" % max_spacing)
	assert_near(previous, WorldMeshes.OCEAN_FAR_M, 0.1)


func test_reopening_the_view_reuses_only_the_shared_sea_geometry() -> void:
	var first := WorldMeshes.ocean()
	var second := WorldMeshes.ocean()
	assert_true(first == second, "same disc on every ocean, all weather and motion come from the instance")
	assert_true(first.surface_get_material(0) == null)


func test_the_graded_airfield_verge_ends_near_the_runway() -> void:
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	for id: String in ["shore_air_station", "cw90_airfield"]:
		var u := Unit.new()
		u.spec = DataDB.platform(id)
		u.faction = "BLUE"
		u.health = u.spec.health
		var entry := WorldPresentation.own_entry(u)
		scene.update(0.0, [entry], entry.key)
		var rec: Dictionary = scene._records[entry.key]
		var root: Node3D = rec.root
		var earth := root.get_node("Plinth") as MeshInstance3D
		var footprint := (earth.transform * earth.get_aabb()).size
		var shoulder: Vector3 = (footprint - rec.bounds.size) * root.scale * 0.5
		assert_true(shoulder.x > 0.0 and shoulder.x < 60.0 and shoulder.z > 0.0 and shoulder.z < 60.0,
				"%s overhang in metres %s" % [id, shoulder])
		var edge := WorldMaterials.material_for("runway_lights", "")
		assert_true(edge != null and edge.get_shader_parameter("finish") == WorldMaterials.Finish.FIELD_LIGHT)
		scene.update(0.0, [], "")
	scene.free()
