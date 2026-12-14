extends TestCase

func _editor() -> ScenarioEditor:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._chart.size = Vector2(580, 468)
	return editor


func test_the_draft_has_its_own_region_and_does_not_touch_the_live_chart() -> void:
	var active := ScenarioLoader.load_file("res://data/scenarios/aegis_bastion.json")
	var other := ScenarioLoader.load_file("res://data/scenarios/gulf_01_hormuz.json")
	Bathymetry.load_for(active)
	var region := Bathymetry.region
	var generation := Bathymetry.generation
	var terrain := Terrain.generation
	var editor := _editor()
	assert_true(editor.load_dict(other))
	var chart := editor._chart
	assert_true(chart._source.region != region)
	assert_eq(chart._source.region, other.map.chart_region)
	assert_true(chart._land.mesh != null)
	var land: Texture2D = ChartRelief.region_rasters(other.map.chart_region).land
	assert_eq(chart._bathymetry.get_shader_parameter("land_tex"), land)
	assert_eq(chart._hypsometry.get_shader_parameter("land_tex"), land)
	assert_eq(chart._bathymetry.get_shader_parameter("depth_raster"), 1.0)
	editor.new_scenario()
	assert_true(chart._land.mesh == null)
	assert_eq(chart._bathymetry.get_shader_parameter("depth_raster"), 0.0)
	assert_eq(Bathymetry.region, region)
	assert_eq(Bathymetry.generation, generation)
	assert_eq(Terrain.generation, terrain)
	editor.free()
	Bathymetry.clear()


func test_draft_land_and_ruler_follow_anchored_zoom_pan_fit_and_resize() -> void:
	var editor := _editor()
	var sc := ScenarioLoader.load_file("res://data/scenarios/lifeline_01_marianas.json")
	assert_true(editor.load_dict(sc))
	var chart := editor._chart
	var original := editor.to_json()
	var centre := chart.center
	var zoom := chart.ppn
	var mesh := chart._land.mesh
	var p := Vector2(135, 81)
	var before := chart.s2w(p)
	chart._zoom(p, 1.25)
	assert_true(before.is_equal_approx(chart.s2w(p)), "the mouse retains its chart position")
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.relative = Vector2(40, -28)
	chart._panning = true
	chart._gui_input(motion)
	chart._panning = false
	assert_true(chart.w2s(before).is_equal_approx(p + motion.relative))
	var ll := Geo.world_to_latlon(chart.s2w(p), sc.map.anchor_lat, sc.map.anchor_lon)
	assert_true(chart.ruler.position_label.text.contains(ChartReadout.format_position(ll.x, ll.y)))
	var origin: Vector2 = chart._bathymetry.get_shader_parameter("view_origin_nm")
	assert_true(chart.s2w(Vector2.ZERO).is_equal_approx(origin))
	assert_true(chart.w2s(Vector2.ZERO).is_equal_approx(chart._land.position))
	assert_near(chart._land.scale.x, chart.ppn, 0.0001)
	assert_near(chart.ruler.length_px, chart.ppn * chart.ruler.step_nm, 0.0001)
	(chart.ruler.get_node("Fit") as Button).pressed.emit()
	assert_eq(chart.center, centre)
	assert_eq(chart.ppn, zoom)
	(chart.ruler.get_node("ZoomIn") as Button).pressed.emit()
	assert_eq(chart.center, centre)
	assert_near(chart.ppn, zoom * 1.25, 0.0001)
	(chart.ruler.get_node("ZoomOut") as Button).pressed.emit()
	assert_near(chart.ppn, zoom, 0.0001)
	chart.size = Vector2(690, 511)
	assert_true(chart.w2s(Vector2.ZERO).is_equal_approx(chart._land.position))
	assert_eq(chart._land.mesh, mesh, "view changes do not triangulate the coast again")
	assert_eq(editor.to_json(), original)
	editor.free()


func test_incomplete_coasts_are_outlines_and_new_drafts_use_local_coordinates() -> void:
	var editor := _editor()
	var chart := editor._chart
	editor.add_coast_point(Vector2(-10, 5))
	editor.add_coast_point(Vector2(10, 5))
	assert_true(chart._land.mesh == null)
	editor.add_coast_point(Vector2(0, 20))
	assert_true(chart._land.mesh != null and editor.on_land(Vector2(0, 10)))
	editor.undo_coast_point()
	assert_true(chart._land.mesh == null and not editor.on_land(Vector2(0, 10)))
	editor.finish_coast()
	assert_true(chart._coasts.is_empty())
	chart.mouse_exited.emit()
	assert_true(chart.ruler.position_label.text.contains(ChartReadout.format_offset(chart.center)))
	chart.ruler.show_position(Vector2.ZERO, {"anchor_lat": 45, "anchor_lon": 181}, true)
	assert_true(chart.ruler.position_label.text.ends_with("179-00 W"))
	editor.free()
