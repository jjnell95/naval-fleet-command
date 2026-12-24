class_name ScenarioLoader
## Loads scenario JSON from data/scenarios and populates a UnitManager.
##
## Aviation is expanded here rather than listed airframe by airframe. A scenario names a ship and
## the loader gives it the aircraft it sails with, because a destroyer with an empty hangar is a
## scenario-authoring mistake, not a tactical choice. Three ways to say it, in priority order:
##   * an explicit `air_wing` on the unit: a list of {platform, count, squadron, callsign} entries;
##   * nothing at all, in which case the platform's own `default_air_wing` is embarked;
##   * `"air_wing": []`, which sails the ship with an empty hangar on purpose.
## A separately listed aircraft unit naming this ship as its `home` still works and is counted
## against the same capacity, so hand-placed airframes and detachments do not double up.


const StagedFile := preload("res://scripts/core/staged_file.gd")


static func load_file(path: String) -> Dictionary:
	var f := FileAccess.open(StagedFile.readable_path(path), FileAccess.READ)
	if f == null:
		push_error("ScenarioLoader: cannot open %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ScenarioLoader: %s is not a JSON object" % path)
		return {}
	return parsed


## Called by the editor and at launch, before a new briefing can displace
## the running watch. Validate composite objectives all the way down.
static func briefing_problem(sc: Dictionary) -> String:
	for key: String in ["id", "name", "description", "forces", "commander_intent", "theatre", "learning", "role", "force_note", "setting_note"]:
		if sc.has(key) and not sc[key] is String:
			return "%s must be text" % key
	if not sc.get("environment", {}) is Dictionary:
		return "environment must be an object"
	if not sc.get("first_orders", []) is Array:
		return "first_orders must be an array"
	if not sc.get("operation_plan", []) is Array:
		return "operation_plan must be an array"
	for phase in sc.get("operation_plan", []):
		if not phase is Dictionary or not phase.has_all(["title", "task"]):
			return "Each operation_plan phase needs a title and task"
	var objectives: Variant = sc.get("objectives", {})
	if not objectives is Dictionary or not objectives.get("text", "") is String:
		return "The objectives must be an object with a text briefing"
	for key: String in ["victory", "loss"]:
		if not objectives.get(key, []) is Array:
			return "objectives.%s must be an array" % key
		for condition in objectives.get(key, []):
			var why := MissionObjective.problem(condition)
			if why != "":
				return "Invalid %s task. %s" % [key, why]
	if sc.has("pace_par_s"):
		var par: Variant = sc["pace_par_s"]
		if typeof(par) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(par)) or float(par) <= 0:
			return "pace_par_s needs a positive number of seconds"
		var losses: Array[MissionObjective] = []
		for condition: Dictionary in objectives.get("loss", []):
			losses.append(MissionObjective.from_dict(condition))
		var limit := MissionManager.time_limit(losses)
		if not is_finite(limit) or float(par) >= limit:
			return "pace_par_s must precede a fixed time limit"
	return ""


