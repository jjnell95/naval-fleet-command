class_name FleetClassPicker
extends PopupPanel
## Edits a copy of the builder's recipe. Escape and clicking outside are
## cancellations. The parent receives no edit until Apply.

signal applied(side: String, rows: Array)

const Desk := preload("res://scripts/ui/operations_style.gd")
const RowList := preload("res://scripts/ui/tactical_row_list.gd")
const ShipNames := preload("res://scripts/simulation/ship_names.gd")

var _side := ""
var _year := 2027
var _limits: Dictionary
var _rows: Array
var _category := ""
var _spec: PlatformSpec
var _catalogue: Array[PlatformSpec] = []
var _shown: Array[PlatformSpec] = []
var _head: Label
var _sum: Label
var _filters := {}
var _search: LineEdit
var _list: RowList
var _portrait: PlatformPortrait
var _title: Label
var _note: Label
var _quantity: SpinBox
var _fill: Button
var _remove: Button
var _chosen: RowList
var _clear: Button
var _status: Label
var _apply: Button
var _loading := false


func _ready() -> void:
	theme = Desk.sheet()
	add_theme_stylebox_override("panel", theme.get_stylebox("panel", "JfcDialog"))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var bar := HBoxContainer.new()
	root.add_child(bar)
	_head = _label(bar, 28, Desk.TEXT)
	_head.add_theme_font_override("font", UITheme.caption_font())
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sum = _label(bar, 15, Desk.AMBER)
	var tabs := HBoxContainer.new()
	root.add_child(tabs)
	for key: String in ["", "surface", "carrier", "subsurface"]:
		var button := _button(tabs, "", _filter.bind(key))
		button.toggle_mode = true
		button.theme_type_variation = "TabButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filters[key] = button
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)
	var left := _column(body)
	left.size_flags_stretch_ratio = 1.13
	_search = LineEdit.new()
	_search.placeholder_text = "Find a class, ship name, type or country"
	_search.accessibility_name = "Search the ship list"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _show_catalogue())
	_search.text_submitted.connect(func(_text: String) -> void:
		if _spec != null:
			_list.grab_focus())
	left.add_child(_search)
	_list = _table(left, "Available ship classes")
	_list.item_selected.connect(_select)
	_list.item_activated.connect(_add_one)
	var hint := _label(left, 14, Desk.LABEL)
	hint.text = "Double-click a class or press Enter to add one hull."
	var right := _column(body)
	_title = _label(right, 18, Desk.CYAN)
	_title.clip_text = true
	_portrait = PlatformPortrait.new()
	_portrait.framed = true
	_portrait.custom_minimum_size.y = 162
	_portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait.size_flags_stretch_ratio = 1.6
	right.add_child(_portrait)
	_note = _label(right, 14, Desk.LABEL)
	_note.clip_text = true
	var controls := HBoxContainer.new()
	right.add_child(controls)
	var label := _label(controls, 14, Desk.TEXT)
	label.text = "Quantity"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quantity = SpinBox.new()
	_quantity.custom_minimum_size.x = 92
	_quantity.accessibility_name = "Number of hulls of the selected class"
	_quantity.value_changed.connect(func(value: float) -> void:
		if not _loading:
			_assign(int(value)))
	controls.add_child(_quantity)
	_fill = _button(controls, "FILL", _fill_slots)
	_fill.tooltip_text = "Use the remaining places in this category for the selected class"
	_remove = _button(controls, "REMOVE", _assign.bind(0))
	_remove.tooltip_text = "Return this class’s places to the automatic selection"
	var line := HBoxContainer.new()
	right.add_child(line)
	var chosen_label := _label(line, 14, Desk.AMBER)
	chosen_label.text = "CHOSEN CLASSES"
	chosen_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear = _button(line, "CLEAR ALL", _clear_all)
	_chosen = _table(right, "Chosen classes and quantities")
	_chosen.custom_minimum_size.y = 74
	_chosen.item_selected.connect(_jump)
	var foot := HBoxContainer.new()
	root.add_child(foot)
	_status = _label(foot, 14, Desk.LABEL)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# PopupPanel queries the minimum height before its first layout.
	_status.custom_minimum_size.x = 480
	_status.max_lines_visible = 2
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(foot, "CANCEL", hide)
	_apply = _button(foot, "APPLY CLASSES", _accept)
	Desk.primary(_apply)


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	return column


