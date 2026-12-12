extends "res://tools/fleet_command_playtest_run.gd"
## Use the actual Training shelf and issue orders only through the Sailing Orders board.

func run(scene_tree: SceneTree) -> void:
	output_dir = "res://work/storm-watch"
	await _start_scene(scene_tree)
	SaveGame.root_override = output_dir.path_join("saves")
	var desk := main._menu
	main._run_palette_action("preset_classic")
	await _click_control(_button_named(desk, "TRAINING"))
	var row := -1
	for i in desk._entries.size():
		if desk._entries[i].id == "storm_watch":
			row = i
	checks["rescue is listed in Training"] = row >= 0
	if row >= 0:
		desk._list.grab_focus()
		await _key_in(desk.get_viewport(), KEY_HOME)
		for i in row:
			await _key_in(desk.get_viewport(), KEY_DOWN)
		await _click_control(desk._play)
		checks["briefing opens"] = main._briefing.visible and main.simulation.scenario_path.ends_with("/storm_watch.json")
		if checks["briefing opens"]:
			await _click_control(main._briefing._plan)
			await _play_watch()
	_finish()


func _pick(table: Tree, index: int) -> void:
	var item := table.get_root().get_child(index)
	table.scroll_to_item(item)
	await _frames()
	var rect := table.get_item_area_rect(item, 0)
	await _click(table.get_global_rect().position + rect.get_center())


func _play_watch() -> void:
	var board := main._sailing
	var mm := main.simulation.mission_manager
	checks["starts paused"] = SimClock.paused and main._command_taken
	await _click_control(main.command_bar.buttons["sailing"])
	checks["Sail opens from the command strip"] = board.visible and not main.map.keyboard_navigation_enabled
	if not board.visible:
		return
	checks["only our three ships are listed"] = board._fleet.get_root().get_child_count() == 3
	checks["all four station tasks fit"] = board._tasks.get_root().get_child_count() == 4 and _fits(board._tasks) and _fits(board._send)
	await _move(Vector2(4, 4))
	await _shot("sailing")
	await _click_control(board._pause_at_station)
	await _pick(board._tasks, 3)
	checks["transfer is locked"] = board._station == mm.objective("transfer") and board._send.disabled
	for i in 3:
		await _pick(board._tasks, i)
		var station := mm.victory_objectives[i]
		var ship := board._ship
		checks["station assignment " + station.id] = board._station == station and ship.callsign == station.callsigns[0] and not board._send.disabled
		await _click_control(board._send)
		checks["route set " + station.id] = not ship.waypoints.is_empty() and ship.waypoints[-1] == station.center and board._send.disabled
		if i == 0:
			await _click_control(board._speed_keys[2])
			checks["full speed"] = is_equal_approx(ship.ordered_speed_kn, ship.effective_max_speed())
			await _click_control(board._speed_keys[1])
			checks["cruise preserves route"] = is_equal_approx(ship.ordered_speed_kn, ship.spec.cruise_speed_kn) and not ship.waypoints.is_empty()
			await _click_control(board._speed_keys[0])
			checks["all stop clears route"] = ship.waypoints.is_empty() and ship.ordered_speed_kn == 0.0 and not board._send.disabled
			await _click_control(board._send)
	await _pick(board._fleet, 0)
	await _click_control(board._locate)
	checks["locate returns to the paused chart"] = not board.visible and SimClock.paused and main.map.selected.size() == 1 and main.map.selected[0].callsign == "Breakwater"
	var cutter: Unit = main.map.selected[0]
	SimClock.advance(120)
	await _move(Vector2(4, 4))
	await _shot("watch")
	await _key_in(main.get_viewport(), KEY_F10)
	await _shot("cutter")
	await _key_in(main.get_viewport(), KEY_F10)
	SimClock.set_paused(false)
	for i in 800:
		SimClock.advance(1)
		if mm.objective("transfer").unlocked:
			break
	checks["completion stops the clock when requested"] = SimClock.paused
	checks["rescue and preparations unlock handoff"] = mm.objective("transfer").unlocked
	await _key_in(main.get_viewport(), KEY_O)
	checks["board advances to new assignment"] = board.visible and board._station == mm.objective("transfer") and not board._send.disabled
	if not board.visible:
		return
	await _shot("handoff")
	await _click_control(board._send)
	checks["joint berth avoids hospital ship"] = not cutter.waypoints.is_empty() and cutter.waypoints[-1].distance_to(mm.objective("transfer").center) > 0.1
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["escape restores paused clock"] = SimClock.paused and not board.visible and main.map.keyboard_navigation_enabled
	SimClock.set_paused(false)
	main._open_sailing()
	checks["board stops a running watch"] = SimClock.paused
	main._close_sailing()
	checks["close restores running watch"] = not SimClock.paused
	SimClock.set_paused(true)
	for i in 1000:
		if mm.result != MissionManager.Result.RUNNING:
			break
		SimClock.advance(1)
	await _frames()
	checks["rescue won by orders before the deadline"] = mm.result == MissionManager.Result.VICTORY and SimClock.sim_time < 1440
	checks["report opens"] = main._report.visible
	await _shot("report")
	main.start_scenario("res://data/scenarios/northern_passage.json")
	checks["a new mission clears the station pause"] = not board._pause_at_station.button_pressed
