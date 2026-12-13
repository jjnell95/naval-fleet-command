extends TestCase
## Equipment and craft are retired as well as missions. A saved engagement written while a unit
## still carried a since-removed field, or while the chart still had a since-removed kind of mark,
## must load and play: the field and the mark are dropped, everything else comes back.

const SCENARIO := "res://data/scenarios/training_missile_defence.json"
## The exercise craft and stores that no longer ship.
const RETIRED_PLATFORMS := ["ex_air_comet", "ex_air_manta", "ex_air_petrel", "ex_air_swiftwing", "ex_cutter_breakwater",
	"ex_ferry_kestrel_bay", "ex_flagship_meridian", "ex_hospital_solace", "ex_skiff_raptor", "ex_tender_lantern", "ex_tug_tideway"]
const RETIRED_STORES := ["ex_prism_guard", "ex_signal_dart", "ex_beacon_burst"]

var _save_root := ""
var _log_path := ""
var _clock_speeds: Array = []


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _open_main() -> Main:
	_save_root = SaveGame.root_override
	_log_path = CommanderLog.path_override
	_clock_speeds = SimClock.speeds()
	SaveGame.root_override = "user://test-retired-equipment-%d" % Time.get_ticks_usec()
	CommanderLog.path_override = SaveGame.root_override + "-log.json"
	var main: Main = preload("res://scenes/main/Main.tscn").instantiate()
	_root().add_child(main)
	main._apply_options(GameOptions.normal(), false, false)
	main.simulation.seed_override = 2
	main.start_scenario(SCENARIO)
	main._on_briefing_start()
	SimClock.set_paused(true)
	return main


func _close_main(main: Main) -> void:
	main.free()
	var dir := DirAccess.open(SaveGame.root_override)
	if dir != null:
		for file in dir.get_files():
			dir.remove(file)
		DirAccess.remove_absolute(SaveGame.root_override)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommanderLog.path()))
	SaveGame.root_override = _save_root
	CommanderLog.path_override = _log_path
	SimClock.set_speeds(_clock_speeds)
	SimClock.set_speed_index(0)
	SimClock.set_paused(true)


func test_the_retired_craft_and_stores_are_in_no_catalogue_scenario_or_order() -> void:
	for id: String in RETIRED_PLATFORMS:
		assert_true(DataDB.platform(id) == null, id)
		assert_true(not ResourceLoader.exists("res://assets/models/%s.glb" % id), id + " model")
	for id: String in RETIRED_STORES:
		assert_true(DataDB.weapon(id) == null, id)
		assert_true(not ResourceLoader.exists("res://assets/models/%s.glb" % id), id + " model")
	for p: PlatformSpec in DataDB.all_platforms():
		for id: String in RETIRED_STORES:
			assert_true(not p.weapon_loadout.has(id), "%s carries %s" % [p.id, id])
	for entry: Dictionary in ScenarioIndex.list_all():
		# The shipped missions only: a mission of the developer's own may well be a kept copy of
		# a removed one, which the desk lists and refuses to start (test_retired_missions.gd).
		if entry["custom"]:
			continue
		var text := FileAccess.get_file_as_string(str(entry["path"]))
		for id: String in RETIRED_PLATFORMS + RETIRED_STORES:
			assert_true(not text.contains(id), "%s names %s" % [entry["id"], id])
	assert_true(not Order.Type.has("ARM_PRISM_GUARD"))
	var unit := Unit.new()
	assert_true(not ("prism_guard_armed" in unit))
	assert_true(not ("signal_color" in WeaponSpec.new()))
	assert_true(not ("draft_m" in PlatformSpec.new()))


