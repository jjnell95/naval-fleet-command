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


func _button(main: Main, at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.alt_pressed = alt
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
