extends TestCase
## Campaign starts are prepared once on the desk and carried in a saved engagement.
## Only an exact returning hull inherits an earlier result.

const FIRST := "aegis_bastion"
const SECOND := "pacific_02_taiwan_strait"
const SHIP := "USS Jack H. Lucas (DDG 125)"
const CLASS_ID := "usn_ddg_burke_iii"
const OP := "res://data/scenarios/%s.json"


func _ship(sim: Simulation, callsign: String = SHIP) -> Unit:
	for u: Unit in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func test_campaign_carryover_is_optional_and_repeatable_from_the_briefing() -> void:
	var previous_log := CommanderLog.path_override
	var previous_settings := UserSettings.path
	var previous_writable := UserSettings.writable
	CommanderLog.path_override = ScenarioIndex.user_root() + ".test-log"
	UserSettings.path = ScenarioIndex.user_root() + ".test-prefs"
	UserSettings.writable = true
	var file := FileAccess.open(CommanderLog.path(), FileAccess.WRITE)
	file.store_string(JSON.stringify({FIRST: {"result": "VICTORY", "best_percent": 75,
		"campaign_force": {SHIP: {"platform": CLASS_ID, "hull": 0.4, "systems": {"sensors": 0.25}}}}}))
	file.close()
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	var menu := main._menu
	menu._open_briefing("campaigns", OP % SECOND)
	assert_eq(Damage.health_fraction(_ship(main.simulation)), 1.0, "off by default")
	main._show_menu()
	var toggle := menu.find_child("CarryLosses", true, false) as BaseButton
	assert_true(toggle != null and toggle.visible, "carryover control on the campaign shelf")
	if toggle != null:
		toggle.button_pressed = true
		assert_true(menu._detail.get_parsed_text().contains(SHIP))
		menu._on_play()
		var u := _ship(main.simulation)
		assert_near(Damage.health_fraction(u), 0.4, 0.00001)
		assert_near(u.component("sensors"), 0.25, 0.00001)
		assert_eq(main.simulation.mission_manager.assessment()["force"], 20.0, "inherited damage was charged last time")
		assert_true(main._briefing._body.get_parsed_text().contains(SHIP))
		u.health *= 0.75
		var payload := {"simulation": main.simulation.capture_snapshot(), "presentation": {}}
		CommanderLog.clear()
		assert_eq(main._install_engagement(payload), "")
		assert_near(Damage.health_fraction(_ship(main.simulation)), 0.3, 0.00001)
		assert_true(main.simulation.mission_manager.assessment()["force"] < 20.0)
		main.restart_scenario()
		assert_near(Damage.health_fraction(_ship(main.simulation)), 0.4, 0.00001, "restart keeps accepted roster")
		main._show_menu()
		menu._open_briefing("operations", OP % SECOND)
		assert_true(not toggle.visible)
		assert_true(not main.simulation.scenario.has("campaign_start"))
		assert_eq(Damage.health_fraction(_ship(main.simulation)), 1.0)
	main.free()
	CommanderLog.clear()
	if FileAccess.file_exists(UserSettings.path):
		DirAccess.remove_absolute(UserSettings.path)
	UserSettings.writable = previous_writable
	UserSettings.path = previous_settings
	CommanderLog.path_override = previous_log
	SimClock.set_paused(true)


