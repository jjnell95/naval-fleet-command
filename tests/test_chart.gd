extends TestCase
## The chart's presentation: the readout's formats, the radio line's timing, the land rasters behind
## the relief and the height readout, the charted box, and the regional display's view and input.
## Everything here is presentation; none of it may show the player something the plot does not hold.

const ISLAND := {
	"id": "test_island",
	"name": "Test Island",
	"elevation_m": 300.0,
	"points_nm": [[-5, -5], [5, -5], [5, 5], [-5, 5]],
}


func _unit(faction := "BLUE", position := Vector2.ZERO, callsign := "") -> Unit:
	var u := Unit.new()
	u.spec = DataDB.platform("usn_ddg_burke_iii")
	u.faction = faction
	u.position = position
	u.callsign = callsign
	u.health = u.spec.health
	for sensor_id in u.spec.sensor_ids:
		u.sensors.append(DataDB.sensor(sensor_id))
	return u


func _world(lat: float, lon: float, lat0: float, lon0: float) -> Vector2:
	return Vector2((lon - lon0) * 60.0 * cos(deg_to_rad(lat0)), (lat - lat0) * 60.0)


func test_explicit_chart_framing_supersedes_the_opening_layout_fit() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(900, 400)
	map.fit_initial_view(Vector2.ZERO, 100.0)
	map.center_on(Vector2(10, 5))
	map._apply_pending_fit()
	assert_eq(map.center_nm, Vector2(10, 5))
	map.fit_initial_view(Vector2.ZERO, 100.0)
	map.zoom_at_center(2.0)
	map._apply_pending_fit()
	assert_eq(map.ppn, 8.0)
	map.fit_initial_view(Vector2.ZERO, 100.0)
	map.restore_chart_view({"center": Vector2(-6, 9), "ppn": 40.0})
	map._apply_pending_fit()
	assert_eq(map.center_nm, Vector2(-6, 9))
	assert_eq(map.ppn, 40.0)
	map.free()


# --- Readout ----------------------------------------------------------------------------

func test_position_reads_degrees_and_zero_padded_minutes() -> void:
	assert_eq(ChartReadout.format_position(30.8167, 15.7667), "30-49 N / 015-46 E")
	assert_eq(ChartReadout.format_position(12.4833, 43.9833), "12-29 N / 043-59 E")
	assert_eq(ChartReadout.format_position(-5.9999, -0.5), "06-00 S / 000-30 W", "south and west, rounded to the minute")
	assert_eq(ChartReadout.format_position(68.9999, 13.0), "69-00 N / 013-00 E", "59.99 minutes rounds up into the next degree")
	assert_eq(ChartReadout.format_position(0.0, 114.5), "00-00 N / 114-30 E")


func test_depth_and_height_read_in_feet_with_separators() -> void:
	assert_eq(ChartReadout.format_feet(309.07), "1,014 ft")
	assert_eq(ChartReadout.format_feet(102.7), "337 ft")
	assert_eq(ChartReadout.format_feet(0.0), "0 ft")
	assert_eq(ChartReadout.format_feet(400000.0), "1,312,336 ft")
	assert_eq(ChartReadout.depth_line(false, 0.0, 309.07), "Depth: 1,014 ft")
	assert_eq(ChartReadout.depth_line(true, 102.7, 0.0), "Height: 337 ft")
	assert_eq(ChartReadout.depth_line(false, 0.0, Bathymetry.UNKNOWN), "", "no chart, no depth line")


func test_scale_bar_is_a_round_length_between_60_and_160_pixels_at_every_zoom() -> void:
	var ppn := TacticalMap.MIN_PPN
	while ppn <= TacticalMap.MAX_PPN:
		var nm := ChartReadout.scale_step_nm(ppn)
		assert_true(ChartReadout.SCALE_STEPS_NM.has(nm), "a round step")
		assert_true(nm * ppn >= 60.0 and nm * ppn <= 160.0, "%.3f nm at %.2f px/nm is %.0f px" % [nm, ppn, nm * ppn])
		ppn *= 1.07
	assert_eq(ChartReadout.format_nmi(10.0), "10 nmi")
	assert_eq(ChartReadout.format_nmi(0.5), "0.5 nmi")
	assert_eq(ChartReadout.format_nmi(0.02), "0.02 nmi")


func test_edge_chart_marks_can_be_picked_by_label_and_clear_with_the_engagement() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(420, 160)
	var pos := map.screen_to_world(Vector2(415, 3))
	var label := "Convoy rendezvous"
	map.restore_chart_marks({pos: label, Vector2.INF: "bad position", Vector2.ZERO: "  "})
	assert_eq(map.chart_marks.size(), 1)
	var box := map._mark_label_rect(map.world_to_screen(pos), label)
	assert_true(Rect2(Vector2.ZERO, map.size).encloses(box), "the label fits at the upper right corner")
	assert_eq(map.chart_mark_at(box.get_center()), pos, "the flipped label still opens its flag")
	map.reset_presentation()
	assert_true(map.chart_marks.is_empty(), "a fresh operation has a fresh chart")
	map.free()


# --- Radio line -------------------------------------------------------------------------

func test_radio_line_holds_six_seconds_then_fades_over_one() -> void:
	assert_near(RadioLine.alpha_at(0.0), 1.0)
	assert_near(RadioLine.alpha_at(5.99), 1.0)
	assert_near(RadioLine.alpha_at(6.5), 0.5, 0.001)
	assert_near(RadioLine.alpha_at(7.0), 0.0)
	var radio := RadioLine.new()
	radio.post("Contact bearing 045", "info", null, 10.0)
	assert_true(not radio.is_fading(15.9), "a held line is static on a paused chart")
	assert_true(radio.is_fading(16.0), "redraw every frame once the fade begins")
	assert_eq(radio.visible(12.0).size(), 1, "showing during the hold")
	assert_eq(radio.visible(16.8).size(), 1, "still fading")
	assert_eq(radio.visible(17.1).size(), 0, "gone after hold plus fade")
	assert_true(radio.entries.is_empty(), "a faded line is dropped")
	assert_true(not radio.is_fading(17.1))


func test_radio_line_keeps_the_newest_three_with_the_latest_last() -> void:
	var radio := RadioLine.new()
	for i in 5:
		radio.post("line %d" % i, "alert" if i == 4 else "info", null, float(i))
	var shown := radio.visible(4.5)
	assert_eq(shown.size(), RadioLine.MAX_LINES)
	assert_eq(shown[0]["text"], "line 2", "the oldest two were dropped")
	assert_eq(shown[2]["text"], "line 4", "the latest is last (drawn at the bottom)")
	assert_eq(shown[2]["severity"], "alert")


func test_radio_line_names_its_speaker_and_rings_it_only_while_showing() -> void:
	var ship := _unit("BLUE", Vector2.ZERO, "USS Bulkeley (DDG 84)")
	assert_eq(RadioLine.format("Missile away", ship), "USS Bulkeley (DDG 84): Missile away")
	assert_eq(RadioLine.format("Mission time 08:00", null), "Mission time 08:00", "a system line is bare")
	var t := Track.new()
	t.id = "T1001"
	assert_eq(RadioLine.format("Splash", t), "T1001 UNK: Splash", "a contact goes by what the plot holds, not its true name")
	var map := TacticalMap.new()
	map.post_message("Missile away", "info", ship)
	assert_eq(map._radio.entries.size(), 1)
	assert_eq(map._radio.speakers(1.0), [ship], "the speaker is ringed while the line is up")
	assert_true(map._radio.speakers(RadioLine.HOLD_S + RadioLine.FADE_S + 0.1).is_empty(), "and not after")
	map.reset_presentation()
	assert_true(map._radio.entries.is_empty(), "a restart clears the radio line")
	map.free()


# --- Rasters ----------------------------------------------------------------------------

func test_every_region_has_land_rasters_on_the_depth_grid() -> void:
	for name: String in Bathymetry.REGIONS:
		assert_true(ResourceLoader.exists(ChartRelief.land_path(name)), "%s has a land height raster" % name)
		assert_true(ResourceLoader.exists(ChartRelief.land_relief_path(name)), "%s has a land relief raster" % name)
		var r := ChartRelief.region_rasters(name)
		var depth := Bathymetry.source_image(name)
		assert_true(r.get("land") != null and r.get("land_relief") != null and r.get("water") != null, "%s rasters load" % name)
		var heights := ChartRelief.land_heights(name)
		assert_eq(int(heights.get("w", 0)), depth.get_width(), "%s land raster shares the depth grid" % name)
		assert_eq(int(heights.get("h", 0)), depth.get_height(), "%s land raster shares the depth grid" % name)
		assert_eq((r["land_relief"] as Texture2D).get_size(), Vector2(depth.get_size()), "%s land relief shares it too" % name)


func test_water_mask_is_white_on_water_and_black_on_the_raster_land() -> void:
	var mask := (ChartRelief.region_rasters("arabian_sea")["water"] as Texture2D).get_image()
	var r: Dictionary = Bathymetry.REGIONS["arabian_sea"]
	var at := func(lat: float, lon: float) -> float:
		return mask.get_pixel(int((lon - float(r["lon_min"])) / float(r["cell_lon"])), int((float(r["lat_max"]) - lat) / float(r["cell_lat"]))).r
	assert_near(at.call(26.6, 52.0), 1.0, 0.001, "the Persian Gulf is water")
	assert_near(at.call(24.0, 60.0), 1.0, 0.001, "the Gulf of Oman is water")
	assert_near(at.call(29.0, 53.0), 0.0, 0.001, "the Zagros is land")
	assert_near(at.call(20.0, 50.0), 0.0, 0.001, "the Empty Quarter is land")


