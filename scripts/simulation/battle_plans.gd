extends RefCounted
## Templates for the existing workshop. Every plan is a regular editable mission.
## The scenario owns the rolled roster, geography and rules, including after export.

enum Goal { FLEET_ACTION, FLAGSHIPS, PASSAGE, ENDURANCE }
const GOALS := ["Fleet action", "Flagship duel", "Breakthrough", "Hold out"]
const OBJECTIVES := [
	"Defeat the opposing force while keeping your flagship afloat.",
	"Win if the opposing flagship is lost. Lose if your own flagship is lost.",
	"Take BLUE 01 through the opposing fleet to Passage before time runs out.",
	"Keep BLUE 01 afloat. The clock starts at your first fix on a hostile ship.",
]
## The passage is 80 nm. The shortest clock needs 20 kn, the default needs 16.
const PASSAGE_MIN := 240
const PASSAGE_DEFAULT := 300
const PASSAGE_MAX := 360
const GROUPS := ["Surface patrol", "Mixed squadron", "Carrier group", "Task force"]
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
	if goal == Goal.PASSAGE:
		window = clampi(int(settings.get("minutes", PASSAGE_DEFAULT)), PASSAGE_MIN, PASSAGE_MAX)
	var year := 1990 if settings.get("year", 2027) == 1990 else 2027
	var recipe := {
		"name": "%s · %d / %06d" % [GOALS[goal], year, roll],
		"year": year, "seed": roll, "region": int(settings.get("region", 0)),
		"formation": "transit", "coastlines": bool(settings.get("coasts", false)),
		"aircraft_per_carrier": 16, "opening_separation_nm": 64,
		"extent_nm": 155, "transit_extension_nm": 16,
	}
	for side: String in ["blue", "red"]:
		var force: Dictionary = FLEETS[clampi(int(settings.get(side, 0)), 0, FLEETS.size() - 1)]
		for key: String in force:
			recipe[side + "_" + key] = force[key]
	var sc := ScenarioWorkshop.generate(recipe)
	if sc.is_empty():
		return {}
	ScenarioWorkshop.brief_opposing_fleets(sc)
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
		Goal.PASSAGE:
			# The outbound leg extends past the entire opposing column. Only BLUE 01 counts.
			var exit: Array = sc.units[0].patrol_nm[0]
			victory.append({"id": "gate", "type": "reach_area", "callsigns": ["BLUE 01"],
				"center_nm": exit.duplicate(), "radius_nm": 1.5, "count": 1,
				"chart_label": "Passage", "text": OBJECTIVES[goal]})
			sc.first_orders.append("In Sailing Orders (O), select BLUE 01 and Passage. Check the speed and arrival time before dispatch.")
			objectives.loss.append({"id": "deadline", "type": "time_elapsed", "seconds": 60 * window, "text": "The %d-minute window closed" % window})
			sc["duration_minutes"] = window
			sc["commander_intent"] += " You have %d minutes." % window
		Goal.ENDURANCE:
			victory.append({"id": "endurance", "type": "time_elapsed", "seconds": 60 * window,
				"from_contact": true, "faction": "BLUE", "text": "Survive for %d minutes after contact" % window})
			sc["duration_minutes"] = window
			sc["commander_intent"] += " Survive for %d minutes after contact." % window
	if sc.has("duration_minutes"):
		sc.battle_plan["minutes"] = window
	return sc
