extends "res://tools/fleet_command_playtest_run.gd"
## Generate through the real popup, take command and reload the whole engagement.
## No wall-time assertions. Timings are evidence for comparing like machines.

func run(scene_tree: SceneTree) -> void:
	output_dir = "res://work/fleet-scale"
	await _start_scene(scene_tree)
	SaveGame.root_override = output_dir.path_join("saves")
	if ScenarioIndex.user_root() == ScenarioIndex.USER_ROOT:
		checks["supply --scenario-storage to isolate authored files"] = false
		_finish()
		return
	Debug.log_events = false
	await _click_control(_button_named(main._menu, "BUILD A FLEET / EDIT MISSION"))
	var editor := main._editor
	await _click_control(_button_named(editor, "FLEET BUILDER"))
	var popup := editor._recipe_popup
	var use_names := popup.find_child("UseShipNames", true, false) as CheckBox
	await _window_click(popup, use_names.get_global_rect().get_center())
	checks["numbered names are available"] = not editor._recipe.us_ship_names
	await _window_click(popup, use_names.get_global_rect().get_center())
	checks["ship names can be restored"] = editor._recipe.us_ship_names
	var sizes := popup.find_child("FleetSize", true, false) as MenuButton
	await _window_click(popup, sizes.get_global_rect().get_center())
	var choices := sizes.get_popup()
	checks["fleet size menu opens"] = choices.visible and choices.get_item_index(1000) >= 0
	if not checks["fleet size menu opens"]:
		_finish()
		return
	await _popup_click(choices, choices.get_item_index(1000))
	checks["preset fits the displayed budget"] = not editor._recipe_generate.disabled and editor._recipe_total.text.contains("1000 / 1000")
	await _shot("scale-builder")
	if not checks["preset fits the displayed budget"]:
		_finish()
		return
	await _choose_boats(editor)
	if not popup.visible:
		_finish()
		return
	var expected := []
	for side: String in ["blue", "red"]:
		expected.append(editor._class_previews[side].spec_override.id)
	var start := Time.get_ticks_msec()
	await _window_click(popup, editor._recipe_generate.get_global_rect().get_center())
	facts["generate_ms"] = Time.get_ticks_msec() - start
	checks["editor received a thousand individually editable ships"] = not popup.visible and editor.scenario.units.size() == 1000
	if not checks["editor received a thousand individually editable ships"]:
		_finish()
		return
	var first := {}
	var chosen := 0
	for unit: Dictionary in editor.scenario.units:
		if not first.has(unit.faction):
			first[unit.faction] = unit.platform
		if unit.platform == "usn_sub_ohio":
			chosen += 1
	checks["the two previews showed the generated lead ships"] = expected == [first.BLUE, first.RED]
	checks["the editor contains the eight chosen boats"] = chosen == 8
	await _check_ruler(editor)
	await _shot("scale-editor")
	await _name_guide(editor)
	start = Time.get_ticks_msec()
	await _click_control(_button_named(editor, "SAVE AND PLAY"))
	facts["briefing_ms"] = Time.get_ticks_msec() - start
	checks["saved and opened briefing"] = main._briefing.visible and FileAccess.file_exists(editor.opened_path())
	if not main._briefing.visible:
		_finish()
		return
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	var units := main.simulation.unit_manager
	var ids := _roster(units)
	facts["actors"] = ids.size()
	checks["all hulls and their aircraft loaded"] = _count_hulls(units) == 1000 and ids.size() > 1190
	await _shot("scale-command")
	var first_groups := FleetOperations.groups_for(units, main.simulation.player_faction)
	var guide: Unit = first_groups[10].leader
	await _find_friendly(guide)
	await _chart_click(guide.position)
	checks["one click on the count selects the group"] = main.map.selected == first_groups[10].members
	await _choose_member(guide, first_groups[10].members)
	await _select_box(guide, first_groups[10].members)
	main._toggle_fleet_operations()
	var board := main._fleet_operations
	await _frames()
	checks["the board lists 48 groups and 20 independent boats"] = board.visible and board._list.item_count == 68
	if not checks["the board lists 48 groups and 20 independent boats"]:
		_finish()
		return
	board._list.select(47)
	board._list.multi_selected.emit(47, true)
	board._list.ensure_current_is_visible()
	var selected := _selected()
	checks["the last surface group is selectable"] = selected.size() == 10
	await _shot("scale-groups")
	main._close_fleet_operations()
	main.map.center_on_selection()
	await _frames()
	start = Time.get_ticks_msec()
	SimClock.advance(2.0)
	facts["two_seconds_ms"] = Time.get_ticks_msec() - start
	await _frames()
	checks["live 3D view remains bounded"] = main._world_view._scene._records.size() > 0 and main._world_view._scene._records.size() <= WorldPresentation.MAX_ENTITIES
	await _shot("scale-selected")
	var saved_at := SimClock.sim_time
	start = Time.get_ticks_msec()
	var problem := main.save_engagement("fleet", "manual", "Fleet review")
	facts["save_ms"] = Time.get_ticks_msec() - start
	checks["whole engagement saved"] = problem == ""
	if problem == "":
		var path := SaveGame.slot_path("fleet")
		facts["save_bytes"] = FileAccess.get_file_as_bytes(path).size()
		main.map.clear_selection()
		SimClock.advance(0.5)
		start = Time.get_ticks_msec()
		var failure := main.load_engagement(path)
		facts["load_ms"] = Time.get_ticks_msec() - start
		checks["save reload restores the watch"] = failure == "" and SimClock.sim_time == saved_at and SimClock.paused
		checks["save reload restores all platforms"] = _roster(main.simulation.unit_manager) == ids
		checks["save reload restores the selected group"] = _selected() == selected
		checks["saved engagement starts with a clean search"] = not main.unit_panel.roster.filtered() and main.unit_panel._roster_search.text.is_empty()
		await _frames()
		await _shot("scale-reloaded")
		if failure == "" and OS.get_cmdline_user_args().has("--timings"):
			_measure_region()
			_measure_ticks()
	_finish()


