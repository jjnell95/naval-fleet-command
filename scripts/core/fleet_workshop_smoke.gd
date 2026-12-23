extends RefCounted
## New-feature integration checks through the real Main scene, command routing and storage.

static func run(main: Main) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://work"))
	var checks: Dictionary = {}
	main._show_menu()
	await main.get_tree().process_frame
	checks["authored operations are the default front door"] = main._menu._era == "operations"
	checks["operations shelf holds only authored operations, newest era first"] = main._menu._entries.size() == 13 and main._menu._entries.all(func(e: Dictionary) -> bool: return not e["custom"]) and int(main._menu._entries[0]["year"]) == 2027 and int(main._menu._entries[-1]["year"]) == 1990
	checks["no return to the chart before taking command"] = not main._menu._close.visible
	main._menu._list.select(5)
	main._menu._on_selected(5)
	var selected_title := main._menu._mission_title.text
	main._menu._set_era("training")
	var training_ids := main._menu._entries.map(func(e: Dictionary) -> String: return str(e["id"]))
	training_ids.sort()
	checks["training shelf includes three exercises and both command drills"] = training_ids == ["carrier_qualification", "northern_passage", "training_asw", "training_beacon", "training_missile_defence"]
	main._menu._set_era("operations")
	checks["switching shelves restores the mission and orders"] = main._menu._list.is_selected(5) and main._menu._mission_title.text == selected_title
	var old_saves := SaveGame.root_override
	SaveGame.root_override = "res://work/workshop-desk-saves-%d" % OS.get_process_id()
	main._menu._saves.pressed.emit()
	await main.get_tree().process_frame
	checks["saved games can be opened without a keyboard"] = main._saves.visible and main._saves._save.disabled and SimClock.paused
	main._saves.closed.emit()
	await main.get_tree().process_frame
	checks["closing saved games restores the paused desk and selection"] = not main._saves.visible and main._menu.visible and SimClock.paused and main._menu._list.has_focus() and main._menu._list.is_selected(5)
	SaveGame.root_override = old_saves
	# The campaign checks write a scratch log, never the player's: this smoke can run without
	# --scenario-storage, and then CommanderLog.path() is the player's own record.
	CommanderLog.path_override = "res://work/workshop-smoke-campaign-log-%d.json" % OS.get_process_id()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommanderLog.path()))
	main._menu._set_era("campaigns")
	var campaign := main._menu._entries
	checks["campaign shelf lists all four campaigns in order"] = campaign.size() == 13 and campaign[0]["id"] == "cold_war_01_convoy" and campaign[3]["id"] == "aegis_bastion" and campaign[8]["id"] == "lifeline_01_marianas" and campaign[9]["id"] == "lifeline_02_crossdeck" and campaign[10]["id"] == "lifeline_03_squall" and campaign[11]["id"] == "arctic_01_ice_edge" and campaign[12]["id"] == "arctic_02_soundings"
	main._menu._list.select(0)
	main._menu._on_selected(0)
	checks["the first campaign operation is open"] = not main._menu._play.disabled and main._menu._detail.text.contains("CAMPAIGN")
	main._menu._list.select(1)
	main._menu._on_selected(1)
	var chosen: Array = []
	var catch_choice := func(path: String) -> void: chosen.append(path)
	main._menu.scenario_chosen.connect(catch_choice)
	main._menu._on_play()
	checks["a locked operation cannot be accepted"] = main._menu._play.disabled and chosen.is_empty() and main._menu._detail.text.contains("LOCKED")
	CommanderLog.record("cold_war_01_convoy", "VICTORY", 72, "2026-10-01T12:00:00")
	main._menu._set_era("campaigns")
	main._menu.scenario_chosen.disconnect(catch_choice)
	main._menu._list.select(1)
	main._menu._on_selected(1)
	checks["a clean win opens the next operation"] = not main._menu._play.disabled and main._menu._entries[1]["campaign_state"] == CampaignBook.OPEN
	checks["campaign progress shows wins and names the campaign"] = main._menu._count.text.begins_with("1990 1/3 · ") and main._menu._count.tooltip_text.begins_with("NORTHERN FLANK, SEPTEMBER 1990   1/3 won\n")
	checks["campaign shortcut reflects the next mission"] = main._menu._campaign_1990.text.contains("CONTINUE") and main._menu._campaign_1990.text.contains("2 OF 3")
	await _shot(main, "workshop-campaigns")
	var preset := main._menu._options.preset()
	main._menu._campaign_1990.pressed.emit()
	checks["campaign shortcut briefs the next mission under the chosen rules"] = main._briefing.visible and SimClock.paused and main.simulation.scenario_path.ends_with("cold_war_02_barrier.json") and main.options.preset() == preset
	main._briefing._menu.pressed.emit()
	checks["leaving a campaign briefing returns to the right operation"] = main._menu.visible and main._menu._era == "campaigns" and main._menu._list.is_selected(1)
	main._menu._intro.pressed.emit()
	main._briefing._menu.pressed.emit()
	checks["leaving the introductory briefing returns to the right exercise"] = main._menu.visible and main._menu._era == "training" and main._menu._preview.scenario["id"] == "northern_passage"
	main._menu._intro.pressed.emit()
	main._briefing._plan.pressed.emit()
	checks["Start Paused allows orders and saves before the first tick"] = main.save_refusal() == "" and SimClock.paused and SimClock.sim_time == 0.0 and main.map.keyboard_navigation_enabled
	main._show_briefing()
	checks["opening F1 before the first tick shows mission status"] = not main._briefing._pre_mission
	main._briefing._plan.pressed.emit()
	var deck: Unit = main.map.selected[0]
	main._begin_quick_air_pick(deck, AirMission.Kind.RECON)
	main._begin_quick_air_pick(deck, AirMission.Kind.ASW)
	checks["a second quick task replaces the first"] = main._quick_air.get("mission", -1) == AirMission.Kind.ASW
	main._show_menu()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommanderLog.path()))
	CommanderLog.path_override = ""
	main._menu._set_era("custom")
	checks["custom shelf contains only custom files"] = main._menu._entries.all(func(e: Dictionary) -> bool: return e["custom"])
	main._show_editor()
	var editor := main._editor
	var recipe := {"seed": 92729, "blue_ships": 14, "red_ships": 12, "blue_carriers": 1, "red_carriers": 1, "blue_subs": 2, "red_subs": 2, "aircraft_per_carrier": 12}
	editor.load_dict(ScenarioWorkshop.generate(recipe))
	await main.get_tree().process_frame
	checks["generated scenario is valid in the editor"] = editor.validate() == ""
	var original_json := JSON.stringify(editor.scenario)
	var bad_label := editor.scenario.duplicate(true)
	bad_label.map.labels = [{"text": "Broken", "position_nm": "bad"}]
	editor.load_dict(bad_label)
	checks["malformed labels are rejected without replacing editor contents"] = JSON.stringify(editor.scenario) == original_json
	var bad_text := editor.scenario.duplicate(true)
	bad_text.objectives.victory[0].text = {"bad": true}
	editor.load_dict(bad_text)
	checks["malformed objectives are rejected without replacing editor contents"] = JSON.stringify(editor.scenario) == original_json
	checks["editor toolbar stays inside the viewport"] = editor.get_minimum_size().x <= main.get_viewport_rect().size.x
	checks["chart retains working room"] = editor._chart.size.x >= 250 and editor._chart.size.y >= 250
	editor._open_recipe()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	checks["fleet builder fits inside the desktop viewport"] = editor._recipe_popup.size.x <= main.get_viewport_rect().size.x and editor._recipe_popup.size.y <= main.get_viewport_rect().size.y * 0.85
	await _shot(main, "workshop-builder")
	editor._recipe_popup.hide()
	var authored: int = editor.scenario["units"].size()
	editor.palette_platform = "usn_ddg_arleigh_burke_iia"
	editor._place_count.value = 6
	editor.place(Vector2(70, -30))
	checks["bulk placement creates six independently editable hulls"] = editor.scenario["units"].size() == authored + 6
	editor.undo()
	checks["undo restores the fleet before bulk placement"] = editor.scenario["units"].size() == authored
	editor.redo()
	checks["redo restores all six hulls"] = editor.scenario["units"].size() == authored + 6
	editor.select_unit(0)
	checks["carrier air wing has editable controls"] = editor._wing_box.get_child_count() > 1
	checks["weapon fit has editable controls"] = editor._loadout_box.get_child_count() > 1
	editor.duplicate_selected()
	var cloned_force := UnitManager.new()
	var cloned_scenario := ScenarioWorkshop.export_scenario(editor.scenario)
	Terrain.load_from(cloned_scenario)
	ScenarioLoader.populate(cloned_force, cloned_scenario)
	Terrain.load_from(main.simulation.scenario)
	var aircraft_names: Dictionary = {}
	var aircraft_count := 0
	for u: Unit in cloned_force.units:
		if u.is_aircraft():
			aircraft_count += 1
			aircraft_names[u.faction + ":" + u.callsign] = true
	checks["cloning a carrier gives its air wing distinct callsigns"] = aircraft_names.size() == aircraft_count
	cloned_force.free()
	editor.undo()
	editor.select_unit(0)
	editor._add_task()
	editor._objective_kind.select(3)
	editor._minutes.value = 10
	editor._apply_objective()
	checks["adding a phase preserves the previous battle objective"] = editor.scenario["objectives"]["victory"].size() == 2 and editor.scenario["objectives"]["victory"][0]["type"] == "force_destroyed"
	checks["hold-area phase follows its prerequisite"] = editor.scenario["objectives"]["victory"][1]["type"] == "hold_area" and editor.scenario["objectives"]["victory"][1]["after"].has("defeat_red")
	var red_index := -1
	for i in editor.scenario["units"].size():
		if editor.scenario["units"][i]["faction"] == "RED" and not editor.scenario["units"][i].has("formation_leader"):
			red_index = i
	# A standalone submarine makes a reinforcement without stranding the group's flagship.
	for i in editor.scenario["units"].size():
		if editor.scenario["units"][i]["faction"] == "RED" and DataDB.platform(editor.scenario["units"][i]["platform"]).domain == "subsurface":
			red_index = i
	if red_index >= 0:
		editor.select_unit(red_index)
		editor._unit_set("editor_arrival_s", 600.0)
	var json_text := editor.to_json()
	var exported: Dictionary = JSON.parse_string(json_text)
	checks["arrival time exports a reinforcement event"] = exported["events"].size() == 1
	checks["battle objective waits for hostile reinforcement"] = exported["objectives"]["victory"][0]["after"].has("waves_arrived_red")
	editor.load_dict(exported)
	checks["wave units round-trip into the editor without duplication"] = editor.scenario["units"].size() == authored + 6 and editor.to_json().count("editor_wave_600") == 1
	checks["custom mission saves"] = editor.save()
	var first_path := editor._opened_path
	checks["second save updates the opened mission"] = editor.save() and editor._opened_path == first_path
	editor.select_unit(0)
	await _shot(main, "workshop-editor")
	editor.closed.emit()
	await main.get_tree().process_frame
	checks["closing the editor after a save lands on the saved mission"] = main._menu.visible and main._menu._era == "custom" and main._menu._entries.any(func(e: Dictionary) -> bool: return e["path"] == first_path) and main._menu._preview.scenario.get("id") == editor.scenario["id"]
	main._menu._set_era("campaigns")
	main._menu.refresh(first_path, true)
	checks["a custom mission played from the Campaigns shelf returns to My Missions"] = main._menu._era == "custom"
	main._menu._set_era("campaigns")
	main._menu.refresh("res://data/scenarios/cold_war_02_barrier.json", true)
	checks["a campaign operation played from the Campaigns shelf stays there"] = main._menu._era == "campaigns"
	checks["the commander's log sits beside the isolated library, not in it"] = CommanderLog.path() == ScenarioIndex.user_root().trim_suffix("/") + ".commander_log.json"
	main.start_scenario(first_path)
	checks["new game discards the previous chart task"] = main._quick_air.is_empty() and main.map.interaction_mode == TacticalMap.InteractionMode.SELECT
	main._show_briefing()
	checks["custom mission enters its paused briefing"] = main._briefing.visible and SimClock.paused
	checks["loader builds the full authored carrier air wing"] = main.simulation.unit_manager.units[0].embarked.size() == 12
	checks["mission does not resolve on load"] = main.simulation.mission_manager.result == MissionManager.Result.RUNNING
	main._on_briefing_start()
	SimClock.set_paused(true)
	var own: Array = []
	for u in main.simulation.unit_manager.get_engageable_units("BLUE"):
		if u.spec.domain == "surface":
			own.append(u)
	main.map.select_units(own)
	main._store_control_group(1)
	main.map.clear_selection()
	main._recall_control_group(1)
	checks["control groups recall the full fleet selection"] = main.map.selected.size() == own.size()
	main._apply_formation("dispersed")
	var stations: Dictionary = {}
	for i in range(1, own.size()):
		stations[own[i].formation_offset] = true
	checks["large fleet receives distinct stations through player orders"] = stations.size() == own.size() - 1
	main._toggle_fleet_operations()
	await main.get_tree().process_frame
	checks["fleet board groups all friendly surface platforms"] = main._fleet_operations._groups.any(func(g: Dictionary) -> bool: return g["members"].size() == own.size())
	checks["fleet board fits the viewport"] = main._fleet_operations.get_minimum_size().x <= main.get_viewport_rect().size.x
	var policy_received := false
	var refusal_shown := false
	for button: Button in main._fleet_operations.find_children("*", "Button", true, false):
		if button.text == "CONSERVE":
			button.pressed.emit()
			policy_received = own.all(func(u: Unit) -> bool: return u.defence_policy == "conserve") and main._fleet_operations._receipt.text.contains("%d orders accepted" % own.size())
		if button.text == "EVADE":
			button.pressed.emit()
			refusal_shown = main._fleet_operations._receipt.text == main.radio.last_advice and main.radio.last_advice.contains("refused")
	checks["fleet policy button reaches all selected members and gives a visible receipt"] = policy_received
	checks["fleet order refusal appears on the open board"] = refusal_shown
	await _shot(main, "workshop-fleet")
	main._close_fleet_operations()
	var flagship: Unit = own[0]
	main.map.select_units([flagship])
	main._apply_order_to_selection(Order.set_auto_countermeasures(false))
	var packs := flagship.decoys
	main._apply_order_to_selection(Order.deploy_countermeasures("radar"))
	main.orders_panel._sync_quick_actions()
	checks["manual countermeasure button routes and consumes a pack"] = flagship.decoys == packs - 1 and flagship.countermeasure_remaining_s > 0
	checks["orders panel shows remaining packs and an active window"] = main.orders_panel._defence_summary.text.contains("ACTIVE")
	var threat := Weapon.new()
	threat.id = 99001
	threat.spec = DataDB.weapon("p800_oniks")
	if threat.spec == null:
		threat.spec = DataDB.weapon("cw90_harpoon")
	threat.faction = "RED"
	threat.position = flagship.position + Vector2(0, 3)
	threat.heading_deg = 180
	threat.acquired = flagship
	threat.phase = Weapon.Phase.TERMINAL
	main.simulation.weapon_manager.in_flight.append(threat)
	main.simulation.threat_manager.mark_detected("BLUE", threat, 0, flagship)
	main._apply_order_to_selection(Order.evade())
	checks["player evasion order reaches the detected-threat model"] = flagship.evasion_remaining_s > 0
	main.status_boards.open_board(StatusBoards.BOARD_ORDERS)
	main.orders_panel._tabs.current_tab = 4
	main.orders_panel._sync_quick_actions()
	await _shot(main, "workshop-defence")
	main._apply_order_to_selection(Order.resume_plan())
	checks["resume-plan command ends emergency steering"] = flagship.evasion_remaining_s == 0
	var escort: Unit = own[1]
	main.simulation.threat_manager.mark_detected("BLUE", threat, 0, escort)
	main.simulation.unit_manager.issue_order(flagship, Order.set_roe(Unit.Roe.HOLD))
	main.map.select_units([escort, flagship])
	main._run_palette_action("intercept_inbound")
	var receipt := main.radio.latest_text
	checks["a mixed intercept reports the accepted order and both counts"] = receipt.begins_with("Engaging inbound weapons") and receipt.contains("1 order accepted / 1 refused")
	main.simulation.unit_manager.issue_order(escort, Order.set_roe(Unit.Roe.HOLD))
	main._run_palette_action("intercept_inbound")
	checks["a wholly refused intercept retains the reason"] = main.radio.latest_text == "Cannot intercept: weapons hold"
	main.start_scenario(first_path)
	checks["scenario replacement clears stale selection groups"] = main._control_groups.is_empty()
	main._show_editor()
	editor.load_dict(exported)
	checks["imported mission with duplicate seed saves a distinct copy"] = editor.save() and editor._opened_path != first_path and FileAccess.file_exists(first_path)
	var out := FileAccess.open("res://work/validation-workshop-ui-%d.json" % main.get_window().size.x, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(checks, "  "))
	var failed := 0
	for label: String in checks:
		print("[Workshop] %s %s" % ["PASS" if checks[label] else "FAIL", label])
		failed += int(not checks[label])
	print("[Workshop] %d checks, %d failed" % [checks.size(), failed])
	main.get_tree().quit(1 if failed > 0 else 0)


static func _shot(main: Main, label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Periodic display caches settle after selection and scenario replacement.
	await main.get_tree().create_timer(0.25).timeout
	await main.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := "res://work/%s-%d.png" % [label, main.get_window().size.x]
	main.get_viewport().get_texture().get_image().save_png(path)
