extends "res://tests/command_case.gd"


func _base(side := "BLUE") -> Unit:
	var unit := Unit.new()
	unit.spec = DataDB.platform("usn_cvn_nimitz")
	unit.callsign = "USS Dwight D. Eisenhower (CVN 69)"
	unit.faction = side
	unit.health = unit.spec.health
	return unit


func _aircraft(base: Unit, name: String, state: Unit.FlightState, seconds: float) -> Unit:
	var a := Unit.new()
	a.spec = DataDB.platform("usn_fighter_f35c")
	a.faction = base.faction
	a.home = base
	a.health = a.spec.health
	a.fuel_s = a.spec.endurance_s
	a.callsign = name
	a.flight_state = state
	a.state_timer_s = seconds
	return a


func test_display_groups_only_our_current_deck_cycles_and_uses_the_earliest_timer() -> void:
	var manager := UnitManager.new()
	var base := _base()
	manager.add_unit(base)
	var slow := _aircraft(base, "Second", Unit.FlightState.LAUNCHING, 61.0)
	var first := _aircraft(base, "First", Unit.FlightState.LAUNCHING, 41.25)
	var final := _aircraft(base, "Third", Unit.FlightState.RECOVERING, 0.0)
	var idle := _aircraft(base, "Ready", Unit.FlightState.STOWED, 0)
	var reserve := _aircraft(base, "Reserve", Unit.FlightState.RESERVE, 3600.1)
	var servicing := _aircraft(base, "Fourth", Unit.FlightState.TURNAROUND, 160.1)
	var other := _base("RED")
	other.ready_alert = 4
	for u: Unit in [slow, first, final, idle, reserve, servicing, other, _aircraft(other, "Hidden", Unit.FlightState.LAUNCHING, 8.0)]:
		manager.add_unit(u)
	var lines := AirWatch.lines(manager, null, "BLUE")
	assert_eq(lines.size(), 3)
	assert_eq(lines[0].value, "00:42", "round up until the step that releases the aircraft")
	assert_eq(lines[0].units, [base], "a queued launch selects the base")
	assert_true(lines[0].summary.contains("First +1") and lines[0].code == "LAUNCH")
	assert_eq(lines[1].value, "CLOSING", "the end of the deck cycle is not a landing")
	assert_eq(lines[1].units, [final])
	assert_eq(lines[2].value, "02:41")
	assert_eq(FlightSchedule.event_for(reserve, "BLUE").remaining(), "1:00:01")
	base.fire = AviationManager.DECK_FIRE_LIMIT
	var held := AirWatch.lines(manager, null, "BLUE")
	assert_eq(held[0].value, "HOLD")
	assert_true(held[0].warn and held[0].detail.to_lower().contains("fire"))
	assert_eq(held[2].value, "HOLD")
	assert_eq(FlightSchedule.event_for(reserve, "BLUE").remaining(), "1:00:01")
	assert_eq(first.state_timer_s, 41.25, "the display never changes a timer")
	base.fire = 0.0
	first.alive = false
	assert_eq(AirWatch.lines(manager, null, "BLUE")[0].value, "01:01")
	base.alive = false
	assert_true(AirWatch.lines(manager, null, "BLUE").is_empty())
	manager.clear()
	manager.free()


func test_alert_size_is_a_request_and_a_closed_deck_cannot_advertise_readiness() -> void:
	var manager := UnitManager.new()
	var base := _base()
	base.ready_alert = 4
	manager.add_unit(base)
	var alert: Dictionary = AirWatch.lines(manager, null, "BLUE")[0]
	assert_eq(alert.value, "4 ordered")
	assert_true(not alert.text.contains("ready"))
	base.fire = AviationManager.DECK_FIRE_LIMIT
	alert = AirWatch.lines(manager, null, "BLUE")[0]
	assert_eq(alert.value, "HOLD")
	assert_true(alert.warn and alert.detail.to_lower().contains("fire"))
	# Long names remain available on hover even in the narrow panel.
	var name := "Long exercise callsign ".repeat(8)
	var font := UITheme.body_font()
	var clipped := AirWatch._fit(font, name, 135.0)
	assert_true(clipped.ends_with("…"))
	assert_true(font.get_string_size(clipped, HORIZONTAL_ALIGNMENT_LEFT, -1, AirWatch.TEXT_SIZE).x <= 135.0)
	manager.free()


