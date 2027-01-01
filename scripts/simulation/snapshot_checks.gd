extends RefCounted
## Inspect the saved model before any part of the live session is replaced.
## See SimSnapshot.validate for format, version and scenario checks.


static func validate(snap: Dictionary) -> String:
	var damaged := _shape_problem(snap)
	if damaged != "":
		return "Saved engagement is damaged (%s)" % damaged
	var result: Variant = snap["managers"].get("MissionManager", {}).get("result", MissionManager.Result.RUNNING)
	if typeof(result) != TYPE_INT:
		return "Saved engagement is damaged (mission result)"
	if result != MissionManager.Result.RUNNING:
		return "That engagement had already ended"
	var missing := _missing_catalogue(snap)
	if missing != "":
		return "Saved engagement uses %s, which this build does not have" % missing
	return ""


## A restored clock must still advance by a tick. Recovering the unused
## part of a manager cycle never requires replaying a whole engagement.
static func _valid_elapsed(value: Variant) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var seconds := float(value)
	return seconds >= 0.0 and is_finite(seconds) and seconds + SimClock.TICK_DT > seconds


static func _in_cycle(value: Variant, period: float, initial := 0.0) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= initial - 1e-6 and value < period


static func _timing_problem(snap: Dictionary) -> String:
	var clock: Dictionary = snap["clock"]
	if not _valid_elapsed(clock.get("sim_time")) or typeof(clock.get("start_unix_time")) != TYPE_INT:
		return "clock"
	var state: Dictionary = snap["simulation"]
	if not _in_cycle(state.get("defence_accum"), Simulation.DEFENCE_DT) or not _in_cycle(state.get("ai_accum"), Simulation.AI_DT):
		return "simulation"
	var managers: Dictionary = snap["managers"]
	for pair in [["AviationManager", AviationManager.CYCLE_DT], ["AirMissionManager", AirMissionManager.CYCLE_DT],
			["GroupAttackManager", GroupAttackManager.CYCLE_DT]]:
		var node: Dictionary = managers.get(pair[0], {})
		if not _in_cycle(node.get("_accum", 0.0), pair[1]):
			return "%s timer" % pair[0]
	var sensor: Dictionary = managers.get("SensorManager", {})
	# An older unsliced cycle can retain most of a second, even if it
	# is saved again before its first tick. A new cycle starts with a delay.
	var initial := SensorManager.SLICE_DT - SensorManager.SENSOR_DT
	if not _in_cycle(sensor.get("_accum", 0.0), SensorManager.SENSOR_DT, initial) or not _valid_elapsed(sensor.get("_cycle_at", 0.0)):
		return "sensor timer"
	var index: Variant = sensor.get("_slice", 0)
	if typeof(index) != TYPE_INT or index < 0 or index >= SensorManager.SLICES:
		return "sensor slice"
	var plan: Variant = sensor.get("_plan", [])
	if not plan is Array:
		return "sensor plan"
	var count: int = snap["units"].size()
	for share in plan:
		if not (share is PackedInt32Array or share is Array):
			return "sensor observers"
		for observer in share:
			if typeof(observer) != TYPE_INT or observer < 0 or observer >= count:
				return "sensor position"
	return ""


static func _marker(value: Variant, key: String) -> bool:
	return value is Dictionary and value.size() == 1 and value.has(key)


static func _references(values: Variant, key: String) -> bool:
	if not values is Array:
		return false
	for member in values:
		if not _marker(member, key):
			return false
	return true


## A valid id in the wrong field cannot be assigned to a typed property.
## A missing or cleared optional link stays null on older saves.
const UNIT_LINKS := {
	"$u": ["station_leader", "formation_leader", "home", "recovery_base", "tanking_on", "rescue_ship"],
	"$t": ["investigation_track", "attack_track", "jam_track"]}
const WEAPON_LINKS := {
	"$u": ["shooter", "acquired", "decoyed_by"], "$w": ["intercept_target"],
	"$t": ["target_track"], "$ws": ["delivery_spec"]}
const MISSION_LINKS := {"$u": ["base", "protected_unit"], "$t": ["target"]}


static func _links(record: Dictionary, fields: Dictionary) -> bool:
	for key: String in fields:
		for field: String in fields[key]:
			var value: Variant = record.get(field)
			if value != null and not _marker(value, key):
				return false
	return true


