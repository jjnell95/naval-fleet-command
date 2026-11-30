extends TestCase
## The front end as a player meets it: the desk's buttons say what they do and why one is out,
## text fits the boxes it is shown in, and work is never thrown away on one click.

var _log_path := ""


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


## A desk on its own, reading a scratch commander's log so a test never sees the player's record.
func _desk() -> ScenarioMenu:
	_log_path = CommanderLog.path_override
	CommanderLog.path_override = "user://test-frontend-one-log-%d.json" % Time.get_ticks_usec()
	var menu := ScenarioMenu.new()
	_root().add_child(menu)
	return menu


func _drop_desk(menu: ScenarioMenu) -> void:
	menu.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommanderLog.path()))
	CommanderLog.path_override = _log_path


## The mean colour a style box paints its face in, top and bottom.
static func _face(style: StyleBox) -> Color:
	var s := style as JfcStyle
	if s == null:
		return Color.TRANSPARENT
	var top := s.face_top if s.face_top.a > 0.0 else s.face
	return s.face.lerp(top, 0.5)


# --- The desk's ACCEPT and CANCEL ----------------------------------------------------------

func test_desk_accept_and_cancel_are_worded_buttons_and_a_locked_step_says_which_win_opens_it() -> void:
	var menu := _desk()
	assert_eq(menu._play.text, "ACCEPT", "ACCEPT says what it is on its own face")
	assert_eq(menu._close.text, "CANCEL")
	assert_eq(menu._play.theme_type_variation, "MenuBigButton", "the same big bevel as the rest of the desk")
	assert_eq(menu._close.theme_type_variation, "MenuBigButton")
	assert_true(not menu._play.disabled, "an authored operation can be accepted")
	assert_eq(menu._play_reason.text, "", "and nothing is said against it")
	menu._set_era("campaigns")
	menu._list.select(1)
	menu._on_selected(1)
	assert_true(menu._play.disabled, "the second step of a new campaign is locked")
	var reason := menu._play_reason.text
	assert_true(reason.begins_with("LOCKED"), "the reason is shown beside ACCEPT: " + reason)
	assert_true(reason.contains("NORTHERN CONVOY"), "naming the operation to win first: " + reason)
	assert_true(reason.contains("60%"), "and the result it needs: " + reason)
	assert_true(menu._play_reason.visible and menu._play_reason.clip_text, "visible, and clipped if a long name meets a narrow screen")
	menu._list.select(0)
	menu._on_selected(0)
	assert_true(not menu._play.disabled and menu._play_reason.text == "", "the open step clears it")
	_drop_desk(menu)


func test_a_disabled_desk_button_looks_out_of_use() -> void:
	var t := UITheme.build()
	var on := _face(t.get_stylebox("normal", "MenuBigButton"))
	var off := _face(t.get_stylebox("disabled", "MenuBigButton"))
	assert_true(absf(on.get_luminance() - off.get_luminance()) > 0.12, "the face changes visibly: %s against %s" % [on, off])
	var ink := t.get_color("font_color", "MenuBigButton")
	var faded := t.get_color("font_disabled_color", "MenuBigButton")
	var contrast_on := absf(ink.get_luminance() - on.get_luminance())
	var contrast_off := absf(faded.get_luminance() - off.get_luminance())
	assert_true(contrast_off < contrast_on * 0.6, "the lettering fades into it: %.2f against %.2f" % [contrast_off, contrast_on])


# --- The GAMEPLAY summary ------------------------------------------------------------------

## Every summary the desk can show: both presets and every mix of the four gameplay options.
static func _every_option_mix() -> Array[GameOptions]:
	var out: Array[GameOptions] = [GameOptions.normal(), GameOptions.classic()]
	var keys := ["ceiling", "manual_defence", "engage_on_id", "submarine_comms"]
	for mask in 16:
		var o := GameOptions.normal()
		for bit in keys.size():
			if mask & (1 << bit):
				o = o.toggled(keys[bit])
		out.append(o)
	return out


func test_the_gameplay_summary_is_read_whole_for_every_preset_at_either_desk_width() -> void:
	var menu := _desk()
	var label := menu._options_summary
	assert_true(not label.clip_text, "never clipped at its head")
	for width: float in [ScenarioMenu.SUMMARY_WIDTH, ScenarioMenu.SUMMARY_WIDTH_COMPACT]:
		label.size = Vector2(width, label.size.y)
		for o: GameOptions in _every_option_mix():
			menu.set_options(o)
			assert_true(label.text.begins_with(o.summary().get_slice(" · ", 0)), "the ceiling leads: " + label.text)
			assert_true(label.get_line_count() <= label.max_lines_visible, "'%s' fits in %d lines at %d px (needs %d)" % [o.summary(), label.max_lines_visible, int(width), label.get_line_count()])
	menu.set_options(GameOptions.classic())
	label.size = Vector2(ScenarioMenu.SUMMARY_WIDTH, label.size.y)
	var font := label.get_theme_font("font")
	var one_line := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	assert_true(one_line > ScenarioMenu.SUMMARY_WIDTH, "the classic summary is wider than one line (%d px), so the wrap is what keeps it whole" % int(one_line))
	assert_eq(label.get_line_count(), 2, "and it does wrap, to two lines")
	_drop_desk(menu)


# --- The Reference at every interface size -------------------------------------------------

## The library in a viewport the size a 1600 x 900 window gives at `percent` interface size.
func _library_at(percent: int) -> Array:
	var port := SubViewport.new()
	port.size = Vector2i(roundi(1600.0 * 100.0 / percent), roundi(900.0 * 100.0 / percent))
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_root().add_child(port)
	var lib := PlatformLibrary.new()
	port.add_child(lib)
	return [port, lib]


