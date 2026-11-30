extends RefCounted
## What a catalogue entry still lacks before it is a first-class citizen: a model, its pictures,
## the rows the art pipeline, the score, the 3D paint, the recognition brief and the Fleet
## Workshop keep by hand. `report()` reads the catalogue as the game loads it (DataDB) and
## returns every gap by id; tools/catalogue/check.gd prints it and tests/test_catalogue_check.gd
## fails on it. A gap's text names the file to edit or the command to run.
##
## A gap fails the check. A note is worth knowing and fails nothing.

const SIDECAR := "res://tools/art/render_manifest.json"
const MODEL_MANIFEST := "res://assets/models/manifest.json"
const COLD_WAR_MANIFEST := "res://data/cold_war_1990_manifest.json"
const THEATRES_MANIFEST := "res://data/theatres_2027_manifest.json"
const BRIEF_NATIONS := "res://tools/scenarios/recognition_nations.json"
const SCENARIOS := "res://data/scenarios"
const COLD_WAR_DIR := "res://data/platforms/cold_war/"
const THEATRES_DIR := "res://data/platforms/theatres/"
const PLATFORM_VIEWS := ["beauty", "thumb", "profile", "plan"]
const WEAPON_VIEWS := ["beauty", "thumb"]
const HULL_DOMAINS := ["surface", "subsurface"]
## Ids that are not catalogue entries but own files or rows of their own.
const GENERAL := "(catalogue)"


## {"gaps": {id: [text]}, "notes": {id: [text]}, "platforms": n, "weapons": n, "sensors": n}
static func report() -> Dictionary:
	var out := {"gaps": {}, "notes": {}}
	var platforms := {}
	for p: PlatformSpec in DataDB.all_platforms():
		platforms[p.id] = p
	var weapons := {}
	for w: WeaponSpec in DataDB.all_weapons():
		weapons[w.id] = w
	var sensors := _sensor_ids()
	out["platforms"] = platforms.size()
	out["weapons"] = weapons.size()
	out["sensors"] = sensors.size()
	var sidecar: Dictionary = _json(SIDECAR, {})
	var model_rows := {}
	for row: Dictionary in _json(MODEL_MANIFEST, []):
		model_rows[row.get("id", "")] = row
	_check_references(out, platforms, weapons, sensors)
	_check_art(out, platforms, weapons, sidecar, model_rows)
	_check_manifests(out, platforms, weapons, sensors)
	_check_scoring_and_paint(out, platforms)
	_check_brief(out, platforms)
	_check_workshop(out, platforms)
	return out


static func gap_count(result: Dictionary) -> int:
	var n := 0
	for id in result["gaps"]:
		n += result["gaps"][id].size()
	return n


## The report as lines, sorted by id; `only` limits it to those ids (and the general rows).
static func lines(result: Dictionary, only: Array = [], with_notes := false) -> Array[String]:
	var text: Array[String] = []
	for kind: String in ["gaps", "notes"] if with_notes else ["gaps"]:
		var ids: Array = result[kind].keys()
		ids.sort()
		for id: String in ids:
			if not only.is_empty() and not only.has(id) and id != GENERAL:
				continue
			for line: String in result[kind][id]:
				text.append("%s %s: %s" % ["GAP " if kind == "gaps" else "note", id, line])
	return text


static func _gap(out: Dictionary, id: String, text: String) -> void:
	if not out["gaps"].has(id):
		out["gaps"][id] = []
	out["gaps"][id].append(text)


static func _note(out: Dictionary, id: String, text: String) -> void:
	if not out["notes"].has(id):
		out["notes"][id] = []
	out["notes"][id].append(text)


static func _json(path: String, fallback: Variant) -> Variant:
	if not FileAccess.file_exists(path):
		return fallback
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return fallback if parsed == null else parsed


static func _sensor_ids() -> Dictionary:
	var ids := {}
	for name in ResourceLoader.list_directory(DataDB.SENSOR_ROOT):
		if name.ends_with(".tres"):
			var id := name.get_basename()
			if DataDB.sensor(id) != null:
				ids[id] = true
			else:
				ids[id] = false
	return ids


# --- References -------------------------------------------------------------------------------

