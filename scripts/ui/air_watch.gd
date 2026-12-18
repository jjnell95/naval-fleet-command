class_name AirWatch
extends RefCounted
## Paged air activity on the chart. The geometry serves both drawing and
## input. No click on the panel should reach the chart beneath it.

const ROW_H := 19
const HEADER_H := 24
const MAX_ROWS := 8
const BUTTON_W := 26
const MARGIN := 14
const TEXT_SIZE := 11

var box := Rect2()
var title := Rect2()
var fold_button := Rect2()
var previous := Rect2()
var next := Rect2()
var rows: Array[Dictionary] = []
var page := 0
var pages := 1
var folded := false
var count := 0
var warnings := 0
var flight_pause: FlightPause


static func _line(code: String, summary: String, value: String, detail: String, units: Array, warn: bool) -> Dictionary:
	return {"code": code, "summary": summary, "value": value, "detail": detail, "units": units,
		"text": ("%s  %s  %s" % [code, summary, value]).strip_edges(), "warn": warn}


static func _mission_line(mission: AirMission, side: String) -> Dictionary:
	var flying: Array[Unit] = []
	var fuel := 1.0
	var lowest: Unit
	for a: Unit in mission.aircraft:
		if a.faction == side and a.alive and not a.departed and a.in_flight():
			flying.append(a)
			if lowest == null or a.fuel_fraction() < fuel:
				fuel = a.fuel_fraction()
				lowest = a
	var base := mission.base
	var deck := base.callsign.get_slice(" (", 0) if base != null and base.faction == side else ""
	var task := mission.summary()
	var summary := task.get_slice(" · ", 1) if task.contains(" · ") else task
	var state := "fuel %d%%" % roundi(100.0 * fuel) if not flying.is_empty() else ""
	if flying.is_empty() and base != null and base.alive and base.faction == side:
		flying.append(base)
	var code := "%s %d" % [mission.kind_name(), mission.id]
	var row := _line(code, "%s · %s" % [deck, summary] if deck != "" else summary, state, task, flying, fuel < 0.35)
	row["flight"] = lowest
	return row


static func _cycle_warning(entry: FlightSchedule.Entry) -> bool:
	return entry.hold != "" or (entry.aircraft.in_flight() and entry.aircraft.fuel_fraction() < 0.35)


static func _cycle_line(group: Array) -> Dictionary:
	var entry: FlightSchedule.Entry = group[0]
	var units: Array[Unit] = []
	if entry.aircraft.in_flight():
		for member: FlightSchedule.Entry in group:
			units.append(member.aircraft)
	else:
		units.append(entry.base)
	var who := entry.flight_name()
	if group.size() > 1:
		who += " +%d" % (group.size() - 1)
	var name := entry.base_name().get_slice(" (", 0)
	var warn := _cycle_warning(entry)
	var row := _line(entry.label(), "%s · %s" % [who, name], entry.remaining(), entry.explanation(), units, warn)
	row["flight"] = entry.aircraft
	return row


