extends RefCounted
## Real scene, real detected contacts and viewport input. No invented observations, ammunition,
## damage or hidden positions. Popup actions are located by their semantic data, then clicked.

var tree: SceneTree
var main: Main
var checks := {}
var facts := {}
var shots: Array[String] = []
var errors: Logger
var capture := false
var output_dir := "res://work/m33"
var host: Unit
var frigate: Unit
var helo: Unit


func _start_scene(scene_tree: SceneTree) -> void:
	tree = scene_tree
	capture = OS.get_cmdline_user_args().has("--capture")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output_dir = argument.trim_prefix("--output-dir=").trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(output_dir)
	CommanderLog.path_override = output_dir.path_join("commander_log.json")  # never the developer's own record
	errors = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	main = load("res://scenes/main/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames()


func run(scene_tree: SceneTree) -> void:
	await _start_scene(scene_tree)
	if OS.get_cmdline_user_args().has("--broken-signal-only"):
		await _broken_signal_trial()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--tasking-only"):
		await _tasking_trial()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--air-wing-only"):
		await _air_wing_trial()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--coastal-editor-only"):
		await _coastal_editor()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--large-workshop-only"):
		await _large_workshop()
		_finish()
		return
	await _click_control(main._menu._intro)
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	Debug.log_events = false
	_find_intro_units()
	checks["mission opens through mouse input"] = main._command_taken and not main._menu.visible and not main._briefing.visible
	checks["intro force available"] = host != null and frigate != null and helo != null
	if not checks["intro force available"]:
		_finish()
		return
	if OS.get_cmdline_user_args().has("--aircraft-capture-only"):
		main.simulation.unit_manager.issue_order(host, Order.launch_aircraft())
		await _aircraft_weather()
		if OS.get_cmdline_user_args().has("--receipt-check"):
			await _receipt_check()
		_finish()
		return
	await _chart_click(frigate.position)
	checks["own ship selected through chart input"] = main.map.selected == [frigate]
	await _shot("command")
	if OS.get_cmdline_user_args().has("--keys-only"):
		tree.root.content_scale_size = Vector2i(1280, 720)
		await _frames()
		await _shortcut_board()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--comms-only"):
		await _comms_location()
		await _read_live_comms()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--air-watch-only"):
		await _air_watch_trial()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--course-only"):
		await _mixed_course()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--ruler-only"):
		await _measure_chart()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--timer-only"):
		await _pause_timer_trial(true)
		_finish()
		return
	await _saved_views()
	if OS.get_cmdline_user_args().has("--views-only"):
		_finish()
		return
	await _pause_timer_trial(false)
	await _command_panes()
	if OS.get_cmdline_user_args().has("--command-panes-only"):
		_finish()
		return
	await _selection_groups()
	if OS.get_cmdline_user_args().has("--selection-groups-only"):
		_finish()
		return
	await _chart_marks()
	if OS.get_cmdline_user_args().has("--chart-marks-only"):
		_finish()
		return
	await _comms_location()
	await _chart_and_clock()
	await _camera_controls()
	main.simulation.unit_manager.issue_order(frigate, Order.set_roe(Unit.Roe.TIGHT))
	main.simulation.unit_manager.issue_order(host, Order.launch_aircraft())
	var unknown: Track
	for second in 90:
		SimClock.advance(1.0)
		for track: Track in main.simulation.track_manager.tracks_for(frigate):
			if track.identity == "UNKNOWN" and UnitManager.investigation_rejection(frigate, track) == "":
				unknown = track
				break
		if unknown != null: break
	checks["sensors produce an investigable unknown"] = unknown != null
	if unknown != null:
		await _track_file_location(unknown)
		await _hover_readout(unknown)
		await _contact_and_investigation(unknown)
	await _aircraft_and_engagement()
	_finish()


## From the operations desk through the authoring controls, a disk reload and a playable briefing.
func _large_workshop() -> void:
	checks["test uses an isolated mission library"] = ScenarioIndex.user_root() != ScenarioIndex.USER_ROOT
	if not checks["test uses an isolated mission library"]: return
	await _click_control(_button_named(main._menu, "BUILD A FLEET / EDIT MISSION"))
	var editor := main._editor
	if not await _generate_large_fleet(editor): return
	if not await _edit_large_roster(editor): return
	await _play_saved_workshop(editor)


func _generate_large_fleet(editor: ScenarioEditor) -> bool:
	await _click_control(_button_named(editor, "FLEET BUILDER"))
	var popup := editor._recipe_popup
	checks["fleet builder opens from operations desk"] = editor.visible and popup.visible
	if not popup.visible: return false
	var blue := popup.find_child("BlueShips", true, false) as SpinBox
	var red := popup.find_child("RedShips", true, false) as SpinBox
	var total := popup.find_child("RecipeUnitCount", true, false) as Label
	var generate := popup.find_child("GenerateFleets", true, false) as Button
	for side: String in ["Blue", "Red"]:
		for category: String in ["Subs", "Carriers"]:
			(popup.find_child(side + category, true, false) as SpinBox).value = 0
	blue.value = 501
	red.value = 500
	checks["over-capacity recipe disables Generate and explains how far over"] = generate.disabled and total.text.contains("1001 / 1000") and total.text.contains("by 1")
	blue.value = 500
	checks["exactly 1000 authored hulls fit"] = not generate.disabled and total.text.contains("1000 / 1000")
	blue.value = 150
	red.value = 150
	checks["exactly 300 authored hulls fit"] = not generate.disabled and total.text.contains("300 / 1000")
	blue.value = 147
	red.value = 115
	checks["large recipe is available to generate"] = not generate.disabled and total.text.contains("262 / 1000")
	await _shot("large-fleet-builder")
	var start := Time.get_ticks_msec()
	await _window_click(popup, generate.get_global_rect().get_center())
	facts["generate_and_display_ms"] = Time.get_ticks_msec() - start
	var generated: bool = not popup.visible and editor.scenario.units.size() == 262
	checks["Generate opens all 262 hulls in the editor"] = generated
	return generated


func _edit_large_roster(editor: ScenarioEditor) -> bool:
	await _click_control(_button_named(editor, "UNIT ROSTER"))
	await _type_in(editor._roster_search, "RED")
	checks["roster filters the large fleet by faction"] = editor._roster_units.item_count == 115 and editor._roster_count.text == "115 of 262 units"
	await _shot("large-fleet-roster")
	await _type_in(editor._roster_search, "RED 109")
	checks["one named hull can be found in the large roster"] = editor._roster_units.item_count == 1 and not editor._roster_inspect.disabled
	if editor._roster_inspect.disabled: return false
	await _window_click(editor._roster_popup, editor._roster_inspect.get_global_rect().get_center())
	var inspected := editor.selected_index >= 0 and not editor._roster_popup.visible
	if inspected:
		var unit: Dictionary = editor.scenario.units[editor.selected_index]
		inspected = unit.callsign == "RED 109" and editor._chart.center == editor.unit_position(unit)
	checks["Inspect selects and centers the chosen hull"] = inspected
	if not inspected: return false
	var original := JSON.stringify(editor.scenario.units)
	editor._place_count.value = 2
	var clone := _button_named(editor, "CLONE")
	var scroll := editor._unit_box.get_parent().get_parent() as ScrollContainer
	checks["the chosen unit's Clone button is visible without scrolling"] = scroll.get_global_rect().encloses(clone.get_global_rect())
	await _shot("large-fleet-inspector")
	await _click_control(clone)
	checks["Clone adds two individually named hulls in one batch"] = editor.scenario.units.size() == 264 and editor.scenario.units[-1].callsign != editor.scenario.units[-2].callsign
	await _click_control(_button_named(editor, "UNDO"))
	var restored := JSON.stringify(editor.scenario.units) == original
	checks["one Undo restores every original hull and its settings"] = restored
	return restored


func _play_saved_workshop(editor: ScenarioEditor) -> void:
	await _click_control(_button_named(editor, "SAVE"))
	var path := editor.opened_path()
	checks["Save writes the large mission to the test library"] = path.get_base_dir() == ScenarioIndex.user_root() and FileAccess.file_exists(path)
	if not checks["Save writes the large mission to the test library"]: return
	var stored := ScenarioLoader.load_file(path)
	facts["first_save_bytes"] = FileAccess.get_file_as_bytes(path).size()
	await _click_control(_button_named(editor, "REDO"))
	checks["Redo reapplies the two clones before disk reload"] = editor.scenario.units.size() == 264
	var index := -1
	for i in editor._load_menu.item_count:
		if editor._load_menu.get_item_metadata(i) == path:
			index = i
	checks["saved mission is listed in the editor"] = index >= 0
	if index < 0: return
	await _click_control(editor._load_menu)
	await _popup_click(editor._load_menu.get_popup(), index)
	var question := ConfirmDiscard.asking(editor)
	checks["reopening over the two unsaved clones asks first"] = question != null and editor.scenario.units.size() == 264
	if question == null: return
	await _click_control(question.get_ok_button())
	checks["reopening replaces the edited force with all 262 saved hulls"] = editor.opened_path() == path and editor.scenario.units.size() == 262 and stored.units.size() == 262
	var start := Time.get_ticks_msec()
	await _click_control(_button_named(editor, "SAVE AND PLAY"))
	facts["save_and_open_briefing_ms"] = Time.get_ticks_msec() - start
	checks["Save and Play opens the custom mission briefing paused"] = main._briefing.visible and SimClock.paused and main.simulation.scenario_path == path
	if not main._briefing.visible: return
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	var blue_hulls := 0
	var red_hulls := 0
	for u: Unit in main.simulation.unit_manager.units:
		if not u.is_aircraft():
			blue_hulls += int(u.faction == "BLUE")
			red_hulls += int(u.faction == "RED")
	facts["blue_hulls"] = blue_hulls
	facts["red_hulls"] = red_hulls
	facts["loaded_actors"] = main.simulation.unit_manager.units.size()
	facts["played_mission_bytes"] = FileAccess.get_file_as_bytes(path).size()
	checks["Take Command puts the complete authored fleet on the live chart"] = main._command_taken and main.map.is_visible_in_tree() and blue_hulls == 147 and red_hulls == 115
	await _shot("large-fleet-command")


func _button_named(root: Node, label: String) -> Button:
	for child: Button in root.find_children("*", "Button", true, false):
		if child.text == label:
			return child
	return null


func _trace_coast(editor: ScenarioEditor) -> void:
	var chart := editor._chart
	await _click_control(_button_named(editor, "COAST"))
	await _click_control(chart.ruler.get_node("ZoomIn"))
	var scale := chart.ppn
	var origin := chart.center
	for point: Vector2 in [Vector2(12, 13), Vector2(33, 13), Vector2(21, 31)]:
		await _click(chart.get_global_transform_with_canvas() * chart.w2s(point))
	var inside := Vector2(21, 19)
	checks["clicking vertices fills the island"] = editor.on_land(inside) and editor.coast_index == 0
	await _type_in(editor._coast_name, "Pilot Rock")
	await _click_control(_button_named(editor, "FINISH"))
	var traced: Dictionary = editor.scenario.terrain.duplicate(true)
	checks["Finish preserves the label and closes the polygon"] = editor.coast_index < 0 and traced.land.size() == 1 and traced.land[0].name == "Pilot Rock"
	await _click(chart.get_global_transform_with_canvas() * chart.w2s(inside))
	await _click_control(_button_named(editor, "DELETE"))
	checks["Delete removes the selected coast"] = not editor.on_land(inside) and editor.scenario.terrain.land.is_empty()
	await _key_in(main.get_viewport(), KEY_Z, true)
	checks["Ctrl+Z restores the coast and its selection"] = editor.coast_index == 0 and editor.on_land(inside) and editor._coast_name.text == "Pilot Rock" and editor.scenario.terrain == traced
	await _shot("coastal-editor-undo")
	await _key_in(main.get_viewport(), KEY_Y, true)
	checks["Ctrl+Y replays the deletion without refitting"] = editor.scenario.terrain.land.is_empty() and chart.ppn == scale and chart.center == origin and not chart._auto_fit
	await _click_control(_button_named(editor, "UNDO"))
	await _click_control(_button_named(editor, "UNDO"))
	checks["a typed name takes one step to undo"] = editor._coast_name.text == "Landmass 1"
	await _click_control(_button_named(editor, "REDO"))
	checks["Redo restores the complete label"] = editor.scenario.terrain == traced
	await _click_control(_button_named(editor, "FINISH"))
	await _click_control(_button_named(editor, "PLACE"))


func _check_protection(editor: ScenarioEditor, original: Dictionary) -> void:
	# Lifeguard 6 is outside the author's named list.
	editor.select_unit(5)
	await _frames()
	await _frames()
	editor._properties_scroll.ensure_control_visible(editor._protect)
	await _frames()
	var loss: Array = original.objectives.loss
	checks["the visiting helicopter starts outside the protected group"] = not editor._protect.button_pressed
	await _click_control(editor._protect)
	var changed := editor.scenario.duplicate(true)
	checks["Protect leaves the author's custom loss rule intact"] = changed.objectives.loss[0] == loss[0] and changed.objectives.loss.size() == 2 and changed.objectives.loss[1].callsigns == ["Lifeguard 6"]
	await _shot("coastal-editor-protect")
	await _key_in(main.get_viewport(), KEY_Z, true)
	checks["Ctrl+Z restores protection and selection"] = editor.scenario == original and editor.selected_index == 5 and not editor._protect.button_pressed
	await _key_in(main.get_viewport(), KEY_Y, true)
	checks["Ctrl+Y restores the second group"] = editor.scenario == changed and editor._protect.button_pressed
	await _click_control(editor._protect)
	checks["unchecking the last new name removes only the new rule"] = editor.scenario == original
	editor.select_unit(-1)
	editor._properties_scroll.scroll_vertical = 0
	await _frames()


func _air_wing_trial() -> void:
	await _click_control(_button_named(main._menu, "BUILD A FLEET / EDIT MISSION"))
	var editor := main._editor
	var sc := ScenarioLoader.load_file("res://data/scenarios/carrier_qualification.json")
	sc.units[3].air_wing = []
	checks["station mission loads"] = editor.load_dict(sc)
	editor.select_unit(3)
	await _frames()
	var panel := editor._wing_box
	editor._properties_scroll.ensure_control_visible(panel)
	await _frames()
	checks["air group preview visible"] = panel._description.is_visible_in_tree() and panel._free == 24
	checks["group fits inside inspector"] = editor._properties_scroll.get_global_rect().encloses(panel._add.get_global_rect())
	await _click_control(panel._add)
	await _frames()
	editor._properties_scroll.ensure_control_visible(panel)
	await _frames()
	checks["one click adds six aircraft"] = panel._free == 18 and panel._spins.size() == 4
	await _shot("group")
	await _type_in(panel._search, "p8a")
	checks["name without punctuation finds Poseidon"] = panel._picker.item_count == 2
	await _shot("search")
	await _key_in(tree.root, KEY_ENTER)
	await _frames()
	checks["enter adds the only match"] = panel._free == 17 and panel._spins.has("usn_mpa_p8a")
	var rows_fit := true
	for spin: SpinBox in panel._spins.values():
		rows_fit = rows_fit and spin.get_global_rect().end.x <= editor._properties_scroll.get_global_rect().end.x
	checks["aircraft counts fit"] = rows_fit
	await _shot("mixed")
	editor.undo()
	editor.select_unit(3)
	checks["undo removes just the last edit"] = panel._free == 18 and not panel._spins.has("usn_mpa_p8a")


func _coastal_editor() -> void:
	checks["Coastal editor uses an isolated mission library"] = ScenarioIndex.user_root() != ScenarioIndex.USER_ROOT
	if ScenarioIndex.user_root() == ScenarioIndex.USER_ROOT: return
	await _click_control(_button_named(main._menu, "BUILD A FLEET / EDIT MISSION"))
	var editor := main._editor
	await _type_in(editor._name, "Harbor Pilot Draft")
	await _type_in(editor._palette_search, "usns_ah_mercy")
	await _click(editor._chart.get_global_transform_with_canvas() * editor._chart.w2s(Vector2.ZERO))
	await _trace_coast(editor)
	await _click_control(_button_named(editor, "SAVE"))
	var old_path := editor.opened_path()
	var old_draft := editor.scenario.duplicate(true)
	checks["the earlier draft is saved before generating a fleet"] = old_draft.units.size() == 1 and FileAccess.file_exists(old_path)
	if not FileAccess.file_exists(old_path): return
	var old_bytes := FileAccess.get_file_as_bytes(old_path)
	await _click_control(_button_named(editor, "FLEET BUILDER"))
	var popup := editor._recipe_popup
	var generate := popup.find_child("GenerateFleets", true, false) as Button
	checks["Fleet Builder opens with the generator and no starter"] = popup.visible and generate != null and popup.find_child("OpenHarborRelief", true, false) == null
	if generate == null: return
	await _window_click(popup, generate.get_global_rect().get_center())
	var generated := editor.scenario.duplicate(true)
	checks["the generated fleet opens as an unsaved document"] = generated.has("recipe") and editor.opened_path().is_empty() and not popup.visible
	await _click_control(_button_named(editor, "UNDO"))
	checks["Undo restores the previous draft and its save path"] = editor.scenario == old_draft and editor.opened_path() == old_path
	await _click_control(_button_named(editor, "REDO"))
	checks["Redo restores the full unsaved fleet"] = editor.scenario == generated and editor.opened_path().is_empty()
	await _click_control(_button_named(editor, "IMPORT JSON"))
	var source := FileAccess.get_file_as_string("res://tests/fixtures/coastal_mission.json")
	editor._json_text.text = source
	var load_text := _button_named(editor._json_popup, "LOAD FROM TEXT")
	await _window_click(editor._json_popup, load_text.get_global_rect().get_center())
	var question := ConfirmDiscard.asking(editor)
	checks["importing over the unsaved fleet asks first"] = question != null and editor.scenario == generated
	if question == null: return
	await _click_control(question.get_ok_button())
	var relief := editor.scenario.duplicate(true)
	var opened: bool = relief.name == "Coastal test chart" and editor.opened_path().is_empty() and not editor._json_popup.visible
	checks["an imported coastal chart opens as a new editable document"] = opened
	if not opened: return
	checks["the first task exposes its editable chart name"] = editor._area_label.text == "Medical Anchorage"
	await _check_protection(editor, relief)
	const MISSION_NAME := "Coastal Chart - Day Watch"
	await _type_in(editor._name, MISSION_NAME)
	await _click_control(_button_named(editor, "UNDO"))
	checks["undoing the typed name restores the imported id"] = editor.scenario == relief and editor._name.text == relief.name
	await _click_control(_button_named(editor, "REDO"))
	checks["redoing the name restores the entire line"] = editor._name.text == MISSION_NAME
	await _click_control(_button_named(editor, "SAVE"))
	var path := editor.opened_path()
	var saved := path != old_path and path.get_base_dir() == ScenarioIndex.user_root() and FileAccess.file_exists(path)
	checks["the edited relief mission saves separately and preserves the prior file"] = saved and FileAccess.get_file_as_bytes(old_path) == old_bytes
	if not saved: return
	var document := ScenarioLoader.load_file(path)
	checks["the saved relief copy has the edited name and the imported objectives"] = document.name == MISSION_NAME and document.objectives.victory.size() == relief.objectives.victory.size()
	await _click_control(_button_named(editor, "CLOSE"))
	var desk := main._menu
	var selected := desk._list.get_selected_items()
	var on_shelf: bool = desk.visible and desk._era == "custom" and selected.size() == 1 and desk._entries[selected[0]].path == path
	checks["closing the editor selects the edited copy in My Missions"] = on_shelf
	if not on_shelf: return
	await _click_control(desk._play)
	var briefing := main._briefing.visible and SimClock.paused and main.simulation.scenario_path == path
	checks["Accept opens the saved relief mission briefing"] = briefing and main.simulation.scenario_name == MISSION_NAME
	if not briefing: return
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	await _play_harbor_watch()


func _play_harbor_watch() -> void:
	var units := {}
	for unit: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		units[unit.spec.id] = unit
	var field := units.get("shore_air_station") as Unit
	var mercy := units.get("usns_ah_mercy") as Unit
	var relief_ship := units.get("usn_lpd_san_antonio") as Unit
	var survey := units.get("uscg_hc130j") as Unit
	var flight := units.get("usn_transport_c2a") as Unit
	checks["Take Command restores the ships, relief airfield and transport aircraft"] = main._command_taken and field != null and mercy != null and relief_ship != null and survey != null and flight != null
	if field == null or mercy == null or relief_ship == null or survey == null or flight == null: return
	checks["the two fixed-wing aircraft are ready at their relief field"] = survey.home == field and flight.home == field and survey.ready_to_launch() and flight.ready_to_launch()
	var mission := main.simulation.mission_manager
	var areas := TacticalMap.objective_marks(mission.victory_objectives, mission.loss_objectives)
	var area_names: Array[String] = []
	for area: Dictionary in areas:
		area_names.append(area.text)
	area_names.sort()
	checks["the live chart names both anchorages and the approach buoy"] = area_names == ["Approach Buoy", "Medical Anchorage", "Supply Anchorage"]
	facts["chart_destinations"] = area_names
	await _chart_click(field.position)
	await _key_in(main.get_viewport(), KEY_F3)
	var hangar := main._air_operations
	var type_index := hangar._type_ids.find(survey.spec.id)
	checks["F3 opens the relief airfield with the survey aircraft available"] = hangar.visible and hangar._base == field and type_index >= 0
	if not hangar.visible or type_index < 0: return
	if hangar._type_picker.selected != type_index:
		await _click_control(hangar._type_picker)
		await _popup_click(hangar._type_picker.get_popup(), type_index)
	checks["the survey aircraft is selected before launch"] = hangar._type_picker.selected == type_index
	if hangar._type_picker.selected != type_index:
		return
	hangar._count.value = 1
	await _click_control(hangar._launch)
	checks["Air Operations launches the HC-130J while the transport stays ready"] = survey.flight_state == Unit.FlightState.LAUNCHING and flight.ready_to_launch()
	await _click_control(hangar._back)
	await _chart_click(mercy.position)
	checks["Mercy can be inspected while directing the relief flight"] = main.map.selected == [mercy]
	var medical := mission.objective("mercy_station")
	if medical != null:
		await _chart_click(medical.center, MOUSE_BUTTON_RIGHT)
	checks["a chart order sends Mercy to Medical Anchorage"] = medical != null and mercy.has_route() and mercy.waypoints[-1].distance_to(medical.center) < 0.1
	var launch_start := SimClock.sim_time
	for second in ceili(survey.state_timer_s) + 5:
		if survey.flight_state != Unit.FlightState.LAUNCHING: break
		SimClock.advance(1.0)
	facts["survey_launch_seconds"] = SimClock.sim_time - launch_start
	checks["the field launches its survey flight into the running relief mission"] = survey.flight_state == Unit.FlightState.AIRBORNE and mission.result == MissionManager.Result.RUNNING
	# Let the aircraft clear its runway symbol before picking it on the live chart.
	SimClock.advance(45.0)
	var buoy := mission.objective("coast_survey")
	if survey.flight_state == Unit.FlightState.AIRBORNE and buoy != null:
		await _chart_click(survey.position)
		await _chart_click(buoy.center, MOUSE_BUTTON_RIGHT)
	checks["the survey flight can be sent to the Approach Buoy by chart"] = buoy != null and survey.has_route() and survey.waypoints[-1].distance_to(buoy.center) < 0.1
	await _chart_click(mercy.position)
	if not main.map.show_tags: await _key_in(main.get_viewport(), KEY_I, false, true)
	if main.map.show_track_numbers: await _key_in(main.get_viewport(), KEY_K, false, true)
	main.map.set_symbol_mode(TacticalMap.SymbolMode.LARGE)
	if not main.map.has_layer("graticule"): main.map.toggle_layer("graticule")
	for step in 2:
		await _chart_click(Vector2(3, 0), MOUSE_BUTTON_WHEEL_UP)
	main._world_view.set_orbit(55.0, 12.0, 0.7)
	await _click_control(main.command_bar.buttons["toggle_pause"])
	checks["Resume runs the relief watch with Mercy under way and Coast Guard 14 airborne"] = not SimClock.paused and mercy.speed_kn > 0.0 and survey.flight_state == Unit.FlightState.AIRBORNE
	await _move(Vector2(3, 3))
	await _shot("coastal-editor-chart")


## Run the exercise with the chart and F3 controls. Only waiting time is advanced here.
func _broken_signal_trial() -> void:
	var menu := main._menu
	var viewport := main.get_viewport()
	main._apply_options(GameOptions.normal(), false, false)
	menu._set_era("training")
	var i := menu._entries.find_custom(func(row: Dictionary) -> bool: return row.id == "training_beacon")
	checks["the exercise is on the Training shelf"] = i >= 0
	if i < 0:
		return
	menu._list.select(i)
	menu._on_selected(i)
	await _frames()
	await _shot("broken-signal")
	await _click_control(menu._play)
	checks["the briefing opens"] = main._briefing.visible
	if not main._briefing.visible:
		return
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	Debug.log_events = false
	var sim := main.simulation
	var units := {}
	for u: Unit in sim.unit_manager.units:
		units[u.spec.id] = u
	var field := units.get("shore_air_station") as Unit
	var king := units.get("usaf_hc130j") as Unit
	var mm := sim.mission_manager
	var map := main.map
	var hangar := main._air_operations
	checks["the field has a ready rescue support aircraft"] = field != null and king != null and king.ready_to_launch()
	if not checks["the field has a ready rescue support aircraft"]:
		return
	await _shot("first-chart")
	await _chart_click(field.position)
	await _key_in(viewport, KEY_F3)
	await _shot("first-launch")
	var index := hangar._type_ids.find(king.spec.id)
	checks["Air Operations opens at Andersen"] = hangar.visible and hangar._base == field and index >= 0
	if not checks["Air Operations opens at Andersen"]:
		return
	if hangar._type_picker.selected != index:
		await _click_control(hangar._type_picker)
		await _popup_click(hangar._type_picker.get_popup(), index)
	await _click_control(hangar._launch)
	await _click_control(hangar._back)
	checks["King 71 launches"] = king.flight_state == Unit.FlightState.LAUNCHING
	if not checks["King 71 launches"]:
		return
	SimClock.advance(ceilf(king.state_timer_s) + 55)
	await _frames()
	await _chart_click(king.position)
	checks["the flight can be selected away from its runway"] = map.selected == [king]
	await _chart_click(mm.objective("datum").center, MOUSE_BUTTON_RIGHT)
	checks["the chart sends King to First Report"] = king.has_route() and king.waypoints[-1].distance_to(mm.objective("datum").center) < 0.15
	if not checks["the chart sends King to First Report"]:
		return
	await _shot("outbound")
	for tick in 140:
		if not mm.tasking_updates.is_empty(): break
		SimClock.advance(5)
	await _frames()
	var note := map.tasking_notice
	checks["the next fix is in the orders"] = note.box.has_area() and note.locate.has_area() and mm.tasking_updates.size() == 1
	if not checks["the next fix is in the orders"]:
		return
	var fix := note.point
	var north := mm.objective("fix_north") != null
	facts["bearing"] = "north" if north else "south"
	await _shot("second-bearing")
	await _click(map.global_position + note.locate.get_center())
	checks["locating the fix keeps the flight"] = map.selected == [king] and map.world_to_screen(fix).distance_to(map.unobstructed_chart_rect().get_center()) < 1
	await _click(map.global_position + note.dismiss.get_center())
	await _chart_click(fix, MOUSE_BUTTON_RIGHT)
	checks["the same aircraft changes course"] = king.has_route() and king.waypoints[-1].distance_to(fix) < 0.15
	if not checks["the same aircraft changes course"]:
		return
	for tick in 140:
		if mm.tasking_updates.size() == 2: break
		SimClock.advance(5)
	await _frames()
	checks["the pickup report is at the fix"] = mm.tasking_updates.size() == 2 and note.point == fix
	if not checks["the pickup report is at the fix"]:
		return
	await _shot("pickup-report")
	await _click(map.global_position + note.dismiss.get_center())
	await _key_in(viewport, KEY_F3)
	await _click_control(hangar._return)
	checks["the search pilot accepts the return order"] = king.returning
	await _click_control(hangar._back)
	await _key_in(viewport, KEY_BRACKETLEFT)
	var base: Unit = units["usn_lha_america"] if north else field
	var rescue: Unit = units["usn_mh53e" if north else "usaf_hh60w"]
	var quick := OS.get_cmdline_user_args().has("--quick-rescue")
	if quick:
		await _chart_click(fix, MOUSE_BUTTON_RIGHT)
		var popup := main._cds_menus._root
		checks["the ship offers a rescue at the top of its menu"] = popup != null and popup.visible and popup.get_item_text(0).begins_with("Rescue ")
		if not checks["the ship offers a rescue at the top of its menu"]:
			return
		await _shot("rescue-choice")
		await _choose_action({"kind": "rescue_now", "flight": rescue})
		checks["the quick order preserves the chart and clock"] = not hangar.visible and SimClock.paused and map.selected == [rescue.rescue_ship]
	else:
		await _chart_click(base.position)
		await _key_in(viewport, KEY_F3)
		var tabs := hangar._plan_tabs.get_tab_bar()
		await _click(tabs.global_position + tabs.get_tab_rect(4).get_center())
		await _frames()
		checks["the nearby helicopter can pick up the team"] = hangar._rescuing and hangar._base == base and hangar._type_id == rescue.spec.id and _fits(hangar._launch) and not hangar._launch.disabled
		await _shot("rescue-plan")
		if not checks["the nearby helicopter can pick up the team"]:
			return
		await _click_control(hangar._launch)
		await _click_control(hangar._back)
	checks["four seats assigned on the right aircraft"] = rescue.rescue_ship != null and rescue.rescue_party == 4
	if not checks["four seats assigned on the right aircraft"]:
		return
	for tick in 300:
		if rescue.people_aboard > 0: break
		SimClock.advance(5)
	await _frames()
	checks["pickup alone cannot win the exercise"] = rescue.people_aboard == 4 and mm.result == MissionManager.Result.RUNNING
	await _chart_click(rescue.position)
	await _shot("return-flight")
	for tick in 310:
		if mm.result != MissionManager.Result.RUNNING: break
		SimClock.advance(5)
	await _frames()
	checks["both flights recover and the four people are safe"] = mm.result == MissionManager.Result.VICTORY and king.completed_sorties == 1 and rescue.completed_sorties == 1 and mm.objective("rescue").complete
	checks["the debrief closes any overlapping chart symbol menu"] = main._report.visible and not main._cds_menus.is_open() and not map.menu_open
	facts["exercise_seconds"] = SimClock.sim_time
	await _shot("exercise-result")


func _tasking_trial() -> void:
	main._apply_options(GameOptions.normal(), false, false)
	main.simulation.seed_override = 2
	main.start_scenario("res://data/scenarios/lifeline_01_marianas.json")
	main._on_briefing_start(true)
	await _frames()
	var group: Array[Unit] = []
	for u: Unit in main.simulation.unit_manager.units:
		if u.callsign == "USS Ohio":
			group.push_front(u)
		elif u.callsign == "USS Blue Ridge":
			group.append(u)
	var map := main.map
	map.select_units(group)
	var mm := main.simulation.mission_manager
	var note := map.tasking_notice
	# Race control moves the relay gate between the fourth minute
	# and 06:40. Advance through the real event on quarter-second ticks.
	var old := mm.objective("relay").center
	SimClock.advance(401.0)
	await _frames()
	var gate := mm.objective("relay").center
	var sent := mm.orders_given
	checks["Marianas race control moved the gate"] = gate != old and note.point == gate and note.seen == 0
	checks["notice fits the chart and clears the compass"] = note.box.has_area() and Rect2(Vector2.ZERO, map.size).encloses(note.box) and not note.box.intersects(ChartInstruments.STAMP)
	checks["new location and dismissal are separate"] = note.locate.has_area() and not note.dismiss.intersects(note.locate)
	await _shot("changed-orders")
	var before := map.chart_view()
	await _click(map.global_position + note.box.get_center(), MOUSE_BUTTON_RIGHT)
	checks["right-click locates the new gate without clearing the notice"] = map.world_to_screen(gate).distance_to(map.unobstructed_chart_rect().get_center()) < 1.0 and note.box.has_area()
	await _shot("located-gate")
	await _key_in(main.get_viewport(), KEY_BRACKETLEFT)
	checks["back restores the earlier chart view"] = before == map.chart_view()
	await _click(map.global_position + note.locate.get_center())
	checks["Locate reaches the same position"] = map.world_to_screen(gate).distance_to(map.unobstructed_chart_rect().get_center()) < 1.0
	await _click(map.global_position + note.box.get_center())
	await _frames()
	var briefing := main._briefing
	checks["orders open to the current date and gate"] = briefing.visible and briefing._body.get_parsed_text().contains(mm.tasking_updates.back().text) and note.seen == 1
	await _shot("orders-briefing")
	await _key_in(main.get_viewport(), KEY_F1)
	await _frames()
	checks["F1 returns to a clear chart"] = not briefing.visible and not note.box.has_area()
	checks["reading orders preserves the group, clock and issued orders"] = group.size() == 2 and group == map.selected and mm.orders_given == sent and SimClock.paused and SimClock.sim_time == 401.0
	await _shot("orders-read")
	await _key_in(main.get_viewport(), KEY_BRACKETLEFT)
	await _key_in(main.get_viewport(), KEY_F1)
	await _frames()
	var body := briefing._body
	await _click(body.global_position + Vector2(28, body.get_line_offset(1) + 10))
	await _frames()
	checks["the dated order locates the gate after the notice clears"] = not briefing.visible and map.world_to_screen(gate).distance_to(map.unobstructed_chart_rect().get_center()) < 1.0
	checks["locating an old report preserves the watch and hook"] = SimClock.paused and group == map.selected and mm.orders_given == sent


func _find_intro_units() -> void:
	for unit: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		if unit.spec.id == "usn_ddg_arleigh_burke_iia": host = unit
		if unit.spec.id == "rnon_ffg_fridtjof_nansen": frigate = unit
		if unit.is_aircraft(): helo = unit


func _comms_location() -> void:
	var original_view := main.map.chart_view()
	var original_camera := main._world_view.camera_mode()
	var reported := host.position
	main.status_boards.restore_messages(["[b]08:00[/b]   Earlier text-only report"])
	main.radio.flash("Position report", "info", host)
	host.position += Vector2(4, 3)
	main.map.center_on(reported + Vector2(18, -11))
	main.map.zoom_at_center(1.5)
	var saved_view := main.map.chart_view()
	# The live radio shortcut and the later COMMS row must agree
	# even if the speaker has sailed on before we use either one.
	await _frames()
	var reports: Array = main.map._radio_layout.get("reports", [])
	checks["Latest fix has a live LOCATE tab"] = not reports.is_empty() and reports[0].fix == reported
	if checks["Latest fix has a live LOCATE tab"]:
		var tab: Rect2 = reports[0].box
		var given := main.simulation.mission_manager.orders_given
		await _shot("live-report")
		await _click(main.map.get_global_transform_with_canvas() * tab.get_center(), MOUSE_BUTTON_RIGHT)
		checks["Live Locate centres the recorded position with the frigate still selected"] = main.map.world_to_screen(reported).distance_to(main.map.unobstructed_chart_rect().get_center()) < 1.0 and main.map.selected == [frigate]
		checks["Live Locate sends no order and keeps scale and pause"] = main.simulation.mission_manager.orders_given == given and main.map.ppn == saved_view.ppn and SimClock.paused
		await _key_in(main.get_viewport(), KEY_BRACKETLEFT)
		checks["Previous view undoes the radio jump"] = main.map.chart_view() == saved_view
	var previous_root := SaveGame.root_override
	SaveGame.root_override = output_dir.path_join("engagements")
	var path := SaveGame.slot_path("comms-location")
	var saved := main.save_engagement("comms-location", "manual", "Report location")
	main.status_boards.clear_messages()
	var loaded := main.load_engagement(path) if saved == "" else saved
	SaveGame.root_override = previous_root
	checks["Engagement with a Comms location saves and reloads"] = saved == "" and loaded == ""
	if loaded != "":
		host.position = reported
		return
	await _frames()
	checks["The saved chart position and zoom survive the first frames after load"] = main.map.chart_view() == saved_view
	_find_intro_units()
	main.map.set_follow_selection(true)
	await _click(main.data_display.get_global_transform_with_canvas() * main.data_display._lamp_rect.get_center())
	var comms := main.status_boards._comms
	checks["Comms restores reports and leaves legacy messages as plain text"] = main.status_boards.showing_comms() and comms.get_parsed_text().begins_with("Locate") and comms.get_parsed_text().ends_with("Earlier text-only report")
	await _shot("comms-location")
	var inset := comms.get_theme_stylebox("normal").get_offset()
	await _click(comms.get_global_transform_with_canvas() * (inset + Vector2(12, comms.get_line_height(0) * 0.5)))
	checks["Clicking Locate returns to the position at report time after restore"] = not main.status_boards.visible and main.map.world_to_screen(reported).distance_to(main.map.unobstructed_chart_rect().get_center()) < 1.0
	checks["Locate preserves the command selection, zoom and camera mode"] = main.map.selected == [frigate] and main.map.ppn == saved_view.ppn and main._world_view.camera_mode() == original_camera and not main.map.follow_selection
	host.position = reported
	main.map.restore_chart_view(original_view)
	main.status_boards.close_boards()


func _read_live_comms() -> void:
	var boards := main.status_boards
	var log := boards.comms
	var m := main.map
	var manager := main.simulation.unit_manager
	var data := main.data_display
	var lamp := data.get_global_transform_with_canvas() * data._lamp_rect.get_center()
	main.radio.clear()
	checks["launch on a real deck"] = manager.issue_order(host, Order.launch_aircraft())
	SimClock.advance(ceilf(helo.state_timer_s) + 1.0)
	checks["recall the launched helicopter"] = helo.airborne() and manager.issue_order(helo, Order.return_to_base())
	for second in 360:
		if helo.flight_state == Unit.FlightState.TURNAROUND:
			break
		SimClock.advance(1.0)
	checks["landing was the last radio speaker"] = helo.flight_state == Unit.FlightState.TURNAROUND and main.radio.last_speaker == helo
	m.select_units([frigate])
	main.set_classic_keys(true, false)
	m.grab_focus()
	await _key_in(main.get_viewport(), KEY_SPACE)
	checks["Classic Space finds the ship that recovered the helicopter"] = m.selected == [host] and SimClock.paused
	main.set_classic_keys(false, false)
	m.select_units([frigate, host])
	var group := m.selected.duplicate()
	var zoom := m.ppn
	var old_view := m.chart_view()
	checks["there is room for a separate COMMS target"] = data._comms_rect.size.x > data._lamp_rect.size.x + 40 and not data._comms_rect.intersects(data._scale_rect.grow(3.0))
	await _click(lamp, MOUSE_BUTTON_WHEEL_DOWN)
	checks["a wheel over the lamp leaves the board closed"] = not boards.visible
	await _click(data.get_global_transform_with_canvas() * data._comms_rect.get_center())
	checks["the whole log and filters fit"] = boards.showing_comms() and _fits(boards) and _fits(log._find) and _fits(log._latest)
	await _shot("radio-traffic")
	var short := boards.get_global_rect()
	checks["the compact page leaves chart space"] = short.position.y >= m.get_global_rect().position.y + m.size.y * 0.30
	await _click_control(log._expand)
	checks["expand keeps traffic in view"] = log.expanded() and boards.size.y > short.size.y and _fits(boards)
	await _shot("radio-expanded")
	await _click_control(log._expand)
	checks["compact restores the same footprint"] = not log.expanded() and boards.get_global_rect() == short
	await _click_control(log._find)
	await _type_in(log._find, "seahawk")
	facts["radio_filter"] = [log._find.text, log._count.text, log.view.get_parsed_text()]
	checks["log search only finds the flight"] = log.view.get_parsed_text().contains(helo.callsign) and not log.view.get_parsed_text().contains("Merchant")
	checks["search leaves the clock and ships untouched"] = SimClock.paused and m.selected == group and m.chart_view() == old_view
	await _click_control(log._located)
	var text := log.view.get_parsed_text()
	checks["only located reports survive"] = text.begins_with("Locate") and text.count("Locate") >= 2
	await _shot("radio-search")
	await _click_control(log._hold)
	checks["explicit hold set"] = log._hold.button_pressed and not log._find.has_focus()
	SimClock.set_paused(false)
	var start := SimClock.sim_time
	SimClock._advance_frame(SimClock.TICK_DT)
	main.radio.flash("Communications check", "warn", host)
	await _frames()
	await _frames()
	checks["held log still with time moving"] = not SimClock.paused and log.view.get_parsed_text() == text and log._incoming > 0
	checks["unseen warning lights the lamp"] = main.data_display.unread_alerts > 0 and log._latest.text.contains("UNREAD")
	facts["held_since"] = start
	await _shot("radio-held")
	var heard := log._snapshot.filter(func(row: Dictionary) -> bool: return log._passes(row))
	var inset := log.view.get_theme_stylebox("normal").get_offset()
	var stamp := log.view.get_global_transform_with_canvas() * (inset + Vector2(92, log.view.get_line_height(0) * 0.5))
	await _click(stamp)
	await _frames()
	var replay := main._report._playback
	checks["clicking the stamp pauses at the earlier plot"] = replay != null and not replay._playing and SimClock.paused and not heard.is_empty()
	if replay != null and not heard.is_empty():
		var frozen := SimClock.sim_time
		var index := replay.chart.index
		var when: float = heard[0].time_s
		checks["radio review fits this display"] = _fits(replay) and _fits(replay._play) and _fits(replay._slider) and _fits(replay._clock) and _fits(replay.chart)
		checks["report uses the fix and no later plot"] = replay.record.frames[index].time_s <= when and replay.chart.event_fix == heard[0].position and replay.chart.floor_layer.view_center_nm == heard[0].position
		checks["call is still legible"] = replay._radio.text.contains(helo.callsign) and replay._radio.text.contains("Recovered")
		await _shot("radio-replay")
		await _key_in(main.get_viewport(), KEY_HOME)
		checks["rewind edits only the displayed sample"] = replay.chart.index == 0 and replay.chart.event_fix == Vector2.INF and SimClock.sim_time == frozen and m.selected == group
		await _key_in(main.get_viewport(), KEY_RIGHT)
		checks["one key advances one recorded plot"] = replay.chart.index == 1 and not replay._playing
		await _key_in(main.get_viewport(), KEY_ESCAPE)
		await _frames()
		checks["return to the held page at the original rate"] = not SimClock.paused and not main._report.visible and boards.showing_comms() and log._hold.button_pressed and log.view.get_parsed_text() == text and m.selected == group and m.chart_view() == old_view
	SimClock.set_paused(true)
	await _click(lamp)
	checks["lamp clears filters and shows missed report"] = boards.showing_comms() and log._find.text == "" and not log._hold.button_pressed and not log._located.button_pressed and log.view.get_parsed_text().contains("Communications check") and main.data_display.unread_alerts == 0
	await _click_control(log._alerts)
	checks["alerts only"] = log.view.get_parsed_text().contains("Communications check") and not log.view.get_parsed_text().contains("Recovered aboard")
	await _click_control(log._latest)
	for i in 50:
		main.radio.flash("Radio check %02d" % i, "info", host)
	await _frames()
	var area := log.view.get_global_rect()
	await _click(area.get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	var scroll := log.view.get_v_scroll_bar().value
	checks["scroll down holds the visible page"] = scroll > 0 and log._hold.button_pressed
	var lines := log.view.get_parsed_text()
	main.radio.flash("Radio check complete", "info", host)
	await _frames()
	checks["scroll position survives more traffic"] = lines == log.view.get_parsed_text() and scroll == log.view.get_v_scroll_bar().value
	await _click_control(log._hold)
	checks["resume to newest"] = log.view.get_parsed_text().contains("Radio check complete") and log.view.get_v_scroll_bar().value == 0 and not log._hold.button_pressed
	await _click_control(log._find)
	await _type_in(log._find, "Recovered")
	var rect := log.view.get_theme_stylebox("normal").get_offset()
	await _click(log.view.get_global_transform_with_canvas() * (rect + Vector2(12, log.view.get_line_height(0) * 0.5)))
	checks["locate from search keeps group and zoom"] = not boards.visible and m.selected == group and m.ppn == zoom
	checks["clock ticked while log was held"] = SimClock.sim_time > start


func _chart_marks() -> void:
	var map := main.map
	var center := map.center_nm
	var zoom := map.ppn
	var paused_time := SimClock.sim_time
	var selected := map.selected.duplicate()
	var proposed := Vector2(7, 8)
	const LABEL := "Convoy rendezvous"
	await _click_control(main.command_bar.buttons["chart_menu"])
	await _choose_action({"kind": "palette", "id": "chart_mark"})
	await _chart_click(proposed)
	var dialog := main._mark_dialog
	checks["chart mark editor opens at the picked point"] = dialog.visible and main._mark_label.has_focus()
	if not dialog.visible: return
	await _type_in(main._mark_label, LABEL)
	await _key_in(dialog, KEY_ENTER)
	checks["Enter stores the labeled mark and closes the editor"] = not dialog.visible and map.chart_marks.size() == 1
	if dialog.visible or map.chart_marks.size() != 1: return
	var location: Vector2 = map.chart_marks.keys()[0]
	checks["chart mark uses the picked world location"] = map.world_to_screen(location).distance_to(map.world_to_screen(proposed)) < 2.0 and map.chart_marks[location] == LABEL
	await _move(map.get_global_transform_with_canvas() * (map.size * Vector2(0.78, 0.35)))
	await _shot("chart-mark")
	# Change the transform using the same gestures the player uses, then pick the mark again.
	var point := map.get_global_rect().get_center()
	var pan := InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(2.0, -1.0)
	main.get_viewport().push_input(pan, true)
	await _click(point, MOUSE_BUTTON_WHEEL_UP)
	checks["pan and zoom move the viewport around the same mark"] = map.center_nm != center and map.ppn > zoom and map.chart_marks.has(location)
	await _key_in(main.get_viewport(), KEY_INSERT)
	await _chart_click(location)
	checks["transformed mark opens its saved label"] = dialog.visible and main._mark_label.text == LABEL
	if not dialog.visible: return
	await _type_in(main._mark_label, "Rendezvous revised")
	await _key_in(dialog, KEY_ENTER)
	checks["editing updates a single anchored mark"] = map.chart_marks.size() == 1 and map.chart_marks.get(location) == "Rendezvous revised"
	await _key_in(main.get_viewport(), KEY_INSERT)
	await _chart_click(location)
	await _type_in(main._mark_label, "Discard this edit")
	await _key_in(dialog, KEY_ESCAPE)
	checks["Escape discards an unfinished label edit"] = not dialog.visible and map.chart_marks.get(location) == "Rendezvous revised"
	await _key_in(main.get_viewport(), KEY_INSERT)
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["Escape leaves mark placement without opening the editor"] = map.interaction_mode == TacticalMap.InteractionMode.SELECT and not dialog.visible
	await _key_in(main.get_viewport(), KEY_INSERT)
	await _chart_click(location)
	checks["existing chart mark has a remove button"] = dialog.visible and main._mark_remove.is_visible_in_tree()
	if checks["existing chart mark has a remove button"]:
		await _window_click(dialog, main._mark_remove.get_global_rect().get_center())
	checks["removing a mark clears it from the chart"] = map.chart_marks.is_empty() and not dialog.visible
	checks["annotation retains the hooked platform and paused clock"] = map.selected == selected and SimClock.paused and SimClock.sim_time == paused_time
	map.center_nm = center
	map.ppn = zoom


func _type_in(field: LineEdit, value: String) -> void:
	field.grab_focus()
	var window := field.get_window()
	await _key_in(window, KEY_A, true)
	for index in value.length():
		var event := InputEventKey.new()
		event.unicode = value.unicode_at(index)
		event.pressed = true
		window.push_input(event, true)
	await _frames()


func _key_in(viewport: Viewport, keycode: Key, ctrl := false, shift := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		viewport.push_input(event, true)
	await _frames()


func _pause_timer_trial(play_out: bool) -> void:
	var clock := main._pause_timer
	var keys := main.command_bar.buttons
	var viewport := main.get_viewport()
	var start := SimClock.sim_time
	await _click_control(keys.time_menu)
	await _choose_action({"kind": "palette", "id": "pause_timer"})
	checks["time menu opens the pause timer"] = clock.visible and SimClock.paused
	if not clock.visible:
		return
	await _type_in(clock._duration, "1:60")
	await _key_in(clock, KEY_ENTER)
	checks["invalid seconds keep the dialog open"] = clock.visible and clock.get_ok_button().disabled
	await _type_in(clock._duration, "07:35")
	checks["typing resumes immediately after a rejected interval"] = clock._duration.text == "07:35" and not clock.get_ok_button().disabled
	await _shot("pause-timer")
	await _key_in(clock, KEY_ENTER)
	checks["timer accepts an exact interval and leaves a paused game paused"] = clock.armed() and not clock.visible and SimClock.paused and clock.remaining() == 455
	await _key_in(viewport, KEY_G, false, true)
	await tree.create_timer(0.2).timeout
	checks["expanded chart shows the countdown"] = main._chart_full and _fits(keys.toggle_pause) and keys.toggle_pause.text == "RESUME 07:35"
	await _key_in(viewport, KEY_G, false, true)
	await _key_in(viewport, KEY_F10)
	var watch := main._world_view.watch
	await _frames()
	checks["observer shows the same countdown"] = main._world_full and _fits(watch) and watch.buttons.toggle_pause.text == "RESUME 07:35"
	await _shot("observer-timer")
	await _click_control(watch.buttons.time_menu)
	await _choose_action({"kind": "palette", "id": "clear_pause_timer"})
	checks["observer cancels without resuming"] = not clock.armed() and SimClock.paused and SimClock.sim_time == start
	await _key_in(viewport, KEY_F10)
	if not play_out:
		return
	# Pass the opening reports which automatically return the watch to 1×.
	SimClock.advance(10.0)
	start = SimClock.sim_time
	await _key_in(viewport, KEY_T, false, true)
	checks["Shift+T opens timer"] = clock.visible
	if not clock.visible:
		return
	await _window_click(clock, clock._choices.get_child(1).get_global_rect().get_center())
	checks["quick presets update entry"] = clock._duration.text == "01:00"
	await _type_in(clock._duration, "0:02")
	await _window_click(clock, clock.get_ok_button().get_global_rect().get_center())
	await _click_control(keys.time_menu)
	await _choose_action({"kind": "palette", "id": "speed_3"})
	await _click_control(keys.toggle_pause)
	var deadline := Time.get_ticks_msec() + 15000
	while not SimClock.paused and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	await tree.create_timer(0.2).timeout
	checks["timer stops the compressed watch on time"] = SimClock.paused and SimClock.sim_time == start + 2.0 and not clock.armed()
	checks["timer leaves the chosen rate in place"] = SimClock.multiplier() == 10
	checks["time up remains visible until resuming"] = keys.toggle_pause.text == "RESUME 00:00"
	await _shot("timer-stopped")


func _saved_views() -> void:
	var chart := main.map
	var pane := main.regional
	var tabs := pane.views
	var edit := main._view_editor
	var viewport := main.get_viewport()
	var original := chart.chart_view()
	var selection := chart.selected.duplicate()
	await _key_in(viewport, KEY_Z, false, true)
	checks["name the current chart from the keyboard"] = edit.visible and edit._name.has_focus() and edit.get_ok_button().disabled
	if not edit.visible:
		return
	await _type_in(edit._name, "Convoy")
	await _key_in(edit, KEY_ENTER)
	checks["named view gets a regional key"] = not edit.visible and _fits(tabs._keys.A) and tabs.saved.has("A")
	if not checks["named view gets a regional key"]:
		return
	chart.fit_to(chart.center_nm + Vector2(7, 5), 66.0)
	await _frames()
	var second := chart.chart_view()
	await _click_control(tabs._add)
	checks["plus opens the next empty slot"] = edit.visible and edit._slot == "B"
	if not edit.visible:
		return
	await _type_in(edit._name, "Northern exit")
	await _shot("name-chart-view")
	await _key_in(edit, KEY_ENTER)
	await _move(tabs._keys.A.get_global_rect().get_center())
	checks["one caption for a named view"] = tabs._keys.A.tooltip_text.is_empty() and _fits(pane._caption)
	checks["preview the saved area without panning"] = pane._saved_box.has_area() and chart.chart_view() == second and pane._caption.text.contains("Convoy") and not pane._caption.get_global_rect().intersects(tabs.get_global_rect())
	await _shot("chart-views")
	await _click_control(tabs._keys.A)
	checks["recall by letter preserves the group"] = chart.chart_view() == original and chart.selected == selection and tabs._keys.A.button_pressed
	await _key_in(viewport, KEY_BRACKETLEFT)
	checks["back undoes the saved jump"] = chart.chart_view() == second
	await _key_in(viewport, KEY_Z)
	checks["Z cycles around the row"] = chart.chart_view() == original and SimClock.paused
	var course := frigate.waypoints.duplicate()
	await _click(tabs._keys.B.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	checks["right-click edits a slot without plotting"] = edit.visible and edit._name.text == "Northern exit" and frigate.waypoints == course
	if edit.visible:
		await _type_in(edit._name, "Discard")
		await _key_in(edit, KEY_ESCAPE)
		checks["Escape retains both views"] = not edit.visible and tabs.saved.B.label == "Northern exit"
	for slot: String in ["B", "A"]:
		await _click(tabs._keys[slot].get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		if edit.visible:
			await _window_click(edit, edit._remove.get_global_rect().get_center())
	checks["last removal clears the tabs"] = not tabs.visible and tabs.saved.is_empty() and chart.selected == selection and chart.chart_view() == original


func _shortcut_board() -> void:
	var viewport := main.get_viewport()
	var classic := main.classic_keys
	var board := main._key_help
	var previous := main.map.chart_view()
	main.set_classic_keys(true, false)
	await _key_in(viewport, KEY_H)
	await _frames()
	checks["Classic keys fit on screen including the close button"] = _fits(board._panel) and _fits(board._header)
	await _shot("keys")
	var area := board._scroll
	var bar := area.get_v_scroll_bar()
	if bar.visible:
		var top := board._header.get_global_rect()
		await _click(area.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
		checks["wheel reads the rest of the keys without dismissing them"] = board.visible and area.scroll_vertical > 0
		await _key_in(viewport, KEY_HOME)
		checks["Home returns to the first shortcut"] = board.visible and area.scroll_vertical == 0
		await _key_in(viewport, KEY_PAGEDOWN)
		checks["Page Down scrolls the keys and keeps the heading"] = board.visible and area.scroll_vertical > 0 and top == board._header.get_global_rect()
		await _key_in(viewport, KEY_END)
		checks["End reveals the last shortcut"] = board.visible and is_equal_approx(bar.value + bar.page, bar.max_value)
		await _shot("keys-end")
		await _key_in(viewport, KEY_PAGEUP)
		checks["Page Up scrolls back"] = board.visible and bar.value + bar.page < bar.max_value
		await _key_in(viewport, KEY_ESCAPE)
		await _key_in(viewport, KEY_H)
		checks["reopening the list starts at the top"] = board.visible and area.scroll_vertical == 0
	elif main.get_viewport_rect().size.y >= 720:
		checks["all shortcuts are visible together"] = _fits(board._columns)
	await _click(area.get_global_rect().get_center())
	checks["click dismisses help"] = not board.visible
	checks["reading the keys leaves the chart alone"] = previous == main.map.chart_view() and main.map.selected == [frigate]
	main.set_classic_keys(classic, false)


func _command_panes() -> void:
	await _shortcut_board()
	var viewport := main.get_viewport()
	var bar := main.command_bar
	var chart := main.map
	var divider := main._divider
	var origin := chart.size.y
	var view := chart.chart_view()
	var target := divider.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = target
	viewport.push_input(motion, true)
	var button := InputEventMouseButton.new()
	button.position = target
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	viewport.push_input(button, true)
	motion = InputEventMouseMotion.new()
	motion.position = target - Vector2(0, 70)
	motion.relative = Vector2(0, -70)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(motion, true)
	await _frames()
	checks["the sash previews without reallocating the 3D surface"] = chart.size.y == origin and divider._held
	await _shot("pane-drag")
	button = InputEventMouseButton.new()
	button.position = motion.position
	button.button_index = MOUSE_BUTTON_LEFT
	viewport.push_input(button, true)
	await _frames()
	checks["divider follows the released mouse"] = absf(chart.size.y - origin + 70.0) <= 1.1 and not divider._held
	checks["resizing preserves the hook, scale and square overview"] = chart.selected == [frigate] and chart.chart_view() == view and is_equal_approx(main.regional.size.x, main.regional.size.y)
	checks["resized bottom panels fit"] = _fits(main.regional) and _fits(main._world_view) and _fits(main.data_display)
	await _shot("deep-panes")
	await _click_control(bar.buttons["chart_menu"])
	await _choose_action({"kind": "palette", "id": "chart_full"})
	checks["expanded chart keeps the command strip and stops the hidden observer"] = _fits(chart) and _fits(bar) and not main._world_view.is_processing() and not main._bottom_strip.visible
	checks["clock and split control remain available in the expanded view"] = _fits(bar.watch_clock) and bar.watch_clock.text.ends_with(DataDisplay.clock_text()) and _fits(bar.restore_panes)
	await _shot("full-chart")
	await _click_control(bar.watch_clock)
	checks["expanded clock opens the message log"] = main.status_boards.showing_comms()
	await _key_in(viewport, KEY_ESCAPE)
	await _key_in(viewport, KEY_F10)
	checks["full observer from chart"] = main._world_full and _fits(main._world_view)
	checks["the chart guide clears before the first frame in 3D"] = not main._command_guide.visible
	var watch := main._world_view.watch
	var keys := watch.buttons
	checks["observer clock shows the same watch"] = _fits(watch) and keys.message_lamp.text.ends_with(DataDisplay.clock_text())
	for id: String in keys:
		checks["visible observer key " + id] = _fits(keys[id])
	await _shot("observer-watch")
	var observer := main._world_view
	await _click_control(keys.observer_controls)
	checks["hide leaves a live picture without chrome"] = observer.controls_hidden and observer.is_processing() and not (observer._subject_label.is_visible_in_tree() or observer._hud.visible or observer._camera_controls.visible or watch.visible)
	await _move(observer.get_global_rect().get_center())
	await _shot("observer-clear")
	await _turn_observer()
	checks["camera and Escape drag cancellation work without chrome"] = observer.controls_hidden and not observer._show_controls.visible
	await _move(observer.global_position + Vector2(300, 12))
	checks["top edge offers the mouse a way back"] = _fits(observer._show_controls)
	await _click_control(observer._show_controls)
	checks["show restores the full watch and controls"] = _fits(watch) and _fits(observer._camera_controls) and not observer.controls_hidden
	await _key_in(viewport, KEY_H, false, true)
	checks["Shift+H hides the watch"] = observer.controls_hidden and not watch.visible
	await _key_in(viewport, KEY_ESCAPE)
	checks["first Escape returns controls before leaving 3D"] = main._world_full and not observer.controls_hidden and _fits(watch)
	await _inspection_angles()
	await _click_control(keys.next_platform)
	checks["observer advances the hook and camera"] = chart.selected.size() == 1 and chart.selected.front() != frigate and main._world_view._focus.get("unit") == chart.selected.front()
	await _click_control(keys.previous_platform)
	checks["observer returns to the original ship"] = chart.selected == [frigate] and main._world_view._focus.get("unit") == frigate
	await _click_control(keys.message_lamp)
	checks["observer clock opens the message log"] = main.status_boards.showing_comms() and main._world_full
	await _key_in(viewport, KEY_ESCAPE)
	checks["observer remains after closing the log"] = main._world_full and not main.status_boards.visible
	await _click_control(keys.time_menu)
	await _choose_action({"kind": "palette", "id": "speed_1"})
	checks["observer selects a speed without resuming"] = SimClock.paused and SimClock.speed_index == 1
	await _click_control(keys.time_menu)
	await _choose_action({"kind": "palette", "id": "speed_0"})
	checks["observer restores normal speed"] = SimClock.paused and SimClock.speed_index == 0
	await _key_in(viewport, KEY_W)
	checks["route key returns from 3D to an expanded chart"] = _fits(chart) and not main._bottom_strip.visible and chart.interaction_mode == TacticalMap.InteractionMode.MOVE
	await _key_in(viewport, KEY_ESCAPE)
	await _click_control(bar.restore_panes)
	checks["one click restores the custom split"] = absf(chart.size.y - origin + 70.0) <= 1.1 and _fits(main._world_view) and main._world_view.is_processing()
	await _click(divider.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, false, true)
	checks["double-click resets the original split"] = absf(chart.size.y - origin) <= 1.0
	await _key_in(viewport, KEY_G, false, true)
	checks["Shift+G expands the chart"] = _fits(chart) and not divider.visible
	await _key_in(viewport, KEY_ESCAPE)
	checks["Escape preserves the hook and restores the chart"] = chart.chart_view() == view and chart.selected == [frigate] and _fits(divider) and SimClock.paused
	await _measure_chart()
	await _regional_pan()
	await _observer_chart_return()


func _observer_chart_return() -> void:
	var viewport := main.get_viewport()
	var chart := main.map
	var initial := chart.chart_view()
	chart.center_on(frigate.position + Vector2(chart.size.x / chart.ppn, 0))
	var distant := chart.chart_view()
	await _key_in(viewport, KEY_F10)
	await _key_in(viewport, KEY_PERIOD)
	await _key_in(viewport, KEY_COMMA)
	checks["cycling ships in 3D leaves the hidden chart still"] = chart.chart_view() == distant and chart.selected == [frigate]
	await _key_in(viewport, KEY_ESCAPE)
	checks["only the last ship is brought back into view"] = _fits(chart) and chart.world_to_screen(frigate.position).distance_to(chart.unobstructed_chart_rect().get_center()) < 0.1 and chart.ppn == distant.ppn
	await _key_in(viewport, KEY_BRACKETLEFT)
	checks["one previous view returns to the original distant position"] = chart.chart_view() == distant
	await _key_in(viewport, KEY_BRACKETLEFT)
	checks["cycling left no intermediate chart jumps"] = chart.chart_view() == initial


func _turn_observer() -> void:
	var viewport := main.get_viewport()
	var view := main._world_view
	var at := view.get_global_rect().get_center()
	var az := view.rig.orbit_az
	var pitch := view.rig.orbit_pitch
	for cancel in [true, false]:
		var press := InputEventMouseButton.new()
		press.position = at
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		viewport.push_input(press, true)
		var turn := InputEventMouseMotion.new()
		turn.position = at + Vector2(40, 12)
		turn.relative = turn.position - at
		turn.button_mask = MOUSE_BUTTON_MASK_LEFT
		viewport.push_input(turn, true)
		await _frames()
		checks["observer follows a held drag across frames " + str(cancel)] = view._dragging and is_equal_approx(view.rig.orbit_az, az - 14.0)
		if cancel:
			await _key_in(viewport, KEY_ESCAPE)
		var release := InputEventMouseButton.new()
		release.position = at + Vector2(100, 20)
		release.button_index = MOUSE_BUTTON_LEFT
		viewport.push_input(release, true)
		await _frames()
		if cancel:
			checks["Escape restores the camera without leaving the observer"] = main._world_full and not view._dragging and view.rig.orbit_az == az and view.rig.orbit_pitch == pitch
		else:
			checks["observer takes the last piece of motion from release"] = not view._dragging and is_equal_approx(view.rig.orbit_az, az - 35.0) and is_equal_approx(view.rig.orbit_pitch, pitch + 5.0)
			await _shot("observer-turn")
	await _click(at, MOUSE_BUTTON_MIDDLE)
	checks["reset returns to the previous watch and selection"] = main.map.selected == [frigate] and view.rig.orbit_az == az and view.rig.orbit_pitch == pitch


func _inspection_angles() -> void:
	var view := main._world_view
	var angles := view._angles
	var menu := angles.get_popup()
	var previous := menu.get_item_index(ObserverAngles.PREVIOUS)
	var original := [view.rig.orbit_az, view.rig.orbit_pitch, view.rig.zoom]
	checks["full observer has an angle menu"] = _fits(angles) and previous >= 0
	if not checks["full observer has an angle menu"]:
		return
	await _click_control(angles)
	checks["first angle menu has no previous shot"] = menu.visible and menu.is_item_disabled(previous)
	await _shot("observer-angles")
	await _popup_click(menu, 0)
	checks["choose the port view without changing the subject"] = view.rig.orbit_az == 270.0 and main.map.selected == [frigate] and view._focus.get("unit") == frigate
	await _shot("observer-port")
	await _click_control(angles)
	await _popup_click(menu, previous)
	checks["restore the previous angle and zoom"] = [view.rig.orbit_az, view.rig.orbit_pitch, view.rig.zoom] == original and main._world_full


func _regional_pan() -> void:
	var viewport := main.get_viewport()
	var chart := main.map
	var pane := main.regional
	var transform := pane.get_global_transform_with_canvas()
	var view := chart.chart_view()
	var ship := pane.world_to_regional(frigate.position)
	await _move(transform * ship)
	checks["regional hover identifies the dot without changing the hook"] = _fits(pane._caption) and pane._caption.text.contains(chart.track_number_text(frigate)) and chart.selected == [frigate]
	await _shot("regional-hover")
	var at := pane.view_rect().get_center()
	var end := at + Vector2(28, -18)
	var expected := chart.center_nm + pane.regional_to_world(end) - pane.regional_to_world(at)
	var button := InputEventMouseButton.new()
	button.position = transform * at
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	viewport.push_input(button, true)
	var motion := InputEventMouseMotion.new()
	motion.position = transform * (at + Vector2(18, -12))
	motion.relative = motion.position - button.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	viewport.push_input(motion, true)
	await _frames()
	checks["the regional preview shows the new chart centre"] = pane._dragging and _fits(pane._caption) and pane._caption.text == chart._position_text(chart.center_nm)
	await _shot("regional-drag")
	button = InputEventMouseButton.new()
	button.position = transform * end
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = false
	viewport.push_input(button, true)
	await _frames()
	checks["the release finishes the regional pan"] = not pane.drag_pending() and chart.center_nm.distance_to(expected) < 0.01 and chart.selected == [frigate]
	await _key_in(viewport, KEY_BRACKETLEFT)
	await _move(chart.get_global_rect().get_center())
	checks["return to chart in one step and clear the regional preview"] = chart.chart_view() == view and not pane._caption.visible


func _air_watch_trial() -> void:
	main.start_scenario("res://data/scenarios/carrier_qualification.json")
	main._on_briefing_start(true)
	await _frames()
	var m := main.map
	var watch := m.air_watch
	var manager := main.simulation.unit_manager
	var field: Unit
	var america: Unit
	var carrier: Unit
	for u: Unit in m._own_units():
		if u.callsign.begins_with("Bodo"):
			field = u
		if u.callsign.begins_with("USS America"):
			america = u
		if u.callsign.begins_with("Charles de Gaulle"):
			carrier = u
	checks["the two ships and air station are present"] = field != null and america != null and carrier != null
	if not checks["the two ships and air station are present"]:
		return
	var launch := main.simulation.air_mission_manager.quick_order(carrier, AirMission.Kind.CAP, carrier.position + Vector2(8, 18))
	checks["the carrier assigns a patrol"] = launch != null and manager.issue_order(carrier, launch)
	var helicopter: Unit
	for a: Unit in america.embarked:
		if a.spec.can_hover:
			helicopter = a
			break
	checks["a helicopter and a shore aircraft start their deck cycles"] = helicopter != null and manager.issue_order(america, Order.launch_aircraft(helicopter.callsign)) and manager.issue_order(field, Order.launch_aircraft())
	m.select_units([america, carrier])
	var selection := m.selected.duplicate()
	var original := america.waypoints.duplicate()
	await _frames()
	await _shot("flight-queues")
	facts["rows"] = watch.rows.map(func(row: Dictionary) -> String: return row.text)
	checks["three decks and a patrol shown"] = watch.rows.size() >= 4
	checks["watch fits above the controls"] = Rect2(Vector2.ZERO, m.size).encloses(watch.box)
	var target := Vector2.INF
	for row: Dictionary in watch.rows:
		if row.code == "LAUNCH" and row.units.has(field):
			target = row.rect.get_center()
	checks["the field has its own row"] = target.is_finite()
	if not target.is_finite() or helicopter == null:
		return
	var transform := m.get_global_transform_with_canvas()
	var original_view := m.chart_view()
	await _click(transform * watch.title.get_center())
	var operations := main._air_operations
	var schedule := operations.schedule
	var pause := main._flight_pause
	checks["the schedule opens with four queued departures"] = _fits(schedule) and schedule.count() >= 4 and _fits(schedule.table)
	if not _fits(schedule):
		return
	await _shot("flight-schedule")
	var choice := schedule.selected().aircraft
	checks["the first departure has focus"] = schedule.table.has_focus() and _fits(schedule._pause) and not schedule._pause.disabled
	await _key_in(main.get_viewport(), KEY_END)
	checks["End reaches the last slot"] = schedule.table.get_selected() == schedule.table.get_root().get_child(-1)
	await _key_in(main.get_viewport(), KEY_HOME)
	checks["Home returns to the first slot"] = schedule.selected().aircraft == choice
	await _key_in(main.get_viewport(), KEY_DOWN)
	checks["down picks the next deck slot"] = schedule.selected().aircraft != choice
	choice = schedule.selected().aircraft
	await _click_control(schedule._pause)
	checks["arm that flight by mouse"] = pause.aircraft == choice and pause.event == FlightPause.DEPARTURE and not schedule._clear.disabled
	facts["departure_delay"] = choice.state_timer_s
	await _shot("scheduled-pause")
	await _click_control(schedule._find)
	var before := schedule._find.get_global_rect()
	checks["search field has keyboard focus"] = schedule._find.has_focus()
	await _type_in(schedule._find, "Seahawk")
	facts["search"] = [schedule._find.text, schedule._found.size(), schedule.selected().aircraft.callsign if schedule.selected() != null else ""]
	checks["one flight left and the other pause remains"] = schedule._found.size() == 1 and schedule.selected().aircraft == helicopter and pause.aircraft == choice
	checks["search field stays put"] = before == schedule._find.get_global_rect()
	await _key_in(main.get_viewport(), KEY_A, true)
	await _key_in(main.get_viewport(), KEY_BACKSPACE)
	checks["clearing search restores all departures"] = schedule._found.size() == schedule.count()
	await _click_control(operations._switch_schedule)
	checks["back to the same plan"] = not schedule.visible and operations._base == america and _fits(operations._launch)
	await _click_control(operations._switch_schedule)
	checks["back to the same departure"] = _fits(schedule) and schedule.selected().aircraft == choice and pause.aircraft == choice
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["pause remains set when the dialog closes"] = not operations.visible and pause.aircraft == choice and m.selected == selection
	await _shot("flight-watch-set")
	var queue_flight: Unit = watch.row_at(target).get("flight")
	await _click(transform * target, MOUSE_BUTTON_LEFT, true)
	checks["shift-click opens the named departure and keeps the ships"] = queue_flight != null and _fits(schedule) and schedule.selected() != null and schedule.selected().aircraft == queue_flight and m.selected == selection
	checks["looking at another departure keeps the watch"] = pause.aircraft == choice and m.chart_view() == original_view
	if operations.visible:
		await _key_in(main.get_viewport(), KEY_ESCAPE)
	await _click(transform * target, MOUSE_BUTTON_RIGHT)
	checks["right-click centres the air station and keeps the ships"] = m.selected == selection and m.center_nm.is_equal_approx(field.position) and america.waypoints == original
	m.revisit_chart_view()
	await _frames()
	checks["one history step goes back"] = m.chart_view() == original_view
	var fold := transform * watch.fold_button.get_center()
	await _click(fold)
	checks["collapse with no change of course"] = watch.folded and watch.rows.is_empty() and m.selected == selection and america.waypoints == original
	await _shot("flight-folded")
	checks["the fold button stays under the cursor"] = fold == transform * watch.fold_button.get_center()
	await _click(fold)
	checks["open the same board"] = not watch.folded and watch.rows.size() >= 4
	await _click(transform * target)
	checks["click selects the launching base"] = m.selected == [field]
	m.select_units([america])
	m.revisit_chart_view()
	SimClock.advance(ceilf(helicopter.state_timer_s) + 2.0)
	checks["the watched aircraft has departed"] = choice.in_flight() and not pause.armed()
	# Return to the same flight after launch, then watch a different one
	# through the actual recovery request and the service cycle.
	await _key_in(main.get_viewport(), KEY_F3)
	await _click_control(operations._switch_schedule)
	checks["schedule keeps the flight through departure"] = _fits(schedule) and schedule.selected() != null and schedule.selected().aircraft == choice
	if not _fits(schedule) or schedule.selected() == null:
		return
	await _type_in(schedule._find, "Seahawk")
	checks["search finds the helicopter underway"] = schedule.selected() != null and schedule.selected().aircraft == helicopter
	if not checks["search finds the helicopter underway"]:
		return
	var flying := schedule.table.get_selected()
	checks["airborne fuel without a due time"] = flying.get_text(3) == "AIRBORNE" and flying.get_text(4).begins_with("Fuel ") and flying.get_text(5) == "—"
	checks["watch the return with the keyboard or mouse"] = _fits(schedule._pause) and schedule._pause.text == "PAUSE ON RTB CALL" and not schedule._pause.disabled
	checks["selected flight shows its fuel check"] = _fits(schedule._detail) and schedule._detail.text.contains("bingo")
	await _click_control(schedule._pause)
	await _click_control(schedule._find)
	await _key_in(main.get_viewport(), KEY_A, true)
	await _key_in(main.get_viewport(), KEY_BACKSPACE)
	await _key_in(main.get_viewport(), KEY_ENTER)
	checks["return watch stays selected when the search clears"] = schedule._find.text == "" and schedule.selected().aircraft == helicopter and pause.aircraft == helicopter and pause.event == FlightPause.RETURNING
	await _shot("flight-airborne")
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	await _frames()
	checks["the one watched flight stays on the chart"] = not operations.visible and not watch.rows.is_empty() and watch.rows[0].code == "AIRBORNE" and watch.rows[0].units == [helicopter] and m.selected == [america]
	await _shot("flight-rtb-watch")
	await _key_in(main.get_viewport(), KEY_F3, false, true)
	await _type_in(schedule._find, "Seahawk")
	checks["can follow the chosen aircraft"] = _fits(schedule._follow) and not schedule._follow.disabled and schedule.selected().aircraft == helicopter
	if not checks["can follow the chosen aircraft"]:
		return
	await _click_control(schedule._follow)
	var view := main._world_view
	checks["follow keeps the ship selected and the watch armed"] = view._followed_aircraft == helicopter and m.selected == [america] and pause.aircraft == helicopter and not operations.visible
	var saved := view.capture_camera_view()
	view.set_orbit(53.0, 19.0, 0.66)
	await _click_control(view._full_button)
	await _frames()
	checks["the follow lens holds the helicopter at liftoff"] = main._world_full and view._scene.camera.fov < WorldCamera.FOV_DEG and view._focus.get("unit") == helicopter
	await _shot("flight-liftoff")
	await _click_control(view._full_button)
	checks["return to the same chart while following"] = not main._world_full and view._followed_aircraft == helicopter
	view.restore_camera_view(saved)
	checks["recall the airborne helicopter"] = helicopter.airborne() and manager.issue_order(helicopter, Order.return_to_base())
	checks["returning clears the watch on the same clock tick"] = SimClock.paused and not pause.armed()
	await _shot("flight-inbound")
	var on_final := false
	for second in 360:
		if helicopter.flight_state == Unit.FlightState.RECOVERING:
			on_final = true
		if helicopter.flight_state == Unit.FlightState.TURNAROUND:
			break
		SimClock.advance(1.0)
	checks["the flight recovers into turnaround"] = on_final and helicopter.flight_state == Unit.FlightState.TURNAROUND
	await _frames()
	checks["landing returns the observer to the selected ship"] = view._followed_aircraft == null and view._focus.get("unit") == america and m.selected == [america] and is_equal_approx(view._scene.camera.fov, WorldCamera.FOV_DEG)
	await _shot("flight-turnaround")
	checks["the servicing aircraft selects USS America"] = watch.rows.any(func(row: Dictionary) -> bool: return row.code == "SERVICE" and row.units == [america])
	await _click(transform * watch.title.get_center())
	checks["the title opens F3"] = main._air_operations.visible
	checks["F3 shows the servicing helicopter"] = _fits(schedule) and schedule.selected().aircraft == helicopter
	await _click_control(schedule._pause)
	checks["set a readiness pause"] = pause.aircraft == helicopter and pause.event == FlightPause.READY and not schedule._clear.disabled
	await _click_control(schedule._clear)
	checks["cancel the pause"] = not pause.armed() and schedule._clear.disabled and not schedule._pause.disabled
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["return to the same paused chart"] = not main._air_operations.visible and m.selected == [america] and SimClock.paused
	await _flight_shortcuts(choice, america)


func _flight_shortcuts(flight: Unit, ship: Unit) -> void:
	var m := main.map
	var schedule := main._air_operations.schedule
	var pause := main._flight_pause
	var viewport := main.get_viewport()
	m.select_units([flight])
	await _key_in(viewport, KEY_F3, false, true)
	checks["Shift+F3 goes to the hooked flight"] = _fits(schedule) and schedule.selected() != null and schedule.selected().aircraft == flight
	if not _fits(schedule):
		return
	await _key_in(viewport, KEY_F3, false, true)
	checks["Shift+F3 switches to launch planning within F3"] = not schedule.visible and main._air_operations.visible
	await _key_in(viewport, KEY_ESCAPE)
	m.select_units([ship, flight])
	m.center_on(flight.position)
	m.ppn = maxf(m.ppn, 40.0)
	await _frames()
	var pos := m.world_to_screen(flight.position)
	checks["the airborne symbol is under the cursor"] = m.context_at(pos).get("unit") == flight
	if not checks["the airborne symbol is under the cursor"]:
		return
	await _chart_click(flight.position, MOUSE_BUTTON_RIGHT)
	await _shot("flight-commands")
	await _choose_action({"kind": "flight_pause", "flight": flight})
	checks["watch only the named member from the chart menu"] = pause.aircraft == flight and pause.event == FlightPause.RETURNING and m.selected == [ship, flight]
	await _chart_click(flight.position, MOUSE_BUTTON_RIGHT)
	await _choose_action({"kind": "show_flight", "flight": flight})
	checks["open the named flight without splitting the team"] = _fits(schedule) and schedule.selected().aircraft == flight and m.selected == [ship, flight]
	if main._air_operations.visible:
		await _key_in(viewport, KEY_ESCAPE)
	await _chart_click(flight.position, MOUSE_BUTTON_RIGHT)
	await _choose_action({"kind": "flight_pause", "flight": flight})
	checks["clear only this flight watch from the menu"] = not pause.armed() and SimClock.paused and m.selected == [ship, flight]


## A real launch and a return order leave one member of the group
## unavailable. Check the strip, plot preview and the right-click itself.
func _mixed_course() -> void:
	var m := main.map
	var manager := main.simulation.unit_manager
	var bar := main.command_bar
	checks["launch a Seahawk"] = manager.issue_order(host, Order.launch_aircraft())
	# Use this deck's actual timetable, including weather and light.
	facts["launch_seconds"] = helo.state_timer_s
	SimClock.advance(ceilf(helo.state_timer_s) + 1.0)
	checks["the flight can accept a course"] = helo.airborne() and manager.issue_order(helo, Order.move(Vector2(8, 6)))
	SimClock.advance(54.0)
	checks["recall the flight"] = manager.issue_order(helo, Order.return_to_base()) and helo.returning
	await _frames()
	var group := [host, frigate, helo]
	m.select_units(group)
	var target := Vector2(10, 8)
	var point := m.get_global_transform_with_canvas() * m.world_to_screen(target)
	checks["target is open water"] = m.get_global_rect().has_point(point) and m.context_at(m.world_to_screen(target)).kind == "water"
	await _move(point)
	bar.refresh()
	await _frames()
	facts["course_hint"] = bar._hint.text
	checks["the compact strip still gives the fraction"] = bar._hint.text.contains("2/3") or bar._hint.text.contains("2 of 3")
	checks["the complete hint gives the reason"] = bar._hint.tooltip_text.contains("1 returning")
	var width := bar._hint.get_theme_font("font").get_string_size(bar._hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bar._hint.get_theme_font_size("font_size")).x
	checks["the summary fits the strip"] = width + bar._hint.get_theme_stylebox("normal").get_minimum_size().x <= bar._hint.size.x
	await _shot("group-order")
	await _key_in(main.get_viewport(), KEY_W)
	await _move(point)
	await _shot("group-route")
	facts["course_card"] = Array(m._preview_lines)
	var card := " ".join(m._preview_lines)
	checks["the chart names the eligible pair and the flight returning"] = card.contains("2 of 3") and card.contains("1 returning")
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	var time := SimClock.sim_time
	await _chart_click(target, MOUSE_BUTTON_RIGHT)
	checks["the two ships get the destination"] = not host.waypoints.is_empty() and not frigate.waypoints.is_empty() and host.waypoints[-1].distance_to(target) < 0.1 and frigate.waypoints[-1].distance_to(target) < 0.1
	checks["the aircraft is still returning"] = helo.returning
	checks["the hook and watch are unchanged"] = m.selected == group and SimClock.paused and SimClock.sim_time == time
	checks["the receipt gives both results"] = main.radio.latest_text.contains("2 orders accepted / 1 refused") and main.radio.latest_text.contains(helo.callsign)
	await _shot("group-receipt")
	var leg := Vector2(15, 8)
	await _chart_click(leg, MOUSE_BUTTON_RIGHT, true)
	checks["Shift adds a second waypoint to the same pair"] = host.waypoints.size() == 2 and frigate.waypoints.size() == 2 and host.waypoints[-1].distance_to(leg) < 0.1 and helo.returning


func _measure_chart() -> void:
	var chart := main.map
	var start := chart.screen_to_world(chart.size * Vector2(0.34, 0.73))
	var end := chart.screen_to_world(chart.size * Vector2(0.73, 0.31))
	var group := chart.selected.duplicate()
	var bar := main.command_bar
	await _click_control(bar.buttons.chart_menu)
	await _choose_action({"kind": "palette", "id": "chart_ruler"})
	checks["open the chart ruler with the mouse"] = chart.interaction_mode == TacticalMap.InteractionMode.RULER
	await _chart_click(start)
	checks["choose first ruler point"] = chart.ruler.waiting_for_end()
	await _chart_click(end)
	checks["the two points are on the chart"] = chart.ruler.start_nm.is_equal_approx(start) and chart.ruler.end_nm.is_equal_approx(end)
	await _shot("ruler")
	checks["ruler reading on the command strip"] = bar._hint.text.contains(ChartRuler.reading(start, end))
	var well := bar._hint.get_theme_stylebox("normal").get_minimum_size().x
	var font := bar._hint.get_theme_font("font")
	var width := font.get_string_size(bar._hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bar._hint.get_theme_font_size("font_size")).x
	checks["ruler reading and Escape fit together"] = width + well <= bar._hint.size.x and bar._hint.text.ends_with("[Esc]")
	var bend := chart.screen_to_world(chart.size * Vector2(0.76, 0.60))
	var last := chart.screen_to_world(chart.size * Vector2(0.49, 0.81))
	await _chart_click(bend, MOUSE_BUTTON_LEFT, true)
	await _chart_click(last, MOUSE_BUTTON_LEFT, true)
	var distance := start.distance_to(end) + end.distance_to(bend) + bend.distance_to(last)
	checks["three ruler legs retain the hook and report the unrounded sum"] = chart.ruler.leg_count() == 3 and is_equal_approx(chart.ruler.total_nm(), distance) and chart.selected == group
	checks["the ruler strip names the last leg and the total"] = bar._hint.tooltip_text.contains(ChartRuler.reading(bend, last)) and bar._hint.text.contains("Total")
	width = font.get_string_size(bar._hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, bar._hint.get_theme_font_size("font_size")).x
	checks["the total fits at the selected scale"] = width + well <= bar._hint.size.x and bar._hint.text.ends_with("[Esc]")
	await _shot("ruler-legs")
	await _key_in(main.get_viewport(), KEY_BACKSPACE)
	checks["remove just the last ruler leg"] = chart.ruler.leg_count() == 2 and chart.ruler.end_nm.is_equal_approx(bend)
	await _key_in(main.get_viewport(), KEY_BACKSPACE)
	checks["return to the original reading"] = chart.ruler.leg_count() == 1 and bar._hint.text.contains(ChartRuler.reading(start, end))
	await _chart_click(end, MOUSE_BUTTON_RIGHT)
	checks["put away the ruler without changing course or selection"] = chart.interaction_mode == TacticalMap.InteractionMode.SELECT and group == chart.selected and SimClock.paused
	await _key_in(main.get_viewport(), KEY_B, false, true)
	checks["keyboard ruler"] = chart.interaction_mode == TacticalMap.InteractionMode.RULER
	await _key_in(main.get_viewport(), KEY_ESCAPE)
	checks["close the ruler with Escape"] = chart.interaction_mode == TacticalMap.InteractionMode.SELECT and group == chart.selected


func _selection_groups() -> void:
	var original := main.map.chart_view()
	var bar := main.command_bar
	var groups: Button = bar.buttons["groups_menu"]
	await _chart_click(host.position, MOUSE_BUTTON_LEFT, true)
	checks["pick the frigate first and add the second ship"] = main.map.selected == [frigate, host]
	await _click_control(groups)
	await _choose_action({"kind": "store_group", "number": 2})
	await _frames()
	checks["Groups saves the two selected ships in lead order"] = main._control_groups.get(2, []) == [frigate.id, host.id]
	var quick := bar.groups.keys[1]
	checks["the saved group lights its key"] = _fits(quick) and quick.button_pressed
	await _chart_click(host.position)
	checks["a partial selection releases the group key"] = main.map.selected == [host] and not quick.button_pressed
	if quick.is_visible_in_tree():
		await _click_control(quick)
	checks["click the group key to return to both ships"] = main.map.selected == [frigate, host] and quick.button_pressed
	checks["group recall frames the selection"] = main.map.ppn > float(original.ppn)
	await _shot("group-recall")
	await _chart_click(host.position)
	await _click_control(groups)
	await _shot("group-menu")
	await _choose_action({"kind": "recall_group", "number": 2})
	checks["the menu recalls the same group without opening orders"] = main.map.selected == [frigate, host] and not main.map.menu_open
	main._run_cds_action({"kind": "clear_group", "number": 2})
	await _frames()
	checks["clear the slot without changing the selected ships"] = not quick.is_visible_in_tree() and main.map.selected == [frigate, host]
	await _key_in(main.get_viewport(), KEY_BRACKETLEFT)
	checks["one previous-view key returns to the wider chart"] = main.map.chart_view() == original
	await _chart_click(frigate.position)


func _chart_and_clock() -> void:
	for id: String in main.command_bar.buttons:
		checks["command control fits: " + id] = main.command_bar.get_global_rect().encloses(main.command_bar.buttons[id].get_global_rect())
	checks["all command panes fit"] = _fits(main.map) and _fits(main.regional) and _fits(main._world_view) and _fits(main.data_display)
	await _click_control(main.command_bar.buttons["orders_menu"])
	checks["orders menu starts with route and patrol tasks"] = main._cds_menus._root.get_item_text(0).begins_with("Plot route") and main._cds_menus._root.get_item_text(1).begins_with("Assign patrol")
	await _shot("platform-orders")
	await _choose_action({"kind": "palette", "id": "plot_move"})
	checks["Orders route action arms plotting"] = main.map.interaction_mode == TacticalMap.InteractionMode.MOVE
	main.map.cancel_interaction_mode()
	await _click_control(main.command_bar.buttons["chart_menu"])
	await _choose_action({"kind": "symbols", "mode": TacticalMap.SymbolMode.NTDS})
	checks["chart menu selects tactical symbols"] = main.map.symbol_mode == TacticalMap.SymbolMode.NTDS
	await _click_control(main.command_bar.buttons["chart_menu"])
	await _choose_action({"kind": "symbols", "mode": TacticalMap.SymbolMode.MEDIUM})
	checks["chart menu selects graphic symbols"] = main.map.symbol_mode == TacticalMap.SymbolMode.MEDIUM
	var tags: bool = main.map.show_tags
	await _click_control(main.command_bar.buttons["chart_menu"])
	await _choose_action({"kind": "layer", "name": "tags"})
	checks["chart menu toggles labels"] = main.map.show_tags != tags
	if not main.map.show_tags:
		await _click_control(main.command_bar.buttons["chart_menu"])
		await _choose_action({"kind": "layer", "name": "tags"})
	var paused_time := SimClock.sim_time
	await _click_control(main.command_bar.buttons["time_menu"])
	await _choose_action({"kind": "palette", "id": "speed_3"})
	checks["time menu changes speed without resuming"] = SimClock.paused and SimClock.speed_index == 3 and SimClock.sim_time == paused_time
	await _click_control(main.command_bar.buttons["time_menu"])
	await _choose_action({"kind": "palette", "id": "speed_0"})
	checks["time menu returns to real time while paused"] = SimClock.paused and SimClock.speed_index == 0


func _camera_controls() -> void:
	var view := main._world_view
	for mode in WorldCamera.MODE_NAMES.size():
		await _click_control(view._camera_select)
		await _popup_click(view._camera_select.get_popup(), mode)
		checks["mouse selects camera mode %d" % mode] = view.camera_mode() == mode
	await _click_control(view._camera_select)
	await _popup_click(view._camera_select.get_popup(), WorldCamera.TETHER)
	await _click_control(view._swap_button)
	checks["camera swap control enlarges live view"] = main._views_swapped and view.get_parent() == main._upper
	await _shot("ship-weather")
	await _click_control(view._full_button)
	checks["camera full control fills window"] = main._world_full and not main.map.visible and not main.command_bar.visible
	checks["fullscreen return control remains visible"] = _fits(view._full_button)
	await _shot("ship-fullscreen")
	await _click_control(view._full_button)
	checks["camera return control restores panes"] = not main._world_full and main.map.visible and main.command_bar.visible
	await _click_control(view._swap_button)
	checks["camera swap returns chart to top"] = not main._views_swapped and main.map.get_parent() == main._upper
	checks["scenario clouds and rain reach live renderer"] = view._scene.cloud_cover > 0.0 and view._scene.rain_intensity > 0.0 and view._rain.visible
	var weather_time: float = view._scene.weather_time
	await _frames()
	checks["weather animation preserves pause"] = view._scene.weather_time == weather_time


## With nothing hooked, the cursor over a contact fills the data display with its readout, and
## moving off the chart restores the mission page.
func _hover_readout(track: Track) -> void:
	main.map.clear_selection()
	await _frames()
	checks["nothing hooked before the hover"] = main.map.selected.is_empty() and main.map.inspection_track() == null
	await _move(main.map.get_global_transform_with_canvas() * main.map.world_to_screen(track.position))
	var rows := _rows_text(main.data_display.build_rows())
	# _rows_text joins spans with a space, so a label and its value read "TRACK #:  1001".
	checks["hovering a contact with nothing hooked reads it out"] = main.map.hovered_track() == track and rows.contains("TRACK #:  %s" % DataDisplay.track_number_for_track(track))
	checks["hover readout names the reporting platform and set"] = rows.contains("SOURCE:  %s" % DataDisplay.source_readout(track)) and track.source_platform != "" and track.source_sensor != ""
	checks["hover readout carries the damage estimate"] = rows.contains("%DAMAGE:  ")
	facts["hover"] = {"track": track.id, "rows": rows}
	await _shot("hover-readout")
	await _move(main.data_display.get_global_rect().get_center())
	checks["moving off the contact restores the mission page"] = main.map.hovered_track() == null and _rows_text(main.data_display.build_rows()).contains("CONTACTS:")


func _move(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	main.get_viewport().push_input(motion, true)
	await _frames()


func _track_file_location(track: Track) -> void:
	var chart := main.map
	var panel := main.contact_panel
	var rows := panel._list
	var original_center := chart.center_nm
	var original_zoom := chart.ppn
	chart.select_units([frigate])
	for action in ["button", "Enter", "double-click"]:
		chart.select_track(null)
		chart.center_on(frigate.position)
		main.status_boards.open_board(StatusBoards.BOARD_TRACKS)
		panel.refresh()
		await _frames()
		var index := panel.visible_tracks().find(track)
		if index < 0:
			checks["Track File contains reported contact"] = false
			break
		var point := rows.get_item_rect(index).get_center()
		var scroll := rows.get_v_scroll_bar()
		scroll.value = point.y - rows.size.y * 0.5
		point = rows.get_global_transform_with_canvas() * (point - Vector2(0, scroll.value))
		await _click(point)
		checks["Single-click inspects the held contact in the Track File"] = main.status_boards.visible and chart.inspection_track() == track and chart.selected == [frigate]
		match action:
			"button":
				await _shot("track-file-selection")
				await _click_control(panel._focus_btn)
				await _shot("track-file-chart")
			"Enter":
				var key := InputEventKey.new()
				key.keycode = KEY_ENTER
				key.pressed = true
				main.get_viewport().push_input(key, true)
				key.pressed = false
				main.get_viewport().push_input(key, true)
				await _frames()
			"double-click":
				await _click(point, MOUSE_BUTTON_LEFT, false, true)
		checks["Track File %s reveals the contact on the chart" % action] = not main.status_boards.visible and chart.world_to_screen(track.position).distance_to(chart.unobstructed_chart_rect().get_center()) < 1.0 and chart.has_focus()
		checks["Track File %s keeps the command selection and scale" % action] = chart.selected == [frigate] and chart.inspection_track() == track and chart.ppn == original_zoom
		main.status_boards.close_boards()
	await _restore_inspected_subject(track)
	chart.center_nm = original_center


func _restore_inspected_subject(track: Track) -> void:
	var chart := main.map
	var orders: Array[Order] = []
	var observe := func(_unit: Unit, order: Order) -> void: orders.append(order)
	main.simulation.unit_manager.order_issued.connect(observe)
	for inspect_contact: bool in [true, false]:
		chart.select_track(track)
		if not inspect_contact:
			chart.select_units([frigate]) # The contact remains hooked while the readout shows the ship.
		var subject := track.position if inspect_contact else SubmarineComms.reported_position(frigate)
		chart.center_on(subject + Vector2(24, -16))
		chart.set_follow_selection(true)
		var saved: Dictionary = bytes_to_var(var_to_bytes(main._capture_presentation()))
		chart.clear_selection()
		main._restore_presentation(saved)
		await _frames()
		var name := "contact" if inspect_contact else "own ship"
		var expected_hook: Track = track if inspect_contact else null
		var number := DataDisplay.track_number_for_track(track) if inspect_contact else chart.track_number_text(frigate)
		var readout := DataDisplay.rows_text(main.data_display.build_rows()).split("\n")
		checks["Restoring the %s readout keeps both the command and contact" % name] = (
			chart.selected == [frigate] and chart.selected_track == track
			and chart.inspection_track() == expected_hook and readout.has("TRACK #: " + number))
		checks["Restored follow centers the inspected %s" % name] = chart.follow_selection and chart.world_to_screen(subject).distance_to(chart.unobstructed_chart_rect().get_center()) < 1.0
	main.simulation.unit_manager.order_issued.disconnect(observe)
	checks["Restoring either inspected subject issues no order"] = orders.is_empty()
	chart.set_follow_selection(false)


func _contact_and_investigation(track: Track) -> void:
	main.map.select_units([frigate])
	main.map.select_track(track)
	main.map.center_on_selection()
	await _chart_click(frigate.position)
	await _chart_click(track.position)
	checks["contact click retains commanded shooter"] = main.map.selected == [frigate] and main.map.inspection_track() == track
	var rows := _rows_text(main.data_display.build_rows())
	checks["contact data shows held report and command platform"] = rows.to_upper().contains(track.description().to_upper()) and rows.contains(frigate.callsign)
	checks["contact click moves camera to held track"] = main._world_view._focus.get("track") == track
	await _shot("inspected-contact")
	var rounds_before := _rounds(frigate)
	var leader := frigate.formation_leader
	var offset := frigate.formation_offset
	var paused_time := SimClock.sim_time
	checks["cursor over an unknown offers to investigate"] = main.map.hover_cursor_shape(main.map.world_to_screen(track.position)) == Control.CURSOR_HELP
	await _chart_click(track.position, MOUSE_BUTTON_RIGHT)
	checks["bare right-click on an unknown investigates it at once"] = frigate.investigation_track == track and (main._cds_menus._root == null or not main._cds_menus._root.visible)
	checks["the direct investigation keeps the watch paused"] = SimClock.paused and SimClock.sim_time == paused_time
	await _chart_click(track.position, MOUSE_BUTTON_RIGHT, true)
	var menu := main._cds_menus._root
	checks["shift-right-click opens the contact menu"] = menu != null and menu.visible
	checks["unknown leads with investigation and explains the blocked attack"] = menu != null and menu.visible and menu.item_count > 2 and menu.get_item_text(1) == "Identify contact" and not menu.is_item_disabled(1) and menu.is_item_disabled(2) and menu.get_item_text(2).begins_with("Attack track") and not menu.get_item_tooltip(2).is_empty()
	checks["opening contact menu spends no rounds"] = _rounds(frigate) == rounds_before
	await _shot("unknown-orders")
	await _choose_action({"kind": "investigate"})
	checks["investigate click tasks the retained shooter while paused"] = frigate.investigation_track == track and SimClock.paused and SimClock.sim_time == paused_time
	var initial_plot := track.position
	var plot_moved := false
	var route_followed := false
	for tick in 1200:
		var held := track.position
		SimClock.advance(SimClock.TICK_DT)
		if frigate.investigation_track != null:
			plot_moved = plot_moved or track.position.distance_to(initial_plot) > 0.01
			# Unit motion consumes the held report before sensors update it for the next tick.
			route_followed = route_followed or (plot_moved and not frigate.waypoints.is_empty() and frigate.waypoints[0].distance_to(held) < 0.001)
		else:
			break
		if tick % 120 == 0: await _frames()
	checks["investigate route follows changing held report"] = plot_moved and route_followed
	checks["investigation ends on real classification"] = frigate.investigation_track == null and track.classification >= Track.Classification.CLASS_KNOWN
	checks["investigation spends no offensive rounds"] = _rounds(frigate) == rounds_before
	facts["investigation"] = {"track": track.id, "time_s": SimClock.sim_time, "result": frigate.investigation_result}
	await _shot("investigation-result")
	if leader != null:
		main.simulation.unit_manager.issue_order(frigate, Order.form_up(leader, offset))
	await _chart_click(frigate.position)
	checks["own click restores data and camera without losing target"] = main.map.inspection_track() == null and main.map.selected == [frigate] and main.map.selected_track == track and main._world_view._focus.get("unit") == frigate


func _aircraft_weather() -> void:
	for second in 180:
		if helo.airborne(): break
		SimClock.advance(1.0)
	checks["normal deck cycle launches aircraft"] = helo.airborne()
	if not helo.airborne(): return
	main.map.select_units([helo])
	await _frames()
	await _click_control(main._world_view._swap_button)
	var scene := main._world_view._scene
	var host_world := WorldPresentation.to_world(host.position, scene.origin_nm, 0.0)
	var camera_offset := scene.camera.position - host_world
	checks["launch camera retains the aircraft subject"] = main.map.selected == [helo] and main._world_view._focus.get("unit") == helo
	checks["launch camera stays outside the own host hull"] = Vector2(camera_offset.x, camera_offset.z).length() > host.spec.length_m * 0.5
	facts["launch_camera"] = {"time_s": SimClock.sim_time, "aircraft_altitude_m": helo.altitude_m, "horizontal_host_clearance_m": Vector2(camera_offset.x, camera_offset.z).length(), "host_length_m": host.spec.length_m}
	await _shot("aircraft-launch")
	await _click_control(main._world_view._swap_button)
	main.simulation.unit_manager.issue_order(helo, Order.move(Vector2(7, 2)))
	# Being airborne starts the climb; wait for ordinary flight to clear the host hull before
	# judging the aircraft camera. This also catches a launch that never becomes usable flight.
	for second in 180:
		if helo.altitude_m >= 500.0 and helo.position.distance_to(host.position) >= 1.0: break
		SimClock.advance(1.0)
		if second % 15 == 0: await _frames()
	checks["aircraft clears host through normal climb and transit"] = helo.airborne() and helo.altitude_m >= 500.0 and helo.position.distance_to(host.position) >= 1.0
	facts["aircraft"] = {"time_s": SimClock.sim_time, "altitude_m": helo.altitude_m, "host_distance_nm": helo.position.distance_to(host.position), "speed_kn": helo.speed_kn}
	main.map.select_units([helo])
	await _frames()
	await _click_control(main._world_view._swap_button)
	checks["cruise camera keeps the same aircraft subject"] = main.map.selected == [helo] and main._world_view._focus.get("unit") == helo
	await _shot("aircraft-weather")
	await _click_control(main._world_view._swap_button)


func _aircraft_and_engagement() -> void:
	await _aircraft_weather()
	main.map.select_units([frigate])
	var target: Track
	var direct := {}
	for second in 600:
		for track: Track in main.simulation.track_manager.tracks_for(frigate):
			if track.identity != "HOSTILE": continue
			var choice := CdsMenus.quick_engage_item([frigate], track, main.simulation.weapon_manager)
			if not choice.get("disabled", true):
				target = track
				direct = choice
				break
		if target != null: break
		SimClock.advance(1.0)
		if second % 60 == 0: await _frames()
	checks["real hostile enters a ready weapon envelope"] = target != null
	if target == null: return
	main.map.select_track(target)
	main.map.center_on_selection()
	await _frames()
	var order: Order = direct["action"]["pairs"][0][1]
	var before := frigate.magazine_count(order.weapon_id)
	var paused_time := SimClock.sim_time
	var leader := frigate.formation_leader
	var offset := frigate.formation_offset
	checks["cursor over a hostile offers to attack"] = main.map.hover_cursor_shape(main.map.world_to_screen(target.position)) == Control.CURSOR_CROSS
	await _chart_click(target.position, MOUSE_BUTTON_RIGHT)
	checks["bare right-click on a hostile orders a standing attack"] = frigate.attack_track == target and (main._cds_menus._root == null or not main._cds_menus._root.visible)
	checks["the attack order spends nothing while paused"] = frigate.magazine_count(order.weapon_id) == before and SimClock.paused and SimClock.sim_time == paused_time
	checks["the orders line narrates the attack"] = DataDisplay.orders_text(frigate, main.simulation.weapon_manager).begins_with("Intercept track") or DataDisplay.orders_text(frigate, main.simulation.weapon_manager).begins_with("Engage track")
	checks["the attack order is acknowledged on the radio"] = main.radio.journal.back().contains("Attacking track")
	facts["attack"] = {"track": target.id, "orders": DataDisplay.orders_text(frigate, main.simulation.weapon_manager), "time_s": SimClock.sim_time}
	await _shot("standing-attack")
	if leader != null:
		main.simulation.unit_manager.issue_order(frigate, Order.form_up(leader, offset))
	else:
		main.simulation.unit_manager.issue_order(frigate, Order.stop())
	checks["navigation replaces the attack"] = frigate.attack_track == null
	await _chart_click(target.position, MOUSE_BUTTON_RIGHT, true)
	await _shot("ready-engagement")
	await _choose_action({"kind": "unit_orders"})
	checks["direct engage commits exactly the displayed finite salvo"] = before - frigate.magazine_count(order.weapon_id) == order.salvo and order.salvo > 0
	checks["direct engage preserves pause and shooter"] = SimClock.paused and SimClock.sim_time == paused_time and main.map.selected == [frigate]
	facts["engagement"] = {"track": target.id, "weapon": order.weapon_id, "salvo": order.salvo, "before": before, "after": frigate.magazine_count(order.weapon_id), "time_s": SimClock.sim_time}
	main.map.select_units([frigate])
	await _click_control(main._world_view._camera_select)
	await _popup_click(main._world_view._camera_select.get_popup(), WorldCamera.ACTION)
	await _click_control(main._world_view._swap_button)
	await _shot("action")


func _receipt_check() -> void:
	# Exercise both ordinary shell order routes with a stale requested quantity larger than
	# the real magazine. Use only actual sensor tracks and the weapons already aboard.
	facts["receipts"] = []
	for shooter: Unit in [frigate, host]:
		var target: Track
		var chosen: WeaponSpec
		for second in 600:
			for track: Track in main.simulation.track_manager.tracks_for(shooter):
				if track.identity != "HOSTILE" or track.classification < Track.Classification.CLASS_KNOWN: continue
				var option := CdsMenus.quick_engage_item([shooter], track, main.simulation.weapon_manager)
				if not option.get("disabled", true):
					target = track
					chosen = shooter.get_weapon(option["action"]["pairs"][0][1].weapon_id)
					break
			if target != null: break
			SimClock.advance(1.0)
			if second % 60 == 0: await _frames()
		var route := "unit orders" if shooter == frigate else "selection orders"
		checks[route + " receipt has a real ready target"] = target != null and chosen != null
		if target == null or chosen == null: continue
		main.map.select_units([shooter])
		if shooter == frigate:
			main.map.select_track(target)
			main.map.center_on_selection()
			await _frames()
			await _chart_click(target.position)
			await _shot("inspected-hostile")
			await _chart_click(target.position, MOUSE_BUTTON_RIGHT, true)
			await _shot("ready-engagement")
			var window_id := main._cds_menus._root.get_window_id()
			for pressed: bool in [true, false]:
				var key := InputEventKey.new()
				key.window_id = window_id
				key.keycode = KEY_ESCAPE
				key.pressed = pressed
				Input.parse_input_event(key)
				await tree.process_frame
			await _frames()
		var before := shooter.magazine_count(chosen.id)
		var requested := before + 5
		var time_before := SimClock.sim_time
		var order := Order.engage(target, chosen.id, requested)
		if shooter == frigate:
			main._apply_unit_orders([[shooter, order]])
		else:
			main._apply_order_to_selection(order)
		var committed := before - shooter.magazine_count(chosen.id)
		var receipt: String = main.radio.journal.back()
		checks[route + " caps an oversized salvo at remaining inventory"] = committed == before and committed > 0 and requested > committed
		checks[route + " receipt reports actual committed rounds"] = receipt.contains("%d × %s" % [committed, chosen.compact_name()]) and not receipt.contains("%d × %s" % [requested, chosen.compact_name()])
		checks[route + " receipt preserves the paused watch"] = SimClock.paused and SimClock.sim_time == time_before
		facts["receipts"].append({"route": route, "shooter": shooter.callsign, "weapon": chosen.id, "requested": requested, "committed": committed, "receipt": receipt})


func _rounds(unit: Unit) -> int:
	var count := 0
	for weapon: WeaponSpec in unit.weapons:
		if weapon.type == "asm": count += unit.magazine_count(weapon.id)
	return count


func _rows_text(rows: Array) -> String:
	var text := ""
	for row: Array in rows:
		for fragment: Array in row: text += str(fragment[0]) + " "
	return text


func _choose_action(wanted: Dictionary) -> void:
	var menu := main._cds_menus._root
	if menu == null:
		checks["menu available for " + str(wanted)] = false
		return
	var table: Dictionary = main._cds_menus._actions.get(menu.get_instance_id(), {})
	for id: int in table:
		var action: Dictionary = table[id]
		var matches := true
		for key: String in wanted:
			if action.get(key) != wanted[key]: matches = false
		if matches:
			await _popup_click(menu, menu.get_item_index(id))
			return
	checks["action available: " + str(wanted)] = false
	main._cds_menus.close()
	await _frames()


func _popup_click(menu: PopupMenu, index: int) -> void:
	# Embedded popup hit testing reads the actual pointer. Warp and wait for its OS motion;
	# selection still happens through a normal mouse press/release routed to the window.
	await tree.create_timer(0.2).timeout
	var point := Vector2(-1, -1)
	# Start near the requested row. Separators and UI scaling can shift it, so still verify the actual hover.
	var estimated_y := (float(index) + 0.5) * menu.size.y / menu.item_count
	var samples := range(6, menu.size.y, 5)
	samples.sort_custom(func(a: int, b: int) -> bool: return absf(a - estimated_y) < absf(b - estimated_y))
	for y: int in samples:
		var candidate := Vector2(menu.size.x * 0.5, y)
		var from := DisplayServer.mouse_get_position()
		var start := Time.get_ticks_usec()
		menu.warp_mouse(candidate)
		await _frames()
		# A pointer warp under Xvfb can arrive without velocity. Godot 4.7
		# ignores such motion in PopupMenu. Report the measured movement
		# through the same window as the click and let the menu hit-test it.
		var at := DisplayServer.mouse_get_position()
		if menu.visible and menu.get_focused_item() != index and at != from:
			var motion := InputEventMouseMotion.new()
			motion.window_id = menu.get_window_id()
			motion.position = Vector2(at - DisplayServer.window_get_position(motion.window_id))
			motion.global_position = motion.position
			motion.relative = Vector2(at - from)
			motion.velocity = motion.relative * (1.0e6 / maxi(1, Time.get_ticks_usec() - start))
			Input.parse_input_event(motion)
			await _frames()
		if menu.get_focused_item() == index:
			point = candidate
			break
	if point.x < 0:
		checks["popup row hittable: %d" % index] = false
		menu.hide()
		await _frames()
		return
	await _window_click(menu, point)


func _window_click(window: Window, local_point: Vector2) -> void:
	window.warp_mouse(local_point)
	await _frames()
	var window_id := window.get_window_id()
	var input_point := Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position(window_id))
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.window_id = window_id
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = input_point
		event.pressed = pressed
		Input.parse_input_event(event)
		await tree.process_frame
	await _frames()


func _frames() -> void:
	await tree.process_frame
	await tree.process_frame


func _fits(control: Control) -> bool:
	return control.is_visible_in_tree() and main.get_viewport_rect().encloses(control.get_global_rect())


func _click_control(control: Control) -> void:
	await _click(control.get_global_rect().get_center())


func _chart_click(world: Vector2, button := MOUSE_BUTTON_LEFT, shift := false) -> void:
	await _click(main.map.get_global_transform_with_canvas() * main.map.world_to_screen(world), button, shift)


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT, shift := false, double_click := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	main.get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.pressed = pressed
		event.shift_pressed = shift
		event.double_click = double_click and pressed
		main.get_viewport().push_input(event, true)
		await tree.process_frame
	await _frames()


func _shot(label: String) -> void:
	if not capture: return
	await _frames()
	await RenderingServer.frame_post_draw
	var frame := main.get_viewport().get_texture().get_image()
	var path := output_dir.path_join("%s-%d.png" % [label, frame.get_width()])
	checks["screenshot: " + label] = frame.save_png(path) == OK
	shots.append(path)


func _finish() -> void:
	var logged: Array[String] = errors.take_errors()
	checks["no unexpected engine errors"] = logged.is_empty()
	var failures := 0
	for check: String in checks:
		if not checks[check]:
			print("FAIL: " + check)
			failures += 1
	var result := {"window": [tree.root.size.x, tree.root.size.y], "checks": checks, "facts": facts, "errors": logged, "screenshots": shots}
	var suffix := "-aircraft" if OS.get_cmdline_user_args().has("--aircraft-capture-only") else ""
	if OS.get_cmdline_user_args().has("--chart-marks-only"):
		suffix = "-chart-marks"
	if OS.get_cmdline_user_args().has("--large-workshop-only"):
		suffix = "-large-workshop"
	if OS.get_cmdline_user_args().has("--coastal-editor-only"):
		suffix = "-coastal-editor"
	if OS.get_cmdline_user_args().has("--air-wing-only"):
		suffix = "-air-wing"
	var file := FileAccess.open(output_dir.path_join("fleet-command%s-%d.json" % [suffix, tree.root.size.x]), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	print("[Fleet Command] %d checks, %d failed" % [checks.size(), failures])
	# A cue may still be mixing when the last check completes. Release the
	# audio players while the audio server is still running.
	if SoundFx.enabled:
		SoundFx.toggle()
	OS.remove_logger(errors)
	tree.quit(1 if failures else 0)
