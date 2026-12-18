class_name FleetRoster
extends ItemList
## Select ships and deck aircraft without hunting for overlapping map symbols.
signal unit_located(position: Vector2)
signal count_changed(shown: int, total: int)

enum Scope { ALL, SHIPS, BOATS, FLYING, PARKED, SHORE, RESCUE }
const SCOPES := ["All units", "Ships", "Submarines", "In flight", "On deck / base", "Shore", "Rescue"]


## The information that stays the same as the clock advances. Rebuild an
## entry if its callsign or class changes. State is sampled separately.
class Listing:
	var name: String
	var spec: PlatformSpec
	var number: String
	var text: String
	var words: PackedStringArray
	var last_state := ""
	var tooltip: String

	func _init(u: Unit, id: String) -> void:
		name = u.callsign
		spec = u.spec
		number = id
		text = ("%s %s %s" % [name, spec.display_name, spec.short_name]).to_lower()
		words = text.split(" ", false)
		tooltip = "%s\n%s\nDouble-click to center" % [spec.display_name, spec.role]


var scope := Scope.ALL
var map: TacticalMap
var _rows: Array[Unit] = []
var _members: Array[Unit] = []
var _primed := false
var _listings: Dictionary[Unit, Listing] = {}
var _indices: Dictionary[Unit, int] = {}
var _number := ""
var _timer := 0.0
var _terms := PackedStringArray()
var _reset_scroll_on_open := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	select_mode = ItemList.SELECT_MULTI
	tooltip_text = "Ctrl- or Command-click to select several platforms. Double-click a row or press Enter to show it on the chart."
	add_theme_font_size_override("font_size", 12)
	add_theme_constant_override("v_separation", 10)
	item_selected.connect(func(_i: int) -> void: _push_selection())
	multi_selected.connect(func(_i: int, _selected: bool) -> void: _push_selection())
	item_activated.connect(_locate_row)
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _sync_visibility() -> void:
	set_process(is_visible_in_tree())
	if is_processing():
		_refresh(_reset_scroll_on_open or not _primed)
		_reset_scroll_on_open = false


func _locate_row(index: int) -> void:
	if map == null or index < 0 or index >= _rows.size():
		return
	var unit := _rows[index]
	if not unit.alive or unit.departed or unit.faction != map.player_faction:
		return
	var source := unit.home if unit.is_aircraft() and not unit.in_flight() and unit.home != null else unit
	if not source.alive or source.departed or source.faction != map.player_faction:
		return
	if not SubmarineComms.connected(source) and not source.comms_report.has("position"):
		return
	var plot := SubmarineComms.reported_position(source)
	if plot.is_finite():
		unit_located.emit(plot)


func _push_selection() -> void:
	if map == null:
		return
	var units: Array[Unit] = []
	# Ctrl/Command and Shift extend a selection across searches. A plain click replaces it.
	if filtered() and (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_SHIFT)):
		for u: Unit in map.selected:
			if u.alive and not u.departed and u.faction == map.player_faction and not _indices.has(u):
				units.append(u)
	for index in get_selected_items():
		if index >= 0 and index < _rows.size():
			var u := _rows[index]
			if u.alive and not u.departed and u.faction == map.player_faction:
				units.append(u)
	map.select_units(units)


func filtered() -> bool:
	return scope != Scope.ALL or _number != "" or not _terms.is_empty()


func set_scope(index: int) -> void:
	scope = clampi(index, 0, SCOPES.size() - 1) as Scope
	_filter_changed()


func filter_by(query: String) -> void:
	_terms = query.to_lower().split(" ", false)
	_number = ""
	if not _terms.is_empty() and _terms[0].begins_with("#"):
		var digits := _terms[0].substr(1)
		_terms.remove_at(0)
		# Ignore leading zeros but never wrap an invalid number to a real ship.
		var valid := digits.length() <= 4 and digits.is_valid_int() and not digits.begins_with("+") and digits.to_int() > 0
		_number = digits.pad_zeros(4) if valid else "?"
	_filter_changed()


func _filter_changed() -> void:
	if is_visible_in_tree():
		# Keystrokes filter the latest roster. Keep the half-second clock running
		# while typing. Enter and Select listed always check the current watch.
		if _primed:
			_rebuild(true, false)
		else:
			_refresh(true)
	else:
		# A new engagement resets the filter while the board is closed.
		_primed = false
		_rows.clear()
		_members.clear()
		_listings.clear()
		_indices.clear()
		clear()
		_reset_scroll_on_open = true


func reset_filter() -> void:
	scope = Scope.ALL
	_primed = false
	filter_by("")


func select_listed() -> void:
	if map == null:
		return
	# Resolve a new launch, loss or arrival between refreshes before selecting.
	_refresh()
	if not _rows.is_empty():
		map.select_units(_rows)
		sync_selection(map.selected)
		grab_focus()


func focus_results(query: String) -> void:
	_refresh()
	if _rows.is_empty():
		return
	grab_focus()
	# A carrier's whole air wing can contain its callsign, and "Flight 1" can match "Flight 10".
	var exact := query.strip_edges().to_lower()
	var matches := _rows.filter(func(u: Unit) -> bool: return u.callsign.to_lower() == exact)
	if matches.size() == 1 or _rows.size() == 1:
		var match_unit: Unit = matches[0] if matches.size() == 1 else _rows[0]
		select(_indices[match_unit])
		ensure_current_is_visible()
		map.select_units([match_unit])


