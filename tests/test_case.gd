class_name TestCase
extends RefCounted
## Minimal assertion base for headless tests. Methods named test_* are run by run_tests.gd.

var failures: Array[String] = []
var expected_engine_errors: Array[String] = []


func expect_engine_error(message: String) -> void:
	expected_engine_errors.append(message)


func assert_true(cond: bool, msg := "") -> void:
	if not cond:
		failures.append("assert_true: %s" % msg)


func assert_eq(a, b, msg := "") -> void:
	if a != b:
		failures.append("assert_eq: %s != %s %s" % [a, b, msg])


func assert_near(a: float, b: float, tol := 1e-4, msg := "") -> void:
	if absf(a - b) > tol:
		failures.append("assert_near: %s vs %s (tol %s) %s" % [a, b, tol, msg])


## What the plot learns when a lookout reports a contact gone down, through the same method the
## sensor cycle uses. For tests whose plots are made by hand, with no sensors to look.
static func see_destroyed(t: Track, now := 0.0) -> void:
	var tm := TrackManager.new()
	tm.enter_assessment(t.owner_faction, t, "destroyed", "lookout", "Lookout", "high", "seen to go down", now)
	tm.free()


## Records on the plot that a round of the side's own was fired at a contact and is due at `at`, as
## TrackManager.on_weapon_fired does at a launch. For tests that report the hit by hand.
static func round_due(t: Track, weapon: String, at: float) -> void:
	t.attack_launch_s = at - 60.0
	t.attack_first_due_s = at
	t.attack_due_s = at
	t.attack_rounds = 1
	t.attack_weapon = weapon


## Stands in for a lookout with every contact under attack in sight: a live one held now is looked at
## again, a sunk one is reported.
static func keep_attacked_in_sight(um: UnitManager, now: float) -> void:
	for u in um.units:
		var t := u.attack_track
		if t == null or t.truth == null or t.status != Track.Status.ACTIVE or t.confirmed_destroyed:
			continue
		if t.truth.alive:
			t.last_seen_time = now
		else:
			see_destroyed(t, now)


## Lets whoever is placed to notice what has just happened do so now, without running the clock on.
static func notice(sim: Simulation) -> void:
	sim.sensor_manager._effects_pass(SimClock.sim_time)


## Puts a ship of the player's side four miles from a unit, with a lookout who can see it.
static func put_lookout_by(sim: Simulation, u: Unit) -> Unit:
	for own: Unit in sim.unit_manager.get_engageable_units(sim.player_faction):
		if own.spec.domain == "surface" and own.datalink_connected():
			own.position = u.position + Vector2(4, 0)
			return own
	return null


## A private, editable chart with an airfield, three aircraft and named stations.
static func coastal_mission() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/coastal_mission.json"))


## Position checks need the actual placements. Objectives can also name a
## flight before it takes off. Only explicit callsigns are stable, and an
## unnamed detachment still occupies space at its host.
static func _chart_rows(placements: Array, targets: bool) -> Array:
	var rows := placements.duplicate()
	if not targets:
		return rows
	for host: Dictionary in placements:
		if not host.has("air_wing"):
			continue
		var base := DataDB.platform(host.get("platform", ""))
		if base == null:
			continue
		var room := base.aircraft_capacity
		for entry: Dictionary in host.air_wing:
			if room <= 0:
				break
			if not base.can_operate(DataDB.platform(entry.get("platform", ""))):
				continue
			for name in ScenarioLoader.flight_names(entry, room):
				rows.append({"callsign": name, "platform": entry.platform,
						"faction": host.faction, "home": host.callsign})
			room -= clampi(int(entry.get("count", 1)), 0, room)
	return rows


## Check every opening and scheduled position, including mutually exclusive event variants.
## Only names shared by every option can support an unconditional objective.
static func authored_units(sc: Dictionary, guaranteed_only := false) -> Array:
	var roster := _chart_rows(sc.get("units", []), guaranteed_only)
	for event: Dictionary in sc.get("events", []):
		var base: Array = event.get("reinforcements", [])
		var options: Array = event.get("variants", [])
		if options.is_empty():
			roster.append_array(_chart_rows(base, guaranteed_only))
			continue
		var common := _chart_rows(options[0].get("reinforcements", base), true) if guaranteed_only else []
		for option: Dictionary in options:
			var arrivals: Array = option.get("reinforcements", base)
			if not guaranteed_only:
				roster.append_array(arrivals)
				continue
			var names := {}
			for row: Dictionary in _chart_rows(arrivals, true):
				names[row["callsign"]] = row["faction"]
			common = common.filter(func(row: Dictionary) -> bool:
				return names.get(row["callsign"]) == row["faction"])
		if guaranteed_only:
			roster.append_array(common)
	return roster
