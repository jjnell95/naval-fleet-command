extends "res://tests/command_case.gd"


func test_measurement_tool_uses_unassigned_keys_and_never_orders_or_hooks_a_unit() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var own := chart._own_units()
	var group := [own[1], own[0]]
	var start := Vector2(445, 204)
	var end := Vector2(803, 398)
	var orders: Array = []
	chart.move_order_requested.connect(func(at: Vector2, _append: bool) -> void: orders.append(at))
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		chart.select_units(group)
		_key(main, KEY_B, true)
		assert_eq(chart.hover_cursor_shape(start), Control.CURSOR_CROSS)
		_click(main, start)
		_click(main, end)
		_click(main, end + Vector2(14, 12), MOUSE_BUTTON_RIGHT)
		assert_eq(chart.selected, group, "right-click ends the ruler without changing a group")
		assert_true(orders.is_empty(), "no order leaks through a measurement")
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.SELECT)
	_close(main)


func test_chart_menu_and_palette_offer_a_ruler_without_a_ship_selected() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	main.map.clear_selection()
	var found := false
	for action in main._palette_actions():
		if action.id == "chart_ruler":
			found = true
			assert_true(action.enabled)
			assert_eq(action.shortcut, "Shift+B")
	assert_true(found, "ruler in the palette")
	found = false
	for item in CommandBar.chart_items(main.map):
		if item.get("action", {}).get("id", "") == "chart_ruler":
			found = true
			assert_true(not item.disabled and item.action.kind == "palette")
	assert_true(found, "ruler on the chart menu")
	_key(main, KEY_F10)
	main._run_palette_action("chart_ruler")
	assert_true(not main._world_full and main.map.is_visible_in_tree(), "choosing the tool returns to the chart")
	assert_true(main.map.cancel_interaction_mode())
	_close(main)


func _button(main: Main, at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, alt := false, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.alt_pressed = alt
	event.shift_pressed = shift
	event.pressed = down
	main.get_viewport().push_input(event)


func test_two_points_survive_zoom_pan_selection_changes_and_swapped_panes() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var r := m.ruler
	m.clear_selection()
	m.ppn = 4.0
	var a := Vector2(422, 212)
	var b := Vector2(602, 452)
	var initial_center := m.center_nm
	var origin := m.screen_to_world(a)
	var end := m.screen_to_world(b)
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_B, true)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.RULER)
		_click(main, m.global_position + a)
		assert_true(r.waiting_for_end())
		m._process(0.1)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.RULER, "no hook required")
		m.zoom_at(a, 1.1)
		_click(main, m.global_position + m.world_to_screen(end))
		assert_true(r.start_nm.is_equal_approx(origin))
		assert_true(r.end_nm.is_equal_approx(end))
		assert_eq(ChartRuler.reading(r.start_nm, r.end_nm), "75 nmi   •   143°T")
		m.select_units([m._own_units()[0]])
		m.center_on(origin)
		m.zoom_at(a, 1.4)
		_key(main, KEY_G)
		_settle(main)
		assert_true(r.start_nm.is_equal_approx(origin) and r.end_nm.is_equal_approx(end))
		_key(main, KEY_G)
		_settle(main)
		_key(main, KEY_ESCAPE)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.SELECT)
		assert_true(not r.start_nm.is_finite() and not r.end_nm.is_finite())
		assert_eq(m.selected.size(), 1, "escape only clears the tool")
		m.clear_selection()
		m.ppn = 4.0
		m.center_nm = initial_center
	_close(main)


func test_quick_drag_handles_a_skipped_motion_and_a_cancelled_replacement() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var r := m.ruler
	var a := Vector2(374, 131)
	var b := Vector2(521, 217)
	_key(main, KEY_B, true)
	_button(main, a, true)
	_button(main, b, false)
	assert_eq(r.start_nm, m.screen_to_world(a))
	assert_eq(r.end_nm, m.screen_to_world(b))
	_button(main, b, true)
	_button(main, Vector2(522, m.size.y + 8.0), false)
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	assert_eq(r.start_nm, m.screen_to_world(a))
	assert_eq(r.end_nm, m.screen_to_world(b))
	_button(main, b, true)
	m.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
	assert_eq(r.end_nm, m.screen_to_world(b))
	_click(main, b)
	assert_eq(r.start_nm, m.screen_to_world(b))
	assert_true(r.waiting_for_end())
	_click(main, a)
	assert_eq(r.end_nm, m.screen_to_world(a))
	_key(main, KEY_B, true)
	assert_eq(m.interaction_mode, TacticalMap.InteractionMode.SELECT)
	assert_true(not r.end_nm.is_finite())
	_close(main)


