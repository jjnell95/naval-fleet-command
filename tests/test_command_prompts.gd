extends "res://tests/command_case.gd"


func _check(bar: CommandBar, context: String, must: Array) -> void:
	bar.refresh()
	var hint := bar._hint
	var font := hint.get_theme_font("font")
	var width := font.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
	var available := hint.size.x - hint.get_theme_stylebox("normal").get_minimum_size().x
	var note := "%s [%s] %.0f px in %.0f" % [context, hint.text, width, available]
	assert_true(hint.is_visible_in_tree() and not hint.text.is_empty() and width <= available, note)
	for word: String in must:
		assert_true(hint.text.to_lower().contains(word), note + " needs " + word)
	assert_true(not hint.tooltip_text.is_empty(), "long prompt on hover")


func test_active_tasks_and_their_exit_keys_fit_with_saved_groups_and_a_watch_clock() -> void:
	var main := _open("northern_passage.json")
	var bar := main.command_bar
	var m := main.map
	bar.options_label = "CUSTOM 60×"
	bar.display.unread_alerts = 99
	SimClock.set_speed_index(SimClock.speeds().size() - 1)
	var own := m._own_units()
	assert_true(main.simulation.unit_manager.issue_order(own[0], Order.move(own[0].position + Vector2(15, 4))))
	assert_true(bar._hint.mouse_filter != Control.MOUSE_FILTER_IGNORE)
	m.select_units(own)
	for number in range(1, 10):
		main._store_control_group(number)
	for dims in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		for percent in [100, 125]:
			var root := main.get_window()
			root.size = dims
			InterfaceScale.apply(root, percent, false)
			for expanded in [false, true]:
				if main._chart_full != expanded:
					main._toggle_chart_full()
				_settle(main)
				bar.refresh()
				_settle(main)
				var context := "%s %d%% full=%s" % [dims, percent, expanded]
				m.clear_selection()
				_check(bar, context, ["h for keys"])
				m.select_units(own)
				_check(bar, context, [str(own.size()), "right-click", "order"])
				m.set_move_mode(true)
				_check(bar, context, ["shift", "esc"])
				m.set_patrol_mode(true)
				_check(bar, context, ["first", "corner", "esc"])
				_click(main, m.get_global_transform_with_canvas() * (m.size * 0.5))
				assert_true(bar._hint.text.contains("Opposite"), context + " changed on click")
				_check(bar, context, ["opposite", "corner", "esc"])
				main._run_palette_action("chart_mark")
				_check(bar, context, ["mark", "esc"])
				m.set_pick_mode(true, "Click on an individual contact on the chart for the current task")
				_check(bar, context, ["contact", "esc"])
				m.set_pick_mode(false, "Click to assign a new position for this station on the chart", own[0].position)
				_check(bar, context, ["station", "esc"])
				m.begin_turn_insert(own[0], 0)
				_check(bar, context, ["turn", "esc"])
				m.toggle_ruler()
				_check(bar, context, ["click", "esc"])
				_click(main, m.get_global_transform_with_canvas() * (m.size * 0.5))
				assert_true(bar._hint.text.contains("End point"), context + " changed on first point")
				_check(bar, context, ["end point", "esc"])
				m.ruler.start_nm = Vector2.ZERO
				m.ruler.end_nm = Vector2(322.9, 101.1)
				_check(bar, context, ["esc", "338.4 nmi", "073°t"])
				m.ruler.end_nm = Vector2(0.0002, 0)
				_check(bar, context, ["esc", "<0.001 nmi", "090°t"])
				m.ruler.end_nm = Vector2(0, 12345.6)
				_check(bar, context, ["esc", "12345.6 nmi", "000°t"])
				m.set_move_mode(false)
				own[0].callsign = "An unusually long ship name for a very narrow command strip"
				m.select_units([own[0]])
				_check(bar, context, [])
				assert_true(bar._hint.tooltip_text.contains(own[0].callsign))
				assert_eq(bar._hint.accessibility_name, bar._hint.tooltip_text)
				assert_true(main.get_viewport_rect().encloses(bar.get_global_rect()))
	_close(main)
