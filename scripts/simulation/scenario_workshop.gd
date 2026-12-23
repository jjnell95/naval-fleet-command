class_name ScenarioWorkshop
## Reproducible custom fleets and shared authoring validation. Recipes choose a force, not a
## scripted battle. Geography can be reused without inheriting a template's story or enemies.

const ShipNames := preload("res://scripts/simulation/ship_names.gd")
const REGIONS := ["north_atlantic", "west_pacific", "arabian_sea", "mediterranean"]
const MAX_AUTHORED_UNITS := 1000
const STANDARD_FLEET_OFFSET := Vector2(38, 6)
const CLOSE_SEPARATION_NM := 12
const WIDE_SEPARATION_NM := 140
## Geography only: each region borrows a shipped mission's coastline, never its forces or story.
## The Norwegian Sea comes from the 1990 carrier watch, whose open-water origin sits at 68°N 4°E.
const CHARTS := ["cold_war_03_carrier", "pacific_02_taiwan_strait", "gulf_01_hormuz", "med_01_tartus"]


static func recipe_unit_count(recipe: Dictionary) -> int:
	var count := 0
	for side: String in ["blue", "red"]:
		count += maxi(1, int(recipe.get(side + "_ships", 6)))
		count += clampi(int(recipe.get(side + "_subs", 1)), 0, FleetLayout.MAX_BOATS)
	return count


static func generate(recipe: Dictionary) -> Dictionary:
	if recipe_unit_count(recipe) > MAX_AUTHORED_UNITS or FleetClasses.problem(recipe) != "":
		return {}
	var seed_value := int(recipe.get("seed", 29))
	var cold := int(recipe.get("year", 2027)) == 1990
	var region := clampi(int(recipe.get("region", 0)), 0, REGIONS.size() - 1)
	var geography := ScenarioLoader.load_file("res://data/scenarios/%s.json" % CHARTS[region])
	var map_data: Dictionary = geography.get("map", {}).duplicate(true)
	map_data.erase("focus_center_nm")
	map_data.erase("focus_extent_nm")
	map_data["center_nm"] = [0, 0]
	map_data["extent_nm"] = clampf(float(recipe.get("extent_nm", 220)), 100, 1200)
	map_data["chart_region"] = REGIONS[region]
	var terrain: Dictionary = geography.get("terrain", {"land": []}).duplicate(true) if bool(recipe.get("coastlines", false)) else {"land": []}
	if not bool(recipe.get("coastlines", false)):
		map_data["labels"] = []
		map_data["open_water"] = true
	var name := str(recipe.get("name", "Fleet action %d" % seed_value))
	var sc := {
		"id": "custom_fleet_%d" % seed_value, "name": name, "seed": seed_value,
		"year": 1990 if cold else 2027, "era": "Cold War" if cold else "Modern",
		"start_time_utc": "%d-06-01T06:00:00" % (1990 if cold else 2027),
		"player_faction": "BLUE", "neutral_factions": ["NEUTRAL"],
		"theatre": REGIONS[region].replace("_", " ").capitalize(),
		"description": "A custom fleet action. You set the forces, plan and victory conditions. All combat performance is a game estimate.",
		"commander_intent": "Keep the force coherent, build the contact picture and protect the flagship.",
		"first_orders": ["Review the force in Fleet Operations (J).", "Set emissions and defensive policy before accelerating time.", "Save selection groups with Ctrl+1 to 9; recall with Alt+1 to 9."],
		"environment": {"sea_state": clampi(int(recipe.get("sea_state", 2)), 0, 6)},
		"map": map_data, "terrain": terrain, "victory_mode": "all", "units": [],
		"objectives": {"text": "Protect the flagship and defeat the opposing fleet.", "victory": [{"id": "defeat_red", "type": "force_destroyed", "faction": "RED", "text": "Defeat the opposing fleet"}], "loss": []},
		"recipe": recipe.duplicate(true),
	}
	var land: Array[Landmass] = []
	var occupied: Array[Vector2] = []
	for entry in terrain.get("land", []):
		land.append(Landmass.from_dict(entry))
	var opening_offset := STANDARD_FLEET_OFFSET
	if recipe.has("opening_separation_nm"):
		var distance_nm := clampf(float(recipe["opening_separation_nm"]), CLOSE_SEPARATION_NM, WIDE_SEPARATION_NM)
		opening_offset = opening_offset.normalized() * distance_nm * 0.5
	# Only a Battle Plan asks for a through route. Rotate the whole opening together
	# on coastal charts, before placing the columns, to keep the full transit at sea.
	var extension := float(recipe.get("transit_extension_nm", 0.0))
	if extension > 0.0:
		opening_offset = _transit_offset(opening_offset, extension, land)
		if not opening_offset.is_finite():
			return {}
	var roster := FleetClasses.draw(recipe)
	var register := ShipNames.new(seed_value) if bool(recipe.get("us_ship_names", false)) else null
	for faction: String in ["BLUE", "RED"]:
		var prefix := faction.to_lower()
		var stations: Array = roster[prefix].stations
		var count := stations.size()
		var origin := -opening_offset if faction == "BLUE" else opening_offset
		origin = _water_point(origin, land)
		var heading := 90.0 if faction == "BLUE" else 270.0
		if extension > 0.0:
			heading = Geo.vector_to_heading(-origin)
		# Old recipes and Battle Plans use numbered callsigns as objective keys.
		var named := faction == "BLUE" and register != null
		var names := PackedStringArray()
		var ahead := Geo.heading_to_vector(heading)
		var starboard := Geo.heading_to_vector(heading + 90.0)
		var guide := origin
		for i in count:
			var berth: Dictionary = stations[i]
			var pid: String = berth.platform
			var assigned: bool = berth.assigned
			var spec := DataDB.platform(pid)
			if spec == null:
				return {}
			var offset: Vector2 = berth.offset
			if berth.guide == i:
				guide = origin + ahead * berth.center.y + starboard * berth.center.x
			var station := guide + ahead * offset.y + starboard * offset.x
			var world := _water_point(station, land, occupied)
			if berth.guide == i:
				guide = world
			elif world != station:
				# A coast or a neighbouring group displaced this ship. Keep the
				# adjusted station when time starts instead of steering back onto land.
				offset = Vector2((world - guide).dot(starboard), (world - guide).dot(ahead))
			occupied.append(world)
			var use_name := named or (assigned and register != null and ShipNames.POOL.has(pid))
			names.append(register.next_name(spec) if use_name else "%s %02d" % [faction, i + 1])
			var unit := {"platform": pid, "callsign": names[i], "faction": faction,
				"position_nm": [world.x, world.y], "heading_deg": heading, "speed_kn": minf(spec.cruise_speed_kn, 16),
				"radar_on": true, "defence_policy": str(recipe.get("defence_policy", "balanced")),
				"defence_priority": 2 if berth.carrier else 0}
			if i == 0 and extension > 0.0:
				# The computer follows these legs both ways. A player still gives their own orders.
				var exit := -origin - origin.normalized() * extension
				unit["patrol_nm"] = [[exit.x, exit.y], [origin.x, origin.y]]
				unit["ai_posture"] = "breakout"
			if berth.guide != i:
				unit["formation_leader"] = names[berth.guide]
				unit["formation_offset_nm"] = [offset.x, offset.y]
			if berth.carrier:
				unit["air_wing"] = scaled_wing(spec, clampi(int(recipe.get("aircraft_per_carrier", 24)), 0, spec.aircraft_capacity), unit["callsign"])
			sc["units"].append(unit)
		if faction == "BLUE":
			sc["objectives"]["loss"].append({"id": "flagship_lost", "type": "unit_lost", "callsigns": [names[0]], "text": "Flagship lost"})
		var subs: Array = roster[prefix].boats
		var boats := subs.size()
		for i in boats:
			var pid: String = subs[i].platform
			var assigned: bool = subs[i].assigned
			var spec := DataDB.platform(pid)
			var berth: Vector2 = subs[i].offset
			if faction == "RED" and (count > FleetLayout.SINGLE_GROUP_LIMIT or boats > 12):
				berth.x = -berth.x
			var world := _water_point(origin + berth, land, occupied)
			occupied.append(world)
			var use_name := named or (assigned and register != null and ShipNames.POOL.has(pid))
			var callsign := register.next_name(spec) if use_name else "%s SUB %02d" % [faction, i + 1]
			sc["units"].append({"platform": pid, "callsign": callsign, "faction": faction,
				"position_nm": [world.x, world.y], "heading_deg": heading, "speed_kn": minf(8, spec.max_speed_kn) if assigned else 8, "depth_m": spec.patrol_depth_m, "radar_on": false})
	FleetLayout.fit_chart(map_data, sc.units)
	return sc


