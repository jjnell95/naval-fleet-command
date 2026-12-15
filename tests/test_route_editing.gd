extends "res://tests/command_case.gd"
## Editing an existing course should change only the route the commander sees.


func _watch() -> Main:
	var main := _open("northern_passage.json")
	_window(main)
	var ship := _own(main, "Northern Light")
	Terrain.clear()
	main.map.select_units([ship])
	main.map.center_on(ship.position)
	main.map.ppn = 8.0
	return main


func _option(items: Array, caption: String) -> Dictionary:
	for row: Dictionary in items:
		if str(row.get("text", "")).begins_with(caption):
			return row
	failures.append("No waypoint menu entry for " + caption)
	return {}


func test_old_waypoint_menu_cannot_clear_a_new_route() -> void:
	var main := _watch()
	var ship := main.map.selected[0]
	var manager := main.simulation.unit_manager
	assert_true(manager.issue_order(ship, Order.move(ship.position + Vector2(9, 4))))
	var menu := CdsMenus.waypoint_items(ship, 0)
	var destination := ship.position + Vector2(32, -11)
	assert_true(manager.issue_order(ship, Order.move(destination)))
	var before := ship.order_generation
	main._run_cds_action(_option(menu, "Clear route").action)
	assert_eq(ship.waypoints, [destination], "the menu cannot change the new course")
	assert_eq(ship.order_generation, before, "no order on stale click")
	menu = CdsMenus.waypoint_items(ship, 0)
	main._run_cds_action(_option(menu, "Clear route").action)
	assert_true(ship.waypoints.is_empty(), "the current route can be cleared")
	_close(main)


func test_moving_or_removing_waypoints_on_a_stopped_ship_keeps_zero_speed() -> void:
	var main := _watch()
	var ship := main.map.selected[0]
	var manager := main.simulation.unit_manager
	var first := ship.position + Vector2(7, -6)
	var last := ship.position + Vector2(14, 2)
	var turn := ship.position + Vector2(5, 6)
	assert_true(manager.issue_order(ship, Order.move(first)))
	assert_true(manager.issue_order(ship, Order.move(last, true)))
	assert_true(manager.issue_order(ship, Order.set_speed(0)))
	main._on_waypoint_move_requested(ship, 0, turn)
	assert_eq(ship.waypoints, [turn, last])
	assert_eq(ship.ordered_speed_kn, 0.0, "editing a leg did not order departure")
	assert_true(manager.issue_order(ship, Order.set_speed(0)))
	main._on_waypoint_delete_requested(ship, 0)
	assert_eq(ship.waypoints, [last])
	assert_eq(ship.ordered_speed_kn, 0.0, "deleting one leg did not order departure")
	_close(main)


func test_patrol_keeps_its_name_and_cannot_silently_turn_into_a_transit() -> void:
	var main := _watch()
	var ship := main.map.selected[0]
	var start := ship.position + Vector2(12, 0)
	var circuit := Order.patrol([start, start + Vector2(12, 0), start + Vector2(6, 10)])
	circuit.station_label = "North triangle"
	assert_true(main.simulation.unit_manager.issue_order(ship, circuit))
	var revised := start + Vector2(5, 12)
	main._on_waypoint_move_requested(ship, 2, revised)
	assert_eq(ship.waypoints[2], revised)
	assert_eq(ship.station_label, "North triangle")
	var old_route := ship.waypoints.duplicate()
	var menu := CdsMenus.waypoint_items(ship, 1)
	assert_true(_option(menu, "Delete").disabled, "a patrol requires at least three corners")
	main._on_waypoint_delete_requested(ship, 1)
	assert_eq(ship.waypoints, old_route)
	assert_true(ship.patrol_active and ship.station_route == old_route, "clearing a patrol must be deliberate")
	_close(main)


