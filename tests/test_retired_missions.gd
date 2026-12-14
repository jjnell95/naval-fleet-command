extends TestCase
## Missions are added and retired; what a player kept from one that has gone must not break. A
## saved engagement carries its own scenario, the commander's log and the campaigns go by id, and
## a mission file written when a since-retired objective option existed is read without it.

const RETIRED_ID := "retired_harbour_watch"
const RETIRED_PATH := "res://data/scenarios/retired_harbour_watch.json"

var _scratch := ""
var _previous_log := ""
var _previous_saves := ""


func _begin() -> void:
	_scratch = "user://retired-missions-test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_scratch))
	_previous_log = CommanderLog.path_override
	_previous_saves = SaveGame.root_override
	CommanderLog.path_override = _scratch.path_join("commander_log.json")
	SaveGame.root_override = _scratch.path_join("saves")


func _end() -> void:
	for dir: String in [_scratch.path_join("saves"), _scratch]:
		if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
			continue
		for file in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(file)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	CommanderLog.path_override = _previous_log
	SaveGame.root_override = _previous_saves


## A mission as an older build wrote it: a station task with a speed limit and a 3D scene marker,
## two options hold areas no longer have.
func _retired_mission() -> Dictionary:
	return {"id": RETIRED_ID, "name": "Harbour Watch", "player_faction": "BLUE", "seed": 11,
		"map": {"center_nm": [0, 0], "extent_nm": 20},
		"units": [
			{"platform": "usns_ah_mercy", "callsign": "Mercy", "faction": "BLUE", "position_nm": [0.2, 0], "heading_deg": 90, "speed_kn": 10, "air_wing": []},
			{"platform": "usn_lpd_san_antonio", "callsign": "San Antonio", "faction": "BLUE", "position_nm": [-6, 3], "air_wing": []}],
		"objectives": {"victory": [
			{"id": "pier", "type": "hold_area", "chart_label": "Pier", "callsigns": ["Mercy"], "center_nm": [3, 0], "radius_nm": 4,
				"seconds": 60, "max_speed_kn": 2, "scene_marker": "liferafts", "text": "Keep Mercy at the pier for 60 s"}],
			"loss": [{"id": "deadline", "type": "time_elapsed", "seconds": 3600, "text": "The watch ended"}]}}


func _load(scenario: Dictionary) -> Simulation:
	var path := _scratch.path_join("mission.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(scenario))
	file.close()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SimClock.set_paused(true)
	return sim


func test_no_shipped_mission_has_the_retired_id() -> void:
	assert_true(not FileAccess.file_exists(RETIRED_PATH))
	for entry: Dictionary in ScenarioIndex.list_all():
		assert_true(str(entry["id"]) != RETIRED_ID)


func test_a_station_task_written_with_retired_options_is_read_without_them() -> void:
	var mission := _retired_mission()
	var task: Dictionary = mission.objectives.victory[0]
	assert_eq(MissionObjective.problem(task), "")
	assert_eq(ScenarioWorkshop.validate(mission.duplicate(true)), "", "an older mission file is still a valid mission")
	var exported: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(mission.duplicate(true))))
	assert_eq(ScenarioWorkshop.validate(exported), "")
	var o := MissionObjective.from_dict(task)
	assert_eq(o.kind, MissionObjective.Kind.HOLD_AREA)
	assert_eq(o.chart_label, "Pier")
	assert_true(not ("max_speed_kn" in o) and not ("scene_marker" in o), "the options themselves are gone")
	# Whatever an old file put in them, they are not policed: the keys are simply not read.
	for value in [-1, "slow", null]:
		task["max_speed_kn"] = value
		assert_eq(MissionObjective.problem(task), "")
	var reach := {"id": "gate", "type": "reach_area", "center_nm": [1, 1], "max_speed_kn": 2, "scene_marker": "liferafts"}
	assert_eq(MissionObjective.problem(reach), "")
	# An event that revised the retired limit changes nothing and does not restart the hold.
	var um := UnitManager.new()
	var ship := Unit.new()
	ship.spec = PlatformSpec.new()
	ship.faction = "BLUE"
	ship.callsign = "Mercy"
	ship.position = Vector2(3, 0)
	ship.speed_kn = 10.0
	um.add_unit(ship)
	var mm := MissionManager.new()
	mm.unit_manager = um
	mm.configure(_retired_mission())
	mm.tick(0)
	mm.tick(30)
	assert_eq(mm.objective("pier").held_seconds, 30.0, "a ship under way holds the station: there is no limit to break")
	mm.apply_update({"update": {"pier": {"max_speed_kn": 0}}}, 30)
	assert_eq(mm.objective("pier").held_seconds, 30.0)
	mm.tick(60)
	assert_eq(mm.result, MissionManager.Result.VICTORY)
	mm.free()
	um.free()