## Why this scenario cannot be started in this build, or "": the first unit, reinforcement or
## air-wing entry whose platform or fit the catalogue does not hold. A mission is written against the
## catalogue of its day, so one the player kept can name a craft that has since been removed.
## `populate` would sail it with those units missing; whoever starts an engagement asks this first
## and refuses instead, as SimSnapshot.validate does for a saved engagement.
static func refusal(scenario: Dictionary) -> String:
	var briefing := briefing_problem(scenario)
	if briefing != "":
		return briefing
	var fields := MineManager.problem(scenario.get("minefields", []))
	if fields != "":
		return fields
	var research := {}
	var groups: Array = [scenario.get("units", [])]
	var events: Variant = scenario.get("events", [])
	if events is Array:
		for event: Variant in events:
			if not (event is Dictionary):
				continue
			groups.append(event.get("reinforcements", []))
			var variants: Variant = event.get("variants", [])
			if variants is Array:
				for variant: Variant in variants:
					if variant is Dictionary:
						groups.append(variant.get("reinforcements", []))
	for group: Variant in groups:
		if not (group is Array):
			continue
		for placed: Variant in group:
			if not (placed is Dictionary):
				continue
			var id := str(placed.get("platform", ""))
			var callsign := str(placed.get("callsign", "")).strip_edges()
			var spec := DataDB.platform(id)
			if MissionObjective.research_craft(spec):
				research[callsign] = spec.max_depth_m
			if spec == null:
				return "Mission uses platform '%s'%s, which this build does not have" % [id, " (%s)" % callsign if callsign != "" else ""]
			for field: String in ["awaiting_evacuation", "awaiting_rescue"]:
				if not placed.has(field):
					continue
				var job := field.trim_prefix("awaiting_")
				var people: Variant = placed[field]
				if typeof(people) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(people)) or float(people) != floorf(float(people)) or float(people) < 0 or float(people) > RescueFlight.MAX_WAITING:
					return "%s needs a whole number from 0 to %d awaiting %s" % [callsign, RescueFlight.MAX_WAITING, job]
				if int(people) > 0:
					if job == "evacuation" and spec.flight_facility() != "airfield":
						return "%s needs an airfield for people awaiting evacuation" % callsign
					if job == "rescue" and spec.domain != "surface":
						return "%s must be a surface ship to carry people awaiting rescue" % callsign
			if not placed.get("evacuate_to", "") is String:
				return "%s needs an airfield callsign in evacuate_to" % callsign
			if not placed.get("rescue_from", "") is String:
				return "%s needs a ship callsign in rescue_from" % callsign
			if not placed.get("airlift_to", "") is String:
				return "%s needs a destination callsign in airlift_to" % callsign
			var fit := _fit_refusal(placed, callsign if callsign != "" else id)
			if fit != "":
				return fit
			var wing: Variant = placed.get("air_wing", [])
			if not (wing is Array):
				continue
			for entry: Variant in wing:
				if not entry is Dictionary:
					continue
				if DataDB.platform(str(entry.get("platform", ""))) == null:
					return "Mission uses platform '%s'%s, which this build does not have" % [str(entry.get("platform", "")), " (%s air wing)" % callsign if callsign != "" else ""]
				fit = _fit_refusal(entry, "%s air wing" % (callsign if callsign != "" else id))
				if fit != "":
					return fit
	return _sampling_problem(scenario, research)


## The desk, imported scenarios and editor all use the same roster check,
## including named reinforcements and nested tasks.
static func _sampling_problem(scenario: Dictionary, research: Dictionary) -> String:
	var goals: Dictionary = scenario.get("objectives", {})
	var tasks: Array = goals.get("victory", []) + goals.get("loss", [])
	var events: Array = []
	if scenario.get("events") is Array:
		events.append_array(scenario.events)
	var updates: Array[Dictionary] = []
	while not events.is_empty():
		var event: Variant = events.pop_back()
		if not event is Dictionary:
			continue
		if event.get("variants") is Array:
			events.append_array(event.variants)
		for key in ["when", "unless"]:
			if event.has(key):
				tasks.append(event[key])
		if event.get("objectives") is Dictionary:
			for key in ["add", "add_loss"]:
				if event.objectives.get(key) is Array:
					tasks.append_array(event.objectives[key])
			if event.objectives.get("update") is Dictionary:
				updates.append(event.objectives.update)
		if event.get("ai") is Array:
			for order in event.ai:
				if order is Dictionary and order.has("sample_depth_m"):
					var why := _sampling_order_problem(order, research)
					if why != "":
						return why
	if not updates.is_empty():
		var originals := {}
		for task in tasks:
			if task is Dictionary and task.has("id"):
				originals[task.id] = task
		for changes in updates:
			for key in changes:
				var patch: Variant = changes[key]
				if not patch is Dictionary:
					continue
				var prior: Dictionary = originals.get(key, {})
				if prior.has("sample_depth_m") or patch.has("sample_depth_m"):
					tasks.append(prior.merged(patch, true))
	while not tasks.is_empty():
		var task: Variant = tasks.pop_back()
		if not task is Dictionary:
			continue
		if task.get("of") is Array:
			tasks.append_array(task.of)
		if task.has("sample_depth_m"):
			var why := MissionObjective.problem(task)
			if why != "":
				return why
			if research.get(task.callsigns[0], 0) < task.sample_depth_m:
				return "Select a research craft that can reach %s m for sampling" % task.sample_depth_m
	return ""


