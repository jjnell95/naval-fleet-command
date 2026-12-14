extends TestCase

## Northern Convoy: two frigates and a merchantman of the player's, with one station the
## merchantman must reach and then hold, so reaching it does not end the mission.
const CONVOY := "res://data/scenarios/cold_war_01_convoy.json"
var _previous_speeds: Array[float]


func _open() -> Main:
	_previous_speeds = SimClock.speeds()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.start_scenario(CONVOY)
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
	# The merchantman opens already routed to her station, and the board offers no dispatch for
	# that. Stop her first, as a commander holding the convoy back would.
	var held: Unit = main.simulation.unit_manager.units[2]
	assert_true(main.simulation.unit_manager.issue_order(held, Order.stop()))
	assert_true(held.waypoints.is_empty())
	main.map.set_patrol_mode(true)
	_click(main.map, Vector2(-1, 0.5))
	assert_true(main.map._patrol_started)
	main._open_sailing()
	var board := main._sailing
	board._fleet.get_root().get_child(2).select(0)
	var merchant := board._ship
	assert_eq(merchant.callsign, "MV North Star")
	assert_eq(merchant, held)
	assert_true(merchant != main.map.selected[0], "the board's ship is not the one the chart was routing")
	var station := board._station
	assert_true(station != null and not board._send.disabled)
	var orders := merchant.order_generation
	board._send.pressed.emit()
	assert_true(merchant.order_generation > orders, "the board's dispatch is a new order")
	var dispatch := merchant.waypoints.duplicate()
	assert_true(not dispatch.is_empty())
	assert_true(dispatch[-1].distance_to(station.center) <= station.radius_nm, "and it ends on the station")
	board.closed.emit()
	assert_true(SimClock.paused)
	assert_eq(main.map.interaction_mode, TacticalMap.InteractionMode.SELECT)
	_click(main.map, Vector2(0.6, -0.75))
	assert_eq(merchant.waypoints, dispatch)
	assert_true(not merchant.patrol_active)
	_close(main)


func test_locate_ends_a_route_chain_without_losing_committed_turns_or_clock_speed() -> void:
	var main := _open()
	var frigate := main.map.selected[0]
	main.map.set_move_mode(true)
	_click(main.map, Vector2(-1, 0.5), true)
	assert_true(main.map._chaining_route)
	var committed := frigate.waypoints.duplicate()
	assert_true(not committed.is_empty())
	SimClock.set_speed_index(2)
	SimClock.set_paused(false)
	main._open_sailing()
	assert_true(SimClock.paused)
	main._sailing._locate.pressed.emit()
	assert_true(not SimClock.paused and SimClock.speed_index == 2)
	assert_true(not main.map._chaining_route)
	_click(main.map, Vector2(-2, -0.75))
	assert_eq(frigate.waypoints, committed)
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
	main.start_scenario(CONVOY)
	assert_true(not main._sailing._pause_at_station.button_pressed, "a fresh start clears the preference")
	assert_eq(main._install_engagement(save), "")
	assert_true(SimClock.paused and main._sailing._pause_at_station.button_pressed)
	SimClock.set_paused(false)
	main.simulation.mission_manager.apply_update({"complete": ["handover"]}, SimClock.sim_time)
	assert_eq(main.simulation.mission_manager.result, MissionManager.Result.RUNNING, "the hold on the station is still to come")
	assert_true(SimClock.paused, "completing a listed station must stop the restored watch")
	save.presentation.erase("pause_at_station")
	main._restore_presentation(save.presentation)
	assert_true(not main._sailing._pause_at_station.button_pressed, "older saves use the original default")
	_close(main)


func test_sailing_orders_can_route_alvin_and_set_only_the_open_sample_depth() -> void:
	var main := _open()
	main.start_scenario("res://data/scenarios/arctic_02_soundings.json")
	main._on_briefing_start(true)
	var alvin: Unit = main.simulation.unit_manager.units[0]
	var tender: Unit = main.simulation.unit_manager.units[1]
	main.map.select_units([alvin])
	main._open_sailing()
	var board := main._sailing
	assert_true(board.visible and board._sample.visible)
	assert_eq(board._ship, alvin)
	assert_eq(board._station.id, "shallow")
	assert_eq(board._sample.text, "SET 60 M")
	assert_true(not board._sample.disabled and not board._send.disabled)
	assert_true(not board.sample_order_allowed(tender, 60.0))
	assert_true(not board.sample_order_allowed(alvin, 200.0))
	main._issue_sailing_order(alvin, Order.set_depth(200.0))
	assert_eq(alvin.ordered_depth_m, 0.0)
	board._sample.pressed.emit()
	assert_eq(alvin.ordered_depth_m, 60.0)
	assert_true(board._sample.disabled)
	board._send.pressed.emit()
	assert_true(not alvin.waypoints.is_empty() and board._send.disabled)
	var mm := main.simulation.mission_manager
	var station := mm.objective("shallow")
	board.pause_at_station = true
	assert_true(board.requests_pause(station))
	var marks := TacticalMap.objective_marks(mm.victory_objectives, mm.loss_objectives)
	assert_true(marks.any(func(x: Dictionary) -> bool: return x.text.contains("60 m · 3:00")))
	assert_true(not marks.any(func(x: Dictionary) -> bool: return x.text.contains("200 m")))
	assert_eq(SimClock.sim_time, 0.0)
	_close(main)