func test_pan_between_clicks_preserves_the_anchor_and_escape_consumes_the_release() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var original := m.selected.duplicate()
	var a := Vector2(427, 263)
	var b := Vector2(638, 153)
	var near := Vector2(701, 201)
	for pan in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT]:
		_key(main, KEY_B, true)
		var start := m.screen_to_world(a)
		var last := m.screen_to_world(b)
		_click(main, a)
		_button(main, b, true, pan, pan == MOUSE_BUTTON_LEFT)
		_button(main, near, false, pan)
		assert_true(m.screen_to_world(near).is_equal_approx(last))
		assert_true(m.ruler.waiting_for_end() and m.ruler.start_nm.is_equal_approx(start))
		_click(main, near)
		assert_true(m.ruler.end_nm.is_equal_approx(last))
		_button(main, b, true)
		_key(main, KEY_ESCAPE)
		assert_eq(m._drag_mode, TacticalMap.DragMode.NONE)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.SELECT)
		_button(main, near, false)
		assert_eq(m.selected, original, "an interrupted measurement never selects an area")
		assert_true(not m.ruler.start_nm.is_finite())
	_close(main)


func test_extend_by_click_or_drag_in_both_layouts_without_changing_a_route() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var r := m.ruler
	var own := m._own_units()
	var group := [own[1], own[0]]
	m.select_units(group)
	var orders: Array = []
	m.move_order_requested.connect(func(at: Vector2, _append: bool) -> void: orders.append(at))
	var a := Vector2(440, 232)
	var b := Vector2(620, 232)
	var c := Vector2(620, 412)
	var d := Vector2(340, 412)
	for classic in [false, true]:
		main.set_classic_keys(classic, false)
		_key(main, KEY_B, true)
		_button(main, a, true)
		_button(main, b, false)
		var original := r.hint()
		# Shift may be released before the mouse, and the game might
		# see no intervening motion events at all.
		_button(main, c, true, MOUSE_BUTTON_LEFT, false, true)
		_button(main, c, false)
		var elbow := m.screen_to_world(c)
		assert_eq(r.leg_count(), 2)
		assert_true(r.hint().contains("180°T") and r.hint().contains("Total"))
		m.zoom_at(c, 1.15)
		m.center_on(elbow)
		var last := m.screen_to_world(d)
		_button(main, a, true, MOUSE_BUTTON_LEFT, false, true)
		_button(main, d, false)
		assert_eq(r.leg_count(), 3)
		assert_near(r.total_nm(), 2.0 * r.start_nm.distance_to(elbow) / sqrt(2.0) + elbow.distance_to(last), 0.001)
		assert_true(r.hint().contains(ChartRuler.reading(elbow, last)), "bearing of the last leg")
		assert_eq(m.selected, group)
		_key(main, KEY_BACKSPACE)
		assert_true(r.end_nm.is_equal_approx(elbow))
		_key(main, KEY_BACKSPACE)
		assert_eq(r.hint(), original)
		_key(main, KEY_BACKSPACE)
		assert_true(r.waiting_for_end() and r.leg_count() == 0)
		_key(main, KEY_BACKSPACE)
		assert_true(not r.start_nm.is_finite() and r.total_nm() == 0.0)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.RULER)
		_key(main, KEY_ESCAPE)
	assert_true(orders.is_empty())
	assert_eq(m.selected, group)
	_close(main)


func test_cancel_an_extension_and_start_a_new_ruler() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var r := m.ruler
	var a := Vector2(430, 225)
	var b := Vector2(632, 406)
	var c := Vector2(884, 360)
	_key(main, KEY_B, true)
	_click(main, a)
	_click(main, b)
	_button(main, c, true)
	_button(main, c, false, MOUSE_BUTTON_LEFT, false, true)
	var fixed := r.preview(false, false, Vector2.INF)
	assert_eq(fixed.size(), 3, "Shift on release also extends")
	_button(main, b, true, MOUSE_BUTTON_LEFT, false, true)
	assert_eq(r.preview(true, true, m.screen_to_world(a)).size(), 4)
	_key(main, KEY_BACKSPACE)
	_button(main, a, false)
	assert_eq(r.preview(false, false, Vector2.INF), fixed, "cancel only the unfinished leg")
	_button(main, b, true, MOUSE_BUTTON_LEFT, false, true)
	_button(main, Vector2(b.x, m.size.y + 10), false)
	assert_eq(r.preview(false, false, Vector2.INF), fixed, "dropping outside retains the entire path")
	_button(main, a, true)
	assert_eq(r.preview(true, false, m.screen_to_world(c)).size(), 2)
	m.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(r.preview(false, false, Vector2.INF), fixed, "losing focus keeps the previous measure")
	_click(main, a)
	assert_true(r.waiting_for_end())
	_click(main, c)
	assert_eq(r.leg_count(), 1, "an ordinary click starts afresh")
	_key(main, KEY_ESCAPE)
	assert_true(r.preview(false, false, Vector2.INF).is_empty())
	_close(main)


