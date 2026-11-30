extends "res://tools/fleet_command_playtest_run.gd"
## The Training shelf, four fictional Reference entries and a complete friendly flight circuit.

const NEW_PLATFORMS := {
	"ex_air_swiftwing": "Swiftwing", "ex_air_petrel": "Petrel",
	"ex_tender_lantern": "Lantern", "ex_ferry_kestrel_bay": "Kestrel Bay",
}

func run(scene_tree: SceneTree) -> void:
	output_dir = "res://work/flight-school"
	await _start_scene(scene_tree)
	SaveGame.root_override = output_dir.path_join("saves")
	if await _open_flight_school():
		await _inspect_school_models()
		await _fly_school_circuit()
	_finish()


func _open_flight_school() -> bool:
	var desk := main._menu
	await _click_control(_button_named(desk, "TRAINING"))
	var row := -1
	for i in desk._entries.size():
		if desk._entries[i].id == "flight_school": row = i
	checks["Flight School is available on the Training shelf"] = desk._era == "training" and row >= 0
	if row < 0: return false
	desk._list.grab_focus()
	await _key_in(desk.get_viewport(), KEY_HOME)
	for i in row: await _key_in(desk.get_viewport(), KEY_DOWN)
	var selected := desk._list.get_selected_items()
	if selected.size() != 1 or selected[0] != row:
		checks["the Flight School row can be selected"] = false
		return false
	await _click_control(desk._play)
	var correct := main._briefing.visible and main.simulation.scenario_path.ends_with("/flight_school.json")
	checks["the Training shelf opens the Flight School briefing"] = correct
	if not correct: return false
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	checks["Take Command opens the school chart"] = main._command_taken and not main._briefing.visible
	return main._command_taken


