extends "res://tests/command_case.gd"
## A bearing-only contact is shown as it was heard: the bearing, the unit that took it and when. The
## readouts once measured it again from the hooked ship to the far end of the other ship's line.


func _contact() -> Unit:
	var u := Unit.new()
	u.spec = PlatformSpec.new()
	u.spec.short_name = "TEST"
	u.faction = "RED"
	return u


func _listener(callsign: String, id: int, at: Vector2) -> Unit:
	var u := Unit.new()
	u.spec = PlatformSpec.new()
	u.spec.short_name = callsign
	u.spec.has_datalink = true
	u.id = id
	u.callsign = callsign
	u.faction = "BLUE"
	u.position = at
	return u


func _report(target: Unit, observer: Unit, bearing: float) -> SensorContact:
	var c := SensorContact.make(target, observer.position + Geo.heading_to_vector(bearing) * 20.0, 8.0, 0.5, 1.0, 20.0, "sonar_passive", observer)
	c.bearing_only = true
	c.error_minor_nm = 0.4
	c.bearing_origin = observer.position
	c.bearing_key = "unit:%d:sonar_passive" % observer.id
	c.error_axis_deg = bearing
	c.bearing_accuracy_deg = 0.3
	c.sensor_name = "Array"
	return c


func _hear(tm: TrackManager, target: Unit, observer: Unit, bearing: float, now: float) -> Track:
	tm.observe_contact("BLUE", _report(target, observer, bearing), now, 1.0)
	return tm.find_track("BLUE", target)


## What a surface that draws no chart says of the track, from the given hooked ship.
func _readouts(t: Track, ref: Unit, now: float) -> Array[String]:
	var panel := ContactPanel.new()
	var out: Array[String] = [DataDisplay.rows_text(DataDisplay.track_rows(t, ref, now)), panel._detail_text(t, ref, now)]
	panel.free()
	return out


func _assert_says(t: Track, ref: Unit, now: float, wanted: String, unwanted := "") -> void:
	for text in _readouts(t, ref, now):
		assert_true(text.contains(wanted), "'%s' in:\n%s" % [wanted, text])
		assert_true(unwanted == "" or not text.contains(unwanted), "no '%s' in:\n%s" % [unwanted, text])


## Before the fix the data display read "BEARING: 297 from BRAVO" here and the Track File
## "Array: BRG 000", its reporter forgotten once it had moved.
func test_a_bearing_belongs_to_the_unit_that_took_it() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(40, 0))
	var t := _hear(tm, target, alpha, 0.0, 10.0)
	_assert_says(t, bravo, 10.0, "ALPHA: BRG 000, 0s ago, range unresolved", "BRAVO")
	alpha.position = Vector2(6, 0)
	for ref: Unit in [bravo, alpha, null]:
		_assert_says(t, ref, 22.0, "ALPHA: BRG 000, 12s ago, range unresolved", "BRAVO")
	assert_eq(t.bearing_unit(), alpha, "still its bearing, six miles on")
	assert_eq(TacticalMap.bearing_line_start(t), Vector2.ZERO, "the line does not slide with the ship")
	# The plot closes on a new bearing by degrees; the words and the line go straight to it.
	_hear(tm, target, alpha, 20.0, 30.0)
	_assert_says(t, bravo, 30.0, "ALPHA: BRG 020, 0s ago")
	assert_eq(TacticalMap.bearing_line_start(t), Vector2(6, 0))
	assert_near(Geo.bearing_deg(Vector2(6, 0), TacticalMap.symbol_position(t)), 20.0, 0.01, "the line runs along the bearing")
	tm.free()


func test_a_ship_that_comes_to_the_same_water_is_not_credited() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(0.2, 0))
	_hear(tm, target, bravo, 5.0, 1.0)
	_hear(tm, target, alpha, 0.0, 10.0)
	var t := _hear(tm, target, bravo, 7.0, 10.0)
	alpha.position = Vector2(6, 0)
	assert_true(t.contributors.has(bravo))
	assert_eq(t.bearing_unit(), alpha)
	_assert_says(t, bravo, 11.0, "ALPHA: BRG 000", "BRAVO: BRG")
	# Once the first has fallen silent the line is the second's, and says so.
	_hear(tm, target, bravo, 7.0, 20.0)
	assert_eq(t.bearing_unit(), bravo)
	_assert_says(t, alpha, 20.0, "BRAVO: BRG 007, 0s ago", "ALPHA: BRG")
	tm.free()


