extends "res://tests/command_case.gd"


func _flight() -> Unit:
	var jet := Unit.new()
	jet.spec = DataDB.platform("usn_fighter_f35c")
	jet.faction = "BLUE"
	jet.callsign = "Flight"
	jet.health = jet.spec.health
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.position = Vector2(2, 4)
	return jet


func test_preview_counts_recovering_and_refuelling_orders_before_clicking() -> void:
	var main := _open("northern_passage.json")
	var chart := main.map
	var hull := chart._own_units()[0]
	var rtb := _flight()
	var receiver := _flight()
	var tanker := _flight()
	var clear := _flight()
	rtb.returning = true
	receiver.tanking_on = tanker
	chart.select_units([hull, rtb, receiver, clear])
	var pos := Vector2(6, 7)
	var searches := Terrain.sea_route_searches
	var course := chart._move_acceptance(pos)
	assert_eq(course.total, 4)
	assert_eq(course.accepted, 2)
	assert_eq(course.candidates, [hull, clear])
	assert_true(course.title(false).contains("2 of 4"))
	assert_true(course.title(true).contains("Add waypoint"))
	assert_true(course.notes()[0].contains("1 returning") and course.notes()[0].contains("1 refuelling"))
	assert_eq(Terrain.sea_route_searches, searches, "hover must not trigger pathfinding")
	assert_true(chart.request_move(pos, false))
	assert_eq(hull.waypoints[-1], pos)
	assert_eq(clear.waypoints[-1], pos)
	assert_true(rtb.waypoints.is_empty() and receiver.waypoints.is_empty())
	assert_true(rtb.returning and receiver.tanking_on == tanker)
	assert_eq(chart.selected, [hull, rtb, receiver, clear])
	chart.select_units([rtb])
	assert_true(chart._move_acceptance(pos).title(false).contains("returning"))
	assert_true(not chart.request_move(pos, false))
	chart.select_units([receiver])
	assert_true(chart._move_acceptance(pos).title(false).contains("refuelling"))
	_close(main)


func test_course_counts_use_the_commanders_outbox_without_contacting_the_boat() -> void:
	var main := _open("northern_passage.json")
	var chart := main.map
	var hull := chart._own_units()[0]
	var boat := Unit.new()
	boat.spec = DataDB.platform("usn_ssn_virginia")
	boat.faction = "BLUE"
	boat.position = Vector2(2, 3)
	boat.depth_m = 120.0
	boat.health = boat.spec.health
	chart.unit_manager.add_unit(boat)
	chart.unit_manager.configure_submarine_comms("BLUE", true)
	chart.select_units([hull, boat])
	var target := Vector2(6, 7)
	var info := chart._move_acceptance(target)
	assert_eq(info.accepted, 2)
	assert_eq(info.waiting, 1)
	assert_true(info.notes()[0].contains("1 now") and info.notes()[0].contains("1 at check-in"))
	assert_true(boat.comms_pending.is_empty(), "looking does not send an order")
	assert_true(chart.request_move(target, false))
	assert_eq(boat.comms_pending.size(), 1)
	assert_true(boat.waypoints.is_empty())
	assert_eq(hull.waypoints[-1], target)
	for i in range(1, SubmarineComms.MAX_PENDING):
		assert_true(chart.unit_manager.issue_order(boat, Order.move(target, true)))
	var full := chart._move_acceptance(target)
	assert_eq(full.accepted, 1)
	assert_eq(full.queue_full, 1)
	assert_eq(full.waiting, 0)
	assert_true(full.notes()[0].contains("full"))
	chart.select_units([boat])
	assert_true(not chart.request_move(target, true))
	assert_eq(boat.comms_pending.size(), SubmarineComms.MAX_PENDING)
	chart.unit_manager.configure_submarine_comms("BLUE", false)
	assert_eq(chart._move_acceptance(target).accepted, 1)
	_close(main)