func test_a_log_entry_for_a_retired_mission_leaves_the_desk_and_the_campaigns_working() -> void:
	_begin()
	var campaigns := CampaignBook.load_all()
	assert_true(not campaigns.is_empty())
	var before := []
	for c: Dictionary in campaigns:
		before.append(CampaignBook.progress(c, CommanderLog.load_all()))
	assert_true(not CommanderLog.record(RETIRED_ID, "VICTORY", 88, "2026-11-30").is_empty())
	var log := CommanderLog.load_all()
	assert_eq(int(log[RETIRED_ID]["best_percent"]), 88, "the record itself is kept")
	assert_true(CampaignBook.find(RETIRED_ID, log).is_empty(), "it belongs to no campaign")
	for i in campaigns.size():
		assert_eq(CampaignBook.progress(campaigns[i], log), before[i], "and counts towards none")
		for step: Dictionary in CampaignBook.steps(campaigns[i], log):
			assert_true(str(step["id"]) != RETIRED_ID)
	var menu := ScenarioMenu.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	for shelf: String in menu._filters:
		menu._set_era(shelf)
		assert_true(menu._entries.all(func(e: Dictionary) -> bool: return str(e["id"]) != RETIRED_ID), shelf)
	# Coming back from a restored engagement of the retired mission: its path is on no shelf, so the
	# desk stays where it was with a mission of its own selected.
	menu._set_era("operations")
	var shown := menu._entries.size()
	menu.refresh(RETIRED_PATH, true)
	assert_eq(menu._era, "operations")
	assert_eq(menu._entries.size(), shown)
	assert_true(not menu._selected_path().is_empty() and menu._selected_path() != RETIRED_PATH)
	assert_true(not menu._play.disabled)
	menu.free()
	_end()