static func _check_references(out: Dictionary, platforms: Dictionary, weapons: Dictionary, sensors: Dictionary) -> void:
	for id: String in sensors:
		if not sensors[id]:
			_gap(out, id, "data/sensors/%s.tres does not load under that id (the file name and the id field must agree)" % id)
	for id: String in platforms:
		var p: PlatformSpec = platforms[id]
		if p.resource_path.get_file().get_basename() != id:
			_gap(out, id, "%s is not named after its id" % p.resource_path)
		for sid: String in p.sensor_ids:
			if DataDB.sensor(sid) == null:
				_gap(out, id, "sensor_ids names %s, which is not a sensor" % sid)
		for wid: String in p.weapon_loadout:
			if not weapons.has(wid):
				_gap(out, id, "weapon_loadout names %s, which is not a weapon" % wid)
		for field: String in ["launcher_groups", "weapon_mount_arcs"]:
			for wid: String in p.get(field):
				if not p.weapon_loadout.has(wid):
					_gap(out, id, "%s names %s, which the loadout does not carry" % [field, wid])
		for aid: String in p.default_air_wing:
			if not platforms.has(aid):
				_gap(out, id, "default_air_wing names %s, which is not a platform" % aid)
			elif (platforms[aid] as PlatformSpec).domain != "air":
				_gap(out, id, "default_air_wing names %s, which is not an aircraft" % aid)
	for id: String in weapons:
		var w: WeaponSpec = weapons[id]
		if w.resource_path.get_file().get_basename() != id:
			_gap(out, id, "%s is not named after its id" % w.resource_path)
		if w.delivery_payload_id != "" and not weapons.has(w.delivery_payload_id):
			_gap(out, id, "delivery_payload_id names %s, which is not a weapon" % w.delivery_payload_id)


# --- Models, pictures and the art pipeline's rows -----------------------------------------------

static func _check_art(out: Dictionary, platforms: Dictionary, weapons: Dictionary, sidecar: Dictionary, model_rows: Dictionary) -> void:
	var build := "python3 tools/art/build_models.py %s"
	var render := "then the render (assets/README.md): godot --script tools/art/render_assets.gd -- %s"
	for id: String in platforms.keys() + weapons.keys():
		var weapon := weapons.has(id)
		var kind := "weapon" if weapon else "platform"
		var folder := "weapons" if weapon else "platforms"
		var model := "res://assets/models/%s.glb" % id
		if not FileAccess.file_exists(model):
			_gap(out, id, "no model assets/models/%s.glb: %s" % [id, build % id])
		else:
			if not FileAccess.file_exists(model + ".import"):
				_gap(out, id, "assets/models/%s.glb is not imported: godot --headless --path . --import --quit" % id)
			for material: String in _model_materials(model):
				if not WorldMaterials.TABLE.has(material):
					_gap(out, id, "model material '%s' has no finish in WorldMaterials.TABLE (scripts/ui/world_materials.gd)" % material)
		var missing: Array[String] = []
		for view: String in WEAPON_VIEWS if weapon else PLATFORM_VIEWS:
			var png := "res://assets/%s/%s_%s.png" % [folder, id, view]
			if not FileAccess.file_exists(png):
				missing.append(view)
			elif not FileAccess.file_exists(png + ".import") or not FileAccess.get_file_as_string(png + ".import").contains("\npath="):
				_gap(out, id, "%s picture is not imported: godot --headless --path . --import --quit" % view)
		if not missing.is_empty():
			_gap(out, id, "no %s picture in assets/%s: %s" % [", ".join(missing), folder, render % id])
		if not weapon:
			var limit := "process/size_limit=%d" % PlatformArt.PLAN_IMPORT_LIMIT
			var plan_import := "res://assets/platforms/%s_plan.png.import" % id
			if FileAccess.file_exists(plan_import) and not ("\n" + FileAccess.get_file_as_string(plan_import)).contains("\n" + limit + "\n"):
				_gap(out, id, "assets/platforms/%s_plan.png.import lacks %s (the render sets it; by hand, edit the line and import again)" % [id, limit])
		# The render sidecar: what a render-only run knows about the model.
		if not sidecar.has(id):
			_gap(out, id, "no row in tools/art/render_manifest.json: %s (or --sidecar for a model with no builder)" % (build % id))
		else:
			var row: Dictionary = sidecar[id]
			if row.get("kind", "") != kind:
				_gap(out, id, "render_manifest.json says kind '%s', the catalogue says %s" % [row.get("kind", ""), kind])
			if not weapon:
				var domain: String = (platforms[id] as PlatformSpec).domain
				if row.get("domain", "") != domain:
					_gap(out, id, "render_manifest.json says domain '%s', the spec says %s: %s" % [row.get("domain", ""), domain, build % id])
				if domain in HULL_DOMAINS and not row.has("waterline_y"):
					_gap(out, id, "a hull with no waterline_y in render_manifest.json (its profile cannot be rendered): %s" % (build % id))
				var donor: String = row.get("copy_of", "")
				if donor != "" and not platforms.has(donor):
					_gap(out, id, "render_manifest.json says it copies %s, which is not a platform" % donor)
		if not model_rows.has(id):
			_gap(out, id, "no row in assets/models/manifest.json: %s" % (build % id))
		elif model_rows[id].get("kind", "") != kind:
			_gap(out, id, "assets/models/manifest.json says kind '%s', the catalogue says %s" % [model_rows[id].get("kind", ""), kind])
	for id: String in sidecar:
		if not platforms.has(id) and not weapons.has(id):
			_gap(out, GENERAL, "tools/art/render_manifest.json has a row for %s, which is not in the catalogue" % id)
	for id: String in model_rows:
		if not platforms.has(id) and not weapons.has(id):
			_gap(out, GENERAL, "assets/models/manifest.json has a row for %s, which is not in the catalogue" % id)
	for name in DirAccess.get_files_at("res://assets/models"):
		if name.ends_with(".glb") and not platforms.has(name.get_basename()) and not weapons.has(name.get_basename()):
			_gap(out, GENERAL, "assets/models/%s belongs to no catalogue entry" % name)


