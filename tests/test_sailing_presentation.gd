extends TestCase

const WATCH := "res://data/scenarios/storm_watch.json"
var _previous_speeds: Array[float]


func _open() -> Main:
	_previous_speeds = SimClock.speeds()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.start_scenario(WATCH)
	main._on_briefing_start(true)
	main.map.select_units([main.simulation.unit_manager.units[0]])
	main.map.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.map.size = Vector2(1280, 450)
	main.map.center_nm = Vector2.ZERO
	main.map.ppn = 120.0
	return main


func _close(main: Main) -> void:
	main.free()
	SimClock.set_speeds(_previous_speeds)
	SimClock.set_speed_index(0)
	SimClock.set_paused(true)


func _click(chart: TacticalMap, point: Vector2, append := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = chart.world_to_screen(point)
	e.shift_pressed = append
	e.pressed = true
	chart._handle_mouse_button(e)
	e.pressed = false
	chart._handle_mouse_button(e)


func test_a_pending_patrol_corner_cannot_replace_another_ships_dispatch() -> void:
	var main := _open()
	main.map.set_patrol_mode(true)
	_click(main.map, Vector2(-1, 0.5))
	assert_true(main.map._patrol_started)
	main._open_sailing()
	var board := main._sailing
	board._fleet.get_root().get_child(1).select(0)
	var tug := board._ship
	assert_eq(tug.callsign, "Tideway")
	board._send.pressed.emit()
	var dispatch := tug.waypoints.duplicate()
	assert_true(not dispatch.is_empty())
	board.closed.emit()
	assert_true(SimClock.paused)
	assert_eq(main.map.interaction_mode, TacticalMap.InteractionMode.SELECT)
	_click(main.map, Vector2(0.6, -0.75))
	assert_eq(tug.waypoints, dispatch)
	assert_true(not tug.patrol_active)
	_close(main)


func test_locate_ends_a_route_chain_without_losing_committed_turns_or_clock_speed() -> void:
	var main := _open()
	var cutter := main.map.selected[0]
	main.map.set_move_mode(true)
	_click(main.map, Vector2(-1, 0.5), true)
	assert_true(main.map._chaining_route)
	var committed := cutter.waypoints.duplicate()
	assert_true(not committed.is_empty())
	SimClock.set_speed_index(2)
	SimClock.set_paused(false)
	main._open_sailing()
	assert_true(SimClock.paused)
	main._sailing._locate.pressed.emit()
	assert_true(not SimClock.paused and SimClock.speed_index == 2)
	assert_true(not main.map._chaining_route)
	_click(main.map, Vector2(-2, -0.75))
	assert_eq(cutter.waypoints, committed)
	_close(main)


func test_station_pause_follows_the_saved_watch_only() -> void:
	var main := _open()
	main._open_sailing()
	main._sailing._pause_at_station.button_pressed = true
	main._close_sailing()
	var save: Dictionary = bytes_to_var(var_to_bytes({
		"simulation": main.simulation.capture_snapshot(),
		"presentation": main._capture_presentation(),
	}))
	main.start_scenario(WATCH)
	assert_true(not main._sailing._pause_at_station.button_pressed, "a fresh start clears the preference")
	assert_eq(main._install_engagement(save), "")
	assert_true(SimClock.paused and main._sailing._pause_at_station.button_pressed)
	SimClock.set_paused(false)
	main.simulation.mission_manager.apply_update({"complete": ["pickup"]}, SimClock.sim_time)
	assert_true(SimClock.paused, "completing a listed station must stop the restored watch")
	save.presentation.erase("pause_at_station")
	main._restore_presentation(save.presentation)
	assert_true(not main._sailing._pause_at_station.button_pressed, "older saves use the original default")
	_close(main)