func _label(parent: Control, point_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", UITheme.data_font())
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 32
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _table(parent: Control, description: String) -> RowList:
	var list := RowList.new()
	list.configure_rows(15, 13, 24)
	list.single_line = true
	list.badge_width = 54.0
	list.theme_type_variation = "MenuList"
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.accessibility_name = description
	parent.add_child(list)
	return list


func open_for(recipe: Dictionary, side: String) -> void:
	_side = side
	_year = int(recipe.get("year", 2027))
	_limits = FleetClasses.slots(recipe, side)
	_rows = recipe.get(side + "_classes", []).duplicate(true)
	_catalogue.clear()
	for spec: PlatformSpec in DataDB.all_platforms():
		if FleetClasses.matches_year(spec, _year) and FleetClasses.kind(spec) != "":
			_catalogue.append(spec)
	_catalogue.sort_custom(func(a: PlatformSpec, b: PlatformSpec) -> bool:
		return a.display_name.naturalnocasecmp_to(b.display_name) < 0)
	_head.text = "%s FORCE   /   SHIP CLASSES   ·   %d" % [_side.to_upper(), _year]
	_search.text = ""
	_category = ""
	var first := str(_rows[0].platform) if not _rows.is_empty() else ""
	_spec = null
	_show_catalogue(first)
	popup_centered_clamped(Vector2i(1050, 625), 0.96)
	_search.call_deferred("grab_focus")


func _filter(key: String) -> void:
	_category = key
	_show_catalogue()


func _show_catalogue(prefer := "") -> void:
	var focus_id := prefer if prefer != "" or _spec == null else _spec.id
	var query := _search.text.strip_edges().to_lower()
	var selected := 0
	_shown.clear()
	_list.clear_rows()
	for spec in _catalogue:
		if _category != "" and FleetClasses.kind(spec) != _category:
			continue
		if query != "":
			var text := " ".join([spec.display_name, spec.short_name, spec.nation, spec.category, " ".join(ShipNames.choices(spec.id))])
			if not text.to_lower().contains(query):
				continue
		if spec.id == focus_id:
			selected = _shown.size()
		_shown.append(spec)
		_list.add_row(spec.display_name, spec.nation)
	if _shown.is_empty():
		_spec = null
		_refresh()
	else:
		_list.select(selected)
		_list.ensure_current_is_visible()
		_select(selected)


func _select(index: int) -> void:
	_spec = _shown[index]
	_refresh()


func _jump(index: int) -> void:
	var id := str(_rows[index].platform)
	_category = ""
	_search.text = ""
	_show_catalogue(id)
	_list.grab_focus()


func _index() -> int:
	if _spec != null:
		for i in _rows.size():
			if _rows[i].platform == _spec.id:
				return i
	return -1


func _add_one(index: int) -> void:
	_select(index)
	if _quantity.value < _quantity.max_value:
		_assign(int(_quantity.value) + 1)


func _fill_slots() -> void:
	_assign(int(_quantity.max_value))


func _assign(amount: int) -> void:
	if _spec == null or amount < 0 or amount > _quantity.max_value:
		return
	var index := _index()
	if index == -1 and amount > 0:
		_rows.append({"platform": _spec.id, "count": amount})
	elif index >= 0:
		if amount == 0:
			_rows.remove_at(index)
		else:
			_rows[index].count = amount
	_refresh()


func _clear_all() -> void:
	_rows.clear()
	_refresh()


func _accept() -> void:
	# A button may have just changed the number. Only parse a pending
	# edit from a focused field, before it has emitted value_changed.
	if _quantity.get_line_edit().has_focus():
		_quantity.apply()
	if not _apply.disabled:
		applied.emit(_side, _rows.duplicate(true))
		hide()


func _refresh() -> void:
	var counts := FleetClasses.totals(_rows)
	var total := 0
	var used := 0
	var overflow := ""
	for key: String in FleetClasses.KINDS:
		total += _limits[key]
		used += counts[key]
		_filters[key].text = "%s    %d / %d" % [str(FleetClasses.LABELS[key]).to_upper(), counts[key], _limits[key]]
		if counts[key] > _limits[key]:
			overflow = "%s exceeds the fleet size by %d. Reduce quantities or clear the list." % [FleetClasses.LABELS[key], counts[key] - _limits[key]]
	_filters[""].text = "ALL CLASSES"
	for key: String in _filters:
		_filters[key].set_pressed_no_signal(key == _category)
	_sum.text = "%d ASSIGNED     %d AUTOMATIC" % [used, maxi(0, total - used)]
	_status.text = "The seed fills the remaining places. It can also pick a class you’ve chosen." if overflow == "" else overflow
	_status.add_theme_color_override("font_color", Desk.LABEL if overflow == "" else Desk.AMBER)
	_apply.disabled = overflow != ""
	_clear.disabled = _rows.is_empty()
	_chosen.clear_rows()
	var amounts := {}
	for row: Dictionary in _rows:
		var spec := DataDB.platform(row.platform)
		amounts[row.platform] = int(row.count)
		_chosen.add_row(spec.display_name, spec.nation, Color.TRANSPARENT, "×%d" % row.count)
	var index := _index()
	if index >= 0:
		_chosen.select(index)
		_chosen.ensure_current_is_visible()
	for i in _shown.size():
		var amount := int(amounts.get(_shown[i].id, 0))
		_list.row_badges[i] = "×%d" % amount if amount else ""
	_list.queue_redraw()
	_portrait.spec_override = _spec
	var present := int(_rows[index].count) if index >= 0 else 0
	var free := 0
	if _spec == null:
		_title.text = "No matches"
		_note.text = "Try a different filter or a shorter search."
	else:
		var key := FleetClasses.kind(_spec)
		free = maxi(0, int(_limits[key]) - int(counts[key]))
		_title.text = _spec.display_name
		var pool := ShipNames.choices(_spec.id)
		_note.text = "%d open places" % free if free != 1 else "1 open place"
		if not pool.is_empty():
			_note.text += "   ·   %d historical name%s" % [pool.size(), "" if pool.size() == 1 else "s"]
		if _limits[key] == 0:
			_note.text = "Increase %s in Fleet Builder first." % str(FleetClasses.LABELS[key]).to_lower()
	_title.tooltip_text = _title.text
	_loading = true
	_quantity.max_value = present + free
	_quantity.value = present
	_quantity.editable = present + free > 0
	_loading = false
	_remove.disabled = present == 0
	_fill.disabled = free == 0