func _choose_member(guide: Unit, members: Array) -> void:
	var chart := main.map
	var was_classic := main.classic_keys
	main.set_classic_keys(true, false)
	var view := chart.chart_view()
	var point := chart.get_global_transform_with_canvas() * chart.world_to_screen(guide.position)
	if OS.get_cmdline_user_args().has("--timings"):
		await _measure_pointer()
	await _move(point)
	var sample := chart._hover_sample()
	var at := chart.world_to_screen(guide.position)
	checks["hover uses the drawn group's complete roster"] = sample != null and chart._group_at(at, sample) == members and chart._group_at(at) == members
	checks["moving over a badge leaves the camera and group alone"] = chart._pointer_only() and chart.selected == members and chart.chart_view() == view
	var hint := main.command_bar._hint
	var font := hint.get_theme_font("font")
	var width := font.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
	var space := hint.size.x - hint.get_theme_stylebox("normal").get_minimum_size().x
	checks["group count and right-click orders fit on the strip"] = width <= space and hint.text.contains(str(members.size())) and hint.text.contains("Right-click") and hint.text.contains("orders")
	await _shot("scale-hover")
	var viewport := main.get_viewport()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.alt_pressed = true
		event.position = point
		event.pressed = down
		viewport.push_input(event, true)
		await tree.process_frame
	await _frames()
	checks["Alt-click in Classic opens a choice without zooming"] = main._cds_menus.is_open() and chart.chart_view() == view and chart.selected == members
	if main._cds_menus.is_open():
		await _shot("scale-choice")
		await _choose_action({"kind": "choose_symbol", "symbol": members[-1]})
		checks["an individual ship is reachable from a count"] = chart.selected == [members[-1]] and not chart.menu_open
		await _move(point)
		var group := chart._group_at(at, chart._hover_sample())
		var lines := FleetOverview.hover_lines(group, FleetOverview.unit_set(chart.selected)) if not group.is_empty() else PackedStringArray()
		checks["badge identifies a single selected member"] = lines.size() == 4 and lines[1].contains("1 of %d selected" % members.size())
		checks["hover separates the lead from the ship taking orders"] = lines.size() == 4 and lines[0].contains(guide.callsign) and lines[2].contains(members[-1].callsign)
		await _shot("scale-partial")
	main.set_classic_keys(was_classic, false)