func test_a_saved_engagement_of_a_retired_mission_is_listed_and_continues() -> void:
	_begin()
	var sim := _load(_retired_mission())
	# As the save recorded it: the mission file it was started from, which no longer ships.
	sim.scenario_path = RETIRED_PATH
	SimClock.advance(30.0)
	var pier := sim.mission_manager.objective("pier")
	var earned := pier.held_seconds
	assert_true(earned > 29.0 and earned <= 30.0, "Mercy has been on station under way since the first tick")
	var snapshot := sim.capture_snapshot()
	assert_true((snapshot.get("errors", []) as Array).is_empty())
	var header := {"serial": SaveGame.next_serial(), "label": "Harbour", "kind": "manual", "scenario_name": sim.scenario_name,
		"scenario_id": RETIRED_ID, "sim_time": SimClock.sim_time, "clock_text": SimClock.datetime_string(),
		"elapsed_text": Geo.format_duration(SimClock.sim_time), "created_unix": 1, "version": SimSnapshot.VERSION, "note": ""}
	var path := SaveGame.slot_path("harbour")
	assert_eq(SaveGame.write(path, header, {"simulation": snapshot}), "")
	sim.free()
	var listed := SaveGame.list_saves()
	assert_eq(listed.size(), 1)
	assert_eq(str(listed[0]["scenario_id"]), RETIRED_ID)
	var dialog := SavedEngagements.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dialog)
	dialog.open(false)
	assert_eq(dialog._list.get_root().get_child_count(), 1)
	assert_eq(dialog._list.get_root().get_child(0).get_text(1), "Harbour Watch")
	assert_true(not dialog._load.disabled, "the save of a retired mission can still be loaded")
	assert_true(dialog._detail.text.contains("Harbour Watch"))
	dialog.free()
	var back := SaveGame.read(path)
	assert_eq(back.get("error", "?"), "")
	var restored := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(restored)
	assert_eq(restored.restore_snapshot(back["payload"]["simulation"]), "")
	assert_eq(restored.scenario_path, RETIRED_PATH)
	assert_eq(restored.scenario_name, "Harbour Watch")
	assert_eq(restored.unit_manager.units.size(), 2)
	pier = restored.mission_manager.objective("pier")
	assert_eq(pier.held_seconds, earned, "the hold resumes from the time it had earned")
	SimClock.advance(60.0 - earned - 0.25)
	assert_eq(restored.mission_manager.result, MissionManager.Result.RUNNING)
	SimClock.advance(0.25)
	assert_eq(restored.mission_manager.result, MissionManager.Result.VICTORY, "and the engagement plays to its end")
	restored.free()
	_end()


## One of the player's own missions as an older build saved it: Harbour Watch with a trainer that
## no longer ships placed beside the two real hulls.
func _mission_with_removed_craft() -> Dictionary:
	var mission := _retired_mission()
	mission["id"] = "custom_kite_sound"
	mission["name"] = "Kite Sound"
	mission["units"].append({"platform": "ex_air_swiftwing", "callsign": "Swift 1", "faction": "BLUE", "position_nm": [-5, 2], "heading_deg": 20, "speed_kn": 145})
	return mission


func _write(name: String, scenario: Dictionary) -> String:
	var path := _scratch.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(scenario))
	file.close()
	return path


## Whatever places the platform, the mission is refused by name: a unit, an air-wing entry, a
## scheduled arrival or one draw of an event. Nothing else about a mission is a reason.
func test_a_mission_that_places_a_removed_craft_is_refused_with_the_reason() -> void:
	_begin()
	assert_eq(ScenarioLoader.refusal(_retired_mission()), "")
	assert_eq(ScenarioLoader.refusal({}), "")
	assert_eq(ScenarioLoader.refusal(_mission_with_removed_craft()), "Mission uses platform 'ex_air_swiftwing' (Swift 1), which this build does not have")
	var wing := _retired_mission()
	wing["units"][1]["air_wing"] = [{"platform": "usn_helo_mh60r", "count": 1}, {"platform": "ex_air_petrel", "count": 2}]
	assert_eq(ScenarioLoader.refusal(wing), "Mission uses platform 'ex_air_petrel' (San Antonio air wing), which this build does not have")
	wing["units"][1]["air_wing"].remove_at(1)
	assert_eq(ScenarioLoader.refusal(wing), "", "a real helicopter aboard is no reason")
	var late := {"platform": "ex_cutter_breakwater", "callsign": "Breakwater", "faction": "BLUE", "position_nm": [4, 4]}
	var wave := _retired_mission()
	wave["events"] = [{"id": "relief", "at_s": 600, "reinforcements": [late]}]
	assert_true(ScenarioLoader.refusal(wave).contains("'ex_cutter_breakwater' (Breakwater)"))
	var draw := _retired_mission()
	draw["events"] = [{"id": "relief", "at_s": 600, "variants": [{"weight": 1}, {"weight": 1, "reinforcements": [late]}]}]
	assert_true(ScenarioLoader.refusal(draw).contains("'ex_cutter_breakwater' (Breakwater)"))
	# Every mission that ships can be started.
	for entry: Dictionary in ScenarioIndex.list_all():
		if not entry["custom"]:
			assert_eq(ScenarioLoader.file_refusal(str(entry["path"])), "", str(entry["id"]))
	# A file that is not a mission at all is not this check's to report.
	assert_eq(ScenarioLoader.refusal({"units": "none", "events": [3, {"reinforcements": 7, "variants": "x"}]}), "")
	assert_eq(ScenarioLoader.file_refusal(_scratch.path_join("no_such_mission.json")), "")
	assert_eq(ScenarioLoader.file_refusal(_write("kite_sound.json", _mission_with_removed_craft())), ScenarioLoader.refusal(_mission_with_removed_craft()))
	# The simulation itself refuses, before it touches the engagement it holds.
	var sim := _load(_retired_mission())
	SimClock.advance(5.0)
	var path := _write("kite_sound.json", _mission_with_removed_craft())
	expect_engine_error("Mission uses platform 'ex_air_swiftwing' (Swift 1), which this build does not have")
	assert_true(not sim.load_scenario(path))
	assert_eq(sim.scenario_name, "Harbour Watch")
	assert_eq(sim.unit_manager.units.size(), 2)
	assert_eq(SimClock.sim_time, 5.0)
	sim.free()
	_end()


