class_name FlightSchedulePanel
extends VBoxContainer
## Fleet-wide flights while Air Operations has time stopped. A cycle
## countdown is not a predicted landing. Keep unknown times open.

signal located(position: Vector2)
signal follow_requested(aircraft: Unit)

const PAGE_SIZE := 48

var watch: FlightPause
var simulation: Simulation
var table := Tree.new()
var _all: Array[FlightSchedule.Entry] = []
var _bases: Array[Unit] = []
var _filter := OptionButton.new()
var _find := LineEdit.new()
var _matches := Label.new()
var _preferred: Unit
var _found: Array[FlightSchedule.Entry] = []
var _titles := {}
var _search_key := {}
var _first := 0
var _prev: Button
var _next: Button
var _detail := Label.new()
var _status := Label.new()
var _locate: Button
var _follow: Button
var _pause: Button
var _clear: Button


func _ready() -> void:
	var heading := HBoxContainer.new()
	add_child(heading)
	var label := Label.new()
	label.text = "FLIGHT SCHEDULE"
	label.add_theme_color_override("font_color", UITheme.INK_BLUE)
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	heading.add_child(label)
	_filter.custom_minimum_size.x = 230
	_filter.fit_to_longest_item = false
	_filter.clip_text = true
	_filter.item_selected.connect(func(_i: int) -> void: _filter_rows())
	heading.add_child(_filter)
	_find.placeholder_text = "Find flight or base"
	_find.tooltip_text = "Filter by callsign, aircraft type, base, activity or mission. Press Enter to focus the list."
	_find.accessibility_name = "Filter the flight schedule"
	_find.custom_minimum_size.x = 196
	_find.clear_button_enabled = true
	_find.text_changed.connect(func(_text: String) -> void: _filter_rows())
	_find.text_submitted.connect(func(_text: String) -> void: focus_table())
	heading.add_child(_find)
	_prev = _button(heading, "<", _turn_page.bind(-1))
	_prev.custom_minimum_size.x = 28
	_prev.tooltip_text = "Previous flights [Page Up]"
	_matches.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_matches.custom_minimum_size.x = 66
	_matches.add_theme_font_size_override("font_size", 11)
	_matches.add_theme_color_override("font_color", UITheme.INK_DIM)
	heading.add_child(_matches)
	_next = _button(heading, ">", _turn_page.bind(1))
	_next.custom_minimum_size.x = 28
	_next.tooltip_text = "Next flights [Page Down]"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.add_theme_font_size_override("font_size", 12)
	heading.add_child(_status)

	table.hide_root = true
	table.column_titles_visible = true
	table.select_mode = Tree.SELECT_ROW
	table.size_flags_vertical = SIZE_EXPAND_FILL
	table.accessibility_name = "Flight schedule for your fleet"
	var columns := ["AIRFRAME", "TYPE", "BASE", "ACTIVITY", "CYCLE", "DUE", "MISSION"]
	var ratios := [4, 4, 6, 3, 3, 3, 3]
	table.columns = columns.size()
	for i in columns.size():
		table.set_column_title(i, columns[i])
		table.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		table.set_column_expand_ratio(i, ratios[i])
	table.item_selected.connect(_actions)
	table.item_activated.connect(_show_position)
	table.gui_input.connect(_table_key)
	add_child(table)
	_detail.clip_text = true
	_detail.add_theme_font_size_override("font_size", 12)
	add_child(_detail)

	var actions := HBoxContainer.new()
	add_child(actions)
	_locate = _button(actions, "SHOW ON CHART", _show_position)
	_follow = _button(actions, "FOLLOW FLIGHT", func() -> void:
		var entry := selected()
		if entry != null and _can_follow(entry.aircraft):
			follow_requested.emit(entry.aircraft))
	actions.add_spacer(false)
	_pause = _button(actions, "SET FLIGHT PAUSE", func() -> void:
		var entry := selected()
		if entry != null and watch.arm(entry.aircraft, simulation.player_faction):
			_actions())
	_clear = _button(actions, "CLEAR FLIGHT PAUSE", func() -> void:
		watch.cancel()
		_actions())


