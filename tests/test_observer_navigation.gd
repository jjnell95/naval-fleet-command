extends "res://tests/command_case.gd"
## Mouse capture, including a last delta delivered with the release.


func _watch() -> Main:
	var main := _open("northern_passage.json")
	_window(main)
	main.map.select_units([_own(main, "Truxtun")])
	var view := main._world_view
	view.set_camera_mode(WorldView.CAM_TETHER)
	view.set_orbit(180, 16, 1.1)
	view._process(0.016)
	return main


func _button(view: WorldView, point: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.position = view.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = button
	e.pressed = down
	view.get_viewport().push_input(e, true)


func _turn(view: WorldView, point: Vector2, relative: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = view.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.relative = relative
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	view.get_viewport().push_input(e, true)


func _angles(view: WorldView) -> Vector2:
	return Vector2(view.rig.orbit_az, view.rig.orbit_pitch)


func test_quick_orbit_finishes_on_release_with_or_without_one_last_mouse_event() -> void:
	var main := _watch()
	var view := main._world_view
	var hook := main.map.selected.duplicate()
	for expanded in [false, true]:
		if expanded:
			_key(main, KEY_F10)
			_settle(main)
		var at := view.size * 0.5
		var end := at + Vector2(100, 20)
		for moving in [false, true]:
			view.set_orbit(180, 16, 1.1)
			_button(view, at, true)
			assert_true(view._dragging, "the observer took the press")
			if moving:
				_turn(view, at + Vector2(30, -8), Vector2(30, -8))
				assert_eq(_angles(view), Vector2(169.5, 14))
				view._process(0.016)
			_button(view, end, false)
			assert_eq(_angles(view), Vector2(145, 21), "release applies the remaining travel exactly once")
			assert_true(not view._dragging)
			_turn(view, at, at - end, false)
			assert_eq(_angles(view), Vector2(145, 21))
			assert_eq(main.map.selected, hook)
			assert_eq(main._world_full, expanded)
			assert_near(view.rig.zoom, 1.1)
	_close(main)


func test_save_during_an_orbit_or_bridge_turn_preserves_the_committed_heading() -> void:
	var main := _watch()
	var view := main._world_view
	for aboard in [false, true]:
		if aboard:
			view._toggle_deck()
			view._process(0.016)
		var before := view.capture_camera_view()
		var at := view.size * 0.5
		var motion := Vector2(68, 20)
		_button(view, at, true)
		_turn(view, at + motion, motion)
		assert_eq(main._capture_presentation().camera, before, "do not save a half-finished turn")
		assert_true(view.drag_pending())
		_button(view, at + motion, false)
		assert_true(main._capture_presentation().camera != before, "commit the released angle")
	_close(main)


func test_cancel_orbit_keeps_the_full_view_hook_and_menu_untouched() -> void:
	var main := _watch()
	var view := main._world_view
	var hook := main.map.selected.duplicate()
	_key(main, KEY_F10)
	_settle(main)
	var at := view.size * 0.5
	for action in ["escape", "right", "blur", "motion", "modal"]:
		view.set_orbit(180, 16)
		_button(view, at, true)
		_turn(view, at + Vector2(75, -16), Vector2(75, -16))
		assert_true(_angles(view) != Vector2(180, 16))
		match action:
			"escape":
				_key(main, KEY_ESCAPE)
			"right":
				_button(view, at, true, MOUSE_BUTTON_RIGHT)
				_button(view, at, false, MOUSE_BUTTON_RIGHT)
			"blur":
				view.notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"motion":
				_turn(view, at + Vector2(10, 5), Vector2(1, 1), false)
			"modal":
				view.set_suspended(true)
				view.set_suspended(false)
		assert_true(not view._dragging, action)
		_button(view, at + Vector2(95, 44), false)
		assert_eq(_angles(view), Vector2(180, 16), action + " restores the view")
		assert_eq(main.map.selected, hook)
		assert_true(main._world_full and not main._cds_menus.is_open(), action + " consumes this gesture only")
		main._cds_menus.close()
		if not main._world_full:
			_key(main, KEY_F10)
			_settle(main)
	_key(main, KEY_ESCAPE)
	assert_true(not main._world_full, "the next Escape works as usual")
	_close(main)


func test_a_new_hook_is_safe_from_the_old_mouse_release_before_the_next_frame() -> void:
	var main := _watch()
	var view := main._world_view
	var at := view.size * 0.5
	_button(view, at, true)
	_turn(view, at + Vector2(30, 12), Vector2(30, 12))
	assert_true(view.drag_pending() and _angles(view) != Vector2(180, 16))
	var other := _own(main, "Amundsen")
	main.map.select_units([other])
	_button(view, at + Vector2(80, 22), false)
	assert_true(not view.drag_pending())
	assert_eq(main.map.selected, [other])
	assert_eq(_angles(view), Vector2(180, 16))
	_close(main)


func test_looking_around_a_bridge_cannot_rotate_a_different_post_or_the_orbit() -> void:
	var main := _watch()
	var view := main._world_view
	view._toggle_deck()
	view._process(0.016)
	assert_true(view._deck.ship != null, "bridge available")
	var at := view.size * 0.5
	_button(view, at, true)
	_button(view, at + Vector2(90, -15), false)
	assert_near(view._deck.pan.x, 20.7)
	assert_near(view._deck.pan.y, 3.45)
	var before := view._deck.pan
	_button(view, at, true)
	_turn(view, at + Vector2(60, 18), Vector2(60, 18))
	_key(main, KEY_ESCAPE)
	_button(view, at + Vector2(72, 45), false)
	assert_eq(view._deck.pan, before)
	assert_eq(main.map.selected, [_own(main, "Truxtun")])
	_button(view, at, true)
	_turn(view, at + Vector2(20, 8), Vector2(20, 8))
	view._set_post(1)
	_turn(view, at + Vector2(100, 20), Vector2(80, 12))
	_button(view, at + Vector2(115, 50), false)
	assert_eq(view._deck.pan, Vector2.ZERO)
	view._toggle_deck()
	assert_eq(_angles(view), Vector2(180, 16))
	_close(main)
