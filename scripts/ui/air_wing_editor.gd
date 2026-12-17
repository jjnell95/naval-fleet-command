extends VBoxContainer
## Edit the aircraft in a host's air_wing without absorbing individually
## authored aircraft or changing the callsigns and fits of existing flights.

signal edited(host: Dictionary, wing: Array)

const Search := preload("res://scripts/ui/equipment_search.gd")
const MODERN := {
	"USAF watch": {"usaf_aew_e3": 1, "usaf_fighter_f15ex": 2, "usaf_fighter_f35a": 2, "usaf_kc46a": 1},
	"Maritime patrol": {"usn_mpa_p8a": 2, "usn_helo_mh60r": 2},
	"Air rescue": {"usaf_hc130j": 1, "usaf_hh60w": 2},
}
const COLD_WAR := {
	"Maritime patrol": {"cw90_p3c": 2, "cw90_hh3f": 2},
	"Relief flights": {"cw90_c130h": 2, "cw90_c9a": 1, "cw90_hh65a": 2},
}

var _host: Dictionary
var _spec: PlatformSpec
var _booked: int
var _reserved: Dictionary
var _wing: Array
var _counts := {}
var _spins := {}
var _free := 0
var _station := false
var _aircraft: Array[PlatformSpec] = []
var _capacity: Label
var _search: LineEdit
var _picker: OptionButton
var _groups: OptionButton
var _description: Label
var _add: Button
var _busy := false


func clear() -> void:
	_host = {}
	_spec = null
	_wing = []
	_spins.clear()
	_counts.clear()
	_aircraft.clear()
	_clear_rows()


func inspect(host: Dictionary, spec: PlatformSpec, roster: Dictionary) -> void:
	_host = host
	_spec = spec
	_booked = int(roster.based.get(host.get("callsign", ""), 0))
	_reserved = roster.names.duplicate()
	_station = spec.nation.is_empty() and spec.flight_facility() == "airfield"
	_wing = host.air_wing if host.has("air_wing") else _defaults()
	for entry: Dictionary in _wing:
		var name := str(entry.get("callsign", ""))
		if name.is_empty():
			name = str(entry.get("squadron", ""))
		if not name.is_empty():
			_reserved[name] = true
	_aircraft.clear()
	for plane: PlatformSpec in DataDB.all_platforms():
		if _compatible(plane):
			_aircraft.append(plane)
	_rebuild()


func _compatible(plane: PlatformSpec) -> bool:
	return _spec != null and plane != null and _spec.can_operate(plane) and \
		plane.id.begins_with("cw90_") == _spec.id.begins_with("cw90_")


## Match the loader's automatic detachment order. Opening the inspector
## never turns a default into an explicitly assigned wing.
func _defaults() -> Array:
	var room := _spec.aircraft_capacity - _booked
	var flights := []
	for entry: Dictionary in ScenarioLoader._default_wing(_spec):
		if room <= 0:
			break
		entry.count = mini(room, int(entry.count))
		flights.append(entry)
		room -= int(entry.count)
	return flights


func _clear_rows() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _rebuild(group_index := 0) -> void:
	_clear_rows()
	_counts.clear()
	_spins.clear()
	for entry: Dictionary in _wing:
		var id := str(entry.get("platform", ""))
		_counts[id] = int(_counts.get(id, 0)) + int(entry.get("count", 1))
	_capacity = Label.new()
	_capacity.name = "WingCapacity"
	_capacity.theme_type_variation = "HeaderLabel"
	_capacity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_capacity)
	if _booked > 0:
		var separate := Label.new()
		separate.text = "Includes %d assigned separately" % _booked
		separate.theme_type_variation = "DimLabel"
		separate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(separate)
	if _station:
		_build_groups(group_index)
		_search = LineEdit.new()
		_search.name = "AircraftSearch"
		_search.clear_button_enabled = true
		_search.placeholder_text = "Find aircraft by name, nation or role"
		_search.text_changed.connect(_filter)
		_search.text_submitted.connect(_submit)
		add_child(_search)
		_picker = OptionButton.new()
		_picker.name = "AddAircraft"
		_picker.fit_to_longest_item = false
		_picker.item_selected.connect(_choose)
		add_child(_picker)
	for plane in _aircraft:
		if not _counts.has(plane.id) and not _spec.default_air_wing.has(plane.id):
			if _station or plane.nation != _spec.nation:
				continue
		var row := HBoxContainer.new()
		add_child(row)
		var label := Label.new()
		label.text = plane.short_name
		label.tooltip_text = plane.display_name
		label.theme_type_variation = "DimLabel"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var spin := SpinBox.new()
		spin.custom_minimum_size.x = 92
		spin.value_changed.connect(_spin_changed.bind(plane.id))
		row.add_child(spin)
		_spins[plane.id] = spin
	_refresh()


func _build_groups(index: int) -> void:
	var choices: Dictionary = COLD_WAR if _spec.id.begins_with("cw90_") else MODERN
	var row := HBoxContainer.new()
	add_child(row)
	_groups = OptionButton.new()
	_groups.name = "FlightGroup"
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_groups.fit_to_longest_item = false
	for label: String in choices:
		_groups.add_item(label)
		_groups.set_item_metadata(_groups.item_count - 1, choices[label])
	_groups.select(index)
	_groups.item_selected.connect(_preview)
	row.add_child(_groups)
	_add = Button.new()
	_add.name = "AddFlightGroup"
	_add.pressed.connect(_add_group)
	row.add_child(_add)
	_description = Label.new()
	_description.name = "GroupContents"
	_description.theme_type_variation = "DimLabel"
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_description)


