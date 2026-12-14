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


func test_battles_shelf_offers_a_new_battle_and_lists_only_saved_battles() -> void:
	var menu := _open()
	assert_true(menu._entries.all(func(e: Dictionary) -> bool: return not e["custom"]), "the desk opens on the shipped operations")
	# Two real files stand in for the player's own missions, read-only: a battle saved from Battle
	# Plans carries the planner's recipe, an edited copy of a mission does not.
	var battle: Dictionary = menu._entries[0].duplicate()
	var copy: Dictionary = menu._entries[1].duplicate()
	battle.merge({"custom": true, "name": "Morning Watch", "battle_plan": true}, true)
	copy.merge({"custom": true, "name": "Convoy (copy)", "collection": "battles", "battle_plan": false}, true)
	# Only the shipped missions beside them, whatever the developer's own library holds.
	var shipped := menu._all_entries.filter(func(e: Dictionary) -> bool: return not e["custom"])
	menu._all_entries = shipped + [battle, copy]
	_search_for(menu, "none such")
	menu._filters["battles"].pressed.emit()
	assert_true(menu._search.text.is_empty(), "a previous query cannot hide the new shelf")
	assert_eq(menu._entries.map(func(e: Dictionary) -> String: return e["name"]), ["Morning Watch"], "only the saved battle, no shipped mission and no plain copy")
	assert_true(menu._new_battle.visible and not menu._play.disabled)
	var plans := []
	menu.battle_plans_requested.connect(func() -> void: plans.append(true))
	menu._new_battle.pressed.emit()
	assert_eq(plans.size(), 1)
	var paths := []
	menu.edit_copy_requested.connect(func(path: String) -> void: paths.append(path))
	var source := menu._selected_path()
	assert_eq(source, battle["path"])
	menu._edit_copy.pressed.emit()
	assert_eq(paths, [source])
	menu._set_era("operations")
	assert_true(not menu._new_battle.visible)
	assert_true(menu._entries.all(func(e: Dictionary) -> bool: return not e["custom"]))
	# My Missions lists everything the player owns, the saved battle included.
	assert_eq(ScenarioMenu.shelf_for(battle), "custom")
	assert_eq(ScenarioMenu.shelf_for({"collection": "battles", "custom": true}), "custom")
	assert_true(ScenarioMenu.is_saved_battle(battle) and not ScenarioMenu.is_saved_battle(copy))
	assert_true(not ScenarioMenu.is_saved_battle({"custom": false, "battle_plan": true}), "a shipped mission is never a saved battle")
	menu._set_era("custom")
	assert_eq(menu._entries.map(func(e: Dictionary) -> String: return e["name"]), ["Convoy (copy)", "Morning Watch"])
	assert_true(menu._new_battle.visible)
	menu._new_battle.pressed.emit()
	assert_eq(plans.size(), 2)
	# With no battle saved the shelf still opens, says what to do and keeps NEW BATTLE in reach.
	menu._all_entries = shipped
	menu._set_era("battles")
	assert_true(menu._entries.is_empty() and menu._play.disabled and menu._new_battle.visible)
	assert_true(menu._mission_title.text.contains("BATTLE") and menu._mission_meta.text.contains("NEW BATTLE"))
	assert_eq(menu._play_reason.text, "NO SAVED BATTLE YET")
	_close(menu)


## The index says which of the player's missions the planner built, so the Battles shelf can list
## them; coming back from one played off that shelf returns to it.
func test_a_battle_saved_from_battle_plans_is_listed_on_the_battles_shelf() -> void:
	var doc := preload("res://scripts/simulation/battle_plans.gd").build({"goal": 0, "seed": 412})
	assert_true(not doc.is_empty() and doc.has("battle_plan"))
	# Its own file name, so a battle the developer saved is never touched.
	doc["id"] = "custom_battle_shelf_probe_%d" % OS.get_process_id()
	ScenarioIndex.ensure_user_dir()
	var path := ScenarioIndex.custom_path(str(doc.id))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(ScenarioWorkshop.export_scenario(doc)))
	file.close()
	ScenarioIndex.forget(path)
	var menu := _open()
	var on_shelf := func() -> bool: return menu._entries.any(func(e: Dictionary) -> bool: return e["path"] == path)
	assert_true(not on_shelf.call(), "a saved battle is not a shipped operation")
	menu._set_era("battles")
	assert_true(on_shelf.call())
	assert_true(menu._entries.all(ScenarioMenu.is_saved_battle))
	menu.refresh(path, true)
	assert_eq(menu._era, "battles", "a battle played from the Battles shelf comes back to it")
	assert_eq(menu._selected_path(), path)
	assert_true(not menu._play.disabled)
	menu._set_era("custom")
	assert_true(on_shelf.call(), "My Missions lists it too")
	menu._set_era("operations")
	menu.refresh(path, true)
	assert_eq(menu._era, "custom", "from anywhere else a mission of the player's own returns to My Missions")
	_close(menu)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	ScenarioIndex.forget(path)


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


