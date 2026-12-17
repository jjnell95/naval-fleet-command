extends "res://tests/command_case.gd"
## Route mouse gestures through the real viewport, including release outside the chart.


func _button(main: Main, at: Vector2, button: MouseButton, down: bool, ctrl := false, shift := false, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = down
	event.alt_pressed = alt
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	main.get_viewport().push_input(event)


func _drag(main: Main, from: Vector2, to: Vector2, button: MouseButtonMask, ctrl := false, shift := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = to - from
	event.button_mask = button
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	main.get_viewport().push_input(event)


func test_escape_and_right_click_cancel_the_rubber_band_without_changing_groups() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()
	var group := [own[1], own[0]]
	var start := Vector2(505, 185)
	var end := Vector2(1250, 465)
	for escape in [true, false]:
		m.select_units(group)
		_button(main, start, MOUSE_BUTTON_LEFT, true)
		_drag(main, start, end, MOUSE_BUTTON_MASK_LEFT)
		assert_eq(m._drag_mode, TacticalMap.DragMode.BOX)
		if escape:
			_key(main, KEY_ESCAPE)
		else:
			_button(main, end, MOUSE_BUTTON_RIGHT, true)
			_button(main, end, MOUSE_BUTTON_RIGHT, false)
		assert_eq(m._drag_mode, TacticalMap.DragMode.NONE, "release must no longer select the box")
		_button(main, end, MOUSE_BUTTON_LEFT, false)
		assert_eq(m.selected, group, "keep the original lead and the selected ships")
	_close(main)


func test_escape_cancels_a_pan_and_the_release_is_not_a_destination() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var group := m.selected.duplicate()
	var start := Vector2(910, 230)
	var end := start + Vector2(63, 37)
	var view := m.chart_view()
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	_drag(main, start, end, MOUSE_BUTTON_MASK_RIGHT)
	assert_true(m.chart_view() != view, "map moved")
	_key(main, KEY_ESCAPE)
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	_button(main, end, MOUSE_BUTTON_RIGHT, false)
	assert_eq(m.selected, group)
	assert_eq(m.chart_view(), view, "cancelled pan returns to where it began")
	_close(main)


func test_classic_ctrl_click_zooms_and_ctrl_drag_frames_the_rectangle() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	main.set_classic_keys(true, false)
	var m := main.map
	var group := m.selected.duplicate()
	var view := m.chart_view()
	var start := Vector2(450, 209)
	var end := start + Vector2(215, 108)
	var center := m.screen_to_world((start + end) * 0.5)
	var scale := m.ppn * minf(m.size.x / 215.0, m.size.y / 108.0)
	_button(main, start, MOUSE_BUTTON_LEFT, true, true)
	_drag(main, start, end, MOUSE_BUTTON_MASK_LEFT, true)
	_button(main, end, MOUSE_BUTTON_LEFT, false)
	assert_near(m.ppn, scale, 0.001)
	assert_near(m.center_nm.distance_to(center), 0, 0.001, "frame the box even if Ctrl was released first")
	_key(main, KEY_BRACKETLEFT)
	assert_eq(m.chart_view(), view)
	var anchor := m.screen_to_world(start)
	_button(main, start, MOUSE_BUTTON_LEFT, true, true)
	_button(main, start, MOUSE_BUTTON_LEFT, false)
	assert_near(m.ppn, view.ppn * 2.0)
	assert_near(m.screen_to_world(start).distance_to(anchor), 0.0, 0.001)
	_button(main, start, MOUSE_BUTTON_RIGHT, true, true)
	_button(main, start, MOUSE_BUTTON_RIGHT, false)
	assert_near(m.ppn, view.ppn)
	assert_eq(m.selected, group)
	_close(main)


func test_classic_ctrl_click_over_a_board_cannot_zoom_the_chart_behind_it() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	main.set_classic_keys(true, false)
	main.status_boards.open_board(StatusBoards.BOARD_COMMS)
	_settle(main)
	var center := main.status_boards.get_global_rect().get_center()
	assert_true(main.map.get_global_rect().has_point(center))
	var view := main.map.chart_view()
	_button(main, center, MOUSE_BUTTON_LEFT, true, true)
	_button(main, center, MOUSE_BUTTON_LEFT, false)
	assert_eq(main.map.chart_view(), view)
	_close(main)


func test_chart_pan_commits_the_exact_preview() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var view := m.chart_view()
	var start := Vector2(1131, 219)
	var mid := start + Vector2(70, 30)
	var end := start + Vector2(140, 60)
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	_drag(main, start, mid, MOUSE_BUTTON_MASK_RIGHT)
	_drag(main, mid, end, MOUSE_BUTTON_MASK_RIGHT)
	var preview := m.chart_view()
	assert_true(preview != view, "pan moved the chart")
	_button(main, end, MOUSE_BUTTON_RIGHT, false)
	assert_eq(m.chart_view(), preview, "releasing where the last motion stopped must keep the exact view")

	m.restore_chart_view(view)
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	_button(main, end, MOUSE_BUTTON_RIGHT, false)
	assert_eq(m.chart_view(), preview, "the same end points give the same view when frames are skipped")
	_close(main)


func test_completed_pan_has_one_history_step_and_a_save_keeps_only_the_accepted_view() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	chart.select_units([chart._own_units()[0]])
	chart.set_follow_selection(true)
	var before := chart.chart_view()
	var start := Vector2(910, 230)
	var end := start + Vector2(84, 24)
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	_drag(main, start, end, MOUSE_BUTTON_MASK_RIGHT)
	var preview := chart.chart_view()
	var save := main._capture_presentation()
	assert_eq(save.view, before, "ignore the unfinished pan")
	assert_true(save.follow_selection, "follow still belongs to the accepted view")
	assert_true(chart.drag_pending() and chart.chart_view() == preview, "saving leaves the gesture alone")
	_button(main, end, MOUSE_BUTTON_RIGHT, false)
	assert_eq(main._capture_presentation().view, preview, "the release commits the pan")
	_key(main, KEY_BRACKETLEFT)
	assert_eq(chart.chart_view(), before)
	assert_true(not chart.can_revisit_chart_view())
	_key(main, KEY_BRACKETRIGHT)
	assert_eq(chart.chart_view(), preview)
	_close(main)


func test_a_coalesced_drag_pans_to_the_release_and_cannot_issue_a_course_change() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var moves := []
	m.move_order_requested.connect(func(p: Vector2, _append: bool) -> void: moves.append(p))
	var start := Vector2(1001, 220)
	var end := start + Vector2(77, -24)
	var anchor := m.screen_to_world(start)
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	_button(main, end, MOUSE_BUTTON_RIGHT, false)
	assert_near(m.screen_to_world(end).distance_to(anchor), 0.0, 0.001)
	assert_true(moves.is_empty())
	_close(main)


func test_classic_zoom_controls_do_not_place_a_turn_when_plotting() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	main.set_classic_keys(true, false)
	var m := main.map
	var steps := []
	m.move_order_requested.connect(func(p: Vector2, _append: bool) -> void: steps.append(p))
	_key(main, KEY_W)
	var start := Vector2(1002, 233)
	var zoom := m.ppn
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_button(main, start, button, true, true)
		_button(main, start, button, false)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.MOVE)
		assert_true(steps.is_empty())
		assert_near(m.ppn, zoom * 2.0 if button == MOUSE_BUTTON_LEFT else zoom)
	_close(main)


func test_box_matches_the_badge_on_a_distant_chart_and_real_positions_up_close() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 100, "red_ships": 1, "blue_carriers": 0, "red_carriers": 0, "blue_subs": 0, "red_subs": 0})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var m := TacticalMap.new()
	m.unit_manager = um
	m.size = Vector2(1200, 700)
	m.ppn = 1.0
	var own := um.get_engageable_units("BLUE")
	m.center_nm = own[0].position
	var at := m.world_to_screen(own[0].position)
	var box := Rect2(at - Vector2(1, 1), Vector2(2, 2))
	m._box_select(box, false)
	assert_eq(m.selected, own.slice(0, 10), "a group badge represents all its ships")
	m.select_units([own[40], own[3]])
	m._box_select(box, true)
	assert_eq(m.selected.size(), 11, "add only new ships")
	assert_eq(m.selected.slice(0, 2), [own[40], own[3]], "the original lead stays first")
	m.ppn = 8.0
	m._box_select(box, false)
	assert_eq(m.selected, [own[0]], "the same rectangle in a detailed view")
	m.free()
	um.clear()
	um.free()