## The desk lists the mission, since it is the player's and can be put right, but does not offer to
## start it: ACCEPT is off with the reason beside it and in the orders, and EDIT COPY still opens it.
func test_the_desk_will_not_start_a_mission_that_places_a_removed_craft() -> void:
	_begin()
	var menu := ScenarioMenu.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	# Two files stand in for the player's library, whatever the developer's own holds.
	var shipped := menu._all_entries.filter(func(e: Dictionary) -> bool: return not e["custom"])
	var kept: Dictionary = shipped[0].duplicate()
	kept.merge({"custom": true, "id": "custom_kite_sound", "name": "Kite Sound", "collection": "custom",
		"path": _write("kite_sound.json", _mission_with_removed_craft())}, true)
	var sound: Dictionary = shipped[0].duplicate()
	sound.merge({"custom": true, "id": RETIRED_ID, "name": "Harbour Watch", "collection": "custom",
		"path": _write("harbour_watch.json", _retired_mission())}, true)
	menu._all_entries = shipped + [kept, sound]
	menu._set_era("custom")
	assert_eq(menu._entries.map(func(e: Dictionary) -> String: return e["name"]), ["Harbour Watch", "Kite Sound"])
	var chosen := []
	var copied := []
	menu.scenario_chosen.connect(func(path: String) -> void: chosen.append(path))
	menu.edit_copy_requested.connect(func(path: String) -> void: copied.append(path))
	menu._list.select(1)
	menu._on_selected(1)
	assert_eq(menu._selected_path(), kept["path"])
	assert_true(menu._play.disabled, "ACCEPT is off")
	assert_eq(menu._play_reason.text, ScenarioMenu.REFUSED_REASON)
	assert_eq(menu._play.tooltip_text, ScenarioMenu.REFUSED_REASON)
	assert_true(menu._detail.text.contains("Mission uses platform 'ex_air_swiftwing' (Swift 1), which this build does not have"), menu._detail.text)
	assert_true(menu._detail.text.contains("EDIT COPY"))
	menu._play.pressed.emit()
	menu._list.item_activated.emit(1)
	assert_eq(chosen, [], "neither the button nor Enter on the row starts it")
	assert_true(not menu._edit_copy.disabled, "it can still be opened as a draft")
	menu._edit_copy.pressed.emit()
	assert_eq(copied, [kept["path"]])
	# The mission beside it is unaffected, and going back and forth leaves no reason behind.
	menu._list.select(0)
	menu._on_selected(0)
	assert_true(not menu._play.disabled and not menu._edit_copy.disabled)
	assert_eq(menu._play_reason.text, "")
	assert_true(not menu._detail.text.contains("does not have"))
	menu._play.pressed.emit()
	assert_eq(chosen, [sound["path"]])
	menu.free()
	_end()


