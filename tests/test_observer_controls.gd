extends "res://tests/command_case.gd"


func test_observer_handles_group_reordering_losses_and_reports_without_changing_the_hook() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var m := main.map
	var own := m._own_units()
	m.select_units([own[0], own[1]])
	view._process(0.016)
	assert_eq(view._focus.unit, own[0])
	assert_true(not view._hooked_anew())
	m.select_units([own[1], own[0]])
	assert_true(not view._hooked_anew(), "a new lead is still the same group")
	view._process(0.016)
	assert_eq(view._focus.unit, own[1])
	m.select_units([own[0]])
	assert_true(not view._hooked_anew(), "losing a member doesn't cancel a sinking shot")
	view._process(0.016)
	assert_eq(view._focus.unit, own[0])
	m.select_units([own[0], own[1]])
	assert_true(view._hooked_anew(), "adding a member is a fresh selection")
	view._process(0.016)
	var report := Track.new()
	report.id = "T0327"
	report.position = Vector2(9, 6)
	m.select_track(report)
	assert_true(view._hooked_anew())
	view._process(0.016)
	assert_eq(view._focus.track, report)
	assert_eq(view._focus.position, report.position)
	assert_eq(m.selected, [own[0], own[1]])
	m.clear_selection()
	view._process(0.016)
	assert_eq(view._focus.key, "force")
	assert_eq(view._focus.position, WorldPresentation.force_focus(own).position)
	_close(main)


func test_the_observer_keeps_a_sinking_subject_until_a_new_contact_is_selected() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var view := main._world_view
	var own := m._own_units()
	m.select_units([own[0], own[1]])
	view._process(0.016)
	var key := view._focus_key
	assert_true(view._scene.has_record(key))
	own[0].alive = false
	m.select_units([own[1]])
	SimClock.sim_time += SimClock.TICK_DT
	view._process(0.016)
	assert_true(view._scene.is_dying(key))
	assert_eq(view._focus.unit, own[0], "pruning the group keeps the sinking subject")
	var fix := Track.new()
	fix.id = "T0328"
	fix.position = Vector2(5, 6)
	m.select_track(fix)
	view._process(0.016)
	assert_eq(view._focus.track, fix, "choosing a contact immediately leaves the sinking ship")
	assert_eq(m.selected, [own[1]])
	_close(main)


func test_classic_tab_keeps_working_in_the_full_observer_and_only_cycles_when_the_view_has_input() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	main.set_classic_keys(true, false)
	_key(main, KEY_F10)
	_settle(main)
	_key(main, KEY_TAB)
	assert_eq(main.map.selected, [own[1]], "Tab cycles when the full observer owns the keys")
	assert_true(main._world_full)
	main._toggle_boards(StatusBoards.BOARD_COMMS)
	var previous := main.map.selected.duplicate()
	_key(main, KEY_TAB)
	assert_eq(main.map.selected, previous, "Tab belongs to an open board")
	main.status_boards.close_boards()
	main.set_classic_keys(false, false)
	var symbols := main.map.symbol_mode
	_key(main, KEY_TAB)
	assert_eq(main.map.symbol_mode, symbols, "the hidden chart keeps its symbol mode")
	assert_eq(main.map.selected, previous)
	_close(main)


func test_comma_steps_backwards_and_wraps_without_modifying_the_chart_layout() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_COMMA)
		assert_eq(main.map.selected, [own[-1]])
		_key(main, KEY_PERIOD)
		assert_eq(main.map.selected, [own[0]])
		main.map.select_units([own[0]])
		_key(main, KEY_F10)
	_close(main)


func test_escape_closes_a_status_board_before_leaving_the_observer() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	_key(main, KEY_F10)
	_key(main, KEY_A)
	assert_true(main._world_full and main.status_boards.visible)
	_key(main, KEY_ESCAPE)
	assert_true(main._world_full and not main.status_boards.visible, "the board is on top")
	_key(main, KEY_ESCAPE)
	assert_true(not main._world_full and main.map.is_visible_in_tree())
	_close(main)


func test_chart_training_guide_clears_immediately_when_the_observer_or_a_board_opens() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var guide := main._command_guide
	guide.enabled = true
	main._process(0.6)
	assert_true(guide.visible)
	_key(main, KEY_F10)
	assert_true(not guide.visible, "no stale card over the ship name")
	_key(main, KEY_F10)
	assert_true(guide.visible)
	main._toggle_boards(StatusBoards.BOARD_COMMS)
	assert_true(not guide.visible, "no stale card over the message log")
	main.status_boards.close_boards()
	assert_true(guide.visible)
	_key(main, KEY_G)
	assert_true(not guide.visible)
	_close(main)