func _select_box(guide: Unit, members: Array) -> void:
	var chart := main.map
	var at := chart.world_to_screen(guide.position)
	var viewport := main.get_viewport()
	var top := chart.get_global_transform_with_canvas() * (at - Vector2(17, 13))
	var bottom := chart.get_global_transform_with_canvas() * (at + Vector2(17, 13))
	chart.clear_selection()
	await _move(top)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = top
	down.pressed = true
	viewport.push_input(down, true)
	var drag := InputEventMouseMotion.new()
	drag.position = bottom
	drag.relative = bottom - top
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(drag, true)
	await _frames()
	checks["box preview leaves the hook alone"] = chart.selected.is_empty() and chart._drag_mode == TacticalMap.DragMode.BOX
	var box := Rect2(at - Vector2(17, 13), Vector2(34, 26))
	checks["selection readout counts every member on the badge"] = chart._box_preview.count_in(box, false) == members.size()
	await _shot("scale-selection")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = bottom
	viewport.push_input(up, true)
	await _frames()
	checks["box and single click resolve the very same badge in lead order"] = chart.selected == members
	checks["release clears the box"] = chart._drag_mode == TacticalMap.DragMode.NONE


func _find_friendly(guide: Unit) -> void:
	var view := main.map.chart_view()
	var selected := main.map.selected.duplicate()
	var panel := main.unit_panel
	var field := panel._roster_search
	var button := panel.find_child("SelectListed", true, false) as Button
	var window := main.get_viewport()
	await _key_in(window, KEY_F, false, true)
	checks["Shift+F finds the search box"] = main.status_boards.visible and field.has_focus() and _fits(button) and _fits(panel._scope)
	if not checks["Shift+F finds the search box"]:
		await _shot("scale-no-finder")
		main.status_boards.close_boards()
		return
	await _click_control(panel._scope)
	var popup := panel._scope.get_popup()
	if popup.visible:
		await _popup_click(popup, FleetRoster.Scope.SHIPS)
	checks["fleet filter finds all surface ships"] = panel.roster._rows.size() == 480
	await _click_control(button)
	checks["select listed selects every ship"] = main.map.selected.size() == 480 and panel._pages.visible and _fits(panel._next)
	await _shot("scale-finder")
	main.data_display.refresh()
	checks["compact readout counts every ship"] = main.data_display._fleet_summary and main.data_display._rows.size() < 10 and DataDisplay.rows_text(main.data_display._rows).contains("480")
	main.status_boards.close_boards()
	await _shot("scale-all-ships")
	await _click_control(main.data_display._details_button)
	var details := main.data_display._details
	if details != null and details.visible:
		var report := main.data_display._details_text.get_parsed_text()
		checks["Details includes first and last selected ships"] = report.contains(main.map.selected.front().callsign) and report.contains(main.map.selected.back().callsign)
		main.data_display.close_details()
		await _frames()
	else:
		checks["Details opens for a large selection"] = false
	await _key_in(window, KEY_F, false, true)
	await _click_control(panel._next)
	checks["page retains the full selection"] = panel._page == 1 and main.map.selected.size() == 480
	await _type_in(field, "#" + main.map.track_number_text(guide))
	checks["number identifies the guide without changing selection"] = panel.roster._rows == [guide] and main.map.selected.size() == 480
	await _key_in(window, KEY_ENTER)
	checks["first Enter selects the guide"] = panel.roster.has_focus() and main.map.selected == [guide] and main.status_boards.visible
	await _shot("scale-found")
	await _key_in(window, KEY_ENTER)
	checks["second Enter centers the guide"] = not main.status_boards.visible and main.map.world_to_screen(guide.position).distance_to(main.map.unobstructed_chart_rect().get_center()) < 1.0
	main.status_boards.close_boards()
	await _key_in(window, KEY_F, false, true)
	var tabs := panel._tabs.get_tab_bar()
	await _click(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(2).get_center())
	checks["readiness is accessible beside the search"] = panel._bars.is_visible_in_tree() and _fits(field) and panel._bars.unit == guide
	await _shot("scale-ready")
	await _click(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(0).get_center())
	main.status_boards.close_boards()
	main.map.restore_chart_view(view)
	main.map.select_units(selected)
	await _frames()


