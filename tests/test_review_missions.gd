extends TestCase
## Defects a review found by playing the operations through: a victory reported in the words of the
## opening orders, a defeat announced as an instruction, and empty raiders steaming back for more.

const SCENARIOS := "res://data/scenarios/"


func _sim(name: String) -> Simulation:
	var sim := Simulation.new()
	sim.seed_override = 2
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(SCENARIOS + name))
	SimClock.set_paused(true)
	return sim


func _win(mm: MissionManager) -> String:
	var said := [""]
	mm.mission_ended.connect(func(_result: String, summary: String) -> void: said[0] = summary)
	mm._finish(MissionManager.Result.VICTORY, mm._achievement())
	return said[0]


func test_every_operation_says_what_was_achieved_not_what_to_do() -> void:
	for file in DirAccess.get_files_at(SCENARIOS):
		if not file.ends_with(".json"):
			continue
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENARIOS + file))
		var mm := MissionManager.new()
		mm.configure(d)
		var line := _win(mm)
		assert_true(line == str(d["objectives"].get("victory_text", "")) and line.length() > 10, "%s has a result of its own" % file)
		assert_true(line != str(d["objectives"]["text"]), "%s does not end on its opening orders" % file)
		mm.free()


func test_a_players_own_mission_names_the_tasks_that_won_it() -> void:
	var mm := MissionManager.new()
	mm.configure({"objectives": {"text": "Hold the task group for 30 minutes.", "victory": [
		{"id": "a", "type": "time_elapsed", "seconds": 10, "text": "Hold for 30 minutes"},
		{"id": "b", "type": "time_elapsed", "seconds": 10, "text": "A bonus", "optional": true}], "loss": []}})
	mm.victory_objectives[0].complete = true
	assert_eq(_win(mm), "Task complete: Hold for 30 minutes")
	mm.free()


func test_no_loss_in_a_generated_battle_is_worded_as_an_order() -> void:
	var sc := ScenarioWorkshop.generate({"blue_ships": 1, "red_ships": 1, "blue_subs": 0, "red_subs": 0})
	var losses: Array = sc["objectives"]["loss"]
	assert_true(losses.any(func(o: Dictionary) -> bool: return o["id"] == "flagship_lost" and o["text"] == "Your flagship was lost"), str(losses))


func test_a_ship_with_empty_launchers_does_not_go_back_for_more() -> void:
	var asm := WeaponSpec.new()
	asm.id = "asm"
	asm.type = "asm"
	asm.target_types = PackedStringArray(["surface"])
	var u := Unit.new()
	u.spec = PlatformSpec.new()
	u.weapons = [asm] as Array[WeaponSpec]
	u.health = u.spec.health
	u.magazines[asm.id] = 0
	var t := Track.new()
	t.domain = "surface"
	var ai := AIController.new()
	var b := {}
	assert_true(ai._should_withdraw(u, b, [t]), "nothing left for what is there")
	assert_true(ai._should_withdraw(u, b, []), "and still nothing once it has dropped off the plot")
	u.magazines[asm.id] = 4
	assert_true(not ai._should_withdraw(u, b, []), "rearmed, she returns")
	u.magazines[asm.id] = 0
	assert_true(not ai._should_withdraw(u, {}, []), "a ship that never met anyone keeps her patrol")
	u.ai_posture = "breakout"
	var runner := {}
	ai._should_withdraw(u, runner, [t])
	assert_true(not ai._should_withdraw(u, runner, []), "a breakout is to get through, not to fight")
	ai.free()
