extends RefCounted
## The command screen installs its records after a simulation has been
## replaced. Check the shapes it depends on before letting a load start.
## Missing fields use their original defaults, including on older saves.
## Components that decode optional data themselves (camera, flight history,
## plot recording, chart aids) keep their own compatibility rules.


static func validate(saved: Variant) -> String:
	if not saved is Dictionary:
		return "Saved engagement has a damaged command screen"
	var field := _invalid_field(saved)
	if field.is_empty():
		return ""
	return "Saved engagement has a damaged command screen (%s)" % field


static func _invalid_field(d: Dictionary) -> String:
	for key in ["journal", "history"]:
		if not _list_of(d.get(key, []), TYPE_STRING):
			return "radio log"
	if not d.get("board_messages", []) is Array:
		return "messages"
	for key in ["losses", "kills", "reported_losses", "reported_kills", "civilian_incidents"]:
		var names: Variant = d.get(key, [])
		if not names is PackedStringArray and not _list_of(names, TYPE_STRING):
			return "after-action log"
	var probable: Variant = d.get("reported_probable", {})
	if not probable is Dictionary or not _list_of(probable.keys(), TYPE_STRING) or not _list_of(probable.values(), TYPE_STRING):
		return "after-action log"
	var effects: Variant = d.get("observed_effects", [])
	if not effects is Array:
		return "after-action log"
	for effect: Variant in effects:
		if not effect is Dictionary or not _finite(effect.get("time_s")) or typeof(effect.get("line")) != TYPE_STRING:
			return "after-action log"
	var told: Variant = d.get("rounds_told", {})
	if not told is Dictionary or not _list_of(told.keys(), TYPE_STRING):
		return "round reports"
	for entry: Variant in told.values():
		if not entry is Dictionary or not _finite(entry.get("launch")) or typeof(entry.get("count")) != TYPE_INT:
			return "round reports"
	for key in ["pending_reports", "pending_threats"]:
		if not _list_of(d.get(key, []), TYPE_INT):
			return "threat reports"
	var stats: Variant = d.get("stats", {})
	if not stats is Dictionary:
		return "after-action totals"
	for key: Variant in stats:
		if not stats[key] is int:
			return "after-action totals"
	for key in ["journal_omitted", "unread_alerts", "orders_seen", "speed_index"]:
		if not d.get(key, 0) is int:
			return "counter"
	var rate: Variant = d.get("time_rate", 1.0)
	if not _finite(rate) or rate <= 0.0 or not _finite(d.get("autosaved_at", 0.0)):
		return "clock"
	var view: Variant = d.get("view", {})
	if not view is Dictionary or not _flags(view, ["full", "swapped", "follow"]):
		return "chart view"
	if not _flags(d, ["inspecting_track", "inspect_track", "views_swapped", "world_full", "follow_selection", "pause_at_station"]):
		return "view settings"
	if not _valid_guide(d.get("command_guide", {})):
		return "command guide"
	return _invalid_roster_field(d)


static func _invalid_roster_field(d: Dictionary) -> String:
	for key in ["selected", "foundered"]:
		if not _list_of(d.get(key, []), TYPE_INT):
			return "platform list"
	var groups: Variant = d.get("control_groups", {})
	if not groups is Dictionary:
		return "selection groups"
	for number: Variant in groups:
		if not number is int or not _list_of(groups[number], TYPE_INT):
			return "selection groups"
	var numbers: Variant = d.get("own_numbers", [])
	if not numbers is Array:
		return "track numbers"
	for pair: Variant in numbers:
		if not pair is Array or pair.size() != 2 or not pair[0] is int or not pair[1] is int:
			return "track numbers"
	return ""


static func _valid_guide(guide: Variant) -> bool:
	return guide is Dictionary and guide.get("aircraft_id", -1) is int \
			and _list_of(guide.get("done", []), TYPE_STRING) \
			and _list_of(guide.get("skipped", []), TYPE_STRING)


static func _flags(record: Dictionary, keys: Array) -> bool:
	for key in keys:
		if not record.get(key, false) is bool:
			return false
	return true


static func _list_of(values: Variant, kind: int) -> bool:
	if not values is Array:
		return false
	for value: Variant in values:
		if typeof(value) != kind:
			return false
	return true


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)