## Keep drawing, loading and serialization outside the timed samples. One call
## advances exactly one tick, including the occasional slower management work.
func _choose_boats(editor: ScenarioEditor) -> void:
	var popup := editor._recipe_popup
	var picker := editor._class_picker
	await _window_click(popup, editor._class_buttons.blue.get_global_rect().get_center())
	checks["class picker fits on the desktop"] = picker.visible and picker.size.y <= main.get_viewport_rect().size.y and picker.size.x <= main.get_viewport_rect().size.x
	if not picker.visible:
		return
	await _type_in(picker._search, "Ohio")
	checks["search finds the Ohio class"] = picker._spec != null and picker._spec.id == "usn_sub_ohio"
	await _type_in(picker._quantity.get_line_edit(), "8")
	await _key_in(picker, KEY_ENTER)
	await _shot("scale-classes")
	await _window_click(picker, picker._apply.get_global_rect().get_center())
	checks["applying returns to the builder with eight reservations"] = popup.visible and editor._recipe.get("blue_classes", []) == [{"platform": "usn_sub_ohio", "count": 8}]
	if not popup.visible:
		return
	await _window_click(popup, editor._class_buttons.blue.get_global_rect().get_center())
	if not picker.visible:
		checks["class picker reopens"] = false
		return
	await _window_click(picker, picker._clear.get_global_rect().get_center())
	# PopupPanel handles Escape on the window. Viewport.push_input
	# bypasses that path, so deliver it to the actual popup window.
	for pressed in [true, false]:
		var cancel := InputEventKey.new()
		cancel.window_id = picker.get_window_id()
		cancel.keycode = KEY_ESCAPE
		cancel.pressed = pressed
		Input.parse_input_event(cancel)
	await _frames()
	checks["escape cancels the clear and returns to the builder"] = popup.visible and editor._recipe.get("blue_classes", []) == [{"platform": "usn_sub_ohio", "count": 8}]


## Count actual plot draws, with no pass threshold for machine-dependent times.
func _measure_pointer() -> void:
	var chart := main.map
	var samples := PackedInt64Array()
	var plots := [0]
	var count_plot := func() -> void: plots[0] += 1
	chart.draw.connect(count_plot)
	var previous := Debug.profiling
	var timings := Debug.timings
	Debug.profiling = true
	Debug.timings = {}
	for i in 60:
		var motion := InputEventMouseMotion.new()
		var at := chart.size * Vector2(0.25 + 0.5 * i / 59.0, 0.35 + 0.3 * i / 59.0)
		motion.position = chart.get_global_transform_with_canvas() * at
		Debug.timings.clear()
		var start := Time.get_ticks_usec()
		main.get_viewport().push_input(motion, true)
		var input_usec := Time.get_ticks_usec() - start
		await RenderingServer.frame_post_draw
		for key in ["chart", "chart/cursor", "chart/marks"]:
			input_usec += int(Debug.timings.get(key, 0))
		samples.append(input_usec)
	chart.draw.disconnect(count_plot)
	Debug.profiling = previous
	Debug.timings = timings
	samples.sort()
	facts["pointer_frames"] = samples.size()
	facts["pointer_plot_draws"] = plots[0]
	facts["pointer_median_ms"] = (samples[29] + samples[30]) / 2000.0
	facts["pointer_p95_ms"] = samples[56] / 1000.0