## Work only from the draft coast. The running game's Terrain may be a different ocean.
static func _transit_offset(offset: Vector2, extension: float, land: Array[Landmass]) -> Vector2:
	for step in 12:
		var axis := offset.rotated(deg_to_rad(15.0 * step))
		var end := axis + axis.normalized() * extension
		var clear := true
		var corridor := Rect2(-end, end * 2).abs().grow(2.0)
		for island in land:
			if not island.bounds.intersects(corridor, true):
				continue
			if island.contains(end) or island.contains(-end):
				clear = false
				break
			for i in island.points.size():
				var closest := Geometry2D.get_closest_points_between_segments(-end, end, island.points[i - 1], island.points[i])
				if closest[0].distance_squared_to(closest[1]) < 4.0:
					clear = false
					break
			if not clear:
				break
		if clear:
			return axis
	return Vector2.INF


## A library for these fictional forces, independent of the roll. A class match still
## requires evidence. Both sides can field the same 1990 carrier and its air wing.
static func brief_opposing_fleets(sc: Dictionary) -> void:
	var blue := {}
	var red := {}
	var shared := DataDB.platform("cw90_nimitz")
	for spec: PlatformSpec in DataDB.all_platforms():
		if spec.id == shared.id or shared.default_air_wing.has(spec.id):
			continue
		if spec.category == "hospital ship":
			blue[spec.id] = "NEUTRAL"
			red[spec.id] = "NEUTRAL"
		elif spec.nation in ["Russia", "USSR", "China"]:
			blue[spec.id] = "HOSTILE"
			red[spec.id] = "FRIENDLY"
		elif spec.nation == "USA":
			blue[spec.id] = "FRIENDLY"
			red[spec.id] = "HOSTILE"
	sc["recognition_affiliations"] = {"BLUE": blue, "RED": red}
	sc["recognition_note"] = "Recognized opposing military classes are hostile. Shared classes require independent identification."


static func scaled_wing(host: PlatformSpec, total: int, callsign: String) -> Array:
	var out: Array = []
	var original := 0
	for pid in host.default_air_wing:
		original += int(host.default_air_wing[pid])
	var remaining := mini(total, host.aircraft_capacity)
	for pid: String in host.default_air_wing:
		if remaining <= 0:
			break
		var n := mini(remaining, maxi(1, roundi(float(host.default_air_wing[pid]) / maxf(original, 1) * total)))
		out.append({"platform": pid, "count": n, "callsign": "%s %s" % [callsign, DataDB.platform(pid).short_name]})
		remaining -= n
	if remaining > 0 and not out.is_empty():
		out[0]["count"] += remaining
	return out