## Damage assessment on a track. Every field may be missing: older saves have none of them.
static func _assessment_problem(t: Dictionary) -> String:
	if not _finite(t.get("damage_estimate", 0.0)) or typeof(t.get("confirmed_destroyed", false)) != TYPE_BOOL or typeof(t.get("attack_open", false)) != TYPE_BOOL:
		return "damage assessment"
	for field in ["assessment_time", "attack_launch_s", "attack_first_due_s", "attack_due_s", "attack_rounds", "lookout_time", "attack_baseline_speed_kn"]:
		if not _finite(t.get(field, 0.0)):
			return "damage assessment time"
	for field in ["assessment_by", "assessment_note", "attack_weapon"]:
		if typeof(t.get(field, "")) != TYPE_STRING:
			return "damage assessment"
	if not _assessed(t.get("assessment", ""), t.get("assessment_source", ""), t.get("assessment_confidence", "")):
		return "damage assessment state"
	var log: Variant = t.get("assessment_log", [])
	if not log is Array or log.size() > Track.ASSESSMENT_LOG_LENGTH:
		return "damage assessment log"
	for entry in log:
		if not entry is Dictionary or not _finite(entry.get("time")) or typeof(entry.get("by")) != TYPE_STRING or typeof(entry.get("note")) != TYPE_STRING \
				or not _assessed(entry.get("state"), entry.get("source"), entry.get("confidence")):
			return "damage assessment log"
	return ""


static func _assessed(state: Variant, source: Variant, confidence: Variant) -> bool:
	return Track.ASSESSMENTS.has(state) and Track.ASSESSMENT_SOURCES.has(source) and Track.ASSESSMENT_CONFIDENCES.has(confidence)


## The effects waiting to be noticed, and what units off the link have yet to report.
static func _effects_problem(plot: Dictionary) -> String:
	var effects: Variant = plot.get("pending_effects", [])
	if not effects is Array:
		return "pending effects"
	for e in effects:
		if not e is Dictionary or not _marker(e.get("unit"), "$u") or not e.get("position") is Vector2 or not e["position"].is_finite() \
				or not e.get("kind") in ["hit", "sunk"] or not e.get("credited") is Dictionary:
			return "pending effect"
		for field in ["time", "expires", "height_m"]:
			if not _finite(e.get(field)):
				return "pending effect"
		for field in ["side", "domain", "weapon", "faction"]:
			if typeof(e.get(field)) != TYPE_STRING:
				return "pending effect"
		for field in ["submerged", "airborne", "underwater"]:
			if typeof(e.get(field)) != TYPE_BOOL:
				return "pending effect"
		for key in e["credited"]:
			if typeof(key) != TYPE_STRING or typeof(e["credited"][key]) != TYPE_INT:
				return "pending effect"
	if not plot.get("_known_destroyed", {}) is Dictionary:
		return "contacts destroyed"
	var dropped: Variant = plot.get("_dropped_ids", {})
	if not dropped is Dictionary:
		return "dropped contacts"
	for record in dropped.values():
		if not record is Dictionary or not record.get("known", {}) is Dictionary or _assessment_problem(record.get("known", {})) != "":
			return "dropped contact"
	var keepers: Variant = _unit_pairs(plot.get("_private_reports", {}))
	if keepers == null:
		return "private reports"
	for reports in keepers:
		var by_contact: Variant = _unit_pairs(reports)
		if by_contact == null:
			return "private reports"
		for r in by_contact:
			if not r is Dictionary or not r.get("contact") is Dictionary or not _finite(r.get("time")) or not _finite(r.get("estimate")) or typeof(r.get("by_us")) != TYPE_BOOL or typeof(r.get("stray", false)) != TYPE_BOOL \
					or typeof(r.get("by")) != TYPE_STRING or typeof(r.get("note")) != TYPE_STRING or not _assessed(r.get("state"), r.get("source"), r.get("confidence")):
				return "private report"
			var contact: Dictionary = r["contact"]
			var fresh := Track.new()
			for field in contact:
				if not TrackManager.REPORTED_CONTACT.has(field) or typeof(contact[field]) != typeof(fresh.get(field)):
					return "private report"
	return ""