## Past the desk, Main refuses as well, whoever asks: the engagement that is running is not
## autosaved, replaced or even paused, no briefing opens, and the reason is said where the
## commander is looking.
func test_starting_a_mission_that_places_a_removed_craft_leaves_the_running_engagement_untouched() -> void:
	_begin()
	var speeds := SimClock.speeds()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main._apply_options(GameOptions.normal(), false, false)
	main.simulation.seed_override = 2
	var running := _write("harbour_watch.json", _retired_mission())
	assert_true(main.start_scenario(running), "a mission of real hulls starts")
	main._on_briefing_start()
	SimClock.set_paused(false)
	SimClock.advance(10.0)
	var units := main.simulation.unit_manager.units.duplicate()
	assert_eq(units.size(), 2)
	var path := _write("kite_sound.json", _mission_with_removed_craft())
	var reason := "Mission uses platform 'ex_air_swiftwing' (Swift 1), which this build does not have"
	assert_true(not main.start_scenario(path), "refused")
	assert_eq(main.simulation.scenario_path, running)
	assert_eq(main.simulation.scenario_name, "Harbour Watch")
	assert_eq(main.simulation.unit_manager.units, units, "the same two hulls, not a reload")
	assert_eq(SimClock.sim_time, 10.0)
	assert_true(not SimClock.paused, "the watch goes on")
	assert_true(main._command_taken)
	assert_true(main.radio.last_advice.contains(reason), main.radio.last_advice)
	assert_true(SaveGame.list_saves().is_empty(), "nothing was autosaved for a mission that never started")
	# From the desk: the question about abandoning the engagement is not even asked.
	main._show_menu()
	main.radio.last_advice = ""
	main._menu.scenario_chosen.emit(path)
	assert_true(ConfirmDiscard.asking(main) == null)
	assert_true(main._menu.visible and not main._briefing.visible, "the desk stays up; no briefing for the old mission")
	assert_true(main._menu._play.disabled)
	assert_eq(main._menu._play_reason.text, ScenarioMenu.REFUSED_REASON)
	assert_true(main._menu._play.tooltip_text.contains(reason))
	assert_true(main.radio.last_advice.contains(reason))
	assert_eq(main.simulation.unit_manager.units, units)
	assert_eq(main.simulation.scenario_path, running)
	assert_true(SaveGame.list_saves().is_empty())
	# And from the editor's SAVE AND PLAY, should a draft ever get that far.
	main._editor.play_requested.emit(path)
	assert_true(ConfirmDiscard.asking(main) == null and not main._briefing.visible)
	assert_eq(main.simulation.unit_manager.units, units)
	main.free()
	SimClock.set_speeds(speeds)
	SimClock.set_speed_index(0)
	SimClock.set_paused(true)
	_end()