func test_height_decoding_and_bilinear_lookup() -> void:
	assert_near(ChartRelief.decode(0), 0.0)
	assert_near(ChartRelief.decode(255), 6000.0, 0.001)
	assert_near(ChartRelief.decode(128), 6000.0 * pow(128.0 / 255.0, 2.0), 0.001)
	# A 2x2 raster over a 2x2 nm box, north row first: cell centres at x 0.5/1.5, y 1.5 (north)/0.5.
	var data := PackedByteArray([0, 255, 0, 255])
	var world := Rect2(0, 0, 2, 2)
	assert_near(ChartRelief.sample_heights(data, 2, 2, world, Vector2(0.5, 1.5)), 0.0, 0.001, "west cell")
	assert_near(ChartRelief.sample_heights(data, 2, 2, world, Vector2(1.5, 0.5)), 6000.0, 0.001, "east cell")
	assert_near(ChartRelief.sample_heights(data, 2, 2, world, Vector2(1.0, 1.0)), 3000.0, 0.001, "halfway between")
	assert_eq(ChartRelief.sample_heights(data, 2, 2, world, Vector2(5.0, 1.0)), ChartRelief.UNKNOWN, "off the raster")


func test_height_readout_knows_mountains_from_the_gulf() -> void:
	Bathymetry.clear()
	assert_eq(ChartRelief.height_at(Vector2.ZERO), ChartRelief.UNKNOWN, "no chart, no height")
	Bathymetry.set_anchor(26.3, 56.6)
	assert_true(ChartRelief.height_at(_world(26.6, 52.0, 26.3, 56.6)) < 1.0, "the Persian Gulf is at sea level")
	var zagros := ChartRelief.height_at(_world(29.6, 52.5, 26.3, 56.6))
	assert_true(zagros > 1000.0 and zagros < 4500.0, "the Zagros near Shiraz is high ground: %.0f m" % zagros)
	var hajar := ChartRelief.height_at(_world(23.1, 57.5, 26.3, 56.6))
	assert_true(hajar > 400.0, "the Hajar range is high ground: %.0f m" % hajar)
	Bathymetry.clear()


func test_charted_box_hands_the_coast_to_the_polygons_only_where_there_are_polygons() -> void:
	Terrain.clear()
	var sim := Simulation.new()
	sim.scenario = {"map": {"charted_nm": [-50, -40, 60, 70]}}
	assert_eq(ChartFloor.charted_box(sim), Rect2(), "no polygons: the raster owns every coast")
	Terrain.load_from({"terrain": {"land": [ISLAND]}})
	assert_eq(ChartFloor.charted_box(sim), Rect2(-50, -40, 110, 110), "the scenario's stated charted box")
	sim.scenario = {}
	assert_eq(ChartFloor.charted_box(sim), Terrain.bounds, "no stated box: the polygons' own extent")
	Terrain.clear()
	sim.free()


func test_land_fill_is_one_mesh_for_every_landmass() -> void:
	# Regression: ChartLand drew one mesh per landmass, 689 draw calls a frame in the regional pane
	# for the (since cut) Norwegian Sea joint task force. The whole coastline is one mesh now: one
	# draw call, the same triangles. Taiwan's chart is the largest that still ships.
	var sc = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/pacific_02_taiwan_strait.json"))
	Terrain.load_from(sc)
	assert_true(Terrain.landmasses.size() > 400, "a coastline of many islands")
	var mesh := ChartLand.land_mesh()
	assert_true(mesh != null and mesh.get_surface_count() == 1, "one mesh of one surface for %d landmasses" % Terrain.landmasses.size())
	var verts := 0
	var indices := 0
	for l: Landmass in Terrain.landmasses:
		var tri := Geometry2D.triangulate_polygon(l.points)
		if not tri.is_empty():
			verts += l.points.size()
			indices += tri.size()
	if mesh != null:
		assert_eq(mesh.surface_get_array_len(0), verts, "every landmass's vertices")
		assert_eq(mesh.surface_get_array_index_len(0), indices, "and every landmass's own triangulation")
		var box := mesh.get_aabb()
		var b := Terrain.bounds
		assert_true(Vector2(box.position.x, box.position.y).is_equal_approx(Vector2(b.position.x, -b.end.y)) and Vector2(box.size.x, box.size.y).is_equal_approx(b.size), "in world nm with y negated, as the land shader reads it")
	assert_eq(ChartLand.land_mesh(), mesh, "built once per coastline")
	Terrain.load_from({"terrain": {"land": [ISLAND]}})
	var island := ChartLand.land_mesh()
	assert_true(island != null and island != mesh and island.surface_get_array_len(0) == 4, "rebuilt when the coastline changes")
	Terrain.clear()
	assert_eq(ChartLand.land_mesh(), null, "no land, no mesh")


func test_paused_tactical_rasters_can_clear_and_restore_coverage() -> void:
	var manager := UnitManager.new()
	manager.add_unit(_unit("BLUE", Vector2(10, 8)))
	var map := TacticalMap.new()
	map.unit_manager = manager
	(Engine.get_main_loop() as SceneTree).root.add_child(map)
	for enabled: bool in [true, false, false, true]:
		map.show_coverage = enabled
		map._process(0.0)
		for layer: ChartLayer in [map._floor, map._land]:
			layer._process(0.0)
			assert_eq(layer.sensor_coverage_on, enabled)
			assert_eq(not layer.sensor_coverage.is_empty(), enabled, "both rasters follow the switch without advancing the clock")
	map.free()
	manager.free()


func test_the_cached_chart_follows_the_live_plot_at_fractional_scales() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(1280, 465)
	map.scale = Vector2(1.25, 1.25)
	(Engine.get_main_loop() as SceneTree).root.add_child(map)
	var target := map._floor.get_viewport() as SubViewport
	assert_true(target != null)
	for extent: Vector2 in [Vector2(1280, 465), Vector2(960, 539)]:
		map.size = extent
		var pixels := map.get_viewport().get_stretch_transform() * map.get_global_transform_with_canvas()
		assert_eq(target.size, Vector2i((pixels * extent).round()))
		for layer: Control in [map._floor, map._land, map._coast_layer]:
			assert_eq(layer.size, map.size)
			assert_eq(layer.get_viewport(), target)
			assert_eq(target.canvas_transform * layer.size, pixels * map.size)
			target.render_target_update_mode = SubViewport.UPDATE_DISABLED
			layer.draw.emit()
			assert_eq(target.render_target_update_mode, SubViewport.UPDATE_ONCE)
	var pane := Control.new()
	pane.size = Vector2(720, 268)
	(Engine.get_main_loop() as SceneTree).root.add_child(pane)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.reparent(pane, false)
	assert_eq(map._floor.size, pane.size, "a swap must refit after the viewport is back in the tree")
	assert_eq(target.size, Vector2i((map.get_viewport().get_stretch_transform() * (map.scale * pane.size)).round()))
	pane.free()


# --- Regional map -----------------------------------------------------------------------

func test_regional_dots_follow_chart_filters_and_friendly_position_reports() -> void:
	var manager := UnitManager.new()
	var tracks := TrackManager.new()
	var map := TacticalMap.new()
	var regional := RegionalMap.new()
	map.unit_manager = manager
	map.track_manager = tracks
	regional.map = map
	regional.size = Vector2(360, 360)
	var boat := Unit.new()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.faction = "BLUE"
	boat.position = Vector2(-60, -40)
	boat.depth_m = 120.0
	manager.add_unit(boat)
	manager.configure_submarine_comms("BLUE", true)
	var reported := boat.position
	boat.position = Vector2(30, 40)
	var neutral := tracks.report_intel("BLUE", _unit("CIV"), Vector2(60, 50), 1.0, 0.0, "Report")
	neutral.identity = "NEUTRAL"
	var unknown := tracks.report_intel("BLUE", _unit("RED"), Vector2(-50, 10), 1.0, 0.0, "Report")
	map.show_neutrals = false
	regional._process(0.0)
	assert_true(regional._points.has(regional.world_to_regional(unknown.position)), "the visible contact stays on the overview")
	assert_true(not regional._points.has(regional.world_to_regional(neutral.position)), "hiding neutral contacts clears their overview dots")
	assert_true(regional._points.has(regional.world_to_regional(reported)), "a disconnected boat stays at its last report")
	assert_true(not regional._points.has(regional.world_to_regional(boat.position)), "the overview cannot follow its private motion")
	assert_eq(regional._held, PackedByteArray([0, 0]), "outside reports and a silent boat draw as hollow dots")
	boat.depth_m = 0.0
	unknown.reported = false
	map.show_neutrals = true
	regional._process(0.0)
	assert_true(regional._points.has(regional.world_to_regional(neutral.position)), "showing neutral contacts restores their dots")
	assert_true(regional._points.has(regional.world_to_regional(boat.position)), "a check-in moves the dot to the current position")
	assert_true(not regional._points.has(regional.world_to_regional(reported)), "the old position clears")
	assert_true(regional._held[regional._points.find(regional.world_to_regional(boat.position))] == 1, "connected boat draws as a solid dot")
	assert_true(regional._held[regional._points.find(regional.world_to_regional(unknown.position))] == 1, "a current observation replaces a report")
	map._record_wrecks()
	boat.depth_m = 120.0
	boat.alive = false
	map._record_wrecks()
	assert_eq(map._wrecks[boat]["pos"], reported, "a private loss is only marked at the reported position")
	regional.free()
	map.free()
	tracks.free()
	manager.free()


func _regional_fixture() -> Dictionary:
	var sim := Simulation.new()
	sim.map_center = Vector2.ZERO
	sim.map_extent_nm = 200.0
	var manager := UnitManager.new()
	var map := TacticalMap.new()
	map.simulation = sim
	map.unit_manager = manager
	map.size = Vector2(1000, 600)
	map.ppn = 4.0
	var regional := RegionalMap.new()
	regional.map = map
	regional.size = Vector2(288, 288)
	return {"sim": sim, "manager": manager, "map": map, "regional": regional}