func test_the_reference_sheet_fits_the_screen_at_every_interface_size() -> void:
	for percent: int in InterfaceScale.PERCENTAGES:
		var made := _library_at(percent)
		var port: SubViewport = made[0]
		var lib: PlatformLibrary = made[1]
		var screen := Vector2(port.size)
		for weapons in [false, true]:
			lib._set_mode(weapons)
			var need := lib.get_combined_minimum_size()
			assert_true(need.y <= screen.y, "%d%%: the sheet needs %d px of a %d px screen (%s)" % [percent, int(need.y), int(screen.y), "ordnance" if weapons else "platforms"])
			assert_true(need.x <= screen.x, "%d%%: and %d px of %d across" % [percent, int(need.x), int(screen.x)])
		if PlatformLibrary.is_compact(screen):
			assert_true(not lib._hint.visible, "%d%%: the orbit hint is not shown cut short" % percent)
			assert_true(lib._stage.tooltip_text != "", "it stays on the stage's tooltip")
		else:
			assert_true(lib._hint.visible, "on a full screen the orbit hint is shown")
		port.free()


# --- The debrief ---------------------------------------------------------------------------

var _save_root := ""
var _clock_speeds: Array[float] = []


## The command screen on an operation with command taken and the clock paused at zero, keeping
## its saves and commander's log out of the player's own.
func _open_main(scenario := "res://data/scenarios/northern_passage.json") -> Main:
	_save_root = SaveGame.root_override
	_log_path = CommanderLog.path_override
	_clock_speeds = SimClock.speeds()
	SaveGame.root_override = "user://test-frontend-one-%d" % Time.get_ticks_usec()
	CommanderLog.path_override = SaveGame.root_override + "-log.json"
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	_root().add_child(main)
	main._apply_options(GameOptions.normal(), false, false)
	main.simulation.seed_override = 2
	main.start_scenario(scenario)
	main._on_briefing_start()
	SimClock.set_paused(true)
	return main


func _close_main(main: Main) -> void:
	main.free()
	var dir := DirAccess.open(SaveGame.root_override)
	if dir != null:
		for file in dir.get_files():
			dir.remove(file)
		DirAccess.remove_absolute(SaveGame.root_override)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommanderLog.path()))
	SaveGame.root_override = _save_root
	CommanderLog.path_override = _log_path
	SimClock.set_speeds(_clock_speeds)
	SimClock.set_speed_index(0)
	SimClock.set_paused(true)


## Lays out `control` now, as the next frames would: containers sort top down, and a wrapped
## label's height follows the width it was given, so it is measured again and the sort repeated.
static func _lay_out(control: Control) -> void:
	for pass_index in 3:
		for label: Control in control.find_children("*", "Label", true, false):
			label.update_minimum_size()
		control.propagate_notification(Container.NOTIFICATION_SORT_CHILDREN)


## The arguments of a debrief at the end of a played Northern Passage, as the audit's walk left it.
func _played_debrief() -> Array:
	var main := _open_main()
	SimClock.set_paused(false)
	for i in 40:
		SimClock.advance(1.0)
	SimClock.set_paused(true)
	main._stats = {"hostile_rounds": 10, "intercepted": 4, "decoyed": 1, "hits_taken": 1, "launched": 9, "decoys_used": 3, "own_rounds": 14, "hits_scored": 2, "contacts": 5, "classified": 2, "sorties": 1}
	main._kills = PackedStringArray(["Rassvet"])
	main._on_mission_ended("VICTORY", "The convoy reached the handover box with its cargo intact.")
	var args: Array = main._last_report.duplicate()
	_close_main(main)
	return args


func test_the_debrief_is_sized_from_the_screen_its_results_read_whole_and_its_notes_wrap() -> void:
	var args := _played_debrief()
	for screen: Vector2i in [Vector2i(1600, 900), Vector2i(1455, 818), Vector2i(1280, 720)]:
		var port := SubViewport.new()
		port.size = screen
		port.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_root().add_child(port)
		var report := AfterAction.new()
		port.add_child(report)
		report.callv("show_report", args)
		_lay_out(report)
		var card := report._card.get_global_rect()
		assert_true(card.size.x >= screen.x * 0.6 and card.size.y >= screen.y * 0.75, "%s: the card takes most of the screen, %s" % [screen, card.size])
		assert_true(card.size.x <= screen.x and card.size.y <= screen.y, "%s: and fits on it, %s" % [screen, card.size])
		var body := report._body
		assert_true(body.get_content_height() <= body.size.y + 1.0, "%s: the results need %d px and have %d" % [screen, body.get_content_height(), int(body.size.y)])
		for key: String in report._tiles:
			var note: Label = report._tiles[key]["note"]
			assert_true(not note.clip_text and note.autowrap_mode != TextServer.AUTOWRAP_OFF, "the %s note wraps rather than clips" % key)
			var font := note.get_theme_font("font")
			var words_fit: bool = Array(note.text.split(" ")).all(func(w: String) -> bool: return font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, note.get_theme_font_size("font_size")).x <= note.size.x)
			assert_true(words_fit, "%s: every word of '%s' fits the tile's %d px" % [screen, note.text, int(note.size.x)])
			assert_true(note.get_visible_line_count() >= note.get_line_count(), "and every line of it is shown")
		assert_true(report._timeline.text.contains("OBSERVED EVENT TIMELINE"), "the observed events have their own column")
		assert_true(report._timeline.get_parsed_text().contains("Rounds fired  23 total · 14 offensive · 9 defensive"), "the force total includes both kinds of rounds")
		port.free()


func test_defensive_expenditure_survives_a_partial_save_and_is_independent_of_inbound_reports() -> void:
	var main := _open_main()
	var saved := main._capture_presentation()
	saved["stats"] = {"launched": 2}
	main._restore_presentation(saved)
	var sim := main.simulation
	var own := sim.unit_manager.get_faction_units(sim.player_faction)
	var incoming := Weapon.new()
	incoming.spec = DataDB.weapon("rgm_84_harpoon")
	var gun := DataDB.weapon("phalanx_ciws")
	sim.weapon_manager.interceptor_launched.emit(own[0], gun, incoming, 3)
	sim.weapon_manager.decoys_spent.emit(own[1], 2)
	sim.weapon_manager.weapon_defeated.emit(incoming, "DECOYED", own[1])
	main._on_mission_ended("VICTORY", "End of watch")
	var report := main._report
	var record := report._timeline.get_parsed_text()
	assert_true(record.contains("Rounds fired  5 total · 0 offensive · 5 defensive"), record)
	assert_true(record.contains("Decoys expended  2"), record)
	assert_true(record.contains("Inbound rounds reported to command  0"), record)
	assert_true(record.contains("Intercepted  0 · Decoyed  1"), record)
	assert_eq((report._tiles["defended"]["value"] as Label).text, "1")
	assert_eq((report._tiles["defended"]["note"] as Label).text, "by your force")
	_close_main(main)


