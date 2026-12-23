class_name MinefieldEditor
extends VBoxContainer
## The mission editor's minefield inspector: what the selected field holds, who laid it and whether
## the other side has been told where it is. The editor owns the document; this shows one field of it
## and asks for changes.

signal changed(key: String, value: Variant)
signal delete_requested()

const KIND_IDS: Array[String] = ["contact", "moored", "bottom"]
const SIDES: Array[String] = ["RED", "BLUE"]

var _title: Label
var _controls: VBoxContainer
var _kind: OptionButton
var _side: OptionButton
var _rows: SpinBox
var _columns: SpinBox
var _depth: SpinBox
var _reported: CheckBox
var _syncing := false


func _init() -> void:
	add_theme_constant_override("separation", 5)
	_title = Label.new()
	_title.theme_type_variation = "DimLabel"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	_controls = VBoxContainer.new()
	_controls.add_theme_constant_override("separation", 5)
	add_child(_controls)
	_kind = OptionButton.new()
	for id in KIND_IDS:
		_kind.add_item(str(MineManager.KINDS[id]["name"]))
	_kind.item_selected.connect(func(i: int) -> void: _send("kind", KIND_IDS[i]))
	_kind.tooltip_text = "A contact mine needs a hull to touch it. An influence mine fires as a ship passes near. Bottom mines laid in more than %d m of water are moored instead." % int(MineManager.BOTTOM_LIMIT_M)
	_controls.add_child(_kind)
	_side = OptionButton.new()
	for side in SIDES:
		_side.add_item("Laid by " + side)
	_side.item_selected.connect(func(i: int) -> void: _send("faction", SIDES[i]))
	_controls.add_child(_side)
	_rows = _spin("Rows", 1, MineManager.MAX_PER_FIELD, "rows")
	_columns = _spin("Columns", 1, MineManager.MAX_PER_FIELD, "columns")
	_depth = _spin("Depth (m, moored mines)", 1, 200, "depth_m")
	_depth.tooltip_text = "A contact mine deeper than a ship's draft lets her pass. A bottom mine lies on the charted sea floor."
	_reported = CheckBox.new()
	_reported.text = "Reported to the other side"
	_reported.tooltip_text = "Marks the box as a danger area on their chart. The mines themselves still have to be found."
	_reported.toggled.connect(func(on: bool) -> void: _send("reported", on))
	_controls.add_child(_reported)
	var remove := Button.new()
	remove.text = "DELETE MINEFIELD"
	remove.pressed.connect(func() -> void: delete_requested.emit())
	_controls.add_child(remove)


func _spin(label: String, low: int, high: int, key: String) -> SpinBox:
	var row := HBoxContainer.new()
	_controls.add_child(row)
	var text := Label.new()
	text.text = label
	text.theme_type_variation = "DimLabel"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.custom_minimum_size.x = 92
	box.value_changed.connect(func(v: float) -> void: _send(key, int(v)))
	row.add_child(box)
	return box


func _send(key: String, value: Variant) -> void:
	if not _syncing:
		changed.emit(key, value)


func show_field(field: Dictionary, count: int) -> void:
	_syncing = true
	_controls.visible = not field.is_empty()
	if field.is_empty():
		_title.text = "%d minefield%s. Choose MINES and click two corners to lay one, or click inside one to edit it." % [count, "" if count == 1 else "s"]
	else:
		var box := MineManager.field_rect(field).size
		_title.text = "%s · %d mines in %.1f × %.1f nm" % [field.get("id", ""), int(field.get("rows", 1)) * int(field.get("columns", 1)), box.x, box.y]
		_kind.select(maxi(KIND_IDS.find(str(field.get("kind", "contact"))), 0))
		_side.select(maxi(SIDES.find(str(field.get("faction", "RED"))), 0))
		_rows.value = int(field.get("rows", 1))
		_columns.value = int(field.get("columns", 1))
		_depth.value = float(field.get("depth_m", 4))
		_depth.editable = field.get("kind", "contact") != "bottom"
		_reported.button_pressed = field.has("reported_to")
	_syncing = false