## A fix worked from two bearings decays back to a line with no new report. What is left is the last
## bearing one of them took, not the long axis of the ellipse.
func test_a_decayed_cross_fix_falls_back_on_a_bearing_someone_took() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(16, 0))
	var at := Vector2(8, 3)
	var t: Track
	for second in range(10, 40):
		_hear(tm, target, alpha, Geo.bearing_deg(alpha.position, at), second)
		t = _hear(tm, target, bravo, Geo.bearing_deg(bravo.position, at), second)
	assert_true(t.bearing_only and not t.is_bearing_only(), "the crossed lines give a fix")
	_assert_says(t, bravo, 39.0, "BRAVO", "ALPHA: BRG")
	t.domain = "subsurface"
	var now := 40.0
	while not t.is_bearing_only() and now < 1700.0:
		tm.tick(now, 1.0)
		now += 1.0
	assert_true(t.is_bearing_only())
	assert_true(absf(Geo.heading_delta(t.error_axis_deg, 69.4)) > 5.0, "the ellipse lies on no one's bearing (%.0f)" % t.error_axis_deg)
	var seen := t.bearing_observation()
	assert_eq(seen["by"], "ALPHA")
	assert_eq(seen["time"], 39.0)
	assert_eq(seen["origin"], Vector2.ZERO)
	_assert_says(t, bravo, now, "ALPHA: BRG 069, %s ago" % Track._fmt_age(now - 39.0), "BRAVO: BRG")
	tm.free()


func test_a_lost_reporter_keeps_its_name_on_its_bearing() -> void:
	var tm := TrackManager.new()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var t := _hear(tm, _contact(), alpha, 45.0, 10.0)
	alpha.alive = false
	assert_eq(t.bearing_unit(), null)
	_assert_says(t, _listener("BRAVO", 2, Vector2(40, 0)), 70.0, "ALPHA: BRG 045, 1m ago", "BRAVO")
	assert_eq(TacticalMap.bearing_line_start(t), Vector2.ZERO)
	tm.free()


func test_a_buoy_bearing_names_the_buoy() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var c := _report(target, _listener("ALPHA", 1, Vector2(3, 4)), 90.0)
	c.observer = null
	c.bearing_key = "buoy:7"
	c.source = "sonobuoy"
	c.sensor_name = "Sonobuoy"
	tm.observe_contact("BLUE", c, 10.0, 1.0)
	var t := tm.find_track("BLUE", target)
	_assert_says(t, _listener("BRAVO", 2, Vector2(40, 0)), 15.0, "Sonobuoy: BRG 090, 5s ago", "BRAVO")
	assert_eq(t.bearing_unit(), null)
	assert_eq(TacticalMap.bearing_line_start(t), Vector2(3, 4))
	t.bearing_deg = -1.0
	_assert_says(t, null, 15.0, "Sonobuoy: BRG 090, 5s ago")
	tm.free()