static func _water_point(start: Vector2, land: Array[Landmass], occupied: Array[Vector2] = []) -> Vector2:
	if not _on_land(start, land) and _clear_point(start, occupied):
		return start
	for ring in range(1, 81):
		for sector in 24:
			var p := start + Geo.heading_to_vector(sector * 15.0) * ring * 2.0
			if not _on_land(p, land) and _clear_point(p, occupied):
				return p
	return start


static func _clear_point(point: Vector2, occupied: Array[Vector2]) -> bool:
	for other in occupied:
		if point.distance_squared_to(other) < 0.64:
			return false
	return true


static func _on_land(point: Vector2, land: Array[Landmass]) -> bool:
	for l in land:
		if l.contains(point):
			return true
	return false


static func structural_problem(sc: Dictionary) -> String:
	for key: String in ["map", "environment", "objectives", "terrain"]:
		if sc.has(key) and typeof(sc[key]) != TYPE_DICTIONARY:
			return "%s must be an object" % key
	for key: String in ["id", "name", "player_faction", "victory_mode"]:
		if sc.has(key) and typeof(sc[key]) != TYPE_STRING:
			return "%s must be text" % key
	if sc.has("minefields"):
		var fields := MineManager.problem(sc["minefields"])
		if fields != "":
			return fields
	if sc.has("victory_mode") and sc["victory_mode"] not in ["all", "any"]:
		return "Choose all or any for victory mode"
	if not _valid_number(sc.get("map", {}).get("extent_nm", 220)) or float(sc.get("map", {}).get("extent_nm", 220)) <= 0:
		return "map.extent_nm needs a positive finite number"
	var map_data: Dictionary = sc.get("map", {})
	for key: String in ["anchor_lat", "anchor_lon", "focus_extent_nm"]:
		if map_data.has(key) and not _valid_number(map_data[key]):
			return "map.%s needs a finite number" % key
	for key: String in ["center_nm", "focus_center_nm"]:
		if map_data.has(key) and not _valid_pair(map_data[key]):
			return "map.%s needs two finite numbers" % key
	if map_data.has("chart_region") and typeof(map_data.chart_region) != TYPE_STRING:
		return "map.chart_region must be text"
	if map_data.has("open_water") and typeof(map_data.open_water) != TYPE_BOOL:
		return "map.open_water must be true or false"
	if map_data.has("charted_nm"):
		if typeof(map_data.charted_nm) != TYPE_ARRAY or map_data.charted_nm.size() != 4:
			return "map.charted_nm needs four finite numbers"
		for number in map_data.charted_nm:
			if not _valid_number(number):
				return "map.charted_nm needs four finite numbers"
	if typeof(map_data.get("labels", [])) != TYPE_ARRAY:
		return "map.labels must be an array"
	for label in map_data.get("labels", []):
		if typeof(label) != TYPE_DICTIONARY or typeof(label.get("text", "")) != TYPE_STRING or not _valid_pair(label.get("position_nm", null)):
			return "A map label needs text and a position with two finite numbers"
	var briefing := ScenarioLoader.briefing_problem(sc)
	if briefing != "":
		return briefing
	if typeof(sc.get("units", [])) != TYPE_ARRAY:
		return "units must be an array"
	for unit in sc.get("units", []):
		if typeof(unit) != TYPE_DICTIONARY:
			return "Every unit must be an object"
		if unit.has("follow_route") and typeof(unit["follow_route"]) != TYPE_BOOL:
			return "Unit follow_route must be true or false"
		for key: String in ["callsign", "platform", "faction", "home", "formation_leader", "defence_policy", "ai_plan", "ai_role", "airlift_to", "rescue_from", "evacuate_to"]:
			if unit.has(key) and typeof(unit[key]) != TYPE_STRING:
				return "Unit %s must be text" % key
		for key: String in ["heading_deg", "speed_kn", "depth_m", "editor_arrival_s", "decoys", "torpedo_decoys"]:
			if unit.has(key) and not _valid_number(unit[key]):
				return "Unit %s needs a finite number" % key
			if key != "heading_deg" and float(unit.get(key, 0)) < 0:
				return "Unit %s cannot be negative" % key
		for key: String in ["position_nm", "formation_offset_nm"]:
			if unit.has(key) and not _valid_pair(unit[key]):
				return "%s.%s needs two finite numbers" % [unit.get("callsign", "Unit"), key]
		for key: String in ["loadout", "aviation_stores"]:
			if unit.has(key) and typeof(unit[key]) != TYPE_DICTIONARY:
				return "%s.%s must be an object" % [unit.get("callsign", "Unit"), key]
			for wid in unit.get(key, {}):
				var rounds = unit[key][wid]
				if typeof(wid) != TYPE_STRING or not _valid_number(rounds) or float(rounds) < 0 or float(rounds) != floor(float(rounds)):
					return "%s.%s needs whole non-negative round counts" % [unit.get("callsign", "Unit"), key]
		if unit.has("air_wing") and typeof(unit["air_wing"]) != TYPE_ARRAY:
			return "air_wing must be an array"
		for wing in unit.get("air_wing", []):
			if typeof(wing) != TYPE_DICTIONARY or not _valid_number(wing.get("count", 1)):
				return "An air-wing entry needs a platform and numeric count"
			if typeof(wing.get("platform", "")) != TYPE_STRING or float(wing.get("count", 1)) < 0 or float(wing.get("count", 1)) != floor(float(wing.get("count", 1))):
				return "An air-wing entry needs a platform and whole non-negative count"
			var problem := structural_problem({"units": [{"callsign": "Air wing", "loadout": wing.get("loadout", {}), "patrol_nm": wing.get("patrol_nm", []), "ai_plan": wing.get("ai_plan", ""), "ai_role": wing.get("ai_role", "")}]})
			if problem != "":
				return problem
		if typeof(unit.get("patrol_nm", [])) != TYPE_ARRAY:
			return "patrol_nm must be an array"
		for leg in unit.get("patrol_nm", []):
			if not _valid_pair(leg):
				return "A patrol leg needs two finite numbers"
	if not _valid_pair(sc.get("map", {}).get("center_nm", [0, 0])):
		return "map.center_nm needs two finite numbers"
	if typeof(sc.get("events", [])) != TYPE_ARRAY:
		return "events must be an array"
	for event in sc.get("events", []):
		if typeof(event) != TYPE_DICTIONARY or typeof(event.get("reinforcements", [])) != TYPE_ARRAY:
			return "A wave needs an object with a reinforcements array"
		if not _valid_number(event.get("at_s", 0)) or float(event.get("at_s", 0)) < 0:
			return "A reinforcement wave needs a non-negative arrival time"
		var problem := structural_problem({"units": event.get("reinforcements", [])})
		if problem != "":
			return problem
		if event.has("variants"):
			if not event.variants is Array or (event.variants as Array).is_empty():
				return "Event variants must be a non-empty array"
			for variant in event.variants:
				if not variant is Dictionary:
					return "Each event variant must be an object"
				if not _valid_number(variant.get("weight", 1)):
					return "An event variant weight must be a finite number"
				if not variant.get("reinforcements", []) is Array:
					return "Event variant reinforcements must be an array"
				problem = structural_problem({"units": variant.get("reinforcements", [])})
				if problem != "":
					return "Event variant: " + problem
		for branch: Dictionary in [event] + event.get("variants", []):
			if not branch.has("objectives"):
				continue
			var changes: Variant = branch.objectives
			if not changes is Dictionary:
				return "Event objectives must be an object"
			if not changes.get("update", {}) is Dictionary:
				return "Event objectives.update must be an object"
			for key: String in ["add", "add_loss", "complete", "remove"]:
				if not changes.get(key, []) is Array:
					return "Event objectives.%s must be an array" % key
	# Opposing-force mission plans (AIPlan). The loader skips a malformed one with a warning; the
	# editor refuses it, so an author finds out before the plan silently does nothing.
	if typeof(sc.get("ai_plans", [])) != TYPE_ARRAY:
		return "ai_plans must be an array"
	for plan in sc.get("ai_plans", []):
		if typeof(plan) != TYPE_DICTIONARY:
			return "Every AI plan must be an object"
		var problem := AIPlan.definition_problem(plan)
		if problem != "":
			return problem
	if typeof(sc.get("terrain", {}).get("land", [])) != TYPE_ARRAY:
		return "terrain.land must be an array"
	for island in sc.get("terrain", {}).get("land", []):
		if typeof(island) != TYPE_DICTIONARY or typeof(island.get("points_nm", [])) != TYPE_ARRAY:
			return "A coastline needs an object with points_nm vertices"
		for point in island.get("points_nm", []):
			if not _valid_pair(point):
				return "A coastline vertex needs two finite numbers"
		if not _valid_number(island.get("elevation_m", 150)):
			return "A coastline elevation needs a finite number"
	return ""