static func _sampling_order_problem(order: Dictionary, research: Dictionary) -> String:
	if not MissionObjective.sample_depth(order.sample_depth_m):
		return "A sampling order needs a depth of 60 or 200 metres"
	if not order.get("units") is Array or order.units.is_empty():
		return "A sampling order needs a research craft"
	for unit in order.units:
		if research.get(str(unit), 0) < order.sample_depth_m:
			return "Select a research craft for sampling instead of %s" % str(unit)
	return ""


## Include empty magazines and reserve stock. A retired id with a catalogue alias
## still resolves to its replacement, just as it does in a saved engagement.
static func _fit_refusal(placed: Dictionary, name: String) -> String:
	for field: String in ["loadout", "aviation_stores"]:
		if not placed.has(field):
			continue
		if not placed[field] is Dictionary:
			return "%s needs a valid %s" % [name, field]
		for id in placed[field]:
			if DataDB.weapon(str(id)) == null:
				return "Mission uses weapon '%s' (%s), which this build does not have" % [id, name]
			var count: Variant = placed[field][id]
			if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(count)) or float(count) < 0 or floorf(float(count)) != float(count):
				return "%s needs a whole, non-negative count for %s" % [name, id]
	return ""


## `refusal` for the mission file at `path`, for whoever must decide before loading it. A file that
## cannot be read gives "" and no error here: loading it is what reports that.
static func file_refusal(path: String) -> String:
	var f := FileAccess.open(StagedFile.readable_path(path), FileAccess.READ)
	if f == null:
		return ""
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not (json.data is Dictionary):
		return ""
	return refusal(json.data)