## Measure the CPU time to refresh the regional pane with a paused fleet.
## Include the layers and the roster scan. Keep the original hook and order
## for the timing run that follows.
func _measure_region() -> void:
	var chart := main.map
	var original := chart.selected.duplicate()
	var own := chart._own_units()
	for n in [1, own.size()]:
		chart.select_units(own.slice(0, n))
		main.regional._process(0.0)
		var samples := PackedInt64Array()
		for i in 64:
			var start := Time.get_ticks_usec()
			main.regional._process(0.0)
			samples.append(Time.get_ticks_usec() - start)
		samples.sort()
		facts["regional_%d_median_ms" % n] = (samples[31] + samples[32]) / 2000.0
		facts["regional_%d_p95_ms" % n] = samples[60] / 1000.0
	chart.select_units(original)


func _measure_ticks() -> void:
	var samples := PackedInt64Array()
	for i in 200:
		var start := Time.get_ticks_usec()
		SimClock.advance(SimClock.TICK_DT)
		samples.append(Time.get_ticks_usec() - start)
	samples.sort()
	facts["tick_samples"] = samples.size()
	facts["tick_median_ms"] = (samples[99] + samples[100]) / 2000.0
	facts["tick_p95_ms"] = samples[189] / 1000.0
	facts["tick_max_ms"] = samples[-1] / 1000.0


func _name_guide(editor: ScenarioEditor) -> void:
	editor.select_unit(0)
	await _frames()
	var original: String = editor.scenario.units[0].callsign
	checks["generated carrier has a ship name"] = original.begins_with("USS ") and original.contains("(CVN ")
	checks["selecting a chart unit reveals the inspector"] = editor._properties_scroll.get_global_rect().encloses(editor._callsign.get_global_rect())
	await _click_control(editor._ship_names)
	var menu := editor._ship_names.get_popup()
	checks["ship name picker opens in the inspector"] = menu.visible and menu.item_count == 10
	if not checks["ship name picker opens in the inspector"]:
		await _shot("scale-missing-picker")
		return
	await _shot("scale-picker")
	var free := -1
	var taken := 0
	for i in menu.item_count:
		if menu.is_item_disabled(i):
			taken += 1
		elif free == -1:
			free = i
	checks["six carriers reserve six distinct names"] = taken == 6
	if free < 0:
		menu.hide()
		return
	var chosen := menu.get_item_text(free)
	await _popup_click(menu, free)
	checks["rename follows the first group and flagship objective"] = (
			editor.scenario.units[0].callsign == chosen
			and editor.scenario.units[1].formation_leader == chosen
			and editor.scenario.objectives.loss[0].callsigns == [chosen])
	await _shot("scale-named")


func _selected() -> PackedStringArray:
	var result := PackedStringArray()
	for u: Unit in main.map.selected:
		result.append(u.callsign)
	return result


func _roster(um: UnitManager) -> PackedStringArray:
	var result := PackedStringArray()
	for u: Unit in um.units:
		result.append("%s/%s/%s" % [u.callsign, u.spec.id, u.faction])
	return result


func _count_hulls(um: UnitManager) -> int:
	var count := 0
	for u: Unit in um.units:
		count += int(not u.is_aircraft())
	return count


func _check_ruler(editor: ScenarioEditor) -> void:
	var chart := editor._chart
	var control := chart.ruler
	var initial := chart.ppn
	var midpoint := chart.center
	var origin := chart.get_global_rect().position
	await _move(origin + Vector2(18, 29))
	var first := control.position_label.text
	var counter := [0]
	var on_draw := func() -> void: counter[0] += 1
	chart.draw.connect(on_draw)
	await _move(origin + Vector2(39, 29))
	chart.draw.disconnect(on_draw)
	var second := control.position_label.text
	checks["the ruler follows the pointer above a thousand hulls"] = first.begins_with("CURSOR") and second != first
	checks["moving over clear water updates the ruler without rebuilding the fleet"] = counter[0] == 0
	await _click_control(control.get_node("ZoomIn"))
	checks["zoom button enlarges the chart around the same point"] = is_equal_approx(chart.ppn, initial * 1.25) and chart.center.is_equal_approx(midpoint)
	await _click_control(control.get_node("Fit"))
	checks["fit restores the chart and ruler without changing the fleet"] = chart._auto_fit and is_equal_approx(chart.ppn, initial) and editor.scenario.units.size() == 1000