## A submarine's queued requests are saved with each order's type as a number, so retiring the
## shield order must not renumber the two orders that were added after it. Its number stays as a
## placeholder nothing can issue, and a request saved under any of the three numbers keeps its
## meaning.
func test_retiring_the_shield_order_leaves_every_saved_order_number_as_it_was() -> void:
	assert_eq(int(Order.Type.DESIGNATE), 44)
	assert_eq(int(Order.Type.RETIRED_45), 45, "the retired order's number is held, not reused")
	assert_eq(int(Order.Type.SET_REPAIR_PRIORITY), 46)
	assert_eq(int(Order.Type.WITHDRAW_SUB_ORDER), 47)
	assert_eq(Order.set_repair_priority("sensors").type, Order.Type.SET_REPAIR_PRIORITY)
	assert_eq(Order.withdraw_sub_order(3).type, Order.Type.WITHDRAW_SUB_ORDER)
	# Nothing builds the placeholder: every factory on Order returns a live order.
	for method: Dictionary in (Order as Script).get_script_method_list():
		assert_true(not str(method["name"]).to_lower().contains("prism"), str(method["name"]))
	var spec := PlatformSpec.new()
	spec.short_name = "SSN Test"
	spec.domain = "subsurface"
	spec.max_speed_kn = 30.0
	spec.max_depth_m = 400.0
	spec.health = 100.0
	var boat := Unit.new()
	boat.spec = spec
	boat.faction = "BLUE"
	boat.callsign = "Boat"
	boat.health = 100.0
	boat.depth_m = 150.0
	boat.comms_enabled = true
	# As a save made before this build wrote them: the bare numbers, no ticket and no label.
	boat.comms_pending.append({"type": 46, "repair_priority": "propulsion", "designation": "", "origin": "player"})
	boat.comms_pending.append({"type": 45, "designation": "", "origin": "player"})
	var orders := SubmarineComms.take_pending(boat)
	assert_eq(orders.size(), 2)
	assert_eq(orders[0].type, Order.Type.SET_REPAIR_PRIORITY, "a queued repair priority is still a repair priority")
	assert_eq(orders[0].repair_priority, "propulsion")
	assert_eq(orders[0].describe(), "REPAIR PRIORITY PROPULSION")
	assert_eq(orders[1].type, Order.Type.RETIRED_45)
	assert_eq(orders[1].describe(), "UNKNOWN")
	assert_true(UnitManager.can_accept_order(boat, orders[0]))
	assert_true(not UnitManager.can_accept_order(boat, orders[1]), "a queued shield order is declined on delivery")
	# The boat comes up to listen: the repair priority is delivered and the retired order refused,
	# without an error and without touching the boat.
	var um := UnitManager.new()
	_root().add_child(um)
	um.add_unit(boat)
	boat.depth_m = SubmarineComms.DEPTH_M
	um._deliver_submarine_orders(boat, orders)
	assert_eq(boat.repair_priority, "propulsion")
	assert_eq(boat.comms_note, "1 orders delivered · 1 no longer executable")
	um.free()


func test_a_saved_engagement_that_carries_the_shield_flag_loads_and_plays_on() -> void:
	var sim := Simulation.new()
	_root().add_child(sim)
	assert_true(sim.load_scenario(SCENARIO))
	SimClock.set_paused(true)
	SimClock.advance(20.0)
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(sim.capture_snapshot()))
	assert_true((snapshot.get("errors", []) as Array).is_empty())
	var count := sim.unit_manager.units.size()
	var saved_at := SimClock.sim_time
	sim.free()
	assert_true(count > 0)
	# As a build that had the shield wrote it: every unit recorded whether its shield was armed.
	for d: Dictionary in snapshot["units"]:
		assert_true(not d.has("prism_guard_armed"), "this build no longer writes the flag")
		d["prism_guard_armed"] = true
	var restored := Simulation.new()
	_root().add_child(restored)
	assert_eq(restored.restore_snapshot(snapshot), "")
	assert_eq(restored.unit_manager.units.size(), count)
	assert_eq(SimClock.sim_time, saved_at)
	for u: Unit in restored.unit_manager.units:
		assert_true(u.get("prism_guard_armed") == null, "the flag is not read back")
	SimClock.advance(30.0)
	assert_eq(SimClock.sim_time, saved_at + 30.0, "the engagement plays on")
	var again := restored.capture_snapshot()
	assert_true((again.get("errors", []) as Array).is_empty())
	for d: Dictionary in again["units"]:
		assert_true(not d.has("prism_guard_armed"), "and the next save is written without it")
	# A save that names a retired craft itself is refused with the reason, before anything changes.
	var foreign: Dictionary = bytes_to_var(var_to_bytes(again))
	foreign["units"][0]["spec"] = {"$p": "ex_air_swiftwing"}
	assert_eq(restored.restore_snapshot(foreign), "Saved engagement uses platform 'ex_air_swiftwing', which this build does not have")
	assert_eq(restored.unit_manager.units.size(), count)
	restored.free()