static func populate(um: UnitManager, scenario: Dictionary, expected: Array[Dictionary] = []) -> void:
	var hosts: Array[Dictionary] = []
	for ud in scenario.get("units", []):
		var spec := DataDB.platform(ud.get("platform", ""))
		if spec == null:
			push_error("ScenarioLoader: unknown platform '%s'" % ud.get("platform", ""))
			continue
		var u := Unit.new()
		u.spec = spec
		u.callsign = ud.get("callsign", spec.short_name)
		u.faction = ud.get("faction", "BLUE")
		var p: Array = ud.get("position_nm", [0, 0])
		u.position = Vector2(p[0], p[1])
		u.heading_deg = fposmod(float(ud.get("heading_deg", 0.0)), 360.0)
		u.ordered_heading_deg = u.heading_deg
		u.speed_kn = clampf(float(ud.get("speed_kn", 0.0)), 0.0, spec.max_speed_kn)
		u.ordered_speed_kn = u.speed_kn
		for sid in spec.sensor_ids:
			var sensor := DataDB.sensor(sid)
			if sensor == null:
				push_warning("ScenarioLoader: unknown sensor '%s' on %s" % [sid, spec.id])
			else:
				u.sensors.append(sensor)
		u.radar_on = bool(ud.get("radar_on", true))
		u.health = spec.health
		u.decoys = int(ud.get("decoys", spec.decoy_count))
		u.mine_neutralisers = spec.mine_neutralisers
		u.torpedo_decoys = int(ud.get("torpedo_decoys", spec.torpedo_decoy_count))
		u.depth_m = clampf(float(ud.get("depth_m", 0.0)), 0.0, spec.max_depth_m)
		u.ordered_depth_m = u.depth_m
		u.battery = clampf(float(ud.get("battery", 1.0)), 0.0, 1.0)  # a diesel boat's charge at the start
		u.ai_posture = ud.get("ai_posture", "standard")
		if ud.has("roe"):  # a unit can start with weapons held or tight; an event's ai item frees it
			var roe_level := OperationDirector.roe_level(ud["roe"])
			if roe_level < 0:
				push_warning("ScenarioLoader: unknown roe '%s' on %s" % [str(ud["roe"]), u.callsign])
			else:
				u.roe = roe_level as Unit.Roe
		u.ai_plan_id = str(ud.get("ai_plan", ""))
		u.ai_role = str(ud.get("ai_role", ""))
		u.airlift_to = str(ud.get("airlift_to", ""))
		u.evacuate_to = str(ud.get("evacuate_to", ""))
		u.awaiting_evacuation = int(ud.get("awaiting_evacuation", 0))
		u.rescue_from = str(ud.get("rescue_from", ""))
		u.awaiting_rescue = int(ud.get("awaiting_rescue", 0))
		u.auto_countermeasures = bool(ud.get("auto_countermeasures", true))
		u.defence_policy = str(ud.get("defence_policy", "balanced"))
		if u.defence_policy not in ["balanced", "conserve", "saturation"]:
			u.defence_policy = "balanced"
		u.defence_priority = int(ud.get("defence_priority", 2 if spec.category.contains("carrier") else 0))
		u.points = maxi(int(ud.get("points", 0)), 0)
		u.home_callsign = ud.get("home", "")
		if spec.domain == "air":
			u.flight_state = Unit.FlightState.STOWED
			u.fuel_s = spec.endurance_s
			u.sonobuoys = spec.sonobuoy_count
			u.tanker_offload_s = spec.tanker_offload_s
			u.airlift_cargo = spec.airlift_capacity
			u.ordered_altitude_m = spec.cruise_altitude_m
		for leg in ud.get("patrol_nm", []):
			u.patrol_route.append(Vector2(leg[0], leg[1]))
		# Opening orders use the editor's route data without handing the player to AI: a transit
		# sails its route once; a `route_circuit` (a watch station, a picket line) keeps sailing it.
		if bool(ud.get("follow_route", false)) and not u.patrol_route.is_empty():
			if bool(ud.get("route_circuit", false)):
				u.apply_order(Order.patrol(u.patrol_route))
			else:
				for i in u.patrol_route.size():
					u.apply_order(Order.move(u.patrol_route[i], i > 0))
		u.squadron = str(ud.get("squadron", ""))
		var loadout: Dictionary = ud.get("loadout", spec.weapon_loadout)
		for wid in loadout:
			var wspec := DataDB.weapon(wid)
			if wspec == null:
				push_warning("ScenarioLoader: unknown weapon '%s' on %s" % [wid, spec.id])
				continue
			u.weapons.append(wspec)
			u.magazines[wspec.id] = int(loadout[wid])
		if u.is_aircraft():
			u.sortie_loadout = u.magazines.duplicate()
		um.add_unit(u)
		hosts.append({"unit": u, "data": ud})
	_link_aircraft(um)
	_link_formations(um, hosts)
	var reserved := _reserved_callsigns(um, hosts)
	reserve_arrivals(um, expected)
	for flight in expected:
		reserved[flight.callsign] = true
	for host: Dictionary in hosts:
		_embark_air_wing(um, host["unit"], host["data"], reserved)
	for host: Dictionary in hosts:
		_stock_aviation(host["unit"], host["data"])
	_launch_off_map_aircraft(um)
	_check_sea_room(um)
	var sensor_count := 0
	for u in um.units: sensor_count += u.sensors.size()
	Debug.event("[Scenario] %d actors / %d sensor installations" % [um.units.size(), sensor_count])