func test_inbound_group_uses_the_destination_and_lowest_fuel() -> void:
	var manager := UnitManager.new()
	var home := _base()
	var alternate := _base()
	alternate.callsign = "USS George Washington (CVN 73)"
	var full := _aircraft(home, "First", Unit.FlightState.AIRBORNE, 0)
	var low := _aircraft(home, "Low", Unit.FlightState.AIRBORNE, 0)
	low.fuel_s = 0.22 * low.spec.endurance_s
	for a: Unit in [full, low]:
		a.returning = true
		a.recovery_base = alternate
		manager.add_unit(a)
	var lines := AirWatch.lines(manager, null, "BLUE")
	assert_eq(lines.size(), 1)
	assert_eq(lines[0].code, "INBOUND")
	assert_eq(lines[0].value, "Fuel 22%")
	assert_true(lines[0].warn and lines[0].summary.contains("George Washington"))
	assert_eq(lines[0].units, [low, full])
	low.returning = false
	full.returning = false
	assert_true(AirWatch.lines(manager, null, "BLUE").is_empty())
	manager.clear()
	manager.free()


func _button(map: TacticalMap, point: Vector2, which: MouseButton, canceled := false) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = point
		e.button_index = which
		e.pressed = pressed
		e.canceled = canceled
		map._handle_mouse_button(e)