static func lines(manager: UnitManager, missions: AirMissionManager, side: String, pause: FlightPause = null, defer_cycles := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if missions != null:
		for m: AirMission in missions.active_missions(side):
			out.append(_mission_line(m, side))
	if manager == null:
		return out
	# The active roster keeps every deck and aircraft with a flight
	# cycle in order. Parked aircraft have no row on the board.
	var schedule := FlightSchedule.new(manager.tick_roster().active, side)
	# Reserve and airborne rows are normally in F3. Keep just the
	# individual flight the player asked to watch on the first page.
	if pause != null and pause.armed():
		var chosen := FlightSchedule.event_for(pause.aircraft, side)
		if chosen != null and chosen.phase in [FlightSchedule.Phase.RESERVE, FlightSchedule.Phase.FLYING]:
			out.push_front(_cycle_line([chosen]))
	# In a large fleet hundreds of decks can launch at once. The chart
	# needs the warning total for every page, but row text and selection
	# targets only for visible flights. Other callers get complete lines.
	for group: Array in schedule.groups:
		if defer_cycles and schedule.groups.size() > MAX_ROWS:
			out.append({"cycle": group, "warn": _cycle_warning(group[0])})
		else:
			out.append(_cycle_line(group))
	for base: Unit in schedule.alerts:
		# Alert size is the requested number, not a count of ready aircraft.
		var hold := AviationManager.launch_suspension(base)
		var value := "%d ordered" % base.ready_alert if hold.is_empty() else "HOLD"
		var detail := "Fighter alert requested at %s (%d)" % [base.callsign, base.ready_alert]
		if not hold.is_empty():
			detail += "\n" + hold.capitalize()
		out.append(_line("ALERT", base.callsign.get_slice(" (", 0), value, detail, [base], not hold.is_empty()))
	return out


func clear() -> void:
	box = Rect2()
	title = Rect2()
	fold_button = Rect2()
	previous = Rect2()
	next = Rect2()
	rows.clear()
	count = 0
	warnings = 0


func reset() -> void:
	clear()
	folded = false
	page = 0
	pages = 1


func layout(lines_in: Array[Dictionary], extent: Vector2) -> void:
	clear()
	count = lines_in.size()
	if count == 0 or extent.x < 540 or extent.y < 185:
		page = 0
		pages = 1
		return
	for line: Dictionary in lines_in:
		warnings += int(line.warn)
	var capacity := clampi(floori((extent.y * 0.38 - HEADER_H) / ROW_H), 1, MAX_ROWS)
	pages = ceili(float(count) / capacity)
	page = clampi(page, 0, pages - 1)
	var first := page * capacity
	var visible_rows := 0 if folded else mini(capacity, count - first)
	var width := 156.0 if folded else clampf(floorf(extent.x * 0.35), 300.0, 458.0)
	box = Rect2(floorf(extent.x - width - MARGIN), MARGIN, width, HEADER_H + visible_rows * ROW_H + (3 if visible_rows > 0 else 0))
	title = Rect2(box.position, Vector2(89, HEADER_H))
	fold_button = Rect2(box.end.x - BUTTON_W, box.position.y, BUTTON_W, HEADER_H)
	if pages > 1 and not folded:
		next = Rect2(box.end.x - BUTTON_W * 2, box.position.y, BUTTON_W, HEADER_H)
		previous = Rect2(next.position.x - BUTTON_W - 58, box.position.y, BUTTON_W, HEADER_H)
	for i in visible_rows:
		var line := lines_in[first + i]
		var row := _cycle_line(line.cycle) if line.has("cycle") else line.duplicate()
		row.rect = Rect2(box.position + Vector2(0, HEADER_H + i * ROW_H), Vector2(width, ROW_H))
		rows.append(row)


func row_at(point: Vector2) -> Dictionary:
	for row: Dictionary in rows:
		if (row.rect as Rect2).has_point(point):
			return row
	return {}


func target_at(point: Vector2) -> Rect2:
	if not box.has_point(point):
		return Rect2()
	for control: Rect2 in [title, previous, next, fold_button]:
		if control.has_point(point):
			return control
	return row_at(point).get("rect", Rect2())


func tooltip(point: Vector2) -> String:
	if title.has_point(point):
		var hint := "Open Air Operations [F3] · Flight schedule"
		if flight_pause != null and flight_pause.armed():
			hint += "\nFlight pause · " + flight_pause.caption()
		return hint
	if fold_button.has_point(point):
		return "Expand the air display" if folded else "Fold the air display"
	if previous.has_point(point) or next.has_point(point):
		return "Previous page" if previous.has_point(point) else "Next page"
	var row := row_at(point)
	if row.is_empty():
		return "Click a row to select. Right-click to locate. Use the wheel to change pages."
	var target := ""
	if not row.units.is_empty():
		var first: Unit = row.units[0]
		target = "aircraft" if first.is_aircraft() else "base"
	var hint := "Click to select the %s. Right-click to locate without changing selection." % target if target != "" else "Open Air Operations with F3."
	var flight: Unit = row.get("flight")
	if flight != null:
		hint += "\nShift-click to see %s in the flight schedule." % flight.callsign
	return "%s\n%s\n%s" % [row.text, row.detail, hint]


func handle(chart: TacticalMap, event: InputEventMouseButton) -> void:
	var point := event.position
	var left := event.button_index == MOUSE_BUTTON_LEFT
	var right := event.button_index == MOUSE_BUTTON_RIGHT
	if not event.pressed or event.canceled:
		return
	if pages > 1 and not folded:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or (left and previous.has_point(point)):
			page = posmod(page - 1, pages)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or (left and next.has_point(point)):
			page = posmod(page + 1, pages)
			return
	if not left and not right:
		return
	if point.y < box.position.y + HEADER_H:
		if left and fold_button.has_point(point):
			folded = not folded
		elif left and title.has_point(point):
			chart.air_operations_requested.emit()
		return
	# Never hook an airframe that landed or was lost since the previous
	# draw. A location jump preserves the group and its inspected report.
	var row := row_at(point)
	if left and event.shift_pressed:
		var flight: Unit = row.get("flight")
		if FlightSchedule.event_for(flight, chart.player_faction) != null:
			chart.flight_schedule_requested.emit(flight)
		return
	var current: Array[Unit] = []
	for u: Unit in row.get("units", []):
		if u.faction == chart.player_faction and u.is_engageable():
			current.append(u)
	if current.is_empty():
		return
	if left:
		chart.select_units(current)
	if right or current.size() == 1:
		chart.center_on(SubmarineComms.reported_position(current[0]))
	else:
		var positions := PackedVector2Array()
		for u: Unit in current:
			positions.append(SubmarineComms.reported_position(u))
		chart._fit_points(positions)


func draw(chart: TacticalMap) -> void:
	if not box.has_area():
		return
	ChartInstruments.plate(chart, box)
	chart.draw_rect(Rect2(box.position, Vector2(box.size.x, HEADER_H)), Color(0.10, 0.24, 0.34, 0.76))
	var baseline := box.position + Vector2(9, 16)
	chart.draw_rect(title.grow(-1), Color(ChartInstruments.EDGE, 0.20), false, 1.0)
	chart._shadow_text(baseline, "AIR  %d" % count, 12, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_LEFT, 57)
	var armed := flight_pause != null and flight_pause.armed()
	chart._shadow_text(baseline + Vector2(57, 0), "F3", 10, UITheme.COL_AMBER if armed else TacticalMap.COL_FRIENDLY)
	if warnings > 0:
		chart._shadow_text(baseline + Vector2(86, 0), "!%d" % warnings, 11, UITheme.COL_AMBER, HORIZONTAL_ALIGNMENT_LEFT, 35)
	if not folded:
		var left := 130 if warnings > 0 else 94
		var right := previous.position.x if pages > 1 else fold_button.position.x
		var room := right - baseline.x - left - 5.0
		if armed:
			chart._shadow_text(baseline + Vector2(left, 0), "Pause · " + flight_pause.caption(), 10, UITheme.COL_AMBER, HORIZONTAL_ALIGNMENT_LEFT, room)
		elif room >= 214.0:
			chart._shadow_text(baseline + Vector2(left, 0), "Click selects  ·  Right-click locates", 10, ChartInstruments.STEP_INK, HORIZONTAL_ALIGNMENT_LEFT, room)
		if pages > 1:
			chart._shadow_text(Vector2(previous.end.x, baseline.y), "%d / %d" % [page + 1, pages], 11, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_CENTER, 58)
			_arrow(chart, previous, -1)
			_arrow(chart, next, 1)
	chart.draw_rect(fold_button.grow(-2), Color(ChartInstruments.EDGE, 0.22), false, 1.0)
	var fold_mark := fold_button.get_center()
	chart.draw_line(fold_mark - Vector2(5, 0), fold_mark + Vector2(5, 0), ChartInstruments.INK, 2)
	if folded:
		chart.draw_line(fold_mark - Vector2(0, 5), fold_mark + Vector2(0, 5), ChartInstruments.INK, 2)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var bounds: Rect2 = row.rect
		if i % 2:
			chart.draw_rect(bounds, Color(0.60, 0.82, 1, 0.06))
		var start := bounds.position + Vector2(9, 14)
		var ink := UITheme.COL_AMBER if row.warn else TacticalMap.COL_FRIENDLY
		chart._shadow_text(start, row.code, TEXT_SIZE, ink, HORIZONTAL_ALIGNMENT_LEFT, 82)
		var column := bounds.size.x - 180
		var summary := _fit(chart._readout_font(), row.summary, column)
		chart._shadow_text(start + Vector2(84, 0), summary, TEXT_SIZE, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_LEFT, column)
		var value := String(row.value).replace("fuel ", "Fuel ")
		chart._shadow_text(Vector2(bounds.end.x - 84, start.y), value, TEXT_SIZE, ink, HORIZONTAL_ALIGNMENT_RIGHT, 75)


## Preserve the count and time columns even with long editor callsigns.
## The tooltip always carries the full text.
static func _fit(font: Font, text: String, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x <= width:
		return text
	var lo := 0
	var hi := text.length()
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if font.get_string_size(text.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x <= width:
			lo = mid
		else:
			hi = mid
	return text.left(lo) + "…"


func _arrow(chart: TacticalMap, rect: Rect2, direction: int) -> void:
	chart.draw_rect(rect.grow(-2), Color(ChartInstruments.EDGE, 0.22), false, 1.0)
	var p := rect.get_center()
	var tip := p + Vector2(3 * direction, 0)
	chart.draw_line(p + Vector2(-3 * direction, -4), tip, ChartInstruments.INK, 2, true)
	chart.draw_line(p + Vector2(-3 * direction, 4), tip, ChartInstruments.INK, 2, true)
