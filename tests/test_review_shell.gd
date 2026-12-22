extends "res://tests/command_case.gd"
## Work the game used to lose without a word: a mission replaced in the editor, an engagement when
## the window closed, and a browser tab closed by one of the game's own shortcuts.


func _with_autosaves(main: Main) -> void:
	main._scripted_session = false
	main._autosave_enabled = true
	main._holds_the_door = true


func _saves() -> int:
	var dir := DirAccess.open(SaveGame.root_override)
	return 0 if dir == null else Array(dir.get_files()).filter(func(f: String) -> bool: return f.begins_with("auto")).size()


func _built(editor: ScenarioEditor) -> void:
	editor.new_scenario()
	editor._checkpoint()
	editor.scenario["name"] = "MY UNSAVED WORK"
	editor.scenario["units"].append({"platform": "usn_ddg_burke_iii", "callsign": "USS Test", "faction": "BLUE", "position_nm": [0, 0]})


# --- The editor -----------------------------------------------------------------------------------

func test_opening_a_mission_asks_before_it_replaces_unsaved_work() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.show()
	_built(editor)
	assert_true(editor.has_unsaved_work())
	editor._load_menu.select(1)
	editor._on_load_selected(1)
	var dialog := ConfirmDiscard.asking(editor)
	assert_true(dialog != null and dialog.question().contains("MY UNSAVED WORK"), "it asks, by name")
	assert_eq(editor.scenario["name"], "MY UNSAVED WORK", "and has replaced nothing yet")
	assert_eq(editor._load_menu.selected, 0, "the list goes back to its title")
	dialog._answer(false)
	assert_eq((editor.scenario["units"] as Array).size(), 1, "keeping leaves it as it was")
	editor._on_load_selected(1)
	ConfirmDiscard.asking(editor)._answer(true)
	assert_true(editor.scenario["name"] != "MY UNSAVED WORK", "opening anyway opens it")
	assert_true(not editor.has_unsaved_work(), "and nothing has been changed since")
	editor._on_load_selected(2)
	assert_eq(ConfirmDiscard.asking(editor), null, "an untouched mission is replaced without a question")
	editor.free()


func test_importing_text_asks_too_and_keeps_text_that_will_not_load() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.show()
	_built(editor)
	editor._import_json()
	editor._json_text.text = "{ not json"
	editor._import_text()
	assert_eq(ConfirmDiscard.asking(editor), null, "nothing to ask about text that will not load")
	assert_eq(editor.scenario["name"], "MY UNSAVED WORK")
	assert_true(editor._json_popup.visible and editor._json_error.visible and editor._json_error.text != "", "it says why, over the text")
	editor._json_text.text = JSON.stringify({"name": "PASTED", "units": []})
	editor._import_text()
	assert_true(ConfirmDiscard.asking(editor) != null and not editor._json_popup.visible, "good text asks first")
	ConfirmDiscard.asking(editor)._answer(true)
	assert_eq(editor.scenario["name"], "PASTED")
	editor.free()


func test_a_mission_put_aside_by_new_still_counts_as_unsaved() -> void:
	var editor := ScenarioEditor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor.show()
	_built(editor)
	editor.new_scenario()
	assert_true(editor.has_unsaved_work(), "UNDO holds the only copy")
	editor._on_load_selected(1)
	assert_true(ConfirmDiscard.asking(editor) != null and ConfirmDiscard.asking(editor).question().contains("MY UNSAVED WORK"), "and the question names it")
	ConfirmDiscard.asking(editor)._answer(false)
	editor.undo()
	assert_eq(editor.scenario["name"], "MY UNSAVED WORK")
	editor.free()


# --- Closing the game -----------------------------------------------------------------------------

