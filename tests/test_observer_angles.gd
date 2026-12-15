extends "res://tests/command_case.gd"


func _watch() -> Main:
	var main := _open("northern_passage.json")
	_window(main)
	main.map.select_units([_own(main, "Truxtun")])
	main._world_view.set_orbit(13.7, 23.5, 0.82)
	main._world_view._process(0.016)
	_settle(main)
	return main


func _pose(view: WorldView) -> Array:
	return [view.rig.orbit_az, view.rig.orbit_pitch, view.rig.zoom]


func test_angle_choices_and_return_use_the_current_subject_and_restore_custom_zoom() -> void:
	var main := _watch()
	var view := main._world_view
	var bar := view._angles
	var menu := bar.get_popup()
	var original := _pose(view)
	var group := main.map.selected.duplicate()
	var chart := main.map.chart_view()
	assert_true(bar.is_visible_in_tree())
	assert_eq(bar.focus_mode, Control.FOCUS_NONE)
	assert_true(not bar.flat and bar.get_theme_font("font") == UITheme.ui_font(), "a readable key even against bright clouds")
	assert_true(menu.is_item_disabled(menu.get_item_index(ObserverAngles.PREVIOUS)))
	var headings := [270.0, 90.0, 0.0, 180.0, 180.0]
	for id in headings.size():
		menu.id_pressed.emit(id)
		view._process(0.016)
		var pose := _pose(view)
		assert_eq(pose[0], headings[id])
		assert_true(view.rig.inspection_view)
		assert_true(menu.get_item_icon(menu.get_item_index(id)) != null)
		assert_true(not menu.is_item_disabled(menu.get_item_index(ObserverAngles.PREVIOUS)))
		assert_eq(view.rig.mode, WorldCamera.TETHER)
		assert_eq(main.map.selected, group)
		assert_eq(main.map.chart_view(), chart)
		assert_true(view._scene.camera.global_transform.is_finite())
		if id == 4:
			assert_eq(pose[1], WorldCamera.MAX_PITCH)
		menu.id_pressed.emit(id)
		menu.id_pressed.emit(ObserverAngles.PREVIOUS)
		assert_true(not view.rig.inspection_view)
		assert_eq(_pose(view), original, "choosing the same angle twice does not discard the saved view")
	menu.id_pressed.emit(ObserverAngles.RESET)
	assert_true(not view.rig.inspection_view)
	assert_eq(_pose(view), [WorldCamera.DEFAULT_AZ, WorldCamera.DEFAULT_PITCH, 1.0])
	var other := _own(main, "Amundsen")
	main.map.select_units([other])
	view._process(0.016)
	menu.id_pressed.emit(ObserverAngles.PREVIOUS)
	assert_eq(_pose(view), original)
	assert_eq(main.map.selected, [other], "return only changes the camera")
	assert_true(SimClock.paused)
	_close(main)


func test_saved_angles_restore_without_carrying_another_engagements_return_slot() -> void:
	var main := _watch()
	var view := main._world_view
	view._angles.get_popup().id_pressed.emit(1)
	var pose := _pose(view)
	assert_eq(main.save_engagement("angle", "manual", "Angle"), "")
	view._angles.get_popup().id_pressed.emit(3)
	assert_true(_pose(view) != pose)
	assert_eq(main.load_engagement(SaveGame.slot_path("angle")), "")
	view._process(0.016)
	var menu := view._angles.get_popup()
	assert_eq(_pose(view), pose)
	assert_true(view.rig.inspection_view)
	assert_true(menu.is_item_disabled(menu.get_item_index(ObserverAngles.PREVIOUS)))
	menu.id_pressed.emit(ObserverAngles.PREVIOUS)
	assert_eq(_pose(view), pose)
	var legacy := view.capture_camera_view()
	legacy.erase("inspection_view")
	view.restore_camera_view(legacy)
	assert_true(not view.rig.inspection_view)
	_close(main)


func test_command_reference_shows_camera_and_pane_controls_on_both_key_layouts() -> void:
	var main := _watch()
	_key(main, KEY_F1)
	assert_true(main._briefing.visible)
	for classic in [true, false]:
		main.set_classic_keys(classic, false)
		main._briefing._select_section("controls")
		main._briefing.refresh()
		var guide := main._briefing._body.get_parsed_text()
		for tip in ["Ctrl-drag", "Shift+B", "Shift+G", "Previous angle", "Esc"]:
			assert_true(guide.contains(tip), tip)
		assert_eq(guide.contains("T cycles the cameras"), not classic)
	_close(main)


func test_shot_button_gives_way_to_other_cameras_and_leaves_space_for_the_mode_label() -> void:
	var main := _watch()
	var view := main._world_view
	for wide in [false, true]:
		if wide:
			_key(main, KEY_F10)
		else:
			main.get_window().size = Vector2i(1280, 720)
			InterfaceScale.apply(main.get_window(), 125, false)
		_settle(main)
		view._process(0.016)
		_settle(main)
		var row := view.get_node("CameraControls") as HBoxContainer
		assert_true(view.get_global_rect().encloses(row.get_global_rect()))
		assert_true(view._angles.is_visible_in_tree())
		assert_true(row.position.x >= 96.0, "leave room for TETHER")
		view._toggle_deck()
		view._process(0.016)
		assert_true(view._deck.ship != null and not view._angles.visible)
		view._toggle_deck()
		var pose := _pose(view)
		for mode in [WorldCamera.FLYBY, WorldCamera.ACTION, WorldCamera.DETACHED]:
			view.set_camera_mode(mode)
			view._process(0.016)
			assert_true(not view._angles.is_visible_in_tree())
			view._angles.get_popup().id_pressed.emit(1)
			assert_eq(_pose(view), pose)
		view.set_camera_mode(WorldCamera.TETHER)
		view._process(0.016)
		assert_true(view._angles.visible)
	_close(main)