static func _link_formations(um: UnitManager, hosts: Array[Dictionary]) -> void:
	for entry in hosts:
		var name := str(entry["data"].get("formation_leader", ""))
		if name == "":
			continue
		var u: Unit = entry["unit"]
		for leader in um.units:
			if leader.callsign != name or not Formation.can_join(u, leader):
				continue
			var offset: Array = entry["data"].get("formation_offset_nm", [3, -3])
			# A screen laid on a threat bearing keeps it when a guide on a watch circuit turns.
			var axis := float(entry["data"].get("formation_axis_deg", -1.0))
			if offset.size() >= 2:
				u.apply_order(Order.form_up(leader, Vector2(offset[0], offset[1]), fposmod(axis, 360.0) if axis >= 0.0 else -1.0))
			break


## A hull placed ashore, or sent to a patrol leg ashore, is the first thing a scenario author gets
## wrong once coastlines exist: the ship never arrives and the route never advances. The AI stands
## such a leg off into open water at run time, but saying so at load is what makes it findable.
static func _check_sea_room(um: UnitManager) -> void:
	if Terrain.is_empty():
		return
	for u in um.units:
		if not u.needs_sea_room():
			continue
		if Terrain.is_land(u.position):
			push_warning("ScenarioLoader: %s starts ashore at %s" % [u.callsign, u.position])
		for leg in u.patrol_route:
			if Terrain.is_land(leg):
				push_warning("ScenarioLoader: %s has a patrol leg ashore at %s" % [u.callsign, leg])


## Aircraft name their parent by callsign, so the link is resolved once every unit exists.
static func _link_aircraft(um: UnitManager) -> void:
	for a in um.units:
		if not a.alive or not a.is_aircraft() or a.home_callsign == "" or a.home != null:
			continue
		for candidate in um.units:
			if candidate.callsign == a.home_callsign and candidate.faction == a.faction and candidate.spec.can_operate(a.spec) and candidate.embarked.size() < candidate.spec.aircraft_capacity:
				a.home = candidate
				candidate.embarked.append(a)
				break
		if a.home == null:
			push_warning("ScenarioLoader: %s has no home '%s'" % [a.callsign, a.home_callsign])
		else:
			a.position = a.home.position


## Explicit callsigns can be used in objectives and scripted orders even
## before the flight is launched. Automatic detachments have no fixed name.
static func flight_names(entry: Dictionary, capacity: int) -> PackedStringArray:
	var names := PackedStringArray()
	var base := str(entry.get("callsign", ""))
	if base.is_empty():
		base = str(entry.get("squadron", ""))
	if base.is_empty():
		return names
	var first := int(entry.get("first_modex", 1))
	for i in clampi(int(entry.get("count", 1)), 0, capacity):
		names.append("%s %d" % [base, first + i])
	return names


## Puts a ship's aircraft in its hangar. This is where "a destroyer carries a helicopter" stops
## being a property of the data model and becomes something the player actually has.
## Give explicitly named flights priority even if they belong to a later
## host. A reinforcement wave can arrive after the first detachments flew.
static func _reserved_callsigns(um: UnitManager, hosts: Array[Dictionary]) -> Dictionary:
	var taken := {}
	for u: Unit in um.units:
		taken[u.callsign] = true
	for row in hosts:
		var host: Unit = row.unit
		var places := host.spec.aircraft_capacity
		for entry in row.data.get("air_wing", []):
			if places <= 0:
				break
			if not entry is Dictionary:
				continue
			for callsign in flight_names(entry, places):
				taken[callsign] = true
			places -= clampi(int(entry.get("count", 1)), 0, places)
	return taken


## The director has already drawn variant and chance rolls. Reserve seats for
## the flights actually due, including those based on later reinforcements.
static func reserve_arrivals(um: UnitManager, expected: Array[Dictionary]) -> void:
	var booked := {}
	for flight in expected:
		booked[flight.home] = int(booked.get(flight.home, 0)) + 1
	for unit: Unit in um.units:
		if unit.spec.aircraft_capacity > 0:
			unit.expected_aircraft = int(booked.get(unit.callsign, 0))