func _free(f: Dictionary) -> void:
	(f["regional"] as Node).free()
	(f["map"] as Node).free()
	(f["manager"] as Node).free()
	(f["sim"] as Node).free()


func test_chart_jumps_restore_position_and_scale_and_allow_a_new_branch() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(1000, 600)
	map.fit_initial_view(Vector2(3, 4), 120.0)
	map._apply_pending_fit()
	var opening := map.chart_view()
	assert_true(not map.can_revisit_chart_view(), "initial layout starts a fresh chart history")
	map.center_on(Vector2(19, 23))
	var report := map.chart_view()
	map.fit_to(Vector2(80, 62), 75.0)
	var area := map.chart_view()
	assert_true(area.ppn != report.ppn)
	map.revisit_chart_view()
	assert_eq(map.chart_view(), report)
	map.center_on(Vector2(19, 23))
	assert_true(map.can_revisit_chart_view(true), "locating the same symbol preserves the forward view")
	map.revisit_chart_view()
	assert_eq(map.chart_view(), opening)
	map.revisit_chart_view(true)
	assert_eq(map.chart_view(), report)
	map.revisit_chart_view(true)
	assert_eq(map.chart_view(), area)
	map.revisit_chart_view()
	map.center_on(Vector2(-30, 11))
	assert_true(not map.can_revisit_chart_view(true), "a different destination starts a new branch")
	map.revisit_chart_view()
	assert_eq(map.chart_view(), report)
	map.free()


func test_saved_chart_view_survives_initial_layout_and_clears_previous_scenario_history() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(1000, 600)
	map.center_on(Vector2(47, 13))
	map.zoom_at_center(1.5)
	var saved := map.chart_view()
	map.reset_presentation()
	map.fit_initial_view(Vector2(-20, 30), 250.0)
	map.restore_chart_view(saved)
	map._apply_pending_fit()
	assert_eq(map.chart_view(), saved, "the opening fit cannot overwrite the saved view on the next frame")
	assert_true(not map.can_revisit_chart_view() and not map.can_revisit_chart_view(true))
	map.free()


## A harbour-scale chart: two of the player's ships a mile and a quarter apart in a nine-mile sound.
const HARBOUR := {"id": "harbour_pane_test", "name": "Harbour watch", "player_faction": "BLUE", "seed": 3,
	"map": {"center_nm": [0, 0], "extent_nm": 9, "focus_center_nm": [0.18, 0], "focus_extent_nm": 5.5},
	"units": [
		{"platform": "usns_ah_mercy", "callsign": "Mercy", "faction": "BLUE", "position_nm": [-2.45, -0.17], "air_wing": []},
		{"platform": "usn_lpd_san_antonio", "callsign": "San Antonio", "faction": "BLUE", "position_nm": [-2.45, -1.4], "air_wing": []}],
	"objectives": {"victory": [{"id": "watch", "type": "time_elapsed", "seconds": 600, "text": "Keep the watch"}], "loss": []}}


func test_regional_pane_keeps_harbour_units_separately_clickable_after_a_large_chart() -> void:
	var path := "user://harbour-pane-test-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(HARBOUR))
	file.close()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path))
	SimClock.set_paused(true)
	var chart := TacticalMap.new()
	chart.simulation = sim
	chart.player_faction = sim.player_faction
	chart.unit_manager = sim.unit_manager
	chart.track_manager = sim.track_manager
	chart.size = Vector2(1280, 470)
	var regional := RegionalMap.new()
	regional.map = chart
	regional.size = Vector2(220, 220)
	# Leave the same pane and simulation in place, just as when returning to the desk.
	sim.map_extent_nm = 400.0
	chart.fit_to(Vector2.ZERO, 180.0)
	regional._process(0.0)
	assert_near(regional._extent_nm(), RegionalMap.THEATRE_MARGIN * 400.0)
	assert_true(sim.load_scenario(path))
	DirAccess.remove_absolute(path)
	chart.fit_to(Vector2(0.18, 0.0), 5.5)
	regional._process(0.0)
	assert_true(Rect2(Vector2.ZERO, regional.size).encloses(regional.view_rect()))
	var mercy: Unit = sim.unit_manager.units[0]
	var lpd: Unit = sim.unit_manager.units[1]
	assert_true(mercy.callsign == "Mercy" and lpd.callsign == "San Antonio")
	var a := regional.world_to_regional(mercy.position)
	var b := regional.world_to_regional(lpd.position)
	assert_true(a.distance_to(b) > 2.0 * RegionalMap.PICK_RADIUS, "the two closest friendly dots must not share a click")
	assert_eq(regional._nearest_dot(a), mercy.position)
	assert_eq(regional._nearest_dot(b), lpd.position)
	regional.free()
	chart.free()
	sim.free()


func test_regional_view_rectangle_follows_the_chart() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	var view := regional.view_rect()
	assert_near(view.get_center().x, 144.0, 0.01, "the rectangle is centred on the chart's centre")
	assert_near(view.size.x, 1000.0 / 4.0 * 288.0 / regional.wanted_extent_nm(), 0.01, "and as wide as the chart's view")
	assert_near(regional.wanted_extent_nm(), 200.0 * RegionalMap.THEATRE_MARGIN, 0.01, "the pane shows the theatre with a margin")
	map.ppn = 8.0
	assert_near(regional.view_rect().size.x, view.size.x * 0.5, 0.01, "zooming the chart shrinks it")
	_free(f)


func test_regional_click_recentres_drag_pans_and_wheel_zooms_the_chart() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	map.ppn = 8.0
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(12, 12)  # well outside the rectangle, which sits round the centre
	assert_true(not regional.view_rect().has_point(click.position))
	var expected := regional.regional_to_world(click.position)
	regional._gui_input(click)
	click.pressed = false
	regional._gui_input(click)
	assert_near(map.center_nm.x, expected.x, 0.01, "a click outside the rectangle recentres the chart there")
	assert_near(map.center_nm.y, expected.y, 0.01)
	var scale := regional.size.x / regional.wanted_extent_nm()  # pane px per nm, now the chart has moved
	click.position = regional.view_rect().get_center()
	click.pressed = true
	regional._gui_input(click)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(14.4, 0.0)
	drag.position = click.position + drag.relative
	regional._gui_input(drag)
	assert_near(map.center_nm.x, expected.x + 14.4 / scale, 0.01, "dragging pans the chart by the pane's scale")
	click.pressed = false
	click.position = drag.position
	regional._gui_input(click)
	drag.position += drag.relative
	regional._gui_input(drag)
	assert_near(map.center_nm.x, expected.x + 14.4 / scale, 0.01, "a released drag no longer pans")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	regional._gui_input(wheel)
	assert_near(map.ppn, 8.0 * TacticalMap.ZOOM_STEP, 0.001, "the wheel zooms the chart")
	_free(f)


func test_regional_dot_click_centres_report_without_changing_hook_and_drag_does_not_snap() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	var held := TrackManager.new()
	map.track_manager = held
	var own := _unit()
	map.unit_manager.add_unit(own)
	map.select_units([own])
	var track := Track.new()
	track.position = Vector2(21, -10)
	track.truth = _unit("RED", Vector2(120, 70))
	held._tracks["BLUE"] = [track]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = regional.world_to_regional(track.position) + Vector2(2, 0)
	assert_true(regional.view_rect().has_point(press.position))
	regional._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.relative = Vector2(1, 0)
	move.position = press.position + move.relative
	regional._gui_input(move)
	assert_eq(map.center_nm, Vector2.ZERO, "a small pointer wobble does not pan")
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = move.position
	regional._gui_input(release)
	assert_eq(map.center_nm, track.position, "even inside the viewport, the dot snaps to the report")
	assert_eq(map.selected, [own])
	assert_eq(map.selected_track, null)
	assert_true(own.waypoints.is_empty(), "regional navigation does not move a ship")

	map.center_nm = Vector2.ZERO
	regional._gui_input(press)
	move.relative = Vector2(8, 0)
	move.position = press.position + move.relative
	regional._gui_input(move)
	release.position = move.position
	regional._gui_input(release)
	assert_eq(map.center_nm, Vector2(10, 0), "a drag starting on the same dot pans by its displacement")
	held.free()
	_free(f)


func test_regional_dots_match_reported_own_positions_and_filtered_position_fixes() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	var boat := _unit("BLUE", Vector2(12, 10))
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.depth_m = 120.0
	map.unit_manager.add_unit(boat)
	map.unit_manager.configure_submarine_comms("BLUE", true)
	var reported := boat.position
	boat.position = Vector2(-35, 20)
	assert_eq(regional._nearest_dot(regional.world_to_regional(reported)), reported)
	assert_eq(regional._nearest_dot(regional.world_to_regional(boat.position)), Vector2.INF)
	var held := TrackManager.new()
	map.track_manager = held
	var track := Track.new()
	track.position = Vector2(25, -25)
	track.bearing_only = true
	held._tracks["BLUE"] = [track]
	var at := regional.world_to_regional(track.position)
	assert_eq(regional._nearest_dot(at), Vector2.INF, "a bearing alone gives no regional dot")
	track.tma_quality = 0.8
	assert_eq(regional._nearest_dot(at), track.position, "an estimated position fix is available")
	map.toggle_layer("unknowns")
	assert_eq(regional._nearest_dot(at), Vector2.INF, "filtered dots cannot be picked")
	held.free()
	_free(f)


