extends PanelContainer
## A stopped-clock pilotage board. Routes come only from commissioned own
## surface and research vessels and from the commander's area objectives. No contact truth.

signal closed
signal focus_requested(ship: Unit)
signal order_requested(ship: Unit, order: Order)

const Voyage := preload("res://scripts/ui/voyage_plan.gd")
const Inset := preload("res://scripts/ui/sailing_chart.gd")

var simulation: Simulation
var _ship: Unit
var _station: MissionObjective
var _fleet: Tree
var _tasks: Tree
var _chart: Inset
var _summary: Label
var _detail: Label
var _message: Label
var _send: Button
var _sample: Button
var _locate: Button
var _pause_at_station: CheckBox
var _portrait: PlatformPortrait
var _identity: Label
var _course: Label
var _machinery: Label
var _speed_keys: Array[Button] = []
var _loading := false
## This choice belongs to the current watch, including when it is reloaded.
var pause_at_station: bool:
	get:
		return _pause_at_station.button_pressed
	set(enabled):
		_pause_at_station.set_pressed_no_signal(enabled)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := StyleBoxFlat.new()
	shade.bg_color = UITheme.DIALOG_SHADE
	add_theme_stylebox_override("panel", shade)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var dialog := PanelContainer.new()
	dialog.theme_type_variation = "JfcDialog"
	margin.add_child(dialog)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	dialog.add_child(column)
	column.add_child(UITheme.dialog_header("Sailing orders", closed.emit, "O / Esc"))
	_summary = UITheme.eyebrow("", true)
	column.add_child(_summary)
	var panes := HBoxContainer.new()
	panes.size_flags_vertical = SIZE_EXPAND_FILL
	panes.add_theme_constant_override("separation", 12)
	column.add_child(panes)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	panes.add_child(left)
	_fleet = _table(left, ["SHIP", "SPEED", "ORDERS", "DISTANCE", "ETA"], [8, 2, 4, 3, 4])
	_fleet.accessibility_name = "Own ships and current routes"
	_fleet.item_selected.connect(_choose_ship)
	_fleet.item_activated.connect(_locate_ship)
	_ship_card(left)
	var keys := HBoxContainer.new()
	left.add_child(keys)
	_locate = _key(keys, "LOCATE", "Hook this ship on the chart", _locate_ship)
	_speed_keys.append(_key(keys, "ALL STOP", "Cancel the selected ship’s route and stop", _speed_order.bind(0)))
	_speed_keys.append(_key(keys, "CRUISE", "Order the ship’s cruising speed", _speed_order.bind(1)))
	_speed_keys.append(_key(keys, "FULL", "Order the highest available speed", _speed_order.bind(2)))
	left.add_child(UITheme.eyebrow("Mission stations   ·   Select a task to see its route", true))
	_tasks = _table(left, ["STATION", "ASSIGNED", "STATUS"], [3, 4, 3])
	_tasks.accessibility_name = "Area objectives"
	_tasks.item_selected.connect(_choose_station)
	_pause_at_station = CheckBox.new()
	_pause_at_station.text = "Pause when a station task is complete"
	_pause_at_station.tooltip_text = "For this mission, stop the clock when a listed station task completes."
	left.add_child(_pause_at_station)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	panes.add_child(right)
	_chart = Inset.new()
	_chart.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(_chart)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.max_lines_visible = 4
	_detail.custom_minimum_size.y = 82
	right.add_child(_detail)
	var dispatch := HBoxContainer.new()
	right.add_child(dispatch)
	_sample = _key(dispatch, "SET DEPTH", "Order the research craft to the selected sampling depth", _set_sample_depth)
	_sample.hide()
	_send = _key(dispatch, "SAIL TO STATION", "Replace the selected ship’s route with the dashed course", _dispatch)
	_send.size_flags_horizontal = SIZE_EXPAND_FILL
	_send.theme_type_variation = "PrimaryButton"
	_message = Label.new()
	_message.add_theme_color_override("font_color", UITheme.INK_BLUE)
	_message.clip_text = true
	column.add_child(_message)