## The values of a saved dictionary keyed by units, or null when it is anything else.
static func _unit_pairs(saved: Variant) -> Variant:
	if saved is Dictionary and saved.is_empty():
		return []
	if not _marker(saved, "$pairs") or not saved["$pairs"] is Array:
		return null
	var values := []
	for pair in saved["$pairs"]:
		if not pair is Array or pair.size() != 2 or not _marker(pair[0], "$u"):
			return null
		values.append(pair[1])
	return values


static func _queue_problem(managers: Dictionary) -> String:
	var effects := _effects_problem(managers.get("TrackManager", {}))
	if effects != "":
		return effects
	var plots: Variant = managers.get("TrackManager", {}).get("_tracks", {})
	if not plots is Dictionary:
		return "contact pictures"
	for picture in plots.values():
		if not _references(picture, "$t"):
			return "contact picture"
	var weapons: Dictionary = managers.get("WeaponManager", {})
	if not _references(weapons.get("in_flight", []), "$w"):
		return "weapons in flight"
	var pending: Variant = weapons.get("_pending", [])
	if not pending is Array:
		return "salvo queue"
	for launch in pending:
		if not launch is Dictionary or not _valid_elapsed(launch.get("time")) \
				or not _marker(launch.get("shooter"), "$u") or not _marker(launch.get("spec"), "$ws") \
				or not _marker(launch.get("track"), "$t"):
			return "queued launch"
	return ""


static func _finite(number: Variant) -> bool:
	return typeof(number) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(number))


## A reference can exist but point to the wrong kind of record. Require
## the type that the live unit or weapon actually reads on its first tick.
static func _physical_record(record: Dictionary, unit: bool) -> String:
	if not _marker(record.get("spec"), "$p" if unit else "$ws"):
		return "unit platform" if unit else "weapon specification"
	var point: Variant = record.get("position")
	if not point is Vector2 or not point.is_finite():
		return "position"
	if not _finite(record.get("heading_deg")):
		return "heading"
	if not unit:
		return "" if _links(record, WEAPON_LINKS) else "weapon link"
	if not _links(record, UNIT_LINKS):
		return "unit link"
	if not _finite(record.get("speed_kn")) or not _finite(record.get("health")):
		return "unit status"
	var state: Variant = record.get("flight_state", Unit.FlightState.STOWED)
	if typeof(state) != TYPE_INT or state not in Unit.FlightState.values():
		return "flight state"
	if not _references(record.get("sensors", []), "$s") or not _references(record.get("weapons", []), "$ws"):
		return "unit equipment"
	if not _references(record.get("embarked", []), "$u") or not _references(record.get("inbound_aircraft", []), "$u"):
		return "air wing"
	for field in ["waypoints", "patrol_route", "station_route", "plan_waypoints"]:
		var route: Variant = record.get(field, [])
		if not route is Array:
			return "route"
		for waypoint in route:
			if not waypoint is Vector2 or not waypoint.is_finite():
				return "waypoint"
	return ""


