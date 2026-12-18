extends "res://tests/command_case.gd"
## The chart should behave the same through the keyboard, its menus and the saved watch.


func test_control_group_keeps_the_chosen_lead_after_recall_and_reload() -> void:
	var main := _open("gulf_01_hormuz.json")
	_window(main)
	var a := _own(main, "Paul Ignatius")
	var b := _own(main, "Duncan")
	var first := b if b.id > a.id else a
	var second := a if first == b else b
	var names := [first.callsign, second.callsign]
	main.map.select_units([first, second])
	main.map.grab_focus()
	_key(main, KEY_4, false, true)
	main.map.clear_selection()
	_key(main, KEY_4, false, false, true)
	assert_eq(main.map.selected, [first, second], "Alt+4 must leave the chosen lead in command")
	assert_eq(main.save_engagement("groups", "manual", "Groups"), "")
	assert_eq(main.load_engagement(SaveGame.slot_path("groups")), "")
	main.map.clear_selection()
	main.map.grab_focus()
	main.set_classic_keys(true, false)
	_key(main, KEY_4)
	assert_eq(main.map.selected.map(func(u: Unit) -> String: return u.callsign), names, "same order through save and Classic 4")
	_close(main)


func test_clock_hints_follow_the_active_keyboard_and_time_ceiling() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var bar := main.command_bar
	var display := main.data_display
	display._time_rect = Rect2(10, 10, 60, 20)
	display._scale_rect = Rect2(100, 10, 60, 20)
	SimClock.set_ceiling(4.0)
	for classic in [true, false]:
		main.set_classic_keys(classic, false)
		bar.refresh()
		var pause_key := "[P]" if classic else "[Space]"
		assert_true(bar.buttons["toggle_pause"].tooltip_text.contains(pause_key), "pause key on the command bar")
		assert_true(display._get_tooltip(Vector2(20, 20)).contains(pause_key), "pause key by the watch")
		assert_true(display._get_tooltip(Vector2(120, 20)).contains("[T]" if classic else "[1-3]"), "available scale keys")
		var steps := CommandBar.time_items()
		assert_eq(steps.size(), 3)
		for i in steps.size():
			assert_eq(steps[i].text.contains("[%d]" % (i + 1)), not classic, "Classic numbers recall groups")
	_close(main)


func test_classic_palette_does_not_advertise_reassigned_keys() -> void:
	var main := _open("northern_passage.json")
	for classic in [true, false]:
		main.set_classic_keys(classic, false)
		var by_action := {}
		for item in main._palette_actions():
			by_action[item.id] = item.get("shortcut", "")
		for id: String in ["camera_cycle", "symbols", "range_circle"]:
			assert_eq(by_action.get(id) == "", classic, id)
		assert_eq(by_action.get("next_platform"), "Tab" if classic else ".")
		assert_eq(by_action.get("toggle_pause"), "P" if classic else "Space")
		assert_eq(by_action.get("speed_0"), "" if classic else "1")
		assert_eq(main.orders_panel._sonar_toggle.tooltip_text.ends_with("[P]"), not classic)
		assert_true(main.orders_panel._emcon_toggle.tooltip_text.ends_with("[Shift+C]" if classic else "[E]"))
	_close(main)


func test_sonar_hotkey_and_button_distinguish_selected_from_transmitting() -> void:
	var main := _open("training_asw.json")
	var helo := _own(main, "Seahawk")
	main.set_classic_keys(false, false)
	main.map.select_units([helo])
	main.map.grab_focus()
	_key(main, KEY_P)
	assert_true(helo.active_sonar_on and not helo.active_sonar_emitting())
	assert_true(main.radio.latest_text.contains("Deploy dipping sonar"))
	assert_true(not main._consume_sonar_cue(), "silent until the dome is in the water")
	main.orders_panel._sync_quick_actions()
	assert_eq(main.orders_panel._sonar_toggle.text, "PING PENDING")
	main._apply_order_to_selection(Order.deploy_dipping_sonar())
	for i in 400:
		Movement.step(helo, 0.25)
		if DippingSonar.listening(helo):
			break
	main.orders_panel._sync_quick_actions()
	assert_eq(main.orders_panel._sonar_toggle.text, "SONAR ACTIVE")
	assert_true(main._consume_sonar_cue(), "first transmission on deployment")
	assert_true(not main._consume_sonar_cue(), "one cue for a held active order")
	main.orders_panel._sonar_toggle.pressed.emit()
	assert_true(main.radio.latest_text.contains("Listening"))
	main.orders_panel._sonar_toggle.pressed.emit()
	assert_true(main.radio.latest_text.contains("Pinging"))
	assert_true(not main._consume_sonar_cue(), "an immediate ping has no deferred cue")
	main._pending_sonar_cues[helo] = true
	main.map.clear_selection()
	assert_true(not main._consume_sonar_cue(), "unhooked platforms stay silent")
	var boat := Unit.new()
	boat.spec = DataDB.platform("rfn_ssk_kilo")
	boat.sensors.append(DataDB.sensor("mgk_400em"))
	boat.active_sonar_on = true
	boat.faction = "RED"
	assert_true(boat.active_sonar_emitting())
	main.map.selected.append(boat)
	main._pending_sonar_cues[boat] = true
	assert_true(not main._consume_sonar_cue(), "no enemy cue even with a stale selection")
	boat.faction = main.simulation.player_faction
	boat.comms_enabled = true
	boat.depth_m = 90.0
	main._pending_sonar_cues[boat] = true
	assert_true(not main._consume_sonar_cue(), "an out-of-contact boat gives no cue")
	assert_true(main._pending_sonar_cues.is_empty(), "no missed cue leaks into a later check-in")
	main.map.clear_selection()
	_close(main)


