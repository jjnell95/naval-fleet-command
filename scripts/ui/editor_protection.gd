extends RefCounted
## The PROTECT checkbox means the mission ends whenever this unit is
## lost. A scripted rule that waits for another task or checks the cause
## of a loss has different semantics. Its author controls it separately.

const MESSAGE := "A protected unit was lost"


static func unconditional(rule: Dictionary) -> bool:
	return rule.get("type") == "unit_lost" and rule.get("caused_by", "") == "" and rule.get("after", []).is_empty()


static func names(loss: Array) -> Dictionary:
	var result := {}
	for rule: Dictionary in loss:
		if unconditional(rule):
			for label: String in rule.get("callsigns", []):
				result[label] = true
	return result


static func add(objectives: Dictionary, label: String) -> void:
	# Reuse only the plain rule written by this editor. A scenario's
	# other rules can have their own messages, IDs and extra conditions.
	var ids := {}
	for rule: Dictionary in objectives.victory + objectives.loss:
		ids[rule.get("id", "")] = true
	for rule: Dictionary in objectives.loss:
		if rule.size() != 4 or rule.get("text") != MESSAGE or not rule.has("callsigns") or not unconditional(rule):
			continue
		var id := str(rule.get("id", ""))
		if id == "protect" or (id.begins_with("protect_") and id.trim_prefix("protect_").is_valid_int()):
			rule.callsigns.append(label)
			return
	var key := "protect"
	var number := 1
	while ids.has(key):
		number += 1
		key = "protect_%d" % number
	objectives.loss.append({"id": key, "type": "unit_lost", "callsigns": [label], "text": MESSAGE})


static func remove(loss: Array, label: String, deleting_unit := false) -> void:
	for i in range(loss.size() - 1, -1, -1):
		var rule: Dictionary = loss[i]
		if rule.get("type") != "unit_lost" or (not deleting_unit and not unconditional(rule)):
			continue
		var group: Array = rule.get("callsigns", [])
		if not group.has(label):
			continue
		while group.has(label):
			group.erase(label)
		if group.is_empty():
			loss.remove_at(i)