## The material names in a GLB, read from its JSON chunk without importing the model.
static func _model_materials(path: String) -> Array[String]:
	var names: Array[String] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 20:
		return names
	file.seek(12)
	var length := file.get_32()
	file.get_32()
	var parsed: Variant = JSON.parse_string(file.get_buffer(length).get_string_from_utf8())
	if parsed is Dictionary:
		for material: Dictionary in parsed.get("materials", []):
			if not names.has(str(material.get("name", ""))):
				names.append(str(material.get("name", "")))
	return names


# --- The two generated catalogues' manifests ----------------------------------------------------

static func _check_manifests(out: Dictionary, platforms: Dictionary, weapons: Dictionary, sensors: Dictionary) -> void:
	var cold: Dictionary = _json(COLD_WAR_MANIFEST, {})
	var theatres: Dictionary = _json(THEATRES_MANIFEST, {})
	var known := {"platforms": platforms, "weapons": weapons, "sensors": sensors}
	for kind: String in known:
		var listed: Array = cold.get(kind, [])
		for id: String in known[kind]:
			# The prefix is the era: the editor's palette, the class lookup and the tests go by it.
			if id.begins_with(DataDB.COLD_WAR_PREFIX) and not listed.has(id):
				_gap(out, id, "a cw90_ id that data/cold_war_1990_manifest.json does not list: it must come from tools/scenarios/build_cold_war.py")
		for id: String in listed:
			if not known[kind].has(id):
				_gap(out, GENERAL, "data/cold_war_1990_manifest.json lists %s, which is not in data/%s" % [id, kind])
		for id: String in theatres.get(kind, []) + (theatres.get("shared_" + kind, []) if kind != "platforms" else []):
			if not known[kind].has(id):
				_gap(out, GENERAL, "data/theatres_2027_manifest.json lists %s, which is not in data/%s" % [id, kind])
	for id: String in platforms:
		var path: String = (platforms[id] as PlatformSpec).resource_path
		if path.begins_with(COLD_WAR_DIR) != id.begins_with(DataDB.COLD_WAR_PREFIX):
			_gap(out, id, "data/platforms/cold_war holds exactly the cw90_ platforms; %s breaks that" % path)
		if path.begins_with(THEATRES_DIR) != theatres.get("platforms", []).has(id):
			_gap(out, id, "data/platforms/theatres holds exactly the platforms data/theatres_2027_manifest.json lists; %s breaks that" % path)


# --- The hand-kept tables in the game ----------------------------------------------------------

static func _check_scoring_and_paint(out: Dictionary, platforms: Dictionary) -> void:
	for id: String in platforms:
		var p: PlatformSpec = platforms[id]
		if not MissionManager.CATEGORY_POINTS.has(p.category):
			_gap(out, id, "category '%s' has no row in MissionManager.CATEGORY_POINTS (scripts/simulation/mission_manager.gd); it would score the %s default" % [p.category, p.domain])
		if p.nation != "" and not WorldMaterials.NAVIES.has(p.nation):
			_gap(out, id, "nation '%s' has no row in WorldMaterials.NAVIES (scripts/ui/world_materials.gd); it would be painted the default grey" % p.nation)
		if p.recognition_note == "":
			_note(out, id, "no recognition_note: the Reference dossier's recognition panel is empty")


