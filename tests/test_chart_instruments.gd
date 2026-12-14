extends TestCase
## The chart's fixed furniture yields to the plot and to smaller screens.


func test_scale_ticks_stay_on_the_same_world_marks_under_pan() -> void:
	for step: float in [60.0, 114.25, 160.0]:
		for origin: float in [-4023.5, -100.0, 0.0, 76.0, 2394.25]:
			var start := ChartInstruments.first_tick(origin, step)
			assert_true(start < 0.0 and start >= -step)
			var steps := (origin - start) / step
			assert_true(is_equal_approx(steps, roundf(steps)))
			assert_true(is_equal_approx(start, ChartInstruments.first_tick(origin - step, step)))


func test_small_chart_symbol_key_and_scale_toggle_all_release_the_stamp() -> void:
	var map := TacticalMap.new()
	map.simulation = Simulation.new()
	map.size = Vector2(1280, 460)
	assert_true(map._show_stamp())
	map.show_key = true
	assert_true(not map._show_stamp())
	map.show_key = false
	map.show_scale = false
	assert_true(not map._show_stamp())
	map.show_scale = true
	map.size = Vector2(552, 230)
	assert_true(not map._show_stamp())
	var relief_key := map.coast_view_key()
	map.show_terrain = false
	assert_true(relief_key != map.coast_view_key(), "relief changes the cached shore strokes too")
	map.simulation.free()
	map.free()


func test_stamp_reads_only_named_local_conditions() -> void:
	assert_eq(ChartInstruments.area_name({"theatre": "  Barents Sea "}), "BARENTS SEA")
	assert_eq(ChartInstruments.area_name({}), "LOCAL CHART")
	assert_eq(ChartInstruments.conditions({}), "")
	assert_eq(ChartInstruments.conditions({"sea_state": 3}), "SEA 3")
	assert_eq(ChartInstruments.conditions({"wind_kn": 14}), "WIND 14 KT")
	assert_eq(ChartInstruments.conditions({"sea_state": 1, "wind_kn": 4.9, "visibility_nm": 8.5}), "SEA 1    WIND 5 KT    VIS 8.5 NM")
	assert_true(ChartRelief.regional_tint("arabian_sea") > ChartRelief.regional_tint("mediterranean"))
	assert_eq(ChartRelief.regional_tint(""), 0.0)


func test_data_picture_only_belongs_to_a_single_own_readout() -> void:
	var display := DataDisplay.new()
	var map := TacticalMap.new()
	display.map = map
	display.simulation = Simulation.new()
	var u := Unit.new()
	u.spec = DataDB.platform("usn_sub_ohio")
	u.faction = "BLUE"
	assert_eq(display.profile_id(), "")
	map.selected.append(u)
	assert_eq(display.profile_id(), "usn_sub_ohio")
	map.select_track(Track.new())
	assert_eq(display.profile_id(), "", "inspecting a contact never displays a profile")
	map.select_track(null)
	map.selected.append(Unit.new())
	assert_eq(display.profile_id(), "")
	map.selected.pop_back()
	u.faction = "RED"
	assert_eq(display.profile_id(), "")
	display.simulation.free()
	display.free()
	map.free()


func test_data_profile_never_shrinks_text_or_enters_the_footer() -> void:
	for width: float in [220.0, 340.0, 492.0, 640.0]:
		for bottom: float in [46.0, 84.0, 126.0, 210.0]:
			for edges: PackedFloat32Array in [PackedFloat32Array([314, 112, 405, 144, 181]), PackedFloat32Array([215, 108]), PackedFloat32Array([540, 550, 566, 523, 579])]:
				var box := DataDisplay.profile_slot(edges, width, 34.0, bottom, 18.0)
				if box.has_area():
					assert_true(box.position.y >= 34.0 and box.end.y <= bottom and box.end.x <= width)
					for i in edges.size():
						var text := Rect2(0, 34 + 18 * i, edges[i], 18)
						assert_true(not box.intersects(text), "profile %s clear of line %s" % [box, text])
	assert_true(DataDisplay.profile_slot(PackedFloat32Array([160, 200, 300]), 640, 34, 126, 18).has_area())
	assert_eq(DataDisplay.profile_slot(PackedFloat32Array([190, 200, 200]), 220, 34, 88, 18), Rect2())


func test_command_strip_releases_icons_when_the_pane_shrinks() -> void:
	var strip := CommandBar.new()
	strip.size = Vector2(1600, 32)
	strip._ready()
	for key: Array in CommandBar.KEYS:
		assert_true(strip.buttons[key[0]].icon != null, key[0])
	strip.size = Vector2(1000, 32)
	strip._fit_icons()
	for key: Array in CommandBar.KEYS:
		assert_true(strip.buttons[key[0]].icon == null)
		assert_eq(strip.buttons[key[0]].text, key[1])
	var pause: Button = strip.buttons["toggle_pause"]
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		assert_eq(pause.get_theme_color("icon_" + state + "_color"), Color.WHITE)
	strip.free()
