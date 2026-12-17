class_name ChartViewEditor
extends ConfirmationDialog
## Open above both the split and the full chart. A rename uses the saved
## centre and scale, even when the current chart is on the other side of the sea.

signal notice(text: String)

var _views: ChartViews
var _position := {}
var _slot := ""
var _rename := false
var _typed := false
var _picker := OptionButton.new()
var _name := LineEdit.new()
var _area := Label.new()
var _remove: Button


func _ready() -> void:
	exclusive = true
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 354
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_area.clip_text = true
	box.add_child(_area)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.accessibility_name = "Chart view slot"
	_picker.item_selected.connect(_select_slot)
	box.add_child(_picker)
	_name.accessibility_name = "Chart view name"
	_name.placeholder_text = "Name this view"
	_name.max_length = ChartViews.LABEL_LIMIT
	_name.text_changed.connect(func(_text: String) -> void:
		_typed = true
		_check_name())
	box.add_child(_name)
	register_text_enter(_name)
	_name.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			_name.accept_event()
			hide())
	_remove = add_button("Remove", true, "remove")
	custom_action.connect(func(action: StringName) -> void:
		if action == &"remove" and _rename:
			_views.remove(_slot)
			notice.emit("Chart view %s removed" % _slot)
			hide())
	confirmed.connect(_commit)


func open_for(views: ChartViews, chart: TacticalMap, edit_slot: String) -> void:
	_views = views
	_rename = not edit_slot.is_empty()
	_remove.visible = _rename
	_picker.visible = not _rename
	_position = views.saved[edit_slot].duplicate() if _rename else chart.chart_view()
	_area.text = "%s    ·    %.1f nmi wide" % [chart._position_text(_position.center), chart.size.x / _position.ppn]
	title = "Edit chart view " + edit_slot if _rename else "Save chart view"
	var choice := ChartViews.LETTERS.find(edit_slot if _rename else views.current(chart))
	_picker.clear()
	for letter: String in ChartViews.LETTERS:
		if views.saved.has(letter):
			_picker.add_item("%s     Replace %s" % [letter, views.saved[letter].label])
		else:
			if choice < 0:
				choice = _picker.item_count
			_picker.add_item("%s     Empty" % letter)
	_picker.select(choice)
	_typed = false
	_select_slot(choice)
	if choice < 0:
		_picker.text = "Choose a view to replace"
	reset_size()
	popup_centered()
	if choice < 0:
		_picker.grab_focus()
	else:
		_name.grab_focus()
		_name.select_all()


func _select_slot(index: int) -> void:
	_slot = ChartViews.LETTERS[index] if index >= 0 else ""
	_name.editable = index >= 0
	# Changing slots may suggest a default name until the player starts typing.
	if not _typed:
		_name.text = _views.saved.get(_slot, {}).get("label", "")
	ok_button_text = "Rename" if _rename else ("Replace view" if _views.saved.has(_slot) else "Save view")
	_check_name()


func _check_name() -> void:
	get_ok_button().disabled = _slot.is_empty() or _name.text.strip_edges().is_empty()


func _commit() -> void:
	if _slot.is_empty() or _name.text.strip_edges().is_empty():
		return
	_views.put(_slot, _name.text, _position)
	notice.emit("Chart view %s  ·  %s" % [_slot, _views.saved[_slot].label])