func test_the_bearing_survives_a_save_and_an_older_save_finds_it_in_the_history() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	target.id = 91
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(40, 0))
	var t := _hear(tm, target, alpha, 12.0, 10.0)
	_hear(tm, target, bravo, 90.0, 10.0)
	alpha.position = Vector2(6, 0)
	t.error_axis_deg = 82.0
	var refs := SimSnapshot.Refs.new()
	refs.units_by_id = {91: target, 1: alpha, 2: bravo}
	var saved: Dictionary = bytes_to_var(var_to_bytes(SimSnapshot.fields_of(t, SimSnapshot.TRACK_SKIP, refs)))
	var loaded := Track.new()
	SimSnapshot._fill(loaded, saved, refs, SimSnapshot.TRACK_SKIP)
	assert_eq(loaded.bearing_observation(), t.bearing_observation())
	for field: String in ["bearing_deg", "bearing_from", "bearing_time", "bearing_by", "bearing_unit_id", "bearing_accuracy", "bearing_key"]:
		assert_true(saved.has(field), field)
		saved.erase(field)
	var old := Track.new()
	SimSnapshot._fill(old, saved, refs, SimSnapshot.TRACK_SKIP)
	assert_eq(old.bearing_deg, -1.0)
	assert_eq(old.bearing_observation(), t.bearing_observation())
	assert_eq(old.bearing_unit(), alpha)
	_assert_says(old, bravo, 20.0, "ALPHA: BRG 012, 10s ago", "BRAVO")
	old.bearing_holder = ""
	assert_eq(old.bearing_observation()["by"], "ALPHA", "or by where the last bearing was taken from")
	old.bearing_history.clear()
	assert_true(not old.bearing_observation()["valid"])
	_assert_says(old, bravo, 20.0, "Bearing not recorded, range unresolved", "BRAVO")
	assert_true(not TacticalMap.bearing_line_start(old).is_finite(), "and no line is made up for it")
	tm.free()


func test_a_ranged_contact_is_given_from_the_hooked_unit() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(20, 0))
	var t := _hear(tm, target, alpha, 0.0, 10.0)
	assert_eq(t.history_positions.size(), 0, "the end of a line is not a past position")
	tm.observe_contact("BLUE", SensorContact.make(target, Vector2(0, 20), 0.3, 1.0, 1.0, 20.0, "radar", alpha), 14.0, 1.0)
	assert_true(not t.is_bearing_only() and not t.bearing_observation()["valid"], "a measured plot replaces the bearing")
	assert_eq(t.bearing_deg, -1.0)
	assert_eq(t.history_positions.size(), 1)
	var texts := _readouts(t, bravo, 15.0)
	assert_true(texts[0].contains("RANGE: ~28.3 nm, bearing 315 from BRAVO"), texts[0])
	assert_true(texts[1].contains("BRAVO: BRG 315") and texts[1].contains("~28.3 nm"), texts[1])
	assert_eq(TacticalMap.symbol_position(t), t.position)
	# A boat out of touch is where she last reported from.
	bravo.spec.category = "SSK"
	bravo.spec.domain = "subsurface"
	bravo.comms_enabled = true
	bravo.depth_m = 100.0
	bravo.comms_report = {"position": Vector2(0, 10)}
	assert_true(not SubmarineComms.connected(bravo))
	texts = _readouts(t, bravo, 15.0)
	assert_true(texts[0].contains("RANGE: ~10.0 nm, bearing 000 from BRAVO"), texts[0])
	assert_true(texts[1].contains("BRAVO: BRG 000"), texts[1])
	tm.free()


const FIXTURE := "user://test_bearing_provenance.json"


func _ship(platform: String, callsign: String, faction: String, at: Array) -> Dictionary:
	return {"platform": platform, "callsign": callsign, "faction": faction, "position_nm": at, "heading_deg": 0.0, "speed_kn": 5.0, "radar_on": false}


## The running game with a carrier, two frigates and a boat, paused.
func _battle() -> Main:
	var f := FileAccess.open(FIXTURE, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"id": "bearing", "name": "FIXTURE", "seed": 7, "player_faction": "BLUE",
		"map": {"center_nm": [0, 0], "extent_nm": 100}, "environment": {"sea_state": 2, "visibility_nm": 10},
		"objectives": {"text": "", "victory": [{"id": "watch", "type": "time_elapsed", "seconds": 90000, "text": "Keep the watch"}], "loss": []},
		"units": [_ship("usn_ffg_constellation", "Alpha", "BLUE", [0, 0]), _ship("usn_ffg_constellation", "Bravo", "BLUE", [3, 0]),
			_ship("usn_cvn_nimitz", "USS Dwight D. Eisenhower (CVN 69)", "BLUE", [-20, -20]), _ship("rfn_ssn_yasen_m", "Boat", "RED", [0, 60])],
	}))
	f.close()
	var main := _open(FIXTURE)
	_window(main)
	return main


func _boat(main: Main) -> Unit:
	return main.simulation.unit_manager.units.filter(func(u: Unit) -> bool: return u.faction == "RED")[0]


