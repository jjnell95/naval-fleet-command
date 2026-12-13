extends "res://tools/fleet_command_playtest_run.gd"
## Verify desk, filters, safe duplication, Undo and a freshly authored game.

func run(scene_tree: SceneTree) -> void:
	output_dir = "res://work/battle-plans"
	await _start_scene(scene_tree)
	SaveGame.root_override = output_dir.path_join("saves")
	if ScenarioIndex.user_root() == ScenarioIndex.USER_ROOT:
		checks["supply --scenario-storage to isolate authored files"] = false
		_finish()
		return
	var desk := main._menu
	await _click_control(_button_named(desk, "BATTLES"))
	checks["battles shelf"] = desk._era == "battles" and desk._new_battle.visible and desk._entries.all(ScenarioMenu.is_saved_battle)
	await _move(Vector2(3, 3))
	await _shot("battles")
	await _click_control(_button_named(desk, "OPERATIONS"))
	await _type_in(desk._search, "Northern Convoy")
	checks["search matches title"] = desk._entries.size() == 1 and desk._entries[0].id == "cold_war_01_convoy"
	await _click_control(desk._edit_copy)
	var editor := main._editor
	checks["edit copy creates unsaved draft"] = editor.visible and editor.opened_path() == "" and str(editor.scenario.id).begins_with("custom_copy_")
	if not editor.visible:
		_finish()
		return
	var draft := editor.scenario.duplicate(true)
	await _shot("editor")
	await _click_control(_button_named(editor, "BATTLE PLANS"))
	var plans := main._planner
	checks["opens from editor"] = plans.visible and not editor.visible
	if not plans.visible:
		_finish()
		return
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["cancel keeps editor intact"] = editor.visible and editor.scenario == draft
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	await _click_control(_button_named(desk, "BATTLES"))
	await _click_control(desk._new_battle)
	checks["opens from desk"] = plans.visible
	if not plans.visible:
		_finish()
		return
	for field: String in ["goal", "blue", "red", "weather", "year", "region"]:
		var option: OptionButton = plans._controls[field]
		var index := {"goal": 2, "blue": 2, "red": 1, "weather": 1, "year": 1, "region": 0}
		option.select(index[field])
		option.item_selected.emit(option.selected)
	await _click_control(plans._coasts)
	await _type_in(plans._title, "Morning Watch")
	await _move(Vector2(3, 3))
	await _shot("planner")
	checks["controls fit"] = _fits(plans._play) and _fits(plans._edit) and _fits(plans._preview) and _fits(plans._coasts)
	checks["preview includes a named transit and a viable clock"] = plans._draft.objectives.victory[0].get("callsigns") == ["BLUE 01"] and plans._draft.year == 1990 and plans._window.value == 300
	checks["both forces have recognition briefs"] = plans._draft.recognition_affiliations.size() == 2
	await _click_control(plans._edit)
	checks["generated mission can be edited"] = editor.visible and editor.scenario.has("battle_plan")
	checks["author's mission name opens in editor"] = editor.scenario.name == "Morning Watch"
	await _click_control(_button_named(editor, "UNDO"))
	checks["undo restores the independent copy"] = editor.scenario == draft
	await _click_control(_button_named(editor, "BATTLE PLANS"))
	checks["next draft offers a fresh automatic name"] = plans._title.text == "" and plans._title.placeholder_text == plans._draft.name
	await _type_in(plans._title, "  Second Watch  ")
	await _click_control(plans._play)
	var path := editor.opened_path()
	checks["saved only to test storage"] = path.begins_with(ScenarioIndex.user_root()) and FileAccess.file_exists(path)
	checks["save and play uses the chosen title"] = ScenarioLoader.load_file(path).get("name") == "Second Watch"
	checks["play opens the new briefing"] = main._briefing.visible and main.simulation.scenario_path == path
	if main._briefing.visible:
		await _click_control(main._briefing._plan)
		checks["new mission starts paused"] = SimClock.paused and main._command_taken
		await _key_in(main.get_viewport(), KEY_O)
		checks["board can issue station orders in generated game"] = main._sailing.visible and not main._sailing._send.disabled
		await _shot("new-battle")
	_finish()
