class_name ChartViews
extends HBoxContainer
## Named positions in this engagement. Unlike a selection group, a view stays
## where it was set even if every ship in the area has since moved on.

signal recall_requested(slot: String)
signal edit_requested(slot: String)

const LETTERS := ["A", "B", "C", "D"]
const LABEL_LIMIT := 32
const MARGIN := 4

var saved := {}
var hover := ""
var _keys := {}
var _add: Button
var _active := ""


func _ready() -> void:
	name = "ChartViews"
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Let an unused portion of the row pass chart input through.
	for key in UITheme.slot_keys(PackedStringArray(LETTERS + ["+"]), 26):
		var slot := key.text
		key.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		key.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(key)
		if slot == "+":
			_add = key
			key.toggle_mode = false
			key.tooltip_text = "Save the current chart view  [Shift+Z]"
			key.pressed.connect(func() -> void: edit_requested.emit(""))
			continue
		_keys[slot] = key
		key.mouse_entered.connect(func() -> void: hover = slot)
		key.mouse_exited.connect(func() -> void:
			if hover == slot:
				hover = "")
		key.pressed.connect(func() -> void:
			key.set_pressed_no_signal(slot == _active)
			recall_requested.emit(slot))
		key.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
				key.accept_event()
				if event.pressed and not event.canceled:
					edit_requested.emit(slot))
	visibility_changed.connect(func() -> void: hover = "")
	set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	grow_vertical = GROW_DIRECTION_BEGIN
	offset_left = MARGIN
	offset_bottom = -MARGIN
	_refresh()


func _refresh() -> void:
	hover = ""
	_active = ""
	for slot: String in _keys:
		var key: Button = _keys[slot]
		key.visible = saved.has(slot)
		key.set_pressed_no_signal(false)
		if key.visible:
			key.accessibility_name = "Recall chart view %s  ·  %s" % [slot, saved[slot].label]
			key.accessibility_description = "Right-click to rename or remove."
	_add.visible = saved.size() < LETTERS.size()
	visible = not saved.is_empty()
	reset_size()
	position = Vector2(MARGIN, get_parent_control().size.y - size.y - MARGIN)


static func _clean_label(title: String) -> String:
	return title.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(LABEL_LIMIT)


func put(slot: String, title: String, view: Dictionary) -> void:
	if slot not in LETTERS:
		return
	var label := _clean_label(title)
	if label.is_empty():
		return
	saved[slot] = {"label": label, "center": view.center, "ppn": view.ppn}
	_refresh()


func remove(slot: String) -> void:
	saved.erase(slot)
	_refresh()


func restore(data: Variant) -> void:
	saved.clear()
	if data is Dictionary:
		for slot: String in LETTERS:
			var record: Variant = data.get(slot)
			if not record is Dictionary or not record.get("label") is String:
				continue
			var center: Variant = record.get("center")
			var zoom: Variant = record.get("ppn")
			if not center is Vector2 or not center.is_finite() or not (zoom is float or zoom is int):
				continue
			if not is_finite(zoom) or zoom < TacticalMap.MIN_PPN or zoom > TacticalMap.MAX_PPN:
				continue
			var label := _clean_label(record.label)
			if not label.is_empty():
				saved[slot] = {"label": label, "center": center, "ppn": float(zoom)}
	_refresh()


func current(chart: TacticalMap) -> String:
	for slot: String in LETTERS:
		if saved.has(slot) and saved[slot].center == chart.center_nm and saved[slot].ppn == chart.ppn:
			return slot
	return ""


func sync(chart: TacticalMap) -> void:
	if saved.is_empty():
		return
	var active := current(chart)
	if active != _active:
		_active = active
		for slot: String in _keys:
			_keys[slot].set_pressed_no_signal(slot == active)


func next_slot(chart: TacticalMap) -> String:
	var active := current(chart)
	var start := LETTERS.find(active)
	for i in LETTERS.size():
		var slot: String = LETTERS[(start + 1 + i) % LETTERS.size()]
		if saved.has(slot) and (active.is_empty() or saved[slot].center != chart.center_nm or saved[slot].ppn != chart.ppn):
			return slot
	return active


func menu_items(chart: TacticalMap) -> Array:
	var items := [
		CdsMenus.item("Save current view…  [Shift+Z]", {"kind": "palette", "id": "save_chart_view"}),
		CdsMenus.item("Next saved view  [Z]", {"kind": "palette", "id": "cycle_chart_view"}, saved.is_empty()),
	]
	if saved.is_empty():
		return items
	var edit := []
	var selected := current(chart)
	items.append(CdsMenus.sep())
	for slot: String in LETTERS:
		if saved.has(slot):
			var title := "%s    %s" % [slot, saved[slot].label]
			items.append(CdsMenus.item(title, {"kind": "recall_view", "slot": slot}, false, "", int(selected == slot)))
			edit.append(CdsMenus.item(title, {"kind": "edit_view", "slot": slot}))
	items.append(CdsMenus.sep())
	items.append(CdsMenus.submenu("Rename or remove", edit))
	return items