func test_a_mixed_group_cannot_send_a_ship_to_land_beyond_the_coastline_polygons() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var ship := chart._own_units()[0]
	var jet := _flight()
	chart.unit_manager.add_unit(jet)
	var target := Vector2.INF
	# Find actual land on the relief raster outside the scenario polygons.
	for y in range(-165, -465, -8):
		for x in range(-240, 240, 8):
			var point := Vector2(x, y)
			if not Terrain.is_land(point) and chart._chart_land_at(point):
				target = point
				break
		if target.is_finite():
			break
	assert_true(target.is_finite(), "need land drawn beyond the clipped polygons")
	if target.is_finite():
		assert_true(chart.unit_manager.issue_order(ship, Order.move(Vector2(3, 4))))
		assert_true(chart.unit_manager.issue_order(ship, Order.move(Vector2(5, 3), true)))
		var before := ship.waypoints.duplicate()
		for group: Array in [[ship, jet], [jet, ship]]:
			chart.select_units(group)
			var info := chart._move_acceptance(target)
			assert_eq(info.accepted, 1)
			assert_eq(info.ashore, 1)
			assert_true(info.notes()[0].contains("open water"))
			assert_true(chart.request_move(target, false))
			assert_eq(ship.waypoints, before, "the ship keeps its previous course")
			assert_eq(jet.waypoints[-1], target, "an aircraft can still go there")
			assert_eq(chart.selected, group)
			var message := main.radio.latest_text
			assert_true(message.contains("Making for the ordered position") and message.contains("1 order accepted / 1 refused"), message)
			assert_true(message.contains(ship.callsign + ": destination is ashore"), message)
			assert_true(not message.contains("Routing round the coast"), "no detour announcement for a ship that refused")
	_close(main)


func test_group_course_prompt_fits_and_yields_to_symbols_menus_and_chart_tools() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var bar := main.command_bar
	var own := chart._own_units()
	var rtb := _flight()
	rtb.returning = true
	chart.select_units([own[0], own[1], rtb])
	for dims in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		main.get_window().size = dims
		for percent in [100, 125]:
			InterfaceScale.apply(main.get_window(), percent, false)
			_settle(main)
			chart._mouse_inside = true
			chart._mouse = chart.size * Vector2(0.22, 0.15)
			bar.refresh()
			_settle(main)
			var label := bar._hint
			var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			assert_true(width + label.get_theme_stylebox("normal").get_minimum_size().x <= label.size.x, label.text)
			assert_true(label.tooltip_text.contains("2 of 3") and label.tooltip_text.contains("1 returning"), label.tooltip_text)
			assert_true(label.text.contains("2 of 3") or label.text.contains("2/3"))
			chart._mouse = chart.world_to_screen(own[0].position)
			assert_true(chart.group_course_at_pointer() == null, "a right-click on the ship opens its menu")
	chart._mouse = chart.size * Vector2(0.22, 0.15)
	chart.menu_open = true
	assert_true(chart.group_course_at_pointer() == null)
	chart.menu_open = false
	chart.set_move_mode(true)
	assert_true(chart.group_course_at_pointer() == null)
	bar.refresh()
	assert_true(bar._hint.tooltip_text.contains("Shift-click"))
	_close(main)


func test_group_hint_changes_with_the_pointer_before_the_next_clock_refresh() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var bar := main.command_bar
	var own := chart._own_units()
	chart.select_units([own[0], own[1]])
	chart._mouse_inside = true
	var water := chart.size * Vector2(0.22, 0.15)
	chart._mouse = water
	bar.refresh()
	assert_true(bar._hint.tooltip_text.contains("order a course"), bar._hint.tooltip_text)
	# Move from open water to the group immediately after the strip's timed update.
	bar._refresh = 0.0
	var motion := InputEventMouseMotion.new()
	motion.position = chart.world_to_screen(own[0].position)
	chart._handle_mouse_motion(motion)
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.text.contains("Right-click") and bar._hint.text.contains("orders"), bar._hint.text)
	motion.position = water
	chart._handle_mouse_motion(motion)
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.tooltip_text.contains("order a course"), bar._hint.tooltip_text)
	chart._mouse_inside = false
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.text.contains("orders"), bar._hint.text)
	assert_eq(chart.selected, [own[0], own[1]])
	_close(main)

func test_selection_changes_refresh_orders_before_the_next_clock_update() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var bar := main.command_bar
	var own := chart._own_units()
	chart._mouse_inside = true
	chart._mouse = chart.size * Vector2(0.22, 0.15)
	chart.select_units([own[0], own[1]])
	bar.refresh()
	bar._refresh = 0.0
	var rtb := _flight()
	rtb.returning = true
	chart.select_units([own[0], rtb])
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.tooltip_text.contains("1 returning"), bar._hint.tooltip_text)
	chart.select_units([own[0]])
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.tooltip_text.contains(own[0].callsign), bar._hint.tooltip_text)
	chart.select_units([])
	bar._process(1.0 / 120.0)
	assert_true(bar._hint.tooltip_text.contains("Click a platform"), bar._hint.tooltip_text)
	assert_true(bar.buttons["weapon_control"].disabled)
	assert_true(bar.buttons["open_defence"].disabled)
	_close(main)