static func _button(parent: HBoxContainer, title: String, run: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 28
	b.pressed.connect(run)
	parent.add_child(b)
	return b


func clear() -> void:
	table.clear()
	_all.clear()
	_found.clear()
	_titles.clear()
	_search_key.clear()
	_bases.clear()
	_filter.clear()
	_find.text = ""
	_preferred = null


func refresh(source: Simulation, pause: FlightPause) -> void:
	simulation = source
	watch = pause
	var previous := selected()
	clear()
	_preferred = watch.aircraft if watch.armed() else previous.aircraft if previous != null else null
	for a: Unit in source.unit_manager.units:
		var entry := FlightSchedule.event_for(a, source.player_faction)
		if entry != null:
			_all.append(entry)
	if visible:
		prepare_table()


## The launch plan only needs a count. Defer sorting, menu construction
## and all TreeItems until the player actually opens the schedule.
func prepare_table(requested: Unit = null) -> void:
	if table.get_root() != null:
		return
	var seen := {}
	for entry: FlightSchedule.Entry in _all:
		if not seen.has(entry.base):
			seen[entry.base] = true
			_bases.append(entry.base)
	_bases.sort_custom(func(a: Unit, b: Unit) -> bool: return FlightSchedule.base_label(a).naturalnocasecmp_to(FlightSchedule.base_label(b)) < 0)
	_filter.add_item("All flights")
	for base: Unit in _bases:
		_filter.add_item(FlightSchedule.base_label(base))
	_filter.select(0)
	_filter.disabled = _bases.size() < 2
	_all.sort_custom(_before)
	table.set_column_title(5, "DUE UTC" if SimClock.start_unix_time > 0 else "ELAPSED")
	_prepare_index(requested)


static func _section(entry: FlightSchedule.Entry) -> int:
	if entry.phase == FlightSchedule.Phase.FLYING:
		return 3
	if entry.hold != "":
		return 2
	return int(entry.phase == FlightSchedule.Phase.RETURN)


static func _before(a: FlightSchedule.Entry, b: FlightSchedule.Entry) -> bool:
	# Active timers, incoming flights, holds, then flights still out by fuel.
	var first := _section(a)
	var second := _section(b)
	if first != second:
		return first < second
	if a.priority() != b.priority():
		return a.priority() < b.priority()
	return a.aircraft.id < b.aircraft.id


static func due(entry: FlightSchedule.Entry, aviation: AviationManager) -> String:
	if entry.hold != "" or entry.phase in [FlightSchedule.Phase.RETURN, FlightSchedule.Phase.FINAL, FlightSchedule.Phase.FLYING]:
		return "—"
	var then := ceili(SimClock.sim_time + aviation.cycle_delay(entry.seconds))
	if SimClock.start_unix_time <= 0:
		return Geo.format_duration(then)
	var start := SimClock.start_unix_time
	var days := (start + then) / 86400 - (start + int(SimClock.sim_time)) / 86400
	return Time.get_time_string_from_unix_time(start + then) + (" +%dd" % days if days > 0 else "")


func count() -> int:
	return _all.size()


func _filtered_base() -> Unit:
	return _bases[_filter.selected - 1] if _filter.selected > 0 else null


func _prepare_index(requested: Unit) -> void:
	var reported_id := watch.take_reported_id()
	for m: AirMission in simulation.air_mission_manager.active_missions(simulation.player_faction):
		var title := "%s %d" % [m.kind_name(), m.id]
		for a: Unit in m.aircraft:
			_titles[a] = title
	for entry: FlightSchedule.Entry in _all:
		var a := entry.aircraft
		if requested == null and reported_id >= 0 and reported_id == a.id:
			requested = a
		var title: String = _titles.get(a, "")
		_search_key[a] = ("%s %s %s %s %s %s" % [a.callsign, a.spec.short_name, a.spec.display_name, entry.base_name(), entry.label(), title]).to_lower()
	_filter_rows(requested)


func _filter_rows(requested: Unit = null) -> void:
	var base := _filtered_base()
	var query := _find.text.strip_edges().to_lower()
	var previous := selected()
	var prefer := watch.aircraft if watch.armed() else previous.aircraft if previous != null else _preferred
	if requested != null:
		# Opening a different flight must not replace a pending watch.
		prefer = requested
	var focus := 0
	_found.clear()
	for entry: FlightSchedule.Entry in _all:
		if _filter.selected > 0 and base != entry.base:
			continue
		if not query.is_empty() and not _search_key[entry.aircraft].contains(query):
			continue
		if entry.aircraft == prefer:
			focus = _found.size()
		_found.append(entry)
	_display(focus)


func rows_on_page() -> int:
	# Keep the search field still as matches come and go.
	return mini(PAGE_SIZE, _all.size())


## Only visible pages need TreeItems. A short last page keeps the same
## height so the page controls stay put while going through a large fleet.
func _display(focus: int) -> void:
	table.clear()
	var root := table.create_item()
	focus = clampi(focus, 0, maxi(0, _found.size() - 1))
	_first = (focus / PAGE_SIZE) * PAGE_SIZE
	var end := mini(_first + PAGE_SIZE, _found.size())
	for i in range(_first, end):
		var entry := _found[i]
		var item := table.create_item(root)
		item.set_metadata(0, entry)
		var a := entry.aircraft
		var title: String = _titles.get(a, "")
		# Generated squadrons include the ship name in every callsign.
		# Keep each aircraft number visible beside the separate base column.
		var name := entry.flight_name()
		var fields := [name, a.spec.short_name, entry.base_name(), entry.label(), entry.remaining(), due(entry, simulation.aviation_manager), title]
		var hint := "%s · %s\n%s\n%s" % [a.callsign, a.spec.display_name, entry.base_name(), entry.explanation()]
		for col in fields.size():
			item.set_text(col, fields[col])
			item.set_tooltip_text(col, hint)
		UITheme.status_ink(item, 3, UITheme.INK_BLUE)
		if entry.hold != "":
			UITheme.status_ink(item, 4, UITheme.INK_RED)
		elif entry.phase in [FlightSchedule.Phase.FINAL, FlightSchedule.Phase.RETURN] or (entry.phase == FlightSchedule.Phase.FLYING and a.fuel_fraction() < 0.35):
			UITheme.status_ink(item, 4, UITheme.INK_AMBER)
	_prev.visible = _found.size() > PAGE_SIZE
	_next.visible = _prev.visible
	_matches.custom_minimum_size.x = 116 if _prev.visible else 66
	_prev.disabled = _first == 0
	_next.disabled = end >= _found.size()
	_matches.text = "%d–%d / %d" % [_first + 1, end, _found.size()] if _prev.visible else "%d / %d" % [_found.size(), count()]
	if end > 0:
		var selected_row := root.get_child(focus - _first)
		selected_row.select(0)
		table.ensure_cursor_is_visible.call_deferred()
	_actions()


func _turn_page(delta: int) -> void:
	_display(_first + delta * PAGE_SIZE)
	focus_table.call_deferred()


func _table_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or _found.is_empty():
		return
	var target := -1
	var current := table.get_selected()
	match event.keycode:
		KEY_HOME: target = 0
		KEY_END: target = _found.size() - 1
		KEY_PAGEUP:
			if _first > 0:
				target = _first - PAGE_SIZE
		KEY_PAGEDOWN:
			if not _next.disabled:
				target = _first + PAGE_SIZE
		KEY_UP:
			if _first > 0 and current != null and current.get_prev() == null:
				target = _first - 1
		KEY_DOWN:
			if not _next.disabled and current != null and current.get_next() == null:
				target = _first + PAGE_SIZE
	if target < 0:
		return
	table.accept_event()
	_display(target)


func selected() -> FlightSchedule.Entry:
	var item := table.get_selected()
	return item.get_metadata(0) if item != null else null


static func _can_follow(a: Unit) -> bool:
	return a != null and (a.in_flight() or a.flight_state == Unit.FlightState.LAUNCHING)


func _actions() -> void:
	var entry := selected()
	var a := entry.aircraft if entry != null else null
	var action := FlightPause.action_for(a, simulation.player_faction)
	_locate.disabled = a == null
	_follow.disabled = not _can_follow(a)
	_detail.text = "%s · %s · %s" % [entry.flight_name(), entry.base_name(), entry.explanation(simulation.aviation_manager)] if a != null else "No matches. Try another flight or clear the filter."
	_detail.tooltip_text = _detail.text
	_clear.disabled = not watch.armed()
	_status.text = "FLIGHT PAUSE · " + watch.caption() if watch.armed() else "Flight pause off · Select an aircraft to set"
	_status.tooltip_text = _status.text
	_status.add_theme_color_override("font_color", UITheme.INK_BLUE if watch.armed() else UITheme.INK_DIM)
	var same := watch.armed() and watch.aircraft == a
	_pause.disabled = same or action == "" or simulation.mission_manager.result != MissionManager.Result.RUNNING
	if action == "":
		_pause.text = "SET FLIGHT PAUSE"
	elif same:
		_pause.text = "PAUSE SET"
	elif watch.armed():
		_pause.text = "MOVE PAUSE TO THIS FLIGHT"
	else:
		_pause.text = FlightPause.button_text(action).to_upper()
	_pause.tooltip_text = "Pause on this aircraft's actual report, even if delayed. One flight pause at a time. The interval timer remains separate."
	if action == FlightPause.RETURNING:
		_pause.tooltip_text = "Pause when this flight starts its return, whether ordered or automatic. Joining a tanker keeps the watch active."


func _show_position() -> void:
	var entry := selected()
	if entry != null:
		var a := entry.aircraft
		located.emit(SubmarineComms.reported_position(a if a.in_flight() else entry.base))


func focus_table() -> void:
	if is_visible_in_tree() and table.get_root() != null:
		table.grab_focus()
		table.ensure_cursor_is_visible()