## The first thing wrong with the snapshot's structure, or "": every record where a record should
## be, ids where ids should be, and every reference pointing at something the snapshot holds. A
## restore replaces the running engagement before it finishes, so a save that would fail half-way
## has to be caught here.
static func _shape_problem(snap: Dictionary) -> String:
	for key in ["units", "tracks", "weapons"]:
		if typeof(snap[key]) != TYPE_ARRAY:
			return "%s" % key
	for key in ["air_missions", "sonobuoys", "mines", "threat_reports", "group_attacks", "ai"]:
		if snap.has(key) and typeof(snap[key]) != TYPE_ARRAY:
			return "%s" % key
	for key in ["clock", "rng", "simulation", "managers", "objectives"]:
		if typeof(snap[key]) != TYPE_DICTIONARY:
			return "%s" % key
	var ids := {"$u": {}, "$w": {}, "$m": {}}
	for pair in [["units", "$u"], ["weapons", "$w"], ["air_missions", "$m"]]:
		for d in snap.get(pair[0], []):
			if typeof(d) != TYPE_DICTIONARY or typeof(d.get("id")) != TYPE_INT:
				return "a record in %s" % pair[0]
			if ids[pair[1]].has(d["id"]):
				return "two %s with id %d" % [pair[0], d["id"]]
			ids[pair[1]][d["id"]] = true
			if pair[0] == "air_missions":
				if not _links(d, MISSION_LINKS) or not _references(d.get("aircraft", []), "$u"):
					return "air mission"
			else:
				var issue := _physical_record(d, pair[0] == "units")
				if issue != "":
					return "%s in %s #%d" % [issue, pair[0], d["id"]]
	for key in ["tracks", "sonobuoys", "mines", "threat_reports", "group_attacks"]:
		for d in snap.get(key, []):
			if typeof(d) != TYPE_DICTIONARY:
				return "a record in %s" % key
	for t: Dictionary in snap["tracks"]:
		var assessment := _assessment_problem(t)
		if assessment != "":
			return assessment
	for group in snap.get("group_attacks", []):
		if not _references(group.get("members", []), "$u") or not _references(group.get("targets", []), "$t"):
			return "group attack"
		var salvos: Variant = group.get("target_salvo", {})
		if not salvos is Dictionary:
			return "group attack"
		for salvo in salvos.values():
			if not salvo is Array or salvo.size() != 3 or typeof(salvo[0]) != TYPE_INT or not _finite(salvo[1]) or not _finite(salvo[2]):
				return "group attack"
	for node in snap["managers"].values():
		if typeof(node) != TYPE_DICTIONARY:
			return "managers"
	# The buoy id keys bearing histories and chart markers. Reusing one merges two listeners.
	var next_buoy: Variant = snap["managers"].get("AviationManager", {}).get("_next_buoy_id", 1)
	if typeof(next_buoy) != TYPE_INT or next_buoy < 1:
		return "next sonobuoy id"
	var buoy_ids := {}
	for b: Dictionary in snap.get("sonobuoys", []):
		var id: Variant = b.get("id")
		if typeof(id) != TYPE_INT or id < 1 or id >= next_buoy or buoy_ids.has(id):
			return "sonobuoy id"
		buoy_ids[id] = true
		var position: Variant = b.get("position")
		if not position is Vector2 or not position.is_finite() or not _valid_elapsed(b.get("expires_at")):
			return "sonobuoy position or expiry"
		if typeof(b.get("faction")) != TYPE_STRING or not _finite(b.get("sensitivity_nm")) or not _finite(b.get("bottom_m", -1.0)) or not _finite(b.get("hydrophone_depth_m", 27.0)):
			return "sonobuoy settings"
	var mine_ids := {}
	for mine: Dictionary in snap.get("mines", []):
		var id: Variant = mine.get("id")
		if typeof(id) != TYPE_INT or id < 1 or mine_ids.has(id):
			return "mine id"
		mine_ids[id] = true
		var at: Variant = mine.get("position")
		if not at is Vector2 or not at.is_finite() or not _finite(mine.get("depth_m")) or not MineManager.KINDS.has(mine.get("kind")):
			return "mine position or kind"
		if typeof(mine.get("faction")) != TYPE_STRING or typeof(mine.get("state")) != TYPE_INT or not mine.get("charted") is Dictionary or not mine.get("passed") is Dictionary \
				or not mine.get("swept_by", {}) is Dictionary:
			return "mine settings"
	var reports := _threat_report_problem(snap)
	if reports != "":
		return reports
	var minefields := _minefield_problem(snap["managers"].get("MineManager", {}))
	if minefields != "":
		return minefields
	var queues := _queue_problem(snap["managers"])
	if queues != "":
		return queues
	for entry in snap.get("ai", []):
		# [faction, controller fields] and, since enemy mission plans, [..., plan records].
		if typeof(entry) != TYPE_ARRAY or not entry.size() in [2, 3] or typeof(entry[0]) != TYPE_STRING or typeof(entry[1]) != TYPE_DICTIONARY:
			return "ai"
		if entry.size() == 3:
			if not entry[2] is Array:
				return "ai"
			for plan in entry[2]:
				if not plan is Dictionary:
					return "ai plan"
	for stream in ["sensor", "weapon", "damage", "director", "mines"]:
		if stream in ["director", "mines"] and not snap["rng"].has(stream):
			continue
		var pair: Variant = snap["rng"].get(stream)
		if typeof(pair) != TYPE_ARRAY or pair.size() != 2 or typeof(pair[0]) != TYPE_INT or typeof(pair[1]) != TYPE_INT:
			return "random stream %s" % stream
	var timing := _timing_problem(snap)
	if timing != "":
		return timing
	for key in ["victory", "loss"]:
		var list: Variant = snap["objectives"].get(key, [])
		if typeof(list) != TYPE_ARRAY:
			return "objectives"
		for d in list:
			if typeof(d) != TYPE_DICTIONARY:
				return "objectives"
	var events: Variant = snap["objectives"].get("events", {})
	if not events is Dictionary:
		return "objective events"
	for key in events:
		if not events[key] is Dictionary:
			return "objective progress"
	for key in snap:
		if key != "scenario":
			var bad := _reference_problem(snap[key], ids, (snap["tracks"] as Array).size())
			if bad != "":
				return bad
	return ""


