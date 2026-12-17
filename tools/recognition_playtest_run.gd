extends "res://tools/fleet_command_playtest_run.gd"
## Contextual Reference via chart clicks and F7, then library selection and model framing.

const SUPPORT_PLATFORMS := {
	"usn_lpd_san_antonio": "San Antonio",
	"usns_ah_mercy": "Mercy",
	"usn_transport_c2a": "C-2A",
	"uscg_hc130j": "HC-130J",
}

func run(scene_tree: SceneTree) -> void:
	tree = scene_tree
	capture = OS.get_cmdline_user_args().has("--capture")
	output_dir = "res://work/model-review/native"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output_dir = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(output_dir)
	CommanderLog.path_override = output_dir.path_join("commander_log.json")
	errors = load("res://tests/test_error_log.gd").new()
	OS.add_logger(errors)
	main = load("res://scenes/main/Main.tscn").instantiate()
	tree.root.add_child(main)
	await _frames()
	await _library_key(KEY_F7)
	checks["F7 on the operations desk opens a rotating Reference model"] = main._library.visible and not main._menu.visible and main._library._stage._spin and main._library._spin_button.button_pressed
	if OS.get_cmdline_user_args().has("--compare-only"):
		await _comparison()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--lookup-only"):
		await _look_up()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--support-platforms-only"):
		await _support_reference()
		await _library_key(KEY_F7)
		await _support_workshop()
		_finish()
		return
	await _library_key(KEY_F7)
	var focus := main.get_viewport().gui_get_focus_owner()
	checks["closing Reference returns keyboard control to the desk"] = main._menu.visible and not main._library.visible and focus != null and main._menu.is_ancestor_of(focus)
	await _reference_from_chart()
	if OS.get_cmdline_user_args().has("--context-only"):
		_finish()
		return
	main._toggle_library()
	var ids: Array[String] = []
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/render_manifest.json"))
	for id: String in manifest:
		var revision := str(manifest[id].get("recognition_revision", ""))
		if revision.is_empty() or DataDB.platform(id) == null:
			continue
		ids.append(id)
	var revised := ["civ_fishing_trawler", "rnon_aux_maud", "rfn_mpa_tu142", "usn_helo_mh60r"]
	checks["at least 36 prior revisions and four additional platforms are exercised"] = ids.size() >= 36 + revised.size()
	for id: String in revised:
		checks[id + " is included in the recognition playtest"] = ids.has(id)
	for id in ids:
		main._library.inspect(id)
		await _frames()
		var stage: ModelStage = main._library._stage
		checks[id + " loads live geometry"] = stage._id == id and stage._model != null and stage._container.visible
		for preset: String in ["default", "profile", "plan", "front"]:
			stage.set_view(preset)
			await _frames()
			checks[id + " fits " + preset] = _model_fits(stage)
			if revised.has(id) and preset != "default":
				await _shot(id + "-" + preset)
			if id == ids[0] and preset != "default":
				var axes := {"front": Vector3.RIGHT, "plan": Vector3.UP, "profile": Vector3.BACK}
				checks[preset + " looks squarely along its orthographic axis"] = stage._camera.projection == Camera3D.PROJECTION_ORTHOGONAL and stage._camera.global_basis.z.dot(axes[preset]) > 0.9999
		stage.reset_view()
		if revised.has(id) or id in ["usn_fighter_f35c", "cw90_f14a", "rn_ssn_astute", "fra_ssn_suffren", "usn_mpa_p8a", "cw90_s3a"]:
			await _shot(id)
	checks["reference controls fit the window"] = _fits(main._library._stage) and _fits(main._library._list) and _fits(main._library._search)
	main._close_library()
	await _frames()
	checks["hidden reference stops its renderer"] = main._library._stage._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
	facts["models"] = ids
	_finish()