func test_regional_hover_marks_only_current_visible_reports_and_mouse_exit_clears_it() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f.map
	var pane: RegionalMap = f.regional
	var ship := _unit("BLUE", Vector2(32, 14), "A very long platform name on the regional display")
	map.unit_manager.add_unit(ship)
	var held := TrackManager.new()
	map.track_manager = held
	var report := Track.new()
	report.id = "T0036"
	report.position = Vector2(-32, 15)
	held._tracks["BLUE"] = [report]
	(Engine.get_main_loop() as SceneTree).root.add_child(pane)
	var motion := InputEventMouseMotion.new()
	motion.position = pane.world_to_regional(ship.position)
	pane._gui_input(motion)
	pane._process(0.0)
	assert_eq(pane._marked, motion.position)
	assert_true(pane._caption.visible and pane._caption.text.contains(ship.callsign))
	assert_true(Rect2(Vector2.ZERO, pane.size).encloses(pane._caption.get_rect()))
	assert_true(not pane._caption.get_rect().has_point(motion.position))
	assert_eq(pane._caption.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	motion.position = pane.world_to_regional(report.position)
	pane._gui_input(motion)
	pane._process(0.0)
	assert_eq(pane._marked, motion.position)
	assert_eq(pane._caption.text, "TRACK  " + map.track_number_text(report))
	for state in ["hidden", "bearing", "lost"]:
		map.show_unknowns = state != "hidden"
		report.bearing_only = state == "bearing"
		report.status = Track.Status.LOST if state == "lost" else Track.Status.ACTIVE
		pane._process(0.0)
		assert_true(not pane._caption.visible and not pane._marked.is_finite(), state)
		assert_eq(pane._nearest_dot(motion.position), Vector2.INF)
	report.status = Track.Status.ACTIVE
	pane._process(0.0)
	assert_true(pane._caption.visible)
	pane.mouse_exited.emit()
	assert_true(not pane._caption.visible and not pane._marked.is_finite())
	assert_true(map.selected.is_empty() and map.selected_track == null)
	held.free()
	_free(f)


func test_regional_pane_reacts_between_steps_to_orders_hooks_filters_and_new_units() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f.map
	var pane: RegionalMap = f.regional
	var ship := _unit("BLUE", Vector2(14, -7))
	map.unit_manager.add_unit(ship)
	var held := TrackManager.new()
	map.track_manager = held
	(Engine.get_main_loop() as SceneTree).root.add_child(pane)
	var frame := 1.0 / 120.0
	assert_eq(pane._coverage.size(), 1)
	var report := Track.new()
	report.position = Vector2(-32, 15)
	held._tracks["BLUE"] = [report]
	map.select_units([ship])
	pane._process(frame)
	assert_eq(pane._hooked, PackedByteArray([0, 1]))
	assert_eq(pane._points[0], pane.world_to_regional(report.position))
	report.bearing_only = true
	pane._process(frame)
	assert_eq(pane._hooked, PackedByteArray([1]), "a line of bearing cannot leave a position fix")
	report.bearing_only = false
	map.select_track(report)
	pane._process(frame)
	assert_eq(pane._hooked, PackedByteArray([1, 1]), "a track and the ship can be selected together")
	map.toggle_layer("unknowns")
	pane._process(frame)
	assert_eq(pane._points.size(), 1)
	assert_true(map.unit_manager.issue_order(ship, Order.silence_radar()))
	pane._process(frame)
	assert_true(pane._coverage.is_empty(), "a paused order takes effect at once")
	assert_true(map.unit_manager.issue_order(ship, Order.activate_radar()))
	pane._process(frame)
	assert_eq(pane._coverage.size(), 1)
	var boat := _unit("BLUE", Vector2(12, 10))
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.depth_m = 120.0
	map.unit_manager.add_unit(boat)
	pane._process(frame)
	assert_eq(pane._held, PackedByteArray([1, 1]))
	var last_fix := boat.position
	map.unit_manager.configure_submarine_comms("BLUE", true)
	boat.position = Vector2(-40, 24)
	pane._process(frame)
	assert_eq(pane._held, PackedByteArray([1, 0]))
	assert_eq(pane._points[1], pane.world_to_regional(last_fix))
	pane.size += Vector2(70, 40)
	pane._process(frame)
	assert_eq(pane._points[1], pane.world_to_regional(last_fix), "resize still projects the last report")
	map.unit_manager.configure_submarine_comms("BLUE", false)
	pane._process(frame)
	assert_eq(pane._points[1], pane.world_to_regional(boat.position))
	assert_eq(pane._held, PackedByteArray([1, 1]))
	held.free()
	_free(f)


func test_regional_pane_samples_a_new_step_manager_and_side_without_waiting() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f.map
	var pane: RegionalMap = f.regional
	var ship := _unit("BLUE", Vector2(3, 2))
	map.unit_manager.add_unit(ship)
	var frame := 1.0 / 120.0
	var now := SimClock.sim_time
	pane._process(frame)
	ship.position += Vector2(20, 10)
	SimClock.sim_time += 0.25
	pane._process(frame)
	assert_eq(pane._points, PackedVector2Array([pane.world_to_regional(ship.position)]))
	var replacement := UnitManager.new()
	var change := _unit("BLUE", Vector2(-8, 44))
	replacement.add_unit(change)
	map.unit_manager = replacement
	pane._process(frame)
	assert_eq(pane._points, PackedVector2Array([pane.world_to_regional(change.position)]))
	assert_true(not f.manager.unit_added.is_connected(pane._invalidate_fleet))
	map.player_faction = "RED"
	pane._process(frame)
	assert_true(pane._points.is_empty(), "no old friendly markers after switching sides")
	map.player_faction = "BLUE"
	pane._process(frame)
	change.alive = false
	pane._process(TacticalMap.IDLE_REFRESH_S)
	assert_true(pane._points.is_empty(), "idle refresh picks up a paused edit")
	SimClock.sim_time = now
	replacement.free()
	_free(f)


func test_chart_resamples_a_trail_on_clock_rewind_and_forgets_wrecks_when_reset() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f.map
	var ship := _unit()
	map.unit_manager.add_unit(ship)
	var now := SimClock.sim_time
	SimClock.sim_time = 100.0
	map._record_trails()
	map._record_wrecks()
	assert_eq(map._trails[ship], PackedVector2Array([Vector2.ZERO]))
	SimClock.sim_time = 0.0
	ship.position = Vector2(-10, 8)
	map._record_trails()
	assert_eq(map._trails[ship], PackedVector2Array([ship.position]), "first fix after rewind starts a clean trail")
	ship.alive = false
	map._record_wrecks()
	assert_true(map._wrecks.has(ship))
	map.reset_presentation()
	assert_true(map._trails.is_empty() and map._wrecks.is_empty())
	assert_true(map._wreck_sample_time < 0.0)
	SimClock.sim_time = now
	_free(f)


func test_regional_radar_coverage_is_own_radiating_radars_only() -> void:
	var f := _regional_fixture()
	var manager: UnitManager = f["manager"]
	var regional: RegionalMap = f["regional"]
	var own := _unit("BLUE", Vector2(10, 5))
	var quiet := _unit("BLUE", Vector2(-20, 0))
	quiet.radar_on = false
	var hostile := _unit("RED", Vector2(40, 40))
	for u in [own, quiet, hostile]:
		manager.add_unit(u)
	var discs := regional.radar_coverage()
	assert_eq(discs.size(), 1, "one own radar on the air; a silent ship and every hostile are left out")
	assert_eq(Vector2(discs[0].x, discs[0].y), own.position)
	assert_near(discs[0].z, Detection.nominal_radar_ring_nm(own), 0.001, "the disc is the radar's horizon")
	assert_true(not regional.toggle_radar_coverage(), "the coverage layer starts on and turns off")
	_free(f)


func test_regional_pane_refreshes_on_reveal_and_paused_display_changes() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f.map
	var regional: RegionalMap = f.regional
	var ship := _unit("BLUE", Vector2(14, -7))
	(f.manager as UnitManager).add_unit(ship)
	var strip := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(strip)
	strip.add_child(regional)
	assert_eq(regional._coverage, regional.radar_coverage())
	assert_eq(regional._points, PackedVector2Array([regional.world_to_regional(ship.position)]))
	assert_true(not regional._floor.is_processing() and not regional._land.is_processing(), "the overview drives its backgrounds")
	regional.toggle_radar_coverage()
	regional._process(0.0)
	assert_true(regional._coverage.is_empty(), "turning off coverage immediately clears the raster")
	regional.toggle_radar_coverage()
	map.select_units([ship])
	map.show_terrain = false
	ship.radar_on = false
	regional._process(0.0)
	assert_eq(regional._hooked, PackedByteArray([1]), "selection refreshes without advancing the clock")
	assert_true(regional._coverage.is_empty(), "a silent unit clears the overlay")
	assert_eq(regional._tint.get_shader_parameter("coverage_count"), 0)
	assert_true(not regional._floor.relief_on and not regional._land.relief_on)
	strip.hide()
	assert_true(not regional.is_processing(), "full-screen 3D suspends overview work")
	ship.position += Vector2(20, 10)
	ship.radar_on = true
	map.center_on(ship.position)
	strip.show()
	assert_true(regional.is_processing())
	assert_eq(regional._points, PackedVector2Array([regional.world_to_regional(ship.position)]), "the first visible frame uses the current plot")
	assert_eq(regional._coverage, regional.radar_coverage(), "coverage also catches up on reveal")
	assert_eq(regional._tint.get_shader_parameter("coverage_count"), 1)
	var discs: PackedVector3Array = regional._tint.get_shader_parameter("coverage")
	var at := regional.world_to_regional(ship.position)
	assert_eq(Vector2(discs[0].x, discs[0].y), at)
	assert_true(discs[0].z > 0.0)
	assert_eq(regional._view_box.position, regional.view_rect().position.round(), "the rectangle catches up to chart navigation on whole pixels")
	_free(f)
	strip.free()


# --- Coastline --------------------------------------------------------------------------

func test_coastline_skips_the_charted_box_clip_edges() -> void:
	var box := Rect2(0, 0, 100, 100)
	# An island in open water: one closed ring.
	var island := PackedVector2Array([Vector2(10, 10), Vector2(20, 10), Vector2(20, 20), Vector2(10, 20)])
	var runs := TacticalMap.coast_runs(island, box)
	assert_eq(runs.size(), 1)
	assert_eq(runs[0].size(), 5, "closed back to its first point")
	# A mainland clipped at the box's west and north edges: the two clip edges are not coast.
	var mainland := PackedVector2Array([Vector2(0, 60), Vector2(30, 70), Vector2(40, 100), Vector2(0, 100)])
	runs = TacticalMap.coast_runs(mainland, box)
	assert_eq(runs.size(), 1, "one run of real coast")
	assert_eq(runs[0], PackedVector2Array([Vector2(0, 60), Vector2(30, 70), Vector2(40, 100)]), "from the west edge to the north edge")
	# A land strip clipped at two opposite edges leaves two separate coasts.
	var strip := PackedVector2Array([Vector2(0, 40), Vector2(100, 45), Vector2(100, 55), Vector2(0, 50)])
	runs = TacticalMap.coast_runs(strip, box)
	assert_eq(runs.size(), 2, "the north and south shores")
	assert_eq(TacticalMap.coast_runs(mainland, Rect2()).size(), 1, "no charted box: the whole ring is coast")
	# Clipped a little inside the stated box and simplified: still a clip edge, within the margin.
	var inset := PackedVector2Array([Vector2(0.15, 60), Vector2(30, 70), Vector2(40, 98.5), Vector2(0, 98.5)])
	runs = TacticalMap.coast_runs(inset, box)
	assert_eq(runs.size(), 1, "near-edge clip segments are left out too")
	assert_eq(runs[0].size(), 3)


# --- Symbology --------------------------------------------------------------------------

func test_identity_colours_are_the_classic_displays() -> void:
	assert_eq(TacticalMap.COL_FRIENDLY, Color8(64, 200, 255), "ownside light cyan-blue")
	assert_eq(TacticalMap.COL_ALLIED, Color8(255, 150, 40), "allied orange")
	assert_eq(TacticalMap.COL_HOSTILE, Color8(235, 30, 30), "hostile red")
	assert_eq(TacticalMap.COL_UNKNOWN, Color8(245, 235, 30), "unknown yellow")
	assert_eq(TacticalMap.COL_NEUTRAL, Color8(40, 220, 60), "neutral green")
	var map := TacticalMap.new()
	var t := Track.new()
	for pair in [["HOSTILE", TacticalMap.COL_HOSTILE], ["NEUTRAL", TacticalMap.COL_NEUTRAL], ["ALLIED", TacticalMap.COL_ALLIED], ["UNKNOWN", TacticalMap.COL_UNKNOWN]]:
		t.identity = pair[0]
		assert_eq(map.track_color(t), pair[1], "%s track colour" % pair[0])
	map.free()


func test_own_frames_share_one_surface_and_keep_their_domain_shape() -> void:
	for domain in ["surface", "air", "subsurface"]:
		var mesh := MapSymbols._own_frame(domain)
		assert_true(is_same(mesh, MapSymbols._own_frame(domain)))
		assert_eq(mesh.get_surface_count(), 1)
		var bounds := mesh.get_aabb()
		assert_true(bounds.size.x > 18.0 and bounds.size.x < 21.0)
		if domain == "surface":
			assert_true(is_equal_approx(bounds.size.x, bounds.size.y))
		elif domain == "air":
			assert_true(bounds.position.y < -6.0 and bounds.end.y < 5.5)
		else:
			assert_true(bounds.position.y > -5.5 and bounds.end.y > 6.0)


func test_ntds_frames_carry_identity_and_domain_in_a_16_px_box() -> void:
	assert_eq(MapSymbols.frame_for_identity("HOSTILE"), MapSymbols.Frame.HOSTILE)
	assert_eq(MapSymbols.frame_for_identity("NEUTRAL"), MapSymbols.Frame.NEUTRAL)
	assert_eq(MapSymbols.frame_for_identity("ALLIED"), MapSymbols.Frame.ALLIED)
	assert_eq(MapSymbols.frame_for_identity("UNKNOWN"), MapSymbols.Frame.UNKNOWN)
	assert_eq(MapSymbols.frame_for_identity(""), MapSymbols.Frame.UNKNOWN, "no identity yet is unknown")
	for frame in MapSymbols.Frame.values():
		for domain in ["air", "surface", "subsurface", ""]:
			for p: Vector2 in MapSymbols.frame_stroke(frame, domain):
				assert_true(absf(p.x) <= MapSymbols.RADIUS + 0.5 and absf(p.y) <= MapSymbols.RADIUS + 0.5, "frame %d %s stays in the 16 px box" % [frame, domain])
	var surface := MapSymbols.frame_stroke(MapSymbols.Frame.FRIENDLY, "surface")
	assert_eq(surface[0], surface[surface.size() - 1], "a surface frame is closed")
	var air := MapSymbols.frame_stroke(MapSymbols.Frame.FRIENDLY, "air")
	assert_true(air[0] != air[air.size() - 1], "an air frame is open at the bottom")
	assert_true(_top(air) < -3.0 and _bottom(air) <= 3.6, "the friendly air arc is the upper semicircle")
	var sub := MapSymbols.frame_stroke(MapSymbols.Frame.FRIENDLY, "subsurface")
	assert_true(_bottom(sub) > 3.0 and _top(sub) >= -3.6, "the friendly subsurface arc is the lower one")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.HOSTILE, "surface").size(), 5, "hostile surface is a closed diamond")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.HOSTILE, "air")[1], Vector2(0.0, -6.0), "hostile air is a chevron pointing up")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.HOSTILE, "subsurface")[1], Vector2(0.0, 6.0), "hostile subsurface points down")
	var square := MapSymbols.frame_stroke(MapSymbols.Frame.UNKNOWN, "surface")
	assert_eq(square.size(), 5, "unknown surface is a closed square")
	assert_true(is_equal_approx(absf(square[0].x), absf(square[0].y)), "with square corners")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.UNKNOWN, "air").size(), 4, "unknown air is an open upper half-square")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.NEUTRAL, "surface"), surface, "neutral shares the friendly frames")
	assert_eq(MapSymbols.frame_stroke(MapSymbols.Frame.ALLIED, "air"), air, "and so does allied")
	assert_true(MapSymbols.is_rotary("ASW helicopter") and MapSymbols.is_rotary("shipboard rotary-wing drone"), "rotorcraft get the helicopter bar")
	assert_true(not MapSymbols.is_rotary("fighter"))