## The first row's two lines are drawn whole, by the list's own measure.
func _assert_row_fits(list: ItemList) -> void:
	var width := int(list.get_item_rect(0).size.x - 22)
	assert_eq(list._fit_text(UITheme.ui_font(), list.row_titles[0], width, list.title_size), list.row_titles[0])
	assert_eq(list._fit_text(UITheme.ui_font(), list.row_details[0], width, list.detail_size), list.row_details[0], "%d px" % width)


func _end_battle(main: Main) -> void:
	_close(main)
	DirAccess.remove_absolute(FIXTURE)


## Every surface of the running game, read with the reporter moved off and another ship hooked, and
## none of it changing the battle.
func test_every_surface_says_the_same_and_changes_nothing() -> void:
	var main := _battle()
	var sim := main.simulation
	var alpha := _own(main, "Alpha")
	var bravo := _own(main, "Bravo")
	var boat := _boat(main)
	var c := _report(boat, alpha, 30.0)
	c.position = alpha.position + Geo.heading_to_vector(30.0) * 5.0
	c.range_nm = 5.0
	sim.track_manager.observe_contact("BLUE", c, SimClock.sim_time, 1.0)
	var t := sim.track_manager.find_track("BLUE", boat)
	t.domain = "subsurface"
	t.classification = Track.Classification.SURFACE
	t.identity = "HOSTILE"
	alpha.position = Vector2(-4, 0)
	var words := "Alpha: BRG 030, 0s ago, range unresolved"
	assert_eq(BearingText.line(t, SimClock.sim_time), words)
	var torpedo := DataDB.weapon("mk54_lwt")
	for u: Unit in [alpha, bravo]:
		u.roe = Unit.Roe.FREE
	var before := var_to_bytes(SimSnapshot.capture(sim))
	main.map.select_units([bravo])
	main.map.select_track(t)
	main.map.center_on(Vector2.ZERO)
	# The words fit the docked list and are not cut short.
	main.status_boards.open_board(StatusBoards.BOARD_TRACKS)
	_settle(main)
	main.contact_panel.refresh()
	var list := main.contact_panel._list
	assert_true(list.row_details.size() == 1 and list.row_details[0].contains(words.replace("range unresolved", "no range")), str(list.row_details))
	_assert_row_fits(list)
	assert_true(main.contact_panel._detail.text.contains(words), main.contact_panel._detail.text)
	assert_true("\n".join(main.map.track_hover_lines(t)).contains(words))
	assert_true(DataDisplay.rows_text(DataDisplay.track_rows(t, bravo, SimClock.sim_time)).contains(words))
	# The label, the click and the pointer are all at the end of the line as drawn.
	t.position += Vector2(2, 0)
	var end := main.map.world_to_screen(TacticalMap.symbol_position(t))
	assert_eq(main.map._track_at(end), t)
	assert_eq(main.map._symbol_at(end), t)
	main.map._mouse = end
	main.map._hover_sample()
	t.position -= Vector2(2, 0)
	main.orders_panel.set_units([bravo], true)
	main.orders_panel.set_target_track(t)
	main.orders_panel.select_weapon(torpedo)
	main.orders_panel.refresh()
	var envelope: String = main.orders_panel._envelope.text
	assert_true(envelope.contains("range unresolved") and not envelope.contains("RNG") and not envelope.contains("TOF"), envelope)
	main._weapon_control.open_for([bravo], t)
	var shots := 0
	for item: TreeItem in main._weapon_control._items:
		assert_eq(item.get_text(6), "--", item.get_text(0))
		shots += int(item.get_text(7) == "READY")
	assert_true(shots > 0, "a torpedo can still be sent down the bearing")
	assert_true(envelope.contains("ready"), envelope)
	main._air_operations.open_strike([_own(main, "Eisenhower")], t)
	var strike: String = main._air_operations._station_label.text
	assert_true(strike.contains(words), strike)
	main.map.select_units([])
	assert_eq(main.map.toggle_range_circle(), TacticalMap.RangeCircle.OFF, "no range circle about the end of a line")
	assert_eq(var_to_bytes(SimSnapshot.capture(sim)), before, "reading the picture changes nothing in it")
	_end_battle(main)