func test_long_camera_captions_fit_the_small_swapped_and_full_views() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var caption := "A passenger ship with a long mission name ".repeat(8)
	view._focus = {"name": caption}
	view._update_subject_label()
	_settle(main)
	assert_eq(view._subject_label.tooltip_text, caption)
	assert_true(view._subject_label.get_theme_stylebox("normal").get_content_margin(SIDE_LEFT) > 0, "a contrasting caption plate isolates the name from bright sky")
	view._motion_label.text = caption
	view._motion_label.show()
	view._fit_readouts()
	for key in [KEY_NONE, KEY_G, KEY_F10, KEY_F10, KEY_G]:
		if key != KEY_NONE:
			_key(main, key)
		_settle(main)
		var plate := view._subject_label.get_global_rect()
		var motion := view._motion_label.get_global_rect()
		assert_true(plate.size.x > view.size.x * 0.8 and view.get_global_rect().encloses(plate), "long subject uses the pane width")
		assert_true(motion.size.x > 40.0 and view.get_global_rect().encloses(motion), "a long motion readout cannot run out of the pane")
		if view.watch.visible:
			assert_true(motion.end.x < view.watch.get_global_rect().position.x, "the clock has a separate space")
	_close(main)


func test_clear_view_keeps_the_camera_hook_and_time_controls_in_both_keyboard_layouts() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var u := main.map._own_units()[0]
	main.map.select_units([u])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_F10)
		_settle(main)
		_key(main, KEY_H, true)
		assert_true(view.controls_hidden and main._world_full and not main._key_help.visible)
		assert_true(not view._hud.is_visible_in_tree() and not view._subject_label.is_visible_in_tree())
		assert_true(not view._camera_controls.visible and not view.watch.is_processing())
		assert_true(view.is_processing() and not view._show_controls.visible)
		var az := view.rig.orbit_az
		view._begin_drag(Vector2(300, 300))
		view._turn_to(Vector2(370, 302))
		assert_true(view.rig.orbit_az != az)
		_key(main, KEY_ESCAPE)
		assert_true(view.controls_hidden and view.rig.orbit_az == az and not view.drag_pending())
		_key(main, KEY_P if classic else KEY_SPACE)
		assert_true(not SimClock.paused)
		_key(main, KEY_P if classic else KEY_SPACE)
		assert_true(SimClock.paused)
		_key(main, KEY_ESCAPE)
		assert_true(main._world_full and not view.controls_hidden and view.watch.visible)
		assert_true(view._camera_controls.visible and view._hud.visible)
		assert_eq(main.map.selected, [u])
		_key(main, KEY_ESCAPE)
		assert_true(not main._world_full and not view.watch.visible)
	_close(main)


func test_top_edge_restores_controls_and_a_reopened_observer_always_has_a_way_back() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	main.map.select_units([main.map._own_units()[0]])
	_key(main, KEY_F10)
	_settle(main)
	_click(main, view.watch.buttons.observer_controls.get_global_rect().get_center())
	assert_true(view.controls_hidden and not view._show_controls.visible)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(540, 16)
	main.get_viewport().push_input(motion)
	_settle(main)
	assert_true(view._show_controls.visible)
	assert_true(view.get_global_rect().encloses(view._show_controls.get_global_rect()))
	_click(main, view._show_controls.get_global_rect().get_center())
	assert_true(view.watch.visible and not view.controls_hidden and not view._show_controls.visible)
	_key(main, KEY_H, true)
	assert_eq(main.save_engagement("camera", "manual", "Camera"), "")
	assert_true(view.controls_hidden, "saving cannot change the live controls")
	assert_eq(main.load_engagement(SaveGame.slot_path("camera")), "")
	assert_true(main._world_full and view.watch.visible and not view.controls_hidden)
	_key(main, KEY_H, true)
	_key(main, KEY_F10)
	assert_true(not view.controls_hidden and not view.watch.visible and not main._world_full)
	_key(main, KEY_F10)
	assert_true(view.watch.visible and view._camera_controls.visible and main._world_full)
	_close(main)