func test_every_row_is_reachable_and_the_header_does_not_send_orders_or_zoom_the_chart() -> void:
	var m := TacticalMap.new()
	m.unit_manager = UnitManager.new()
	m.size = Vector2(900, 392)
	for i in 19:
		var base := _base()
		base.callsign = "Deck %02d" % i
		base.ready_alert = 2
		base.position = Vector2(25, i)
		m.unit_manager.add_unit(base)
	m.select_units([m.unit_manager.units[0]])
	var watch := m.air_watch
	var entries := m.air_board_lines()
	var initial := m.chart_view()
	var moves := []
	m.move_order_requested.connect(func(at: Vector2, _append: bool) -> void: moves.append(at))
	watch.layout(entries, m.size)
	assert_true(watch.pages > 1)
	var seen := []
	for i in watch.pages:
		assert_eq(watch.page, i)
		assert_true(Rect2(Vector2.ZERO, m.size).encloses(watch.box))
		for row: Dictionary in watch.rows:
			assert_true(watch.box.encloses(row.rect))
			seen.append(row.units[0])
		_button(m, watch.next.get_center(), MOUSE_BUTTON_LEFT)
		watch.layout(entries, m.size)
	assert_eq(seen, m.unit_manager.units, "no eighth-line cut-off")
	assert_eq(watch.page, 0)
	_button(m, watch.previous.get_center(), MOUSE_BUTTON_LEFT, true)
	assert_eq(watch.page, 0)
	_button(m, watch.previous.get_center(), MOUSE_BUTTON_LEFT)
	assert_eq(watch.page, watch.pages - 1)
	watch.layout(entries, m.size)
	_button(m, watch.rows[0].rect.get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(watch.page, 0)
	var button := watch.fold_button.get_center()
	_button(m, button, MOUSE_BUTTON_LEFT)
	watch.layout(entries, m.size)
	assert_true(watch.folded and watch.rows.is_empty())
	assert_eq(watch.box.size.y, float(AirWatch.HEADER_H))
	_button(m, watch.box.get_center(), MOUSE_BUTTON_RIGHT)
	assert_eq(m.chart_view(), initial)
	assert_true(moves.is_empty())
	assert_eq(watch.fold_button.get_center(), button)
	_button(m, button, MOUSE_BUTTON_LEFT)
	watch.layout(entries, m.size)
	assert_true(not watch.folded and not watch.rows.is_empty())
	watch.page = watch.pages - 1
	watch.layout(entries.slice(0, 2), m.size)
	assert_eq(watch.page, 0, "an empty last page disappears")
	m.reset_presentation()
	assert_true(not watch.box.has_area() and watch.rows.is_empty())
	m.unit_manager.free()
	m.free()


func test_right_click_locates_a_real_launch_without_replacing_a_group_or_moving_it() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var own := m._own_units()
	m.select_units([own[1], own[2]])
	var old_selection := m.selected.duplicate()
	var lead_route := own[1].waypoints.duplicate()
	var deck := own[0]
	assert_true(m.unit_manager.issue_order(deck, Order.launch_aircraft()))
	m.center_on(Vector2(-40, 28))
	var view := m.chart_view()
	var watch := m.air_watch
	watch.layout(m.air_board_lines(), m.size)
	assert_eq(watch.rows.size(), 1)
	var p: Vector2 = watch.rows[0].rect.get_center()
	assert_eq(m.hover_cursor_shape(p), Control.CURSOR_POINTING_HAND)
	assert_true(m._get_tooltip(p).contains("Departure in"))
	m._mouse_inside = true
	m._mouse = p
	assert_true(m.group_course_at_pointer() == null)
	_click(main, m.get_global_transform_with_canvas() * p, MOUSE_BUTTON_RIGHT)
	assert_eq(m.selected, old_selection)
	assert_eq(own[1].waypoints, lead_route)
	assert_eq(m.center_nm, deck.position)
	assert_true(m.can_revisit_chart_view())
	m.revisit_chart_view()
	assert_eq(m.chart_view(), view)
	_click(main, m.get_global_transform_with_canvas() * p)
	assert_eq(m.selected, [deck], "clicking the row selects the launching ship")
	assert_true(SimClock.paused)
	m.set_move_mode(true)
	assert_true(not m._air_board_at(p))
	_close(main)


func test_paged_deck_cycles_match_the_full_board_after_resizing_and_reloading() -> void:
	var chart := TacticalMap.new()
	var manager := UnitManager.new()
	chart.unit_manager = manager
	var watch := chart.air_watch
	for i in AirWatch.MAX_ROWS + 3:
		var deck := _base()
		deck.callsign = "Deck %02d" % i
		if i == AirWatch.MAX_ROWS:
			deck.fire = AviationManager.DECK_FIRE_LIMIT
		manager.add_unit(deck)
		manager.add_unit(_aircraft(deck, "Launch %02d" % i, Unit.FlightState.LAUNCHING, 45))
	var host := _base()
	host.ready_alert = 2
	manager.add_unit(host)
	var spare := _aircraft(host, "Reserve Twelve", Unit.FlightState.STOWED, 0)
	manager.add_unit(spare)
	var returning := _aircraft(host, "Inbound Seven", Unit.FlightState.AIRBORNE, 0)
	returning.returning = true
	returning.recovery_base = host
	returning.fuel_s = 0.1 * returning.spec.endurance_s
	manager.add_unit(returning)

	var full := chart.air_board_lines()
	var deferred := chart._plot_air_board_lines()
	assert_eq(full.size(), AirWatch.MAX_ROWS + 5, "one launch per deck, one return and one alert")
	assert_true(not deferred[0].has("text"), "defer text until a group is on the visible page")
	var reference := AirWatch.new()
	for extent: Vector2 in [Vector2(900, 300), Vector2(1600, 900)]:
		reference.layout(full, extent)
		for page in reference.pages:
			reference.page = page
			watch.page = page
			reference.layout(full, extent)
			watch.layout(deferred, extent)
			assert_eq(watch.warnings, 2, "off-page low fuel and deck closure both count")
			assert_eq(watch.pages, reference.pages)
			assert_eq(watch.rows, reference.rows, "same text, targets and geometry on every page")
			assert_true(watch.rows.size() <= AirWatch.MAX_ROWS)
	watch.folded = true
	watch.layout(deferred, Vector2(900, 300))
	assert_true(watch.rows.is_empty() and watch.warnings == 2)

	spare.flight_state = Unit.FlightState.LAUNCHING
	spare.state_timer_s = 3.5
	chart.reset_presentation()
	watch.page = 1
	watch.layout(chart._plot_air_board_lines(), Vector2(1600, 900))
	assert_eq(watch.count, full.size() + 1)
	assert_true(watch.rows.any(func(row: Dictionary) -> bool:
		return row.get("flight") == spare and row.summary.contains("Reserve Twelve") and row.units == [host] and row.value == "00:04"))
	spare.flight_state = Unit.FlightState.STOWED
	assert_eq(chart.air_board_lines(), full)
	manager.clear()
	chart.free()
	manager.free()
