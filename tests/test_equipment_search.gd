extends TestCase


func _library() -> PlatformLibrary:
	var lib := PlatformLibrary.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(lib)
	return lib


func _find(lib: PlatformLibrary, text: String) -> void:
	lib._search.text = text
	lib._search.text_changed.emit(text)


func test_aircraft_names_beat_ships_that_mention_them_without_reordering_the_list() -> void:
	var lib := _library()
	_find(lib, "F-35")
	assert_true(lib._title.text.begins_with("F-35"), "open the aircraft when the list also includes flight decks")
	assert_true(lib._specs.any(func(p: PlatformSpec) -> bool: return p.domain == "surface"))
	assert_eq(lib._specs, PlatformLibrary.sorted_catalogue(false).filter(func(p: PlatformSpec) -> bool: return lib._specs.has(p)))
	for id: String in ["usaf_fighter_f35a", "usaf_fighter_f15ex", "usaf_aew_e3", "usn_fighter_fa18e"]:
		var spec := DataDB.platform(id)
		_find(lib, spec.short_name.replace("-", "").replace("/", ""))
		assert_eq(lib._stage._id, id)
		var marked := lib._list.get_selected_items()
		assert_eq(marked.size(), 1)
		if marked.size() == 1:
			assert_eq(lib._specs[lib._spec_index(marked[0])].id, id)
	_find(lib, "air force e3")
	assert_eq(lib._stage._id, "usaf_aew_e3")
	_find(lib, "F/A-18F")
	assert_eq(lib._stage._id, "usn_fighter_fa18f")
	lib.free()


func test_ship_name_and_hull_number_find_a_class_and_respect_domain_and_era() -> void:
	var lib := _library()
	for query in ["USS Nevada", "nevada ohio", "Henry M Jackson", "U.S.S. Nevada 2027"]:
		_find(lib, query)
		assert_eq(lib._stage._id, "usn_sub_ohio", query)
		assert_true(lib._subtitle.text.contains("USS "), "show the name that matched")
	_find(lib, "Nevada 1990")
	assert_true(lib._specs.is_empty())
	_find(lib, "Nevada Tennessee")
	assert_true(lib._specs.is_empty(), "do not combine words from two different boats")
	for query in ["CVN-78", "cvn78", "CVN 78", "Gerald R. Ford"]:
		_find(lib, query)
		assert_eq(lib._stage._id, "usn_cvn_ford", query)
		if query.to_lower().begins_with("cvn"):
			assert_true(lib._subtitle.text.contains("USS Gerald R. Ford (CVN 78)"))
	_find(lib, "DDG-79")
	assert_eq(lib._stage._id, "usn_ddg_arleigh_burke_iia")
	assert_true(lib._subtitle.text.contains("USS Oscar Austin (DDG 79)"))
	lib._domain = "air"
	_find(lib, "USS Nevada")
	assert_true(lib._specs.is_empty())
	lib.inspect("usn_sub_ohio")
	assert_true(not lib._subtitle.text.contains("Nevada"))
	lib.free()


func test_match_identifiers_and_roles_only_within_the_selected_collection() -> void:
	var lib := _library()
	lib._set_mode(true)
	_find(lib, "AIM120")
	assert_eq(lib._stage._id, "aim120_family")
	_find(lib, "AIM-120")
	assert_eq(lib._stage._id, "aim120_family")
	_find(lib, "USAF")
	assert_true(lib._specs.is_empty())
	lib._set_mode(false)
	_find(lib, "airlift 1990")
	assert_true(not lib._specs.is_empty())
	for p: PlatformSpec in lib._specs:
		assert_true(p.id.begins_with("cw90_"))
	lib.free()


func test_era_filter_distinguishes_a_catalogue_title_from_a_shared_hull_name() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	for era in [2, 1]:
		editor._palette_era.select(era)
		for query in ["polar star", "wagb-10"]:
			editor._palette_search.text = query
			editor._fill_palette()
			assert_eq(editor.palette_platform, "cw90_polar" if era == 2 else "uscg_wagb_polar_star", query)
		editor._palette_search.text = "USCGC POLAR STAR (WAGB 10)"
		editor._fill_palette()
		assert_eq(editor.palette_platform, "" if era == 2 else "uscg_wagb_polar_star")
		if era == 2:
			assert_true(editor._palette_specs.is_empty() and not editor._preview.visible)
	editor.free()


func test_palettes_find_an_individual_ship_or_aircraft_and_keep_direct_ids() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	for query: String in ["uss nevada", "nevada ohio", "usn_sub_ohio", "f35a", "air force f15ex", "cvn-78"]:
		editor._palette_search.text = query
		editor._palette_search.text_changed.emit(query)
		var expected := "usn_sub_ohio"
		if query == "cvn-78":
			expected = "usn_cvn_ford"
		elif query == "f35a":
			expected = "usaf_fighter_f35a"
		elif query == "air force f15ex":
			expected = "usaf_fighter_f15ex"
		assert_eq(editor.palette_platform, expected, query)
	editor._open_classes("blue")
	var picker := editor._class_picker
	for query in ["cvn-78", "nevada ohio", "henry m jackson"]:
		picker._search.text = query
		picker._search.text_changed.emit(query)
		assert_eq(picker._shown.size(), 1, query)
		if picker._spec != null:
			assert_eq(picker._spec.id, "usn_cvn_ford" if query == "cvn-78" else "usn_sub_ohio")
	picker.hide()
	editor.free()