func _support_reference() -> void:
	var library := main._library
	for id: String in SUPPORT_PLATFORMS:
		await _type_in(library._search, SUPPORT_PLATFORMS[id])
		var spec := DataDB.platform(id)
		var found := spec != null and library._specs == [spec] and library._stage._id == id
		checks[id + " is found by its name in Reference"] = found
		if not found: continue
		checks[id + " shows its dossier and imported model"] = (
			library._subtitle.text == spec.display_name and not library._detail.get_parsed_text().is_empty()
			and library._stage._model != null and library._stage._container.visible)
		var second := "PROFILE" if spec.domain == "surface" else "PLAN"
		for angle: String in ["3D", second]:
			await _click_control(_button_named(library, angle))
			checks[id + " fits the " + angle + " view"] = _model_fits(library._stage)
			await _move(Vector2(3, 3))
			await _shot("reference-" + id + "-" + angle.to_lower())
		if capture and id == "uscg_hc130j":
			await _click_control(_button_named(library, "3D"))
			for step in 4:
				await _click(library._stage.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
			await _move(Vector2(3, 3))
			await _shot("hc130j-reference-hero")


func _model_fits(stage: ModelStage) -> bool:
	if not stage._model_bounds.has_volume(): return false
	var viewport := Rect2(Vector2.ZERO, stage._viewport.size).grow(1.0)
	for index in 8:
		var corner := stage._model_bounds.get_endpoint(index)
		if not viewport.has_point(stage._camera.unproject_position(corner)): return false
	return true


func _support_workshop() -> void:
	checks["support exercise uses isolated storage"] = ScenarioIndex.user_root() != ScenarioIndex.USER_ROOT
	if ScenarioIndex.user_root() == ScenarioIndex.USER_ROOT: return
	await _click_control(_button_named(main._menu, "BUILD A FLEET / EDIT MISSION"))
	var editor := main._editor
	await _type_in(editor._name, "Harbor Support Exercise")
	var placements := {
		"usn_lpd_san_antonio": Vector2(-16, 8), "usns_ah_mercy": Vector2(-8, -10),
		"usn_cvn_nimitz": Vector2(12, 8), "shore_air_station": Vector2(38, -15),
		"usn_transport_c2a": Vector2(18, 14), "uscg_hc130j": Vector2(45, -22),
	}
	var names := {}
	for id: String in placements:
		await _type_in(editor._palette_search, id)
		var found := editor._palette_specs.size() == 1 and editor.palette_platform == id
		checks[id + " can be chosen from the editor palette"] = found
		if not found: return
		var chart := editor._chart
		await _click(chart.get_global_transform_with_canvas() * chart.w2s(placements[id]))
		var rows: Array = editor.scenario.units
		var added: bool = not rows.is_empty() and rows.back().platform == id
		checks[id + " can be placed through the editor chart"] = added
		if not added: return
		names[id] = rows.back().callsign
	var rows: Array = editor.scenario.units
	checks["placement assigns the transport to the carrier and the patrol aircraft to shore"] = (
		rows[-2].get("home") == names["usn_cvn_nimitz"] and rows[-1].get("home") == names["shore_air_station"])
	await _click_control(_button_named(editor, "SAVE AND PLAY"))
	var path := editor.opened_path()
	checks["the support exercise is saved and reloaded into its briefing"] = (
		main._briefing.visible and path.get_base_dir() == ScenarioIndex.user_root()
		and FileAccess.file_exists(path) and main.simulation.scenario_path == path)
	if not main._briefing.visible: return
	main._briefing._start.pressed.connect(func() -> void: SimClock.set_paused(true), CONNECT_ONE_SHOT)
	await _click_control(main._briefing._start)
	var units := {}
	for unit: Unit in main.simulation.unit_manager.units:
		if unit.callsign == names.get(unit.spec.id):
			units[unit.spec.id] = unit
	checks["taking command restores every authored support platform and host"] = main._command_taken and units.size() == placements.size()
	if units.size() != placements.size(): return
	checks["both support aircraft retain their assigned homes after load"] = (
		units.usn_transport_c2a.home == units.usn_cvn_nimitz and units.uscg_hc130j.home == units.shore_air_station)
	for id: String in ["usn_lpd_san_antonio", "usns_ah_mercy"]:
		var ship: Unit = units[id]
		await _chart_click(ship.position)
		checks[id + " is selectable on the live chart and camera"] = main.map.selected == [ship] and main._world_view._focus.get("unit") == ship
		await _move(main.map.get_global_transform_with_canvas() * (main.map.size * Vector2(0.78, 0.35)))
		await _shot("command-" + id)
		await _click_control(main._world_view._full_button)
		checks[id + " opens in the full 3D view"] = main._world_full and main._world_view._focus.get("unit") == ship
		# Frame the sunlit side so the ship's hull markings are visible in the capture.
		main._world_view.set_orbit(55.0, 12.0, 0.68)
		await _move(main.get_viewport_rect().size * Vector2(0.78, 0.35))
		await _shot("live-" + id)
		await _click_control(main._world_view._full_button)


## A paused fixture isolates the library's response to a held report. The plot first
## knows no class, then knows the class shared by both operators. Its hidden aircraft is
## Japanese in both cases. Only the player chooses a particular catalogue entry.
func _comparison() -> void:
	var library := main._library
	var board := library._board
	var live := library._stage
	checks["no second viewport before first use"] = board.reference == null
	await _type_in(library._search, "uss nevada")
	await _click_control(_button_named(library, "PROFILE"))
	await _click_control(library._compare)
	checks["pin keeps focus on search"] = library._search.has_focus() and board.pinned == DataDB.platform("usn_sub_ohio")
	await _shot("pin")
	await _type_in(library._search, "2027 los angeles")
	await _frames()
	var fixed := board.reference
	if fixed == null:
		checks["reference stage loaded"] = false
		return
	checks["paired hulls"] = live._id == "usn_sub_los_angeles" and fixed._id == "usn_sub_ohio"
	checks["hull profiles fit"] = _model_fits(live) and _model_fits(fixed)
	checks["linked hulls"] = _same_pose(live, fixed) and board._pair.vertical
	checks["equal scale uses class lengths"] = absf(_projection(fixed) / maxf(1.0, _projection(live)) - 170.0 / 110.0) < 0.012
	checks["two names in the dossier"] = library._detail.text.contains("Ohio") and library._detail.text.contains("Los Angeles")
	await _shot("boats")
	checks["idle plates only redraw on change"] = live._viewport.render_target_update_mode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ONCE] and fixed._viewport.render_target_update_mode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ONCE]
	checks["both scale bars calibrated"] = is_equal_approx(board._held.ruler.metres / board._held.ruler.pixels, board._active.ruler.metres / board._active.ruler.pixels)
	var before_turn := hash(fixed._viewport.get_texture().get_image().get_data())
	await _click_control(board._same)
	checks["individual fit enlarges shorter hull"] = not board._same.button_pressed and _projection(live) > _projection(fixed) * 0.93
	await _shot("fit")
	await _click_control(board._same)
	var point := fixed.get_global_rect().get_center()
	var span := live._camera.size
	await _click(point, MOUSE_BUTTON_WHEEL_DOWN)
	checks["zoom from pinned model"] = live._camera.size > span and is_equal_approx(live._zoom, fixed._zoom)
	var pose := live._camera.global_basis
	await _orbit_plate(point)
	checks["orbit from pinned model"] = not live._camera.global_basis.is_equal_approx(pose) and _same_pose(live, fixed)
	await _shot("orbit")
	checks["turn repaints the model texture"] = hash(fixed._viewport.get_texture().get_image().get_data()) != before_turn
	await _click_control(_button_named(library, "3D"))
	await _type_in(library._search, "zzz no such class")
	checks["no match leaves only the pin"] = live._model == null and fixed._model != null and fixed.is_visible_in_tree() and not live.is_visible_in_tree()
	await _shot("missing")
	pose = fixed._camera.global_basis
	await _click_control(library._spin_button)
	await _frames()
	checks["pin still turns without match"] = not fixed._camera.global_basis.is_equal_approx(pose)
	await _click_control(library._spin_button)
	await _type_in(library._search, "f35a")
	await _click_control(library._compare)
	checks["unpin restores fits"] = board.pinned == null and fixed._model == null and library._belt.visible and live._id == "usaf_fighter_f35a"
	await _click_control(library._compare)
	await _type_in(library._search, "f35c")
	await _click_control(_button_named(library, "PLAN"))
	checks["paired aircraft fit"] = _model_fits(live) and _model_fits(fixed)
	checks["linked plan view"] = _same_pose(live, fixed) and not board._pair.vertical
	checks["equal length aircraft have equal projected length"] = absf(_projection(fixed) - _projection(live)) <= 2.0 and _projection(live) > 80.0
	await _shot("wings")
	await _click_control(_button_named(library, "FRONT"))
	checks["front view from either model"] = live._camera.global_basis.z.is_equal_approx(Vector3.RIGHT) and _same_pose(live, fixed) and _model_fits(live) and _model_fits(fixed)
	checks["front view has both aircraft across the full pane"] = board._pair.vertical and live.size.x > board.size.x * 0.9 and fixed.size.x > board.size.x * 0.9
	await _shot("front")
	await _click_control(_button_named(library, "PROFILE"))
	checks["aircraft profiles are stacked and share scale"] = board._pair.vertical and _model_fits(live) and _model_fits(fixed) and absf(_projection(fixed) - _projection(live)) <= 2.0
	await _click_control(_button_named(library, "3D"))
	checks["3D restores adjacent aircraft"] = not board._pair.vertical and _model_fits(live) and _model_fits(fixed)
	await _click_control(library._spin_button)
	await _frames()
	checks["both rotate together"] = live._spin and _same_pose(live, fixed)
	await _library_key(KEY_F7)
	checks["close releases pin and both views stop rendering"] = board.pinned == null and fixed._model == null and fixed._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and live._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED


func _projection(stage: ModelStage) -> float:
	var half := Vector3.RIGHT * stage._model_bounds.size.x * 0.5
	var centre := stage._model_bounds.get_center()
	return stage._camera.unproject_position(centre + half).distance_to(stage._camera.unproject_position(centre - half))


func _same_pose(a: ModelStage, b: ModelStage) -> bool:
	return a._camera.global_basis.is_equal_approx(b._camera.global_basis)


func _orbit_plate(point: Vector2) -> void:
	var window := main.get_viewport()
	var press := InputEventMouseButton.new()
	press.position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	window.push_input(press, true)
	var turn := InputEventMouseMotion.new()
	turn.relative = Vector2(-86, 48)
	turn.position = point + turn.relative
	turn.button_mask = MOUSE_BUTTON_MASK_LEFT
	window.push_input(turn, true)
	press.pressed = false
	press.position = turn.position
	window.push_input(press, true)
	await _frames()


func _look_up() -> void:
	var library := main._library
	await _type_in(library._search, "F-35")
	checks["aircraft first even when a carrier mentions it"] = library._title.text.begins_with("F-35")
	await _library_key(KEY_ENTER)
	checks["Enter puts the result list under keyboard control"] = library._list.has_focus()
	var selected := library._list.get_selected_items()
	checks["selected row and model agree"] = selected.size() == 1 and library._specs[library._spec_index(selected[0])].id == library._stage._id
	await _shot("aircraft")
	await _type_in(library._search, "uss nevada")
	checks["class for a named vessel"] = library._stage._id == "usn_sub_ohio" and library._subtitle.text.contains("USS Nevada")
	await _click_control(_button_named(library, "PROFILE"))
	await _shot("nevada")
	await _type_in(library._search, "CVN-78")
	checks["hull number selects the right class"] = library._stage._id == "usn_cvn_ford" and library._subtitle.text.contains("CVN 78")
	await _shot("number")
	await _type_in(library._search, "ddg79")
	checks["register supplies a ship outside the class title"] = library._stage._id == "usn_ddg_arleigh_burke_iia" and library._subtitle.text.contains("USS Oscar Austin (DDG 79)")
	await _shot("destroyer")
	await _type_in(library._search, "F15EX")
	checks["punctuation optional"] = library._stage._id == "usaf_fighter_f15ex"
	await _shot("eagle")
	await _click_control(library._weapon_button)
	await _type_in(library._search, "aim120")
	checks["ordnance lookup"] = library._stage._id == "aim120_family"
	await _shot("ordnance")
	await _type_in(library._search, "no such entry")
	await _library_key(KEY_ENTER)
	checks["no match keeps search focus"] = library._search.has_focus() and library._stage._id.is_empty() and library._specs.is_empty()
	await _library_key(KEY_F7)
	checks["returns to desk"] = main._menu.visible and not library.visible