func _top(pts: PackedVector2Array) -> float:
	var y := INF
	for p in pts:
		y = minf(y, p.y)
	return y


func _bottom(pts: PackedVector2Array) -> float:
	var y := -INF
	for p in pts:
		y = maxf(y, p.y)
	return y


func test_track_numbers_are_four_digits_and_own_numbers_follow_the_roster() -> void:
	assert_eq(MapSymbols.track_number("T1001"), "1001", "a contact's number comes from its track id")
	assert_eq(MapSymbols.track_number("T7"), "0007", "zero-padded")
	assert_eq(MapSymbols.track_number("T12345"), "2345", "the last four digits")
	assert_eq(MapSymbols.track_number("TX"), "", "no digits, no number")
	assert_eq(MapSymbols.own_track_number(1), "0001")
	assert_eq(MapSymbols.own_track_number(0), "", "an unnumbered unit prints nothing")
	var manager := UnitManager.new()
	var first := _unit("BLUE", Vector2.ZERO, "First")
	var hostile := _unit("RED", Vector2.ZERO, "Hostile")
	var second := _unit("BLUE", Vector2.ZERO, "Second")
	for u in [first, hostile, second]:
		manager.add_unit(u)
	var map := TacticalMap.new()
	map.unit_manager = manager
	assert_eq(map.own_track_number(second), 2, "roster order, own units only")
	assert_eq(map.track_number_text(first), "0001")
	first.alive = false
	var third := _unit("BLUE", Vector2.ZERO, "Third")
	manager.add_unit(third)
	assert_eq(map.own_track_number(third), 3, "a unit added later takes the next number")
	assert_eq(map.track_number_text(second), "0002", "a loss renumbers nobody")
	var t := Track.new()
	t.id = "T1042"
	assert_eq(map.track_number_text(t), "1042")
	map.reset_presentation()
	assert_eq(map.own_track_number(third), 3, "a restart numbers the roster afresh, in order")
	map.free()
	manager.free()


func test_velocity_leader_is_six_minutes_of_travel_clamped_to_6_48_px() -> void:
	assert_eq(MapSymbols.leader_px(0.2, 10.0), 0.0, "a stopped platform has no leader")
	assert_near(MapSymbols.leader_px(20.0, 10.0), 20.0, 0.001, "20 kts covers 2 nm in 6 minutes: 20 px at 10 px/nm")
	assert_near(MapSymbols.leader_px(20.0, 1.0), MapSymbols.LEADER_MIN_PX, 0.001, "never shorter than 6 px")
	assert_near(MapSymbols.leader_px(480.0, 10.0), MapSymbols.LEADER_MAX_PX, 0.001, "never longer than 48 px")
	assert_true(MapSymbols.leader_px(30.0, 10.0) > MapSymbols.leader_px(15.0, 10.0), "faster is longer")