## The running average steadies a line whose looks scatter. Behind a contact that crosses quickly it
## lagged by up to 16 degrees, and was shown as a bearing taken that second.
func test_the_bearing_shown_keeps_up_with_a_contact_that_crosses_quickly() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var t: Track
	for second in 40:
		var truth := Geo.bearing_deg(Vector2.ZERO, Vector2(-4.0 + 0.2 * second, 2.0))
		t = _hear(tm, target, alpha, truth, second)
		var seen := t.bearing_observation()
		var off := absf(Geo.heading_delta(float(seen["bearing_deg"]), truth))
		assert_true(off <= 0.9001 and off <= 2.0 * float(seen["accuracy_deg"]) + 1e-6, "%.1f degrees off, said to be good to %.1f" % [off, 2.0 * float(seen["accuracy_deg"])])
		t.bearing_deg = -1.0
		assert_near(t.bearing_observation()["bearing_deg"], seen["bearing_deg"], 1e-6, "and an older save reads the same")
		assert_near(t.bearing_observation()["accuracy_deg"], seen["accuracy_deg"], 1e-6)
		t.bearing_deg = seen["bearing_deg"]
	tm.free()
	# Scatter the set is known for does not move the line look by look.
	assert_eq(Track.steadied_bearing(33.0, 30.0, 2.0), Vector2(30.0, 2.0))
	assert_eq(Track.steadied_bearing(35.0, 30.0, 2.0), Vector2(30.0, 2.5), "two deviations reach the look")
	assert_eq(Track.steadied_bearing(1.0, 350.0, 2.0), Vector2(1.0, 2.0))


## While a fix is plotted no listener holds the line. When the one whose bearing was noted falls
## silent, the note passes to one still listening.
func test_a_silent_listener_gives_up_the_bearing_behind_a_fix() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var alpha := _listener("ALPHA", 1, Vector2.ZERO)
	var bravo := _listener("BRAVO", 2, Vector2(16, 0))
	var at := Vector2(8, 3)
	var t: Track
	for second in range(10, 40):
		_hear(tm, target, alpha, Geo.bearing_deg(alpha.position, at), second)
		t = _hear(tm, target, bravo, Geo.bearing_deg(bravo.position, at), second)
	assert_eq(t.bearing_observation()["by"], "ALPHA")
	for second in range(40, 45):
		_hear(tm, target, bravo, Geo.bearing_deg(bravo.position, at), second)
	assert_true(not t.is_bearing_only(), "the fix still stands")
	assert_eq(t.bearing_observation()["by"], "BRAVO")
	assert_eq(t.bearing_observation()["time"], 44.0)
	tm.free()


## A second listener far off takes over the line. The plot, and with it a torpedo's aim, closes on
## the new bearing over several reports; the chart draws the line as heard, as far out as the plot
## lies along it.
func test_a_line_taken_over_by_a_distant_listener_is_as_long_as_the_plot_lies_along_it() -> void:
	var tm := TrackManager.new()
	var target := _contact()
	var t := _hear(tm, target, _listener("ALPHA", 1, Vector2.ZERO), 0.0, 10.0)
	_hear(tm, target, _listener("BRAVO", 2, Vector2(40, 0)), 0.0, 20.0)
	assert_eq(t.bearing_observation()["by"], "BRAVO")
	assert_near(t.position.x, 10.0, 0.01, "the plot is a quarter of the way over")
	assert_true(TacticalMap.symbol_position(t).distance_to(Vector2(40, 20)) < 0.01, str(TacticalMap.symbol_position(t)))
	t.position = Vector2(10, -5)
	assert_true(TacticalMap.symbol_position(t).distance_to(Vector2(40, TrackManager.MIN_BEARING_RANGE_NM)) < 0.01, "never behind the listener")
	tm.free()