func test_unknown_equipment_is_refused_before_any_side_is_spawned() -> void:
	_begin()
	var invalid := _retired_mission()
	invalid.units[1].loadout = {"retired_round": 3}
	var why := ScenarioLoader.refusal(invalid)
	assert_true(why.contains("retired_round") and why.contains("San Antonio"), why)
	var aircraft := {"platform": "usn_helo_mh60r", "count": 1, "loadout": {"obsolete_stores": 1}}
	var arrival: Dictionary = _retired_mission().units[1]
	arrival.air_wing = [aircraft]
	assert_true(ScenarioLoader.refusal({"units": [arrival]}).contains("obsolete_stores"))
	for event in [{"reinforcements": [arrival]}, {"variants": [{}, {"reinforcements": [arrival]}]}]:
		var reason := ScenarioLoader.refusal({"events": [event]})
		assert_true(reason.contains("San Antonio") and reason.contains("obsolete_stores"), reason)
	arrival.air_wing = []
	arrival.aviation_stores = {"retired_stock": 2}
	assert_true(ScenarioLoader.refusal({"units": [arrival]}).contains("retired_stock"))
	var custom := _retired_mission()
	custom.units[1] = arrival
	assert_true(ScenarioWorkshop.validate(custom).contains("retired_stock"), "the editor catches obsolete stock before export")
	for value in ["bad", -1, 0.5]:
		arrival.aviation_stores = {"aim9x_family": value}
		assert_true(ScenarioLoader.refusal({"units": [arrival]}).contains("aim9x_family"))
	arrival.aviation_stores = {"aim9x_family": 2}
	assert_eq(ScenarioLoader.refusal({"units": [arrival]}), "", "an alias with a replacement still resolves")
	arrival.aviation_stores = {}
	arrival.loadout = {}
	assert_eq(ScenarioLoader.refusal({"units": [arrival]}), "", "empty fit remains a valid choice")
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var before := main.simulation.unit_manager.units.duplicate()
	var path := _write("bad_fit.json", invalid)
	assert_true(not main.start_scenario(path))
	assert_eq(main.simulation.unit_manager.units, before)
	assert_true(main.radio.last_advice.contains("retired_round"))
	main.free()
	_end()


func test_restart_after_loading_a_save_uses_the_embedded_mission_if_the_file_is_gone() -> void:
	_begin()
	var source := _load(_retired_mission())
	source.scenario_path = RETIRED_PATH
	SimClock.advance(20.0)
	var payload := {"simulation": source.capture_snapshot(), "presentation": {}}
	source.free()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	assert_eq(main._install_engagement(payload), "")
	assert_eq(SimClock.sim_time, 20.0)
	assert_true(main.simulation.mission_manager.objective("pier").held_seconds > 0)
	var old: Unit = main.simulation.unit_manager.units[0]
	main.restart_scenario()
	assert_eq(main.simulation.scenario_name, "Harbour Watch")
	assert_eq(main.simulation.scenario_path, RETIRED_PATH)
	assert_eq(SimClock.sim_time, 0.0)
	assert_true(main.simulation.unit_manager.units[0] != old)
	assert_true(not main._command_taken and main._briefing.visible and SimClock.paused)
	assert_eq(main.simulation.mission_manager.objective("pier").held_seconds, 0.0)
	assert_true(not FileAccess.file_exists(RETIRED_PATH))
	main.free()
	_end()


func test_bad_briefing_or_nested_condition_is_refused_before_leaving_the_desk() -> void:
	_begin()
	for field in ["forces", "description", "commander_intent", "theatre"]:
		var malformed := _retired_mission()
		malformed[field] = {}
		assert_true(ScenarioLoader.refusal(malformed).contains(field), field + " must be text before the game starts")
		assert_true(ScenarioWorkshop.structural_problem(malformed).contains(field))
	var invalid := _retired_mission()
	invalid.objectives.victory = [{"id": "nested", "type": "all", "of": [{"type": "survive"}]}]
	assert_true(ScenarioLoader.refusal(invalid).contains("survive"))
	assert_true(ScenarioWorkshop.structural_problem(invalid).contains("survive"))
	invalid.objectives.victory[0].of = [{"type": "time_elapsed", "seconds": 50}]
	assert_eq(ScenarioLoader.refusal(invalid), "")
	invalid.objectives.victory[0].of[0]["center_nm"] = [5]
	assert_true(not ScenarioLoader.refusal(invalid).is_empty(), "malformed position in a nested task")
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var before := main.simulation.unit_manager.units.duplicate()
	for broken in [invalid, {"forces": {}}, {"operation_plan": [{}]}, {"first_orders": 7}]:
		assert_true(not main.start_scenario(_write("bad_brief.json", broken)))
		assert_true(not main.start_scenario("", broken))
		assert_eq(main.simulation.unit_manager.units, before)
	main.free()
	_end()