func test_closing_the_window_saves_the_engagement() -> void:
	var main := _open("northern_passage.json")
	_with_autosaves(main)
	var quits := [0]
	main._quit = func() -> void: quits[0] += 1
	SimClock.sim_time = 500.0
	assert_true(main.has_unsaved_work())
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_saves(), 1, "the engagement is on disk")
	assert_eq(quits[0], 1, "and then the game closes")
	assert_true(not main.has_unsaved_work())
	_close(main)


func test_closing_the_window_asks_about_a_mission_being_built() -> void:
	var main := _open("northern_passage.json")
	_with_autosaves(main)
	var quits := [0]
	main._quit = func() -> void: quits[0] += 1
	_built(main._editor)
	SimClock.sim_time = 500.0
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(quits[0], 0)
	assert_true(ConfirmDiscard.asking(main) != null and ConfirmDiscard.asking(main).question().contains("MY UNSAVED WORK"))
	ConfirmDiscard.asking(main)._answer(false)
	assert_eq(quits[0], 0, "staying stays")
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(quits[0], 1, "closing again over the question is an answer")
	assert_eq(_saves(), 1, "and the engagement behind the editor is saved on the way out")
	_close(main)


func test_staying_once_does_not_make_the_next_question_about_closing() -> void:
	var main := _open("northern_passage.json")
	_with_autosaves(main)
	var quits := [0]
	main._quit = func() -> void: quits[0] += 1
	_built(main._editor)
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ConfirmDiscard.asking(main)._answer(false)
	main._editor.new_scenario()
	main._editor._history.clear()
	SimClock.sim_time = 900.0
	main._request_restart()
	assert_true(ConfirmDiscard.asking(main) != null, "restart asks its own question")
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(quits[0], 1)
	assert_eq(_saves(), 1, "closing over it still saves the engagement")
	_close(main)


func test_a_quicksave_leaves_nothing_to_warn_about_until_the_clock_runs_on() -> void:
	var main := _open("northern_passage.json")
	_with_autosaves(main)
	SimClock.sim_time = 60.0
	assert_true(main.has_unsaved_work())
	main.quicksave()
	assert_true(not main.has_unsaved_work())
	SimClock.sim_time = 61.0
	assert_true(main.has_unsaved_work())
	_close(main)


func test_the_page_asks_before_it_closes_on_unsaved_work() -> void:
	var page := FileAccess.get_file_as_string("res://docs/play/index.html")
	if page.is_empty():
		return  # an exported copy carries no page
	assert_true(page.contains("beforeunload") and page.contains("window.nfcUnsaved"))


# --- Keys, times and words ------------------------------------------------------------------------

func test_no_advertised_shortcut_closes_or_opens_a_browser_tab() -> void:
	var main := _open("northern_passage.json")
	var listed := "\n".join(KeyCommands.all_rows())
	for action: Dictionary in main._palette_actions():
		listed += "\n" + str(action.get("shortcut", ""))
	listed += FileAccess.get_file_as_string("res://scripts/ui/cds_menus.gd")
	listed += FileAccess.get_file_as_string("res://scripts/ui/briefing_panel.gd")
	for reserved in ["Ctrl-L / S / W", "Ctrl+W", "Ctrl+T", "Ctrl+N", "/ S / W"]:
		assert_true(not listed.contains(reserved), "%s belongs to the browser" % reserved)
	var before := main.regional.show_radar_coverage
	_key(main, KEY_L, true)
	assert_eq(main.regional.show_radar_coverage, not before, "Shift+L shades radar coverage")
	_close(main)


func test_save_times_are_the_players_own() -> void:
	assert_eq(SavedEngagements.local_time_text(1735758900, -360), "2025-01-01 13:15")
	assert_eq(SavedEngagements.local_time_text(1735687800, 60), "2025-01-01 00:30", "past midnight by the player's clock")


func test_ctrl_click_zooms_with_classic_keys_not_classic_rules() -> void:
	var main := _open("northern_passage.json", GameOptions.classic())
	assert_true(not main.map.classic_zoom)
	main.set_classic_keys(true, false)
	assert_true(main.map.classic_zoom)
	_close(main)