## The longest ship's name in the scenarios, with the contact's status, in the docked list.
func test_a_list_row_with_a_long_name_is_not_cut_short() -> void:
	var main := _battle()
	var sim := main.simulation
	var carrier := _own(main, "Eisenhower")
	sim.track_manager.observe_contact("BLUE", _report(_boat(main), carrier, 30.0), SimClock.sim_time, 1.0)
	var t := sim.track_manager.find_track("BLUE", _boat(main))
	main.status_boards.open_board(StatusBoards.BOARD_TRACKS)
	_settle(main)
	for stale: bool in [false, true]:
		if stale:
			t.status = Track.Status.STALE
			SimClock.sim_time += 1250.0
		main.contact_panel.refresh()
		var list := main.contact_panel._list
		_assert_row_fits(list)
		assert_true(list.row_details[0] == "USS Dwight D. Eis…: BRG 030, %s ago, no range" % ("20m" if stale else "0s"), list.row_details[0])
		assert_true(list.row_titles[0].begins_with(t.id + ("  STL 20m  " if stale else "  ACT  ")), list.row_titles[0])
		assert_true(list.get_item_tooltip(0).contains("USS Dwight D. Eisenhower (CVN 69): BRG 030"), "the full name is in the tooltip")
	SimClock.sim_time -= 1250.0
	_end_battle(main)


## Runs `check` while the chart is being drawn, the only time its drawing can be called.
func _while_drawing(main: Main, check: Callable) -> void:
	var ran := [false]
	main.map.draw.connect(func() -> void:
		check.call()
		ran[0] = true, CONNECT_ONE_SHOT)
	main.map.queue_redraw()
	await main.get_tree().process_frame
	assert_true(ran[0], "the chart was drawn")


func _caption_texts(main: Main) -> Array:
	return main.map._chart_captions.map(func(c: Dictionary) -> String: return c.text)


## What the chart draws for a bearing, with the plot standing well off the line.
func test_the_chart_keeps_to_the_drawn_end_of_the_line() -> void:
	var main := _battle()
	var map := main.map
	var sim := main.simulation
	var alpha := _own(main, "Alpha")
	var bravo := _own(main, "Bravo")
	var boat := _boat(main)
	var c := _report(boat, alpha, 30.0)
	c.position = alpha.position + Geo.heading_to_vector(30.0) * 5.0
	sim.track_manager.observe_contact("BLUE", c, SimClock.sim_time, 1.0)
	var t := sim.track_manager.find_track("BLUE", boat)
	t.domain = "subsurface"
	t.classification = Track.Classification.SURFACE
	t.identity = "HOSTILE"
	t.position += Vector2(3, 0)
	var drawn := TacticalMap.symbol_position(t)
	assert_true(drawn.distance_to(t.position) > 2.0)
	map.select_units([])
	assert_eq(map.cycle_priority_track(1), t)
	assert_true(map.screen_to_world(map.size * 0.5).distance_to(drawn) < 0.05, "stepping to it centres on the drawn end")
	# A jammer aimed down the bearing.
	alpha.jam_track = t
	assert_eq(TacticalMap.jam_line(alpha), [alpha.position, drawn] as Array[Vector2])
	alpha.jam_track = null
	# A range circle goes with the range.
	map.select_units([])
	map.select_track(t)
	t.bearing_only = false
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.ARMED)
	assert_eq(map.toggle_range_circle(), TacticalMap.RangeCircle.FIXED)
	map._process(0.0)
	assert_eq(map.range_circle, TacticalMap.RangeCircle.FIXED)
	t.bearing_only = true
	map._process(0.0)
	assert_eq(map.range_circle, TacticalMap.RangeCircle.OFF)
	await _while_drawing(main, func() -> void:
		map._label_queue.clear()
		map._hover.begin(map)
		map._draw_tracks()
		var labels: Array = map._label_queue.filter(func(l: Dictionary) -> bool: return l.key == "t:" + t.id)
		assert_eq(labels.size(), 1)
		assert_eq(labels[0].at, map.world_to_screen(drawn).round(), "the number is at the drawn end")
		# A strike already under way goes on when its contact is down to a bearing.
		var strike := AirMission.new()
		strike.id = 9
		strike.kind = AirMission.Kind.STRIKE
		strike.faction = map.player_faction
		strike.base = _own(main, "Eisenhower")
		strike.target = t
		sim.air_mission_manager.missions.append(strike)
		map._chart_captions.clear()
		map._draw_air_missions()
		assert_eq(_caption_texts(main), [TacticalMap.contact_mission_caption(strike)])
		var caption: Rect2 = map._chart_captions[0].rect
		assert_near(caption.get_center().x, map.world_to_screen(drawn).x, 2.0, "its line ends there too")
		sim.air_mission_manager.missions.erase(strike)
		# The shot preview gives a time only to a ranged contact.
		for u: Unit in [alpha, bravo]:
			u.roe = Unit.Roe.FREE
		map.select_units([bravo])
		map.select_track(t)
		map.weapon_ring = DataDB.weapon("mk54_lwt")
		t.position = Vector2(3, 4)
		for ranged: bool in [false, true]:
			t.bearing_only = not ranged
			map._chart_captions.clear()
			map._draw_weapon_ring()
			var shot: Array = _caption_texts(main).filter(func(text: String) -> bool: return text.begins_with("SEARCH") or text.begins_with("INTERCEPT"))
			assert_eq(shot.size(), 1, str(_caption_texts(main)))
			assert_true(shot[0].begins_with("INTERCEPT ") and shot[0].contains("s") if ranged else shot[0].begins_with("SEARCH, range unresolved"), str(shot))
			assert_eq(RegEx.create_from_string("\\d+s").search(shot[0]) != null, ranged, shot[0])
		map.weapon_ring = null)
	_end_battle(main)


