extends TestCase

const Plans := preload("res://scripts/simulation/battle_plans.gd")


func test_every_objective_and_region_generates_exportable_and_playable_orders() -> void:
	for goal in Plans.GOALS.size():
		for region in 4:
			var doc := Plans.build({"goal": goal, "region": region, "coasts": true, "blue": region, "red": 3 - region, "year": 1990 if region % 2 else 2027, "seed": 412})
			assert_true(not doc.is_empty(), "valid plan %d / %d" % [goal, region])
			if doc.is_empty():
				continue
			assert_eq(ScenarioWorkshop.validate(doc), "", doc.name)
			var saved: Dictionary = JSON.parse_string(JSON.stringify(ScenarioWorkshop.export_scenario(doc)))
			assert_eq(ScenarioWorkshop.validate(saved), "", doc.name + " after export")
			assert_eq(saved.objectives.victory.size(), 1)
			assert_eq(saved.objectives.victory[0].type, ["force_destroyed", "unit_lost", "reach_area", "time_elapsed"][goal])
			assert_eq(saved.objectives.loss.size(), 2 if goal == Plans.Goal.PASSAGE else 1)


func test_reusing_the_seed_repeats_the_roster_without_sharing_mutable_orders() -> void:
	var settings := {"seed": 947, "blue": 3, "red": 1, "weather": 2, "goal": Plans.Goal.PASSAGE, "hour": 3, "minutes": 30}
	var first := Plans.build(settings)
	var second := Plans.build(settings)
	assert_eq(first, second)
	assert_eq(first.objectives.victory[0].callsigns, ["BLUE 01"])
	assert_eq(first.objectives.loss[-1].seconds, Plans.PASSAGE_MIN * 60)
	assert_eq(first.environment.sea_state, 5)
	assert_true(first.start_time_utc.ends_with("23:00:00"))
	first.units[0].callsign = "No longer the original"
	assert_eq(second.units[0].callsign, "BLUE 01")
	settings.seed = 948
	assert_true(second.units != Plans.build(settings).units)


func test_copy_and_battle_plan_cancel_preserve_the_active_mission() -> void:
	var main: Main = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var original := main.simulation.scenario_path
	main._edit_copy("res://data/scenarios/northern_passage.json")
	var draft := main._editor.scenario.duplicate(true)
	assert_true(main._editor.visible and main._editor.opened_path().is_empty())
	assert_true(str(draft.id).begins_with("custom_copy_"))
	assert_eq(ScenarioLoader.load_file("res://data/scenarios/northern_passage.json").id, "northern_passage")
	main._open_planner()
	assert_true(main._planner.visible and not main._editor.visible)
	main._close_planner()
	assert_true(main._editor.visible and main._editor.scenario == draft)
	main._open_draft(Plans.build({"goal": Plans.Goal.PASSAGE}), false)
	assert_eq(main._editor.scenario.objectives.victory[0].type, "reach_area")
	main._editor.undo()
	assert_eq(main._editor.scenario, draft)
	assert_eq(main.simulation.scenario_path, original)
	main.free()