func test_graphic_symbols_only_for_a_contact_whose_class_is_known() -> void:
	var map := TacticalMap.new()
	var spec := DataDB.platform("usn_ddg_burke_iii")
	var t := Track.new()
	t.id = "T1001"
	t.classification = Track.Classification.CLASS_KNOWN
	t.known_class = spec.short_name
	t.known_category = spec.category
	assert_eq(map._track_platform(t), "", "NTDS mode draws frames")
	map.set_symbol_mode(TacticalMap.SymbolMode.MEDIUM)
	var id := map._track_platform(t)
	assert_true(id != "" and PlatformArt.plan(id) != null, "a known class finds its plan view")
	assert_eq(DataDB.platform(id).short_name, spec.short_name, "of the reported class")
	t.classification = Track.Classification.SURFACE
	assert_eq(map._track_platform(t), "", "an unclassified contact stays NTDS")
	assert_eq(MapSymbols.platform_for_class("", ""), "", "no class, no art")
	var tex := MapSymbols.graphic_texture(spec.id, 40.0)
	assert_true(tex != null, "the plan view is prepared for the symbol size")
	assert_eq(tex.get_width(), int(roundf(40.0 * PlatformArt.PLAN_MARGIN * 2.0)), "at twice the drawn length, for mipmapped drawing")
	assert_eq(MapSymbols.graphic_texture(spec.id, 40.0), tex, "and cached")
	assert_eq(MapSymbols.graphic_texture("no_such_platform", 40.0), null)
	map.free()


func _resident_plans() -> int:
	var n := 0
	for spec: PlatformSpec in DataDB.all_platforms():
		if ResourceLoader.has_cached(PlatformArt.plan_path(spec.id)):
			n += 1
	return n


func test_graphic_symbols_load_only_the_plan_art_they_draw_and_keep_none_of_it() -> void:
	# Regression: the class lookup loaded every platform's plan view (139 textures, ~185 MB, most of
	# a second) on the first graphic-mode frame, only to learn which platforms had one.
	MapSymbols._class_platforms.clear()
	var loaded := PlatformArt.plans_loaded
	var spec := DataDB.platform("usn_fighter_f35c")
	var id := MapSymbols.platform_for_class(spec.short_name, spec.category)
	assert_true(id != "" and DataDB.platform(id).short_name == spec.short_name, "the reported class still finds its plan view")
	assert_eq(PlatformArt.plans_loaded - loaded, 0, "without loading any plan art")
	assert_eq(_resident_plans(), 0, "none is resident")
	MapSymbols._graphics.erase(MapSymbols._graphic_key(id, 28.0))
	assert_true(MapSymbols.graphic_texture(id, 28.0) != null, "the symbol drawn is made")
	assert_eq(PlatformArt.plans_loaded - loaded, 1, "from its own plan view alone")
	assert_eq(_resident_plans(), 0, "which is let go once the symbol is made: only the small symbol stays")


func test_graphic_symbols_are_made_within_a_per_frame_budget() -> void:
	# Switching a busy plot to a graphic mode spreads the new symbols over frames; a frame that has
	# spent its budget draws the rest as NTDS frames.
	var id := "usn_ddg_burke_iii"
	var key := MapSymbols._graphic_key(id, 28.0)
	MapSymbols._graphics.erase(key)
	MapSymbols._prep_frame = Engine.get_process_frames()
	MapSymbols._prep_usec = MapSymbols.GRAPHIC_PREP_BUDGET_USEC
	assert_eq(MapSymbols.graphic_texture_in_budget(id, 28.0), null, "a frame that has spent its budget makes no more symbols")
	assert_eq(MapSymbols.deferred_graphics_frame, Engine.get_process_frames(), "the chart can retry deferred symbols on the next display frame")
	assert_true(not MapSymbols._graphics.has(key), "and loads nothing")
	MapSymbols._prep_frame = -1  # the next frame
	var tex := MapSymbols.graphic_texture_in_budget(id, 28.0)
	assert_true(tex != null, "the next frame makes it")
	MapSymbols._prep_usec = MapSymbols.GRAPHIC_PREP_BUDGET_USEC * 10
	assert_eq(MapSymbols.graphic_texture_in_budget(id, 28.0), tex, "a symbol already made draws whatever the budget")
	MapSymbols._prep_frame = -1
	MapSymbols._prep_usec = 0


func test_graphic_symbol_cache_is_capped() -> void:
	for i in MapSymbols.GRAPHIC_CACHE_MAX + 16:
		MapSymbols.graphic_texture("no_such_platform", 1000.0 + i)
	assert_true(MapSymbols._graphics.size() <= MapSymbols.GRAPHIC_CACHE_MAX, "the prepared symbols never outgrow the cap: %d" % MapSymbols._graphics.size())
	MapSymbols._graphics.clear()


func test_quick_range_circle_arms_on_the_hook_fixes_and_clears() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(800, 600)
	map.ppn = 4.0
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.OFF, "nothing hooked: no circle")
	var ship := _unit("BLUE", Vector2(10, 0))
	map.select_units([ship])
	map._mouse = map.world_to_screen(Vector2(20, 0))
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.ARMED, "first B arms it")
	assert_near(map.range_circle_nm(), 10.0, 0.001, "through the cursor")
	map._mouse = map.world_to_screen(Vector2(10, 25))
	assert_near(map.range_circle_nm(), 25.0, 0.001, "and follows it while armed")
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.FIXED, "second B fixes it")
	map._mouse = map.world_to_screen(Vector2(0, 0))
	assert_near(map.range_circle_nm(), 25.0, 0.001, "a fixed circle ignores the cursor")
	ship.position = Vector2(30, 0)
	assert_eq(map._range_centre(), Vector2(30, 0), "and stays centred on its unit")
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.OFF, "third B clears it")
	assert_near(map.range_circle_nm(), 0.0)
	assert_eq(ChartReadout.format_range_nmi(7.44), "7.4 nmi")
	assert_eq(ChartReadout.format_range_nmi(23.4), "23 nmi")
	map.free()


func test_identity_filters_hide_contacts_from_the_plot_only() -> void:
	var manager := TrackManager.new()
	var ship := _unit()
	var hostile := Track.new()
	hostile.id = "T1001"
	hostile.identity = "HOSTILE"
	hostile.owner_faction = "BLUE"
	var unknown := Track.new()
	unknown.id = "T1002"
	unknown.owner_faction = "BLUE"
	manager._tracks["BLUE"] = [hostile, unknown]
	var map := TacticalMap.new()
	map.track_manager = manager
	map.selected = [ship]
	assert_eq(map._plotted_tracks().size(), 2)
	map.toggle_layer("unknowns")
	assert_eq(map._plotted_tracks(), [hostile], "the unknown is filtered off the plot")
	assert_eq(map.priority_tracks().size(), 2, "but the track file behind N still holds it")
	map.free()
	manager.free()


func test_lost_own_platforms_stay_on_the_plot_in_grey_and_hostile_losses_do_not() -> void:
	var manager := UnitManager.new()
	var own := _unit("BLUE", Vector2(5, 5))
	var hostile := _unit("RED", Vector2(9, 9))
	manager.add_unit(own)
	manager.add_unit(hostile)
	var map := TacticalMap.new()
	map.unit_manager = manager
	map._record_wrecks()
	own.alive = false
	hostile.alive = false
	map._record_wrecks()
	assert_true(map._wrecks.has(own), "an own loss is remembered where it went down")
	assert_eq(map._wrecks[own]["pos"], Vector2(5, 5))
	assert_true(not map._wrecks.has(hostile), "an opposing loss is never shown from truth")
	map.reset_presentation()
	assert_true(map._wrecks.is_empty(), "a restart clears the wrecks")
	map.free()
	manager.free()


func test_regional_pane_always_contains_the_chart_view() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	var pane := Rect2(Vector2.ZERO, regional.size).grow(0.5)
	for ppn in [8.0, 2.0, 0.6]:
		map.ppn = ppn
		for centre in [Vector2.ZERO, Vector2(150, -90)]:
			map.center_nm = centre
			regional._extent = 0.0  # settle at once rather than easing
			assert_true(pane.encloses(regional.view_rect()), "the chart's view fits the regional pane at %.1f px/nm off %s" % [ppn, centre])
	_free(f)



func test_the_chart_counts_land_in_the_clip_margin_as_the_land_it_draws() -> void:
	var f := _regional_fixture()
	var floor := ChartFloor.new()
	floor._charted = Rect2(0, 0, 100, 60)
	assert_eq(floor.owned_rect(), Rect2(2, 2, 96, 56), "the polygons own the box less the clip margin")
	floor._charted = Rect2(0, 0, 3, 3)
	assert_eq(floor.owned_rect(), Rect2(), "a box too small for the margin owns nothing")
	floor.free()
	_free(f)


func test_only_a_stated_charted_box_has_clip_edges() -> void:
	var sim := Simulation.new()
	var saved := Terrain.landmasses.duplicate()
	var island := Landmass.new()
	island.points = PackedVector2Array([Vector2(0, 0), Vector2(10, 1), Vector2(20, 0), Vector2(21, 10), Vector2(20, 20), Vector2(10, 19), Vector2(0, 20), Vector2(1, 10)])
	Terrain.set_landmasses([island])
	sim.scenario = {"map": {"center_nm": [10, 10], "extent_nm": 60}}
	assert_eq(ChartFloor.stated_charted_box(sim), Rect2(), "an editor scenario states no box")
	assert_eq(ChartFloor.charted_box(sim), Terrain.bounds, "so its polygons own the coast wherever they reach")
	var runs := TacticalMap.coast_runs(island.points, ChartFloor.stated_charted_box(sim))
	var segments := 0
	for run: PackedVector2Array in runs:
		segments += run.size() - 1
	assert_eq(segments, island.points.size(), "and every stretch of its real coast is stroked")
	sim.scenario = {"map": {"charted_nm": [-5, -5, 25, 25]}}
	assert_eq(ChartFloor.stated_charted_box(sim), Rect2(-5, -5, 30, 30))
	Terrain.set_landmasses(saved)
	sim.free()


func test_cancelling_a_drag_releases_the_chart_and_the_regional_map() -> void:
	var f := _regional_fixture()
	var map: TacticalMap = f["map"]
	var regional: RegionalMap = f["regional"]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = Vector2(500, 300)
	map._begin_drag(TacticalMap.DragMode.PAN, press)
	map.cancel_drag()
	assert_eq(map._drag_mode, TacticalMap.DragMode.NONE, "moving the chart mid-drag must not leave it latched")
	regional._dragging = true
	regional.cancel_drag()
	assert_true(not regional._dragging)
	_free(f)