func _reference_from_chart() -> void:
	main.start_scenario("res://data/scenarios/training_missile_defence.json")
	main._on_briefing_start()
	SimClock.set_paused(true)
	var sim := main.simulation
	var ship := sim.unit_manager.get_faction_units("BLUE")[0]
	ScenarioLoader.populate(sim.unit_manager, {"units": [
		{"platform": "usn_helo_mh60r", "faction": "BLUE", "callsign": "Reference flight", "position_nm": [10, 5]},
		{"platform": "jasdf_fighter_f35b", "faction": "RED", "callsign": "Unreported airframe", "position_nm": [5, -6]},
	]})
	var aircraft: Unit = sim.unit_manager.units[-2]
	var subject: Unit = sim.unit_manager.units[-1]
	var contact := sim.track_manager.report_intel("BLUE", subject, Vector2(5, -6), 2, SimClock.sim_time, "Exercise report")
	main.map.set_follow_selection(false)
	main.map.center_on(Vector2.ZERO)
	main.map.ppn = 14.0
	await _frames()
	await _chart_click(ship.position)
	await _chart_click(contact.position)
	await _library_key(KEY_F7)
	var library := main._library
	checks["F7 on an unknown opens an unselected catalogue"] = library.visible and library._title.text == "CLASS UNREPORTED" and library._list.get_selected_items().is_empty() and library._specs.size() == DataDB.all_platforms().size()
	checks["an unreported class reveals no identity or model"] = library._stage._id == "" and library._stage._model == null and library._detail.text == "" and library._loadout.get_child_count() == 0
	await _library_key(KEY_F7)
	await _chart_click(ship.position)
	await _library_key(KEY_F7)
	checks["F7 on the friendly ship follows the inspected ship, with contact still hooked"] = main.map.selected_track == contact and main.map.inspection_track() == null and library.visible and library._stage._id == ship.spec.id
	await _library_key(KEY_F7)
	contact.classification = Track.Classification.CLASS_KNOWN
	contact.known_class = "F-35B"
	await _chart_click(contact.position)
	await _library_key(KEY_F7)
	var variants := PackedStringArray()
	for spec: PlatformSpec in library._specs:
		variants.append(spec.id)
	variants.sort()
	checks["a shared class opens all three operators without preselecting one"] = library.visible and variants == PackedStringArray(["jasdf_fighter_f35b", "rn_fighter_f35b", "usmc_fighter_f35b"]) and library._list.get_selected_items().is_empty() and library._stage._id == "" and library._stage._model == null
	if library._list.item_count == 3:
		var labels := {}
		for row_index in library._list.item_count:
			labels[library._list.get_item_text(row_index)] = true
		checks["the operator choices have distinct row labels"] = labels.size() == 3
		await _shot("reference-ambiguous-class")
		var choice := -1
		for i in library._specs.size():
			if library._specs[i].id == "rn_fighter_f35b":
				choice = i
		if choice >= 0:
			var row := library._list.get_item_rect(choice)
			await _click(library._list.get_global_transform_with_canvas() * row.get_center())
		checks["clicking an operator opens that model regardless of the contact's hidden identity"] = library._stage._id == "rn_fighter_f35b"
	await _click_control(library._search)
	library._search.select_all()
	for ch in "f-35b lightning japan":
		var key := InputEventKey.new()
		key.keycode = ch.to_upper().unicode_at(0) as Key
		key.unicode = ch.unicode_at(0)
		key.pressed = true
		main.get_viewport().push_input(key, true)
		key.pressed = false
		main.get_viewport().push_input(key, true)
	await _frames()
	checks["keyboard search matches the reported class, display name and chosen operator"] = library._specs.size() == 1 and library._specs[0].id == "jasdf_fighter_f35b" and library._stage._id == "jasdf_fighter_f35b"
	await _library_key(KEY_F7)
	await _chart_click(aircraft.position)
	await _library_key(KEY_F7)
	checks["F7 on the friendly aircraft follows the aircraft after inspecting a contact"] = main.map.selected_track == contact and main.map.inspection_track() == null and library.visible and library._stage._id == aircraft.spec.id
	await _library_key(KEY_F7)
	checks["closing contextual Reference restores the paused chart"] = not library.visible and SimClock.paused and main.map.keyboard_navigation_enabled


func _library_key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		main.get_viewport().push_input(key, true)
		await tree.process_frame
	await _frames()