func test_observer_watch_has_mouse_control_key_hints_and_one_shared_message_lamp() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var view := main._world_view
	var watch := view.watch
	var own := main.map._own_units()
	main.map.select_units([own[0]])
	assert_true(not watch.is_visible_in_tree() and not watch.is_processing())
	_key(main, KEY_F10)
	_settle(main)
	var keys := watch.buttons
	assert_true(watch.is_visible_in_tree() and watch.is_processing())
	for id: String in keys:
		var b: Button = keys[id]
		assert_true(view.get_global_rect().encloses(b.get_global_rect()), id)
		assert_eq(b.focus_mode, Control.FOCUS_NONE)
	_click(main, keys.next_platform.get_global_rect().get_center())
	assert_eq(main.map.selected, [own[1]])
	_click(main, keys.previous_platform.get_global_rect().get_center())
	assert_eq(main.map.selected, [own[0]])
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		watch.refresh()
		assert_true(keys.toggle_pause.tooltip_text.contains("[P]" if classic else "[Space]"))
		assert_true(keys.next_platform.tooltip_text.contains("[Tab]" if classic else "[.]"))
		assert_true(keys.time_menu.tooltip_text.contains("[%s]" % KeyCommands.scale_keys()))
		_click(main, keys.toggle_pause.get_global_rect().get_center())
		assert_true(not SimClock.paused)
		watch.refresh()
		assert_eq(keys.toggle_pause.text, "PAUSE")
		_click(main, keys.toggle_pause.get_global_rect().get_center())
		assert_true(SimClock.paused)
	main.data_display.unread_alerts = 3
	watch.refresh()
	assert_true(keys.message_lamp.text.ends_with(DataDisplay.clock_text()))
	assert_true(keys.message_lamp.tooltip_text.begins_with("3 unread"))
	_click(main, keys.message_lamp.get_global_rect().get_center())
	assert_true(main.status_boards.showing_comms())
	assert_eq(main.data_display.unread_alerts, 0)
	_key(main, KEY_ESCAPE)
	assert_true(main._world_full)
	_key(main, KEY_F10)
	assert_true(not watch.visible and not watch.is_processing())
	_close(main)


func test_observer_steps_from_no_selection_or_a_group_choose_the_first_and_last_friendlies() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var own := main.map._own_units()
	main.map.clear_selection()
	_key(main, KEY_COMMA)
	assert_eq(main.map.selected, [own[-1]])
	main.map.select_units([own[1], own[0]])
	_key(main, KEY_PERIOD)
	assert_eq(main.map.selected, [own[0]])
	main.map.clear_selection()
	_key(main, KEY_PERIOD)
	assert_eq(main.map.selected, [own[0]])
	_close(main)


func test_observer_uses_the_return_chart_when_cycling_near_the_edge() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()
	m.select_units([own[0]])
	for expanded in [false, true]:
		if expanded:
			_key(main, KEY_G, true)
			_settle(main)
		m.ppn = 20.0
		m.center_nm = own[1].position + Vector2(0.4 * m.size.x / m.ppn, 0.0)
		var before := m.chart_view()
		assert_true(m.unobstructed_chart_rect().has_point(m.world_to_screen(own[1].position)))
		var history := m._earlier_views.duplicate()
		_key(main, KEY_F10)
		_settle(main)
		_key(main, KEY_PERIOD)
		assert_eq(m.selected, [own[1]])
		assert_eq(m.chart_view(), before, "the small hidden pane cannot pan the visible chart")
		_key(main, KEY_COMMA)
		_key(main, KEY_ESCAPE)
		_settle(main)
		m.finish_reveal()
		assert_eq(m.selected, [own[0]])
		assert_eq(m.chart_view(), before)
		assert_eq(m._earlier_views, history, "cycling in the observer does not add chart jumps")
	_close(main)


func test_cycling_past_a_distant_ship_does_not_move_the_chart_behind_the_observer() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var start := m._own_units()[0]
	m.select_units([start])
	m.ppn = 10.0
	m.center_nm = Vector2(-500, 300)
	var before := m.chart_view()
	_key(main, KEY_F10)
	_settle(main)
	_key(main, KEY_PERIOD)
	_key(main, KEY_PERIOD)
	assert_eq(m.chart_view(), before, "only the ship we return with needs to be visible")
	assert_eq(main.save_engagement("observer", "manual", "Observer"), "")
	assert_eq(main.load_engagement(SaveGame.slot_path("observer")), "")
	_settle(main)
	assert_true(main._world_full and m.reveal_on_return)
	assert_eq(m.chart_view(), before)
	var last := m.selected[0] as Unit
	_key(main, KEY_F10)
	_settle(main)
	m.finish_reveal()
	assert_true(not m.reveal_on_return)
	assert_eq(m.world_to_screen(last.position), m.unobstructed_chart_rect().get_center())
	assert_eq(m.ppn, before.ppn)
	assert_eq(m._earlier_views, [before], "one return, one step in the chart history")
	m.revisit_chart_view()
	assert_eq(m.chart_view(), before)
	_close(main)


func test_explicit_navigation_and_new_selections_take_precedence_over_a_pending_reveal() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	m.select_units([m._own_units()[0]])
	var before := m.chart_view()
	_key(main, KEY_F10)
	_settle(main)
	_key(main, KEY_PERIOD)
	assert_true(m.reveal_on_return)
	m.select_units([m._own_units()[0]])
	assert_true(not m.reveal_on_return)
	_key(main, KEY_PERIOD)
	_key(main, KEY_HOME)
	assert_true(m.visible and not m.reveal_on_return)
	assert_eq(m.chart_view(), before, "let the requested fit run after layout")
	_close(main)