func test_long_dashed_legs_are_bounded_to_the_chart_without_shifting_dashes() -> void:
	var chart := Rect2(0, 0, 400, 200)
	var start := Vector2(-65431, 75)
	var end := Vector2(67567, 75)
	var clipped := TacticalMap.visible_dash_segment(start, end, chart, 5)
	assert_eq(clipped.size(), 2)
	assert_true(clipped[0].x <= 0 and clipped[0].x > -10)
	assert_true(clipped[1].x >= 400 and clipped[1].x < 410)
	assert_near(fmod(start.distance_to(clipped[0]), 10.0), 0.0, 0.001)
	assert_near(fmod(end.distance_to(clipped[1]), 10.0), 0.0, 0.001)
	assert_eq(TacticalMap.visible_dash_segment(end, start, chart, 5), PackedVector2Array([clipped[1], clipped[0]]))
	assert_true(TacticalMap.visible_dash_segment(Vector2(-1000, -2), Vector2(9000, -2), chart, 5).is_empty())
	assert_true(TacticalMap.visible_dash_segment(Vector2(-200, 5), Vector2(1, -196), chart, 5).is_empty())
	var vertical := TacticalMap.visible_dash_segment(Vector2(80, 25), Vector2(80, 9000), chart, 5)
	assert_eq(vertical[0], Vector2(80, 25))
	assert_true(vertical[1].y >= 200 and vertical[1].y < 210)
	var point := Vector2(80, 25)
	assert_eq(TacticalMap.visible_dash_segment(point, point, chart, 5), PackedVector2Array([point, point]))


# --- Track numbers and tags -------------------------------------------------------------------

func test_stale_and_reported_labels_share_only_the_held_picture() -> void:
	var manager := TrackManager.new()
	var contact := _unit("RED", Vector2(90, 20))
	var measured := Vector2(8, 4)
	manager.observe("BLUE", contact, measured, 1.0, 1.0, 10.0, 1.0, 8.0)
	var t := manager.get_tracks("BLUE")[0] as Track
	t.has_kinematics = true
	t.course_deg = 90.0
	t.speed_kn = 30.0
	manager.tick(190.0, 180.0)
	assert_true(t.position.distance_to(measured) > 1.0, "the track has coasted away from its measurement")
	assert_eq(t.last_measured_position(), measured, "the held fix stays put even when truth and the coasted symbol differ")
	assert_eq(t.solution_text(), "COASTED ESTIMATE", "a coasted position is not described as a current measured fix")
	var map := TacticalMap.new()
	t.last_seen_time = SimClock.sim_time - 180.0
	map.select_track(t)
	map._queue_track_label(t, Vector2.ZERO, 8.0, 0.22)
	var label: Dictionary = map._label_queue.back()
	assert_eq(label["number"], "1001  STALE 3m", "age is visible with the default number-only settings")
	assert_true(label["priority"] and float(label["alpha"]) >= 0.75, "the inspected label stays legible")
	var label_box := ChartLabels.slot_box(label, 0)
	assert_true(label_box.position.x > MapSymbols.BRACKET_BOX * 0.5, "the selection bracket clears the first digit")
	t.status = Track.Status.ACTIVE
	t.reported = true
	map._queue_track_label(t, Vector2.ZERO, 8.0, 1.0)
	assert_eq(map._label_queue.back()["number"], "1001  REPORT")
	assert_eq(t.last_measured_position(), Vector2.INF, "an outside report has no local measured fix")
	t.reported = false
	t.bearing_only = true
	assert_eq(t.last_measured_position(), Vector2.INF, "a bearing cannot supply a last measured range")
	map._queue_track_label(t, Vector2.ZERO, 8.0, 1.0)
	assert_eq(map._label_queue.back()["number"], "1001", "live plots return to the plain number")
	map.free()
	manager.free()


func _label(key: String, at: Vector2, priority := false, extent := MapSymbols.RADIUS, size := Vector2(30.0, 12.0)) -> Dictionary:
	return {"key": key, "at": at, "extent": extent, "size": size, "ascent": 11.0, "priority": priority}


func test_chart_captions_yield_to_symbols_even_with_numbers_off() -> void:
	var map := TacticalMap.new()
	map.size = Vector2(360, 240)
	map.show_track_numbers = false
	map.show_tags = false
	map._queue_label("u:1", Vector2(100, 100), 8.0, "0001", "Test", 1.0, true)
	map._queue_caption(Vector2(100, 100), "Landmark", 11, Color.WHITE)
	map._ring_label(Vector2(100, 128), 22.0, "Range", true)
	map._queue_caption(Vector2(100, 166), "Already occupied", 11, Color.WHITE, true)
	map._place_labels()
	assert_eq(map._labels.slot("u:1"), ChartLabels.HIDDEN, "the hook has no number or tag")
	assert_eq(map._labels.slot(0), ChartLabels.HIDDEN, "a place name would cover the hook")
	assert_eq(map._labels.slot(1), 1, "the range caption moves to the clear opposite edge")
	assert_eq(map._labels.slot(2), ChartLabels.HIDDEN, "the same spot cannot hold two captions")
	map.free()


func test_a_lone_label_prints_at_the_classic_place_below_right() -> void:
	var slots := ChartLabels.place([_label("a", Vector2(100, 100))])
	assert_eq(int(slots["a"]), 0, "lower right")
	var rect := ChartLabels.box(Vector2(100, 100), MapSymbols.RADIUS, Vector2(30, 12), 11.0, ChartLabels.OFFSETS[0])
	assert_eq(ChartLabels.baseline(rect, 11.0), Vector2(107, 117), "left edge and baseline 7 and 17 px from the centre, as the display always printed them")
	var big := ChartLabels.box(Vector2(100, 100), 28.0, Vector2(30, 12), 11.0, ChartLabels.OFFSETS[0])
	assert_true(big.position.x > rect.position.x and big.position.y > rect.position.y, "a large graphic symbol pushes its number out")


func test_two_close_symbols_do_not_print_over_each_other() -> void:
	var a := _label("a", Vector2(100, 100))
	var b := _label("b", Vector2(112, 108))
	var slots := ChartLabels.place([a, b])
	assert_true(int(slots["a"]) != ChartLabels.HIDDEN and int(slots["b"]) != ChartLabels.HIDDEN, "both are printed")
	var ra := ChartLabels.box(a["at"], a["extent"], a["size"], a["ascent"], ChartLabels.OFFSETS[int(slots["a"])])
	var rb := ChartLabels.box(b["at"], b["extent"], b["size"], b["ascent"], ChartLabels.OFFSETS[int(slots["b"])])
	assert_true(not ra.grow(ChartLabels.GAP_PX).intersects(rb), "the two labels are clear of each other")
	var box_a := Rect2(a["at"] - Vector2.ONE * MapSymbols.RADIUS, Vector2.ONE * 2.0 * MapSymbols.RADIUS)
	var box_b := Rect2(b["at"] - Vector2.ONE * MapSymbols.RADIUS, Vector2.ONE * 2.0 * MapSymbols.RADIUS)
	assert_true(not ra.intersects(box_b), "a's number does not print over b's symbol, where the classic place would put it")
	assert_true(not rb.intersects(box_a), "nor b's over a's")
	assert_eq(int(slots["b"]), 0, "b, with nothing in its way, keeps the classic place")


func test_a_crowd_drops_the_labels_it_cannot_place_and_never_the_hook() -> void:
	var labels: Array = []
	for i in 8:
		labels.append(_label("t%d" % i, Vector2(200 + 2 * i, 200 + i)))
	labels.append(_label("hooked", Vector2(206, 203), true))
	var slots := ChartLabels.place(labels)
	assert_true(int(slots["hooked"]) >= ChartLabels.OFFSETS.size(), "the crowded hook gets a connected label outside the symbols")
	for i in 8:
		assert_eq(int(slots["t%d" % i]), ChartLabels.HIDDEN, "eight symbols on one spot cannot be labelled without a smear")
	# A line of four, 14 px apart: the ones at the ends have room, the ones inside do not.
	var row: Array = []
	for i in 4:
		row.append(_label("r%d" % i, Vector2(200 + 14 * i, 300)))
	slots = ChartLabels.place(row)
	var printed := 0
	var rects: Array[Rect2] = []
	for i in 4:
		var k := int(slots["r%d" % i])
		if k == ChartLabels.HIDDEN:
			continue
		printed += 1
		var r := ChartLabels.box(row[i]["at"], row[i]["extent"], row[i]["size"], row[i]["ascent"], ChartLabels.OFFSETS[k])
		for other in rects:
			assert_true(not other.grow(ChartLabels.GAP_PX).intersects(r), "printed labels are clear of one another")
		for j in 4:
			if j != i:
				var symbol := Rect2(row[j]["at"] - Vector2.ONE * MapSymbols.RADIUS, Vector2.ONE * 2.0 * MapSymbols.RADIUS)
				assert_true(not r.intersects(symbol), "and of every other symbol")
		rects.append(r)
	assert_true(printed >= 2, "the ends of the line are labelled; %d were" % printed)


func test_group_selection_keeps_one_clear_primary_and_never_piles_selected_tags_on_it() -> void:
	var labels: Array = []
	for i in 24:
		labels.append(_label("u%d" % i, Vector2(115 + i % 5, 98 + i % 3), true))
	var slots := ChartLabels.place(labels, Rect2(0, 0, 300, 200))
	assert_true(slots.u0 >= ChartLabels.OFFSETS.size())
	for i in range(1, 24):
		assert_eq(slots[labels[i].key], ChartLabels.HIDDEN, "selecting the whole group cannot force overprinted labels")