static func _valid_pair(value) -> bool:
	if typeof(value) != TYPE_ARRAY or value.size() != 2:
		return false
	for number in value:
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)):
			return false
	return true


static func _valid_number(value) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


## A callsign is a key shared by several parts of an authored mission. Only update fields
## that resolve a unit by name. Briefings, event IDs and squadron names are authored separately.
static func rename_unit(sc: Dictionary, unit: Dictionary, new_name: String) -> String:
	if new_name.strip_edges() == "":
		return "Enter a callsign for this unit"
	var old: String = unit.get("callsign", "")
	var events := _records(sc.get("events"))
	for event: Dictionary in events.duplicate():
		events.append_array(_records(event.get("variants")))
	var units := _records(sc.get("units"))
	for event: Dictionary in events:
		units.append_array(_records(event.get("reinforcements")))
	var unique_old := old.strip_edges() != ""
	for other: Dictionary in units:
		if is_same(other, unit):
			continue
		var name := str(other.get("callsign", ""))
		if name.strip_edges() == new_name:
			return "Callsign %s is already in use" % new_name
		if name == old:
			unique_old = false
	unit["callsign"] = new_name
	# An imported unnamed or duplicate unit can be repaired without taking another unit's links.
	if not unique_old:
		return ""
	# Only follow the ship for exact workshop-generated flight names.
	# A manually assigned flight or squadron keeps its own name.
	if sc.has("recipe"):
		for det: Dictionary in _records(unit.get("air_wing")):
			var plane := DataDB.platform(str(det.get("platform", "")))
			if plane != null and det.get("callsign", "") == "%s %s" % [old, plane.short_name]:
				det.callsign = "%s %s" % [new_name, plane.short_name]
	for member: Dictionary in units:
		for key: String in ["home", "formation_leader", "airlift_to", "rescue_from", "evacuate_to"]:
			if member.get(key) == old:
				member[key] = new_name
	var objectives: Dictionary = sc.get("objectives", {})
	for key: String in ["victory", "loss"]:
		for objective: Dictionary in _records(objectives.get(key)):
			_rename_objective_units(objective, old, new_name)
	for plan: Dictionary in _records(sc.get("ai_plans")):
		for key: String in ["units", "protect", "recon"]:
			_replace_names(plan.get(key), old, new_name)
		for entry: Dictionary in _records(plan.get("recon")):
			if entry.get("base") == old:
				entry["base"] = new_name
	for event: Dictionary in events:
		for key: String in ["when", "unless"]:
			_rename_objective_units(event.get(key), old, new_name)
		for item: Dictionary in _records(event.get("intel")):
			if item.get("target") == old:
				item["target"] = new_name
		for item: Dictionary in _records(event.get("ready")):
			if item.get("host") == old:
				item["host"] = new_name
		for item: Dictionary in _records(event.get("ai")):
			_replace_names(item.get("units"), old, new_name)
		var changes: Variant = event.get("objectives")
		if changes is Dictionary:
			for key: String in ["add", "add_loss"]:
				for objective: Dictionary in _records(changes.get(key)):
					_rename_objective_units(objective, old, new_name)
			var updates: Variant = changes.get("update")
			if updates is Dictionary:
				for patch: Variant in updates.values():
					_rename_objective_units(patch, old, new_name)
	return ""