func test_recall_skips_unavailable_and_duplicate_slots_without_replacing_the_selection() -> void:
	var main := _open("northern_passage.json")
	var units := main.map._own_units()
	var a := units[0]
	var b := units[1]
	var c := units[2]
	main.map.select_units([c, a, b])
	main._store_control_group(8)
	# Old groups can outlive some members, or contain a repeated ID.
	main._control_groups[8].append(a.id)
	main._control_groups[8].append(100001)
	c.alive = false
	main.map.clear_selection()
	main._recall_control_group(8)
	assert_eq(main.map.selected, [a, b])
	main._recall_control_group(9)
	assert_eq(main.map.selected, [a, b], "empty slots must leave the current selection alone")
	_close(main)


func test_group_menu_replaces_and_clears_only_the_requested_slot() -> void:
	var main := _open("northern_passage.json")
	_window(main)
	var chart := main.map
	var keys := main.command_bar.groups
	chart.clear_selection()
	var rows := SelectionGroups.menu_items(main._control_groups, chart)
	assert_true(rows[0].disabled, "no empty groups")
	var own := chart._own_units()
	chart.select_units([own[2], own[1]])
	rows = SelectionGroups.menu_items(main._control_groups, chart)
	for number in [1, 9]:
		main._run_cds_action(rows[number - 1].action)
	assert_true(keys.keys[0].button_pressed and keys.keys[8].button_pressed)
	chart.select_units([own[0]])
	rows = SelectionGroups.menu_items(main._control_groups, chart)
	assert_true(rows[0].text.contains(own[2].callsign) and rows[0].text.contains("2 platforms"))
	assert_eq(rows[0].checked, 0)
	var replace: Array = rows[10].children
	var clear: Array = rows[11].children
	assert_eq(replace.size(), 2, "only occupied slots can be overwritten")
	main._run_cds_action(replace[1].action)
	assert_eq(main._control_groups[9], [own[0].id])
	assert_eq(main._control_groups[1], [own[2].id, own[1].id])
	chart.clear_selection()
	rows = SelectionGroups.menu_items(main._control_groups, chart)
	assert_true(rows[10].disabled and not rows[11].disabled, "a group can be cleared with nothing selected")
	main._run_cds_action(rows[0].action)
	assert_eq(chart.selected, [own[2], own[1]])
	main._run_cds_action(clear[0].action)
	assert_eq(chart.selected, [own[2], own[1]], "clear leaves the current selection intact")
	assert_true(not keys.keys[0].visible and keys.keys[8].visible)
	main.start_scenario(SCENARIOS + "northern_passage.json")
	assert_true(main._control_groups.is_empty() and not keys.visible, "new missions have their own slots")
	_close(main)


func test_group_keys_leave_the_hint_and_watch_inside_the_command_strip() -> void:
	var main := _open("northern_passage.json")
	var bar := main.command_bar
	main.map.select_units(main.map._own_units())
	for number in range(1, 10):
		main._store_control_group(number)
	for dims in [Vector2i(1600, 900), Vector2i(1280, 720)]:
		for scale in [100, 110, 125]:
			var root := main.get_window()
			root.size = dims
			InterfaceScale.apply(root, scale, false)
			_settle(main)
			bar.refresh()
			_settle(main)
			var note := "%s at %d%%" % [dims, scale]
			assert_true(main.get_viewport_rect().encloses(bar.get_global_rect()), "bar outside screen " + note)
			assert_true(bar._hint.size.x >= 135.0, "space for the active order at " + note + " " + str(bar._hint.size))
			assert_true(bar.groups.keys[0].is_visible_in_tree(), "first saved key fits at " + note)
			if dims.x == 1600 and scale == 100:
				assert_true(bar.groups.keys[8].visible, "nine slots fit on a wide strip")
			for key in bar.groups.keys:
				if key.is_visible_in_tree():
					assert_true(bar.get_global_rect().encloses(key.get_global_rect()), "key outside " + note + " " + str(key.get_global_rect()))
					assert_true(not key.get_global_rect().intersects(bar._hint.get_global_rect()), "overlap " + note + " " + str(key.get_global_rect()))
	_close(main)