func _refresh() -> void:
	_busy = true
	var used := _booked
	for count: int in _counts.values():
		used += count
	_free = maxi(0, _spec.aircraft_capacity - used)
	var space := "%d free" % _free if used <= _spec.aircraft_capacity else "%d over" % (used - _spec.aircraft_capacity)
	_capacity.text = "AIR WING   %d / %d   ·   %s" % [used, _spec.aircraft_capacity, space]
	_capacity.tooltip_text = "Individual aircraft and later arrivals use their own spaces. The numbers below change only this wing."
	for id: String in _spins:
		var count := int(_counts.get(id, 0))
		var spin: SpinBox = _spins[id]
		spin.max_value = count + _free
		spin.set_value_no_signal(count)
	if _station:
		_preview(_groups.selected)
		_filter(_search.text)
	_busy = false


func _filter(query: String) -> void:
	_picker.clear()
	_picker.add_item("Add aircraft…")
	var terms := Search.words(query)
	for plane in _aircraft:
		if terms.is_empty() and _spins.has(plane.id):
			continue
		if Search.matches(terms, Search.platform_text(plane)):
			_picker.add_item("%s   %s" % [plane.nation, plane.short_name])
			var index := _picker.item_count - 1
			_picker.set_item_metadata(index, plane.id)
			_picker.set_item_tooltip(index, plane.display_name + " · " + plane.role)
	var n := _picker.item_count - 1
	_picker.disabled = n == 0 or _free == 0
	if _free == 0:
		_picker.set_item_text(0, "No free spaces")
	elif n == 0:
		_picker.set_item_text(0, "No other aircraft match")
	elif n == 1:
		_picker.set_item_text(0, "Add %s   ·   Enter" % _picker.get_item_text(1))
	elif not terms.is_empty():
		_picker.set_item_text(0, "Add aircraft…   %d matches" % n)


func _submit(_query: String) -> void:
	if _picker.disabled:
		return
	if _picker.item_count == 2:
		_choose(1)
	else:
		_picker.show_popup()


func _choose(index: int) -> void:
	if not _picker.disabled and index > 0:
		var id := str(_picker.get_item_metadata(index))
		set_count(id, int(_counts.get(id, 0)) + 1)


func _preview(index: int) -> void:
	var group: Dictionary = _groups.get_item_metadata(index)
	var items := PackedStringArray()
	var total := 0
	for id: String in group:
		var plane := DataDB.platform(id)
		total += int(group[id])
		items.append("%d\u00a0×\u00a0%s" % [group[id], plane.short_name])
	_description.text = "  ·  ".join(items)
	_add.disabled = total > _free
	_add.text = "Add %d" % total
	_add.tooltip_text = ("Needs %d spaces. %d free." % [total, _free] if _add.disabled else
			"Add the whole group in one edit. Existing flights keep their callsigns and loadouts.")


func _new_flight(id: String, count: int) -> Dictionary:
	var flight := {"platform": id, "count": count}
	var base := str(_host.get("callsign", "")).strip_edges()
	if base.is_empty():
		return flight
	var name := "%s %s" % [base, DataDB.platform(id).short_name]
	# If a named flight already owns that prefix or one of the individual
	# arrivals uses its numbers, let the loader generate a free callsign.
	if not _counts.has(id) and not _reserved.has(name):
		for i in _spec.aircraft_capacity:
			if _reserved.has("%s %d" % [name, i + 1]):
				return flight
		flight["callsign"] = name
	return flight


func _add_group() -> void:
	if _spec == null or _add.disabled:
		return
	var index := _groups.selected
	var group: Dictionary = _groups.get_item_metadata(index)
	var entries := _wing.duplicate(true)
	for id: String in group:
		if not _compatible(DataDB.platform(id)):
			return
		entries.append(_new_flight(id, int(group[id])))
	_wing = entries
	edited.emit(_host, entries)
	_rebuild(index)


func _spin_changed(value: float, id: String) -> void:
	if not _busy:
		set_count(id, int(value))


## Keep separately named squadrons separate. Reducing the type's total
## removes aircraft from the last flight first.
func set_count(id: String, count: int) -> void:
	var current := int(_counts.get(id, 0))
	if current == count or count < 0 or count > current + _free or not _compatible(DataDB.platform(id)):
		return
	var entries := _wing.duplicate(true)
	if current == 0:
		entries.append(_new_flight(id, count))
	else:
		var delta := count - current
		for i in range(entries.size() - 1, -1, -1):
			var flight: Dictionary = entries[i]
			if flight.platform != id:
				continue
			var previous := int(flight.get("count", 1))
			var revised := maxi(0, previous + delta)
			if revised == 0:
				entries.remove_at(i)
			else:
				flight.count = revised
			delta -= revised - previous
			if delta == 0:
				break
	_wing = entries
	edited.emit(_host, entries)
	if _spins.has(id):
		_counts[id] = count
		_refresh()
	else:
		_rebuild(_groups.selected if _station else 0)
