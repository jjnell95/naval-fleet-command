extends RefCounted
## Real scene and viewport mouse events. Run under Xvfb at the requested physical window size.
var tree: SceneTree
var main: Main
var checks := {}
var capture := false
var errors: Logger
var shots: Array[String] = []

func run(scene_tree: SceneTree) -> void:
	tree = scene_tree
	capture = OS.get_cmdline_user_args().has("--capture")
	DirAccess.make_dir_recursive_absolute("res://work/m32")
	CommanderLog.path_override = "res://work/m32/commander_log.json"  # never the developer's own record
	errors = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	main = load("res://scenes/main/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames()
	await _click_control(main._menu._intro)
	# Stop on the same signal as Take Command so software-rendering frame time cannot change
	# the scenario's simulated opening while the next viewport mouse release is delivered.
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	SimClock.set_paused(true)
	Debug.log_events = false
	var host: Unit
	var frigate: Unit
	var helo: Unit
	for u: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		if u.spec.id == "usn_ddg_arleigh_burke_iia": host = u
		if u.spec.id == "rnon_ffg_fridtjof_nansen": frigate = u
		if u.is_aircraft(): helo = u
	checks["real mission opened through mouse clicks"] = main._command_taken and not main._menu.visible and not main._briefing.visible
	# At regional scale the convoy occupies a single click target. Pick a
	# different escort by name without first having to zoom into the group.
	var original_zoom := main.map.ppn
	main.map.ppn = 1.0
	main.map.select_units([host])
	await _click(main.map.get_global_transform_with_canvas() * main.map.world_to_screen(host.position), false, true)
	await _choose_item("symbol", frigate)
	checks["Ctrl-click stack menu selects the requested escort and returns control to chart"] = main.map.selected == [frigate] and not main.map.menu_open
	main.map.ppn = original_zoom
	if main.map.selected != [frigate]:
		main.map.select_units([frigate])
	var escort_leader := frigate.formation_leader
	var escort_offset := frigate.formation_offset
	checks["opening chart uses command scale"] = main.simulation.scenario.map.focus_extent_nm == 32
	await _frames()
	main.command_bar.refresh()
	var paused_at := SimClock.sim_time
	checks["command strip fits viewport"] = main.get_viewport_rect().encloses(main.command_bar.get_global_rect())
	for id: String in main.command_bar.buttons:
		checks["command key fits: " + id] = main.command_bar.get_global_rect().encloses(main.command_bar.buttons[id].get_global_rect())
	checks["four panes fit viewport"] = _fits(main.map) and _fits(main.regional) and _fits(main._world_view) and _fits(main.data_display)
	await _shot("command")
	await _key(KEY_W, true)
	checks["Shift W arms patrol through viewport keyboard input"] = main.map.interaction_mode == TacticalMap.InteractionMode.PATROL
	await _key(KEY_ESCAPE)
	checks["Escape cancels patrol through viewport keyboard input"] = main.map.interaction_mode == TacticalMap.InteractionMode.SELECT
	await _choose_patrol()
	checks["patrol command arms from Orders menu"] = main.map.interaction_mode == TacticalMap.InteractionMode.PATROL
	await _chart_click(Vector2(-3, 2))
	await _chart_motion(Vector2(-1, 4))
	checks["first corner issues no order"] = not frigate.patrol_active
	await _shot("patrol-preview")
	await _chart_click(Vector2(-1, 4))
	checks["second corner assigns circuit while paused"] = frigate.patrol_active and frigate.waypoints.size() == 4 and SimClock.sim_time == paused_at
	checks["tool returns to selection"] = main.map.interaction_mode == TacticalMap.InteractionMode.SELECT
	checks["patrol visible in platform data"] = DataDisplay.orders_text(frigate).contains("Patrol circuit")
	await _shot("patrol-orders")
	var original := frigate.waypoints.duplicate()
	var moved := Vector2(-0.5, 5)
	await _drag_leg(original[2], moved, true)
	checks["Escape during a drag preserves the patrol"] = frigate.waypoints == original
	await _drag_leg(original[2], moved, false)
	checks["dragging a corner updates both patrol and saved station"] = frigate.patrol_active and frigate.waypoints[2].distance_to(moved) < 0.01 and frigate.station_route == frigate.waypoints
	# Keep the chain until the last click even after Shift is released.
	await _key(KEY_W)
	await _chart_click(Vector2(4, -3), true)
	await _chart_click(Vector2(8, -4))
	checks["route ends with two new legs, retaining the patrol points as ordinary waypoints"] = not frigate.patrol_active and frigate.waypoints.size() == 6 and frigate.waypoints[-1].distance_to(Vector2(8, -4)) < 0.01
	await _insert_turn(frigate)
	checks["chart edits leave the paused clock alone"] = SimClock.paused and SimClock.sim_time == paused_at
	# Restore the escort with ordinary formation orders, then exercise the same task on an aircraft.
	main.simulation.unit_manager.issue_order(frigate, Order.form_up(escort_leader, escort_offset))
	main.simulation.unit_manager.issue_order(host, Order.launch_aircraft())
	for second in ceili(helo.state_timer_s) + 1:
		SimClock.advance(1.0)
	checks["actual deck cycle launches the helicopter"] = helo.airborne()
	main.map.select_units([helo])
	main.command_bar.refresh()
	await _choose_patrol()
	await _chart_click(Vector2(2, 3))
	await _chart_click(Vector2(3, 4))
	checks["aircraft accepts area through same mouse tool"] = helo.patrol_active
	var fuel := helo.fuel_s
	for second in 480:
		SimClock.advance(1.0)
		if second % 60 == 0:
			await tree.process_frame
		if helo.patrol_legs_completed >= 5: break
	checks["aircraft repeats a full patrol in actual battle"] = helo.patrol_legs_completed >= 5 and helo.alive
	checks["patrol consumes endurance"] = helo.fuel_s < fuel
	checks["patrol has held reconnaissance contacts"] = main.simulation.track_manager.get_tracks("BLUE").any(func(t: Track) -> bool: return t.contributors.has(helo))
	# Move the pointer clear of the plot so a waypoint tooltip does not hide the patrol itself.
	await _chart_motion(Vector2(8, 9))
	await _shot("air-patrol")
	main.simulation.unit_manager.issue_order(helo, Order.return_to_base())
	checks["return order cancels patrol"] = helo.returning and not helo.patrol_active
	for second in 420:
		SimClock.advance(1.0)
		if second % 60 == 0:
			await tree.process_frame
		if helo.completed_sorties >= 1: break
	checks["patrol aircraft recovers alive"] = helo.alive and helo.completed_sorties == 1
	main.map.select_units([frigate])
	await _click_control(main._world_view._swap_button)
	checks["3D pane control swaps the real live view"] = main._views_swapped and main._world_view.get_parent() == main._upper
	await _shot("frigate-3d")
	await _click_control(main._world_view._swap_button)
	await _click_control(main.command_bar.buttons["air_operations"])
	checks["air key opens flight deck"] = main._air_operations.visible and SimClock.paused
	main._close_air_operations()
	await _click_control(main.command_bar.buttons["weapon_control"])
	checks["weapons key opens weapon control"] = main._weapon_control.visible and SimClock.paused
	main._close_weapon_control()
	await _key(KEY_A)
	checks["orders key opens boards"] = main.status_boards.visible
	main.status_boards.close_boards()
	await _click_control(main.command_bar.buttons["toggle_pause"])
	checks["resume key runs time"] = not SimClock.paused
	await _click_control(main.command_bar.buttons["toggle_pause"])
	checks["pause key stops time"] = SimClock.paused
	if capture:
		for id: String in ["gulf_01_hormuz", "med_01_tartus", "pacific_02_taiwan_strait"]:
			var path := "res://data/scenarios/%s.json" % id
			if not FileAccess.file_exists(path):
				checks["theatre exists: " + id] = false
				continue
			main.start_scenario(path)
			main._hide_screens()
			SimClock.set_paused(true)
			for second in 120:
				SimClock.advance(1.0)
			var own := main.simulation.unit_manager.get_faction_units("BLUE")
			if not own.is_empty(): main.map.select_units([own[0]])
			await _shot(id)
	var logged: Array[String] = errors.take_errors()
	checks["no unexpected engine errors"] = logged.is_empty()
	var result := {"window": [tree.root.size.x, tree.root.size.y], "checks": checks, "errors": logged, "screenshots": shots, "helicopter": {"legs_completed": helo.patrol_legs_completed, "alive": helo.alive, "sorties_completed": helo.completed_sorties, "flight_state": helo.flight_state, "position": [helo.position.x, helo.position.y], "fuel_s": helo.fuel_s}}
	var f := FileAccess.open("res://work/m32/command-watch-%d.json" % tree.root.size.x, FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "\t") + "\n")
	f.close()
	var failures := 0
	for check: String in checks:
		if not checks[check]:
			print("FAIL: " + check)
			failures += 1
	print("[Command Watch] %d checks, %d failed" % [checks.size(), failures])
	OS.remove_logger(errors)
	tree.quit(1 if failures else 0)