func test_a_concave_island_does_not_label_the_water_in_its_bay() -> void:
	var island := Landmass.from_dict({"name": "U Island", "points_nm": [
		[-5, -5], [5, -5], [5, 5], [3, 5], [3, -3], [-3, -3], [-3, 5], [-5, 5]]})
	var map := TacticalMap.new()
	map.size = Vector2(600, 400)
	map.ppn = 20
	assert_true(not island.contains(island.centroid), "the mean vertex position falls in the bay")
	map._draw_land_name(island, island.bounds.grow(1))
	assert_true(map._chart_captions.is_empty(), "an offshore fallback cannot stand in for an island label")
	map.free()


func test_range_and_place_captions_share_the_number_and_symbol_reservations() -> void:
	var bounded := Rect2(0, 0, 240, 150)
	var hook := _label("hook", Vector2(232, 140), true)
	var quiet := Rect2(15, 20, 40, 14)
	var captions := [{"key": 0, "rect": Rect2(226, 134, 12, 12)}, {"key": 1, "rect": quiet}, {"key": 2, "rect": quiet}]
	var slots := ChartLabels.place([hook], bounded, captions)
	assert_true(slots.hook >= 0)
	var hooked_rect := ChartLabels.slot_box(hook, slots.hook)
	assert_true(bounded.encloses(hooked_rect), "the hooked number stays inside the chart at a corner")
	assert_eq(slots[0], ChartLabels.HIDDEN, "a range caption cannot obscure the mark")
	assert_eq(slots[1], 0, "an unobstructed name still prints")
	assert_eq(slots[2], ChartLabels.HIDDEN, "two captions cannot print on top of one another")
	captions[0].rect = hooked_rect
	slots = ChartLabels.place([hook], bounded, captions)
	assert_eq(slots[0], ChartLabels.HIDDEN, "a place name cannot obscure the hooked number")


func test_the_assignment_is_remade_a_few_times_a_second_or_when_the_count_changes() -> void:
	var labels := ChartLabels.new()
	assert_true(labels.due(0.0, 1), "never assigned yet")
	labels.assign([_label("a", Vector2(10, 10))], 0.0)
	assert_eq(labels.slot("a"), 0)
	assert_eq(labels.slot("new"), 0, "a label not assigned yet prints at the classic place")
	assert_true(not labels.due(0.1, 1), "a tenth of a second on, the same plot keeps its assignment")
	assert_true(labels.due(0.1, 2), "a new label on the plot asks for a fresh one")
	assert_true(labels.due(0.3, 1), "and so does a quarter second passing")
	labels.clear()
	assert_true(labels.due(0.3, 1))


# --- Objective areas --------------------------------------------------------------------------

func test_objective_marks_name_a_shared_area_once_by_what_matters_now() -> void:
	var reach := MissionObjective.from_dict({"id": "transit", "type": "reach_area", "center_nm": [10, -5], "radius_nm": 8, "after": ["screen"]})
	var hold := MissionObjective.from_dict({"id": "hold", "type": "hold_area", "center_nm": [10, -5], "radius_nm": 8, "seconds": 300, "after": ["transit"]})
	var deny := MissionObjective.from_dict({"type": "reach_area", "center_nm": [40, 0], "radius_nm": 5})
	var marks := TacticalMap.objective_marks([reach, hold], [deny])
	assert_eq(marks.size(), 2, "one mark per area, not one per task")
	var texts := {}
	for mark: Dictionary in marks:
		texts[str(mark["text"])] = true
	assert_true(texts.has("OBJECTIVE AREA"), "the box to reach names the shared area while the hold is still to come")
	assert_true(not texts.has("LATER HOLD AREA"), "and the later task does not print over it")
	assert_true(texts.has("DENY EXIT"))
	reach.complete = true
	hold.unlocked = true
	texts = {}
	for mark: Dictionary in TacticalMap.objective_marks([reach, hold], [deny]):
		texts[str(mark["text"])] = true
	assert_true(texts.has("HOLD STATION") and not texts.has("OBJECTIVE AREA"), "once the box is reached the hold names it")
	var hold2 := MissionObjective.from_dict({"type": "hold_area", "center_nm": [40, 0], "radius_nm": 5, "seconds": 60})
	marks = TacticalMap.objective_marks([hold2], [deny])
	assert_eq(marks.size(), 1, "a station to hold inside a box to deny is one circle")
	assert_eq(str(marks[0]["text"]), "DENY EXIT", "and the denial is what matters")


func test_passage_card_distinguishes_leg_and_total_and_wraps_the_watch() -> void:
	var map := TacticalMap.new()
	var u := _unit()
	var start := SimClock.start_unix_time
	var elapsed := SimClock.sim_time
	SimClock.start_unix_time = Time.get_unix_time_from_datetime_string("2027-01-01T23:30:00")
	SimClock.sim_time = 0.0
	u.ordered_speed_kn = 20.0
	u.waypoints.assign([Vector2(0, 20), Vector2(10, 20)])
	var lines := map._passage_lines(u, 1, u.waypoints[1], PackedVector2Array(), true, true)
	assert_true(lines[0].contains("10.0 NM") and lines[0].contains("30 min"), lines[0])
	assert_true(lines[1].contains("30.0 NM") and lines[1].contains("01:00:00Z +1d"), lines[1])
	u.ordered_speed_kn = 0.0
	var stopped := map._passage_lines(u, 1, u.waypoints[1], PackedVector2Array(), true, true)
	assert_true(stopped.size() == 1 and stopped[0].contains("STOPPED"), "a stopped route has no ETA")
	var change := map._passage_lines(u, 1, u.waypoints[1], PackedVector2Array(), true)
	assert_true(change.size() == 2 and change[1].contains("ETA"), "replotting starts a stopped ship at cruise")
	SimClock.start_unix_time = start
	SimClock.sim_time = elapsed
	map.free()


func test_preview_shows_coastal_approach_after_pointer_rests_and_keeps_w1() -> void:
	var map := TacticalMap.new()
	Terrain.load_from({"terrain": {"land": [ISLAND]}})
	var u := _unit("BLUE", Vector2(-20, 0))
	var target := Vector2(20, 0)
	var searches := Terrain.sea_route_searches
	assert_true(map._preview_detour(u.position, target).is_empty())
	assert_eq(Terrain.sea_route_searches, searches, "no searches while moving the pointer")
	map._anim += 1.0
	var path := map._preview_detour(u.position, target)
	assert_true(path.size() > 1 and path[-1] == target)
	assert_eq(Terrain.sea_route_searches, searches + 1)
	map._preview_detour(u.position + Vector2(0.001, 0.0), target)
	assert_eq(Terrain.sea_route_searches, searches + 1, "a small amount of headway reuses the course")
	u.patrol_active = true
	u.station_route.assign([target, Vector2(20, 10), Vector2(30, 0)])
	u.waypoints.assign(path)
	u.waypoints.append_array(u.station_route.slice(1))
	var lines := map._passage_lines(u, path.size() - 1, target, path, true)
	var length := Terrain.route_length_nm(u.position, path)
	assert_true(length > 40.0)
	assert_true(lines[0].begins_with("LEG 1") and lines[0].contains("%.1f NM" % length), lines[0])
	assert_true(lines[1].contains("VIA COAST") and lines[1].contains("%.1f NM" % length), lines[1])
	Terrain.clear()
	assert_true(map._preview_detour(u.position, target).is_empty(), "no old route when changing charts")
	map.free()


func test_returning_aircraft_have_no_move_preview() -> void:
	var map := TacticalMap.new()
	var u := _unit()
	u.spec = DataDB.platform("usn_fighter_f35c")
	u.flight_state = Unit.FlightState.AIRBORNE
	map.select_units([u])
	assert_eq(map._move_acceptance(Vector2(5, 0)).accepted, 1)
	u.returning = true
	assert_eq(map._move_acceptance(Vector2(5, 0)).accepted, 0)
	assert_true(not map.request_move(Vector2(5, 0), false))
	map.free()


func test_contested_hold_marks_count_down_only_when_active() -> void:
	var o := MissionObjective.from_dict({"type": "hold_area", "chart_label": "Pier", "seconds": 90, "opposed_by": "RED"})
	o.held_seconds = 29.75
	var marks := TacticalMap.objective_marks([o], [])
	assert_eq(marks[0].text, "Pier · 1:01")
	o.contested = true
	assert_eq(TacticalMap.objective_marks([o], [])[0].text, "Pier · CONTESTED · 1:01")
	o.unlocked = false
	assert_eq(TacticalMap.objective_marks([o], [])[0].text, "LATER HOLD AREA · Pier")
	o.complete = true
	assert_true(TacticalMap.objective_marks([o], []).is_empty())


func test_release_of_waypoint_into_enclosed_water_keeps_the_old_route() -> void:
	Terrain.load_from({"terrain": {"land": [
		{"points_nm": [[-8, -8], [8, -8], [8, -6], [-8, -6]]},
		{"points_nm": [[-8, 6], [8, 6], [8, 8], [-8, 8]]},
		{"points_nm": [[-8, -8], [-6, -8], [-6, 8], [-8, 8]]},
		{"points_nm": [[6, -8], [8, -8], [8, 8], [6, 8]]}]}})
	var map := TacticalMap.new()
	var u := _unit("BLUE", Vector2(-12, 0))
	u.waypoints.assign([Vector2(-10, 0)])
	map._drag_leg = {"unit": u, "index": 0, "generation": u.order_generation, "route": u.waypoints.duplicate()}
	assert_true(map._leg_rejection(Vector2.ZERO, true).contains("No sea route"))
	assert_eq(map._leg_rejection(Vector2(-10, 1), true), "")
	assert_eq(map._leg_rejection(Vector2(7, 0), true), "Choose open water")
	assert_eq(u.waypoints, [Vector2(-10, 0)])
	map.free()
	Terrain.clear()
