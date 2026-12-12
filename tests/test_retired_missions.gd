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