func test_every_shipped_mission_can_be_copied_and_exported_without_touching_the_source() -> void:
	var main: Main = load("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var editor := main._editor
	for entry: Dictionary in ScenarioIndex.list_all():
		if entry.custom:
			continue
		var source := ScenarioLoader.load_file(entry.path)
		main._edit_copy(entry.path)
		assert_eq(editor.opened_path(), "", entry.id)
		var exported: Dictionary = JSON.parse_string(editor.to_json())
		assert_eq(exported.id, "custom_copy_" + str(entry.path).get_file().get_basename())
		assert_eq(editor.validate(exported), "", entry.id)
		assert_eq(exported.units.size(), source.units.size(), entry.id)
		assert_eq(exported.events.size(), source.get("events", []).size(), entry.id)
		assert_eq(ScenarioLoader.load_file(entry.path).id, entry.id)
	main.free()


func _open_plan(settings: Dictionary) -> Simulation:
	var path := "user://plan-test-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(ScenarioWorkshop.export_scenario(Plans.build(settings))))
	file.close()
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	sim.ai_plays_player = true
	assert_true(sim.load_scenario(path))
	DirAccess.remove_absolute(path)
	return sim


func test_default_fleet_action_plays_through_mutual_recognition_and_fire() -> void:
	var sim := _open_plan({"seed": 31})
	var identified := {}
	var fired := {}
	sim.track_manager.track_classified.connect(func(side: String, t: Track) -> void:
		if t.identity == "HOSTILE" and t.classification >= Track.Classification.CLASS_KNOWN:
			identified[side] = true)
	sim.weapon_manager.round_fired.connect(func(u: Unit, _spec: WeaponSpec, t: Track) -> void:
		if t != null and t.identity == "HOSTILE":
			fired[u.faction] = true)
	for side: String in ["BLUE", "RED"]:
		assert_true(sim.track_manager.get_tracks(side).is_empty(), "no sightings at setup")
	for minute in 60:
		SimClock.advance(60)
		if fired.size() == 2 and identified.size() == 2:
			break
	for side: String in ["BLUE", "RED"]:
		assert_true(identified.has(side), side + " recognizes a contact")
		assert_true(fired.has(side), side + " engages a hostile track")
	sim.free()


func test_breakthrough_passes_the_enemy_in_clear_water_on_every_chart() -> void:
	for region in 4:
		var sc := Plans.build({"goal": Plans.Goal.PASSAGE, "region": region, "coasts": true, "minutes": 15})
		var blue: Dictionary = sc.units[0]
		var red: Dictionary = sc.units[3]
		var task: Dictionary = sc.objectives.victory[0]
		var start := Vector2(blue.position_nm[0], blue.position_nm[1])
		var enemy := Vector2(red.position_nm[0], red.position_nm[1])
		var gate := Vector2(task.center_nm[0], task.center_nm[1])
		assert_near(start.distance_to(enemy), 64.0, 0.01)
		assert_true((gate - enemy).dot(start.direction_to(enemy)) > task.radius_nm)
		assert_eq(task.callsigns, ["BLUE 01"])
		assert_true(start.distance_to(gate) * 3600 / DataDB.platform(blue.platform).max_speed_kn < sc.objectives.loss[-1].seconds)
		Terrain.load_from(sc)
		assert_true(not Terrain.blocks_path(start, gate), "the entire transit clears the draft coast")
		Terrain.clear()


func test_short_hold_out_waits_for_a_live_opposing_plot_and_saves_the_start() -> void:
	var sim := _open_plan({"goal": Plans.Goal.ENDURANCE, "minutes": 15})
	var mission := sim.mission_manager
	var clock := mission.objective("endurance")
	mission.tick(1800)
	assert_eq(mission.result, MissionManager.Result.RUNNING, "no win by waiting alone")
	var enemy: Unit = sim.unit_manager.get_faction_units("RED")[0]
	var t := sim.track_manager.report_intel("BLUE", enemy, enemy.position, 1.0, 1800.0, "Report")
	t.identity = "HOSTILE"
	t.domain = "surface"
	mission.tick(1810)
	assert_true(not clock.complete and clock.held_since < 0.0, "a staff report cannot start the clock")
	t.reported = false
	t.bearing_only = false
	t.status = Track.Status.ACTIVE
	mission.tick(1820)
	assert_eq(clock.held_since, 1820.0)
	var snap := sim.capture_snapshot()
	assert_eq(sim.restore_snapshot(snap), "")
	clock = mission.objective("endurance")
	assert_eq(clock.held_since, 1820.0)
	mission.tick(2719.75)
	assert_eq(mission.result, MissionManager.Result.RUNNING)
	mission.tick(2720)
	assert_eq(mission.result, MissionManager.Result.VICTORY)
	sim.free()

func test_recognition_brief_is_independent_of_the_draw_and_excludes_shared_families() -> void:
	var a := Plans.build({"seed": 6, "blue": 2, "red": 2, "year": 1990})
	var b := Plans.build({"seed": 51, "year": 1990})
	assert_eq(a.recognition_affiliations, b.recognition_affiliations)
	for side: String in ["BLUE", "RED"]:
		var brief: Dictionary = a.recognition_affiliations[side]
		assert_true(not brief.has("cw90_nimitz") and not brief.has("cw90_f14a"))
		assert_eq(brief.usns_ah_mercy, "NEUTRAL")
		assert_eq(brief.cw90_slava, "HOSTILE" if side == "BLUE" else "FRIENDLY")
