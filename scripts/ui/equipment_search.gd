extends RefCounted
## Match the same names that players see in the catalogue and the editor.

const ShipNames := preload("res://scripts/simulation/ship_names.gd")

# Public names from the builder, independent of the loaded scenario.
static var _ships := {}


static func key(text: String) -> String:
	return text.to_lower().replace("-", "").replace("/", "").replace(".", "")


static func words(query: String) -> PackedStringArray:
	return key(query).split(" ", false)


static func matches(terms: PackedStringArray, text: String) -> bool:
	if terms.is_empty():
		return true
	var available := key(text)
	for term in terms:
		if not available.contains(term):
			return false
	return true


static func platform_text(spec: PlatformSpec) -> String:
	var era := "1990" if spec.id.begins_with(DataDB.COLD_WAR_PREFIX) else "2027"
	var service := spec.id.get_slice("_", 0)
	if service == "usaf":
		service += " air force"
	elif service == "usn":
		service += " navy"
	if spec.short_name.begins_with("F/A-18"):
		service += " " + spec.short_name.replace("F/A-", "F-")
	return " ".join([spec.short_name, spec.display_name, spec.nation, spec.role,
			spec.category, service, era]) + SupportFlightStrip.keywords(spec)


## Keep the national groups in order. Score only the initial selection.
static func name_rank(terms: PackedStringArray, short_name: String, display_name: String) -> int:
	if terms.is_empty():
		return 0
	var short := key(short_name)
	var title := key(display_name)
	var query := " ".join(terms)
	if query == short or query == title:
		return 5
	if short.begins_with(query) or title.begins_with(query):
		return 4
	var names := short + " " + title
	var score := 0
	for term in terms:
		if (" " + names).contains(" " + term):
			score = 3
		elif names.contains(term):
			score = maxi(score, 2)
	return score


## A ship name can be combined with a class, nation or era. Every remaining
## word must belong to the same hull, never two ships in the same class.
static func platform_rank(terms: PackedStringArray, spec: PlatformSpec, names: Dictionary = {}) -> int:
	if terms.is_empty():
		return 0
	var text := key(platform_text(spec))
	var missing := PackedStringArray()
	for term in terms:
		if not text.contains(term):
			missing.append(term)
	var rank := -1
	if missing.is_empty():
		rank = name_rank(terms, spec.short_name, spec.display_name)
		# A hull number can already be part of a class title. Still show
		# the registered name when the player looks up that number.
		if not terms[-1].right(1).is_valid_int():
			return rank
	if not ShipNames.POOL.has(spec.id):
		return rank
	if not _ships.has(spec.id):
		var register := {}
		for ship in ShipNames.choices(spec.id):
			var label := key(ship)
			var start := label.find("(")
			if start >= 0:
				# Both CVN 78 and CVN-78 refer to the printed (CVN 78).
				label += " " + label.substr(start + 1).trim_suffix(")").replace(" ", "")
			register[ship] = label
		_ships[spec.id] = register
	var ships: Dictionary = _ships[spec.id]
	var suffix := ") " + "".join(terms)
	for ship: String in ships:
		var label: String = ships[ship]
		if label.ends_with(suffix) or (not missing.is_empty() and matches(missing, label)):
			names[spec.id] = ship
			return maxi(rank, 3)
	return rank