func _frames() -> void:
	await tree.process_frame
	await tree.process_frame

func _fits(c: Control) -> bool:
	return main.get_viewport_rect().encloses(c.get_global_rect())

func _click_control(c: Control) -> void:
	await _click(c.get_global_rect().get_center())

func _key(code: Key, shift := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
	await _frames()

func _chart_click(world: Vector2, shift := false) -> void:
	await _click(main.map.get_global_transform_with_canvas() * main.map.world_to_screen(world), shift)

func _insert_turn(ship: Unit) -> void:
	var chart := main.map
	var view := chart.chart_view()
	var before: Array[Vector2] = ship.waypoints.duplicate()
	if before.size() < 2:
		checks["last transit leg available"] = false
		return
	var a := before[-2]
	var b := before[-1]
	var midpoint := (a + b) * 0.5
	var turn := midpoint + Vector2(0, 2.0)
	chart.fit_to(midpoint, 10.0)
	await _frames()
	await _chart_motion(midpoint)
	checks["midpoint shows an insert handle"] = not chart._insert_at(chart.world_to_screen(midpoint)).is_empty()
	await _shot("route-handle")
	await _drag_leg(midpoint, turn, true)
	checks["cancel the new turn without touching the route"] = ship.waypoints == before
	await _drag_leg(midpoint, turn, false, "route-insert")
	checks["drag inserts exactly one turn between the original endpoints"] = ship.waypoints.size() == before.size() + 1 and ship.waypoints.slice(0, -2) == before.slice(0, -1) and ship.waypoints[-2].distance_to(turn) < 0.01 and ship.waypoints[-1] == b
	await _shot("route-revised")
	var point := chart.get_global_transform_with_canvas() * chart.world_to_screen(b)
	await _click(point, false, false, MOUSE_BUTTON_RIGHT)
	await _shot("waypoint-menu")
	await _choose_item("kind", "waypoint_insert")
	checks["waypoint menu starts a turn before the destination"] = chart.interaction_mode == TacticalMap.InteractionMode.PICK
	var more := midpoint + Vector2(1.8, 1.0)
	await _chart_click(more)
	checks["a second turn keeps the destination"] = chart.interaction_mode == TacticalMap.InteractionMode.SELECT and ship.waypoints.size() == before.size() + 2 and ship.waypoints[-2].distance_to(more) < 0.01 and ship.waypoints[-1] == b
	chart.restore_chart_view(view)


func _drag_leg(start: Vector2, finish: Vector2, cancel: bool, shot := "waypoint-edit") -> void:
	await _chart_motion(start)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = main.map.get_global_transform_with_canvas() * main.map.world_to_screen(start if pressed else finish)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
		if pressed:
			await _chart_motion(finish, true)
			if cancel:
				await _key(KEY_ESCAPE)
			else:
				await _shot(shot)
	await _frames()

func _chart_motion(world: Vector2, dragging := false) -> void:
	var event := InputEventMouseMotion.new()
	if dragging:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = main.map.get_global_transform_with_canvas() * main.map.world_to_screen(world)
	main.get_viewport().push_input(event, true)
	await _frames()

func _click(point: Vector2, shift := false, ctrl := false, button := MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	main.get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
	await _frames()

func _shot(label: String) -> void:
	if not capture: return
	await _frames()
	await RenderingServer.frame_post_draw
	var frame := main.get_viewport().get_texture().get_image()
	var path := "res://work/m32/%s-%d.png" % [label, frame.get_width()]
	checks["screenshot: " + label] = frame.save_png(path) == OK
	shots.append(path)


## Choose Patrol through the real Orders menu, including its popup hit testing.
func _choose_patrol() -> void:
	await _click_control(main.command_bar.buttons["orders_menu"])
	await _choose_item("id", "plot_patrol")


func _choose_item(field: String, value: Variant) -> void:
	var menu := main._cds_menus._root
	if not main._cds_menus.is_open():
		checks["popup opened for " + field] = false
		return
	var table: Dictionary = main._cds_menus._actions.get(menu.get_instance_id(), {})
	for id: int in table:
		if table[id].get(field) != value:
			continue
		await tree.create_timer(0.2).timeout
		for y in range(6, menu.size.y, 5):
			menu.warp_mouse(Vector2(menu.size.x * 0.5, y))
			await _frames()
			if menu.get_focused_item() != menu.get_item_index(id):
				continue
			var window_id := menu.get_window_id()
			var point := Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position(window_id))
			for pressed: bool in [true, false]:
				var event := InputEventMouseButton.new()
				event.window_id = window_id
				event.button_index = MOUSE_BUTTON_LEFT
				event.position = point
				event.pressed = pressed
				Input.parse_input_event(event)
				await tree.process_frame
			await _frames()
			return
	checks["popup item reachable for " + field] = false
	main._cds_menus.close()