static func _records(value: Variant) -> Array:
	if value is Array:
		return value.filter(func(item: Variant) -> bool: return item is Dictionary)
	return []


static func _replace_names(names: Variant, old: String, new_name: String) -> void:
	if names is Array:
		for i in names.size():
			if names[i] is String and names[i] == old:
				names[i] = new_name


static func _rename_objective_units(objective: Variant, old: String, new_name: String) -> void:
	if objective is Dictionary:
		_replace_names(objective.get("callsigns"), old, new_name)
		for child: Dictionary in _records(objective.get("of")):
			_rename_objective_units(child, old, new_name)


## After structural validation, count the opening fleet plus the largest possible wave per
## event. A variant replaces the base wave when it supplies one and otherwise inherits it.
## Names are reserved across events, while two alternatives in one event may reuse a name.
## A flight with a home takes a berth there. Count it here once instead of
## searching the entire fleet again for every ship and shore station.
static func authored_roster(sc: Dictionary) -> Dictionary:
	var opening: Array = sc.get("units", [])
	var count := opening.size()
	var names := {}
	var based := {}
	var problem := ""
	for unit: Dictionary in opening:
		_book_aircraft(based, unit)
		names[str(unit.get("callsign", "")).strip_edges()] = true
	for event: Dictionary in sc.get("events", []):
		var base: Array = event.get("reinforcements", [])
		var options: Array = event.get("variants", [{}])
		var event_names := {}
		var most_by_home := {}
		var last_by_home := {}
		var maximum := 0
		var last_size := 0
		var weighted := false
		for option: Dictionary in options:
			var rows: Array = option.get("reinforcements", base)
			last_size = rows.size()
			var possible := float(option.get("weight", 1.0)) > 0.0
			if possible:
				weighted = true
				maximum = maxi(maximum, rows.size())
			var branch_names := {}
			last_by_home = {}
			for unit: Dictionary in rows:
				_book_aircraft(last_by_home, unit)
				var name := str(unit.get("callsign", "")).strip_edges()
				if problem.is_empty() and (name.is_empty() or names.has(name) or branch_names.has(name)):
					problem = "Every unit needs a unique callsign: %s" % name
				branch_names[name] = true
			event_names.merge(branch_names)
			if possible:
				for home in last_by_home:
					most_by_home[home] = maxi(most_by_home.get(home, 0), last_by_home[home])
		# The event director falls back to its last variant if none has positive weight.
		count += maximum if weighted else last_size
		names.merge(event_names)
		var reservations := most_by_home if weighted else last_by_home
		for home in reservations:
			based[home] = int(based.get(home, 0)) + int(reservations[home])
	return {"count": count, "names": names, "problem": problem, "based": based}


static func _book_aircraft(based: Dictionary, unit: Dictionary) -> void:
	var home := str(unit.get("home", ""))
	if not home.is_empty():
		based[home] = int(based.get(home, 0)) + 1


