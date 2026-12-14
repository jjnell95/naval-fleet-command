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
	var start := Time.get_ticks_msec()
	await _window_click(popup, editor._recipe_generate.get_global_rect().get_center())
	facts["generate_ms"] = Time.get_ticks_msec() - start
	checks["editor received a thousand individually editable ships"] = not popup.visible and editor.scenario.units.size() == 1000
	if not checks["editor received a thousand individually editable ships"]:
		_finish()
		return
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
	await _chart_click(guide.position)
	checks["one click on the count selects the group"] = main.map.selected == first_groups[10].members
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
		await _frames()
		await _shot("scale-reloaded")
		if failure == "" and OS.get_cmdline_user_args().has("--timings"):
			_measure_ticks()
	_finish()


## Keep drawing, loading and serialization outside the timed samples. One call
## advances exactly one tick, including the occasional slower management work.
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