func test_dragging_past_the_chart_edge_does_not_select_unseen_ships() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var lead := m._own_units()[0]
	m.ppn = 64
	m.center_nm = lead.position - Vector2(0, m.size.y * 0.5 + 15) / m.ppn
	var center := m.world_to_screen(lead.position)
	assert_true(center.y < 0)
	m._box_select(Rect2(center - Vector2(15, 15), Vector2(30, 90)), false)
	assert_true(not m.selected.has(lead))
	_close(main)


func test_shift_started_selection_keeps_the_lead_if_the_modifier_is_released_first() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()
	m.select_units([own[-1]])
	m.ppn = 80.0
	m.center_nm = own[0].position
	var from := m.size * 0.5 - Vector2(15, 15)
	var end := from + Vector2(30, 30)
	_button(main, from, MOUSE_BUTTON_LEFT, true, false, true)
	_drag(main, from, end, MOUSE_BUTTON_MASK_LEFT, false, true)
	assert_eq(m.selected, [own[-1]], "there is no change before release")
	_button(main, end, MOUSE_BUTTON_LEFT, false)
	assert_eq(m.selected, [own[-1], own[0]], "Shift started the gesture")
	_close(main)


func test_selection_preview_counts_whole_groups_once_and_release_rechecks_the_fleet() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 100, "red_ships": 1, "blue_carriers": 0, "red_carriers": 0, "blue_subs": 0, "red_subs": 0})
	var um := UnitManager.new()
	ScenarioLoader.populate(um, sc)
	var chart := TacticalMap.new()
	chart.unit_manager = um
	chart.size = Vector2(1200, 700)
	var own := chart._own_units()
	chart.center_nm = own[0].position
	chart.select_units([own[20], own[1]])
	var preview := ChartBox.new()
	for scale in [1.0, 8.0]:
		chart.ppn = scale
		var groups := FleetOverview.own(own, scale)
		preview.capture(chart, own, groups, FleetOverview.members(groups))
		for w in [2, 8, 15, 19, 38, 60, 120, 301, 600]:
			var box := Rect2(Vector2(600 - w, 350 - w), Vector2(2 * w, 2 * w))
			for keep in [false, true]:
				assert_eq(preview.count_in(box, keep), ChartBox.selection(chart, box, keep).size())
	var single := Rect2(598, 348, 4, 4)
	assert_eq(preview.count_in(single, false), 1)
	own[0].alive = false
	chart._box_select(single, false)
	assert_true(chart.selected.is_empty(), "an old count cannot reselect an absent platform")
	chart.free()
	um.clear()
	um.free()