## "Radar jammed on this bearing" is said of the hooked ship's own bearing to a plot, and a contact
## held on another ship's bearing gives her none.
func test_no_jamming_is_worked_out_toward_the_end_of_a_line() -> void:
	var main := _battle()
	var sim := main.simulation
	var bravo := _own(main, "Bravo")
	bravo.radar_on = true
	var boat := _boat(main)
	sim.track_manager.observe_contact("BLUE", _report(boat, _own(main, "Alpha"), 30.0), SimClock.sim_time, 1.0)
	var t := sim.track_manager.find_track("BLUE", boat)
	var jammer := Unit.new()
	jammer.spec = DataDB.platform("usn_ea_ea18g")
	for id: String in jammer.spec.sensor_ids:
		jammer.sensors.append(DataDB.sensor(id))
	jammer.faction = "RED"
	jammer.position = bravo.position + (t.position - bravo.position) * 1.5
	jammer.altitude_m = 9000.0
	var held := Detection.jammers
	Detection.jammers = [jammer]
	main.map.select_units([bravo])
	assert_true(bravo.radar_emitting() and Detection.is_jammed_toward(bravo, t.position), "her radar is jammed that way")
	for ranged: bool in [false, true]:
		t.bearing_only = not ranged
		var card := "\n".join(main.map.track_hover_lines(t))
		assert_eq(card.contains("jammed"), ranged, card)
		var file := main.contact_panel._detail_text(t, bravo, SimClock.sim_time)
		assert_eq(file.contains("jammed"), ranged, file)
	Detection.jammers = held
	_end_battle(main)


## A boat out of touch is measured from where she last reported in the list, as in the Track File.
func test_a_list_row_measures_from_where_a_boat_last_reported() -> void:
	var main := _battle()
	var sim := main.simulation
	var bravo := _own(main, "Bravo")
	var boat := _boat(main)
	sim.track_manager.observe_contact("BLUE", SensorContact.make(boat, Vector2(0, 20), 0.3, 1.0, 1.0, 20.0, "radar", _own(main, "Alpha")), SimClock.sim_time, 1.0)
	bravo.spec = bravo.spec.duplicate()
	bravo.spec.category = "SSK"
	bravo.spec.domain = "subsurface"
	bravo.comms_enabled = true
	bravo.depth_m = 100.0
	bravo.position = Vector2(20, 0)
	bravo.comms_report = {"position": Vector2(0, 10)}
	assert_true(not SubmarineComms.connected(bravo))
	main.map.select_units([bravo])
	main.status_boards.open_board(StatusBoards.BOARD_TRACKS)
	main.contact_panel.refresh()
	assert_true(main.contact_panel._list.row_details[0].begins_with("000  /  ~10 nm"), main.contact_panel._list.row_details[0])
	_end_battle(main)
