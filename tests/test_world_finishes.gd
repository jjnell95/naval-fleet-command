extends TestCase

## Keep the generated table small and in step with the imported art. Doing this only
## in the art tool avoids reading model vertices in a frame during a busy battle.
func test_baked_points_match_every_ship_and_aircraft() -> void:
	var parent := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(parent)
	var airframes := {}
	var boats := {}
	var planes := {}
	var measured := preload("res://tools/art/bake_light_points.gd").measure_all(parent, airframes, null, boats, planes)
	parent.free()
	assert_eq(planes.size(), WorldScene.LightPoints.WATER_CONTACT.size())
	assert_eq(planes.size(), WorldScene.LightPoints.WATER_SECTIONS.size())
	for id: String in planes:
		var water: Dictionary = planes[id]
		assert_true(not water.is_empty(), id)
		if water.is_empty():
			continue
		var measured_wet := Vector3(water.contact[0], water.contact[1], water.contact[2])
		var saved: Array = WorldScene.LightPoints.WATER_SECTIONS[id]
		assert_true(measured_wet.distance_to(WorldScene.LightPoints.WATER_CONTACT[id]) < 0.001, id)
		assert_near(water.offset, saved[0], 0.001, id)
		assert_eq(water.sections, saved[1], id)
	assert_true(boats.size() >= 20)
	assert_eq(boats.size(), WorldScene.LightPoints.DIVE_HULLS.size())
	for id: String in boats:
		var points: Array = WorldScene.LightPoints.DIVE_HULLS.get(id, [])
		assert_true(points.size() > 4 and points.size() == boats[id].size(), id)
		for i in mini(points.size(), boats[id].size()):
			assert_true(points[i].distance_to(boats[id][i]) < 0.001, "%s submerged point %d" % [id, i])
	var outlines := WorldScene.LightPoints.AIRFRAMES
	assert_eq(outlines.size(), airframes.size())
	for id: String in airframes:
		var outline: Array = outlines.get(id, [])
		assert_true(outline.size() > 4 and outline.size() == airframes[id].size(), id + " needs its camera outline")
		for i in mini(outline.size(), airframes[id].size()):
			assert_true(outline[i].distance_to(airframes[id][i]) < 0.001, "%s framing point %d needs baking" % [id, i])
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