## A marker naming a unit, weapon, track or mission the snapshot does not hold, or a malformed one.
static func _reference_problem(v: Variant, ids: Dictionary, track_count: int) -> String:
	match typeof(v):
		TYPE_DICTIONARY:
			if v.size() == 1:
				var key = v.keys()[0]
				if key is String and (key as String).begins_with("$"):
					var value: Variant = v[key]
					match key:
						"$u", "$w", "$m":
							if typeof(value) != TYPE_INT or not ids[key].has(value):
								return "%s %s missing" % [{"$u": "unit", "$w": "weapon", "$m": "air mission"}[key], value]
							return ""
						"$t":
							if typeof(value) != TYPE_INT or value < 0 or value >= track_count:
								return "track %s missing" % value
							return ""
						"$p", "$ws", "$s":
							return "" if typeof(value) == TYPE_STRING else "catalogue reference"
						"$pairs":
							if typeof(value) != TYPE_ARRAY:
								return "paired record"
							for pair in value:
								if typeof(pair) != TYPE_ARRAY or pair.size() != 2:
									return "paired record"
								for x in pair:
									var bad := _reference_problem(x, ids, track_count)
									if bad != "":
										return bad
							return ""
					return "unknown reference %s" % key
			for k in v:
				var field: Variant = v[k]
				if not (field is Dictionary or field is Array):
					continue
				var bad := _reference_problem(field, ids, track_count)
				if bad != "":
					return bad
		TYPE_ARRAY:
			for x in v:
				if not (x is Dictionary or x is Array):
					continue
				var bad := _reference_problem(x, ids, track_count)
				if bad != "":
					return bad
	return ""