func test_reverse_drags_and_the_readout_stay_within_the_chart() -> void:
	var chart := TacticalMap.new()
	chart.size = Vector2(390, 190)
	var panel := Rect2(Vector2.ZERO, chart.size)
	for corner in [Vector2(-30, -60), Vector2(-30, 240), Vector2(420, -60), Vector2(420, 240)]:
		var box := ChartBox.visible_box(chart, Rect2(corner, panel.get_center() - corner))
		assert_true(panel.encloses(box))
		assert_true(panel.encloses(ChartBox.plate(chart.size, box, 215.0)))
		assert_true(panel.encloses(ChartBox.plate(chart.size, box, 410.0)))
	chart.free()


func test_alt_click_lists_individual_symbols_in_either_layout_without_moving_the_chart() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()
	var lead := own[0]
	var second := own[1]
	m.ppn = 0.5
	m.center_nm = lead.position
	var at := m.world_to_screen(lead.position)
	var seen: Array[Dictionary] = []
	m.context_menu_requested.connect(func(_at: Vector2, info: Dictionary) -> void: seen.append(info))
	for classic in [true, false]:
		main.set_classic_keys(classic, false)
		assert_true(KeyCommands.all_keys().has("Alt-click"))
		for additive in [false, true]:
			seen.clear()
			m.select_units([lead])
			var view := m.chart_view()
			_button(main, at, MOUSE_BUTTON_LEFT, true, false, additive, true)
			# Some window systems release the modifier before the mouse button.
			_button(main, at, MOUSE_BUTTON_LEFT, false)
			assert_eq(m.chart_view(), view, "the symbol picker must never zoom")
			assert_eq(m.selected, [lead], "decide only after a row is chosen")
			assert_eq(seen.size(), 1, "both layouts let the player choose from a dense stack")
			if seen.size() == 1:
				assert_eq(seen[0].kind, "symbol_stack")
				assert_true(seen[0].symbols.has(lead) and seen[0].symbols.has(second))
				assert_eq(seen[0].additive, additive)
				assert_true(main._cds_menus.is_open() and m.menu_open)
				main._cds_menus._root.hide()
				assert_true(not m.menu_open)
				m.choose_plotted_symbol(second, seen[0].additive)
				assert_eq(m.selected, [lead, second] if additive else [second])
	seen.clear()
	main.set_classic_keys(false, false)
	_button(main, at, MOUSE_BUTTON_LEFT, true, true, true)
	_button(main, at, MOUSE_BUTTON_LEFT, false)
	assert_true(seen.size() == 1 and seen[0].additive, "Ctrl+Shift-click also remembers Shift")
	if main._cds_menus.is_open():
		main._cds_menus._root.hide()
	_close(main)