func _inspect_school_models() -> void:
	await _key_in(main.get_viewport(), KEY_F7)
	var library := main._library
	checks["F7 opens the Reference library from Flight School"] = library.visible
	if not library.visible: return
	for id: String in NEW_PLATFORMS:
		await _type_in(library._search, NEW_PLATFORMS[id])
		var found := library._specs == [DataDB.platform(id)] and library._stage._id == id
		checks["Reference finds " + NEW_PLATFORMS[id]] = found
		if not found: continue
		checks[NEW_PLATFORMS[id] + " has its own live model and dossier"] = library._stage._model != null and not library._detail.get_parsed_text().is_empty()
		if capture:
			await _click_control(_button_named(library, "3D"))
			if DataDB.platform(id).domain == "air":
				for i in 3:
					await _click(library._stage.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
			await _move(Vector2(3, 3))
			await _shot(id + "-reference")
	await _click_control(library._weapon_button)
	for id: String in ["ex_signal_dart", "ex_beacon_burst", "ex_prism_guard"]:
		var equipment := DataDB.weapon(id)
		await _type_in(library._search, equipment.family)
		var found := library._specs == [equipment] and library._stage._id == id and library._stage._model != null
		checks[equipment.family + " has a live exercise equipment dossier"] = found and library._eyebrow.text == "EXERCISE EQUIPMENT"
		if capture and found:
			await _move(Vector2(3, 3))
			await _shot(id + "-reference")
	await _key_in(main.get_viewport(), KEY_F7)


func _fly_school_circuit() -> void:
	var force := {}
	for unit: Unit in main.simulation.unit_manager.get_faction_units("BLUE"):
		force[unit.spec.id] = unit
	var swift := force.get("ex_air_swiftwing") as Unit
	var petrel := force.get("ex_air_petrel") as Unit
	var lantern := force.get("ex_tender_lantern") as Unit
	var field := force.get("shore_air_station") as Unit
	var ready := swift != null and petrel != null and lantern != null and field != null and force.has("ex_ferry_kestrel_bay")
	checks["the four new platforms and their friendly field are present"] = ready
	if not ready: return
	checks["Swift 1 starts airborne and Petrel 2 is ready at Kite Field"] = swift.airborne() and petrel.ready_to_launch() and petrel.home == field
	await _chart_click(swift.position)
	var charges := swift.magazine_count("ex_prism_guard")
	await _click_control(main.command_bar.buttons["orders_menu"])
	var menu := main._cds_menus._root
	if menu != null:
		for i in menu.item_count:
			if menu.get_item_text(i).begins_with("Arm Prism Guard"):
				await _popup_click(menu, i)
				break
	main._cds_menus.close()
	checks["Orders arms Swift 1's shield and spends one charge"] = swift.get("prism_guard_armed") == true and swift.magazine_count("ex_prism_guard") == charges - 1
	await _release_signal(swift, "ex_signal_dart")
	await _release_signal(lantern, "ex_beacon_burst")
	var mission := main.simulation.mission_manager
	var gate := mission.objective("pennant_gate")
	if gate == null:
		checks["the school has a Pennant Gate objective"] = false
		return
	await _chart_click(swift.position)
	await _chart_click(gate.center, MOUSE_BUTTON_RIGHT)
	checks["a chart order sets Swift 1 on course for Pennant Gate"] = swift.has_route() and swift.waypoints[-1].distance_to(gate.center) < 0.1
	await _chart_click(field.position)
	await _key_in(main.get_viewport(), KEY_F3)
	var panel := main._air_operations
	var field_selected := panel.visible and panel._base == field and panel._type_id == petrel.spec.id
	checks["F3 on Kite Field offers Petrel 2 for launch"] = field_selected
	if not field_selected: return
	panel._count.value = 1
	await _click_control(panel._launch)
	checks["Petrel launches through Air Operations"] = petrel.flight_state == Unit.FlightState.LAUNCHING
	await _click_control(panel._back)
	SimClock.advance(petrel.spec.launch_time_s + 20.0)
	checks["the launch puts Petrel 2 in the air"] = petrel.airborne()
	await _chart_click(swift.position)
	if not main.map.show_tags: await _key_in(main.get_viewport(), KEY_I, false, true)
	if main.map.show_track_numbers: await _key_in(main.get_viewport(), KEY_K, false, true)
	main.map.set_symbol_mode(TacticalMap.SymbolMode.LARGE)
	if not main.map.has_layer("graticule"): main.map.toggle_layer("graticule")
	await _chart_click(Vector2(1, 0), MOUSE_BUTTON_WHEEL_UP)
	main._world_view.set_orbit(50, 14, 0.72)
	await _move(Vector2(3, 3))
	await _shot("flight-school-circuit")
	for i in 300:
		if gate.complete: break
		SimClock.advance(1.0)
	checks["Swift 1 passes through the actual named gate"] = gate.complete
	if not gate.complete: return
	await _chart_click(swift.position)
	await _key_in(main.get_viewport(), KEY_F3)
	var can_return := panel.visible and panel._aircraft == swift and panel._destinations.has(field) and not panel._return.disabled
	checks["the airborne roster offers Kite Field to Swift 1"] = can_return
	if not can_return: return
	await _click_control(panel._return)
	checks["Return and Land assigns Kite Field"] = swift.returning and swift.recovery_base == field
	await _click_control(panel._back)
	for i in 1200:
		if mission.result != MissionManager.Result.RUNNING: break
		SimClock.advance(1.0)
	await _frames()
	checks["the student lands and Flight School reaches the victory debrief"] = mission.result == MissionManager.Result.VICTORY and main._report.visible
	facts["circuit_seconds"] = SimClock.sim_time


func _release_signal(unit: Unit, equipment: String) -> void:
	await _chart_click(unit.position)
	var old_stock := unit.magazine_count(equipment)
	var marks := main.map.annotations
	var old_count := marks.items.size()
	await _click_control(main.command_bar.buttons["orders_menu"])
	await _choose_action({"kind": "exercise_signal", "unit": unit, "signal_id": equipment})
	var accepted := marks.items.size() == old_count + 1 and unit.magazine_count(equipment) == old_stock - 1
	checks[unit.callsign + " can spend one friendly signal via Orders"] = accepted
	if accepted:
		var mark: Dictionary = marks.items.back()
		checks[equipment + " leaves a named marker at its source"] = mark.kind == ChartAnnotations.SIGNAL and mark.signal_id == equipment and mark.at == unit.position and not mark.label.is_empty()