static func validate(sc: Dictionary) -> String:
	var problem := structural_problem(sc)
	if problem != "":
		return problem
	if str(sc.get("name", "")).strip_edges() == "":
		return "Give the mission a name"
	var units: Array = sc.get("units", []).duplicate(true)
	var arrivals: Dictionary = {}
	var player_count := 0
	for u: Dictionary in sc.get("units", []):
		arrivals[str(u.get("callsign", ""))] = float(u.get("editor_arrival_s", 0))
		if u.get("faction", "BLUE") == sc.get("player_faction", "BLUE") and float(u.get("editor_arrival_s", 0)) == 0:
			player_count += 1
	for event in sc.get("events", []):
		units.append_array(event.get("reinforcements", []))
		for u: Dictionary in event.get("reinforcements", []):
			arrivals[str(u.get("callsign", ""))] = float(event.get("at_s", 0))
	var roster := authored_roster(sc)
	if roster.count > MAX_AUTHORED_UNITS:
		return "A mission can contain up to %d authored units, including reinforcements" % MAX_AUTHORED_UNITS
	if roster.problem != "":
		return roster.problem
	var names: Dictionary = {}
	var land: Array[Landmass] = []
	for entry in sc.get("terrain", {}).get("land", []):
		var island := Landmass.from_dict(entry)
		if not island.valid():
			return "A coastline needs at least three vertices"
		land.append(island)
	for u: Dictionary in units:
		var name := str(u.get("callsign", "")).strip_edges()
		if name == "" or names.has(name):
			return "Every unit needs a unique callsign: %s" % name
		names[name] = u
		var spec := DataDB.platform(str(u.get("platform", "")))
		if spec == null:
			return "Unknown platform on %s" % name
		if spec.domain != "air" and not u.has("position_nm"):
			return "%s needs a chart position" % name
		if float(u.get("speed_kn", 0)) < 0 or float(u.get("speed_kn", 0)) > spec.max_speed_kn:
			return "%s speed exceeds its platform limit" % name
		var cells := 0
		for wid: String in u.get("loadout", spec.weapon_loadout):
			var weapon := DataDB.weapon(wid)
			var rounds := int(u.get("loadout", spec.weapon_loadout)[wid])
			if weapon == null or not spec.weapon_loadout.has(wid) or rounds < 0:
				return "%s has an incompatible weapon fit: %s" % [name, wid]
			if weapon.vls_pack > 0:
				cells += ceili(float(rounds) / weapon.vls_pack)
			if (weapon.vls_pack <= 0 or spec.vls_cells <= 0) and rounds > int(spec.weapon_loadout[wid]):
				return "%s exceeds the installed %s magazine" % [name, wid]
		if spec.vls_cells > 0 and cells > spec.vls_cells:
			return "%s needs %d VLS cells, but has %d" % [name, cells, spec.vls_cells]
		if spec.domain in ["surface", "subsurface"]:
			var point: Array = u.get("position_nm", [0, 0])
			if _on_land(Vector2(point[0], point[1]), land):
				return "%s starts ashore" % name
			for leg in u.get("patrol_nm", []):
				if _on_land(Vector2(leg[0], leg[1]), land):
					return "%s patrol waypoint is ashore" % name
	if player_count == 0:
		return "Place a player unit at the start of the mission"
	for u: Dictionary in units:
		var leader_name := str(u.get("formation_leader", ""))
		if leader_name == "":
			continue
		if not names.has(leader_name) or leader_name == u["callsign"]:
			return "%s needs a different existing formation leader" % u["callsign"]
		var leader: Dictionary = names[leader_name]
		if leader.get("faction", "BLUE") != u.get("faction", "BLUE") or DataDB.platform(str(leader["platform"])).domain != DataDB.platform(str(u["platform"])).domain:
			return "%s needs a friendly formation leader in the same domain" % u["callsign"]
		if float(arrivals[leader_name]) > float(arrivals[u["callsign"]]):
			return "%s arrives before its formation leader" % u["callsign"]
		var visited: Dictionary = {u["callsign"]: true}
		var next := leader_name
		while next != "" and names.has(next):
			if visited.has(next):
				return "Formation leaders form a cycle"
			visited[next] = true
			next = str(names[next].get("formation_leader", ""))
	for u: Dictionary in units:
		var spec := DataDB.platform(str(u["platform"]))
		var embarked := int(roster.based.get(u["callsign"], 0))
		for entry in u.get("air_wing", []):
			if typeof(entry) != TYPE_DICTIONARY:
				return "Every air-wing entry needs a platform and count"
			var aircraft := DataDB.platform(str(entry.get("platform", "")))
			if not spec.can_operate(aircraft) or int(entry.get("count", 1)) < 0:
				return "%s cannot operate that air-wing entry" % u["callsign"]
			for wid: String in entry.get("loadout", {}):
				if not aircraft.weapon_loadout.has(wid) or int(entry["loadout"][wid]) > int(aircraft.weapon_loadout[wid]):
					return "%s air wing has an incompatible weapon fit" % u["callsign"]
			embarked += int(entry.get("count", 1))
		if embarked > spec.aircraft_capacity:
			return "%s air wing exceeds %d aircraft" % [u["callsign"], spec.aircraft_capacity]
		var source := str(u.get("rescue_from", ""))
		if source != "":
			if not names.has(source) or source == u["callsign"] or names[source].get("faction", "BLUE") != u.get("faction", "BLUE"):
				return "%s needs a different friendly rescue ship" % u["callsign"]
			if spec.aircraft_capacity <= 0 or int(names[source].get("awaiting_rescue", 0)) <= 0:
				return "%s needs a departure base and people awaiting rescue on %s" % [u["callsign"], source]
		var receiver := str(u.get("evacuate_to", ""))
		if receiver != "":
			if not names.has(receiver) or receiver == u["callsign"] or names[receiver].get("faction", "BLUE") != u.get("faction", "BLUE"):
				return "%s needs a different friendly evacuation destination" % u["callsign"]
			var field := DataDB.platform(str(names[receiver]["platform"]))
			if spec.flight_facility() != "airfield" or field.flight_facility() != "airfield" or int(u.get("awaiting_evacuation", 0)) < 1:
				return "%s needs two airfields and people awaiting evacuation" % u["callsign"]
		var delivery := str(u.get("airlift_to", ""))
		if delivery != "":
			if not names.has(delivery) or delivery == u["callsign"] or names[delivery].get("faction", "BLUE") != u.get("faction", "BLUE"):
				return "%s needs a different friendly airlift destination" % u["callsign"]
			var destination := DataDB.platform(str(names[delivery]["platform"]))
			if spec.aircraft_capacity <= 0 or destination.aircraft_capacity <= 0:
				return "%s needs flight facilities at both ends of the airlift" % u["callsign"]
		var home_name := str(u.get("home", ""))
		if home_name != "":
			if not names.has(home_name):
				return "%s has no home %s" % [u["callsign"], home_name]
			var host: Dictionary = names[home_name]
			if host.get("faction", "BLUE") != u.get("faction", "BLUE") or not DataDB.platform(str(host["platform"])).can_operate(spec):
				return "%s needs a compatible friendly deck" % u["callsign"]
			if float(arrivals[home_name]) > float(arrivals[u["callsign"]]):
				return "%s arrives before its home base" % u["callsign"]
	var objectives: Dictionary = sc.get("objectives", {})
	if objectives.get("victory", []).is_empty():
		return "Add a victory task"
	# Named air-wing entries are real aircraft as soon as their host
	# loads. Keep them out of formation, base and AI plan validation.
	var task_names := names
	var ambiguous := {}
	var flights_indexed := false
	var ids: Dictionary = {}
	for o: Dictionary in objectives.get("victory", []):
		var id := str(o.get("id", ""))
		if id == "" or ids.has(id):
			return "Victory tasks need unique IDs"
		ids[id] = o
	for key: String in ["victory", "loss"]:
		for o: Dictionary in objectives.get(key, []):
			if str(o.get("caused_by", "")) != "":
				if o.get("type", "") != "unit_lost":
					return "A caused_by filter is only supported on a unit-lost task"
				if o.get("callsigns", []).is_empty():
					return "An attributed-loss task needs named units"
				if not units.any(func(u: Dictionary) -> bool: return u.get("faction", "BLUE") == o["caused_by"]):
					return "An attributed-loss task needs an existing responsible faction"
			if o.get("type", "") == "force_destroyed" and not units.any(func(u: Dictionary) -> bool: return u.get("faction", "BLUE") == o.get("faction", "RED")):
				return "A destroy-force task needs an opposing force"
			for callsign in o.get("callsigns", []):
				if not flights_indexed and not names.has(callsign):
					task_names = _include_flights(names, units, ambiguous)
					flights_indexed = true
				if not task_names.has(callsign):
					return "An objective names missing unit %s" % callsign
				if ambiguous.has(callsign):
					return "An objective needs a unique aircraft callsign: %s" % callsign
				if o.has("opposed_by") and task_names[callsign].get("faction", "BLUE") != ("BLUE" if o.opposed_by == "RED" else "RED"):
					return "%s cannot hold this station against %s" % [callsign, o.opposed_by]
			if o.has("opposed_by") and o.get("callsigns", []).is_empty() and o.get("faction", sc.get("player_faction", "BLUE")) == o.opposed_by:
				return "Objective opposed_by must differ from the side holding the area"
			var named_problem := _named_task_problem(o, task_names, sc.get("events", []))
			if named_problem != "":
				return named_problem
			if o.has("center_nm") and not _valid_pair(o["center_nm"]):
				return "An objective area needs two finite coordinates"
			if o.has("radius_nm") and float(o["radius_nm"]) <= 0:
				return "An objective area needs a positive radius"
			for prerequisite in o.get("after", []):
				if not ids.has(prerequisite):
					return "Unknown task prerequisite %s" % prerequisite
	for id: String in ids:
		if _cycle(id, ids, {}):
			return "Task prerequisites form a cycle"
	var plans_problem := _plans_problem(sc, names, units)
	if plans_problem != "":
		return plans_problem
	var events_problem := OperationDirector.event_problem(sc)
	if events_problem != "":
		return events_problem
	# Include reserve stock and every possible reinforcement, even in a variant.
	return ScenarioLoader.refusal(sc)