func _ship_card(parent: Node) -> void:
	var background := PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = UITheme.DATA_PANEL
	background.add_theme_stylebox_override("panel", face)
	parent.add_child(background)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	background.add_child(row)
	_portrait = PlatformPortrait.new()
	_portrait.show_captions = false
	_portrait.custom_minimum_size = Vector2(160, 84)
	row.add_child(_portrait)
	var readout := VBoxContainer.new()
	readout.size_flags_horizontal = SIZE_EXPAND_FILL
	readout.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(readout)
	_identity = _line(readout, TacticalMap.COL_FRIENDLY)
	_course = _line(readout, UITheme.DATA_LABEL)
	_machinery = _line(readout, UITheme.DATA_VALUE)


func _line(box: Control, color: Color) -> Label:
	var line := Label.new()
	line.clip_text = true
	line.add_theme_color_override("font_color", color)
	line.add_theme_font_override("font", UITheme.data_font())
	box.add_child(line)
	return line


func _table(parent: Node, titles: Array, widths: Array) -> Tree:
	var table := Tree.new()
	table.hide_root = true
	table.columns = titles.size()
	table.column_titles_visible = true
	table.select_mode = Tree.SELECT_ROW
	table.size_flags_vertical = SIZE_EXPAND_FILL
	table.add_theme_constant_override("v_separation", 9)
	for i in titles.size():
		table.set_column_title(i, titles[i])
		table.set_column_expand_ratio(i, widths[i])
		table.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		table.set_column_clip_content(i, true)
	parent.add_child(table)
	return table


