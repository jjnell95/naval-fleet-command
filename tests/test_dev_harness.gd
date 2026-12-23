extends TestCase
## The dev harness's selection flags: --pick=CALLSIGN hooks the first track as well as the unit,
## --pick-own=CALLSIGN leaves every contact alone so the data panel shows the unit itself.

const CARRIER := "USS Ronald Reagan (CVN 76)"

var _main: Main


func _start() -> DevHarness:
	_main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_main)
	_main.simulation.seed_override = 2
	_main.start_scenario("res://data/scenarios/pacific_02_taiwan_strait.json")
	SimClock.set_paused(true)
	# The first report of the surface group comes about twenty minutes in.
	var waited := 0.0
	while _main.simulation.track_manager.get_tracks(_main.simulation.player_faction).is_empty() and waited < 1800.0:
		SimClock.advance(30.0)
		waited += 30.0
	assert_true(not _main.simulation.track_manager.get_tracks(_main.simulation.player_faction).is_empty(), "there is a track that could be hooked")
	return DevHarness.new(_main)


func _finish() -> void:
	_main.free()
	_main = null


func test_pick_own_selects_the_unit_and_hooks_no_track() -> void:
	var harness := _start()
	assert_true(harness.pick(CARRIER, false), "the carrier is found")
	assert_eq(_main.map.selected.size(), 1, "one unit is selected")
	assert_eq(_main.map.selected[0].callsign, CARRIER)
	assert_true(_main.map.selected_track == null, "no contact is hooked, so the data panel shows the carrier")
	_finish()


func test_pick_selects_the_unit_and_hooks_the_first_track() -> void:
	var harness := _start()
	assert_true(harness.pick(CARRIER), "the carrier is found")
	assert_eq(_main.map.selected.size(), 1, "one unit is selected")
	assert_eq(_main.map.selected[0].callsign, CARRIER)
	var tracks: Array = _main.simulation.track_manager.get_tracks(_main.simulation.player_faction)
	assert_true(_main.map.selected_track == tracks[0], "the first track is hooked, as before")
	_finish()


func test_picking_a_callsign_nobody_has_selects_nothing() -> void:
	var harness := _start()
	var before := _main.map.selected.duplicate()
	assert_true(not harness.pick("USS Nowhere (DDG 0)", false), "no such unit")
	assert_eq(_main.map.selected, before, "the selection is left as it was")
	assert_true(_main.map.selected_track == null, "and no contact is hooked")
	_finish()


## The --perf report states the stepping budget in force. A recording steps without one.
func test_the_perf_report_says_a_recording_has_no_stepping_budget() -> void:
	assert_true(DevHarness._budget_text() != "off", "play has a budget")
	SimClock.follows_frame_delta = true
	assert_eq(DevHarness._budget_text(), "off", "a recording has none")
	SimClock.follows_frame_delta = false