## Called only after the editor has checked wing types and capacity.
static func _include_flights(names: Dictionary, units: Array, ambiguous: Dictionary) -> Dictionary:
	var indexed := names.duplicate()
	for host: Dictionary in units:
		for entry: Dictionary in host.get("air_wing", []):
			for callsign in ScenarioLoader.flight_names(entry, int(entry.get("count", 1))):
				if names.has(callsign):
					continue
				if indexed.has(callsign):
					ambiguous[callsign] = true
				else:
					indexed[callsign] = {"platform": entry.platform, "faction": host.get("faction", "BLUE")}
	return indexed


## A named task can count each unit only once. The roster includes scheduled arrivals.
## Leave whole-faction tasks to the referee, since launches can add eligible units.
static func _named_task_problem(task: Dictionary, names: Dictionary, events: Array) -> String:
	var selected: Array = task.get("callsigns", [])
	if task.type == "people_evacuated":
		var queue := 0
		for name in names:
			var origin: Dictionary = names[name]
			if selected.is_empty() and origin.get("faction", "BLUE") != task.get("faction", ""):
				continue
			if not selected.is_empty() and not selected.has(name):
				continue
			if selected.has(name) and DataDB.platform(str(origin.platform)).flight_facility() != "airfield":
				return "%s must be a departure airfield for evacuation" % name
			queue += int(origin.get("awaiting_evacuation", 0))
		if queue < int(task.get("count", 1)):
			return "Only %d people awaiting evacuation in this group" % queue
		return ""
	if task.type == "people_rescued":
		var waiting := 0
		for name in names:
			var ship: Dictionary = names[name]
			if selected.is_empty() and ship.get("faction", "") != task.get("faction", ""):
				continue
			if not selected.is_empty() and not selected.has(name):
				continue
			if selected.has(name) and DataDB.platform(str(ship.platform)).domain != "surface":
				return "%s must be a surface ship to supply a rescue task" % name
			waiting += int(ship.get("awaiting_rescue", 0))
		if waiting < int(task.get("count", 1)):
			return "Only %d people awaiting rescue in this group" % waiting
		return ""
	if task.type == "supplies_delivered":
		for name in selected:
			if DataDB.platform(str(names[name].platform)).aircraft_capacity <= 0:
				return "%s needs a flight facility to receive deliveries" % name
		return ""
	if selected.is_empty() or task.type not in ["reach_area", "hold_area", "aircraft_recovered"]:
		return ""
	var contest := task.has("opposed_by")
	var recovery: bool = task.type == "aircraft_recovered"
	var allowed_domains := ["air"] if recovery else (["surface", "air"] if contest else [])
	var eligible := {}
	for callsign: String in selected:
		var domain := DataDB.platform(names[callsign].platform).domain
		if allowed_domains.is_empty() or domain in allowed_domains:
			eligible[callsign] = true
	var count := int(task.get("count", 1))
	var lead := int(task.get("advantage", 1))
	if eligible.size() >= maxi(count, lead):
		return ""
	# A scripted order may replace the named group, lower the requirement or resolve the task.
	var id := str(task.get("id", ""))
	for event: Dictionary in events:
		for branch: Dictionary in [event] + event.get("variants", []):
			var changes: Dictionary = branch.get("objectives", {})
			if id in changes.get("complete", []) or id in changes.get("remove", []):
				return ""
			var patch: Variant = changes.get("update", {}).get(id)
			if patch is Dictionary and (patch.has("callsigns") or patch.has("count") or patch.has("advantage")):
				return ""
		# A variant may send a different class under the same callsign.
		for variant: Dictionary in event.get("variants", []):
			for unit: Dictionary in variant.get("reinforcements", []):
				if not selected.has(unit.get("callsign", "")):
					continue
				var spec := DataDB.platform(unit.get("platform", ""))
				if spec != null and spec.domain in allowed_domains:
					eligible[unit.callsign] = true
	if eligible.size() >= maxi(count, lead):
		return ""
	if eligible.is_empty():
		return "Task '%s' needs %s. Change the selected unit." % [id, "an aircraft to recover" if recovery else "a ship or aircraft to contest this area"]
	var group := "aircraft" if recovery else ("ships or aircraft" if contest else "platforms")
	var need := "a minimum lead of %d" % lead if lead > count else "%d %s" % [count, group]
	var hint := "Only one selected unit qualifies." if eligible.size() == 1 else "Only %d selected units qualify." % eligible.size()
	return "Task '%s' needs %s. %s" % [id, need, hint]


