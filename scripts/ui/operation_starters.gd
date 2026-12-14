extends HBoxContainer
## When the player has no saved battles or missions, give the two creation
## actions the space that will normally hold a saved mission and its chart.
## Keep the actual buttons so shortcuts, focus and signals have one owner.

const Desk := preload("res://scripts/ui/operations_style.gd")

var _slots: Array[Dictionary] = []


func setup(battle: Button, editor: Button) -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)
	hide()
	_choice(battle, "usn_cvn_nimitz", "Battle Plans",
		"Choose the region, goal and weather. Pick both fleets, then play or save the battle.")
	_choice(editor, "usn_sub_ohio", "Mission Editor",
		"Build a fleet, place ships and aircraft, and write your objectives. Save your work under My Missions.")


func _choice(action: Button, id: String, title: String, help: String) -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9)
	add_child(box)
	var still := TextureRect.new()
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	still.texture = load("res://assets/ui/operations/" + id + ".webp")
	still.size_flags_vertical = Control.SIZE_EXPAND_FILL
	still.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	still.mouse_filter = Control.MOUSE_FILTER_STOP
	still.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			action.pressed.emit())
	box.add_child(still)
	var heading := Label.new()
	heading.text = title.to_upper()
	heading.add_theme_font_override("font", UITheme.eyebrow_font())
	heading.add_theme_font_size_override("font_size", 14)
	heading.add_theme_color_override("font_color", Desk.CYAN)
	box.add_child(heading)
	var words := Label.new()
	words.text = help
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.y = 46.0
	words.add_theme_font_override("font", Desk.body_font())
	words.add_theme_font_size_override("font_size", 17)
	words.add_theme_color_override("font_color", Desk.TEXT)
	box.add_child(words)
	_slots.append({"action": action, "home": action.get_parent(), "index": action.get_index(), "box": box})


func show_actions(on: bool) -> void:
	if visible == on:
		return
	visible = on
	for slot in _slots:
		var action: Button = slot.action
		action.reparent(slot.box if on else slot.home, false)
		if not on:
			slot.home.move_child(action, slot.index)