func test_camera_facing_sea_keeps_the_discs_vertices_and_triangles() -> void:
	var cam := Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(cam)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = WorldCamera.FOV_DEG
	var full := WorldMeshes.ocean().surface_get_arrays(0)
	var points: PackedVector3Array = full[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = full[Mesh.ARRAY_INDEX]
	for axis: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		cam.look_at(axis)
		var mesh := WorldMeshes.ocean(cam)
		assert_true(mesh == WorldMeshes.ocean(cam), "a repeated view reuses the same geometry")
		var half := mesh.surface_get_arrays(0)
		assert_true(half[Mesh.ARRAY_VERTEX] == points, "turning the camera cannot shift a wave")
		var visible: PackedInt32Array = half[Mesh.ARRAY_INDEX]
		assert_eq(visible.size() * 2, indices.size())
		var facing := true
		for index in visible:
			if points[index].dot(axis) < -0.0001:
				facing = false
				break
		assert_true(facing, "all triangles face the chosen side of the disc")
	cam.free()


func test_sea_covers_the_whole_view_after_camera_and_pane_changes() -> void:
	var pane := SubViewport.new()
	pane.size = Vector2i(800, 300)
	(Engine.get_main_loop() as SceneTree).root.add_child(pane)
	var scene := WorldScene.new()
	pane.add_child(scene)
	scene.build()
	var eye := Vector3(160.0, 90.0, -230.0)
	var cam := scene.camera
	cam.look_at_from_position(eye, eye + Vector3(0.0, -0.7, -1.0))
	scene.camera_moved()
	var whole := WorldMeshes.ocean()
	assert_true(scene._ocean.mesh != whole, "the wide observer sees only the sea ahead")
	pane.size = Vector2i(120, 600)
	assert_true(scene._ocean.mesh == whole, "the taller view includes water behind the eye")
	pane.size = Vector2i(800, 300)
	cam.look_at(eye + Vector3.DOWN, Vector3.FORWARD)
	scene.camera_moved()
	assert_true(scene._ocean.mesh == whole, "a vertical view sees all directions")
	cam.look_at(eye + Vector3(1.0, 0.0, -1.0))
	cam.fov = 110.0
	scene.camera_moved()
	assert_true(scene._ocean.mesh == whole, "the corner rays cross both axes")
	pane.free()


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


func test_observer_keeps_the_authored_surface_hulls_on_the_waterplane() -> void:
	var authored := preload("res://tools/art/bake_light_points.gd").surface_data()
	assert_true(authored.size() > 20)
	assert_eq(WorldScene.LightPoints.WATERLINES.size(), authored.size())
	for id: String in authored:
		var y := float(authored[id].waterline_y)
		assert_true(y < 0.0, id)
		if authored[id].has("water_contact"):
			# The art source uses the vertices in a band about sea level.
			# Import and cut the finished mesh for an independent check.
			var span: Array = authored[id].water_contact
			var actual: Vector3 = WorldScene.LightPoints.WATER_CONTACT[id]
			for i in 3:
				assert_near(actual[i], span[i], 0.01, id + " waterplane")
		for h: float in [1.7, 2.5, 4.1]:
			var scale := 25.0
			assert_near(WorldScene.surface_lift(id, h, scale) + y * scale, 0.0, 0.0001, "%s waterline stays at sea level as the mast height changes" % id)
		if authored[id].has("bow_mark"):
			var points: Array = WorldScene.LightPoints.BOW_MARKS[id]
			for i in 2:
				var p: Array = authored[id].bow_mark[i]
				assert_true((points[i] as Vector3).distance_to(Vector3(p[0], p[1], p[2])) < 0.0001, id)
			assert_true(points[0].x > 0 and points[0].y > y and points[0].z < 0 and points[1].z < 0)
	assert_near(WorldScene.surface_lift("no_asset", 3, 10), WorldPresentation.hull_lift_m(3, 10), 0.00001)


func test_hull_numbers_follow_only_named_own_ships_and_clear_on_pool_reuse() -> void:
	var marks := preload("res://scripts/ui/world_hull_marks.gd")
	assert_eq(marks.number_from("USS Gettysburg (CG 64)"), "64")
	assert_eq(marks.number_from("USS Truxtun (DDG-103)"), "103")
	assert_eq(marks.number_from("USCGC Bertholf (WMSL 750)"), "750")
	assert_eq(marks.number_from("USNS Supply (T-AOE 6)"), "6")
	assert_eq(marks.number_from("R/V Atlantis (AGOR 25)"), "25")
	assert_eq(marks.number_from("USS Pigeon (ASR 21)"), "21")
	assert_eq(marks.number_from("USNS Big Horn (T-AO 198)"), "198")
	for callsign: String in ["BLUE 01", "USS Ohio", "Track 1001", "Plane (01)", "Custom (DDG 1.25)", "Name (CG 12345)", "Alpha (+82)", "Ship (CG 0)", "Ship (DDG -42)"]:
		assert_eq(marks.number_from(callsign), "", callsign)
	var root := Node3D.new()
	var u := Unit.new()
	var id := "usn_ddg_burke_iii"
	u.callsign = "USS Jack H. Lucas (DDG 125)"
	marks.paint(root, id, {"kind": "visual", "unit": u})
	assert_eq(root.get_child_count(), 0, "an observed ship cannot receive an individual name")
	marks.paint(root, id, {"kind": "own", "unit": u})
	assert_eq(root.get_child_count(), 2)
	for panel: Label3D in root.get_children():
		assert_eq(panel.text, "125")
		assert_true(panel.position.z * panel.basis.z.z > 0.0, "the figure faces outwards")
		assert_true(panel.basis.y.y > .9, "both sides are upright")
	marks.paint(root, id, {"kind": "track"})
	for panel: Label3D in root.get_children():
		assert_true(not panel.visible and panel.text == "", "no former name survives on a track")
	u.callsign = "Second (DDG 127)"
	marks.paint(root, id, {"kind": "own", "unit": u})
	assert_eq(root.get_child_count(), 2, "reuse the original paint")
	assert_eq(root.get_child(0).text, "127")
	marks.clear_hull(root)
	assert_true(not root.get_child(1).visible)
	root.free()


func test_northern_escort_numbers_require_an_own_callsign_and_the_right_pennant_format() -> void:
	var marks := preload("res://scripts/ui/world_hull_marks.gd")
	const NORWAY := "rnon_ffg_fridtjof_nansen"
	const FRIGATE := "rfn_ffg_admiral_gorshkov"
	const CORVETTE := "rfn_fsg_steregushchiy"
	for label: String in ["HNoMS Roald Amundsen (F 311)", "HNoMS Roald Amundsen (F311)", "Custom (F-311)"]:
		assert_eq(marks.number_from(label, NORWAY), "F311")
		assert_eq(marks.number_from(label, FRIGATE), "")
		assert_eq(marks.number_from(label, "usn_ddg_burke_iii"), "")
	for label: String in ["F311", "Custom (311)", "Custom (F -311)", "Custom (F 11)", "Custom (F 1000)", "Custom (F 2+3)", "Custom (DDG 125)"]:
		assert_eq(marks.number_from(label, NORWAY), "", label)
	assert_eq(marks.number_from("Admiral Gorshkov", FRIGATE), "")
	assert_eq(marks.number_from("Stoikiy (545)", CORVETTE), "545")
	assert_eq(marks.number_from("Test (545)", "usn_ddg_burke_iii"), "")
	var art := WorldScene.LightPoints
	for id: String in [NORWAY, FRIGATE, CORVETTE]:
		assert_eq(art.POSTS[id].size(), 3, id)
		assert_true(art.HELIPADS[id].x < -3.0, "the spot rests on the stern")
		assert_eq(art.DECK_LAMPS[id].size(), 14, id)
		assert_true(art.ENSIGNS[id].y > art.BOW_MARKS[id][0].y)
		var root := Node3D.new()
		var own := Unit.new()
		own.callsign = "HNoMS Fridtjof Nansen (F 310)" if id == NORWAY else "Ship (417)"
		marks.paint(root, id, {"kind": "visual", "unit": own})
		assert_eq(root.get_child_count(), 0)
		marks.paint(root, id, {"kind": "own", "unit": own})
		assert_eq(root.get_child_count(), 2)
		for panel: Label3D in root.get_children():
			assert_eq(panel.text, "F310" if id == NORWAY else "417")
			assert_true(panel.position.z * panel.basis.z.z > 0.0, "both numbers face outwards")
		marks.ensign(root, id, true, Vector3.LEFT, 11.)
		marks.paint(root, id, {"kind": "visual", "unit": own})
		for node: Node3D in root.get_children():
			assert_true(not node.visible, "returning a ship to the pool clears its paint and ensign")
		root.free()


func test_observer_ensign_only_on_the_focused_own_hull() -> void:
	var marks := preload("res://scripts/ui/world_hull_marks.gd")
	var authored := preload("res://tools/art/bake_light_points.gd").surface_data()
	var root := Node3D.new()
	var id := "usn_ddg_burke_iii"
	var wind := Vector3(2, 0, -4)
	marks.ensign(root, id, false, wind, 0)
	assert_eq(root.get_child_count(), 0)
	marks.ensign(root, id, true, wind, 0)
	var flag: MeshInstance3D = root.get_node("Ensign")
	var p: Array = authored[id].ensign
	assert_true(flag.position.distance_to(Vector3(p[0], p[1], p[2])) < .0001)
	assert_eq(flag.material_override.get_shader_parameter("apparent_wind"), Vector2(2, -4))
	root.scale = Vector3.ONE * 15
	marks.ensign(root, id, true, wind, 10)
	assert_near(flag.material_override.get_shader_parameter("apparent_wind").x, -3.1444, .0001)
	marks.ensign(root, id, false, wind, 0)
	assert_true(not flag.visible)
	marks.ensign(root, id, true, wind, 10)
	assert_eq(root.get_child_count(), 1)
	marks.clear_hull(root)
	assert_true(not flag.visible)
	root.free()


func test_flag_uses_the_country_of_the_host_ship() -> void:
	var marks := preload("res://scripts/ui/world_hull_marks.gd")
	for id: String in WorldScene.LightPoints.ENSIGNS:
		var root := Node3D.new()
		marks.ensign(root, id, true, Vector3.LEFT, 15)
		var cloth: MeshInstance3D = root.get_node("Ensign")
		var expected: int = {
			"fra_lhd_mistral": marks.Flag.FRANCE,
			"fra_cvn_charles_de_gaulle": marks.Flag.FRANCE,
			"rn_cvf_queen_elizabeth": marks.Flag.UNITED_KINGDOM,
			"rnon_ffg_fridtjof_nansen": marks.Flag.NORWAY,
			"rfn_ffg_admiral_gorshkov": marks.Flag.RUSSIA,
			"rfn_fsg_steregushchiy": marks.Flag.RUSSIA,
			"fra_ffg_fremm": marks.Flag.FRANCE,
			"rn_ddg_type45": marks.Flag.UNITED_KINGDOM,
			"rnon_aux_maud": marks.Flag.NORWAY,
			"ita_ddg_horizon": marks.Flag.ITALY,
			"jmsdf_ddg_maya": marks.Flag.JAPAN,
			"jmsdf_dd_akizuki": marks.Flag.JAPAN,
		}.get(id, marks.Flag.UNITED_STATES)
		assert_eq(cloth.material_override.get_shader_parameter("country"), expected, id)
		root.free()


func test_merchant_waterlines_follow_the_hull_and_sighted_ships_have_no_deck_camera() -> void:
	var art := WorldScene.LightPoints
	var scene := WorldScene.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	scene.build()
	for id: String in ["civ_merchant_bulk", "cw90_merchant", "civ_tanker_vlcc", "civ_fishing_trawler"]:
		var ship := Unit.new()
		ship.spec = DataDB.platform(id)
		ship.id = 1
		ship.faction = "BLUE"
		ship.health = ship.spec.health
		ship.heading_deg = 132.0
		ship.speed_kn = 12.0
		assert_true(not art.BOW_MARKS.has(id) and not art.ENSIGNS.has(id), id)
		assert_eq(art.POSTS[id].size(), 3)
		var own := WorldPresentation.own_entry(ship)
		var visible := WorldPresentation.visual_entry(ship, null, true)
		for entry: Dictionary in [own, visible]:
			scene.update(0.01, [entry], entry.key)
			var rec: Dictionary = scene._records[entry.key]
			var root: Node3D = rec.root
			var wave: MeshInstance3D = rec.bow
			assert_true(wave != null and wave.visible, id)
			if wave != null:
				var wet: Vector3 = art.WATER_CONTACT[id] * root.scale.x
				var heading := WorldPresentation.heading_vector(ship.heading_deg)
				assert_near(wave.position.dot(heading), (wet.x + wet.y) * 0.5, 0.001, id)
				assert_near(wave.scale.x, (wet.y - wet.x) * 1.5, 0.01, id)
				assert_true(wet.y - wet.x > 0.9 * ship.spec.length_m)
				assert_near(rec.bow_beam, wet.z, 0.01)
			var expected := ship if entry.kind == "own" else null
			assert_eq(WorldView.DeckCamera.available(rec, own), expected)
		scene.reset()
	scene.free()
