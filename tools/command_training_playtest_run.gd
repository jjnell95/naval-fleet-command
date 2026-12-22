extends "res://tools/command_priorities_playtest_run.gd"
## Lessons in the real command shell at the largest interface scale: ordinary menu actions,
## native chart inspection, real sensor reports and no invented tracks or replaced magazines.

func run(scene_tree: SceneTree) -> void:
	tree = scene_tree
	capture = OS.get_cmdline_user_args().has("--capture")
	output_dir = "res://work/credible-command/training"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output_dir = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(output_dir)
	CommanderLog.path_override = output_dir.path_join("commander_log.json")
	SaveGame.root_override = output_dir.path_join("saves")
	errors = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	main = load("res://scenes/main/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames()
	main._run_palette_action("ui_scale_125")
	await _open_lesson("training_missile_defence")
	checks["missile guide enabled and readable"] = main._command_guide.enabled and _fits(main._command_guide) and main._command_guide._body.text.contains("Manual missile defence")
	await _shot("manual-defence-guide")
	await _click_control(main.command_bar.buttons["options_menu"])
	await _choose_action({"kind": "palette", "id": "option_manual_defence"})
	checks["manual mode earns actual order credit"] = main.simulation.mission_manager.objective("manual_defence").complete
	# Classic gives the destroyer manual defence as it arrives. That order is the lesson's first
	# task, so the raid follows without the commander toggling defence off and back on.
	main._run_palette_action("preset_classic")
	await _open_lesson("training_missile_defence")
	checks["Classic start earns manual defence credit"] = main.simulation.mission_manager.objective("manual_defence").complete
	var raid := false
	for second in 30:
		SimClock.advance(1.0)
		for u: Unit in main.simulation.unit_manager.units:
			raid = raid or u.callsign == "Exercise Opponent"
		if raid: break
	checks["Classic start releases the exercise raid"] = raid
	main._run_palette_action("preset_normal")
	await _open_lesson("training_asw")
	facts["asw_ui"] = {"taken": main._command_taken, "guide_enabled": main._command_guide.enabled, "guide_visible": main._command_guide.visible, "guide_rect": str(main._command_guide.get_global_rect()), "viewport": str(main.get_viewport_rect()), "briefing": main._briefing.visible, "menu": main._menu.visible, "guide_text": main._command_guide._body.text, "briefing_start": str(main._briefing._start.get_global_rect())}
	await _shot("asw-deployment-guide")
	checks["ASW guide enabled and fits 125"] = main._command_guide.enabled and _fits(main._command_guide)
	await _click_control(main._command_guide._action)
	helo = main.map.selected[0] if not main.map.selected.is_empty() else null
	checks["guide selects actual aircraft"] = helo != null and helo.callsign == "Seahawk Practice"
	if helo == null:
		_finish()
		return
	await _click_control(main.command_bar.buttons["orders_menu"])
	await _choose_order(Order.Type.DEPLOY_DIPPING_SONAR)
	for second in 180:
		SimClock.advance(1.0)
		if main.simulation.mission_manager.objective("dip_listen").complete: break
	checks["deployment menu completes deliberate cycle"] = DippingSonar.listening(helo)
	var datum: Track
	for second in 120:
		SimClock.advance(1.0)
		for track: Track in main.simulation.track_manager.tracks_for(helo):
			if track.is_bearing_only() and track.source == "sonar_passive": datum = track
		if datum != null: break
	checks["passive lesson supplies real unresolved bearing"] = datum != null
	if datum == null:
		_finish()
		return
	main.map.select_track(datum)
	await _frames()
	checks["actual contact selection records inspection"] = main.simulation.mission_manager.objective("passive_datum").complete
	await _shot("passive-bearing-inspected")
	main.map.select_units([helo])
	await _click_control(main.command_bar.buttons["orders_menu"])
	await _choose_order(Order.Type.ACTIVE_SONAR)
	for second in 120:
		SimClock.advance(1.0)
		if main.simulation.mission_manager.objective("active_fix").complete: break
	checks["active localization waits for identified measured report"] = main.simulation.mission_manager.objective("active_fix").complete
	main.map.select_track(datum)
	main.data_display.refresh()
	await _click_control(main.data_display._details_button)
	checks["readout exposes measured range and briefed identity"] = main.data_display._details_text.get_parsed_text().contains("MEASURED FIX") and main.data_display._details_text.get_parsed_text().contains("IDENTITY: HOSTILE")
	await _shot("localized-contact-details")
	main.data_display.close_details()
	await _wait_for_guide()
	checks["guide authorization step remains pending"] = not main.simulation.mission_manager.objective("authorize_attack").complete and main._command_guide._body.text.to_lower().contains("attack with a torpedo")
	_finish()

func _open_lesson(id: String) -> void:
	main._menu.scenario_chosen.emit("res://data/scenarios/%s.json" % id)
	# From a lesson in progress the desk asks before leaving it; the next lesson is the choice.
	if ConfirmDiscard.asking(main) != null:
		ConfirmDiscard.asking(main).get_ok_button().pressed.emit()
	await _frames()
	checks["briefing offers resumable guide " + id] = main._briefing._guide.visible and main._briefing._guide.button_pressed
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	await _wait_for_guide()
	Debug.log_events = false


## Main refreshes the guide every half-second, independently of the paused
## simulation. A faster renderer can finish both clicks before that refresh.
## Observe one real update, then let the new text settle before checking layout.
func _wait_for_guide() -> void:
	var timeout := tree.create_timer(1.5)
	while timeout.time_left > 0.0:
		await tree.process_frame
		if main._objective_accum == 0.0:
			await _frames()
			return
	checks["command guide refreshed within the timeout"] = false