func test_no_button_of_the_debrief_has_the_focus_so_space_cannot_close_it() -> void:
	var main := _open_main()
	SimClock.advance(5.0)
	main.simulation.mission_manager._finish(MissionManager.Result.DEFEAT, "The convoy was lost")
	assert_true(main._report.visible)
	# The report gives the focus a frame later; give it now where it will go.
	var first := main._report.default_focus()
	assert_true(first != null and not (first is BaseButton), "the results take the focus, not a button: %s" % first)
	first.grab_focus()
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.physical_keycode = KEY_SPACE
	e.pressed = true
	main.get_viewport().push_input(e)
	var up := e.duplicate() as InputEventKey
	up.pressed = false
	main.get_viewport().push_input(up)
	assert_true(main._report.visible, "Space leaves the debrief up")
	_close_main(main)


# --- One click never throws work away ------------------------------------------------------

static func _answer(host: Node, yes: bool) -> void:
	var dialog := ConfirmDiscard.asking(host)
	if dialog == null:
		return
	(dialog.get_ok_button() if yes else dialog.get_cancel_button()).pressed.emit()


func _autosaves() -> Array:
	return SaveGame.list_saves().filter(func(h: Dictionary) -> bool: return str(h.get("kind", "")) == "auto")


func test_choosing_an_operation_from_the_desk_mid_mission_asks_and_autosaves_first() -> void:
	var main := _open_main()
	main._autosave_enabled = true
	SimClock.set_paused(false)
	for i in 38:
		SimClock.advance(1.0)
	SimClock.set_paused(true)
	var running := SimClock.sim_time
	main._show_menu()
	main._menu._intro.pressed.emit()
	assert_eq(SimClock.sim_time, running, "one click on START does not end the engagement")
	var dialog := ConfirmDiscard.asking(main)
	assert_true(dialog != null, "it asks first")
	if dialog != null:
		assert_true(dialog.question().contains("autosaved"), "saying the engagement is kept: " + dialog.question())
		assert_true(dialog.get_cancel_button().text != "" and dialog.get_ok_button().text != "", "both answers are worded")
	_answer(main, false)
	assert_eq(SimClock.sim_time, running, "keeping it keeps it")
	assert_true(main._command_taken)
	main._menu._intro.pressed.emit()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	main.get_viewport().push_input(enter)
	assert_eq(SimClock.sim_time, running, "Enter on the question keeps the engagement too")
	assert_true(main._menu.visible, "and leaves the desk where it was")
	if ConfirmDiscard.asking(main) == null:
		main._menu._intro.pressed.emit()
	_answer(main, true)
	assert_eq(SimClock.sim_time, 0.0, "abandoning it opens the new operation")
	assert_true(main._briefing.visible, "at its briefing")
	assert_eq(_autosaves().size(), 1, "and the abandoned engagement was autosaved on the way out")
	_close_main(main)


func test_restart_from_the_orders_board_mid_mission_asks_first() -> void:
	var main := _open_main()
	main._autosave_enabled = true
	SimClock.set_paused(false)
	for i in 20:
		SimClock.advance(1.0)
	SimClock.set_paused(true)
	var running := SimClock.sim_time
	main._briefing.restart_pressed.emit()
	assert_eq(SimClock.sim_time, running, "one click on RESTART does not restart")
	assert_true(ConfirmDiscard.asking(main) != null, "it asks first")
	_answer(main, false)
	assert_eq(SimClock.sim_time, running, "keeping it keeps it")
	main._briefing.restart_pressed.emit()
	_answer(main, true)
	assert_eq(SimClock.sim_time, 0.0, "confirmed, it restarts")
	assert_eq(_autosaves().size(), 1, "with the old run autosaved")
	_close_main(main)


func test_deleting_a_saved_engagement_asks_first() -> void:
	var main := _open_main()
	SimClock.advance(5.0)
	assert_eq(main.save_engagement("save-1", "manual", "Before the raid"), "")
	var path := SaveGame.slot_path("save-1")
	assert_true(FileAccess.file_exists(path))
	main._toggle_saved_engagements()
	main._saves._delete.pressed.emit()
	assert_true(FileAccess.file_exists(path), "one click on DELETE deletes nothing")
	var dialog := ConfirmDiscard.asking(main._saves)
	assert_true(dialog != null and dialog.question().contains("Before the raid"), "it names the save it would delete")
	_answer(main._saves, false)
	assert_true(FileAccess.file_exists(path), "keeping it keeps it")
	main._saves._delete.pressed.emit()
	_answer(main._saves, true)
	assert_true(not FileAccess.file_exists(path), "confirmed, it is deleted")
	_close_main(main)


func _editor_mission(id: String) -> Dictionary:
	var units := []
	for i in 96:
		units.append({"platform": "civ_merchant_bulk", "callsign": "Merchant %03d" % i,
			"faction": "BLUE", "position_nm": [i % 16, i / 16]})
	return {"id": id, "name": id, "units": units,
		"objectives": {"victory": [{"id": "time", "type": "time_elapsed", "seconds": 600}]}}