func _key(parent: Node, text: String, tip: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.custom_minimum_size.y = 32
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _row(root: TreeItem, data: Variant, values: Array) -> TreeItem:
	var row := root.create_child()
	for i in values.size():
		row.set_text(i, values[i])
		row.set_tooltip_text(i, values[i])
	row.set_metadata(0, data)
	return row


func open_for(selected: Array) -> void:
	_ship = null
	_station = null
	for u: Unit in selected:
		if _available(u):
			_ship = u
			break
	show()
	refresh("Solid line shows the current route. A dashed course replaces it when you issue the order.")
	_fleet.call_deferred("grab_focus")


func dismiss(end_watch := false) -> void:
	hide()
	if end_watch:
		pause_at_station = false
	_ship = null
	_station = null
	_portrait.spec_override = null
	_fleet.clear()
	_tasks.clear()
	_chart.reset()


func requests_pause(o: MissionObjective) -> bool:
	if not pause_at_station or o.kind not in [MissionObjective.Kind.HOLD_AREA, MissionObjective.Kind.REACH_AREA]:
		return false
	for u in _ships():
		if _matches(o, u):
			return true
	return false


func _available(u: Unit) -> bool:
	if u == null or u.spec == null or u.faction != simulation.player_faction or not u.is_engageable():
		return false
	return u.spec.max_speed_kn > 0.0 and (u.spec.domain == "surface" or MissionObjective.research_craft(u.spec))


func _ships() -> Array[Unit]:
	var ships: Array[Unit] = []
	for u in simulation.unit_manager.units:
		if _available(u):
			ships.append(u)
	return ships


static func _matches(o: MissionObjective, u: Unit) -> bool:
	if u == null or (o.opposed_by != "" and u.spec.domain != "surface"):
		return false
	return u.callsign in o.callsigns if not o.callsigns.is_empty() else u.faction == o.faction


func _status(o: MissionObjective) -> String:
	if o.complete:
		return "Complete"
	if not o.unlocked:
		return "Waiting"
	if o.kind == MissionObjective.Kind.HOLD_AREA and not MissionReports.can_time(o, simulation.unit_manager, simulation.player_faction):
		return "Unconfirmed"
	if o.contested:
		return "Contested"
	if o.kind == MissionObjective.Kind.HOLD_AREA:
		return "%d / %d s" % [floori(o.held_seconds), ceili(o.seconds)]
	return "Open"


func refresh(message: String) -> void:
	_loading = true
	_fleet.clear()
	_tasks.clear()
	_notice(message)
	var ships := _ships()
	if _ship not in ships:
		_ship = ships.front() if not ships.is_empty() else null
	var root := _fleet.create_item()
	for u in ships:
		var orders := "Under way" if u.ordered_speed_kn > 0.0 else "Stopped"
		if u.in_formation():
			orders = "Formation"
		elif u.patrol_active:
			orders = "Patrol"
		elif not u.waypoints.is_empty():
			orders = "%d leg%s" % [u.waypoints.size(), "" if u.waypoints.size() == 1 else "s"]
		var miles := Terrain.route_length_nm(u.position, PackedVector2Array(u.waypoints))
		var row := _row(root, u, [u.callsign, "%.1f kn" % u.speed_kn, orders, "%.1f nm" % miles if miles > 0.0 else "—", Voyage.route_eta(simulation, u)])
		row.set_tooltip_text(1, "Making %.1f kn · ordered %.1f kn · available %.1f kn" % [u.speed_kn, u.ordered_speed_kn, u.effective_max_speed()])
		row.set_tooltip_text(2, DataDisplay.orders_text(u))
		if _ship == u:
			row.select(0)
	if ships.is_empty():
		_row(root, null, ["No ships"])
	_summary.text = "%s    /    PAUSED    /    %d SHIPS    /    ETA AT ORDERED SPEED" % [SimClock.datetime_string(), ships.size()]
	var deadline := INF
	for o in simulation.mission_manager.loss_objectives:
		if o.kind == MissionObjective.Kind.TIME_ELAPSED and o.unlocked and not o.complete:
			deadline = minf(deadline, o.deadline())
	if is_finite(deadline):
		_summary.text += "    /    %s LEFT" % Geo.format_duration(maxf(0.0, deadline - SimClock.sim_time)).trim_prefix("D+0 ")
	root = _tasks.create_item()
	var preferred: TreeItem
	for o in simulation.mission_manager.victory_objectives:
		if o.kind not in [MissionObjective.Kind.REACH_AREA, MissionObjective.Kind.HOLD_AREA]:
			continue
		var eligible := PackedStringArray()
		for u in ships:
			if _matches(o, u):
				eligible.append(u.callsign)
		if eligible.is_empty():
			continue
		var assigned := ", ".join(eligible) if not o.callsigns.is_empty() else "Any ship"
		if o.callsigns.is_empty() and o.count > 1:
			assigned = "Any %d eligible units" % o.count
		var name := o.chart_label if o.chart_label != "" else o.text
		if o.sample_depth_m > 0:
			name = "%d m · %s" % [o.sample_depth_m, name]
		var row := _row(root, o, [name, assigned, _status(o)])
		row.set_tooltip_text(0, o.text)
		if o.complete:
			UITheme.status_ink(row, 2, UITheme.INK_GREEN)
		if o == _station or (_station == null and preferred == null and _matches(o, _ship) and o.unlocked and not o.complete):
			preferred = row
	_pause_at_station.visible = root.get_child_count() > 0
	if not _pause_at_station.visible:
		_row(root, null, ["No stations", "Use W on the chart", ""])
	if preferred != null:
		preferred.select(0)
		_station = preferred.get_metadata(0)
	else:
		_station = null
	_loading = false
	if _fleet.get_selected() != null:
		_fleet.scroll_to_item(_fleet.get_selected())
	if preferred != null:
		_tasks.scroll_to_item(preferred)
	_preview()


func _choose_ship() -> void:
	if _loading or _fleet.get_selected() == null:
		return
	_ship = _fleet.get_selected().get_metadata(0)
	_station = null
	# Prefer a station open to this ship, even if the previous ship's order
	# was later in the list or has just been completed.
	_tasks.deselect_all()
	for row in _tasks.get_root().get_children():
		var o: MissionObjective = row.get_metadata(0)
		if o != null and o.unlocked and not o.complete and _matches(o, _ship):
			_loading = true
			row.select(0)
			_tasks.scroll_to_item(row)
			_loading = false
			_station = o
			break
	_preview()


func _choose_station() -> void:
	if _loading or _tasks.get_selected() == null:
		return
	_station = _tasks.get_selected().get_metadata(0)
	if _station != null and not _matches(_station, _ship):
		for row in _fleet.get_root().get_children():
			var u: Unit = row.get_metadata(0)
			if _matches(_station, u):
				_ship = u
				_loading = true
				row.select(0)
				_fleet.scroll_to_item(row)
				_loading = false
				break
	_preview()


func _locate_ship() -> void:
	if _available(_ship):
		focus_requested.emit(_ship)


func _speed_order(choice: int) -> void:
	if not _available(_ship):
		return
	var o := Order.stop() if choice == 0 else Order.set_speed(_ship.spec.cruise_speed_kn if choice == 1 else _ship.effective_max_speed())
	order_requested.emit(_ship, o)


func sample_order_allowed(ship: Unit, metres: float) -> bool:
	return ship == _ship and _available(ship) and MissionObjective.research_craft(ship.spec) and (
			_station != null and _station.sample_depth_m > 0 and metres == _station.sample_depth_m
			and _station.unlocked and not _station.complete and _matches(_station, ship))


func _set_sample_depth() -> void:
	if _station != null and sample_order_allowed(_ship, _station.sample_depth_m):
		order_requested.emit(_ship, Order.set_depth(_station.sample_depth_m))


func _dispatch() -> void:
	if not _available(_ship) or _station == null or not _station.unlocked or _station.complete or not _matches(_station, _ship):
		return
	if _send.disabled or _chart.proposed.is_empty():
		return
	order_requested.emit(_ship, Order.move(_chart.proposed[-1]))


func _notice(message: String) -> void:
	_message.text = message
	_message.tooltip_text = message


func _preview() -> void:
	_portrait.visible = _ship != null
	_identity.text = "No ships available"
	_course.text = ""
	_machinery.text = ""
	if _ship != null:
		_portrait.spec_override = _ship.spec
		_identity.text = "%s  ·  %s" % [_ship.callsign, _ship.spec.short_name]
		_identity.tooltip_text = _identity.text
		_course.text = "COURSE %s°   SPEED %.1f kn" % [Geo.format_bearing(_ship.heading_deg), _ship.speed_kn]
		_machinery.text = "ORDERED %.1f kn   MAX %.1f kn" % [_ship.ordered_speed_kn, _ship.effective_max_speed()]
	_locate.disabled = _ship == null
	for i in _speed_keys.size():
		_speed_keys[i].disabled = _ship == null or (i > 0 and _ship.in_formation())
	_send.disabled = true
	_send.text = "SAIL TO STATION"
	_sample.visible = _station != null and sample_order_allowed(_ship, _station.sample_depth_m)
	if _sample.visible:
		_sample.text = "SET %d M" % _station.sample_depth_m
		_sample.disabled = is_equal_approx(_ship.ordered_depth_m, float(_station.sample_depth_m))
		_machinery.text = "DEPTH %.0f m    ORDERED %.0f m" % [_ship.depth_m, _ship.ordered_depth_m]
	var route := PackedVector2Array()
	var info := "No mobile surface or research vessels in this watch."
	if _ship != null:
		info = DataDisplay.orders_text(_ship)
		if _station != null:
			info = _station.text
			if not _station.unlocked or _station.complete:
				info += "\n" + MissionReports.progress(_station, simulation.unit_manager, simulation.player_faction, SimClock.sim_time).capitalize()
			elif _ship.position.distance_to(_station.center) <= _station.radius_nm:
				info += "\nInside station. " + MissionReports.progress(_station, simulation.unit_manager, simulation.player_faction, SimClock.sim_time)
				if not _ship.waypoints.is_empty() or _ship.ordered_speed_kn > 0.0:
					info += "   Select All Stop to stay here."
			else:
				route = Voyage.station_route(_ship, _station, _ships())
				if route.is_empty() or Voyage.passage_speed(_ship) <= 0.0:
					info += "\nNo navigable approach. Plot a course manually."
				elif not _ship.patrol_active and not _ship.waypoints.is_empty() and _ship.waypoints[-1].distance_to(_station.center) <= _station.radius_nm:
					info += "\nAlready routed to this station."
					route.clear()
				else:
					var nm := Terrain.route_length_nm(_ship.position, route)
					info += "\n%.2f nm at %.1f kn   ·   ETA %s" % [nm, Voyage.passage_speed(_ship), Voyage.eta(simulation, nm * 3600.0 / Voyage.passage_speed(_ship))]
					_send.disabled = false
					_send.text = "DISPATCH " + _ship.callsign.to_upper().left(26)
					if _ship.in_formation():
						info += "\nDispatch detaches this ship from formation."
	_detail.text = info
	_detail.tooltip_text = info
	_chart.plot(_ship, _station, route)