func test_distances_add_before_rounding_and_a_double_click_does_not_add_a_zero_leg() -> void:
	var r := ChartRuler.new()
	r.press_nm = Vector2.ZERO
	var corner := Vector2(10.04, 0)
	r.place(corner, true)
	r.place(corner, false, true)
	assert_eq(r.leg_count(), 1)
	r.place(Vector2(10.04, 10.04), false, true)
	assert_near(r.total_nm(), 20.08, 0.0001)
	assert_true(r.hint().contains("Leg 2") and r.hint().contains("10 nmi") and r.hint().contains("000°T"))
	assert_eq(r.hint(true), "Total 20.1 nmi [Esc]")
	r.place(Vector2.ZERO, false, true)
	assert_eq(r.leg_count(), 3, "a closed circuit is valid")
	r.clear()
	assert_eq(r.leg_count(), 0)
	assert_true(r.preview(false, false, Vector2.INF).is_empty())


func test_switching_plot_tools_and_starting_a_mission_release_the_ruler() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	m.select_units([m._own_units()[0]])
	_key(main, KEY_B, true)
	_click(main, Vector2(700, 275))
	_key(main, KEY_W)
	assert_eq(m.interaction_mode, TacticalMap.InteractionMode.MOVE)
	assert_true(not m.ruler.start_nm.is_finite())
	_key(main, KEY_B, true)
	assert_eq(m.interaction_mode, TacticalMap.InteractionMode.RULER)
	_click(main, Vector2(712, 183))
	_click(main, Vector2(435, 377))
	m._process(0.1)
	main.start_scenario("res://data/scenarios/cold_war_01_convoy.json")
	assert_eq(m.interaction_mode, TacticalMap.InteractionMode.SELECT)
	assert_true(not m.ruler.start_nm.is_finite() and not m.ruler.end_nm.is_finite())
	_close(main)


func test_last_leg_label_leaves_room_for_an_earlier_crossing() -> void:
	var screen := Rect2(0, 0, 900, 450)
	var path := PackedVector2Array([Vector2(200, 178), Vector2(630, 178), Vector2(630, 200), Vector2(200, 200)])
	var rect := ChartRuler.plate(screen, path[-2], path[-1], 260, path)
	assert_true(screen.encloses(rect) and rect.position.y > 200.0, "caption goes below the return leg")
	for i in range(1, path.size()):
		assert_true(TacticalMap.visible_dash_segment(path[i - 1], path[i], rect.grow(7.0), 0.0).is_empty())


func test_bearings_and_readout_placement_near_the_chart_edges() -> void:
	for pair in [[Vector2.UP, "180"], [Vector2.RIGHT, "090"], [Vector2.LEFT, "270"], [Vector2.DOWN, "000"]]:
		assert_eq(ChartRuler.reading(Vector2.ZERO, pair[0]), "1 nmi   •   %s°T" % pair[1])
	assert_eq(ChartRuler.reading(Vector2.ZERO, Vector2.ZERO), "0 nmi")
	assert_true(ChartRuler.reading(Vector2.ZERO, Vector2(0.002, 0.0)).begins_with("0.002 nmi"))
	assert_true(ChartRuler.reading(Vector2.ZERO, Vector2(-0.0001, 1.0)).ends_with("000°T"))
	for bounds in [Rect2(0, 0, 1600, 900), Rect2(242, 0, 325, 194)]:
		for a in [bounds.position, bounds.end, bounds.get_center()]:
			for b in [bounds.end, bounds.get_center(), bounds.position]:
				assert_true(bounds.encloses(ChartRuler.plate(bounds, a, b, 173.0)))
		var line := TacticalMap.visible_dash_segment(bounds.get_center() - Vector2(1000000, 0), bounds.get_center() + Vector2(1000000, 0), bounds, 0.0)
		assert_eq(line.size(), 2)
		assert_near(line[0].x, bounds.position.x, 0.25)
		assert_near(line[1].x, bounds.end.x, 0.25)


func test_reopening_the_same_tool_returns_to_work_beneath_the_observer() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()[0]
	m.select_units([own])
	for mode in [TacticalMap.InteractionMode.PATROL, TacticalMap.InteractionMode.RULER, TacticalMap.InteractionMode.MOVE]:
		var k := KEY_B if mode == TacticalMap.InteractionMode.RULER else KEY_W
		var shift: bool = mode != TacticalMap.InteractionMode.MOVE
		_key(main, k, shift)
		assert_eq(m.interaction_mode, mode)
		var a := Vector2(481, 196)
		if mode != TacticalMap.InteractionMode.MOVE:
			_click(main, a)
		_key(main, KEY_F10)
		assert_true(main._world_full)
		_key(main, k, shift)
		_settle(main)
		assert_true(m.is_visible_in_tree() and m.has_focus(), "pressing a chart tool again in 3D must bring the chart back")
		assert_eq(m.interaction_mode, mode)
		if mode == TacticalMap.InteractionMode.PATROL:
			assert_true(m._patrol_started and m._patrol_corner.is_equal_approx(m.screen_to_world(a)))
		if mode == TacticalMap.InteractionMode.RULER:
			assert_true(m.ruler.waiting_for_end() and m.ruler.start_nm.is_equal_approx(m.screen_to_world(a)))
		_key(main, KEY_ESCAPE)
		assert_eq(m.interaction_mode, TacticalMap.InteractionMode.SELECT)
		m.select_units([own])
	_close(main)