func test_the_latest_qualifying_campaign_win_is_independent_of_the_high_score() -> void:
	var previous := CommanderLog.path_override
	CommanderLog.path_override = ScenarioIndex.user_root() + ".campaign-replay"
	var path := OP % FIRST
	var fresh := ScenarioLoader.load_file(path)
	var sc := CampaignForce.prepare(path, fresh.duplicate(true), {})
	var sim := Simulation.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sim)
	assert_true(sim.load_scenario(path, sc))
	var ship := _ship(sim)
	ship.alive = false
	var units := sim.unit_manager.units
	var sunk: Variant = CampaignForce.outgoing(path, sc, units, "VICTORY", 94)
	assert_eq(sunk.keys(), [SHIP], "only the returning ship is relevant")
	assert_eq(sunk[SHIP].hull, 0.0)
	assert_eq(CampaignForce.outgoing(path, fresh, units, "VICTORY", 99), null)
	assert_eq(CampaignForce.outgoing("user://copy.json", sc, units, "VICTORY", 99), null)
	assert_eq(CampaignForce.outgoing(path, sc, units, "VICTORY", 59), null)
	assert_eq(CampaignForce.outgoing(path, sc, units, "DEFEAT", 92), null)
	CommanderLog.record(FIRST, "VICTORY", 94, "2026-12-11", sunk)
	CommanderLog.record(FIRST, "DEFEAT", 8, "2026-12-12")
	CommanderLog.record(FIRST, "VICTORY", 95, "2026-12-13")
	var later := OP % SECOND
	var next := CampaignForce.prepare(later, ScenarioLoader.load_file(later), CommanderLog.load_all())
	assert_eq(next.units.size() + 1, ScenarioLoader.load_file(later).units.size())
	assert_true(not next.units.any(func(u: Dictionary) -> bool: return u.callsign == SHIP))
	assert_true(CampaignForce.summary(next.campaign_start.changes).contains("was lost"))
	assert_true(not str(next.first_orders).contains("Jack H. Lucas"), "the orders must not rely on a lost escort")
	assert_true(not next.description.contains("Jack H. Lucas"))
	assert_true(not next.forces.contains("Flight III"), "the briefed force reflects the loss")
	ship.alive = true
	ship.health = ship.spec.health * 0.51
	ship.components.sensors = 0.5
	ship.components.propulsion = 0.55
	var damaged: Variant = CampaignForce.outgoing(path, sc, units, "VICTORY", 60)
	assert_eq(damaged[SHIP].hull, 1.0, "minor hull damage is repaired")
	assert_eq(damaged[SHIP].systems, {"sensors": 0.5}, "the boundary is inclusive")
	var attempt := CommanderLog.record(FIRST, "VICTORY", 60, "2026-12-14", damaged)
	assert_eq(attempt.best_percent, 95)
	assert_true(not attempt.improved and attempt.carry_note.contains("sensors"))
	next = CampaignForce.prepare(later, ScenarioLoader.load_file(later), CommanderLog.load_all())
	assert_true(sim.load_scenario(later, next))
	assert_eq(_ship(sim).component("sensors"), 0.5)
	assert_eq(_ship(sim).component("propulsion"), 1.0)
	assert_eq(Damage.health_fraction(_ship(sim)), 1.0)
	CommanderLog.clear()
	CommanderLog.path_override = previous
	SimClock.set_paused(true)
	sim.free()


func test_matching_is_by_campaign_callsign_platform_and_side() -> void:
	var log := {FIRST: {"result": "VICTORY", "best_percent": 61,
		"campaign_force": {SHIP: {"platform": CLASS_ID, "hull": 0.0}}}}
	var path := OP % SECOND
	var scenario := ScenarioLoader.load_file(path)
	var before: int = scenario.units.size()
	for u in scenario.units:
		if u.callsign == SHIP:
			u.callsign = "Different name"
	assert_eq(CampaignForce.prepare(path, scenario, log).units.size(), before)
	for field in ["platform", "faction"]:
		var altered := ScenarioLoader.load_file(path)
		for u in altered.units:
			if u.callsign == SHIP:
				u[field] = "RED"
		assert_eq(CampaignForce.prepare(path, altered, log).units.size(), before)
	var other := ScenarioLoader.load_file(path)
	other.id = "cold_war_03_carrier"
	assert_eq(CampaignForce.prepare(OP % other.id, other, log).units.size(), before, "another campaign")
	assert_true(not CampaignForce.prepare("user://copy.json", ScenarioLoader.load_file(path), log).has("campaign_start"))
	assert_eq(CampaignForce.clean({SHIP: {"platform": CLASS_ID, "hull": "bad"}, "bad": 1}), {})


func test_the_second_campaign_also_preserves_a_returning_hull() -> void:
	var returning := "USS Spruance (DD 963)"
	var log := {"cold_war_01_convoy": {"result": "VICTORY", "best_percent": 60},
		"cold_war_02_barrier": {"result": "VICTORY", "best_percent": 73,
			"campaign_force": {returning: {"platform": "cw90_spruance", "hull": 0.5}}}}
	var path := OP % "cold_war_03_carrier"
	var prepared := CampaignForce.prepare(path, ScenarioLoader.load_file(path), log)
	assert_eq(prepared.campaign_start.changes[returning].hull, 0.5)
	assert_eq(ScenarioLoader.refusal(prepared), "")