func test_alt_drag_and_alt_click_do_not_disturb_chart_work() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var original := m.selected.duplicate()
	var start := Vector2(400, 214)
	var end := start + Vector2(88, 17)
	var anchor := m.screen_to_world(start)
	var seen: Array = []
	m.context_menu_requested.connect(func(_at: Vector2, info: Dictionary) -> void: seen.append(info))
	_button(main, start, MOUSE_BUTTON_LEFT, true, false, false, true)
	_button(main, end, MOUSE_BUTTON_LEFT, false)
	assert_true(m.screen_to_world(end).is_equal_approx(anchor), "Option drag pans even with no motion event")
	assert_eq(m.selected, original)
	var at := m.world_to_screen(m._own_units()[0].position)
	_key(main, KEY_B, true)
	_click(main, start)
	_button(main, at, MOUSE_BUTTON_LEFT, true, false, false, true)
	_button(main, at, MOUSE_BUTTON_LEFT, false)
	assert_true(m.ruler.waiting_for_end())
	assert_eq(m.selected, original)
	assert_true(seen.is_empty(), "panning and measuring do not open a picker")
	_close(main)


func _cancelled_release(main: Main, point: Vector2, button: MouseButton) -> void:
	var release := InputEventMouseButton.new()
	release.position = point
	release.global_position = point
	release.button_index = button
	release.canceled = true
	main.get_viewport().push_input(release)