static func _check_brief(out: Dictionary, platforms: Dictionary) -> void:
	var nations: Dictionary = _json(BRIEF_NATIONS, {})
	var allied: Array = nations.get("allied", [])
	var unaligned: Array = nations.get("unaligned", [])
	var opposition: Dictionary = nations.get("opposition", {})
	var opposing := {}
	for sid: String in opposition:
		for nation: String in opposition[sid]:
			opposing[nation] = true
	for id: String in platforms:
		var nation: String = (platforms[id] as PlatformSpec).nation
		if not allied.has(nation) and not unaligned.has(nation) and not opposing.has(nation):
			_gap(out, id, "nation '%s' is in no list of tools/scenarios/recognition_nations.json, so no brief gives it an affiliation" % nation)
	# The briefs are written into the operations by the builders: a new platform changes every one.
	for sid: String in opposition:
		var path := "%s/%s.json" % [SCENARIOS, sid]
		var scenario: Dictionary = _json(path, {})
		var brief: Dictionary = scenario.get("recognition_affiliations", {})
		if brief.is_empty():
			_gap(out, GENERAL, "%s has no recognition_affiliations, though recognition_nations.json briefs it" % path)
			continue
		var stale := 0
		for id: String in platforms:
			var p: PlatformSpec = platforms[id]
			var briefed := p.category == "hospital ship" or allied.has(p.nation) or (opposition[sid] as Array).has(p.nation)
			if p.nation == "":
				briefed = false
			for side: String in ["BLUE", "RED"]:
				if (brief.get(side, {}) as Dictionary).has(id) != briefed:
					stale += 1
		for side: String in ["BLUE", "RED"]:
			for id: String in brief.get(side, {}):
				if not platforms.has(id):
					stale += 1
		if stale > 0:
			_gap(out, GENERAL, "%s: the recognition brief is out of step with the catalogue in %d places: python3 tools/scenarios/rebuild_all.py" % [path.get_file(), stale])


static func _check_workshop(out: Dictionary, platforms: Dictionary) -> void:
	var offered := {}
	for row: Dictionary in ScenarioWorkshop.FLEETS:
		var where := "ScenarioWorkshop.FLEETS %d %s" % [int(row["year"]), row["side"]]
		var cold := int(row["year"]) == 1990
		var slots := {"capital": "surface", "submarine": "subsurface"}
		var ids: Array = [[row.get("capital", ""), "surface"], [row.get("submarine", ""), "subsurface"]]
		for escort: String in row.get("escorts", []):
			ids.append([escort, "surface"])
		if (row.get("escorts", []) as Array).is_empty():
			_gap(out, GENERAL, "%s has no escorts" % where)
		for slot: String in slots:
			if str(row.get(slot, "")) == "":
				_gap(out, GENERAL, "%s has no %s" % [where, slot])
		for pair: Array in ids:
			var id: String = pair[0]
			if id == "":
				continue
			offered[id] = true
			if not platforms.has(id):
				_gap(out, GENERAL, "%s names %s, which is not a platform" % [where, id])
				continue
			var p: PlatformSpec = platforms[id]
			if p.domain != pair[1]:
				_gap(out, id, "%s uses it as a %s unit, but its domain is %s" % [where, pair[1], p.domain])
			if id.begins_with(DataDB.COLD_WAR_PREFIX) != cold:
				_gap(out, id, "%s crosses the era boundary" % where)
			if not (row["nations"] as Array).has(p.nation):
				if (row.get("borrowed", []) as Array).has(id):
					_note(out, id, "%s borrows it from %s until that navy has a class of its own" % [where, p.nation])
				else:
					_gap(out, id, "%s is a fleet of %s, and this is of %s (list it under 'borrowed' if it must stand in)" % [where, ", ".join(row["nations"]), p.nation])
		for id: String in row.get("borrowed", []):
			if not ids.any(func(pair: Array) -> bool: return pair[0] == id):
				_gap(out, GENERAL, "%s lists %s as borrowed but does not use it" % [where, id])
	for id: String in platforms:
		var p: PlatformSpec = platforms[id]
		if p.domain in HULL_DOMAINS and not offered.has(id) and p.weapon_loadout.size() > 0:
			_note(out, id, "no generated Fleet Workshop fleet draws it (ScenarioWorkshop.FLEETS); it is still in the editor's palette")
