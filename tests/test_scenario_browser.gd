extends TestCase
## Drive the desk without Main. The signals must carry the selected path and leave
## the editor and simulation untouched until their owner accepts the request.

var _previous_log := ""


func _open() -> ScenarioMenu:
	_previous_log = CommanderLog.path_override
	CommanderLog.path_override = "user://desk-test-%d.json" % Time.get_ticks_usec()
	var menu := ScenarioMenu.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	return menu


func _close(menu: ScenarioMenu) -> void:
	menu.free()
	CommanderLog.path_override = _previous_log


func _search_for(menu: ScenarioMenu, query: String) -> void:
	menu._search.text = query
	menu._search.text_changed.emit(query)


func _choose(picker: OptionButton, value: Variant) -> void:
	for i in range(1, picker.item_count):
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			picker.item_selected.emit(i)
			return
	assert_true(false, "missing filter value %s" % value)


func test_search_matches_name_and_theatre_and_combines_with_year_and_difficulty() -> void:
	var menu := _open()
	var total := menu._entries.size()
	_search_for(menu, "  ConVOY   Sea  ")
	assert_eq(menu._entries.size(), 1)
	assert_eq(menu._preview.scenario.get("id"), "cold_war_01_convoy")
	_choose(menu._year, 1990)
	_choose(menu._difficulty, "Introductory")
	assert_eq(menu._entries.size(), 1)
	assert_true(not menu._play.disabled and not menu._edit_copy.disabled)
	_choose(menu._difficulty, "Advanced")
	assert_true(menu._entries.is_empty() and menu._preview.scenario.is_empty())
	assert_true(menu._play.disabled and menu._edit_copy.disabled)
	assert_true(menu._mission_title.text.contains("NO MATCH"))
	menu._reset.pressed.emit()
	assert_eq(menu._entries.size(), total)
	assert_true(menu._search.text == "" and menu._year.selected == 0 and menu._difficulty.selected == 0)
	assert_true(not menu._play.disabled and menu._reset.disabled)
	_close(menu)


func test_battles_have_their_own_shelf_and_user_copies_stay_on_my_missions() -> void:
	var menu := _open()
	assert_true(menu._entries.all(func(e: Dictionary) -> bool: return e["collection"] != "battles"))
	_search_for(menu, "none such")
	menu._filters["battles"].pressed.emit()
	assert_true(menu._search.text.is_empty(), "a previous query cannot hide the new shelf")
	assert_true(not menu._entries.is_empty())
	assert_true(menu._entries.all(func(e: Dictionary) -> bool: return e["collection"] == "battles" and not e["custom"]))
	assert_true(menu._new_battle.visible)
	var plans := []
	menu.battle_plans_requested.connect(func() -> void: plans.append(true))
	menu._new_battle.pressed.emit()
	assert_eq(plans.size(), 1)
	var paths := []
	menu.edit_copy_requested.connect(func(path: String) -> void: paths.append(path))
	var source := menu._selected_path()
	menu._edit_copy.pressed.emit()
	assert_eq(paths, [source])
	menu._set_era("operations")
	assert_true(not menu._new_battle.visible)
	menu.refresh(source, true)
	assert_eq(menu._era, "battles")
	assert_eq(menu._selected_path(), source)
	assert_eq(ScenarioMenu.shelf_for({"collection": "battles", "custom": true}), "custom")
	menu._set_era("custom")
	assert_true(menu._new_battle.visible)
	menu._new_battle.pressed.emit()
	assert_eq(plans.size(), 2)
	_close(menu)


func test_my_missions_orders_numbered_titles_and_reveals_a_new_copy_after_search() -> void:
	var menu := _open()
	# Use two real files as read-only fixtures. No test mission enters the player's storage.
	var later: Dictionary = menu._entries[0].duplicate()
	var earlier: Dictionary = menu._entries[1].duplicate()
	later.merge({"custom": true, "name": "Exercise 10", "order": 0}, true)
	earlier.merge({"custom": true, "name": "Exercise 2", "order": 999}, true)
	menu._all_entries = [later, earlier]
	menu._set_era("custom")
	assert_eq(menu._entries[0]["name"], "Exercise 2")
	_search_for(menu, "exercise 2")
	assert_eq(menu._entries.size(), 1)
	menu.show_saved(later["path"])
	assert_eq(menu._selected_path(), later["path"])
	assert_eq(menu._entries.size(), 2)
	assert_true(menu._reset.disabled)
	_close(menu)


func test_copies_with_the_same_name_are_numbered_by_filename_and_keep_their_paths() -> void:
	var entries := [
		{"name": "North", "custom": false},
		{"name": "North", "custom": true, "path": "custom_10.json"},
		{"name": "North", "custom": true, "path": "custom_2.json"},
		{"name": "River", "custom": true, "path": "custom_1.json"},
	]
	ScenarioIndex._label_copies(entries)
	assert_eq(entries[0].name, "North")
	assert_eq(entries[1].name, "North  [2]")
	assert_eq(entries[1].path, "custom_10.json")
	assert_eq(entries[2].name, "North  [1]")
	assert_eq(entries[3].name, "River")


func test_search_preserves_campaign_locks_and_shortcuts_clear_incompatible_filters() -> void:
	var menu := _open()
	var requests := []
	menu.edit_copy_requested.connect(func(path: String) -> void: requests.append(path))
	menu.scenario_chosen.connect(func(path: String) -> void: requests.append(path))
	menu._set_era("campaigns")
	_search_for(menu, "Iceland")
	assert_eq(menu._entries.size(), 1)
	assert_true(menu._play.disabled and menu._edit_copy.disabled)
	assert_true(menu._play_reason.text.contains("NORTHERN CONVOY"))
	menu._on_edit_copy()
	menu._on_play()
	assert_true(requests.is_empty())
	menu._intro.pressed.emit()
	assert_eq(requests, [ScenarioMenu.INTRO_PATH])
	assert_eq(menu._era, "training")
	assert_eq(menu._selected_path(), ScenarioMenu.INTRO_PATH)
	assert_true(menu._reset.disabled)
	_close(menu)