## Threat reports: whole records, numbered once per picture and never past the side's counter, and
## the books ThreatManager keeps beside them.
static func _threat_report_problem(snap: Dictionary) -> String:
	var books: Dictionary = snap["managers"].get("ThreatManager", {})
	var counters: Variant = books.get("_next_number", {})
	if not counters is Dictionary or typeof(books.get("_next_private", 0)) != TYPE_INT or not _finite(books.get("now_s", 0.0)):
		return "threat report counters"
	for side in counters:
		if typeof(side) != TYPE_STRING or typeof(counters[side]) != TYPE_INT:
			return "threat report counters"
	for book: String in ["_numbers", "_closed", "_dropped"]:
		var sides: Variant = books.get(book, {})
		if not sides is Dictionary:
			return "threat report " + book
		for side in sides:
			if typeof(side) != TYPE_STRING or not sides[side] is Dictionary:
				return "threat report " + book
			for id in sides[side]:
				var value: Variant = sides[side][id]
				if typeof(id) != TYPE_INT or (typeof(value) != TYPE_INT if book == "_numbers" else (not _finite(value) if book == "_closed" else typeof(value) != TYPE_BOOL)):
					return "threat report " + book
	for flat: Array in [["_payloads", TYPE_STRING, TYPE_INT], ["_on_link", TYPE_INT, TYPE_BOOL]]:
		var kept: Variant = books.get(flat[0], {})
		if not kept is Dictionary:
			return "threat report " + flat[0]
		for key in kept:
			if typeof(key) != flat[1] or typeof(kept[key]) != flat[2]:
				return "threat report " + flat[0]
	var seen := {}
	for r: Dictionary in snap.get("threat_reports", []):
		var number: Variant = r.get("number")
		if typeof(number) != TYPE_INT or typeof(r.get("faction")) != TYPE_STRING or typeof(r.get("picture")) != TYPE_STRING:
			return "threat report"
		for whole: String in ["weapon_id", "ended_round", "looks", "linked_number", "_cycle_rank", "_bearing_unit_id", "status"]:
			if typeof(r.get(whole)) != TYPE_INT:
				return "threat report " + whole
		for unit: String in ["holder", "observer"]:
			var link: Variant = r.get(unit)
			if link != null and (not link is Dictionary or link.keys() != ["$u"]):
				return "threat report " + unit
		if r["picture"] != (r["faction"] if r["holder"] == null else "local:%d" % r["holder"]["$u"]):
			return "threat report picture"
		var key := "%s|%d" % [r["picture"], number]
		if number == 0 or (number < 0 and r["holder"] == null) or number > int(counters.get(r["faction"], 0)) or seen.has(key):
			return "threat report number"
		seen[key] = true
		if not ThreatReport.CATEGORY_WORDS.has(r.get("category")) or r["status"] < 0 or r["status"] > ThreatReport.Status.LOST:
			return "threat report category or status"
		for at in ["position", "bearing_origin"]:
			if not r.get(at) is Vector2 or not (r[at] as Vector2).is_finite():
				return "threat report position"
		for figure in ["first_seen_s", "last_seen_s", "fix_s", "error_nm", "altitude_m", "course_deg", "speed_kn", "turn_deg_s", "bearing_s", "bearing_deg", "bearing_accuracy_deg", "heard_s", "_cycle_s", "_measured_s", "_heard_at_s"]:
			if not _finite(r.get(figure)):
				return "threat report figures"
		if not _finite(r.get("_earlier_course", -1.0)):
			return "threat report figures"
		if not _rows(r.get("_fixes"), [TYPE_FLOAT, TYPE_VECTOR2, TYPE_BOOL]) or not _rows(r.get("_lines"), [TYPE_VECTOR2, TYPE_FLOAT, TYPE_FLOAT]):
			return "threat report looks"
		var listeners: Variant = r.get("listeners")
		if not listeners is Dictionary or not listeners.keys().all(func(id: Variant) -> bool: return typeof(id) == TYPE_INT) \
				or not _rows(listeners.values(), [TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_BOOL]):
			return "threat report listeners"
	return ""


## Whether `v` is an array of rows of exactly these types, every figure finite.
static func _rows(v: Variant, types: Array) -> bool:
	if not v is Array:
		return false
	for row in v:
		if not row is Array or row.size() != types.size():
			return false
		for i in types.size():
			if typeof(row[i]) != types[i] or (row[i] is float and not is_finite(row[i])) or (row[i] is Vector2 and not (row[i] as Vector2).is_finite()):
				return false
	return true


## The first catalogue id the snapshot names that DataDB does not know, or "".
static func _missing_catalogue(v: Variant) -> String:
	match typeof(v):
		TYPE_DICTIONARY:
			if v.size() == 1:
				var key = v.keys()[0]
				if key is String:
					match key:
						"$p":
							return "" if DataDB.platform(str(v[key])) != null else "platform '%s'" % v[key]
						"$ws":
							return "" if DataDB.weapon(str(v[key])) != null else "weapon '%s'" % v[key]
						"$s":
							return "" if DataDB.sensor(str(v[key])) != null else "sensor '%s'" % v[key]
			for k in v:
				if typeof(k) == TYPE_OBJECT:
					return "an object reference"
				var field: Variant = v[k]
				if typeof(field) < TYPE_OBJECT:
					continue
				var found := _missing_catalogue(field)
				if found != "":
					return found
		TYPE_ARRAY:
			for x in v:
				if typeof(x) < TYPE_OBJECT:
					continue
				var found := _missing_catalogue(x)
				if found != "":
					return found
		TYPE_OBJECT:
			return "an object reference"
	return ""


static func _minefield_problem(record: Dictionary) -> String:
	var areas: Variant = record.get("danger_areas", [])
	if not areas is Array:
		return "mine danger areas"
	for area: Variant in areas:
		if not area is Dictionary or not area.get("rect") is Rect2 or not area.get("warned") is Array or typeof(area.get("faction")) != TYPE_STRING or typeof(area.get("label")) != TYPE_STRING:
			return "mine danger areas"
	var searched: Variant = record.get("searched", {})
	if not searched is Dictionary or searched.values().any(func(cells: Variant) -> bool: return not cells is Dictionary):
		return "searched water"
	return "" if _finite(record.get("_accum", 0.0)) else "mine timer"