func test_one_chart_drag_records_one_undo_and_rejected_moves_do_not_use_history() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	editor.load_dict(ScenarioWorkshop.harbor_relief())
	var chart := editor._chart
	chart.size = Vector2(700, 550)
	chart.ppn = 15
	editor._set_mode(ScenarioEditor.Mode.MOVE)
	var start := editor.unit_position(editor.scenario.units[0])
	chart._left_down(chart.w2s(start))
	var motion := InputEventMouseMotion.new()
	for point: Vector2 in [start, Vector2(12, 4), start + Vector2(1, 0), start + Vector2(2, 1)]:
		motion.position = chart.w2s(point)
		chart._gui_input(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	chart._gui_input(release)
	assert_eq(editor._history.size(), 1, "one edit for a continuous drag, including rejected samples")
	assert_eq(editor.unit_position(editor.scenario.units[0]), start + Vector2(2, 1))
	editor.undo()
	assert_eq(editor.unit_position(editor.scenario.units[0]), start)
	editor.redo()
	assert_eq(editor.unit_position(editor.scenario.units[0]), start + Vector2(2, 1))
	editor.free()


func test_editing_a_relief_task_preserves_its_scope_facility_and_authored_instructions() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	var mission := ScenarioWorkshop.harbor_relief()
	var fleet: Array = ["Greyhound 21", "Coast Guard 14"]
	var watch := {"id": "watch", "type": "time_elapsed", "seconds": 120}
	var task := {"id": "recover", "type": "aircraft_recovered", "facility": "airfield", "optional": true,
		"after": ["watch"], "callsigns": fleet, "text": "Return the relief flights to the runway", "count": 1}
	mission.objectives.victory = [watch, task]
	editor.load_dict(mission)
	editor._task_index = 1
	editor._sync_task()
	assert_eq(editor._scope.get_item_text(editor._scope.selected), "2 named platforms")
	editor._objective_count.value = 2
	var expected := task.duplicate(true)
	expected.count = 2
	assert_eq(editor.scenario.objectives.victory[1], expected, "editing sortie count changes only that field")
	editor.undo()
	assert_eq(editor.scenario.objectives.victory[1], task)
	editor.free()


func test_repositioning_a_hold_area_keeps_its_instructions_and_land_click_is_inert() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	var mission := ScenarioWorkshop.harbor_relief()
	var task := {"id": "station", "type": "hold_area", "center_nm": [1, 0], "radius_nm": 2, "chart_label": "Inner harbor",
		"seconds": 90, "callsigns": ["USNS Mercy"], "text": "Keep the medical anchorage open"}
	mission.objectives.victory = [task]
	editor.load_dict(mission)
	editor.set_area(Vector2(12, 4))
	assert_eq(editor._history.size(), 0, "a click ashore does not rewrite the task")
	assert_eq(editor.scenario.objectives.victory[0], task)
	editor.set_area(Vector2(3.1, -1.2))
	var moved := task.duplicate(true)
	moved.center_nm = [3.0, -1.0]
	assert_eq(editor.scenario.objectives.victory[0], moved)
	editor.undo()
	assert_eq(editor.scenario.objectives.victory[0], task)
	editor._area_label.grab_focus()
	editor._area_label.text = "North Pier"
	editor._area_label.text_submitted.emit("North Pier")
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	var objective := MissionObjective.from_dict(exported.objectives.victory[0])
	var marks := TacticalMap.objective_marks([objective], [])
	assert_eq(marks[0].text, "HOLD STATION · North Pier", "the command chart keeps the edited name and the kind of station")
	editor.undo()
	assert_eq(editor._area_label.text, "Inner harbor")
	editor.free()


func _open_editor_file(editor: ScenarioEditor, path: String) -> void:
	var menu := editor._load_menu
	menu.add_item(path)
	var index := menu.item_count - 1
	menu.set_item_metadata(index, path)
	editor._on_load_selected(index)


func test_custom_missions_keep_file_identity_through_open_import_and_undo() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	var prefix := "editor_check_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var a := _editor_mission(prefix + "_a")
	var b := _editor_mission(prefix + "_b")
	assert_true(editor.load_dict(a) and editor.save())
	var path_a := editor.opened_path()
	var original := FileAccess.get_file_as_bytes(path_a)
	editor.select_unit(0)
	editor._unit_set("heading_deg", 27)
	editor.undo()
	var path_b := ScenarioIndex.custom_path(b.id)
	assert_eq(ScenarioIndex.StagedFile.write(path_b, JSON.stringify(b).to_utf8_buffer()), OK)
	_open_editor_file(editor, path_b)
	editor.redo()
	editor.undo()
	assert_eq(editor.opened_path(), path_b)
	assert_eq(editor.scenario.id, b.id)
	assert_eq(editor.scenario.units.size(), 96)
	assert_true(not editor.scenario.units[0].has("heading_deg"), "the previous document has no undo or redo step here")
	editor.select_unit(0)
	editor._unit_set("heading_deg", 77)
	var bad := ScenarioIndex.custom_path(prefix + "_invalid")
	assert_eq(ScenarioIndex.StagedFile.write(bad, '{"units":"broken"}'.to_utf8_buffer()), OK)
	_open_editor_file(editor, bad)
	assert_true(editor._status.text.contains("units") and not editor._status.text.begins_with("Opened"))
	assert_eq(editor.opened_path(), path_b)
	editor.undo()
	assert_true(not editor.scenario.units[0].has("heading_deg"), "a refused open preserves the current undo history")
	editor.redo()
	editor._name.text_changed.emit("Renamed fleet")
	assert_true(editor.save())
	assert_eq(editor.opened_path(), path_b)
	assert_eq(ScenarioLoader.load_file(path_b).name, "Renamed fleet")
	assert_eq(ScenarioLoader.load_file(path_b).id, b.id)
	assert_eq(FileAccess.get_file_as_bytes(path_a), original)
	editor._import_json()
	var import_button: Button
	for button: Button in editor._json_popup.find_children("*", "Button", true, false):
		if button.text == "LOAD FROM TEXT":
			import_button = button
			break
	editor._json_text.text = '{"units":'
	import_button.pressed.emit()
	assert_true(editor._json_popup.visible and editor._json_error.visible)
	assert_eq(editor.opened_path(), path_b, "a malformed import keeps the open file")
	editor._json_text.text = JSON.stringify(b)
	import_button.pressed.emit()
	assert_true(not editor._json_popup.visible and editor.opened_path().is_empty())
	editor.select_unit(0)
	editor._unit_set("heading_deg", 88)
	assert_true(editor.save())
	var imported_path := editor.opened_path()
	var imported_id := str(editor.scenario.id)
	assert_true(imported_path != path_b and imported_id != b.id)
	editor.undo()
	assert_eq(editor.opened_path(), imported_path)
	assert_eq(editor.scenario.id, imported_id, "pre-save edits retain the new document's assigned identity")
	assert_true(editor.load_dict(a, true), "the Fleet Builder's generated replacement can be undone")
	editor.undo()
	assert_eq(editor.opened_path(), imported_path)
	assert_eq(editor.scenario.id, imported_id)
	editor.redo()
	assert_eq(editor.opened_path(), "")
	assert_eq(editor.scenario.id, a.id)
	for path: String in [path_a, path_b, imported_path, bad]:
		DirAccess.remove_absolute(path)
		ScenarioIndex.forget(path)
	editor.free()


func test_interrupted_mission_save_stays_listed_and_save_and_play_uses_its_file() -> void:
	var document := _editor_mission("editor_check_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	# A custom JSON file can be renamed by the player while retaining the mission's stable ID.
	var path := ScenarioIndex.custom_path(document.id + "_renamed")
	var bytes := JSON.stringify(document).to_utf8_buffer()
	assert_eq(ScenarioIndex.StagedFile.write(path, bytes), OK)
	assert_true(ScenarioIndex.StagedFile.publish(path + ".missing", path, true) != OK)
	assert_eq(FileAccess.get_file_as_bytes(path), bytes, "a failed final rename retains the original")
	assert_eq(DirAccess.rename_absolute(path, path + ScenarioIndex.StagedFile.PREVIOUS), OK)
	assert_true(ScenarioIndex.list_all().any(func(entry: Dictionary) -> bool: return entry.path == path))
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	_open_editor_file(editor, path)
	assert_eq(editor.opened_path(), path)
	assert_eq(editor.scenario.units.size(), 96)
	var played := []
	editor.play_requested.connect(func(chosen: String) -> void: played.append(chosen))
	editor._play()
	assert_eq(played, [path])
	assert_true(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ScenarioIndex.StagedFile.PREVIOUS))
	assert_eq(ScenarioLoader.load_file(path).id, document.id)
	DirAccess.remove_absolute(path)
	ScenarioIndex.forget(path)
	editor.free()


func test_the_editors_new_asks_and_can_be_undone() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	editor.load_dict(ScenarioLoader.load_file("res://data/scenarios/northern_passage.json"))
	var units: int = editor.scenario["units"].size()
	assert_true(units > 0)
	editor._ask_new()
	assert_eq(editor.scenario["units"].size(), units, "one click on NEW clears nothing")
	assert_true(ConfirmDiscard.asking(editor) != null, "it asks first")
	_answer(editor, true)
	assert_eq(editor.scenario["units"].size(), 0, "confirmed, the mission is empty")
	editor.undo()
	assert_eq(editor.scenario["units"].size(), units, "and UNDO brings the mission back")
	assert_eq(str(editor.scenario.get("name", "")), str(ScenarioLoader.load_file("res://data/scenarios/northern_passage.json").get("name", "")))
	editor.redo()
	assert_eq(editor.scenario["units"].size(), 0, "REDO clears it again")
	editor.undo()
	editor._ask_new()
	_answer(editor, false)
	assert_eq(editor.scenario["units"].size(), units, "keeping it keeps it")
	editor.free()


## "Deck" also occurs as prose, an ID, and a wing name; only callsign references follow a rename.
static func _callsign_mission(host: String) -> Dictionary:
	return {
		"name": "Deck", "description": "Deck",
		"units": [
			{"callsign": host, "platform": "usn_cvn_nimitz", "position_nm": [0, 0],
				"air_wing": [{"platform": "usn_helo_mh60r", "callsign": "Deck", "count": 1}]},
			{"callsign": "Escort", "platform": "usn_ddg_burke_iii", "position_nm": [4, 0], "formation_leader": host},
			{"callsign": "Helo", "platform": "usn_helo_mh60r", "home": host},
		],
		"objectives": {"victory": [{"id": "Deck", "type": "reach_area", "center_nm": [0, 0], "callsigns": [host]}],
			"loss": [{"id": "lost", "type": "all", "text": "Deck", "of": [{"type": "unit_lost", "callsigns": [host]}]}]},
		"ai_plans": [{"id": "Deck", "kind": "protect_breakout", "faction": "BLUE", "units": [host], "protect": [host],
			"recon": [host, {"base": host, "platform": "usn_helo_mh60r"}], "objective_nm": [0, 0]}],
		"events": [{"id": "arrival", "message": "Deck", "after": ["Deck"],
			"reinforcements": [{"callsign": "Arrival", "platform": "usn_ddg_burke_iii", "position_nm": [0, 3], "formation_leader": host}],
			"when": {"type": "any", "of": [{"type": "emitting", "callsigns": [host]}]},
			"unless": {"type": "unit_lost", "callsigns": [host]},
			"intel": [{"target": host, "source": "Deck"}], "ai": [{"units": [host]}], "ready": [{"host": host}],
			"objectives": {"add": [{"id": "later", "type": "unit_lost", "callsigns": [host]}],
				"add_loss": [{"id": "other", "type": "unit_lost", "callsigns": [host]}], "update": {"Deck": {"callsigns": [host]}}},
			"variants": [{"id": "alternate", "ready": [{"host": host}],
				"reinforcements": [{"callsign": "Late", "platform": "usn_helo_mh60r", "home": host}]}]}],
	}


func test_callsign_edit_is_one_undo_step_and_preserves_linked_names_through_export() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	editor.load_dict(_callsign_mission("Deck"))
	editor.select_unit(0)
	var field := editor._callsign
	field.grab_focus()
	var before := editor.scenario.duplicate(true)
	for draft: String in ["", "D", "  New deck  "]:
		field.text = draft
		field.text_changed.emit(draft)
	assert_eq(editor.scenario, before, "typing over a selection must not change the fleet")
	field.text_submitted.emit(field.text)
	field.release_focus()
	assert_eq(field.text, "New deck")
	assert_eq(editor._scope.get_item_text(editor._scope.selected), "New deck")
	var exported: Dictionary = JSON.parse_string(editor.to_json())
	var expected := _callsign_mission("New deck")
	var expected_json: Dictionary = JSON.parse_string(JSON.stringify(expected))
	for key: String in ["name", "description", "units", "objectives", "ai_plans", "events"]:
		assert_eq(exported[key], expected_json[key], "%s keeps every reference and unrelated string through export" % key)
	assert_eq(ScenarioWorkshop.validate(exported), "")
	editor.undo()
	assert_eq(editor.scenario, before, "one undo restores the original name throughout the document")
	editor.redo()
	assert_eq(editor.scenario["events"], expected["events"])
	editor.free()


func test_callsign_focus_change_rejects_collisions_and_allows_legacy_name_repairs() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	editor.load_dict(_callsign_mission("Deck"))
	editor.select_unit(0)
	var field := editor._callsign
	var before := editor.scenario.duplicate(true)
	for invalid: String in ["   ", "Escort", "Arrival", "Late"]:
		field.grab_focus()
		field.text = invalid
		field.release_focus()
		assert_eq(field.text, "Deck")
		assert_eq(editor.scenario, before)
	assert_true(editor._history.is_empty(), "rejected edits must not consume undo steps")
	field.grab_focus()
	field.text = "Voyager"
	editor._chart._left_down(editor._chart.w2s(Vector2(4, 0)))
	assert_eq(editor.selected_index, 1, "the chart selects the next ship")
	assert_eq(editor.scenario["units"][0]["callsign"], "Voyager", "clicking the chart commits to the previous ship")
	assert_eq(field.text, "Escort")
	for broken: Variant in [null, "", "Deck"]:
		var raw := _callsign_mission("Deck")
		if broken == null:
			raw["units"][1].erase("callsign")
		else:
			raw["units"][1]["callsign"] = broken
		editor.load_dict(raw)
		editor.select_unit(1)
		field.text = "Repaired"
		field.text_submitted.emit(field.text)
		raw["units"][1]["callsign"] = "Repaired"
		assert_eq(editor.scenario["units"], raw["units"], "repairing a bad name must not retarget unrelated units")
		assert_eq(editor.scenario["events"], raw["events"])
	editor.free()


func test_aircraft_home_picker_counts_berths_and_checks_arrival_times() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	var sc := editor.scenario.duplicate(true)
	sc.units = [
		{"callsign": "Assigned", "platform": "usns_ah_mercy", "position_nm": [0, 0]},
		{"callsign": "Relief", "platform": "usn_lpd_san_antonio", "position_nm": [1, 0],
			"air_wing": [{"platform": "usn_helo_mh60r"}]},
		{"callsign": "Booked", "platform": "usns_ah_mercy", "position_nm": [2, 0]},
		{"callsign": "Flight", "platform": "usn_helo_mh60r", "home": "Assigned"},
	]
	sc.events = [{"id": "support", "at_s": 600, "reinforcements": [
		{"callsign": "Later", "platform": "usns_ah_mercy", "position_nm": [3, 0]},
		{"callsign": "Incoming 1", "platform": "usn_helo_mh60r", "home": "Booked"},
		{"callsign": "Incoming 2", "platform": "usn_helo_mh60r", "home": "Relief"},
	]}]
	editor.load_dict(sc)
	editor.select_unit(3)
	var home := editor._home
	assert_eq(home.item_count, 2, "full and late ships cannot take an opening aircraft")
	assert_eq(home.get_item_metadata(home.selected), "Assigned", "the aircraft keeps its existing berth on a full ship")
	assert_true(home.get_item_text(home.selected).contains("0 free"))
	assert_eq(home.get_item_metadata(1), "Relief")
	assert_true(home.get_item_text(1).contains("2 free"), "one explicit wing entry and one later arrival reserve two of four places")
	home.select(1)
	home.item_selected.emit(1)
	assert_eq(editor.scenario.units[3].home, "Relief", "store the bare callsign")
	assert_true(home.get_item_text(home.selected).contains("1 free"))
	assert_eq(editor.validate(), "")
	editor._arrival.value = 10
	assert_eq(home.item_count, 3, "the scripted base is available at the same arrival time")
	assert_eq(home.get_item_metadata(2), "Later")
	home.select(2)
	home.item_selected.emit(2)
	assert_eq(editor.scenario.units[3].home, "Later")
	assert_eq(editor.validate(), "")
	editor._arrival.value = 0
	assert_true(home.is_item_disabled(home.selected))
	assert_eq(home.get_item_text(home.selected), "Unavailable home: Later")
	assert_eq(editor.scenario.units[3].home, "Later", "changing arrival retains the unavailable assignment for repair")
	editor.undo()
	editor.select_unit(3)
	assert_eq(home.get_item_metadata(home.selected), "Later")
	assert_eq(editor.validate(), "")
	editor.free()


func test_inspecting_a_legacy_aircraft_without_an_eligible_home_preserves_it() -> void:
	var editor := ScenarioEditor.new()
	_root().add_child(editor)
	var sc := editor.scenario.duplicate(true)
	sc.units = [{"callsign": "Relief ship", "platform": "usns_ah_mercy", "position_nm": [0, 0]},
		{"callsign": "Transport", "platform": "uscg_hc130j", "position_nm": [2, 1]}]
	editor.load_dict(sc)
	var before := editor.scenario.duplicate(true)
	editor.select_unit(1)
	assert_true(editor._home.disabled and editor._home.is_item_disabled(editor._home.selected))
	assert_true(editor._home.get_item_text(editor._home.selected).contains("No compatible base"))
	assert_eq(editor.scenario, before)
	assert_true(editor._history.is_empty())
	editor.free()


# --- The Reference's dossiers and order ----------------------------------------------------

static func _rows_text(rows: Array) -> String:
	var out := PackedStringArray()
	for r: Array in rows:
		out.append("%s: %s" % [r[0], r[1]])
	return "\n".join(out)


func test_a_dossier_gives_speed_reach_ceiling_or_depth_and_countermeasures() -> void:
	var ship := DataDB.platform("usn_ddg_burke_iii")
	var text := _rows_text(PlatformLibrary.general_rows(ship))
	for label in ["Top speed", "Displacement", "Countermeasures"]:
		assert_true(text.contains(label + ":"), "a destroyer's dossier has %s:\n%s" % [label, text])
	assert_true(text.contains("%d kn" % roundi(ship.max_speed_kn)), "its top speed from the catalogue")
	var aircraft: PlatformSpec = null
	var boat: PlatformSpec = null
	for p: PlatformSpec in DataDB.all_platforms():
		if aircraft == null and p.domain == "air" and p.endurance_s > 0.0 and p.max_altitude_m > 0.0:
			aircraft = p
		if boat == null and p.domain == "subsurface" and p.max_depth_m > 0.0:
			boat = p
	var air_text := _rows_text(PlatformLibrary.general_rows(aircraft))
	assert_true(air_text.contains("Endurance:") and air_text.contains("Ceiling:") and air_text.contains(" nm"), "an aircraft's has endurance, range and ceiling:\n" + air_text)
	var sub_text := _rows_text(PlatformLibrary.general_rows(boat))
	assert_true(sub_text.contains("Depth:") and (sub_text.contains("Endurance:") or sub_text.contains("Battery:")), "a submarine's has depth and endurance:\n" + sub_text)
	for p: PlatformSpec in DataDB.all_platforms():
		var rows := PlatformLibrary.general_rows(p)
		assert_true(not rows.is_empty(), "%s has a general block" % p.id)
		for r: Array in rows:
			assert_true(not str(r[1]).contains("_") and str(r[1]) != "", "%s %s reads as words: %s" % [p.id, r[0], r[1]])


func test_a_weapon_dossier_says_speed_warhead_and_seeker_in_words() -> void:
	for w: WeaponSpec in DataDB.all_weapons():
		var text := _rows_text(PlatformLibrary.weapon_rows(w))
		var fields := ["Kind", "Use", "Effect"] if w.is_exercise_equipment() else ["Speed", "Range", "Warhead", "Seeker"]
		for label in fields:
			assert_true(text.contains(label + ":"), "%s has %s:\n%s" % [w.id, label, text])
		assert_true(not text.contains("_"), "%s is said in words, not the game's labels:\n%s" % [w.id, text])
	var mk48 := DataDB.weapon("mk48_adcap")
	if mk48 != null:
		var t := _rows_text(PlatformLibrary.weapon_rows(mk48))
		assert_true(t.contains("acoustic") and t.contains("heavyweight"), t)


func test_signal_commands_spend_one_round_at_own_position_and_restore_with_the_chart() -> void:
	var path := "user://test-exercise-signals-%d.json" % Time.get_ticks_usec()
	var document := ScenarioWorkshop.harbor_relief()
	document.units = [
		{"platform": "ex_tender_lantern", "callsign": "Marker boat", "position_nm": [-5, 1], "faction": "BLUE", "air_wing": []},
		{"platform": "ex_air_swiftwing", "callsign": "Marker pilot", "position_nm": [-2, -3], "faction": "BLUE"},
		{"platform": "ex_tender_lantern", "callsign": "Visiting boat", "position_nm": [-8, 1], "faction": "NEUTRAL", "air_wing": []},
	]
	document.objectives = {"victory": [{"id": "watch", "type": "time_elapsed", "seconds": 6000}], "loss": []}
	assert_eq(ScenarioLoader.StagedFile.write(path, JSON.stringify(document).to_utf8_buffer()), OK)
	var main := _open_main(path)
	var ship: Unit = main.simulation.unit_manager.units[0]
	var plane: Unit = main.simulation.unit_manager.units[1]
	var visitor: Unit = main.simulation.unit_manager.units[2]
	var marks := main.map.annotations
	var messages: Array = []
	main.exercise_signal_released.connect(func(unit: Unit, id: String) -> void: messages.append([unit.callsign, id]))
	var contact := Track.new()
	contact.identity = "HOSTILE"
	for domain: String in ["air", "surface", "subsurface", "land"]:
		contact.domain = domain
		assert_true(ship.weapons_for_track(contact).is_empty() and plane.weapons_for_track(contact).is_empty(), "exercise equipment cannot engage a contact")
	plane.flight_state = Unit.FlightState.STOWED
	main.map.select_units([plane])
	main._run_palette_action("exercise_signal")
	assert_eq(plane.magazine_count("ex_signal_dart"), 2, "a stowed trainer keeps its rounds")
	plane.flight_state = Unit.FlightState.AIRBORNE
	main.map.select_units([ship])
	var action := CdsMenus.exercise_signal_item([ship], true)
	assert_true(not action.disabled)
	for i in ChartAnnotations.LIMIT:
		marks.add_mark(Vector2(i, 0))
	main._run_cds_action(action.action)
	assert_eq(ship.magazine_count("ex_beacon_burst"), 6, "a full chart cannot cost a round")
	marks.clear()
	main._run_cds_action(action.action)
	assert_eq(marks.items.size(), 1)
	assert_eq(marks.items[0].at, ship.position)
	assert_eq(marks.items[0].color, DataDB.weapon("ex_beacon_burst").signal_color)
	assert_eq(ship.magazine_count("ex_beacon_burst"), 5)
	assert_true(main.radio.journal[-1].contains("S1 Beacon Burst"))
	main.map.select_units([plane])
	main._run_cds_action(action.action)
	assert_eq(marks.items.size(), 1, "a stale context menu cannot activate the new selection")
	main._run_palette_action("exercise_signal")
	main._run_palette_action("exercise_signal")
	main._run_palette_action("exercise_signal")
	assert_true(CdsMenus.exercise_signal_item([plane], true).disabled, "empty equipment stays visible with a reason")
	assert_eq(marks.items.size(), 3, "an empty dispenser spends nothing")
	assert_eq(marks.items[2].at, plane.position)
	assert_eq(marks.items[2].label, "S3 Signal Dart")
	assert_eq(plane.magazine_count("ex_signal_dart"), 0)
	main.map.select_units([ship, plane])
	main._run_palette_action("exercise_signal")
	main.map.select_units([visitor])
	main._run_palette_action("exercise_signal")
	assert_eq(visitor.magazine_count("ex_beacon_burst"), 6)
	assert_eq(messages, [["Marker boat", "ex_beacon_burst"], ["Marker pilot", "ex_signal_dart"], ["Marker pilot", "ex_signal_dart"]])
	assert_eq(main.simulation.weapon_manager.in_flight.size(), 0)
	var before := marks.items.duplicate(true)
	main.map.select_units([ship])
	assert_eq(main.save_engagement("signals", "manual", "Marker exercise"), "")
	marks.clear()
	ship.consume_magazine("ex_beacon_burst", 1)
	assert_eq(main.load_engagement(SaveGame.slot_path("signals")), "")
	assert_eq(main.map.annotations.items, before, "signal positions, IDs, names and colours restore")
	assert_eq(main.simulation.unit_manager.units[0].magazine_count("ex_beacon_burst"), 5)
	assert_eq(main.simulation.unit_manager.units[1].magazine_count("ex_signal_dart"), 0)
	_close_main(main)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_the_reference_runs_by_nation_under_headings_counts_properly_and_opens_on_the_flagship() -> void:
	var lib := PlatformLibrary.new()
	_root().add_child(lib)
	var nations := []
	var last := ""
	for i in lib._specs.size():
		var p: PlatformSpec = lib._specs[i]
		if p.nation != last:
			assert_true(not nations.has(p.nation), "%s is listed together, not in two places" % p.nation)
			nations.append(p.nation)
			var row := lib._rows.find(i)
			assert_true(row > 0 and lib._rows[row - 1] == -1 and lib._list.get_item_text(row - 1) == PlatformLibrary.group_name(p, false).to_upper(), "with its heading over it: %s" % p.nation)
			assert_true(not lib._list.is_item_selectable(row - 1), "a heading is not an entry")
			last = p.nation
	assert_eq(lib._count.text, "%d PLATFORM CLASSES" % DataDB.all_platforms().size())
	lib._search.text = "zzzz no such class"
	lib._filter(lib._search.text)
	assert_eq(lib._count.text, "NO MATCHES", "an empty search does not print 00")
	lib._search.text = ""
	lib._set_mode(true)
	assert_true(lib._count.text.ends_with("WEAPON SYSTEMS") and lib._count.text.begins_with(str(DataDB.all_weapons().size())))
	var kinds := []
	for w: WeaponSpec in lib._specs:
		if kinds.is_empty() or kinds[-1] != w.type:
			assert_true(not kinds.has(w.type), "ordnance runs by kind: %s" % w.type)
			kinds.append(w.type)
	lib.free()
	var main := _open_main()
	var flag := CommanderPicture.default_hook(main.simulation.unit_manager, main.simulation.player_faction)
	assert_eq(main._library.simulation, main.simulation, "main hands the library its simulation rather than leaving it to find a sibling by name")
	main._toggle_library()
	assert_true(main._library.visible)
	assert_eq(main._library._stage._id, flag.spec.id, "the library opens on the flagship, %s" % flag.spec.short_name)
	assert_eq(main._library._title.text, flag.spec.short_name.to_upper())
	assert_true(main._library._detail.text.contains("TOP SPEED"), "with its general block")
	main._toggle_library()
	_close_main(main)


# --- One dialog header ---------------------------------------------------------------------

func test_the_front_end_dialogs_share_one_header_with_one_close() -> void:
	var made: Array[Control] = [PlatformLibrary.new(), SavedEngagements.new(), AfterAction.new(), ScenarioEditor.new()]
	for dialog: Control in made:
		_root().add_child(dialog)
		var headers := dialog.find_children("DialogHeader", "HBoxContainer", true, false)
		assert_eq(headers.size(), 1, "%s has the one header" % dialog.get_class())
		if headers.is_empty():
			continue
		var header: HBoxContainer = headers[0]
		var title := header.get_node("Title") as Label
		var close := header.get_node("Close") as Button
		assert_true(title != null and title.text == title.text.to_upper() and title.text != "", "titled in capitals")
		assert_eq(header.get_child(0), title, "the title at the left")
		assert_eq(header.get_child(header.get_child_count() - 1), close, "CLOSE at the right")
		assert_eq(close.text, UITheme.DIALOG_CLOSE, "the same word")
		var closes := 0
		for b: Button in dialog.find_children("*", "Button", true, false):
			if b.text in ["CLOSE", "BACK", "RETURN", "REVIEW THE PICTURE"] and not b.get_parent() is AcceptDialog:
				closes += 1
		var popups_closes := 0
		for popup: Node in dialog.find_children("*", "Popup", true, false):
			for b: Button in popup.find_children("*", "Button", true, false):
				if b.text == "CLOSE":
					popups_closes += 1
		assert_eq(closes - popups_closes, 1, "%s closes one way" % dialog.get_class())
		dialog.free()


func test_the_briefing_guide_is_a_tick_box_beside_its_words_and_the_f3_line_names_real_controls() -> void:
	var b := BriefingPanel.new()
	_root().add_child(b)
	assert_true(b._guide is CheckBox, "a tick box, not a switch with its lamp far away")
	assert_eq(b._guide.size_flags_horizontal, Control.SIZE_SHRINK_BEGIN, "sized to its words")
	b.free()
	var air := AirOperations.new()
	_root().add_child(air)
	var labels := PackedStringArray()
	for button: Button in air.find_children("*", "Button", true, false):
		labels.append(button.text)
	air.free()
	var lines := PackedStringArray()
	var reader := BriefingPanel.new()
	reader._append_controls(lines)
	reader.free()
	var help := "\n".join(lines)
	assert_true(help.contains("[b]F3[/b]"), "the help has an F3 line")
	assert_true(not help.contains("LAUNCH lamps") and not help.contains("then Ok"), "with no lamps or Ok that the dialog does not have")
	for named in ["LAUNCH NOW", "PICK ON CHART", "RETURN & LAND"]:
		assert_true(help.contains(named), "the F3 line names %s" % named)
		assert_true(labels.has(named), "and the air operations dialog has a %s button" % named)


func test_a_question_left_on_a_screen_that_closes_goes_with_it_and_keeps_the_work() -> void:
	var host := PanelContainer.new()
	_root().add_child(host)
	var thrown := [false]
	ConfirmDiscard.ask(host, "Delete", "Delete it?", "Delete", func() -> void: thrown[0] = true)
	assert_true(ConfirmDiscard.asking(host) != null)
	host.hide()
	assert_true(ConfirmDiscard.asking(host) == null, "closing the screen takes the question away")
	host.show()
	assert_true(ConfirmDiscard.asking(host) == null, "and it does not come back by itself")
	assert_true(not thrown[0], "nothing was thrown away")
	host.free()