func test_a_chart_saved_with_a_signal_mark_restores_without_it() -> void:
	var marks := ChartAnnotations.new()
	assert_eq(marks.add_mark(Vector2(1, 2)), "M1")
	assert_eq(marks.add_circle(Vector2(5, 5), 10.0), "R1")
	marks.start_corridor(Vector2(0, 0))
	assert_eq(marks.end_corridor(Vector2(8, 0), 2.0), "C1")
	var saved := marks.to_dict()
	# As a build that had signal rounds wrote it: one signal between the mark and the circle.
	(saved["items"] as Array).insert(1, {"kind": "exercise_signal", "at": Vector2(3, 4), "signal_id": "ex_signal_dart",
		"color": Color(0.24, 0.94, 1.0), "label": "S1 Signal Dart"})
	saved["counters"]["exercise_signal"] = 1
	var back := ChartAnnotations.new()
	back.restore(saved)
	assert_eq(back.items, marks.items, "the marks the commander laid come back; the signal does not")
	assert_eq(back.add_mark(Vector2(9, 9)), "M2", "and the labels carry on from where they were")
	assert_eq(back.nearest(Vector2(3, 4), 0.5), -1, "nothing is left to pick where the signal was")
	assert_eq(back.to_dict()["counters"].keys(), marks.to_dict()["counters"].keys())


func test_an_engagement_file_from_before_the_removal_loads_on_the_command_screen() -> void:
	var main := _open_main()
	SimClock.advance(10.0)
	main.map.annotations.add_mark(Vector2(2, 3))
	main.map.annotations.add_circle(Vector2(-4, 1), 20.0)
	var laid: Array = main.map.annotations.items.duplicate(true)
	assert_eq(main.save_engagement("older", "manual", "Older build"), "")
	var path := SaveGame.slot_path("older")
	var file := SaveGame.read(path)
	assert_eq(file.get("error", "?"), "")
	var payload: Dictionary = file["payload"]
	for d: Dictionary in payload["simulation"]["units"]:
		d["prism_guard_armed"] = true
	var chart: Dictionary = payload["presentation"]["chart_marks"]
	(chart["items"] as Array).append({"kind": "exercise_signal", "at": Vector2(0, 0), "signal_id": "ex_beacon_burst",
		"color": Color(1.0, 0.65, 0.13), "label": "S1 Beacon Burst"})
	chart["counters"]["exercise_signal"] = 1
	# As a build that had Survey Relay wrote it: every engagement's screen record named a checkpoint
	# (empty outside that mission), and a checkpoint file named it in its header too.
	payload["presentation"]["survey_handoff_id"] = "0123456789abcdef0123456789abcdef"
	file["header"]["survey_handoff_id"] = "0123456789abcdef0123456789abcdef"
	assert_eq(SaveGame.write(path, file["header"], payload), "")
	main.map.annotations.clear()
	var units := main.simulation.unit_manager.units.size()
	SimClock.advance(5.0)
	assert_eq(main.load_engagement(path), "")
	assert_eq(main.simulation.unit_manager.units.size(), units)
	assert_eq(main.map.annotations.items, laid, "the chart has the marks that still exist")
	assert_eq(main.map.annotations.add_mark(Vector2(6, 6)), "M2")
	SimClock.advance(5.0)
	assert_eq(main.save_engagement("newer", "manual", "This build"), "", "and the engagement saves again")
	var newer := SaveGame.read(SaveGame.slot_path("newer"))
	assert_eq(newer.get("error", "?"), "")
	assert_true(not (newer["header"] as Dictionary).has("survey_handoff_id"), "the next save names no checkpoint")
	assert_true(not (newer["payload"]["presentation"] as Dictionary).has("survey_handoff_id"))
	_close_main(main)