## Every opposing-force plan names units that exist and are on its side and has what its kind needs;
## every unit or air-wing entry tagged for a plan names one that exists for its own side. Plan
## callsigns are scenario units and reinforcements: an embarked aircraft joins a plan with its deck,
## or by a tag on its air-wing entry.
static func _plans_problem(sc: Dictionary, names: Dictionary, units: Array) -> String:
	var plans: Dictionary = {}
	for plan: Dictionary in sc.get("ai_plans", []):
		var pid := str(plan["id"])
		if plans.has(pid):
			return "AI plan IDs must be unique: %s" % pid
		plans[pid] = plan
		var side := str(plan["faction"])
		if sc.get("neutral_factions", []).has(side):
			return "AI plan %s cannot belong to a neutral side" % pid
		var named: Array = []
		named.append_array(plan.get("units", []))
		named.append_array(plan.get("protect", []))
		for entry in plan.get("recon", []):
			if typeof(entry) == TYPE_STRING:
				named.append(entry)
				continue
			named.append(entry["base"])
			if DataDB.platform(str(entry["platform"])) == null:
				return "AI plan %s asks for reconnaissance by unknown aircraft %s" % [pid, entry["platform"]]
			if not plan.has("objective_nm"):
				return "AI plan %s needs an objective for its air reconnaissance" % pid
		for callsign in named:
			if not names.has(callsign):
				return "AI plan %s names missing unit %s" % [pid, callsign]
			if str(names[callsign].get("faction", "BLUE")) != side:
				return "AI plan %s names %s, which is not on its side" % [pid, callsign]
		match str(plan["kind"]):
			"protect_breakout":
				if plan.get("protect", []).is_empty():
					return "AI plan %s needs the units it protects" % pid
			"defend_installation":
				if not plan.has("objective_nm") and plan.get("protect", []).is_empty():
					return "AI plan %s needs an objective or an installation to defend" % pid
	for u: Dictionary in units:
		var tagged: Array = [u]
		for entry in u.get("air_wing", []):
			if typeof(entry) == TYPE_DICTIONARY:
				tagged.append(entry)
		for entry: Dictionary in tagged:
			var pid := str(entry.get("ai_plan", ""))
			if pid != "" and (not plans.has(pid) or str(plans[pid]["faction"]) != str(u.get("faction", "BLUE"))):
				return "%s is tagged for missing AI plan %s" % [u.get("callsign", "A unit"), pid]
			var role := str(entry.get("ai_role", ""))
			if role != "" and not AIPlan.ROLES.has(role):
				return "%s has unknown AI role %s" % [u.get("callsign", "A unit"), role]
	return ""


static func _cycle(id: String, ids: Dictionary, visited: Dictionary) -> bool:
	if visited.has(id):
		return true
	var next := visited.duplicate()
	next[id] = true
	for parent: String in ids[id].get("after", []):
		if _cycle(parent, ids, next):
			return true
	return false


## Wave units remain editable on the chart. Export turns their arrival times into runtime events
## and gates destroy-force tasks until that faction's final scheduled wave has arrived.
static func export_scenario(sc: Dictionary) -> Dictionary:
	var out := sc.duplicate(true)
	var opening: Array = []
	var waves: Dictionary = {}
	var latest: Dictionary = {}
	var events: Array = out.get("events", []).duplicate(true)
	for u: Dictionary in out.get("units", []):
		var arrival := maxf(float(u.get("editor_arrival_s", 0)), 0)
		u.erase("editor_arrival_s")
		if arrival <= 0:
			opening.append(u)
		else:
			var key := str(int(arrival))
			if not waves.has(key):
				waves[key] = []
			waves[key].append(u)
			var faction := str(u.get("faction", "RED"))
			latest[faction] = maxf(float(latest.get(faction, 0)), arrival)
	for key: String in waves:
		events.append({"id": "editor_wave_%s" % key, "editor_wave": true, "at_s": int(key), "reinforcements": waves[key]})
	for event: Dictionary in events:
		for u: Dictionary in event.get("reinforcements", []):
			var faction := str(u.get("faction", "RED"))
			latest[faction] = maxf(float(latest.get(faction, 0)), float(event.get("at_s", 0)))
	var gates: Array = []
	for o: Dictionary in out.get("objectives", {}).get("victory", []):
		var faction := str(o.get("faction", "RED"))
		if o.get("type", "") == "force_destroyed" and float(latest.get(faction, 0)) > 0:
			var gate := "waves_arrived_%s" % faction.to_lower()
			var after: Array = o.get("after", []).duplicate()
			if not after.has(gate):
				after.append(gate)
			o["after"] = after
			var exists := false
			for existing in gates:
				exists = exists or existing["id"] == gate
			for existing in out["objectives"]["victory"]:
				exists = exists or existing.get("id", "") == gate
			if not exists:
				gates.append({"id": gate, "type": "time_elapsed", "seconds": latest[faction], "phase_only": true, "text": "All %s reinforcement waves have arrived" % faction})
	if not gates.is_empty():
		out["objectives"]["victory"].append_array(gates)
	out["units"] = opening
	out["events"] = events
	return out
