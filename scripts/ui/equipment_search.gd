extends RefCounted
## Match the same names that players see in the catalogue and the editor.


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


static func platform_text(plane: PlatformSpec) -> String:
	var era := "1990" if plane.id.begins_with(DataDB.COLD_WAR_PREFIX) else "2027"
	var service := plane.id.get_slice("_", 0)
	if service == "usaf":
		service += " air force"
	elif service == "usn":
		service += " navy"
	return " ".join([plane.short_name, plane.display_name, plane.nation, plane.role,
			plane.category, service, era]) + SupportFlightStrip.keywords(plane)
