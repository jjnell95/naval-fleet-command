extends TestCase
## Display quality is a local preference. It must not move the chart or change a saved watch.


func _main() -> Main:
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.start_scenario("res://data/scenarios/lifeline_01_marianas.json")
	main._on_briefing_start()
	SimClock.set_paused(true)
	main._toggle_world_full()
	var view := main._world_view
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1279.0, 719.0)
	return main


func _cleanup(main: Main) -> void:
	main._cds_menus.close()
	main.free()
	SimClock.set_speed_index(0)
	SimClock.set_paused(true)


func _checked_mode(main: Main) -> String:
	var checked: Array[String] = []
	for row: Dictionary in CdsMenus.options_items(main._cds_state()):
		if row.get("text") == "3D quality":
			for item: Dictionary in row.children:
				if item.checked == 1:
					checked.append(item.text)
	return ", ".join(checked)


func test_the_palette_and_options_change_only_the_live_observer() -> void:
	var main := _main()
	var view := main._world_view
	var saved := main.options.to_dict()
	var zoom := get_viewport_scale()
	assert_eq(_checked_mode(main), "Automatic")
	main._run_palette_action("observer_quality_performance")
	assert_eq(_checked_mode(main), "Performance")
	assert_eq(view._container.stretch_shrink, 2)
	assert_eq(view._viewport.msaa_3d, Viewport.MSAA_DISABLED)
	assert_true(not view._scene.shadows_allowed, "lower cost profile turns shadows off")
	assert_true(not view._scene.subject_detail, "skip the close-up hull texture too")
	assert_eq(view._hud.size, view.size, "labels remain at full resolution")
	assert_eq(get_viewport_scale(), zoom, "chart and interface size stay put")
	assert_eq(main.options.to_dict(), saved, "engagement rules do not change")
	var selected: Array[String] = []
	for action: Dictionary in main._palette_actions():
		if str(action.id).begins_with("observer_quality_") and action.state == "selected":
			selected.append(action.id)
	assert_eq(selected, ["observer_quality_performance"])
	view.set_suspended(true)
	main._run_palette_action("observer_quality_full")
	assert_eq(view._viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	assert_true(not view._scene.shadows_allowed, "changing the setting while hidden does not wake the scene")
	view.set_suspended(false)
	assert_eq(_checked_mode(main), "Full detail")
	assert_eq(view._container.stretch_shrink, 1)
	assert_eq(view._viewport.msaa_3d, Viewport.MSAA_4X)
	assert_true(view._scene.shadows_allowed)
	assert_true(view._scene.subject_detail)
	_cleanup(main)


func get_viewport_scale() -> float:
	return (Engine.get_main_loop() as SceneTree).root.content_scale_factor


func test_small_pane_keeps_every_pixel_and_rechecks_when_expanded() -> void:
	var main := _main()
	var view := main._world_view
	main._run_palette_action("observer_quality_performance")
	view.size = Vector2(710, 270)
	assert_eq(view._container.stretch_shrink, 2)
	var reduced := WorldLand.grid_mesh(true)
	assert_eq(view._scene.land._mesh.mesh, reduced)
	assert_true(reduced.surface_get_array_len(0) < WorldLand.grid_mesh().surface_get_array_len(0))
	assert_eq(reduced.get_aabb(), WorldLand.grid_mesh().get_aabb())
	view.size = Vector2(440, 225)
	assert_eq(view._container.stretch_shrink, 1)
	assert_eq(view._viewport.msaa_3d, Viewport.MSAA_DISABLED)
	view.size = Vector2(1280, 720)
	assert_eq(view._container.stretch_shrink, 2)
	view.size = Vector2(1200, 214)
	assert_eq(view._container.stretch_shrink, 1)
	view.set_quality(ObserverQuality.FULL, false)
	assert_eq(view._scene.land._mesh.mesh, WorldLand.grid_mesh())
	_cleanup(main)


func test_selection_and_context_menu_use_display_pixels_on_an_odd_sized_pane() -> void:
	var main := _main()
	var view := main._world_view
	var ship: Unit = main.simulation.unit_manager.get_faction_units(main.simulation.player_faction).filter(func(u: Unit) -> bool: return u.spec.id == "usn_lcc_blue_ridge")[0]
	main._run_palette_action("observer_quality_performance")
	main.map.select_units([ship])
	view._process(0.016)
	view._process(0.016)
	var cam := view._scene.camera
	var at := cam.unproject_position(WorldPresentation.to_world(ship.position, view._origin_nm, 0.0))
	var scale := view.size / cam.get_viewport().get_visible_rect().size
	assert_true(scale.x > 1.99 and scale.y > 1.99, "test exercises a reduced render target")
	var display_pos := at * scale
	main.map.clear_selection()
	view._select_at(display_pos)
	assert_eq(main.map.selected, [ship], "left click on the displayed model")
	main.map.clear_selection()
	view._menu_at(display_pos)
	assert_eq(main.map.selected, [ship], "context click on the same model")
	assert_true(main._cds_menus.is_open())
	_cleanup(main)


func test_auto_waits_out_a_hitch_and_restores_detail_for_inspection() -> void:
	var quality := ObserverQuality.new()
	assert_true(not quality.sample(3.0, false), "one long load is not sustained slow play")
	for i in 120:
		quality.sample(1.0 / 60.0, false)
	assert_true(quality.level == ObserverQuality.Level.FULL)
	for i in 16:
		quality.sample(1.0 / 20.0, false)
	assert_true(quality.level == ObserverQuality.Level.FULL, "a single slow sample window is insufficient")
	for i in 17:
		quality.sample(1.0 / 20.0, false)
	assert_true(quality.level != ObserverQuality.Level.FULL, "two sustained slow windows reduce work")
	for i in 5:
		quality.sample(0.1, true)
	assert_true(quality.level != ObserverQuality.Level.FULL, "no resize for a brief pause")
	for i in 6:
		quality.sample(0.1, true)
	assert_true(quality.level == ObserverQuality.Level.FULL, "inspect in full detail")
	assert_true(quality.sample(0.01, false) and quality.level != ObserverQuality.Level.FULL, "resuming uses the running profile")
	for i in 200:
		quality.sample(1.0 / 60.0, false)
	assert_true(quality.level != ObserverQuality.Level.FULL, "a short burst cannot reverse the change")
	for i in 400:
		quality.sample(1.0 / 60.0, false)
	assert_true(quality.level == ObserverQuality.Level.FULL, "a sustained recovery earns full resolution")
	for i in 20:
		quality.sample(0.1, false)
	for i in 610:
		quality.sample(1.0 / 60.0, false)
	assert_true(quality.level != ObserverQuality.Level.FULL, "a failed recovery does not keep resizing the pane")


func test_automatic_gives_up_edge_smoothing_before_resolution() -> void:
	var quality := ObserverQuality.new()
	var seen: Array[int] = [quality.level]
	for i in 80:
		if quality.sample(1.0 / 20.0, false):
			seen.append(quality.level)
	assert_eq(seen, [ObserverQuality.Level.FULL, ObserverQuality.Level.UNSMOOTHED, ObserverQuality.Level.REDUCED] as Array[int], "one step at a time")
	quality = ObserverQuality.new()
	for i in 20:
		quality.sample(0.1, false)
	assert_eq(quality.level, ObserverQuality.Level.REDUCED, "a crawl goes straight to the lightest picture")
	# A machine that is quick enough without smoothing stays there, at full resolution.
	quality = ObserverQuality.new()
	for i in 40:
		quality.sample(1.0 / 20.0, false)
	for i in 2000:
		quality.sample(1.0 / 40.0, false)
	assert_eq(quality.level, ObserverQuality.Level.UNSMOOTHED)
	assert_true(not quality.reduced)


func test_manual_profiles_do_not_change_on_slow_play_or_inspection() -> void:
	var quality := ObserverQuality.new()
	for mode: String in [ObserverQuality.FULL, ObserverQuality.PERFORMANCE]:
		quality.choose(mode)
		var changed := false
		for i in 400:
			if quality.sample(0.1, i >= 200):
				changed = true
		assert_true(not changed)
		assert_eq(quality.reduced, mode == ObserverQuality.PERFORMANCE)
	quality.choose("bad")
	assert_eq(quality.mode, ObserverQuality.AUTO)
	assert_true(not quality.reduced)


func test_quality_preference_survives_reopen_and_isolated_runs_ignore_it() -> void:
	var saved_path := UserSettings.path
	var saved_writable := UserSettings.writable
	UserSettings.path = "user://test_observer_quality.cfg"
	UserSettings.writable = true
	var view := WorldView.new()
	view.set_quality(ObserverQuality.PERFORMANCE)
	assert_eq(ObserverQuality.preference(false, []), ObserverQuality.PERFORMANCE)
	assert_eq(ObserverQuality.preference(true, []), ObserverQuality.AUTO)
	assert_eq(ObserverQuality.preference(true, ["--world-quality=full"]), ObserverQuality.FULL)
	assert_eq(ObserverQuality.preference(true, ["--world-quality=mistake"]), ObserverQuality.AUTO)
	view.set_quality(ObserverQuality.FULL, false)
	assert_eq(ObserverQuality.preference(false, []), ObserverQuality.PERFORMANCE, "preview does not write the preference")
	UserSettings.set_value("display", "observer_quality", 97)
	assert_eq(ObserverQuality.preference(false, []), ObserverQuality.AUTO)
	view.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	UserSettings.path = saved_path
	UserSettings.writable = saved_writable
