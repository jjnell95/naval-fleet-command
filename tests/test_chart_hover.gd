extends "res://tests/command_case.gd"


func test_friendly_pointer_positions_preserve_roster_order_and_expire_with_the_view() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var units := m._own_units()
	m.ppn = 0.7
	m.center_nm = units[0].position
	m._begin_plot_draw()
	var sample := ChartHover.new()
	sample.begin(m)
	for u: Unit in units:
		sample.add(u, m.world_to_screen(SubmarineComms.reported_position(u)))
	assert_true(sample.matches(m))
	for i in 40:
		var at := m.size * 0.5 + Vector2(i - 20, 2)
		var expected: Array[Unit] = []
		for u: Unit in units:
			if m.world_to_screen(SubmarineComms.reported_position(u)).distance_to(at) <= TacticalMap.CLICK_RADIUS_PX:
				expected.append(u)
		assert_eq(sample.near(at), expected, "all the same candidates in the same order")
	m.offset_right -= 7
	assert_true(not sample.matches(m))
	m.offset_right += 7
	assert_true(sample.matches(m))
	m.ppn *= 2
	assert_true(not sample.matches(m))
	m.ppn /= 2
	m.center_nm += Vector2.RIGHT
	assert_true(not sample.matches(m))
	m.center_nm -= Vector2.RIGHT
	SimClock.sim_time += 1.0
	assert_true(not sample.matches(m))
	SimClock.sim_time -= 1.0
	_close(main)


func test_pointer_sample_ignores_a_departed_ship_and_clears_on_a_new_plot() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var units := m._own_units()
	var sample := ChartHover.new()
	m._begin_plot_draw()
	sample.begin(m)
	sample.groups = {units[0]: units}
	sample.add(units[0], Vector2.ZERO)
	sample.add(units[1], Vector2.ZERO)
	sample.routes.append(units[1])
	assert_eq(sample.near(Vector2.ZERO), [units[0], units[1]])
	units[0].alive = false
	assert_eq(sample.near(Vector2.ZERO), [units[1]])
	sample.begin(m)
	assert_true(sample.groups.is_empty() and sample.routes.is_empty() and sample.near(Vector2.ZERO).is_empty())
	sample.clear()
	assert_true(not sample.matches(m))
	_close(main)


func test_pointer_respects_filters_and_expired_reports_before_the_next_draw() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	var sample := ChartHover.new()
	m._begin_plot_draw()
	sample.begin(m)
	var at := Vector2(277, 251)
	var t := Track.new()
	t.position = m.screen_to_world(at)
	t.identity = "NEUTRAL"
	sample.reports.append(t)
	m.show_neutrals = true
	assert_eq(m._track_at(at, sample), t)
	assert_eq(m._symbols_at_click(at, true, sample), [t])
	assert_true(m._track_at(at) != t, "a display sample is never the source for a click")
	m.show_neutrals = false
	assert_eq(m._track_at(at, sample), null)
	assert_true(m._symbols_at_click(at, true, sample).is_empty())
	m.show_neutrals = true
	t.status = Track.Status.LOST
	assert_eq(m._track_at(at, sample), null)
	assert_true(m._symbols_at_click(at, true, sample).is_empty())
	t.status = Track.Status.ACTIVE
	t.confirmed_destroyed = true
	assert_eq(m._track_at(at, sample), null)
	assert_true(m._symbols_at_click(at, true, sample).is_empty())
	sample.clear()
	assert_true(sample.reports.is_empty())
	_close(main)


func test_buoy_hover_matches_the_live_friendly_listeners_in_the_world_view() -> void:
	var main := _open("training_asw.json")
	_window(main)
	var m := main.map
	var a := main.simulation.unit_manager.units[0]
	var before := a.order_generation
	assert_true(main.simulation.unit_manager.issue_order(a, Order.deploy_sonobuoy()))
	assert_eq(a.order_generation, before)
	var b := m.aviation_manager.sonobuoys[0]
	var at := m.world_to_screen(b.position)
	var text := " ".join(m.buoy_hover_lines(at))
	assert_true(text.contains("%d m" % roundi(b.hydrophone_depth_m)) and text.contains("30:00 remaining"), text)
	assert_eq(m._symbol_at(at), a, "dropping a buoy does not steal the aircraft selection")
	var overlap := " ".join(m._friendly_hover_lines(a, at))
	assert_true(overlap.contains(a.callsign) and overlap.contains(text), overlap)
	assert_true(m.buoy_hover_lines(at + Vector2(20, 0)).is_empty())
	b.faction = "RED"
	assert_true(m.buoy_hover_lines(at).is_empty())
	assert_true(not " ".join(m._friendly_hover_lines(a, at)).contains(text))
	b.faction = "BLUE"
	b.expires_at = SimClock.sim_time
	assert_true(m.buoy_hover_lines(at).is_empty(), "the deck cycle has not run yet")
	assert_true(not " ".join(m._friendly_hover_lines(a, at)).contains(text))
	assert_true(WorldPresentation.buoy_entries(m.aviation_manager, "BLUE", SimClock.sim_time).is_empty())
	_close(main)


func test_coordinates_and_cards_pass_pointer_input_through_and_only_light_gestures_skip_the_plot() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var m := main.map
	assert_true(m._pointer_only())
	assert_true(m._coordinates.show_behind_parent and not m._cursor.show_behind_parent)
	assert_true(m._grid.show_behind_parent and m._grid.get_index() < m._coordinates.get_index(), "a grid line must pass behind the coordinate plate")
	for layer in [m._grid, m._coordinates, m._cursor]:
		assert_eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(layer.focus_mode, Control.FOCUS_NONE)
	for mode in [TacticalMap.DragMode.BOX, TacticalMap.DragMode.ZOOM, TacticalMap.DragMode.RULER]:
		m._drag_mode = mode
		assert_true(m._pointer_only())
	for mode in [TacticalMap.DragMode.PAN, TacticalMap.DragMode.STATION, TacticalMap.DragMode.ESCORT, TacticalMap.DragMode.WAYPOINT]:
		m._drag_mode = mode
		assert_true(not m._pointer_only())
	m._drag_mode = TacticalMap.DragMode.NONE
	m.range_circle = TacticalMap.RangeCircle.ARMED
	assert_true(not m._pointer_only())
	m.range_circle = TacticalMap.RangeCircle.FIXED
	assert_true(m._pointer_only())
	m._clear_range_circle()
	for tool in [TacticalMap.InteractionMode.MOVE, TacticalMap.InteractionMode.PATROL, TacticalMap.InteractionMode.PICK]:
		m.interaction_mode = tool
		assert_true(not m._pointer_only())
	m.interaction_mode = TacticalMap.InteractionMode.SELECT
	_close(main)
