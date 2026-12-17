class_name TaskingNotice
extends RefCounted
## Latest orders heard by this command. Acknowledging the notice never
## clears the orders themselves. F1 keeps the full, dated history.

const HEADER := 26.0
const LINE := 17.0
const FONT_SIZE := 12
const MAX_ROWS := 3
const MARGIN := 14.0

var seen := 0
var total := 0
var point := Vector2.INF
var box := Rect2()
var locate := Rect2()
var dismiss := Rect2()
var _text := ""
var _stamp := ""
var _width := 0.0
var _rows := 0
var _lines := PackedStringArray()


func reset() -> void:
	total = 0
	acknowledge()


func acknowledge() -> void:
	seen = total
	point = Vector2.INF
	_text = ""
	_stamp = ""
	_width = 0.0
	_lines.clear()
	hide()


func hide() -> void:
	box = Rect2()
	locate = Rect2()
	dismiss = Rect2()


func refresh(updates: Array, read_count: int) -> void:
	total = updates.size()
	acknowledge()
	seen = clampi(read_count, 0, total)
	if total == seen:
		return
	var latest: Dictionary = updates.back()
	_text = str(latest.text).trim_prefix("TASKING UPDATE: ").strip_edges()
	_text = _text.left(1).to_upper() + _text.substr(1)
	var position: Variant = latest.get("position")
	if position is Vector2 and position.is_finite():
		point = position
	var seconds := int(latest.time_s)
	_stamp = Time.get_time_string_from_unix_time(SimClock.start_unix_time + seconds) + "Z" if SimClock.start_unix_time > 0 else Geo.format_duration(seconds).trim_prefix("D+0 ")


func layout(chart: TacticalMap) -> void:
	hide()
	if total == seen or chart.overlay_covered or chart.show_key or chart.interaction_mode != TacticalMap.InteractionMode.SELECT:
		return
	var top := ChartInstruments.STAMP.end.y + 7.0 if chart._show_stamp() else MARGIN
	var right := chart.air_watch.box.position.x - 8.0 if chart.air_watch.box.has_area() else chart.size.x - MARGIN
	var bottom := chart._instrument_box.position.y - 7.0 if chart._instrument_box.has_area() else chart.size.y - 46.0
	var width := minf(416.0, right - MARGIN)
	if width < 290.0 or bottom - top < HEADER:
		return
	var room := clampi(floori((bottom - top - HEADER - 6.0) / LINE), 0, MAX_ROWS)
	if _width != width or room != _rows:
		_rows = room
		_width = width
		var text := _text.replace("\n", " ").left(512)
		var font := chart._readout_font()
		_lines = TacticalMap.wrap_radio_text(font, text, FONT_SIZE, width - 24.0)
		if room > 0 and _lines.size() > room:
			_lines.resize(room)
			var line := _lines[room - 1]
			while line.length() > 0 and font.get_string_size(line + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x > width - 24.0:
				line = line.left(-1)
			_lines[room - 1] = line.strip_edges() + "…"
	var rows := mini(room, _lines.size())
	box = Rect2(MARGIN, top, width, HEADER + (rows * LINE + 6.0 if rows > 0 else 0.0))
	dismiss = Rect2(box.end.x - HEADER, top, HEADER, HEADER)
	if point.is_finite():
		locate = Rect2(dismiss.position.x - 65.0, top, 65.0, HEADER)


func tooltip(at: Vector2) -> String:
	if dismiss.has_point(at):
		return "Dismiss the notice. All orders stay in F1."
	if locate.has_point(at):
		return "Locate the reported position without changing your selection."
	var hint := "Click to review orders (F1)."
	if point.is_finite():
		hint += " Right-click to locate the reported position."
	return _text + "\n" + hint


func handle(chart: TacticalMap, event: InputEventMouseButton) -> void:
	if not event.pressed or event.canceled:
		return
	var left := event.button_index == MOUSE_BUTTON_LEFT
	if left and dismiss.has_point(event.position):
		acknowledge()
	elif point.is_finite() and (event.button_index == MOUSE_BUTTON_RIGHT or (left and locate.has_point(event.position))):
		chart.center_on(point)
	elif left:
		chart.briefing_requested.emit()


func draw(chart: TacticalMap) -> void:
	if not box.has_area():
		return
	ChartInstruments.plate(chart, box)
	chart.draw_rect(Rect2(box.position, Vector2(box.size.x, HEADER)), Color(0.29, 0.20, 0.08, 0.90))
	chart.draw_rect(Rect2(box.position, Vector2(3, box.size.y)), ChartInstruments.AMBER)
	var base := box.position + Vector2(11, 17)
	var title := "NEW ORDERS" if total - seen == 1 else "%d ORDERS" % (total - seen)
	var end := locate.position.x if locate.has_area() else dismiss.position.x
	var label := title + "  ·  F1"
	if end - base.x >= 210.0:
		label += "     " + _stamp
	chart._shadow_text(base, label, 12, ChartInstruments.AMBER, HORIZONTAL_ALIGNMENT_LEFT, end - base.x - 2.0)
	for button: Rect2 in [locate, dismiss]:
		if not button.has_area():
			continue
		chart.draw_rect(button.grow(-1), Color(ChartInstruments.AMBER, 0.36), false, 1.0)
		var close := button == dismiss
		chart._shadow_text(Vector2(button.position.x, base.y), "×" if close else "LOCATE", 15 if close else 11, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_CENTER, button.size.x)
	for i in mini(_rows, _lines.size()):
		var line := _lines[i]
		chart._shadow_text(base + Vector2(0, HEADER + LINE * i), line, FONT_SIZE, ChartInstruments.INK, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 20.0)
