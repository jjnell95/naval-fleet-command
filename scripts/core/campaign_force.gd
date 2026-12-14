class_name CampaignForce
extends RefCounted
## Only the campaign desk consults the log. The accepted opening roster travels
## inside the engagement, so replaying an earlier step cannot change a save.
## Empty results are meaningful. A clean replay can bring a lost ship back.

const SERIOUS := 0.5
const PATH := "res://data/scenarios/%s.json"


static func _membership(path: String, sc: Dictionary) -> Dictionary:
	var id := str(sc.get("id", ""))
	if path != PATH % id:
		return {}
	return CampaignBook.find(id)


## Ignore malformed records in an old or manually edited commander's log.
static func clean(value: Variant) -> Dictionary:
	var out := {}
	if not value is Dictionary:
		return out
	for key in value:
		var entry: Variant = value[key]
		if not key is String or not entry is Dictionary or not entry.get("platform") is String:
			continue
		var hull: Variant = entry.get("hull")
		if not _fraction(hull):
			continue
		var systems := {}
		var saved: Variant = entry.get("systems")
		if saved is Dictionary:
			for name in saved:
				if name is String and _fraction(saved[name]) and float(saved[name]) <= SERIOUS:
					systems[name] = float(saved[name])
		out[key] = {"platform": entry.platform, "hull": float(hull) if float(hull) <= SERIOUS else 1.0, "systems": systems}
	return out


static func _fraction(x: Variant) -> bool:
	return typeof(x) in [TYPE_FLOAT, TYPE_INT] and float(x) >= 0.0 and float(x) <= 1.0


## The caller supplies a freshly read document. Never edit the source on disk.
static func prepare(path: String, sc: Dictionary, log: Dictionary) -> Dictionary:
	var book := _membership(path, sc)
	if book.is_empty():
		return sc
	var fleet := {}
	for step: Dictionary in CampaignBook.steps(book.campaign, log):
		if step.id == book.step.id or step.state != CampaignBook.WON:
			break
		fleet.merge(clean(step.record.get("campaign_force")), true)
	var changes := {}
	var side := str(sc.get("player_faction", "BLUE"))
	for unit: Dictionary in sc.units.duplicate():
		var name := str(unit.callsign)
		if unit.get("faction", "BLUE") != side or not fleet.has(name) or unit.platform != fleet[name].platform:
			continue
		var entry: Dictionary = fleet[name]
		if entry.hull >= 1.0 and entry.systems.is_empty():
			continue
		changes[name] = entry
		if entry.hull <= 0.0:
			# With the ship goes its embarked wing. A separately based
			# aircraft must not be left with a reference to a missing host.
			sc.units.erase(unit)
			# An authored briefing can mention a specific ship by its short
			# name. Swap in the campaign's revised text, including orders.
			var revision: Dictionary = book.campaign.get("without_ship", {}).get(sc.id, {}).get(name, {})
			for key in ["description", "forces", "first_orders"]:
				if revision.has(key):
					sc[key] = revision[key]
			for other: Dictionary in sc.units:
				if other.get("home", "") == name:
					other.erase("home")
				if other.get("formation_leader", "") == name:
					other.erase("formation_leader")
					other.erase("formation_offset_nm")
	sc["campaign_start"] = {"id": book.campaign.id, "changes": changes}
	return sc


## Restore condition, without carrying over fires, location or orders.
static func apply(path: String, sc: Dictionary, units: Array) -> void:
	if not sc.get("campaign_start") is Dictionary or _membership(path, sc).is_empty():
		return
	var changes := clean(sc.campaign_start.get("changes"))
	for u: Unit in units:
		if u.faction != sc.get("player_faction", "BLUE") or not changes.has(u.callsign):
			continue
		var entry: Dictionary = changes[u.callsign]
		if entry.platform != u.spec.id or entry.hull <= 0.0:
			continue
		u.opening_hull = entry.hull
		u.health = u.opening_hull * u.spec.health
		for name in entry.systems:
			if name in u.repairable_systems():
				u.components[name] = entry.systems[name]


## An attempt contributes only when the commander chose carryover and earned
## the gate on this attempt. A previous high score cannot turn a loss into a win.
## Only keep hulls scheduled to return, including healthy ones on a replay.
static func outgoing(path: String, sc: Dictionary, units: Array, result: String, percent: int) -> Variant:
	if not sc.get("campaign_start") is Dictionary or result != "VICTORY":
		return null
	var book := _membership(path, sc)
	if book.is_empty() or sc.campaign_start.get("id") != book.campaign.id or percent < int(book.step.gate_percent):
		return null
	var returning := {}
	for id in book.campaign.operations.slice(int(book.step.step)):
		var later := ScenarioLoader.load_file(PATH % id)
		for unit: Dictionary in later.get("units", []):
			if unit.get("faction", "BLUE") == later.get("player_faction", "BLUE"):
				returning[unit.callsign] = unit.platform
	var out := {}
	for u: Unit in units:
		if u.faction != sc.get("player_faction", "BLUE") or u.spec.domain not in ["surface", "subsurface"] or returning.get(u.callsign) != u.spec.id:
			continue
		var hull := Damage.health_fraction(u) if u.alive or u.departed else 0.0
		out[u.callsign] = {"platform": u.spec.id, "hull": hull, "systems": u.components if hull > 0.0 else {}}
	return clean(out)


static func summary(changes: Dictionary) -> String:
	var lines := PackedStringArray()
	for name in changes:
		var entry: Dictionary = changes[name]
		if entry.hull <= 0.0:
			lines.append("%s was lost and is unavailable." % name)
			continue
		var parts := PackedStringArray()
		if entry.hull < 1.0:
			parts.append("%d%% hull" % roundi(entry.hull * 100.0))
		for system: String in entry.systems:
			parts.append("%d%% %s" % [roundi(entry.systems[system] * 100.0), system.replace("_", " ")])
		if not parts.is_empty():
			lines.append("%s returns with %s." % [name, ", ".join(parts)])
	return " ".join(lines) if not lines.is_empty() else "No returning ship is missing or seriously damaged."