func test_campaign_progress_does_not_push_accept_off_a_compact_desk() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1280, 720)
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	(Engine.get_main_loop() as SceneTree).root.add_child(port)
	var menu := ScenarioMenu.new()
	port.add_child(menu)
	for shelf in ["operations", "training", "campaigns", "battles", "custom", "operations"]:
		menu._set_era(shelf)
		for i in 4:
			for label in menu.find_children("*", "Label", true, false):
				label.update_minimum_size()
			menu.propagate_notification(Container.NOTIFICATION_SORT_CHILDREN)
		assert_true(menu.size.x <= port.size.x and menu.size.y <= port.size.y, shelf + " must fit the window")
		for control: Control in [menu._play, menu._new_battle, menu._preview, menu._options_menu]:
			if control.is_visible_in_tree():
				assert_true(port.get_visible_rect().encloses(control.get_global_rect()), shelf + " " + control.name)
	port.free()


func test_preview_has_its_own_regional_floor_even_during_another_operation() -> void:
	var sc := ScenarioLoader.load_file("res://data/scenarios/aegis_bastion.json")
	var gulf := ScenarioLoader.load_file("res://data/scenarios/gulf_01_hormuz.json")
	Bathymetry.load_for(sc)
	var active := Bathymetry.region
	var shape := Bathymetry.world_rect()
	var before := Bathymetry.generation
	var preview := ScenarioPreview.new()
	preview.set_scenario(gulf)
	(Engine.get_main_loop() as SceneTree).root.add_child(preview)
	preview.size = Vector2(412, 240)
	assert_eq(preview._source.region, gulf.map.chart_region)
	assert_true(preview._source.region != active)
	assert_true(preview._land.mesh != null)
	assert_eq(preview._bathymetry.get_shader_parameter("depth_raster"), 1.0)
	var image: Texture2D = preview._bathymetry.get_shader_parameter("land_tex")
	assert_eq(image, ChartRelief.region_rasters(gulf.map.chart_region).land)
	assert_eq(preview._hypsometry.get_shader_parameter("land_tex"), image)
	var origin: Vector2 = preview._bathymetry.get_shader_parameter("view_origin_nm")
	var ppn: float = preview._bathymetry.get_shader_parameter("px_per_nm")
	assert_true(preview._land.position.is_equal_approx(Vector2(-origin.x, origin.y) * ppn))
	for u: Dictionary in preview.label_layout().force:
		assert_true(not u.rival)
	gulf.map.open_water = true
	gulf.terrain.land = []
	preview.set_scenario(gulf)
	assert_eq(preview._bathymetry.get_shader_parameter("depth_raster"), 0.0)
	assert_true(preview._land.mesh == null)
	preview.set_scenario({})
	assert_true(not preview._sea.visible)
	assert_eq(Bathymetry.region, active)
	assert_eq(Bathymetry.world_rect(), shape)
	assert_eq(Bathymetry.generation, before)
	preview.free()
	Bathymetry.clear()


func test_creation_choices_keep_one_action_when_switching_empty_shelves() -> void:
	var menu := _open()
	menu._all_entries = menu._all_entries.filter(func(e: Dictionary) -> bool: return not e["custom"])
	var actions := []
	menu.battle_plans_requested.connect(func() -> void: actions.append("battle"))
	menu.editor_requested.connect(func() -> void: actions.append("editor"))
	var home := menu._new_battle.get_parent()
	var order := home.get_children()
	for tab in ["custom", "battles", "custom"]:
		menu._set_era(tab)
		assert_true(menu._starters.visible and not menu._detail.visible)
		assert_true(menu._starters.is_ancestor_of(menu._new_battle))
		var pictures := menu._starters.find_children("*", "TextureRect", true, false)
		assert_eq(pictures.size(), 2)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		for picture: TextureRect in pictures:
			assert_true(picture.texture != null)
			picture.gui_input.emit(click)
		assert_eq(actions, ["battle", "editor"])
		actions.clear()
		_search_for(menu, "a missing mission")
		assert_true(not menu._starters.visible and menu._detail.visible)
		assert_eq(home.get_children(), order)
		_search_for(menu, "")
		assert_true(menu._starters.visible)
		menu._set_era("operations")
		assert_eq(home.get_children(), order)
		assert_true(not menu._new_battle.visible and not menu._play.disabled)
	_close(menu)
