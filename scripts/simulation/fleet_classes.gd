class_name FleetClasses
extends RefCounted
## Explicit class requests are a list in the order chosen. Unassigned
## berths still come from the original seeded builder. Recipe JSON stores
## only the requested rows, so a generated fleet needs no runtime dependency.

const KINDS := ["surface", "carrier", "subsurface"]
const LABELS := {"surface": "Other ships", "carrier": "Carriers", "subsurface": "Submarines"}


static func kind(spec: PlatformSpec) -> String:
	if spec == null or spec.domain not in ["surface", "subsurface"]:
		return ""
	return "carrier" if spec.category in ["carrier", "aircraft carrier"] else spec.domain


static func matches_year(spec: PlatformSpec, year: int) -> bool:
	return spec != null and (spec.id.begins_with("cw90_") == (year == 1990))


static func slots(recipe: Dictionary, side: String) -> Dictionary:
	var ships := maxi(1, int(recipe.get(side + "_ships", 6)))
	var decks := clampi(int(recipe.get(side + "_carriers", 1 if side == "blue" else 0)), 0, mini(ships, FleetLayout.MAX_CARRIERS))
	var subs := clampi(int(recipe.get(side + "_subs", 1)), 0, FleetLayout.MAX_BOATS)
	return {"surface": ships - decks, "carrier": decks, "subsurface": subs}


static func totals(rows: Array) -> Dictionary:
	var out := {"surface": 0, "carrier": 0, "subsurface": 0}
	for row: Dictionary in rows:
		var category := kind(DataDB.platform(row.platform))
		out[category] += int(row.count)
	return out


static func problem(recipe: Dictionary) -> String:
	for side: String in ["blue", "red"]:
		var entries: Variant = recipe.get(side + "_classes", [])
		if not entries is Array:
			return "Choose classes from the ship list"
		if entries.is_empty():
			continue
		var free := slots(recipe, side)
		var seen := {}
		for row: Variant in entries:
			if not row is Dictionary or not row.get("platform") is String or seen.has(row.platform):
				return "Use one row per class"
			var spec := DataDB.platform(row.platform)
			var category := kind(spec)
			if category.is_empty() or not matches_year(spec, int(recipe.get("year", 2027))):
				return "Choose a ship or submarine from this era"
			var number: Variant = row.get("count")
			if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)) or number <= 0 or floorf(number) != number:
				return "Enter a positive whole number of hulls"
			if number > free[category]:
				return "%s · Too many %s. Reduce class quantities or raise the fleet total." % [side.to_upper(), str(LABELS[category]).to_lower()]
			free[category] -= int(number)
			seen[row.platform] = true
	return ""


## Expand only a validated selection. Berth order is independent of the
## order in which the catalogue happened to be loaded.
static func _reservations(recipe: Dictionary, side: String) -> Dictionary:
	var result := {"surface": [], "carrier": [], "subsurface": []}
	for row: Dictionary in recipe.get(side + "_classes", []):
		var ids: Array = result[kind(DataDB.platform(row.platform))]
		for i in int(row.count):
			ids.append(row.platform)
	return result


## Preview and generation draw the same complete roster without loading
## terrain. The station offsets and random sequence are part of the recipe.
static func draw(recipe: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(recipe.get("seed", 29))
	var cold := int(recipe.get("year", 2027)) == 1990
	var region := int(recipe.get("region", 0))
	var result := {}
	for faction: String in ["BLUE", "RED"]:
		var prefix := faction.to_lower()
		var limits := slots(recipe, prefix)
		var reserved := _reservations(recipe, prefix)
		var carriers := int(limits.carrier)
		var count := int(limits.surface) + carriers
		var choices: Array = ["cw90_ticonderoga", "cw90_spruance", "cw90_perry"] if cold else ["usn_ddg_arleigh_burke_iia", "usn_cg_ticonderoga", "usn_ffg_constellation"]
		if faction == "RED":
			choices = ["cw90_slava", "cw90_sovremenny", "cw90_udaloy"] if cold else (["pla_ddg_type055", "pla_ddg_type052d"] if region == 1 else ["rfn_ffg_admiral_gorshkov", "rfn_cg_slava", "rfn_ddg_udaloy"])
		var carrier_id := "cw90_nimitz" if cold else "usn_cvn_nimitz"
		if faction == "RED":
			# The 1990 recipe keeps the period boundary; a second Nimitz is a fictional opposing
			# force, rather than silently borrowing a modern STOBAR air wing.
			carrier_id = "cw90_nimitz" if cold else "pla_cv_shandong"
		var stations := FleetLayout.stations(count, carriers, str(recipe.get("formation", "screen")))
		var ordinal := {"carrier": 0, "surface": 0}
		for i in count:
			var berth: Dictionary = stations[i]
			# Consume the same seeded draw even if this berth is reserved.
			# Replacing one class must not reshuffle the other side.
			var pid: String = carrier_id if berth.carrier else choices[rng.randi_range(0, choices.size() - 1)]
			var kind := "carrier" if berth.carrier else "surface"
			var assigned: bool = ordinal[kind] < reserved[kind].size()
			if assigned:
				pid = reserved[kind][ordinal[kind]]
			ordinal[kind] += 1
			berth.platform = pid
			berth.assigned = assigned
		var subs: Array[Dictionary] = []
		var boats := int(limits.subsurface)
		for i in boats:
			var pid := "cw90_los_angeles" if cold else "usn_ssn_virginia"
			if faction == "RED":
				pid = "cw90_victor3" if cold else ("pla_ssn_type093b" if region == 1 else "rfn_ssk_kilo")
			var assigned: bool = i < reserved.subsurface.size()
			if assigned:
				pid = reserved.subsurface[i]
			var berth := FleetLayout.boat_offset(i, count, boats, rng.randf_range(-12, 12))
			subs.append({"platform": pid, "assigned": assigned, "offset": berth})
		result[prefix] = {"stations": stations, "boats": subs}
	return result
