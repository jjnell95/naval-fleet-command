extends TestCase
## Workshop chart markers share the same screen geometry for rendering and selection.

const CARRIER := "usn_cvn_nimitz"
const AIRCRAFT := "usn_helo_mh60r"


func test_the_deck_and_its_aircraft_have_distinct_click_targets() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	var chart := editor._chart
	chart.size = Vector2(680, 490)
	chart.center = Vector2.ZERO
	chart.ppn = 3
	editor.scenario["units"] = [
		{"platform": AIRCRAFT, "callsign": "Deck 1", "home": "Carrier"},
		{"platform": AIRCRAFT, "callsign": "Free", "position_nm": [-24.5, 15.25]},
		{"platform": AIRCRAFT, "callsign": "Away", "home": "Carrier", "position_nm": [37.75, -15.5]},
		{"platform": CARRIER, "callsign": "Carrier", "position_nm": [5, 10]},
		{"platform": AIRCRAFT, "callsign": "Deck 2", "home": "Carrier"},
	]
	var hosts := {}
	var drawn := chart._marker_positions(hosts)
	assert_eq(hosts, {0: 3, 4: 3}, "only the aircraft whose position comes from the deck are fanned")
	assert_eq(drawn[1], chart.w2s(Vector2(-24.5, 15.25)))
	assert_eq(drawn[2], chart.w2s(Vector2(37.75, -15.5)), "an explicit east/north position wins over home")
	assert_eq(drawn[3], chart.w2s(Vector2(5, 10)))
	for i in drawn.size():
		assert_eq(chart._unit_at(drawn[i]), i, "screen point of marker %d picks the same row" % i)
		chart._left_down(drawn[i])
		assert_eq(editor.selected_index, i)
	assert_eq(chart._unit_at(drawn[1] + Vector2(13, 0)), 1, "normal chart markers keep their pick radius")
	assert_eq(chart._unit_at(drawn[1] + Vector2(16, 0)), -1)
	assert_eq(editor.scenario["units"].size(), 5, "clicking the fan never places an extra unit")
	editor.free()


func test_large_wing_wraps_inside_each_chart_corner_and_tracks_pan_and_zoom() -> void:
	var editor := ScenarioEditor.new()
	var chart := ScenarioEditor.Chart.new()
	chart.editor = editor
	chart.size = Vector2(580, 460)
	editor.scenario = {"units": [{"platform": CARRIER, "callsign": "Deck", "position_nm": [0, 0]}]}
	for i in 75:
		editor.scenario.units.append({"platform": AIRCRAFT, "home": "Deck", "callsign": "Aircraft %d" % (i + 1)})
	for corner: Vector2 in [Vector2(6, 6), Vector2(574, 6), Vector2(6, 454), Vector2(574, 454)]:
		chart.ppn *= 1.25
		chart.center = Vector2(chart.size.x * .5 - corner.x, corner.y - chart.size.y * .5) / chart.ppn
		var points := chart._marker_positions()
		assert_true(points[0].is_equal_approx(corner))
		var rows := {}
		var columns := {}
		for i in range(1, points.size()):
			assert_true(Rect2(Vector2(8, 8), chart.size - Vector2(16, 16)).has_point(points[i]), "the whole symbol fits")
			assert_eq(chart._nearest_marker(points, points[i]), i, "every deck slot can be picked")
			rows[points[i].y] = true
			columns[points[i].x] = true
		assert_true(rows.size() > 1 and columns.size() > 1, "large wings wrap into a compact grid")
		assert_eq(chart._unit_at(points[0]), 0, "the host stays selectable beyond the fan")
		assert_eq(chart._unit_at(points[75]), 75, "the last aircraft moves with its deck after pan and zoom")
	chart.free()
	editor.free()
