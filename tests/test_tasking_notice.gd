extends "res://tests/command_case.gd"
## A dispatch belongs to the command that received it. The notice is a
## shortcut to dated orders and to the position as announced.


func _open_relay() -> Main:
	var main := _open("lifeline_01_marianas.json")
	_window(main)
	SimClock.set_speed_index(3)
	main.simulation.director.tick(401.0)
	main.map.tasking_notice.layout(main.map)
	return main


func test_revised_gate_is_locatable_without_changing_the_hook_or_sending_a_course() -> void:
	var main := _open_relay()
	var map := main.map
	var mm := main.simulation.mission_manager
	var order := map.tasking_notice
	var relay := mm.objective("relay")
	assert_eq(SimClock.speed_index, 0)
	assert_eq(order.total, 1)
	assert_eq(order.seen, 0)
	assert_true(order.box.has_area() and order.locate.has_area())
	assert_eq(order.point, relay.center)
	var log: Dictionary = main.status_boards._messages.front()
	assert_true(str(log.line).contains("Race control moved Relay Gate"))
	assert_eq(log.get("position"), order.point)
	assert_true(order.tooltip(order.box.get_center()).contains("Relay Gate"))
	var group: Array = map.selected.duplicate()
	var zoom := map.ppn
	var sent := mm.orders_given
	var here := map.center_nm
	var at := map.global_position + order.box.get_center()
	assert_eq(map.hover_cursor_shape(order.box.get_center()), Control.CURSOR_POINTING_HAND)
	_click(main, at, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(map.ppn, zoom)
	_click(main, at, MOUSE_BUTTON_RIGHT)
	assert_eq(map.selected, group)
	assert_eq(mm.orders_given, sent)
	assert_eq(map.ppn, zoom)
	assert_true(map.world_to_screen(relay.center).distance_to(map.unobstructed_chart_rect().get_center()) < 1.0)
	assert_true(here != map.center_nm and SimClock.paused)
	assert_eq(order.seen, 0, "locating does not dismiss the orders")
	_click(main, map.global_position + order.dismiss.get_center())
	assert_eq(order.seen, 1)
	assert_true(not order.box.has_area())
	assert_eq(map.selected, group)
	assert_eq(mm.orders_given, sent)
	_key(main, KEY_F1)
	assert_true(main._briefing.visible)
	assert_true(main._briefing._body.get_parsed_text().contains(mm.tasking_updates.back().text))
	_close(main)


func test_read_and_unread_orders_survive_saves_and_legacy_history_stays_quiet() -> void:
	var main := _open_relay()
	var order := main.map.tasking_notice
	var at := order.point
	assert_eq(main.save_engagement("changed", "manual", "Changed"), "")
	order.acknowledge()
	assert_eq(main.load_engagement(SaveGame.slot_path("changed")), "")
	_window(main)
	order.layout(main.map)
	assert_eq(order.point, at)
	assert_eq(order.seen, 0)
	assert_eq(order.total, 1)
	assert_true(order.box.has_area())
	_click(main, main.map.global_position + order.box.get_center())
	assert_true(main._briefing.visible and SimClock.paused)
	assert_eq(order.seen, 1)
	assert_true(not order.box.has_area())
	_key(main, KEY_F1)
	assert_true(not main._briefing.visible and SimClock.paused)
	assert_eq(main.save_engagement("read", "manual", "Read"), "")
	order.reset()
	assert_eq(main.load_engagement(SaveGame.slot_path("read")), "")
	order.layout(main.map)
	assert_eq(order.seen, 1)
	assert_true(not order.box.has_area())
	var older := main._capture_presentation()
	older.erase("orders_seen")
	order.reset()
	main._restore_presentation(older)
	assert_eq(order.seen, 1)
	assert_eq(main.simulation.mission_manager.tasking_updates.size(), 1)
	main.start_scenario(SCENARIOS + "northern_passage.json")
	assert_eq(order.total, 0)
	_close(main)


func test_multiple_updates_do_not_send_an_order_under_the_notice() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var mm := main.simulation.mission_manager
	var map := main.map
	var order := map.tasking_notice
	mm.apply_update({}, 1.0, "New gate", true, Vector2(20, 24))
	mm.apply_update({}, 2.0, "All ships report in.")
	order.layout(map)
	assert_eq(order.total - order.seen, 2)
	assert_true(not order.locate.has_area() and not order.point.is_finite())
	var group: Array = map.selected.duplicate()
	var here := map.center_nm
	var sent := mm.orders_given
	_click(main, map.global_position + order.box.get_center(), MOUSE_BUTTON_RIGHT)
	assert_eq(map.selected, group)
	assert_eq(map.center_nm, here)
	assert_eq(mm.orders_given, sent)
	map.show_key = true
	order.layout(map)
	assert_true(not order.box.has_area())
	map.show_key = false
	map.overlay_covered = true
	order.layout(map)
	assert_true(not order.box.has_area())
	map.overlay_covered = false
	order.layout(map)
	assert_true(order.box.has_area())
	_key(main, KEY_F1)
	assert_true(main._briefing.visible and not order.box.has_area())
	assert_eq(order.seen, 2)
	var body := main._briefing._body.get_parsed_text()
	assert_true(body.find("All ships report in.") < body.find("New gate"))
	assert_eq(body.count("LOCATE"), 1)
	main._briefing._body.meta_clicked.emit("order-1")
	main._briefing._body.meta_clicked.emit("order-9")
	assert_true(main._briefing.visible, "a missing or unlocated message cannot move the chart")
	main._briefing._body.meta_clicked.emit("order-0")
	assert_true(not main._briefing.visible)
	assert_true(map.world_to_screen(Vector2(20, 24)).distance_to(map.unobstructed_chart_rect().get_center()) < 1.0)
	assert_eq(group, map.selected)
	assert_eq(mm.orders_given, sent)
	_close(main)


func test_unannounced_changes_never_raise_a_notice_or_slow_the_watch() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	SimClock.set_speed_index(3)
	main.simulation.mission_manager.apply_update({}, 50)
	main.map.tasking_notice.layout(main.map)
	assert_true(not main.map.tasking_notice.box.has_area())
	assert_eq(SimClock.speed_index, 3)
	_close(main)


func test_new_task_can_point_at_an_announced_station_but_never_at_hidden_units() -> void:
	var main := _open_relay()
	var mm := main.simulation.mission_manager
	var tasks := [{"type": "reach_area", "id": "first", "center_nm": [0, 21], "radius_nm": 2}]
	assert_eq(mm.apply_update({"add": tasks}, 402, "New circle"), Vector2(0, 21))
	var closed := {"type": "hold_area", "id": "later", "center_nm": [43, 3], "radius_nm": 5, "after": ["first"]}
	assert_eq(mm.apply_update({"add": [closed]}, 405, "Later orders"), Vector2.INF)
	var hold := {"type": "hold_area", "id": "hold", "center_nm": [7, 8], "radius_nm": 1}
	assert_eq(mm.apply_update({"add": [hold]}, 407, "Quoted position", true, Vector2(6, 4)), Vector2(6, 4))
	var rival: Unit
	for u: Unit in main.simulation.unit_manager.units:
		if u.faction != mm.player_faction and u.spec.domain == "surface":
			rival = u
			break
	assert_true(rival != null)
	if rival != null:
		rival.awaiting_rescue = 4
		var other := {"type": "people_rescued", "id": "other", "callsigns": [rival.callsign], "count": 4}
		assert_eq(mm.apply_update({"add": [other]}, 410, "No location"), Vector2.INF)
		assert_true(not mm.tasking_updates.back().has("position"))
	_close(main)
