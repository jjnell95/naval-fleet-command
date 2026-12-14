extends PopupPanel
## Player radio cues are ordinary OperationDirector events. Only a plain message with one
## trigger is editable here. Everything else (including reports with positions) stays intact.

signal changing()

var _scenario: Dictionary
var _rows: ItemList
var _trigger: OptionButton
var _seconds: SpinBox
var _message: TextEdit
var _status: Label
var _save: Button
var _remove: Button
var _index := -1


func _ready() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var heading := Label.new()
	heading.theme_type_variation = "HeaderLabel"
	heading.text = "RADIO MESSAGES"
	box.add_child(heading)
	var note := Label.new()
	note.text = "Player radio only. Messages cannot play after the mission ends."
	box.add_child(note)
	_rows = ItemList.new()
	_rows.theme_type_variation = "MenuList"
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.item_selected.connect(func(row: int) -> void: _select(_rows.get_item_metadata(row)))
	box.add_child(_rows)
	var trigger_row := HBoxContainer.new()
	box.add_child(trigger_row)
	_trigger = OptionButton.new()
	_trigger.fit_to_longest_item = false
	_trigger.clip_text = true
	_trigger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trigger.item_selected.connect(func(i: int) -> void: _seconds.visible = i == 0)
	trigger_row.add_child(_trigger)
	_seconds = SpinBox.new()
	_seconds.max_value = 86400
	_seconds.step = 0.01
	_seconds.allow_greater = true
	_seconds.custom_arrow_step = 5
	_seconds.suffix = "s"
	_seconds.custom_minimum_size.x = 116
	_seconds.accessibility_name = "Seconds after mission start"
	trigger_row.add_child(_seconds)
	_message = TextEdit.new()
	_message.placeholder_text = "Enter a radio message for the player."
	_message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_message.custom_minimum_size.y = 78
	box.add_child(_message)
	_status = Label.new()
	_status.clip_text = true
	box.add_child(_status)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	_button(actions, "NEW", func() -> void:
		_select(-1)
		_message.grab_focus())
	_remove = _button(actions, "REMOVE", _delete)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(space)
	_save = _button(actions, "ADD MESSAGE", _apply)
	_save.theme_type_variation = "PrimaryButton"
	preload("res://scripts/ui/operations_style.gd").primary(_save)
	_button(actions, "CLOSE", hide)


func _button(parent: Node, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open_for(scenario: Dictionary) -> void:
	_scenario = scenario
	_trigger.clear()
	_trigger.add_item("Seconds after mission start")
	for task: Dictionary in scenario.objectives.victory:
		var id := str(task.get("id", ""))
		if id.is_empty():
			continue
		var text := "After %s  ·  %s" % [id, task.get("text", task.get("type", ""))]
		_trigger.add_item(text.left(65))
		_trigger.set_item_tooltip(_trigger.item_count - 1, text)
		_trigger.set_item_metadata(_trigger.item_count - 1, id)
	_refresh()
	popup_centered_clamped(Vector2i(682, 452))
	_message.grab_focus()


func _editable(e: Dictionary) -> bool:
	var side := str(_scenario.get("player_faction", "BLUE"))
	if e.get("side", side) != side or e.get("audience", side) != side:
		return false
	if not e.get("message") is String or not e.get("id") is String or str(e.id).is_empty():
		return false
	for key in e:
		if key not in ["id", "at_s", "after", "message", "side", "audience"]:
			return false
	var waits: Variant = e.get("after", [])
	if not waits is Array or waits.size() > 1:
		return false
	return waits.is_empty() or (not e.has("at_s") and _trigger_index(str(waits[0])) > 0)


func _trigger_index(id: String) -> int:
	for i in range(1, _trigger.item_count):
		if _trigger.get_item_metadata(i) == id:
			return i
	return -1


func _refresh(index := -1) -> void:
	_rows.clear()
	var events: Array = _scenario.get("events", [])
	for i in events.size():
		var e: Dictionary = events[i]
		if not _editable(e):
			continue
		var when := "+%s s" % str(e.get("at_s", 0)).trim_suffix(".0")
		if not e.get("after", []).is_empty():
			when = "After " + str(e.after[0])
		var row := _rows.add_item("%s    %s" % [when, str(e.message).replace("\n", " ")])
		_rows.set_item_metadata(row, i)
		if index == i:
			_rows.select(row)
			_rows.ensure_current_is_visible()
	_select(index)


func _select(index: int) -> void:
	_index = index
	if index < 0:
		_rows.deselect_all()
	var e: Dictionary = {} if index < 0 else _scenario.events[index]
	var after: Array = e.get("after", [])
	_trigger.select(0 if after.is_empty() else _trigger_index(str(after[0])))
	_seconds.visible = _trigger.selected == 0
	_seconds.value = float(e.get("at_s", 30 if index < 0 else 0))
	_message.text = str(e.get("message", ""))
	_save.text = "ADD MESSAGE" if index < 0 else "SAVE CHANGES"
	_remove.disabled = index < 0
	_status.text = "Only simple player messages are listed. Other events are preserved." if index < 0 else "Editing %s" % e.id


func _next_id() -> String:
	var used := {}
	for task in _scenario.objectives.victory + _scenario.objectives.loss:
		used[str(task.get("id", ""))] = true
	for event: Dictionary in _scenario.get("events", []):
		used[str(event.get("id", ""))] = true
		for shape in [event] + event.get("variants", []):
			var updates: Dictionary = shape.get("objectives", {})
			for task in updates.get("add", []) + updates.get("add_loss", []):
				used[str(task.get("id", ""))] = true
	var serial := 1
	while used.has("radio_%d" % serial):
		serial += 1
	return "radio_%d" % serial


func _apply() -> void:
	var body := _message.text.strip_edges()
	if body.is_empty() or body.contains("{pos"):
		_status.text = "Enter a plain message without report placeholders."
		return
	var side := str(_scenario.get("player_faction", "BLUE"))
	var id: String = _next_id() if _index < 0 else str(_scenario.events[_index].id)
	var e := {"id": id, "message": body, "side": side, "audience": side}
	if _trigger.selected == 0:
		e["at_s"] = _seconds.value
	else:
		e["after"] = [_trigger.get_item_metadata(_trigger.selected)]
	if _index >= 0 and e == _scenario.events[_index]:
		return
	changing.emit()
	if _index < 0:
		if not _scenario.has("events"):
			_scenario["events"] = []
		_index = _scenario.events.size()
		_scenario.events.append(e)
	else:
		_scenario.events[_index] = e
	_refresh(_index)
	_status.text = "Message saved in this draft. Save the mission to keep your changes."


static func depends_on(scenario: Dictionary, id: String) -> bool:
	for event: Dictionary in scenario.get("events", []):
		for shape in [event] + event.get("variants", []):
			if shape.get("after", []) is Array and id in shape.get("after", []):
				return true
	return false


func _delete() -> void:
	if _index < 0:
		return
	if depends_on(_scenario, _scenario.events[_index].id):
		_status.text = "Another event waits for this message. Change that event first."
		return
	# Events without explicit IDs are addressed by array position. Removing an
	# earlier row must not redirect an imported event's prerequisite.
	for i in range(_index + 1, _scenario.events.size()):
		if not _scenario.events[i].has("id") and depends_on(_scenario, str(i)):
			_status.text = "A later event uses its position as an ID. Name that event in JSON first."
			return
	changing.emit()
	_scenario.events.remove_at(_index)
	_refresh()
	_status.text = "Removed. Close this window and use Undo to restore the message."