func _mouse(chart: TacticalMap, pixel: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.button_index = button
	event.pressed = pressed
	chart._gui_input(event)


func _drag(chart: TacticalMap, a: Vector2, b: Vector2) -> void:
	_mouse(chart, chart.world_to_screen(a), true)
	_mouse(chart, chart.world_to_screen(b), false)


func test_dragging_the_midpoint_inserts_a_turn_and_keeps_both_endpoints() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var a := u.position + Vector2(18, -12)
	var b := u.position + Vector2(48, 12)
	var bend := u.position + Vector2(16, 16)
	var middle := chart.world_to_screen((a + b) * 0.5)
	var manager := main.simulation.unit_manager
	assert_true(manager.issue_order(u, Order.move(a)))
	assert_true(manager.issue_order(u, Order.move(b, true)))
	assert_true(manager.issue_order(u, Order.set_speed(11)))
	assert_eq(chart._insertion_handles(u).size(), 2)
	assert_eq(chart.hover_cursor_shape(middle), Control.CURSOR_DRAG)
	var before := u.order_generation
	_mouse(chart, middle, true)
	assert_true(chart.cancel_interaction_mode())
	_mouse(chart, chart.world_to_screen(bend), false)
	assert_eq(u.order_generation, before, "cancel has no side effects")
	_drag(chart, (a + b) * 0.5, bend)
	assert_eq(u.waypoints, [a, bend, b])
	assert_eq(u.ordered_speed_kn, 11.0)
	assert_eq(chart.selected, [u])
	assert_true(SimClock.paused)
	assert_eq(main.save_engagement("turn", "manual", "Turn"), "")
	assert_eq(main.load_engagement(SaveGame.slot_path("turn")), "")
	assert_eq(main.map.selected[0].waypoints, [a, bend, b], "the revised course survives reload")
	_close(main)


func test_short_leg_menu_inserts_before_the_first_turn_without_leaking_into_point_picks() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var a := u.position + Vector2(4, -1)
	var turn := u.position + Vector2(5, 7)
	assert_true(main.simulation.unit_manager.issue_order(u, Order.move(a)))
	assert_true(chart._insertion_handles(u).is_empty(), "a short leg stays clear")
	var action: Dictionary = _option(CdsMenus.waypoint_items(u, 0), "Insert").action
	var picks := []
	chart.point_picked.connect(func(where: Vector2) -> void: picks.append(where))
	main._run_cds_action(action)
	assert_true(chart.cancel_interaction_mode())
	assert_eq(u.waypoints, [a])
	main._run_cds_action(action)
	_drag(chart, turn, turn)
	assert_eq(u.waypoints, [turn, a])
	assert_true(picks.is_empty())
	assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.SELECT)
	main._run_cds_action(action)
	assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.SELECT, "cannot reopen a stale menu")
	_close(main)


func test_handle_clicks_and_releases_are_bound_to_the_original_course_only() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var manager := main.simulation.unit_manager
	var a := u.position + Vector2(36, -12)
	var b := u.position + Vector2(28, 11)
	var middle := chart.world_to_screen((u.position + a) * 0.5)
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		assert_true(manager.issue_order(u, Order.move(a)))
		_mouse(chart, middle, true, button)
		_mouse(chart, middle, false, button)
		assert_eq(u.waypoints, [a], "the plus is not a transit destination")
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.PICK)
		assert_true(manager.issue_order(u, Order.move(b)))
		_drag(chart, a, a)
		assert_eq(u.waypoints, [b])
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.SELECT)
	assert_true(manager.issue_order(u, Order.move(a)))
	_mouse(chart, middle, true)
	assert_true(manager.issue_order(u, Order.move(b)))
	_mouse(chart, chart.world_to_screen(a), false)
	assert_eq(u.waypoints, [b], "a later command wins even during a drag")
	chart.toggle_layer("routes")
	assert_true(chart._insertion_handles(u).is_empty())
	_close(main)


func test_add_to_the_closing_leg_of_a_patrol_and_reject_too_short_a_corner() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var a := u.position + Vector2(22, -10)
	var b := u.position + Vector2(46, -10)
	var c := u.position + Vector2(46, 12)
	var d := u.position + Vector2(22, 12)
	assert_true(main.simulation.unit_manager.issue_order(u, Order.patrol([a, b, c])))
	var handles := chart._insertion_handles(u)
	assert_eq(handles.keys(), [1, 2, 3], "only the three circuit legs")
	_drag(chart, (c + a) * 0.5, a)
	assert_eq(u.waypoints, [a, b, c])
	_drag(chart, (c + a) * 0.5, d)
	assert_eq(u.waypoints, [a, b, c, d])
	assert_eq(u.station_route, [a, b, c, d], "the named station keeps the turn")
	assert_true(u.patrol_active)
	_close(main)