func test_system_cancel_cannot_order_a_move_change_a_selection_or_commit_a_zoom() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var ship := _own(main, "Truxtun")
	m.select_units([ship])
	var start := Vector2(1001, 220)
	var end := start + Vector2(88, 65)
	var moves := []
	m.move_order_requested.connect(func(p: Vector2, _append: bool) -> void: moves.append(p))
	var before := m.chart_view()
	var route := ship.waypoints.duplicate()
	_button(main, start, MOUSE_BUTTON_RIGHT, true)
	assert_eq(m._drag_mode, TacticalMap.DragMode.PAN)
	_cancelled_release(main, start, MOUSE_BUTTON_RIGHT)
	assert_true(moves.is_empty(), "the OS cancelled the click")
	assert_eq(ship.waypoints, route)
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	_button(main, start, MOUSE_BUTTON_LEFT, true)
	_cancelled_release(main, start, MOUSE_BUTTON_LEFT)
	assert_eq(m.selected, [ship], "a cancelled click keeps the selection")
	_button(main, start, MOUSE_BUTTON_LEFT, true, true)
	_drag(main, start, end, MOUSE_BUTTON_MASK_LEFT, true)
	_cancelled_release(main, end, MOUSE_BUTTON_LEFT)
	assert_eq(m.chart_view(), before, "a cancelled zoom keeps the frame")
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	_close(main)


func test_pan_rolls_back_when_the_mouse_returns_without_the_original_button() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	m.select_units([_own(main, "Truxtun")])
	var start := Vector2(910, 230)
	var end := start + Vector2(71, 45)
	var before := m.chart_view()
	m.set_follow_selection(true)
	var masks := {
		MOUSE_BUTTON_RIGHT: MOUSE_BUTTON_MASK_RIGHT,
		MOUSE_BUTTON_MIDDLE: MOUSE_BUTTON_MASK_MIDDLE,
		MOUSE_BUTTON_LEFT: MOUSE_BUTTON_MASK_LEFT,
	}
	for button: MouseButton in masks:
		_button(main, start, button, true, false, false, button == MOUSE_BUTTON_LEFT)
		_drag(main, start, end, masks[button])
		assert_true(m.chart_view() != before and not m.follow_selection)
		_drag(main, end, end + Vector2(15, 8), MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_LEFT)
		assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
		assert_eq(m.chart_view(), before)
		assert_true(m.follow_selection)
		_button(main, start, button, false)
		assert_eq(m.chart_view(), before, "a late release does not move anything")
	_close(main)


func test_a_cancelled_measurement_keeps_the_last_reading_until_the_next_real_click() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var a := Vector2(460, 187)
	var b := a + Vector2(171, 102)
	_key(main, KEY_B, true)
	_button(main, a, MOUSE_BUTTON_LEFT, true)
	_button(main, b, MOUSE_BUTTON_LEFT, false)
	var previous := m.ruler.hint()
	_button(main, b, MOUSE_BUTTON_LEFT, true)
	_drag(main, b, a, MOUSE_BUTTON_MASK_LEFT)
	_cancelled_release(main, a, MOUSE_BUTTON_LEFT)
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	assert_eq(m.interaction_mode, TacticalMap.InteractionMode.RULER)
	assert_eq(m.ruler.start_nm, m.screen_to_world(a))
	assert_eq(m.ruler.end_nm, m.screen_to_world(b))
	assert_eq(m.ruler.hint(), previous)
	_click(main, b)
	assert_true(m.ruler.waiting_for_end())
	_close(main)


func test_escape_answers_before_modifier_shortcuts_while_dragging() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var start := Vector2(430, 208)
	var end := start + Vector2(280, 130)
	var original := m.chart_view()
	var selected := m.selected.duplicate()
	for ctrl in [false, true]:
		_button(main, start, MOUSE_BUTTON_LEFT, true, ctrl, not ctrl)
		_drag(main, start, end, MOUSE_BUTTON_MASK_LEFT, ctrl, not ctrl)
		assert_eq(m._drag_mode, TacticalMap.DragMode.ZOOM if ctrl else TacticalMap.DragMode.BOX)
		_key(main, KEY_ESCAPE, not ctrl, ctrl)
		assert_eq(m._drag_mode, TacticalMap.DragMode.NONE, "the modifier can be released after Escape")
		_button(main, end, MOUSE_BUTTON_LEFT, false, ctrl, not ctrl)
		assert_eq(m.chart_view(), original)
		assert_eq(m.selected, selected)
	_close(main)
