extends TestCase
## A flight option shown in Reference uses F3's real data, including when
## two transports share a family name but serve different roles.


func _catalogue() -> PlatformLibrary:
	var lib := PlatformLibrary.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(lib)
	return lib


func test_passenger_search_shows_only_aircraft_that_can_book_a_group_in_the_chosen_era() -> void:
	var lib := _catalogue()
	for era in ["1990", "2027"]:
		var names: Array[String] = []
		lib._filter("evacuate " + era, [], false)
		for p: PlatformSpec in lib._specs:
			assert_true(p.evacuation_seats > 0, p.id)
			assert_eq(p.id.begins_with(DataDB.COLD_WAR_PREFIX), era == "1990")
			names.append(p.id)
		for p: PlatformSpec in DataDB.all_platforms():
			if p.evacuation_seats > 0 and p.id.begins_with(DataDB.COLD_WAR_PREFIX) == (era == "1990"):
				assert_true(names.has(p.id), p.id)
		assert_true(names.has("cw90_c9a" if era == "1990" else "usn_c37b"))
	lib._filter("C-9B cargo")
	assert_eq(lib._specs, [DataDB.platform("cw90_c9b")])
	lib._filter("C-9A cargo")
	assert_true(lib._specs.is_empty())
	lib.free()


func test_the_library_shows_the_right_flights_without_carrying_them_between_entries() -> void:
	var lib := _catalogue()
	lib._filter("", [], false)
	for id: String in ["cw90_c9b", "cw90_c9a", "uscg_mh60t", "usaf_c37a", "usn_c37b", "usaf_c5m"]:
		var spec := DataDB.platform(id)
		lib._select(lib._specs.find(spec))
		assert_eq(lib._loadout.get_child_count(), 1, id)
		var strip := lib._loadout.get_child(0) as SupportFlightStrip
		assert_true(strip != null)
		if strip == null:
			continue
		var options := {}
		for item: Array in strip.options:
			options[item[0]] = item[1]
		assert_eq(options.has("CARGO"), spec.airlift_capacity > 0)
		assert_eq(options.has("EVACUATE"), spec.evacuation_seats > 0)
		assert_eq(options.has("RESCUE"), spec.rescue_seats > 0)
		if spec.sensor_ids.is_empty():
			assert_true(not lib._detail.text.to_upper().contains("SENSOR FIT"))
		match id:
			"cw90_c9b": assert_eq(options, {"EVACUATE": "20 people", "CARGO": "2 crates"})
			"cw90_c9a": assert_eq(options, {"EVACUATE": "18 people"})
			"uscg_mh60t": assert_eq(options, {"CARGO": "1 crate", "RESCUE": "4 people"})
			"usaf_c37a", "usn_c37b": assert_eq(options, {"EVACUATE": "6 people"})
			"usaf_c5m": assert_eq(options, {"EVACUATE": "40 people", "CARGO": "6 crates"})
	lib._select(lib._specs.find(DataDB.platform("usaf_kc46a")))
	assert_eq(lib._loadout.get_child_count(), 0)
	assert_eq(lib._loadout_title.text, "UNARMED PLATFORM")
	lib.free()