func test_turn_card_avoids_the_new_course_and_stays_above_the_radio_line() -> void:
	var cursor := Vector2(620, 136)
	var extent := Vector2(298, 86)
	var bounds := Vector2(1280, 400)
	var ends := PackedVector2Array([Vector2(526, 206), Vector2(714, 254)])
	var card := CourseEdit.card_rect(cursor, extent, bounds, ends)
	assert_true(Rect2(Vector2.ZERO, bounds).encloses(card))
	assert_true(card.end.y < cursor.y, "both legs run below the cursor")
	for corner in [Vector2(2, 2), Vector2(1278, 397), Vector2(2, 398), Vector2(1278, 2)]:
		card = CourseEdit.card_rect(corner, extent, bounds, ends)
		assert_true(Rect2(Vector2.ZERO, bounds).encloses(card))
		assert_true(not card.has_point(corner))


func test_full_patrol_and_automatic_routes_do_not_offer_insert_handles() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var circle: Array[Vector2] = []
	for i in 16:
		circle.append(u.position + Vector2.from_angle(TAU * i / 16.0) * 30)
	assert_true(main.simulation.unit_manager.issue_order(u, Order.patrol(circle)))
	assert_true(_option(CdsMenus.waypoint_items(u, 0), "Add corner").disabled)
	assert_true(chart._insertion_handles(u).is_empty())
	main._on_waypoint_delete_requested(u, 3)
	assert_true(not chart._insertion_handles(u).is_empty())
	var menu := CdsMenus.waypoint_items(u, 2)
	var before := u.waypoints.duplicate()
	u.station_mission_id = 42
	assert_true(chart._insertion_handles(u).is_empty())
	for label in ["Add corner", "Clear patrol", "Delete"]:
		assert_true(_option(CdsMenus.waypoint_items(u, 2), label).disabled)
		main._run_cds_action(_option(menu, label).action)
		assert_eq(u.waypoints, before, "an old menu cannot take over a task")
		assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.SELECT)
	_close(main)


func test_turn_pick_rejects_land_and_releases_on_another_selection() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	Terrain.load_from({"terrain": {"land": [{"points_nm": [[4, 4], [4, 6], [6, 6], [6, 4]]}]}})
	var end := Vector2(30, 0)
	assert_true(main.simulation.unit_manager.issue_order(u, Order.move(end)))
	chart.begin_turn_insert(u, 0)
	_drag(chart, Vector2(5, 5), Vector2(5, 5))
	assert_eq(u.waypoints, [end], "an invalid pick does not alter the course")
	assert_eq(chart.interaction_mode, TacticalMap.InteractionMode.PICK)
	chart.select_units([_own(main, "Truxtun")])
	assert_true(chart._insert_pick.is_empty() and chart.interaction_mode == TacticalMap.InteractionMode.SELECT)
	Terrain.clear()
	_close(main)


func test_interrupted_waypoint_and_midpoint_drags_cannot_commit_on_a_late_release() -> void:
	var main := _watch()
	var chart := main.map
	var u := chart.selected[0]
	var a := u.position + Vector2(18, -12)
	var b := u.position + Vector2(48, 12)
	var turn := chart.world_to_screen(u.position + Vector2(16, 16))
	assert_true(main.simulation.unit_manager.issue_order(u, Order.move(a)))
	assert_true(main.simulation.unit_manager.issue_order(u, Order.move(b, true)))
	var before := u.order_generation
	for point: Vector2 in [a, (a + b) * 0.5]:
		for cancelled in [false, true]:
			_mouse(chart, chart.world_to_screen(point), true)
			assert_eq(chart._drag_mode, TacticalMap.DragMode.WAYPOINT)
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.position = turn
			chart._gui_input(motion)
			assert_true(chart._drag_moved)
			if cancelled:
				var release := InputEventMouseButton.new()
				release.button_index = MOUSE_BUTTON_LEFT
				release.position = turn
				release.canceled = true
				chart._gui_input(release)
			else:
				motion.button_mask = 0
				chart._gui_input(motion)
			assert_eq(chart._drag_mode, TacticalMap.DragMode.NONE)
			assert_true(chart._drag_leg.is_empty())
			_mouse(chart, turn, false)
			assert_eq(u.order_generation, before)
			assert_eq(u.waypoints, [a, b])
	_close(main)