static func _embark_air_wing(um: UnitManager, host: Unit, data: Dictionary, reserved: Dictionary) -> void:
	if host.spec.aircraft_capacity <= 0:
		return
	var authored: bool = data.has("air_wing")
	var wing: Array = data.get("air_wing", _default_wing(host.spec))
	if wing.is_empty():
		return
	for entry in wing:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var spec := DataDB.platform(str(entry.get("platform", "")))
		if spec == null:
			push_warning("ScenarioLoader: unknown aircraft '%s' in %s air wing" % [entry.get("platform", ""), host.callsign])
			continue
		if not host.spec.can_operate(spec):
			push_warning("ScenarioLoader: %s cannot operate %s" % [host.callsign, spec.id])
			continue
		var squadron := str(entry.get("squadron", ""))
		var base_call := str(entry.get("callsign", ""))
		var automatic := base_call.is_empty() and squadron.is_empty()
		if base_call == "":
			base_call = squadron if squadron != "" else _det_callsign(host)
		var first := int(entry.get("first_modex", 1 if entry.has("callsign") or squadron != "" else 60))
		var count := maxi(int(entry.get("count", 1)), 0)
		# Bunker Hill and Harry W. Hill both shorten to Hill. If even
		# one number conflicts, keep the whole detachment together.
		if automatic:
			for i in mini(count, host.spec.aircraft_capacity):
				if reserved.has("%s %d" % [base_call, first+i]):
					base_call = host.callsign
					break
		for i in count:
			if host.embarked.size() + host.expected_aircraft >= host.spec.aircraft_capacity:
				# An authored wing that does not fit is an error worth seeing. A default
				# detachment simply takes whatever room a scenario's own airframes left it.
				if authored:
					push_warning("ScenarioLoader: %s air wing exceeds capacity %d" % [host.callsign, host.spec.aircraft_capacity])
				return
			if automatic:
				while reserved.has("%s %d" % [base_call, first+i]):
					first += 1
			var label := "%s %d" % [base_call, first+i]
			reserved[label] = true
			var a := _spawn_aircraft(spec, host, label, squadron)
			if entry.has("loadout"):
				a.weapons.clear()
				a.magazines.clear()
				for wid: String in entry["loadout"]:
					var weapon := DataDB.weapon(wid)
					if weapon != null and spec.weapon_loadout.has(weapon.id):
						a.weapons.append(weapon)
						a.magazines[weapon.id] = maxi(int(entry["loadout"][wid]), 0)
			a.sortie_loadout = a.magazines.duplicate()
			if float(entry.get("ready_after_s", 0.0)) > 0.0:
				a.flight_state = Unit.FlightState.RESERVE
				a.state_timer_s = float(entry["ready_after_s"])
			for leg in entry.get("patrol_nm", []):
				a.patrol_route.append(Vector2(leg[0], leg[1]))
			# An element of a raid can be tagged into a plan by itself, without its whole airfield.
			a.ai_plan_id = str(entry.get("ai_plan", ""))
			a.ai_role = str(entry.get("ai_role", ""))
			um.add_unit(a)


## What a platform sails with when the scenario does not say. Ships list this on the spec, so a
## Burke picks up its helicopter detachment in every scenario without an author remembering to.
static func _default_wing(spec: PlatformSpec) -> Array:
	var out: Array = []
	var modex := 60
	for pid in spec.default_air_wing:
		var n := int(spec.default_air_wing[pid])
		out.append({"platform": pid, "count": n, "first_modex": modex})
		# Ten numbers per block. Large default air wings can span several.
		modex += 10 * maxi(1, ceili(n / 10.0))
	return out


## What to call a ship's own detachment when the scenario does not name it. An embarked flight
## is known by the ship it flies off, so "USS Truxtun (DDG 103)" puts up "Truxtun 60" rather than
## a second airframe called MH-60R. Pennant numbers and service prefixes are stripped; what is
## left is the name people actually say on the radio.
static func _det_callsign(host: Unit) -> String:
	var name := host.callsign
	var bracket := name.find(" (")
	if bracket > 0:
		name = name.substr(0, bracket)
	var words := name.split(" ", false)
	if words.is_empty():
		return host.spec.short_name
	var last := words[words.size() - 1]
	# Numbered workshop hulls share their final token across factions and platform types.
	return "-".join(words) if last.is_valid_int() else last


