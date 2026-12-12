extends RefCounted
## Templates for the existing workshop. Every plan is a regular editable mission.
## The scenario owns the rolled roster, geography and rules, including after export.

enum Goal { FLEET_ACTION, FLAGSHIPS, PASSAGE, CONTROL, ENDURANCE }
const GOALS := ["Fleet action", "Flagship duel", "Breakthrough", "Sea control", "Hold out"]
const OBJECTIVES := [
	"Defeat the opposing force while keeping your flagship afloat.",
	"Win if the opposing flagship is lost. Lose if your own flagship is lost.",
	"Bring BLUE 01 through the marked gate before the deadline.",
	"Keep a numerical lead inside the circle for two minutes. A tie freezes the timer. Falling behind resets it.",
	"Keep BLUE 01 afloat until the clock runs out.",
]
const GROUPS := ["Surface patrol", "Mixed squadron", "Carrier group", "Fleet exercise"]
const FLEETS := [
	{"ships": 3, "subs": 0, "carriers": 0},
	{"ships": 6, "subs": 1, "carriers": 0},
	{"ships": 5, "subs": 0, "carriers": 1},
	{"ships": 10, "subs": 2, "carriers": 1},
]
const WEATHER := ["Clear", "Overcast", "Squall"]
const SKIES := [
	{"sea_state": 1, "wind_kn": 5, "visibility_nm": 30, "cloud_cover": 0.1, "rain_intensity": 0},
	{"sea_state": 3, "wind_kn": 14, "visibility_nm": 16, "cloud_cover": 0.75, "rain_intensity": 0},
	{"sea_state": 5, "wind_kn": 28, "visibility_nm": 6, "cloud_cover": 0.96, "rain_intensity": 0.72},
]
const HOURS := ["05:00 UTC", "12:00 UTC", "19:00 UTC", "23:00 UTC"]
const TIMES := [5, 12, 19, 23]


static func build(settings: Dictionary) -> Dictionary:
	var goal := clampi(int(settings.get("goal", 0)), 0, GOALS.size() - 1)
	var weather := clampi(int(settings.get("weather", 0)), 0, SKIES.size() - 1)
	var hour := clampi(int(settings.get("hour", 0)), 0, HOURS.size() - 1)
	var roll := clampi(int(settings.get("seed", 31)), 1, 999999)
	var window := clampi(int(settings.get("minutes", 45)), 15, 120)
	var year := 1990 if settings.get("year", 2027) == 1990 else 2027
	var race := goal == Goal.PASSAGE or goal == Goal.CONTROL
	var recipe := {
		"name": "%s · %d / %06d" % [GOALS[goal], year, roll],
		"year": year, "seed": roll, "region": int(settings.get("region", 0)),
		"formation": "transit", "coastlines": bool(settings.get("coasts", false)),
		"aircraft_per_carrier": 16, "opening_separation_nm": 24 if race else 64,
		"extent_nm": 90 if race else 155,
	}
	for side: String in ["blue", "red"]:
		var force: Dictionary = FLEETS[clampi(int(settings.get(side, 0)), 0, FLEETS.size() - 1)]
		for key: String in force:
			recipe[side + "_" + key] = force[key]
	var sc := ScenarioWorkshop.generate(recipe)
	if sc.is_empty():
		return {}
	sc["id"] = "custom_battle_%d_%d" % [goal, roll]
	sc["environment"].merge(SKIES[weather], true)
	sc["start_time_utc"] = "%d-06-01T%02d:00:00" % [year, TIMES[hour]]
	sc["description"] = "%s in the %s. %s conditions, sea state %d. BLUE 01 leads your fleet. RED 01 leads the opposing force." % [
		HOURS[hour], sc.theatre, WEATHER[weather].to_lower(), SKIES[weather].sea_state]
	sc["commander_intent"] = OBJECTIVES[goal]
	sc["first_orders"] = ["Start paused to check the opening chart.", "Review the task groups with J. Locate your flagship and review routes with Sail (O)."]
	sc["objectives"]["text"] = OBJECTIVES[goal]
	sc["battle_plan"] = settings.duplicate(true)
	var objectives: Dictionary = sc.objectives
	var victory: Array = objectives.victory
	if goal != Goal.FLEET_ACTION:
		victory.clear()
	match goal:
		Goal.FLAGSHIPS:
			victory.append({"id": "opposing_flag", "type": "unit_lost", "callsigns": ["RED 01"], "text": "Defeat the opposing flagship"})
		Goal.PASSAGE, Goal.CONTROL:
			var start := Vector2(sc.units[0].position_nm[0], sc.units[0].position_nm[1])
			var land: Array[Landmass] = []
			for entry in sc.terrain.get("land", []):
				land.append(Landmass.from_dict(entry))
			# Keep the gate within a normal passage even on the shortest clock.
			# Prefer open water on the centre line. Check the whole straight leg
			# on the draft's coast, never the Terrain of another game behind it.
			var destination := _gate(start, minf(11.0, window * 0.22), land)
			if not destination.is_finite():
				return {}
			var task := {"id": "gate", "center_nm": [destination.x, destination.y], "radius_nm": 1.5, "count": 1, "text": OBJECTIVES[goal]}
			if goal == Goal.CONTROL:
				task.merge({"type": "hold_area", "chart_label": "Crown", "seconds": 120, "faction": "BLUE", "opposed_by": "RED", "advantage": 1})
			else:
				task.merge({"type": "reach_area", "callsigns": ["BLUE 01"], "chart_label": "Passage"})
			victory.append(task)
			sc.first_orders.append("Choose the marked station on the Sailing Orders board to preview the voyage.")
			objectives.loss.append({"id": "deadline", "type": "time_elapsed", "seconds": 60 * window, "text": "The %d-minute window closed" % window})
			sc["duration_minutes"] = window
		Goal.ENDURANCE:
			victory.append({"id": "endurance", "type": "time_elapsed", "seconds": 60 * window, "text": "Survive for %d minutes" % window})
			sc["duration_minutes"] = window
	if sc.has("duration_minutes"):
		sc["commander_intent"] += " You have %d minutes." % window
	return sc


static func _gate(start: Vector2, distance: float, land: Array[Landmass]) -> Vector2:
	for offset: int in [0, 30, -30, 60, -60, 90, -90, 120, -120, 150, -150, 180]:
		var goal := start + Geo.heading_to_vector(81.0 + offset) * distance
		var clear := true
		for island in land:
			if island.contains(goal) or _crosses(island, start, goal):
				clear = false
				break
		if clear:
			return goal
	return Vector2.INF


static func _crosses(island: Landmass, a: Vector2, b: Vector2) -> bool:
	if not island.bounds.intersects(Rect2(a, b - a).abs(), true):
		return false
	for i in island.points.size():
		if Geometry2D.segment_intersects_segment(a, b, island.points[i - 1], island.points[i]) != null:
			return true
	return false