func _in_scope(u: Unit) -> bool:
	match scope:
		Scope.SHIPS: return u.spec.domain == "surface"
		Scope.BOATS: return u.spec.domain == "subsurface"
		Scope.FLYING: return u.in_flight()
		Scope.PARKED: return u.is_aircraft() and not u.in_flight()
		Scope.SHORE: return u.spec.domain == "land"
		Scope.RESCUE: return u.awaiting_evacuation > 0 or u.evacuation_party > 0 or u.awaiting_rescue > 0 or u.rescue_ship != null or u.people_aboard > 0
	return true


func _matches(card: Listing) -> bool:
	if _number != "" and card.number != _number:
		return false
	if _terms.is_empty():
		return true
	# Requiring a separate word for each part keeps "BLUE 48" distinct
	# from a helicopter with the single callsign prefix "BLUE-48".
	for term in _terms:
		if not card.text.contains(term):
			return false
	if _terms.size() == 1:
		return true
	var words := card.words.duplicate()
	for term in _terms:
		var found := false
		for i in words.size():
			if words[i].contains(term):
				words.remove_at(i)
				found = true
				break
		if not found:
			return false
	return true


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/roster", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	_timer += delta
	if _timer >= 0.5:
		_refresh()


static func _state(u: Unit) -> String:
	if u.awaiting_evacuation > 0:
		return "%d WAIT" % u.awaiting_evacuation
	if u.awaiting_rescue > 0:
		return "%d WAIT" % u.awaiting_rescue
	if not u.is_aircraft():
		return "SUB" if u.submerged() else ("SHORE" if u.spec.domain == "land" else "SURF")
	if u.people_aboard > 0:
		return "%d ABOARD" % u.people_aboard
	if u.rescue_ship != null:
		return "PICKUP" if u.rescue_elapsed_s > 0.0 else "RESCUE"
	if u.flight_state == Unit.FlightState.RECOVERING:
		return "LAND"
	if u.returning:
		return "RTB"
	match u.flight_state:
		Unit.FlightState.TURNAROUND: return "REARM"
		Unit.FlightState.RESERVE: return "RESERVE"
		Unit.FlightState.LAUNCHING: return "LAUNCH"
	return "AIR" if u.airborne() else "DECK"


func _refresh(query_changed := false) -> void:
	_timer = 0.0
	if map == null or map.unit_manager == null:
		return
	_primed = true
	var members: Array[Unit] = []
	var changed := false
	for u: Unit in map.unit_manager.units:
		if not u.alive or u.departed or u.faction != map.player_faction:
			continue
		members.append(u)
		var card: Listing = _listings.get(u)
		if card == null or card.name != u.callsign or card.spec != u.spec:
			_listings[u] = Listing.new(u, map.track_number_text(u))
			changed = true
	if members != _members:
		changed = true
		if _listings.size() > members.size():
			var current: Dictionary[Unit, Listing] = {}
			for u: Unit in members:
				current[u] = _listings[u]
			_listings = current
		_members = members
	# Only the flight and rescue filters can change as time advances.
	if changed or query_changed or scope in [Scope.FLYING, Scope.PARKED, Scope.RESCUE]:
		_rebuild(query_changed, changed)
	else:
		_update_rows(false)


func _rebuild(query_changed: bool, changed: bool) -> void:
	var next: Array[Unit] = []
	if not filtered():
		next = _members
	elif scope == Scope.ALL and _number == "" and _terms.size() == 1:
		var term := _terms[0]
		for u: Unit in _members:
			if _listings[u].text.contains(term):
				next.append(u)
	else:
		for u: Unit in _members:
			if _in_scope(u) and _matches(_listings[u]):
				next.append(u)
	var redraw := changed or next != _rows
	if redraw:
		var scroll := 0.0 if query_changed else get_v_scroll_bar().value
		clear()
		_indices.clear()
		_rows = next
		get_v_scroll_bar().set_deferred("value", scroll)
	elif query_changed:
		get_v_scroll_bar().value = 0.0
	if _rows.is_empty():
		if filtered() and item_count == 0:
			add_item("No matching friendly platforms")
			set_item_disabled(0, true)
		elif not filtered() and item_count > 0:
			clear()
	if redraw or query_changed:
		count_changed.emit(_rows.size(), _members.size())
	_update_rows(redraw)


func _update_rows(redraw: bool) -> void:
	for i in _rows.size():
		var u := _rows[i]
		var card := _listings[u]
		var state := _state(u)
		if redraw:
			_indices[u] = add_item("%s  %s  /  %s" % [card.number, state, card.name])
			set_item_tooltip(i, card.tooltip)
		elif state != card.last_state:
			set_item_text(i, "%s  %s  /  %s" % [card.number, state, card.name])
		else:
			continue
		card.last_state = state
		set_item_custom_fg_color(i, UITheme.COL_BLUE if not u.is_aircraft() else (UITheme.COL_ACCENT if u.in_flight() else UITheme.COL_DIM))
	sync_selection(map.selected)


func sync_selection(units: Array) -> void:
	# Look up rows in constant time even for a selection of several hundred.
	var wanted := {}
	for u: Unit in units:
		if _indices.has(u):
			var index := _indices[u]
			wanted[index] = true
			if not is_selected(index):
				select(index, false)
	for index in get_selected_items():
		if not wanted.has(index):
			deselect(index)