static func _spawn_aircraft(spec: PlatformSpec, host: Unit, callsign: String, squadron: String) -> Unit:
	var a := Unit.new()
	a.spec = spec
	a.faction = host.faction
	a.callsign = callsign
	a.squadron = squadron
	a.position = host.position
	a.heading_deg = host.heading_deg
	a.ordered_heading_deg = host.heading_deg
	a.health = spec.health
	a.decoys = spec.decoy_count
	a.torpedo_decoys = spec.torpedo_decoy_count
	a.mine_neutralisers = spec.mine_neutralisers
	a.flight_state = Unit.FlightState.STOWED
	a.fuel_s = spec.endurance_s
	a.sonobuoys = spec.sonobuoy_count
	a.tanker_offload_s = spec.tanker_offload_s
	a.airlift_cargo = spec.airlift_capacity
	a.ordered_altitude_m = spec.cruise_altitude_m
	a.home = host
	a.home_callsign = host.callsign
	host.embarked.append(a)
	for sid in spec.sensor_ids:
		var sensor := DataDB.sensor(sid)
		if sensor != null:
			a.sensors.append(sensor)
	for wid in spec.weapon_loadout:
		var w := DataDB.weapon(wid)
		if w == null:
			push_warning("ScenarioLoader: unknown weapon '%s' on %s" % [wid, spec.id])
			continue
		a.weapons.append(w)
		a.magazines[wid] = int(spec.weapon_loadout[wid])
	a.sortie_loadout = a.magazines.duplicate()
	return a


## An aircraft a scenario places with no deck on the chart flew from a field beyond it, so it is
## already up: it has no hangar to wait in. Left stowed it would sit at its start position for the
## whole scenario, invisible and useless, which is the failure mode this exists to prevent.
static func _launch_off_map_aircraft(um: UnitManager) -> void:
	for a in um.units:
		if not a.alive or not a.is_aircraft() or a.home != null or a.flight_state != Unit.FlightState.STOWED:
			continue
		a.flight_state = Unit.FlightState.AIRBORNE
		a.altitude_m = a.spec.cruise_altitude_m
		a.ordered_altitude_m = a.spec.cruise_altitude_m
		if a.ordered_speed_kn <= 0.0:
			a.ordered_speed_kn = a.spec.cruise_speed_kn
			a.speed_kn = a.spec.cruise_speed_kn


## Two extra full wing reloads by default, in addition to weapons already on the aircraft.
## Scenario authors may provide exact limited stocks. These are game endurance budgets,
## never a claim about real carrier magazine capacities.
static func _stock_aviation(host: Unit, data: Dictionary) -> void:
	if host.spec.aircraft_capacity <= 0:
		return
	host.aviation_stores.clear()
	host.aviation_buoys = 0
	var reloads := maxi(int(data.get("aviation_reload_cycles", 2)), 0)
	for a in host.embarked:
		for wid: String in a.magazines:
			host.aviation_stores[wid] = int(host.aviation_stores.get(wid, 0)) + int(a.magazines[wid]) * reloads
		host.aviation_buoys += a.spec.sonobuoy_count * reloads
	if data.has("aviation_stores"):
		host.aviation_stores.clear()
		for wid: String in data["aviation_stores"]:
			host.aviation_stores[DataDB.RETIRED_WEAPONS.get(wid, wid)] = maxi(int(data["aviation_stores"][wid]), 0)
	host.aviation_buoys = maxi(int(data.get("aviation_buoys", host.aviation_buoys)), 0)


static func start_unix_time(scenario: Dictionary) -> int:
	var s: String = scenario.get("start_time_utc", "")
	return Time.get_unix_time_from_datetime_string(s) if s != "" else 0
